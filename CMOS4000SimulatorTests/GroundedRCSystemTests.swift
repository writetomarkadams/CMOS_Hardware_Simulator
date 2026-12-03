import Foundation
import Testing
@testable import CMOS4000Simulator

struct GroundedRCSystemTests {
    /// Switch -> R -> node -> C -> GND. The switch is the source: ON charges, OFF discharges.
    final class Circuit {
        let engine = SimulationEngine()
        let source = WorkbenchSwitch()
        let resistor = Resistor()
        let capacitor: Capacitor
        let ground = WorkbenchPower(.ground)
        let node = Net(name: "Node")

        init(kiloohms: Double, capacitance: Double, kind: CapacitorKind = .polarized,
             sourceContact: MechanicalSwitch? = nil, returnContact: MechanicalSwitch? = nil,
             returnToLogicLow: Bool = false) {
            capacitor = Capacitor(kind)
            resistor.setResistance(kiloohms, unit: .kilohms)
            capacitor.setCapacitance(capacitance)
            for part in [source, resistor, capacitor, ground] as [any LogicComponent] { engine.addComponent(part) }
            for contact in [sourceContact, returnContact].compactMap({ $0 }) {
                engine.addComponent(contact)
            }
            func wireThrough(_ contact: MechanicalSwitch?, _ from: Pin, _ to: Pin) {
                if let contact {
                    wire([from, contact.pins[1]!])
                    wire([contact.pins[2]!, to])
                } else {
                    wire([from, to])
                }
            }
            wireThrough(sourceContact, source.pins[1]!, resistor.pins[1]!)
            node.connect(resistor.pins[2]!); node.connect(capacitor.pins[1]!)
            engine.addNet(node)
            let returnDriver = returnToLogicLow ? WorkbenchSwitch().pins[1]! : ground.pins[1]!
            wireThrough(returnContact, returnDriver, capacitor.pins[2]!)
            _ = engine.advanceTime(by: 0) // recognise the network
        }
        func wire(_ pins: [Pin]) {
            let net = Net(name: "Wire")
            for pin in pins { net.connect(pin) }
            engine.addNet(net)
        }
        func advance(_ seconds: Double) {
            _ = engine.advanceTime(by: seconds, maximumEvents: 8)
        }
        var volts: Double { engine.timingVoltage(on: node) ?? .nan }
        var tau: Double { resistor.value * resistor.unit.multiplier * capacitor.farads }
    }

    /// (R in kΩ, C in µF)
    nonisolated private static let values: [(Double, Double)] = [
        (10, 100), (100, 10), (4.7, 47), (1_000, 1), (22, 220), (0.47, 100)
    ]

    @Test("Charging reaches 63.2 % after one time constant and 86.5 % after two", arguments: values)
    func charge(kiloohms: Double, microfarads: Double) {
        let rc = Circuit(kiloohms: kiloohms, capacitance: microfarads)
        #expect(rc.volts == 0)
        rc.source.toggle()
        rc.advance(rc.tau)
        #expect(abs(rc.volts - 5 * (1 - exp(-1.0))) < 1e-6)
        rc.advance(rc.tau)
        #expect(abs(rc.volts - 5 * (1 - exp(-2.0))) < 1e-6)
    }

    @Test("Discharging falls to 36.8 % after one time constant", arguments: values)
    func discharge(kiloohms: Double, microfarads: Double) {
        let rc = Circuit(kiloohms: kiloohms, capacitance: microfarads)
        rc.capacitor.voltage = 5
        rc.advance(rc.tau)
        #expect(abs(rc.volts - 5 * exp(-1.0)) < 1e-6)
        #expect(rc.engine.hasTimingNetworks)
    }

    @Test("Small capacitors in nF follow the same law")
    func nanofarads() {
        let rc = Circuit(kiloohms: 10, capacitance: 100, kind: .small) // 1 ms
        rc.source.toggle()
        rc.advance(0.001)
        #expect(abs(rc.volts - 5 * (1 - exp(-1.0))) < 1e-6)
    }

