import AppKit
import ApplicationServices

final class DockController: @unchecked Sendable {
    private let tap: EventTap
    private let queue = DispatchQueue(label: "dev.jestos.mactool.dock", qos: .userInitiated)
    private var generation = 0

    init(tap: EventTap) { self.tap = tap }

    static var isAtBottom: Bool {
        let app = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(app)
        let value = CFPreferencesCopyAppValue("orientation" as CFString, app) as? String
        return (value ?? "bottom") == "bottom"
    }

    private static var autohides: Bool {
        CFPreferencesGetAppBooleanValue("autohide" as CFString, "com.apple.dock" as CFString, nil)
    }

    static func isOffscreen(_ rect: CGRect, in displays: [DisplayFrame]) -> Bool {
        !displays.contains { $0.frame.intersects(rect) }
    }

    static func currentDisplayID(in displays: [DisplayFrame], bottom: Bool) -> CGDirectDisplayID? {
        dockRect().flatMap { displayID(forDock: $0, in: displays, bottom: bottom) }
    }

    static func displayID(forDock rect: CGRect, in displays: [DisplayFrame],
                          bottom: Bool) -> CGDirectDisplayID? {
        let probe = CGPoint(x: rect.midX, y: bottom ? rect.minY - 1 : rect.midY)
        func distance(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - probe.x, 0, probe.x - frame.maxX),
                  max(frame.minY - probe.y, 0, probe.y - frame.maxY))
        }
        return displays.first { $0.frame.contains(probe) }?.id
            ?? displays.min { distance($0.frame) < distance($1.frame) }?.id
    }

    private static func dockRect() -> CGRect? {
        guard let dock = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)

        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }

        guard let children = attribute(app, kAXChildrenAttribute) as? [AXUIElement],
              let list = children.first(where: { attribute($0, kAXRoleAttribute) as? String == kAXListRole }),
              let position = attribute(list, kAXPositionAttribute),
              let size = attribute(list, kAXSizeAttribute)
        else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &rect.size)
        else { return nil }
        return rect
    }

    func relocate(to target: DisplayFrame, displays: [DisplayFrame]) {
        queue.async {
            self.generation += 1
            self.attempt(target, displays, generation: self.generation, retries: 10)
        }
    }

    func cancel() {
        queue.async { self.generation += 1 }
    }

    private func attempt(_ target: DisplayFrame, _ displays: [DisplayFrame], generation: Int, retries: Int,
                         pushes: Int = 3) {
        guard generation == self.generation, AXIsProcessTrusted() else { return }

        if Self.isButtonPressed {
            guard retries > 0 else { return }
            queue.asyncAfter(deadline: .now() + 1) {
                self.attempt(target, displays, generation: generation, retries: retries - 1, pushes: pushes)
            }
            return
        }

        guard let rect = Self.dockRect(),
              Self.displayID(forDock: rect, in: displays, bottom: true) != target.id,
              Self.autohides || !Self.isOffscreen(rect, in: displays),
              let saved = CGEvent(source: nil)?.location
        else { return }

        tap.setClampBypassed(true)
        push(target, displays)
        CGWarpMouseCursorPosition(saved)
        CGAssociateMouseAndMouseCursorPosition(1)
        tap.setClampBypassed(false)

        guard pushes > 1, Self.currentDisplayID(in: displays, bottom: true) != target.id else { return }
        queue.asyncAfter(deadline: .now() + 0.5) {
            self.attempt(target, displays, generation: generation, retries: retries, pushes: pushes - 1)
        }
    }

    private func push(_ target: DisplayFrame, _ displays: [DisplayFrame]) {
        let source = CGEventSource(stateID: .hidSystemState)
        let edge = target.frame.maxY - 1
        let deadline = Date().addingTimeInterval(1)
        let x = [0.5, 0.25, 0.75, 0.05, 0.95]
            .map { target.frame.minX + target.frame.width * $0 }
            .first { x in
                !displays.contains { $0.frame.contains(CGPoint(x: x, y: target.frame.maxY + 1)) }
            } ?? target.frame.midX
        var y = edge - 30
        var step = 0

        while Date() < deadline, !Self.isButtonPressed {
            y = min(y + 6, edge)
            let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                mouseCursorPosition: CGPoint(x: x, y: y),
                                mouseButton: .left)
            event?.setIntegerValueField(.mouseEventDeltaY, value: 6)
            event?.post(tap: .cghidEventTap)
            usleep(10_000)

            step += 1
            if step % 5 == 0, Self.currentDisplayID(in: displays, bottom: true) == target.id { return }
        }
    }

    private static var isButtonPressed: Bool {
        [CGMouseButton.left, .right, .center].contains {
            CGEventSource.buttonState(.combinedSessionState, button: $0)
        }
    }
}
