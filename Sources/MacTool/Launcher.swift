import AppKit

struct Launcher: Equatable, Sendable {
    let id: String
    let name: String

    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t
    private static let responsiblePID: ResponsiblePID? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
            .map { unsafeBitCast($0, to: ResponsiblePID.self) }
    private static let systemPaths = ["/bin/", "/sbin/", "/usr/bin/", "/usr/sbin/", "/usr/libexec/", "/System/Library/"]

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    init?(executable path: String) {
        guard !Self.systemPaths.contains(where: path.hasPrefix) else { return nil }
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        if let app = Self.outermostApp(url) {
            id = Bundle(url: app)?.bundleIdentifier ?? app.path
            name = app.deletingPathExtension().lastPathComponent
        } else {
            id = url.path
            name = url.lastPathComponent
        }
    }

    static func outermostApp(_ url: URL) -> URL? {
        let parts = url.pathComponents
        guard let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        return URL(fileURLWithPath: NSString.path(withComponents: Array(parts[...index])))
    }

    static func chain(of pid: pid_t) -> [Launcher] {
        var pids = ancestors(of: pid)
        if let responsible = responsiblePID?(pid), responsible > 1, responsible != pid, !pids.contains(responsible) {
            pids += [responsible] + ancestors(of: responsible)
        }
        var seen: Set<String> = []
        return pids.compactMap(executablePath).compactMap(Launcher.init(executable:))
            .filter { seen.insert($0.id).inserted }
    }

    private static func ancestors(of pid: pid_t) -> [pid_t] {
        var result: [pid_t] = []
        var current = pid
        while let parent = parentPID(current), parent > 1, parent != pid, !result.contains(parent) {
            result.append(parent)
            current = parent
        }
        return result
    }

    private static func parentPID(_ pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }
}