    @Test("Stepping in many small increments matches one long step")
    func stepping() {
        let fine = Circuit(kiloohms: 10, capacitance: 100)
        let coarse = Circuit(kiloohms: 10, capacitance: 100)
        fine.source.toggle(); coarse.source.toggle()
        for _ in 0..<100 { fine.advance(0.01) }
        coarse.advance(1)
        #expect(abs(fine.volts - coarse.volts) < 1e-9)
    }

    @Test("Charge then discharge follows each phase from the voltage it started at")
    func chargeThenDischarge() {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        rc.source.toggle()
        rc.advance(1)
        let peak = rc.volts
        rc.source.toggle()
        rc.advance(0.5)
        #expect(abs(rc.volts - peak * exp(-0.5)) < 1e-6)
    }

    @Test("A settled node stops asking for time steps")
    func settles() {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        #expect(!rc.engine.hasTimingNetworks)           // 0 V, source LOW
        rc.source.toggle()
        rc.advance(0)
        #expect(rc.engine.hasTimingNetworks)
        rc.advance(10)
        #expect(!rc.engine.hasTimingNetworks)
        #expect(rc.volts > 4.99)
    }

    @Test("Editing R or C changes the time constant and keeps the charge")
    func valueEdit() {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        rc.source.toggle()
        rc.advance(1)
        let before = rc.volts
        rc.resistor.setResistance(20, unit: .kilohms)
        rc.advance(0)
        #expect(rc.volts == before)
        rc.advance(2) // tau is now 2 s
        #expect(abs(rc.volts - (5 + (before - 5) * exp(-1.0))) < 1e-6)
    }

    @Test("Two resistors to +5 V and ground make a divider with its Thévenin time constant")
    func divider() {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        let high = WorkbenchPower(.fiveVolts)
        let lower = Resistor()
        lower.setResistance(10, unit: .kilohms)
        rc.engine.addComponent(high)
        rc.engine.addComponent(lower)
        rc.node.connect(lower.pins[1]!)
        rc.wire([high.pins[1]!, lower.pins[2]!])
        // The switch stays LOW, so it is a second path to ground: 5 V·10k/(20k) never applies;
        // the +5 V resistor and the LOW switch resistor divide to 2.5 V.
        rc.advance(0)
        rc.advance(5) // tau = 100 µF · 5 kΩ = 0.5 s
        #expect(abs(rc.volts - 2.5) < 1e-3)
        #expect(abs(rc.volts - 2.5 * (1 - exp(-10.0))) < 1e-6)
    }

    @Test("An undriven source leaves the capacitor holding its charge")
    func openSource() {
        let engine = SimulationEngine()
        let resistor = Resistor(), capacitor = Capacitor(.polarized), ground = WorkbenchPower(.ground)
        let floating = WorkbenchLED() // a pin that drives nothing
        for part in [resistor, capacitor, ground, floating] as [any LogicComponent] { engine.addComponent(part) }
        func wire(_ pins: [Pin]) {
            let net = Net(name: "Wire")
            for pin in pins { net.connect(pin) }
            engine.addNet(net)
        }
        let node = Net(name: "Node")
        node.connect(resistor.pins[2]!); node.connect(capacitor.pins[1]!)
        engine.addNet(node)
        wire([resistor.pins[1]!, floating.pins[1]!])
        wire([ground.pins[1]!, capacitor.pins[2]!])
        _ = engine.advanceTime(by: 0)
        capacitor.voltage = 3
        _ = engine.advanceTime(by: 100)
        #expect(engine.timingVoltage(on: node) == 3)
        #expect(!engine.hasTimingNetworks)
    }

