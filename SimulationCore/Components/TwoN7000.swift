/// onsemi 2N7000, straight-lead TO-92, marked face forward with leads down.
final class TwoN7000: LogicComponent {
    static let partNumber = "2N7000"
    static let footprint = "Package_TO_SOT_THT:TO-92_Inline"

    static let offGateVoltage = 0.8
    static let onGateVoltage = 4.5
    static let onResistanceKilohms = 0.0053
    static let offResistanceKilohms = 1_000_000.0
    static let diodeKnee = 0.65
    static let diodeResistanceKilohms = 0.010

    let source = Pin(number: 1, name: "S", direction: .bidirectional)
    let gate = Pin(number: 2, name: "G", direction: .input)
    let drain = Pin(number: 3, name: "D", direction: .bidirectional)
    var pins: [Int: Pin] { [1: source, 2: gate, 3: drain] }

    static func channelConductance(gateToSource: Double) -> Double {
        // Interpolate for the DC iteration. Intermediate bias is rejected before publication.
        let fraction = min(1, max(0, (gateToSource - offGateVoltage) / (onGateVoltage - offGateVoltage)))
        return (1 - fraction) / offResistanceKilohms + fraction / onResistanceKilohms
    }

    func evaluate() {
        // Outside an eligible DC island, support only unambiguous 5 V digital low-side switching.
        switch (gate.strongState, source.strongState) {
        case (.high, .low): drain.drive(.low)
        case (.low, .low), (.low, .high), (.high, .high): drain.drive(.highImpedance)
        default: drain.drive(.undefined)
        }
    }
}
