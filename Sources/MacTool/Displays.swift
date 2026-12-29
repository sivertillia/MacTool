import AppKit

struct DisplayFrame: Equatable, Sendable {
    let id: CGDirectDisplayID
    let frame: CGRect
}

struct Display: Identifiable, Equatable, Sendable {
    let id: CGDirectDisplayID
    let uuid: String
    let memberUUIDs: Set<String>
    let name: String
    let frame: CGRect

    var geometry: DisplayFrame { DisplayFrame(id: id, frame: frame) }

    @MainActor
    static func connected() -> [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }

        var groups: [CGDirectDisplayID: [CGDirectDisplayID]] = [:]
        for id in ids.prefix(Int(count)) {
            let master = CGDisplayMirrorsDisplay(id)
            groups[master == kCGNullDirectDisplay ? id : master, default: []].append(id)
        }

        let names = Dictionary(NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
            return (number.uint32Value, screen.localizedName)
        }, uniquingKeysWith: { first, _ in first })

        return groups.compactMap { master, members -> Display? in
            guard let uuid = uuidString(master) else { return nil }
            return Display(id: master, uuid: uuid,
                           memberUUIDs: Set(members.compactMap(uuidString)).union([uuid]),
                           name: names[master] ?? "Display \(master)",
                           frame: CGDisplayBounds(master))
        }
        .sorted { ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY) }
    }

    private static func uuidString(_ id: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
