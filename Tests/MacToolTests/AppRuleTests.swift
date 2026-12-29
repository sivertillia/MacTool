import Foundation
import Testing
@testable import MacTool

@Suite struct AppRuleTests {
    let rules = [AppRule(appID: "com.chat", name: "Chat", path: "/Applications/Chat.app", close: false),
                 AppRule(appID: "/opt/game", name: "game", path: "/opt/game"),
                 AppRule(appID: "/jre17/bin/java", name: "java", path: "/jre17/bin/java")
                     .from(Launcher(id: "com.launcher", name: "Launcher"))]
    let both: Set<Int64> = [KeyFilter.quitKey, KeyFilter.closeKey]

    private func keys(_ scope: AppScope, _ bundleID: String?, _ executable: String?,
                      from launchers: Set<String> = [], quit: Bool = true) -> Set<Int64> {
        AppRule.blockedKeys(quit: quit, close: true, scope: scope, rules: rules,
                            app: AppIdentity(bundleID: bundleID, executable: executable, launcherIDs: launchers))
    }

    @Test func allAppsIgnoresRules() {
        #expect(keys(.all, "com.other", nil) == both)
    }

    @Test func selectedAppsUseTheirOwnKeys() {
        #expect(keys(.selected, "com.chat", "/x") == [KeyFilter.quitKey])
        #expect(keys(.selected, "com.chat", "/x", quit: false).isEmpty)
        #expect(keys(.selected, "com.other", "/x").isEmpty)
        #expect(keys(.selected, nil, nil).isEmpty)
    }

    @Test func programWithoutBundleMatchesByPath() {
        #expect(keys(.selected, nil, "/opt/game") == both)
    }

    @Test func launcherRuleNeedsThatLauncher() {
        #expect(keys(.selected, nil, "/jre17/bin/java", from: ["com.launcher"]) == both)
        #expect(keys(.selected, nil, "/jre21/bin/java", from: ["com.launcher"]) == both)
        #expect(keys(.selected, nil, "/jre17/bin/java").isEmpty)
        #expect(keys(.selected, nil, "/jre17/bin/java", from: ["com.ide"]).isEmpty)
        #expect(keys(.selected, "com.launcher", "/Launcher").isEmpty)
        #expect(keys(.selected, nil, "/bin/other", from: ["com.launcher"]).isEmpty)
    }

    @Test func rulesSavedByOlderVersionStillLoad() throws {
        let json = #"[{"id":"com.chat","name":"Chat","path":"/Chat.app","quit":true,"close":false}]"#
        let loaded = try JSONDecoder().decode([AppRule].self, from: Data(json.utf8))
        #expect(loaded == [AppRule(appID: "com.chat", name: "Chat", path: "/Chat.app", close: false)])
    }

    @Test func nestedHelperResolvesToOuterApp() {
        let url = URL(fileURLWithPath: "/Applications/L.app/Contents/Frameworks/H.app/Contents/MacOS/H")
        #expect(Launcher.outermostApp(url)?.path == "/Applications/L.app")
        #expect(Launcher(executable: "/bin/zsh") == nil)
    }
}
