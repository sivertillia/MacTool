import CoreGraphics
import Testing
@testable import MacTool

@Suite struct KeyFilterTests {
    let both: Set<Int64> = [KeyFilter.quitKey, KeyFilter.closeKey]

    private func drop(_ filter: inout KeyFilter, _ key: Int64, at now: Double, flags: CGEventFlags = .maskCommand,
                      isRepeat: Bool = false, mode: KeyMode = .twice, blocked: Set<Int64>? = nil, app: pid_t = 1) -> Bool {
        filter.shouldDrop(key: key, flags: flags, isRepeat: isRepeat, now: now, blocked: blocked ?? both, mode: mode, app: app)
    }

    @Test func secondPressPasses() {
        var filter = KeyFilter()
        #expect(drop(&filter, 12, at: 10))
        #expect(!drop(&filter, 12, at: 10.5))
        #expect(drop(&filter, 12, at: 10.8))
    }

    @Test func slowSecondPressDropped() {
        var filter = KeyFilter()
        #expect(drop(&filter, 12, at: 10))
        #expect(drop(&filter, 12, at: 11.5))
    }

    @Test func holdingNeverPasses() {
        var filter = KeyFilter()
        #expect(drop(&filter, 12, at: 10))
        #expect(drop(&filter, 12, at: 10.3, isRepeat: true))
        #expect(!drop(&filter, 12, at: 10.6))
        #expect(drop(&filter, 12, at: 10.9, isRepeat: true))
    }

    @Test func differentKeysDoNotCombine() {
        var filter = KeyFilter()
        #expect(drop(&filter, 12, at: 10))
        #expect(drop(&filter, 13, at: 10.2))
        #expect(drop(&filter, 12, at: 10.4))
    }

    @Test func pressesInDifferentAppsDoNotCombine() {
        var filter = KeyFilter()
        #expect(drop(&filter, 12, at: 10, app: 1))
        #expect(drop(&filter, 12, at: 10.3, app: 2))
        #expect(!drop(&filter, 12, at: 10.6, app: 2))
    }

    @Test func alwaysBlocks() {
        var filter = KeyFilter()
        #expect(drop(&filter, 13, at: 10, mode: .always))
        #expect(drop(&filter, 13, at: 10.2, mode: .always))
    }

    @Test func otherInputUntouched() {
        var filter = KeyFilter()
        #expect(!drop(&filter, 12, at: 10, flags: []))
        #expect(!drop(&filter, 12, at: 10, flags: [.maskCommand, .maskShift]))
        #expect(!drop(&filter, 0, at: 10))
        #expect(!drop(&filter, 13, at: 10, blocked: [12]))
        #expect(drop(&filter, 12, at: 10, flags: [.maskCommand, .maskAlphaShift]))
    }
}
