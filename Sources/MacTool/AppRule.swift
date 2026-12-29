import AppKit

enum AppScope: String, Sendable {
    case all, selected
}

struct AppIdentity: Equatable, Sendable {
    var bundleID: String?
    var executable: String?
    var launcherIDs: Set<String> = []
}

struct AppRule: Codable, Identifiable, Equatable, Sendable {
    let appID: String
    let name: String
    let path: String
    var launcherID: String?
    var launcherName: String?
    var quit = true
    var close = true

    private enum CodingKeys: String, CodingKey {
        case appID = "id", name, path, launcherID, launcherName, quit, close
    }

    var id: String { [appID, launcherID].compactMap { $0 }.joined(separator: "|") }

    func from(_ launcher: Launcher) -> AppRule {
        var rule = self
        rule.launcherID = launcher.id
        rule.launcherName = launcher.name
        return rule
    }

    func matches(_ app: AppIdentity) -> Bool {
        let sameApp = appID == app.bundleID || appID == app.executable
        guard let launcherID else { return sameApp }
        guard app.launcherIDs.contains(launcherID) else { return false }
        return sameApp || (path as NSString).lastPathComponent == app.executable.map { ($0 as NSString).lastPathComponent }
    }

    static func blockedKeys(quit: Bool, close: Bool, scope: AppScope, rules: [AppRule],
                            app: AppIdentity) -> Set<Int64> {
        var quit = quit, close = close
        if scope == .selected {
            let matching = rules.filter { $0.matches(app) }
            quit = quit && matching.contains { $0.quit }
            close = close && matching.contains { $0.close }
        }
        var keys: Set<Int64> = []
        if quit { keys.insert(KeyFilter.quitKey) }
        if close { keys.insert(KeyFilter.closeKey) }
        return keys
    }
}

struct RunningApp: Identifiable {
    let rule: AppRule
    var launchers: [Launcher]
    var id: String { rule.id }
}

extension NSRunningApplication {
    var resolvedExecutable: String? { executableURL?.resolvingSymlinksInPath().path }

    var ownsBundle: Bool {
        guard let bundleURL else { return false }
        guard let executable = resolvedExecutable else { return true }
        if executable.hasPrefix(bundleURL.resolvingSymlinksInPath().path + "/") { return true }
        guard let app = Launcher.outermostApp(URL(fileURLWithPath: executable)) else { return false }
        return Bundle(url: app)?.bundleIdentifier == bundleIdentifier
    }

    var ownBundleID: String? { ownsBundle ? bundleIdentifier : nil }

    var inheritedLauncher: Launcher? {
        guard !ownsBundle, let bundleIdentifier, let bundleURL else { return nil }
        return Launcher(id: bundleIdentifier, name: bundleURL.deletingPathExtension().lastPathComponent)
    }
}

extension AppRule {
    init?(running app: NSRunningApplication) {
        let executable = app.resolvedExecutable
        guard let id = app.ownBundleID ?? executable,
              let path = (app.ownsBundle ? app.bundleURL?.path : nil) ?? executable else { return nil }
        let fileName = (path as NSString).lastPathComponent
        self.init(appID: id, name: app.ownsBundle ? app.localizedName ?? fileName : fileName, path: path)
    }

    init(file url: URL) {
        let url = url.resolvingSymlinksInPath()
        let name = FileManager.default.displayName(atPath: url.path)
        let id = url.pathExtension == "app" ? Bundle(url: url)?.bundleIdentifier : nil
        self.init(appID: id ?? url.path, name: name, path: url.path)
    }
}