    @Test("A source contact charges when closed and holds voltage when open")
    func sourceContact() {
        let contact = MechanicalSwitch()
        let rc = Circuit(kiloohms: 10, capacitance: 100, sourceContact: contact)
        rc.source.toggle()
        rc.advance(rc.tau)
        #expect(rc.volts == 0)
        contact.setPressed(true)
        rc.advance(rc.tau)
        let charged = rc.volts
        #expect(abs(charged - 5 * (1 - exp(-1.0))) < 1e-6)
        contact.setPressed(false)
        rc.source.toggle()
        rc.advance(10 * rc.tau)
        #expect(rc.volts == charged)
        #expect(!rc.engine.hasTimingNetworks)
        contact.setPressed(true)
        rc.advance(0)
        #expect(rc.volts == charged)
        rc.advance(rc.tau)
        #expect(abs(rc.volts - charged * exp(-1.0)) < 1e-6)
    }

    @Test("A ground return contact suspends voltage readings until physical ground is restored")
    func groundReturnContact() {
        let contact = MechanicalSwitch()
        let rc = Circuit(kiloohms: 10, capacitance: 100, returnContact: contact)
        rc.source.toggle()
        rc.advance(rc.tau)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
        #expect(!rc.engine.hasTimingNetworks)

        contact.setPressed(true)
        rc.advance(0)
        #expect(rc.volts == 0)
        rc.advance(rc.tau)
        let charged = rc.volts
        #expect(abs(charged - 5 * (1 - exp(-1.0))) < 1e-6)

        contact.setPressed(false)
        rc.source.toggle()
        rc.advance(10 * rc.tau)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
        #expect(rc.capacitor.voltage == charged)
        #expect(!rc.engine.hasTimingNetworks)

        contact.setPressed(true)
        rc.advance(0)
        #expect(rc.volts == charged)
        rc.advance(rc.tau)
        #expect(abs(rc.volts - charged * exp(-1.0)) < 1e-6)
    }

    @Test("A closed contact to an ordinary LOW does not establish a ground return")
    func logicLowReturn() {
        let contact = MechanicalSwitch()
        contact.setPressed(true)
        let rc = Circuit(kiloohms: 10, capacitance: 100, returnContact: contact, returnToLogicLow: true)
        rc.source.toggle()
        rc.advance(rc.tau)
        #expect(rc.capacitor.pins[2]!.strongState == .low)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
        #expect(!rc.engine.hasTimingNetworks)
    }

    @Test("Contention in any resistor leg suspends the waveform and preserves the recovery voltage",
          arguments: [false, true])
    func contendedSource(addDefiniteLeg: Bool) throws {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        let opposing = Pin(number: 1, name: "Opposing driver", direction: .output)
        let sourceNet = try #require(rc.engine.nets.first { $0.pins.contains { $0 === rc.source.pins[1]! } })
        sourceNet.connect(opposing)
        if addDefiniteLeg {
            let resistor = Resistor()
            resistor.setResistance(10, unit: .kilohms)
            rc.engine.addComponent(resistor)
            rc.node.connect(resistor.pins[1]!)
            let groundNet = try #require(rc.engine.nets.first { $0.pins.contains { $0 === rc.ground.pins[1]! } })
            groundNet.connect(resistor.pins[2]!)
        }
        rc.source.toggle()
        rc.advance(rc.tau)
        let charged = rc.volts
        #expect(charged > 0)
        opposing.drive(.low)
        rc.advance(10 * rc.tau)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
        #expect(rc.engine.timingVoltageIsUndefined(on: rc.node))
        #expect(rc.capacitor.voltage == charged)
        #expect(!rc.engine.hasTimingNetworks)

        opposing.drive(.highImpedance)
        rc.advance(0)
        #expect(!rc.engine.timingVoltageIsUndefined(on: rc.node))
        #expect(rc.volts == charged)
        let target = addDefiniteLeg ? 2.5 : 5.0
        let tau = addDefiniteLeg ? rc.tau / 2 : rc.tau
        rc.advance(tau)
        #expect(abs(rc.volts - (target + (charged - target) * exp(-1.0))) < 1e-6)
    }

    @Test("Extra loads on the node are rejected")
    func extraLoad() {
        let rc = Circuit(kiloohms: 10, capacitance: 100)
        let led = WorkbenchLED()
        rc.engine.addComponent(led)
        rc.node.connect(led.pins[1]!)
        rc.advance(0)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
    }
}
