import Testing
@testable import CMOS4000Simulator

@MainActor
struct ArchivedCounterStartupTests {
    @Test func openingRippleCounterEstablishesDerivedClockAndPresetBeforeSampling() throws {
        let source = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        let units = CD4510(), tens = CD4510(), minutes = CD4510(), hours = CD4510()
        let detector = CD4081()
        func add(_ name: String, _ component: any LogicComponent) -> Int {
            source.add(name, component: component)
            return source.parts.last!.id
        }
        func wire(_ from: Int, _ output: Int, _ to: Int, _ input: Int) {
            source.select(WorkbenchTerminal(partID: from, pinNumber: output))
            source.select(WorkbenchTerminal(partID: to, pinNumber: input))
        }
        let ground = add("Ground", WorkbenchPower(.ground))
        let supply = add("+5 V", WorkbenchPower(.fiveVolts))
        let ticks = add("Clock", clock)
        let u = add("Seconds units", units)
        let t = add("Seconds tens", tens)
        let m = add("Minutes units", minutes)
        let h = add("Hours units", hours)
        let g = add("Rollover detector", detector)
        for id in [u, t, m, h] {
            for pin in [3, 5, 8, 9, 12, 13] { wire(ground, 1, id, pin) }
            for pin in [10, 16] { wire(supply, 1, id, pin) }
            wire(id == h ? supply : ground, 1, id, 4)
        }
        wire(ground, 1, g, 7)
        wire(supply, 1, g, 14)
        wire(ground, 1, u, 1)
        wire(ground, 1, m, 1)
        wire(ground, 1, h, 15)
        wire(ticks, 1, u, 15)
        wire(u, 7, t, 15)
        wire(t, 14, g, 12)
        wire(t, 11, g, 13)
        wire(g, 11, t, 1)
        wire(g, 11, m, 15)
        wire(u, 6, g, 1)
        wire(u, 11, g, 2)
        wire(g, 3, h, 1)

        let loaded = Workbench(timeSource: { 0 })
        try loaded.open(WorkbenchArchive(bench: source))
        func counter(_ id: Int) throws -> CD4510 {
            try #require(loaded.parts.first { $0.id == id }?.component as? CD4510)
        }
        let secondsUnits = try counter(u), secondsTens = try counter(t)
        let minuteUnits = try counter(m), hourUnits = try counter(h)
        #expect(loaded.isStable)
        #expect([secondsUnits.count, secondsTens.count, minuteUnits.count, hourUnits.count] == [0, 0, 0, 0])
        let restoredClock = try #require(loaded.parts.first { $0.id == ticks }?.component as? WorkbenchClock)
        loaded.runClock(restoredClock, hertz: 1)
        for second in 1...62 {
            loaded.serviceSimulation(until: Double(second))
            #expect(loaded.isStable && !loaded.clockIsBehind)
            #expect([secondsUnits.count, secondsTens.count, minuteUnits.count] ==
                    [second % 10, second % 60 / 10, second / 60])
        }
    }

    @Test func floatingInputsStillPropagateUncertaintyAfterStartupConverges() throws {
        let engine = SimulationEngine()
        engine.automaticallyPowerChips = true
        let preset = CD4510(), clocked = CD4510()
        let ground = WorkbenchPower(.ground), high = WorkbenchPower(.fiveVolts)
        let components: [any LogicComponent] = [preset, clocked, ground, high]
        for component in components { engine.addComponent(component) }
        func connect(_ pins: [Pin]) {
            let net = Net(name: "")
            for pin in pins { net.connect(pin) }
            engine.addNet(net)
        }
        connect([ground.pins[1]!] + [3, 5, 9, 12, 13, 15].map { preset.pins[$0]! }
                + [1, 5, 9].map { clocked.pins[$0]! })
        connect([high.pins[1]!, preset.pins[4]!, preset.pins[10]!, clocked.pins[10]!])

        #expect(engine.settle(establishingCounterInputs: true))
        #expect(preset.pins[1]!.state == .highImpedance && preset.count == nil)
        #expect(clocked.pins[15]!.state == .highImpedance && clocked.count == 0)
        clocked.pins[15]!.state = .high
        clocked.evaluate()
        #expect(clocked.count == nil)
    }
}
