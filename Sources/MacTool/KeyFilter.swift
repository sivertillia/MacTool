import CoreGraphics
import Foundation

enum KeyMode: String, Sendable {
    case twice, always
}

struct KeyFilter {
    static let quitKey: Int64 = 12
    static let closeKey: Int64 = 13
    static let interval: TimeInterval = 1

    private var lastKey: Int64?
    private var lastApp: pid_t = 0
    private var lastTime: TimeInterval = 0

    mutating func shouldDrop(key: Int64, flags: CGEventFlags, isRepeat: Bool, now: TimeInterval,
                             blocked: Set<Int64>, mode: KeyMode, app: pid_t) -> Bool {
        let modifiers = flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard blocked.contains(key), modifiers == .maskCommand else {
            if !isRepeat { lastKey = nil }
            return false
        }
        if isRepeat || mode == .always { return true }
        if lastKey == key, lastApp == app, now - lastTime <= Self.interval {
            lastKey = nil
            return false
        }
        lastKey = key
        lastApp = app
        lastTime = now
        return true
    }
}
