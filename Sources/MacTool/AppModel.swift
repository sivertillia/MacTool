import AppKit
import ApplicationServices
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    private enum Key {
        static let blockCtrlClick = "blockCtrlClick"
        static let clickMode = "clickMode"
        static let blockQuit = "blockQuit"
        static let blockClose = "blockClose"
        static let keyMode = "keyMode"
        static let appScope = "appScope"
        static let appRules = "appRules"
        static let pinDock = "pinDock"
        static let pinnedUUID = "pinnedDisplayUUID"
        static let pinnedName = "pinnedDisplayName"
    }

    @Published var blockCtrlClick: Bool {
        didSet { defaults.set(blockCtrlClick, forKey: Key.blockCtrlClick); apply() }
    }
    @Published var clickMode: ClickMode {
        didSet { defaults.set(clickMode.rawValue, forKey: Key.clickMode); apply() }
    }
    @Published var blockQuit: Bool {
        didSet { defaults.set(blockQuit, forKey: Key.blockQuit); apply() }
    }
    @Published var blockClose: Bool {
        didSet { defaults.set(blockClose, forKey: Key.blockClose); apply() }
    }
    @Published var keyMode: KeyMode {
        didSet { defaults.set(keyMode.rawValue, forKey: Key.keyMode); apply() }
    }
    @Published var appScope: AppScope {
        didSet { defaults.set(appScope.rawValue, forKey: Key.appScope); apply() }
    }
    @Published var appRules: [AppRule] {
        didSet { defaults.set(try? JSONEncoder().encode(appRules), forKey: Key.appRules); apply() }
    }
    @Published var pinDock: Bool {
        didSet {
            defaults.set(pinDock, forKey: Key.pinDock)
            pinCurrentIfUnset()
            apply()
            if pinDock { relocateDock() } else { dock.cancel() }
        }
    }
    @Published private(set) var pinnedUUID: String? {
        didSet { defaults.set(pinnedUUID, forKey: Key.pinnedUUID) }
    }
    @Published private(set) var trusted = false
    @Published private(set) var displays: [Display] = []
    @Published private(set) var dockAtBottom = true
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published private(set) var loginError: String?

    private let defaults = UserDefaults.standard
    private let tap = EventTap()
    private lazy var dock = DockController(tap: tap)
    private var timer: Timer?
    private var launchers: [pid_t: [Launcher]] = [:]
    private var pendingRelocation: DispatchWorkItem?

    init() {
        defaults.register(defaults: [Key.blockCtrlClick: true, Key.pinDock: true,
                                      Key.blockQuit: true, Key.blockClose: true])
        blockCtrlClick = defaults.bool(forKey: Key.blockCtrlClick)
        clickMode = defaults.string(forKey: Key.clickMode).flatMap(ClickMode.init) ?? .normal
        blockQuit = defaults.bool(forKey: Key.blockQuit)
        blockClose = defaults.bool(forKey: Key.blockClose)
        keyMode = defaults.string(forKey: Key.keyMode).flatMap(KeyMode.init) ?? .twice
        appScope = defaults.string(forKey: Key.appScope).flatMap(AppScope.init) ?? .all
        appRules = defaults.data(forKey: Key.appRules)
            .flatMap { try? JSONDecoder().decode([AppRule].self, from: $0) } ?? []
        pinDock = defaults.bool(forKey: Key.pinDock)
        pinnedUUID = defaults.string(forKey: Key.pinnedUUID)
    }

    var pinnedDisplay: Display? {
        pinnedUUID.flatMap { uuid in displays.first { $0.memberUUIDs.contains(uuid) } }
    }

    var pinnedName: String? { defaults.string(forKey: Key.pinnedName) }

    func start() {
        displays = Display.connected()
        dockAtBottom = DockController.isAtBottom
        if !AXIsProcessTrusted() {
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
        refresh()

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { _ = self?.launchers(of: app) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { self?.launchers[pid] = nil }
        }
        NSWorkspace.shared.runningApplications.forEach { _ = launchers(of: $0) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.relocateDock() }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        tap.stop()
    }

    func pin(uuid: String) {
        guard let display = displays.first(where: { $0.uuid == uuid }) else { return }
        defaults.set(display.name, forKey: Key.pinnedName)
        pinnedUUID = display.uuid
        apply()
        relocateDock()
    }

    func launchers(of app: NSRunningApplication) -> [Launcher] {
        let pid = app.processIdentifier
        if let known = launchers[pid] { return known }
        var chain = Launcher.chain(of: pid)
        if let inherited = app.inheritedLauncher, !chain.contains(where: { $0.id == inherited.id }) {
            chain.insert(inherited, at: 0)
        }
        launchers[pid] = chain
        return chain
    }

    func runningApps(_ policy: NSApplication.ActivationPolicy) -> [RunningApp] {
        var result: [RunningApp] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == policy && app.processIdentifier != getpid() {
            guard let rule = AppRule(running: app) else { continue }
            let chain = launchers(of: app).filter { $0.id != rule.appID }
            if let index = result.firstIndex(where: { $0.id == rule.id }) {
                result[index].launchers += chain.filter { !result[index].launchers.contains($0) }
            } else {
                result.append(RunningApp(rule: rule, launchers: chain))
            }
        }
        return result.sorted { $0.rule.name.localizedCaseInsensitiveCompare($1.rule.name) == .orderedAscending }
    }

    func add(_ rule: AppRule) {
        guard !appRules.contains(where: { $0.id == rule.id }) else { return }
        appRules.append(rule)
    }

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application, .unixExecutable]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        panel.urls.map(AppRule.init(file:)).forEach(add)
    }

    func refreshLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }

    private func refresh() {
        let nowTrusted = AXIsProcessTrusted()
        let granted = nowTrusted && !trusted
        if nowTrusted != trusted { trusted = nowTrusted }

        let bottom = DockController.isAtBottom
        let movedToBottom = bottom && !dockAtBottom
        if bottom != dockAtBottom { dockAtBottom = bottom }

        pinCurrentIfUnset()
        apply()
        if granted || movedToBottom { relocateDock() }
    }

    private func screensChanged() {
        displays = Display.connected()
        apply()

        pendingRelocation?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.displays = Display.connected()
                self.pinCurrentIfUnset()
                self.apply()
                self.relocateDock()
            }
        }
        pendingRelocation = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func pinCurrentIfUnset() {
        guard pinDock, pinnedUUID == nil, AXIsProcessTrusted(),
              let id = DockController.currentDisplayID(in: displays.map(\.geometry), bottom: dockAtBottom),
              let display = displays.first(where: { $0.id == id })
        else { return }
        defaults.set(display.name, forKey: Key.pinnedName)
        pinnedUUID = display.uuid
    }

    private func apply() {
        var config = TapConfig()
        config.clickMode = blockCtrlClick ? clickMode : nil
        let front = NSWorkspace.shared.frontmostApplication
        config.frontApp = front?.processIdentifier ?? 0
        config.blockedKeys = AppRule.blockedKeys(
            quit: blockQuit, close: blockClose, scope: appScope, rules: appRules,
            app: AppIdentity(
                bundleID: front?.ownBundleID,
                executable: front?.resolvedExecutable,
                launcherIDs: Set(front.map { launchers(of: $0).map(\.id) } ?? [])))
        config.keyMode = keyMode
        config.displays = displays.map(\.geometry)
        config.pinnedID = pinDock && dockAtBottom && displays.count > 1 ? pinnedDisplay?.id : nil
        tap.update(config)

        if trusted && AXIsProcessTrusted() && (blockCtrlClick || pinDock || blockQuit || blockClose) {
            tap.start()
        } else {
            tap.stop()
        }
    }

    private func relocateDock() {
        guard trusted, pinDock, dockAtBottom, displays.count > 1, let target = pinnedDisplay else { return }
        dock.relocate(to: target.geometry, displays: displays.map(\.geometry))
    }
}
