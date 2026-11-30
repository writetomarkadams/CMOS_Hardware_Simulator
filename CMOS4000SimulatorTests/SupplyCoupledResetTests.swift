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

    /// The clock's real reset parts: C17 100 µF, R2 10 kΩ, and U12 inverters 3→4 and 5→6.
    @Test("Imported clock reset network holds the preset HIGH for about one second")
    func importedClockReset() throws {
        let netlist = """
        (export (version E)
          (components
            (comp (ref C17) (value 100uF) (libsource (lib Device) (part C_Polarized)))
            (comp (ref R2) (value 10K) (libsource (lib Device) (part R)))
            (comp (ref U12) (value 40106) (libsource (lib 4xxx) (part 40106))))
          (nets
            (net (code 1) (name +5V) (node (ref C17) (pin 1)) (node (ref U12) (pin 14)))
            (net (code 2) (name GND) (node (ref R2) (pin 2)) (node (ref U12) (pin 7))
              (node (ref U12) (pin 1)) (node (ref U12) (pin 9)) (node (ref U12) (pin 11)) (node (ref U12) (pin 13)))
            (net (code 3) (name Net-(C17-Pad2)) (node (ref C17) (pin 2)) (node (ref R2) (pin 1)) (node (ref U12) (pin 3)))
            (net (code 4) (name Mid) (node (ref U12) (pin 4)) (node (ref U12) (pin 5)))
            (net (code 5) (name Net-(D7-A)) (node (ref U12) (pin 6)))))
        """
        let preview = CircuitImportPreview(try KiCadNetlistParser.parse(netlist))
        let bench = Workbench(timeSource: { 0 })
        bench.importCircuit(preview, replacing: true)
        // The 40106 imports as separate inverter units (U12A…); pin 6 belongs to the third.
        let chip = try #require(bench.parts.first { $0.referenceBase == "U12" && $0.pins[6] != nil })
        let preset = WorkbenchTerminal(partID: chip.id, pinNumber: 6)
        #expect(bench.timingIssues.isEmpty)
        #expect(bench.readings[preset] == .high)
        bench.serviceSimulation(until: 0.5)
        #expect(bench.readings[preset] == .high)
        bench.serviceSimulation(until: 1.5)
        #expect(bench.readings[preset] == .low)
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

    @Test("A finished reset stops requesting time steps and restarts after a power cycle")
    func settledResetIsInactive() {
        let circuit = Circuit()
        circuit.advance(5.0)
        #expect(circuit.engine.hasTimingNetworks) // 5 s: still about 34 mV
        circuit.advance(5.0)
        #expect(!circuit.engine.hasTimingNetworks) // 10 s: below 1 mV
        #expect(circuit.preset == .low)

        circuit.vcc.pins[1]!.drive(.highImpedance)
        circuit.engine.settle()
        circuit.vcc.pins[1]!.drive(.high)
        circuit.engine.settle()
        #expect(circuit.engine.hasTimingNetworks)
        circuit.advance(0.5)
        #expect(circuit.preset == .high)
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
