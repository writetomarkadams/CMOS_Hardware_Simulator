import Testing
@testable import CMOS4000Simulator

@MainActor
struct ClockSampleDistributionTests {
    private struct LegacyObservation: Equatable {
        let level: LogicState
        let drivers: [ObjectIdentifier: ClockDriveObservation]

        init(_ pin: Pin) {
            level = pin.state
            drivers = pin.clockDriveObservations
        }
    }

    private final class Probe: LogicComponent {
        let input = Pin(number: 1, name: "Clock", direction: .input)
        var pins: [Int: Pin] { [1: input] }
        var legacy: [LegacyObservation] = []
        var shared: [SharedClockSample] = []

        init() { input.tracksClockProvenance = true }

        func evaluate() {
            let observation = LegacyObservation(input)
            if legacy.last != observation { legacy.append(observation) }
            if let sample = input.sharedClockSample, shared.last != sample { shared.append(sample) }
        }

        func verifyTrace() {
            #expect(legacy.map(\.level) == shared.map(\.level))
            #expect(legacy.map(\.drivers) == shared.map(\.driveObservations))
        }
    }

    private final class Publisher: LogicComponent {
        let output = Pin(number: 1, name: "Derived", direction: .output)
        var pins: [Int: Pin] { [1: output] }
        var pending = 0

        func evaluate() {
            guard pending > 0 else { return }
            pending -= 1
            output.publishClockDrive(.undefined)
        }
    }

    private func wire(_ engine: SimulationEngine, _ pins: [Pin], name: String = "Clock") -> Net {
        let net = Net(name: name)
        for pin in pins { net.connect(pin) }
        engine.addNet(net)
        return net
    }

    @Test func matchesLegacyObservationStreamAndSharesOnlyWithinAnIsland() throws {
        let engine = SimulationEngine()
        let a = Probe()
        let b = Probe()
        let independent = Probe()
        for probe in [a, b, independent] { engine.addComponent(probe) }

        let source = Pin(number: 1, name: "Source", direction: .output)
        let contender = Pin(number: 2, name: "Contender", direction: .output)
        let pull = Pin(number: 3, name: "Pull", direction: .output, isWeakDriver: true)
        let other = Pin(number: 1, name: "Source", direction: .output)
        _ = wire(engine, [source, contender, pull, a.input, b.input])
        _ = wire(engine, [other, independent.input])
        func settle() {
            #expect(engine.settle())
            #expect(a.input.sharedClockSample == b.input.sharedClockSample)
        }

        settle()                             // Z with floating driver provenance
        pull.publishClockDrive(.high)
        settle()                             // weak HIGH
        source.drive(.low)
        settle()                             // strong LOW
        source.publishClockDrive(.low)
        pull.publishClockDrive(.low)
        settle()                             // definite same-symbol and masked weak
        contender.drive(.high)
        settle()                             // strong contention X
        let contention = try #require(a.shared.last)
        pull.publishClockDrive(.high)
        settle()                             // masked weak still invisible
        #expect(a.shared.last == contention)
        contender.publishClockDrive(.high)
        settle()                             // new X publication at winning tier
        contender.drive(.highImpedance)
        source.drive(.highImpedance)
        settle()                             // recovery to weak HIGH
        pull.drive(.highImpedance)
        settle()                             // Z
        source.publishClockDrive(.highImpedance)
        settle()                             // new floating publication
        settle()
        a.verifyTrace()
        b.verifyTrace()
        independent.verifyTrace()
        #expect(a.shared.map(\.level) == [.highImpedance, .high, .low, .undefined, .undefined, .high, .highImpedance, .highImpedance])
        #expect(a.shared.map(\.id.ordinal) == Array(1...8))
        #expect(independent.shared.count == 1)
        #expect(a.shared[0].id.stream != independent.shared[0].id.stream)
        #expect(contention.driveObservations[ObjectIdentifier(contender)]?.publication == 0)
        #expect(a.shared[4].driveObservations[ObjectIdentifier(contender)]?.publication == 1)
    }

