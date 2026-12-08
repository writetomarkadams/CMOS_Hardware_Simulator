/// TI CD4078BE, PDIP-14. Pin assignments and output equations from SCHS059C.
final class CD4078B: PoweredChip {
    static let inputNumbers = [2, 3, 4, 5, 9, 10, 11, 12]
    static let orOutput = 1
    static let norOutput = 13

    let supplyPins = (vdd: 14, vss: 7)
    let pins: [Int: Pin]

    init() {
        var pins = [
            1: Pin(number: 1, name: "K (OR)", direction: .output),
            6: Pin(number: 6, name: "NC", direction: .noConnect),
            7: Pin(number: 7, name: "VSS", direction: .power),
            8: Pin(number: 8, name: "NC", direction: .noConnect),
            13: Pin(number: 13, name: "J (NOR)", direction: .output),
            14: Pin(number: 14, name: "VDD", direction: .power)
        ]
        for (number, name) in zip(Self.inputNumbers, "ABCDEFGH") {
            pins[number] = Pin(number: number, name: String(name), direction: .input)
        }
        self.pins = pins
    }

    func evaluate() {
        let inputs = Self.inputNumbers.lazy.map { self.pins[$0]!.state }
        let result: LogicState
        if inputs.contains(.high) {
            result = .high
        } else if inputs.allSatisfy({ $0 == .low }) {
            result = .low
        } else {
            result = .undefined
        }
        pins[Self.orOutput]!.drive(result)
        pins[Self.norOutput]!.drive(result.inverted)
    }
}
