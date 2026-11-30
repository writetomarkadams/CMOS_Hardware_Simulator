import Foundation

enum PeriodicClockError: Error, Equatable {
    case invalidTime
    case unsupportedFrequency
    case invalidEdgeIndex
    case timeOverflow
    case generationExhausted
}

// Exact, nonnegative time as whole seconds and a reduced proper fraction.
struct LogicalClockTime: Comparable, Hashable {
    let seconds: UInt64
    let numerator: UInt64
    let denominator: UInt64

    static let zero = LogicalClockTime(seconds: 0, reducedNumerator: 0, denominator: 1)

    init(seconds: UInt64, numerator: UInt64 = 0, denominator: UInt64 = 1) throws {
        guard denominator != 0 else { throw PeriodicClockError.invalidTime }
        let (whole, overflow) = seconds.addingReportingOverflow(numerator / denominator)
        guard !overflow else { throw PeriodicClockError.timeOverflow }
        self.init(seconds: whole, properNumerator: numerator % denominator, denominator: denominator)
    }

    init(nanoseconds: UInt64) {
        let scale: UInt64 = 1_000_000_000
        self.init(seconds: nanoseconds / scale, properNumerator: nanoseconds % scale, denominator: scale)
    }

    private init(seconds: UInt64, reducedNumerator: UInt64, denominator: UInt64) {
        self.seconds = seconds
        numerator = reducedNumerator
        self.denominator = denominator
    }

    fileprivate init(seconds: UInt64, properNumerator: UInt64, denominator: UInt64) {
        let divisor = clockGCD(properNumerator, denominator)
        self.init(seconds: seconds, reducedNumerator: properNumerator / divisor,
                  denominator: denominator / divisor)
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.seconds != rhs.seconds { return lhs.seconds < rhs.seconds }
        let left = lhs.numerator.multipliedFullWidth(by: rhs.denominator)
        let right = rhs.numerator.multipliedFullWidth(by: lhs.denominator)
        return left.high == right.high ? left.low < right.low : left.high < right.high
    }

    // Presentation is deliberately separate from equality and ordering.
    var approximateSeconds: Double {
        Double(seconds) + Double(numerator) / Double(denominator)
    }

    fileprivate func adding(_ other: Self) throws -> Self {
        let (whole, secondsOverflow) = seconds.addingReportingOverflow(other.seconds)
        guard !secondsOverflow else { throw PeriodicClockError.timeOverflow }
        let divisor = clockGCD(denominator, other.denominator)
        let (scale, scaleOverflow) = (denominator / divisor).multipliedReportingOverflow(by: other.denominator)
        guard !scaleOverflow else { throw PeriodicClockError.timeOverflow }
        let left = numerator * (other.denominator / divisor)
        let right = other.numerator * (denominator / divisor)
        // Both scaled numerators are less than scale. Take the carry
        // without constructing a sum that might exceed UInt64.
        let room = scale - left
        if right < room {
            return Self(seconds: whole, properNumerator: left + right, denominator: scale)
        }
        let (carried, overflow) = whole.addingReportingOverflow(1)
        guard !overflow else { throw PeriodicClockError.timeOverflow }
        return Self(seconds: carried, properNumerator: right - room, denominator: scale)
    }
}

struct PeriodicClockRate: Equatable {
    let numerator: UInt64
    let denominator: UInt64
    private let periodNumerator: UInt64
    private let periodDenominator: UInt64

    init(numerator: UInt64, denominator: UInt64) throws {
        guard numerator != 0, denominator != 0 else { throw PeriodicClockError.unsupportedFrequency }
        let divisor = clockGCD(numerator, denominator)
        let n = numerator / divisor
        let d = denominator / divisor
        // The coefficient bound guarantees room for the common denominator
        // of any supported half-period and a nanosecond-resolution epoch.
        guard n <= 9_000_000_000, d <= 1_000_000_000, n <= 1_000_000_000 * d else {
            throw PeriodicClockError.unsupportedFrequency
        }
        self.numerator = n
        self.denominator = d
        let periodDivisor = clockGCD(d, 2 * n)
        periodNumerator = d / periodDivisor
        periodDenominator = 2 * n / periodDivisor
    }

