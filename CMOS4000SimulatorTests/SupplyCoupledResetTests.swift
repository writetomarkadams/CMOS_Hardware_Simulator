import Foundation
import Testing
@testable import CMOS4000Simulator

struct SupplyCoupledResetTests {
    /// +5 V -> C (10 µF) -> node -> R (100 kΩ) -> GND, node into inverter 1; inverter 1 drives inverter 2.
    final class Circuit {
        let engine = SimulationEngine()
        let chip = CD40106()
        let cap = Capacitor(.polarized)
        let resistor = Resistor()
        let vcc = WorkbenchPower(.fiveVolts)
        let ground = WorkbenchPower(.ground)
        let node = Net(name: "Node")

        init(extraResistor: Bool = false, reversed: Bool = false) {
            resistor.setResistance(100, unit: .kilohms)
            var parts: [any LogicComponent] = [chip, cap, resistor, vcc, ground]
            let extra = Resistor()
            if extraResistor { parts.append(extra) }
            for part in parts { engine.addComponent(part) }
            let plus = reversed ? cap.pins[2]! : cap.pins[1]!
            let minus = reversed ? cap.pins[1]! : cap.pins[2]!
            wire([vcc.pins[1]!, plus, chip.pins[14]!])
            wire([ground.pins[1]!, resistor.pins[2]!, chip.pins[7]!] + (extraResistor ? [extra.pins[2]!] : []))
            node.connect(minus); node.connect(resistor.pins[1]!); node.connect(chip.pins[1]!)
            if extraResistor { node.connect(extra.pins[1]!) }
            engine.addNet(node)
            wire([chip.pins[2]!, chip.pins[3]!])
        }
        func wire(_ pins: [Pin]) {
            let net = Net(name: "Test")
            for pin in pins { net.connect(pin) }
            engine.addNet(net)
        }
        @discardableResult func advance(_ time: Double) -> SimulationEngine.TimeAdvance {
            engine.advanceTime(by: time, maximumEvents: 256)
        }
        /// Output of the second inverter: HIGH while the node is above the negative threshold.
        var preset: LogicState { chip.pins[4]!.driveState }
    }

    static let crossing = log(5.0 / CD40106.negativeThreshold) // tau = 1 s

    @Test("CD40106 Schmitt inputs switch at VP/VN and hold in between")
    func hysteresis() {
        let chip = CD40106()
        func output(_ volts: Double) -> LogicState {
            chip.analogInputs[1] = volts
            chip.evaluate()
            return chip.pins[2]!.driveState
        }
        #expect(output(0.5) == .high)
        #expect(output(2.5) == .high)   // rising, below VP: holds
        #expect(output(2.9) == .low)
        #expect(output(2.0) == .low)    // falling, above VN: holds
        #expect(output(1.9) == .high)
        #expect(output(2.8) == .high)

        let fresh = CD40106()
        fresh.analogInputs[1] = 2.4
        fresh.evaluate()
        #expect(fresh.pins[2]!.driveState == .undefined)
    }

    @Test("CD40106 digital inputs are unchanged and hysteresis memory is lost with power")
    func digitalAndPowerLoss() {
        let chip = CD40106()
        for (level, expected) in [(LogicState.high, LogicState.low), (.low, .high), (.undefined, .undefined), (.highImpedance, .undefined)] {
            chip.pins[1]!.receive(level)
            chip.evaluate()
            #expect(chip.pins[2]!.driveState == expected)
        }
        chip.analogInputs[3] = 5
        chip.evaluate()
        #expect(chip.pins[4]!.driveState == .low)
        chip.powerDidFail()
        chip.analogInputs[3] = 2.4
        chip.evaluate()
        #expect(chip.pins[4]!.driveState == .undefined)
    }

    @Test("Reset node decays from +5 V and the chain flips at the negative threshold")
    func decayCrossing() throws {
        let circuit = Circuit()
        #expect(circuit.advance(0.5).stable)
        #expect(circuit.chip.timingIssue == nil)
        #expect(circuit.preset == .high)
        let volts = try #require(circuit.engine.timingVoltage(on: circuit.node))
        #expect(abs(volts - 5 * exp(-0.5)) < 1e-9)
        circuit.advance(Self.crossing - 0.5 - 1e-6)
        #expect(circuit.preset == .high)
        circuit.advance(2e-6)
        #expect(circuit.preset == .low)
        circuit.advance(1.0)
        #expect(circuit.preset == .low)
    }

    @Test("Preset is HIGH at 0.5 s and LOW at 1.5 s")
    func presetWindow() {
        let circuit = Circuit()
        circuit.advance(0.5)
        #expect(circuit.preset == .high)
        circuit.advance(1.0)
        #expect(circuit.preset == .low)
    }

    @Test("Losing and restoring +5 V restarts the reset pulse")
    func powerCycle() {
        let circuit = Circuit()
        circuit.advance(2.0)
        #expect(circuit.preset == .low)
        circuit.vcc.pins[1]!.drive(.highImpedance)
        circuit.engine.settle()
        circuit.vcc.pins[1]!.drive(.high)
        circuit.advance(0.5)
        #expect(circuit.preset == .high)
        circuit.advance(1.0)
        #expect(circuit.preset == .low)
    }

    @Test("Editing the capacitor value keeps its charge")
    func valueEditKeepsVoltage() {
        let circuit = Circuit()
        circuit.advance(0.5)
        let before = circuit.cap.voltage
        circuit.cap.setCapacitance(20)
        circuit.engine.settle()
        #expect(circuit.cap.voltage == before)
        // tau is now 2 s; node is 5 - before volts.
        let expected = 2.0 * log((5 - before) / CD40106.negativeThreshold)
        circuit.advance(expected - 1e-6)
        #expect(circuit.preset == .high)
        circuit.advance(2e-6)
        #expect(circuit.preset == .low)
    }

    @Test("Extra loads or reversed polarity are rejected with a warning and no RC model")
    func rejections() {
        for circuit in [Circuit(extraResistor: true), Circuit(reversed: true)] {
            circuit.advance(0.5)
            #expect(circuit.chip.timingIssue != nil)
            #expect(circuit.chip.analogInputs.isEmpty)
            #expect(!circuit.engine.hasTimingNetworks)
        }
    }
}
