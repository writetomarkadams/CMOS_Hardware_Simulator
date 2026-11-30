import Testing
@testable import CMOS4000Simulator

struct PeriodicClockTimeTests {
    @Test func indexedCrystalSecond() throws {
        let rate = try PeriodicClockRate(decimalHertz: "32768")
        var previous = LogicalClockTime.zero
        for index in UInt64(1)...65_536 {
            let actual = try rate.deadline(after: .zero, edgeIndex: index)
            // Independent power-of-two reduction of index / 65536.
            let divisor = UInt64(1) << min(index.trailingZeroBitCount, 16)
            #expect(actual.seconds == index / 65_536)
            #expect(actual.numerator == (index % 65_536) / divisor)
            #expect(actual.denominator == 65_536 / divisor)
            #expect(previous < actual)
            #expect(actual.approximateSeconds == Double(index) / 65_536)
            previous = actual
        }
    }

    @Test func coincidentAndStrictlyDistinctDeadlines() throws {
        let slow = try PeriodicClockRate(decimalHertz: "2")
        let fast = try PeriodicClockRate(decimalHertz: "49")
        let half = try slow.deadline(after: .zero, edgeIndex: 2)
        #expect(half == (try fast.deadline(after: .zero, edgeIndex: 49)))
        let dyadicNeighbor = try LogicalClockTime(seconds: 0, numerator: (1 << 52) + 1, denominator: 1 << 53)
        #expect(half < dyadicNeighbor)
        #expect(dyadicNeighbor.approximateSeconds == 0.5.nextUp)
        for i in [UInt64(1), 101, 1_000_000, UInt64.max / 49] {
            #expect(try slow.deadline(after: .zero, edgeIndex: 2 * i) ==
                fast.deadline(after: .zero, edgeIndex: 49 * i))
        }
        let offset = try LogicalClockTime(seconds: 0, numerator: 1, denominator: 4)
        #expect(try slow.deadline(after: offset, edgeIndex: 1) == half)
        let two = try PeriodicClockRate(decimalHertz: "2.000")
        #expect(slow == two)
    }

    @Test func fullWidthComparisonAndCanonicalEquality() throws {
        let a = try LogicalClockTime(seconds: 0, numerator: UInt64.max - 2, denominator: UInt64.max - 1)
        let b = try LogicalClockTime(seconds: 0, numerator: UInt64.max - 1, denominator: UInt64.max)
        let c = try LogicalClockTime(seconds: 1)
        #expect(a < b && b < c && a < c)
        #expect(!(b < a) && !(b < b))
        #expect(a.approximateSeconds == b.approximateSeconds)
        let equivalent = try LogicalClockTime(seconds: 0, numerator: 2, denominator: 2)
        #expect(c == equivalent)
        #expect(Set([c, equivalent]).count == 1)
        let f = try PeriodicClockRate(decimalHertz: "3.25")
        let epoch = LogicalClockTime(nanoseconds: 125_000_000)
        #expect(try f.deadline(after: epoch, edgeIndex: 1) ==
            LogicalClockTime(seconds: 0, numerator: 29, denominator: 104))
    }

    @Test func explicitLimitsAndOverflow() throws {
        for spelling in ["", ".", "0", "0.0000000001", "-2", "NaN", "1e-9", "1.1.0",
                         "1000000000.1", "999999999.000000001", "999999999999999999999"] {
            #expect(throws: PeriodicClockError.unsupportedFrequency) { try PeriodicClockRate(decimalHertz: spelling) }
        }
        let fast = try PeriodicClockRate(decimalHertz: "1000000000")
        let slow = try PeriodicClockRate(decimalHertz: "0.000000001")
        let precise = try PeriodicClockRate(numerator: 8_999_999_999, denominator: 1_000_000_000)
        #expect(try precise.deadline(after: LogicalClockTime(nanoseconds: 1), edgeIndex: 1).denominator > 1)
        #expect(try fast.deadline(after: .zero, edgeIndex: UInt64.max).seconds == UInt64.max / 2_000_000_000)
        #expect(throws: PeriodicClockError.invalidEdgeIndex) { try fast.deadline(after: .zero, edgeIndex: 0) }
        #expect(throws: PeriodicClockError.timeOverflow) { try slow.deadline(after: .zero, edgeIndex: UInt64.max) }
        #expect(throws: PeriodicClockError.invalidTime) {
            try LogicalClockTime(seconds: 0, numerator: 1, denominator: 0)
        }
        let almostFull = try LogicalClockTime(seconds: 0, numerator: 1, denominator: UInt64.max)
        #expect(throws: PeriodicClockError.timeOverflow) { try fast.deadline(after: almostFull, edgeIndex: 1) }
    }

    @Test func identityGenerationAndDeliveryCursor() throws {
        let a = PeriodicClockSource(), b = PeriodicClockSource()
        let rate = try PeriodicClockRate(decimalHertz: "1")
        try a.rearm(at: .zero, rate: rate, initialHigh: false)
        try b.rearm(at: .zero, rate: rate, initialHigh: true)
        let firstPending = try a.pendingEvent()
        let first = try #require(firstPending)
        let otherPending = try b.pendingEvent()
        let other = try #require(otherPending)
        #expect(first.deadline == other.deadline && first.isHigh && !other.isHigh)
        #expect(first.id != other.id)
        #expect(try a.pendingEvent() == first)
        #expect(!a.consume(other))
        #expect(a.consume(first))
        #expect(!a.consume(first))
        let secondPending = try a.pendingEvent()
        let second = try #require(secondPending)
        #expect(second.id.edgeIndex == 2 && !second.isHigh && first.deadline < second.deadline)
        a.stop()
        #expect(try a.pendingEvent() == nil)
        #expect(!a.consume(second))
        try a.rearm(at: first.deadline, rate: rate, initialHigh: true)
        let restartPending = try a.pendingEvent()
        let restart = try #require(restartPending)
        #expect(restart.id.generation == first.id.generation + 1)
        #expect(restart.deadline == second.deadline && restart.id != second.id && !restart.isHigh)
        let overflow = try LogicalClockTime(seconds: UInt64.max, numerator: 1, denominator: 2)
        #expect(throws: PeriodicClockError.timeOverflow) { try a.rearm(at: overflow, rate: rate, initialHigh: false) }
        #expect(try a.pendingEvent() == restart)
        #expect(!a.consume(first) && a.consume(restart))
        try a.rearm(at: LogicalClockTime(seconds: UInt64.max), rate: rate, initialHigh: false)
        let lastPending = try a.pendingEvent()
        let last = try #require(lastPending)
        #expect(a.consume(last))
        #expect(throws: PeriodicClockError.timeOverflow) { try a.pendingEvent() }
        #expect(!a.consume(last))
    }
}
