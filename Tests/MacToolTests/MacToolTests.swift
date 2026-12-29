import CoreGraphics
import Testing
@testable import MacTool

private func display(_ id: CGDirectDisplayID, _ x: CGFloat, _ y: CGFloat,
                     _ width: CGFloat = 1000, _ height: CGFloat = 800) -> DisplayFrame {
    DisplayFrame(id: id, frame: CGRect(x: x, y: y, width: width, height: height))
}

@Suite struct DockClampTests {
    let sideBySide = [display(1, 0, 0), display(2, 1000, 0)]

    @Test func pinnedDisplayUntouched() {
        #expect(DockClamp.clamp(CGPoint(x: 500, y: 799), displays: sideBySide, pinnedID: 1) == nil)
    }

    @Test func otherDisplayClamped() {
        #expect(DockClamp.clamp(CGPoint(x: 1500, y: 799.5), displays: sideBySide, pinnedID: 1)
                == CGPoint(x: 1500, y: 797))
        #expect(DockClamp.clamp(CGPoint(x: 500, y: 799), displays: sideBySide, pinnedID: 2)
                == CGPoint(x: 500, y: 797))
    }

    @Test func aboveBandUntouched() {
        #expect(DockClamp.clamp(CGPoint(x: 1500, y: 797), displays: sideBySide, pinnedID: 1) == nil)
    }

    @Test func displayBelowStaysReachable() {
        let displays = [display(1, 2000, 0), display(2, 0, 0), display(3, 500, 800)]
        #expect(DockClamp.clamp(CGPoint(x: 700, y: 799), displays: displays, pinnedID: 1) == nil)
        #expect(DockClamp.clamp(CGPoint(x: 200, y: 799), displays: displays, pinnedID: 1)
                == CGPoint(x: 200, y: 797))
    }

    @Test func negativeOrigins() {
        let displays = [display(1, 0, 0), display(2, -1920, -300, 1920, 1080)]
        #expect(DockClamp.clamp(CGPoint(x: -100, y: 779), displays: displays, pinnedID: 1)
                == CGPoint(x: -100, y: 777))
    }

    @Test func noClampWithoutPinnedOrSecondDisplay() {
        let point = CGPoint(x: 500, y: 799)
        #expect(DockClamp.clamp(point, displays: sideBySide, pinnedID: 9) == nil)
        #expect(DockClamp.clamp(point, displays: [display(1, 0, 0)], pinnedID: 1) == nil)
    }

    @Test func mirroredFrameTreatedAsPinned() {
        let displays = [display(1, 0, 0), display(2, 0, 0)]
        #expect(DockClamp.clamp(CGPoint(x: 500, y: 799), displays: displays, pinnedID: 2) == nil)
    }
}

@Suite struct DockLocationTests {
    let displays = [display(1, 0, 0), display(2, 1000, 0)]

    @Test func detectsDockHiddenByFullScreenApp() {
        #expect(!DockController.isOffscreen(CGRect(x: 1200, y: 720, width: 600, height: 72), in: displays))
        #expect(DockController.isOffscreen(CGRect(x: 1200, y: 800, width: 600, height: 72), in: displays))
    }

    @Test func visibleAndHiddenBottomDock() {
        let visible = CGRect(x: 1200, y: 730, width: 600, height: 70)
        let hidden = CGRect(x: 1200, y: 800, width: 600, height: 70)
        #expect(DockController.displayID(forDock: visible, in: displays, bottom: true) == 2)
        #expect(DockController.displayID(forDock: hidden, in: displays, bottom: true) == 2)
    }
}

@Suite struct ClickFilterTests {
    @Test func normalModeStripsForWholePress() {
        var filter = ClickFilter()
        #expect(filter.handle(.leftMouseDown, flags: .maskControl, mode: .normal) == .stripControl)
        #expect(filter.handle(.leftMouseDragged, flags: [], mode: .normal) == .stripControl)
        #expect(filter.handle(.leftMouseUp, flags: [], mode: .normal) == .stripControl)
        #expect(filter.handle(.leftMouseUp, flags: .maskControl, mode: .normal) == .pass)
    }

    @Test func ignoreModeDropsClickButKeepsCursorMoving() {
        var filter = ClickFilter()
        #expect(filter.handle(.leftMouseDown, flags: .maskControl, mode: .ignore) == .drop)
        #expect(filter.handle(.leftMouseDragged, flags: [], mode: .ignore) == .convertToMove)
        #expect(filter.handle(.leftMouseUp, flags: [], mode: .ignore) == .drop)
    }

    @Test func plainPressStaysPlainWhenControlAddedLater() {
        var filter = ClickFilter()
        #expect(filter.handle(.leftMouseDown, flags: [], mode: .ignore) == .pass)
        #expect(filter.handle(.leftMouseDragged, flags: .maskControl, mode: .ignore) == .pass)
        #expect(filter.handle(.leftMouseUp, flags: .maskControl, mode: .ignore) == .pass)
    }

    @Test func featureOff() {
        var filter = ClickFilter()
        #expect(filter.handle(.leftMouseDown, flags: .maskControl, mode: nil) == .pass)
    }

    @Test func stripsControlBitsOnly() {
        let flags = CGEventFlags(rawValue: CGEventFlags.maskControl.rawValue | 0x2001
                                 | CGEventFlags.maskShift.rawValue)
        #expect(ClickFilter.stripControl(flags) == .maskShift)
    }
}
