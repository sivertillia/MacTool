import CoreGraphics
import Foundation
import os

enum ClickMode: String, Sendable {
    case normal, ignore
}

struct ClickFilter {
    enum Action: Equatable {
        case pass, stripControl, drop, convertToMove
    }

    private var press: ClickMode?

    mutating func handle(_ type: CGEventType, flags: CGEventFlags, mode: ClickMode?) -> Action {
        switch type {
        case .leftMouseDown:
            press = flags.contains(.maskControl) ? mode : nil
        case .leftMouseDragged, .leftMouseUp:
            break
        default:
            return .pass
        }

        let current = press
        if type == .leftMouseUp { press = nil }

        switch current {
        case nil: return .pass
        case .normal: return .stripControl
        case .ignore: return type == .leftMouseDragged ? .convertToMove : .drop
        }
    }

    static func stripControl(_ flags: CGEventFlags) -> CGEventFlags {
        CGEventFlags(rawValue: flags.rawValue & ~(CGEventFlags.maskControl.rawValue | 0x1 | 0x2000))
    }
}

enum DockClamp {
    static let edgeInset: CGFloat = 3

    static func clamp(_ point: CGPoint, displays: [DisplayFrame], pinnedID: CGDirectDisplayID) -> CGPoint? {
        guard displays.count > 1,
              let pinned = displays.first(where: { $0.id == pinnedID }),
              let current = displays.first(where: { $0.frame.contains(point) }),
              current.frame != pinned.frame
        else { return nil }

        let limit = current.frame.maxY - edgeInset
        guard point.y > limit else { return nil }

        let hasDisplayBelow = displays.contains {
            $0.frame.minY >= current.frame.maxY && $0.frame.minX <= point.x && point.x < $0.frame.maxX
        }
        return hasDisplayBelow ? nil : CGPoint(x: point.x, y: limit)
    }
}

struct TapConfig: Sendable {
    var clickMode: ClickMode?
    var blockedKeys: Set<Int64> = []
    var keyMode = KeyMode.twice
    var frontApp: pid_t = 0
    var displays: [DisplayFrame] = []
    var pinnedID: CGDirectDisplayID?
}

final class EventTap: @unchecked Sendable {
    private struct State: Sendable {
        var config = TapConfig()
        var clampBypassed = false
    }

    private final class Session: @unchecked Sendable {
        let state: OSAllocatedUnfairLock<State>
        let stopped = OSAllocatedUnfairLock(initialState: false)
        var port: CFMachPort?
        var runLoop: CFRunLoop?
        var keyFilter = KeyFilter()
        var filter = ClickFilter()

        init(state: OSAllocatedUnfairLock<State>) { self.state = state }
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private var session: Session?

    func update(_ config: TapConfig) {
        state.withLock { $0.config = config }
    }

    func setClampBypassed(_ bypassed: Bool) {
        state.withLock { $0.clampBypassed = bypassed }
    }

    @discardableResult
    func start() -> Bool {
        if session != nil { return true }

        let session = Session(state: state)
        let types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .leftMouseDragged,
                                    .mouseMoved, .rightMouseDragged, .otherMouseDragged, .keyDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                let session = Unmanaged<Session>.fromOpaque(info!).takeUnretainedValue()
                return EventTap.handle(type, event, session)
            },
            userInfo: Unmanaged.passUnretained(session).toOpaque())
        else { return false }
        session.port = port

        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            session.runLoop = CFRunLoopGetCurrent()
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
            CFRunLoopAddSource(session.runLoop, source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            ready.signal()
            CFRunLoopRun()
            withExtendedLifetime(session) {}
        }
        thread.name = "dev.jestos.mactool.eventtap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        self.session = session
        return true
    }

    func stop() {
        guard let session, let port = session.port else { return }
        session.stopped.withLock { $0 = true }
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        if let runLoop = session.runLoop { CFRunLoopStop(runLoop) }
        self.session = nil
    }

    private static func handle(_ type: CGEventType, _ event: CGEvent,
                               _ session: Session) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port = session.port, !session.stopped.withLock({ $0 }) {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return pass
        }

        let state = session.state.withLock { $0 }

        if type == .keyDown {
            let drop = session.keyFilter.shouldDrop(
                key: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags,
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                now: ProcessInfo.processInfo.systemUptime,
                blocked: state.config.blockedKeys, mode: state.config.keyMode,
                app: state.config.frontApp)
            return drop ? nil : pass
        }

        switch session.filter.handle(type, flags: event.flags, mode: state.config.clickMode) {
        case .pass: break
        case .stripControl: event.flags = ClickFilter.stripControl(event.flags)
        case .drop: return nil
        case .convertToMove: event.type = .mouseMoved
        }

        switch event.type {
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if !state.clampBypassed, let pinnedID = state.config.pinnedID,
               let target = DockClamp.clamp(event.location, displays: state.config.displays,
                                            pinnedID: pinnedID) {
                event.location = target
            }
        default:
            break
        }
        return pass
    }
}