    @Test(arguments: [false, true])
    func derivedMetadataPublishesAcrossEvaluationPasses(reverse: Bool) throws {
        let engine = SimulationEngine()
        let source = Publisher()
        let a = Probe()
        let b = Probe()
        source.output.drive(.undefined)
        let components: [any LogicComponent] = [source, a, b]
        for component in reverse ? Array(components.reversed()) : components { engine.addComponent(component) }
        _ = wire(engine, [source.output, a.input, b.input])

        #expect(engine.settle())
        let original = try #require(a.shared.last)
        // No simulated time advances. Each explicit publication requires its
        // own resolution boundary even though no output symbol changes.
        source.pending = 2
        #expect(engine.settle())
        #expect(a.shared == b.shared)
        #expect(a.shared.map(\.id.ordinal) == [1, 2, 3])
        #expect(a.shared.map(\.level) == [.undefined, .undefined, .undefined])
        #expect(original.driveObservations[ObjectIdentifier(source.output)]?.publication == 0)
        #expect(a.shared.last?.driveObservations[ObjectIdentifier(source.output)]?.publication == 2)
        #expect(engine.settle())
        #expect(a.shared.count == 3)
        a.verifyTrace()
        b.verifyTrace()
    }

    @Test func switchMergeAndSplitRetireOldStreamsWithoutProvisionalSamples() throws {
        let engine = SimulationEngine()
        let contact = MechanicalSwitch()
        let source = Pin(number: 1, name: "Source", direction: .output)
        let a = Probe()
        let b = Probe()
        for component in [contact as any LogicComponent, a, b] { engine.addComponent(component) }
        source.drive(.low)
        _ = wire(engine, [source, a.input, contact.pins[1]!])
        _ = wire(engine, [b.input, contact.pins[2]!])
        #expect(engine.settle())
        let firstA = try #require(a.shared.last)
        let firstB = try #require(b.shared.last)
        #expect(firstA.id.stream != firstB.id.stream)
        #expect(firstB.level == .highImpedance)

        contact.setPressed(true)
        #expect(engine.settle())
        let joined = try #require(b.shared.last)
        #expect(a.shared.last == joined)
        #expect(joined.id.ordinal == 1 && joined.level == .low)
        #expect(joined.id.stream != firstA.id.stream && joined.id.stream != firstB.id.stream)
        for _ in 0..<4 { #expect(engine.settle()) }
        #expect(a.shared.count == 2 && b.shared.count == 2)

        contact.setPressed(false)
        #expect(engine.settle())
        let splitA = try #require(a.shared.last)
        let splitB = try #require(b.shared.last)
        #expect(splitA.id.stream != firstA.id.stream && splitA.id.stream != joined.id.stream)
        #expect(splitB.id.stream != firstB.id.stream && splitB.id.stream != joined.id.stream)
        #expect(splitA.id.stream != splitB.id.stream)
        #expect(splitA.id.ordinal == 1 && splitB.id.ordinal == 1)
        #expect(splitA.level == .low && splitB.level == .highImpedance)
        #expect(a.legacy.map(\.level) == [.low])
        #expect(b.legacy.map(\.level) == [.highImpedance, .low, .highImpedance])
    }

    @Test func workbenchRebuildPreservesEquivalentSampleAndRewireKeepsLegacyEdge() throws {
        let bench = Workbench(timeSource: { 0 })
        let low = WorkbenchSwitch()
        let high = WorkbenchSwitch()
        let reset = WorkbenchSwitch()
        let counter = CD4510()
        bench.add("LOW", component: low)
        bench.add("HIGH", component: high)
        bench.add("Counter", component: counter)
        bench.add("RESET", component: reset)
        bench.setPowerMode(.automatic)
        bench.toggle(high)
        bench.toggle(reset)
        func connect(_ index: Int, _ number: Int, to pin: Int) {
            bench.select(WorkbenchTerminal(partID: bench.parts[index].id, pinNumber: number))
            bench.select(WorkbenchTerminal(partID: bench.parts[2].id, pinNumber: pin))
        }
        for pin in [1, 5] { connect(0, 1, to: pin) }
        connect(1, 1, to: 10)
        connect(3, 1, to: 9)
        connect(0, 1, to: 15)
        bench.toggle(reset)
        let input = counter.pins[15]!
        let original = try #require(input.sharedClockSample)
        #expect(original.level == .low && counter.count == 0)

        bench.add("Unrelated part", component: LED3mm())
        #expect(input.sharedClockSample == original)
        let oldWire = try #require(bench.wires.last)
        bench.removeWire(oldWire.id)
        let floating = try #require(input.sharedClockSample)
        #expect(floating.level == .highImpedance && floating.id.stream != original.id.stream)
        connect(1, 1, to: 15)
        let rewired = try #require(input.sharedClockSample)
        #expect(rewired.level == .high && rewired.id.stream != floating.id.stream)
        // The legacy LOW -> Z -> HIGH trace contains exactly one possible
        // rise, no matter which binary level was seen while floating.
        #expect(counter.count == 1)
    }

    @Test(arguments: [LogicState.low, .high, .undefined, .highImpedance])
    func restoringPowerSeedsReceiverWithoutRepublishingForPeer(level: LogicState) throws {
        let engine = SimulationEngine()
        let chip = CD4510()
        let peer = Probe()
        let supply = WorkbenchPower(.fiveVolts)
        let ground = WorkbenchPower(.ground)
        let clock = Pin(number: 1, name: "Source", direction: .output)
        let input = chip.pins[15]!
        engine.addComponent(chip)
        engine.addComponent(peer)
        let supplyPin = supply.pins[1]!
        _ = wire(engine, [supplyPin, chip.pins[16]!])
        _ = wire(engine, [ground.pins[1]!, chip.pins[8]!, chip.pins[1]!, chip.pins[5]!])
        let up = Pin(number: 1, name: "Up", direction: .output)
        up.drive(.high)
        _ = wire(engine, [up, chip.pins[10]!])
        let reset = Pin(number: 1, name: "Reset", direction: .output)
        reset.drive(.high)
        _ = wire(engine, [reset, chip.pins[9]!])
        _ = wire(engine, [clock, input, peer.input])

        clock.drive(.low)
        #expect(engine.settle())
        #expect(chip.count == 0)
        supplyPin.drive(.highImpedance)
        clock.drive(level)
        #expect(engine.settle())
        let outage = try #require(input.sharedClockSample)
        #expect(input.clockSamplePowerEpoch == 1 && peer.input.clockSamplePowerEpoch == 0)
        #expect(engine.settle())
        #expect(input.clockSamplePowerEpoch == 1)

        supplyPin.drive(.high)
        #expect(engine.settle())
        #expect(chip.count == 0)
        #expect(input.sharedClockSample == outage && peer.input.sharedClockSample == outage)
        #expect(input.clockSamplePowerEpoch == 1)
        reset.drive(.low)
        #expect(engine.settle())
        #expect(chip.count == 0)
        clock.drive(.low)
        #expect(engine.settle())
        #expect(chip.count == 0)
        clock.drive(.high)
        #expect(engine.settle())
        #expect(chip.count == 1)
    }

    @Test func unwiredDirectAndLateAttachedInputsUseFinalObservations() throws {
        let direct = Probe().input
        direct.receive(.low)
        let first = direct.sampleDirectClockInput()
        #expect(direct.sampleDirectClockInput() == first)
        direct.receive(.high)
        let second = direct.sampleDirectClockInput()
        #expect(second.level == .high && second.id.ordinal == 2)
        #expect(first.id.stream == second.id.stream)
        #expect(first.level == .low)

        let engine = SimulationEngine()
        let a = Probe()
        let b = Probe()
        engine.addComponent(a)
        engine.addComponent(b)
        let source = Pin(number: 1, name: "Source", direction: .output)
        source.drive(.high)
        let net = wire(engine, [source, a.input])
        #expect(engine.settle())
        let unwired = try #require(b.shared.last)
        let wired = try #require(a.shared.last)
        #expect(unwired.level == .highImpedance && unwired.id.stream != wired.id.stream)

        net.connect(b.input)
        #expect(engine.settle())
        let attached = try #require(b.shared.last)
        #expect(a.shared.last == attached)
        #expect(attached.level == .high && attached.id.ordinal == 1)
        #expect(attached.id.stream != wired.id.stream && attached.id.stream != unwired.id.stream)
        #expect(engine.settle())
        #expect(b.shared.count == 2)
    }

    @Test func captureUsesDCOverrideWithoutPublishingProvisionalDigitalLevel() throws {
        let engine = SimulationEngine()
        let probe = Probe()
        let led = LED3mm()
        let resistor = Resistor()
        let supply = WorkbenchPower(.fiveVolts)
        let ground = WorkbenchPower(.ground)
        for component in [probe as any LogicComponent, led, resistor, supply, ground] {
            engine.addComponent(component)
        }
        _ = wire(engine, [supply.pins[1]!, resistor.pins[1]!])
        let node = wire(engine, [resistor.pins[2]!, led.pins[2]!, probe.input])
        _ = wire(engine, [led.pins[1]!, ground.pins[1]!])
        #expect(engine.settle())
        let voltage = try #require(node.dcVoltage)
        let expected: LogicState = voltage <= 0.8 ? .low : voltage >= 2 ? .high : .undefined
        #expect(probe.shared.map(\.level) == [expected])
        #expect(probe.shared.last?.driveObservations.isEmpty == true)
        #expect(engine.settle())
        #expect(probe.shared.count == 1)
        probe.verifyTrace()
    }
}