    // Plain ASCII decimal hertz. No intermediate floating-point conversion.
    init(decimalHertz: String) throws {
        var coefficient: UInt64 = 0
        var scale: UInt64 = 1
        var seenPoint = false
        var seenDigit = false
        for byte in decimalHertz.utf8 {
            if byte == 46 && !seenPoint {
                seenPoint = true
                continue
            }
            guard (48...57).contains(byte), coefficient <= 100_000_000_000_000_000,
                  !seenPoint || scale < 1_000_000_000 else {
                throw PeriodicClockError.unsupportedFrequency
            }
            seenDigit = true
            coefficient = coefficient * 10 + UInt64(byte - 48)
            if seenPoint { scale *= 10 }
        }
        guard seenDigit else { throw PeriodicClockError.unsupportedFrequency }
        try self.init(numerator: coefficient, denominator: scale)
    }

    func deadline(after epoch: LogicalClockTime, edgeIndex: UInt64) throws -> LogicalClockTime {
        guard edgeIndex > 0 else { throw PeriodicClockError.invalidEdgeIndex }
        let product = edgeIndex.multipliedFullWidth(by: periodNumerator)
        guard product.high < periodDenominator else { throw PeriodicClockError.timeOverflow }
        let (seconds, remainder) = periodDenominator.dividingFullWidth(product)
        let offset = LogicalClockTime(seconds: seconds, properNumerator: remainder, denominator: periodDenominator)
        return try epoch.adding(offset)
    }
}

struct PeriodicSourceEventID: Hashable {
    let source: UUID
    let generation: UInt64
    let edgeIndex: UInt64
}

struct PeriodicSourceEvent: Equatable {
    let id: PeriodicSourceEventID
    let deadline: LogicalClockTime
    let isHigh: Bool

    fileprivate init(id: PeriodicSourceEventID, deadline: LogicalClockTime, isHigh: Bool) {
        self.id = id
        self.deadline = deadline
        self.isHigh = isHigh
    }
}

// A single scheduler owner retains only the current arm and delivery cursor.
final class PeriodicClockSource {
    private struct Arm {
        let epoch: LogicalClockTime
        let rate: PeriodicClockRate
        let initialHigh: Bool
        var nextIndex: UInt64 = 1
    }

    let id = UUID()
    private var generation: UInt64 = 0
    private var arm: Arm?

    func rearm(at epoch: LogicalClockTime, rate: PeriodicClockRate, initialHigh: Bool) throws {
        let (next, overflow) = generation.addingReportingOverflow(1)
        guard !overflow else { throw PeriodicClockError.generationExhausted }
        // Validate before retiring the previous arm.
        _ = try rate.deadline(after: epoch, edgeIndex: 1)
        generation = next
        arm = Arm(epoch: epoch, rate: rate, initialHigh: initialHigh)
    }

    func stop() {
        arm = nil
    }

    func pendingEvent() throws -> PeriodicSourceEvent? {
        guard let arm else { return nil }
        let next = arm.nextIndex
        return PeriodicSourceEvent(
            id: PeriodicSourceEventID(source: id, generation: generation, edgeIndex: next),
            deadline: try arm.rate.deadline(after: arm.epoch, edgeIndex: next),
            isHigh: arm.initialHigh != (next % 2 == 1)
        )
    }

    // The caller owns delivery. Commit only the current issued event.
    @discardableResult
    func consume(_ event: PeriodicSourceEvent) -> Bool {
        guard let next = arm?.nextIndex, event.id.source == id,
              event.id.generation == generation, event.id.edgeIndex == next else { return false }
        if next == UInt64.max {
            stop()
        } else {
            arm?.nextIndex = next + 1
        }
        return true
    }
}

private func clockGCD(_ a: UInt64, _ b: UInt64) -> UInt64 {
    var x = a
    var y = b
    while y != 0 {
        (x, y) = (y, x % y)
    }
    return x
}
