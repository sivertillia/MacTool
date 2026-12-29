import ServiceManagement
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MacTool").font(.headline)

            if !model.trusted {
                permissionNotice
            }
            Divider()

            toggle("Block Ctrl + Click", isOn: $model.blockCtrlClick)
            if model.blockCtrlClick {
                Picker("Action", selection: $model.clickMode) {
                    Text("Normal Click").tag(ClickMode.normal)
                    Text("Ignore Click").tag(ClickMode.ignore)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Divider()

            toggle("Block Cmd + Q", isOn: $model.blockQuit)
            toggle("Block Cmd + W", isOn: $model.blockClose)
            if model.blockQuit || model.blockClose {
                Picker("Mode", selection: $model.keyMode) {
                    Text("Press Twice").tag(KeyMode.twice)
                    Text("Always Block").tag(KeyMode.always)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if model.keyMode == .twice {
                    caption("Press the shortcut twice within 1 second to use it.")
                }
                Picker("Apps", selection: $model.appScope) {
                    Text("All Apps").tag(AppScope.all)
                    Text("Selected Apps").tag(AppScope.selected)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if model.appScope == .selected {
                    appList
                }
            }
            Divider()

            toggle("Pin Dock to Display", isOn: $model.pinDock)
            if model.pinDock {
                dockSettings
            }
            Divider()

            loginSettings
            Divider()

            HStack {
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { model.refreshLoginStatus() }
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var permissionNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility permission required", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings") {
                let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
                NSWorkspace.shared.open(URL(string: url)!)
            }
        }
    }

    @ViewBuilder
    private var appList: some View {
        if model.appRules.isEmpty {
            caption("No apps selected, so the shortcuts are not blocked anywhere.")
        } else {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach($model.appRules) { $rule in
                        HStack(spacing: 6) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: rule.path))
                                .resizable()
                                .frame(width: 20, height: 20)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(rule.name)
                                if let launcher = rule.launcherName {
                                    Text("from \(launcher)").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(rule.path)
                            Spacer(minLength: 4)
                            Toggle("Q", isOn: $rule.quit)
                                .disabled(!model.blockQuit)
                                .help("Block Cmd + Q in this app")
                            Toggle("W", isOn: $rule.close)
                                .disabled(!model.blockClose)
                                .help("Block Cmd + W in this app")
                            Button {
                                model.appRules.removeAll { $0.id == rule.id }
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Remove")
                        }
                        .toggleStyle(.button)
                        .controlSize(.small)
                        .frame(height: 30)
                    }
                }
            }
            .frame(height: CGFloat(min(model.appRules.count, 5)) * 34 - 4)
        }

        Menu("Add App") {
            Section("Running Apps") { runningApps(.regular) }
            Menu("Background Apps") { runningApps(.accessory) }
            Divider()
            Button("Choose File…") {
                DispatchQueue.main.async { model.chooseApp() }
            }
        }
    }

    private func runningApps(_ policy: NSApplication.ActivationPolicy) -> some View {
        ForEach(model.runningApps(policy)) { app in
            if app.launchers.isEmpty {
                Button(app.rule.name) { model.add(app.rule) }
            } else {
                Menu(app.rule.name) {
                    ForEach(app.launchers, id: \.id) { launcher in
                        Button("Only When Launched by \(launcher.name)") { model.add(app.rule.from(launcher)) }
                    }
                    Divider()
                    Button("Always") { model.add(app.rule) }
                }
            }
        }
    }

    @ViewBuilder
    private var dockSettings: some View {
        let selection = Binding<String>(
            get: { model.pinnedDisplay?.uuid ?? "" },
            set: { model.pin(uuid: $0) })

        Picker("Display", selection: selection) {
            if model.pinnedDisplay == nil {
                Text("Not Selected").tag("")
            }
            ForEach(model.displays) { display in
                Text(display.name).tag(display.uuid)
            }
        }

        if model.pinnedUUID != nil && model.pinnedDisplay == nil {
            caption("\(model.pinnedName ?? "The selected display") is not connected.")
        }
        if model.displays.count < 2 {
            caption("Only one display is connected, so the Dock has nowhere to move.")
        }
        if !model.dockAtBottom {
            caption("Pinning only works when the Dock is at the bottom of the screen.")
        }
    }

    @ViewBuilder
    private var loginSettings: some View {
        toggle("Launch at Login", isOn: Binding(
            get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
            set: { model.setLaunchAtLogin($0) }))

        if model.loginStatus == .requiresApproval {
            caption("Allow MacTool in System Settings to launch at login.")
            Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
        }
        if let error = model.loginError {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
