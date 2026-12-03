/// CD40106B hex Schmitt-trigger inverter.
///
/// Digital inputs behave as before: a definite level inverts, anything else gives X.
/// An RC network may instead supply an analog input voltage (`analogInputs`). Those
/// inputs use the typical datasheet thresholds at VDD = 5 V with hysteresis: the output
/// goes LOW at or above `positiveThreshold`, HIGH at or below `negativeThreshold`, and
/// holds its last level in between. An analog input that starts between the thresholds
/// has no defined level until it crosses one.
final class CD40106: LogicComponent, TimingDiagnosing {
    static let gatePins = [(1, 2), (3, 4), (5, 6), (9, 8), (11, 10), (13, 12)]
    /// Typical VP and VN at VDD = 5 V (TI SCHS097F). Minimum/maximum values are not modelled.
    static let positiveThreshold = 2.9
    static let negativeThreshold = 1.9
    static let thresholdTolerance = 1e-9

    let pins: [Int: Pin]

    /// Timing systems publish a voltage, or NaN for an unresolved analog input.
    var analogInputs: [Int: Double] = [:]
    /// Grounded RC crossings land exactly on the threshold. Supply-coupled reset
    /// retains its existing roundoff tolerance.
    var groundedRCInputPins: Set<Int> = []
    /// Shown as a warning when a supply-coupled RC network on an input is unsupported.
    var timingIssue: String?
    // Last definite level seen by each input pin (.high or .low).
    private var held: [Int: LogicState] = [:]

    init() {
        var pinMap = [
            7: Pin(number: 7, name: "VSS", direction: .power),
            14: Pin(number: 14, name: "VDD", direction: .power)
        ]
        for (index, pair) in Self.gatePins.enumerated() {
            let (input, output) = pair
            pinMap[input] = Pin(number: input, name: "A\(index + 1)", direction: .input)
            pinMap[output] = Pin(number: output, name: "Q\(index + 1)", direction: .output)
        }
        pins = pinMap
    }

    /// Hysteresis memory does not survive losing power.
    func powerDidFail() {
        held.removeAll()
        analogInputs.removeAll()
    }

    func evaluate() {
        for (input, output) in Self.gatePins {
            pins[output]!.drive(level(of: input).inverted)
        }
    }

    func needsAnalogCrossing(on input: Int, rising: Bool) -> Bool {
        held[input] != (rising ? .high : .low)
    }

    private func level(of input: Int) -> LogicState {
        if let volts = analogInputs[input] {
            guard volts.isFinite else { return .undefined }
            let tolerance = groundedRCInputPins.contains(input) ? 0 : Self.thresholdTolerance
            if volts >= Self.positiveThreshold - tolerance {
                held[input] = .high
            } else if volts <= Self.negativeThreshold + tolerance {
                held[input] = .low
            }
            return held[input] ?? .undefined
        }
        let state = pins[input]!.state
        if state == .high || state == .low { held[input] = state } else { held[input] = nil }
        return state
    }
}
