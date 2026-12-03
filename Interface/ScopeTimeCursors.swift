import Foundation

struct ScopeTimeAxis {
    let window: ClosedRange<Double>
    let plotWidth: CGFloat

    static let left: CGFloat = 44
    static let divisions = 10

    init(window: ClosedRange<Double>, width: CGFloat) {
        self.window = window
        plotWidth = max(1, width - Self.left - 8)
    }

    func x(at fraction: Double) -> CGFloat {
        Self.left + plotWidth * fraction
    }

    func x(for time: Double) -> CGFloat {
        x(at: duration > 0 ? (time - window.lowerBound) / duration : 0)
    }

    func fraction(at x: CGFloat) -> Double {
        min(1, max(0, Double((x - Self.left) / plotWidth)))
    }

    func time(at fraction: Double) -> Double {
        switch fraction {
        case 0: window.lowerBound
        case 1: window.upperBound
        default: window.lowerBound + duration * fraction
        }
    }

    var duration: Double { window.upperBound - window.lowerBound }
    var timePerDivision: Double { duration / Double(Self.divisions) }

    func visibleX(for time: Double) -> CGFloat? {
        window.contains(time) ? x(for: time) : nil
    }
}

struct ScopeTimeCursors {
    var isVisible = false
    var a = 0.25
    var b = 0.75
    private var anchoredA: Double? = nil
    private var anchoredB: Double? = nil

    init(isVisible: Bool = false, a: Double = 0.25, b: Double = 0.75) {
        self.isVisible = isVisible
        self.a = a
        self.b = b
    }

    enum Cursor { case a, b }

    mutating func anchor(on axis: ScopeTimeAxis) {
        anchoredA = timestamp(of: .a, on: axis)
        anchoredB = timestamp(of: .b, on: axis)
    }

    func timestamp(of cursor: Cursor, on axis: ScopeTimeAxis) -> Double {
        switch cursor {
        case .a: anchoredA ?? axis.time(at: a)
        case .b: anchoredB ?? axis.time(at: b)
        }
    }

    mutating func move(_ cursor: Cursor, to time: Double, on axis: ScopeTimeAxis) {
        anchor(on: axis)
        switch cursor {
        case .a: anchoredA = time
        case .b: anchoredB = time
        }
    }

    struct Measurement {
        let a: Double
        let b: Double
        var interval: Double { abs(b - a) }

        var reciprocal: Double? {
            guard interval > 0 else { return nil }
            let frequency = 1 / interval
            return frequency.isFinite ? frequency : nil
        }
    }

    func measurement(on axis: ScopeTimeAxis) -> Measurement {
        Measurement(a: timestamp(of: .a, on: axis), b: timestamp(of: .b, on: axis))
    }

    static func formatTime(_ seconds: Double) -> String {
        switch abs(seconds) {
        case 0: return "0 s"
        case 1...: return number(seconds) + " s"
        case 0.001...: return number(seconds * 1_000) + " ms"
        case 0.000001...: return number(seconds * 1_000_000) + " µs"
        default: return number(seconds * 1_000_000_000) + " ns"
        }
    }

    static func formatFrequency(_ hertz: Double) -> String {
        hertz >= 1_000 ? number(hertz / 1_000) + " kHz" : number(hertz) + " Hz"
    }

    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...9)))
    }
}
