import Testing
@testable import CMOS4000Simulator

struct TimingSystemTests {
    @Test("NetTopology answers net, rail, resistor and exclusivity questions")
    func topology() {
        let engine = SimulationEngine()
        let vcc = WorkbenchPower(.fiveVolts)
        let gnd = WorkbenchPower(.ground)
        let resistor = Resistor()
        let stray = Resistor()
        for part: any LogicComponent in [vcc, gnd, resistor, stray] { engine.addComponent(part) }
        let top = Net(name: "Top")
        let bottom = Net(name: "Bottom")
        for pin in [vcc.pins[1]!, resistor.pins[1]!] { top.connect(pin) }
        for pin in [gnd.pins[1]!, resistor.pins[2]!] { bottom.connect(pin) }
        engine.addNet(top)
        engine.addNet(bottom)
        engine.settle()

        let topology = NetTopology(nets: engine.nets)
        #expect(topology.net(resistor.pins[1]!) === top)
        #expect(topology.net(stray.pins[1]!) == nil)
        #expect(topology.same(vcc.pins[1]!, resistor.pins[1]!))
        #expect(!topology.same(resistor.pins[1]!, resistor.pins[2]!))
        #expect(!topology.same(stray.pins[1]!, stray.pins[2]!))
        #expect(topology.rail(resistor.pins[1]!, .fiveVolts))
        #expect(!topology.rail(resistor.pins[1]!, .ground))
        #expect(topology.rail(resistor.pins[2]!, .ground))
        #expect(!topology.rail(stray.pins[1]!, .ground))
        #expect(topology.opposite(resistor, vcc.pins[1]!) === resistor.pins[2]!)
        #expect(topology.opposite(resistor, gnd.pins[1]!) === resistor.pins[1]!)
        #expect(topology.opposite(stray, vcc.pins[1]!) == nil)
        #expect(topology.only(top, [vcc.pins[1]!, resistor.pins[1]!]))
        #expect(!topology.only(top, [vcc.pins[1]!]))
        #expect(!topology.only(nil, []))
    }

    @Test("Both RC systems run in one engine and report timing networks and voltages")
    func engineRegistersBothSystems() {
        let engine = SimulationEngine()
        #expect(!engine.hasTimingNetworks)
        let circuit = SupplyCoupledResetTests.Circuit()
        circuit.advance(0.25)
        #expect(circuit.engine.hasTimingNetworks)
        #expect(circuit.engine.timingVoltage(on: circuit.node) != nil)
        #expect(circuit.engine.timingVoltage(on: Net(name: "Unrelated")) == nil)
    }

    @Test("Timing diagnostics come from any component that reports them")
    func diagnostics() {
        let components: [any TimingDiagnosing] = [NE555(), CD40106()]
        #expect(components.allSatisfy { $0.timingIssue == nil })
    }
}
