import Observation

@Observable
final class RotaryEncoder: MomentaryMechanicalContact {
    enum Terminal: Int, CaseIterable {
        case a = 1, b, common, switch1, switch2

        var pad: String {
            switch self {
            case .a: "A"
            case .b: "B"
            case .common: "C"
            case .switch1: "S1"
            case .switch2: "S2"
            }
        }
    }

    static let detentsPerRevolution = 20
    static let defaultInterval = 0.005
    static let intervalRange = 0.0001...1.0

    let pins = Dictionary(uniqueKeysWithValues: Terminal.allCases.map {
        ($0.rawValue, Pin(number: $0.rawValue, name: $0.pad, direction: .bidirectional))
    })
    var transitionInterval: Double
    private(set) var isPressed = false
    private(set) var shaftStep = 0

    init(transitionInterval: Double = RotaryEncoder.defaultInterval) {
        self.transitionInterval = transitionInterval
    }

    static func importPin(_ label: String) -> Int? {
        Terminal.allCases.first { $0.pad == label }?.rawValue
    }

    var shaftRadians: Double {
        2 * .pi * Double(shaftStep) / Double(Self.detentsPerRevolution * 4)
    }

    func transition(clockwise: Bool) {
        let revolution = Self.detentsPerRevolution * 4
        shaftStep = (shaftStep + (clockwise ? 1 : revolution - 1)) % revolution
    }

    func setPressed(_ pressed: Bool) { isPressed = pressed }
    func evaluate() {}

    func pin(_ terminal: Terminal) -> Pin { pins[terminal.rawValue]! }

    var possibleConnections: [(Pin, Pin)] {
        [(pin(.a), pin(.common)), (pin(.b), pin(.common)), (pin(.switch1), pin(.switch2))]
    }

    var closedConnections: [(Pin, Pin)] {
        let phase = shaftStep % 4
        var closed: [(Pin, Pin)] = []
        if phase == 1 || phase == 2 { closed.append((pin(.a), pin(.common))) }
        if phase == 2 || phase == 3 { closed.append((pin(.b), pin(.common))) }
        if isPressed { closed.append((pin(.switch1), pin(.switch2))) }
        return closed
    }
}
