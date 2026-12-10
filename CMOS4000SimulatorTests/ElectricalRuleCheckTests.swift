import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ElectricalRuleCheckTests {
    private func pin(_ part: Int, _ number: Int = 1) -> WorkbenchTerminal {
        .init(partID: part, pinNumber: number)
    }

    private func wire(_ bench: Workbench, _ first: WorkbenchTerminal, _ second: WorkbenchTerminal) {
        bench.select(first)
        bench.select(second)
    }

    func encoderBiasFixture(bias: PowerRail?) throws -> Workbench {
        let bench = Workbench(timeSource: { 0 })
        func add(_ name: String, _ component: any LogicComponent, id: Int, x: Double, y: Double) {
            bench.add(name, component: component)
            bench.placeNewPart(id, at: CGPoint(x: x, y: y))
        }
        add("CD40106", CD40106(), id: 1, x: 520, y: 220)
        add("Rotary Encoder", RotaryEncoder(), id: 2, x: 180, y: 220)
        add("C_Small", Capacitor(.small), id: 3, x: 340, y: 350)
        add("GND", WorkbenchPower(.ground), id: 4, x: 220, y: 460)
        add("+5V", WorkbenchPower(.fiveVolts), id: 5, x: 340, y: 70)
        wire(bench, pin(1), pin(2, RotaryEncoder.Terminal.a.rawValue))
        wire(bench, pin(1), pin(3))
        wire(bench, pin(2, RotaryEncoder.Terminal.common.rawValue), pin(4))
        wire(bench, pin(3, 2), pin(4))
        for number in [3, 5, 9, 11] { wire(bench, pin(1, number), pin(4)) }
        wire(bench, pin(1, 13), pin(1))
        #expect(bench.placeNetLabel("ENC_A", at: .terminal(pin(1))))
        if let bias {
            let pull = Resistor()
            add("Resistor", pull, id: 6, x: 340, y: 150)
            bench.setResistance(10, unit: .kilohms, for: pull)
            wire(bench, pin(6), pin(bias == .fiveVolts ? 5 : 4))
            wire(bench, pin(6, 2), pin(1))
        }
        return bench
    }

    @Test func encoderWithoutBiasWarnsOnceAndDoesNotChangeState() throws {
        let bench = try encoderBiasFixture(bias: nil)
        #expect(bench.assignScopeProbe(.netPin(pin(1)), to: 0))
        let encoder = try #require(bench.parts.first { $0.id == 2 }?.component as? RotaryEncoder)
        let archive = try WorkbenchArchive(bench: bench).encoded()
        let revision = bench.circuitRevision
        let readings = bench.readings
        let time = bench.servicedTime
        let shaftStep = encoder.shaftStep
        let undo = bench.canUndo
        let redo = bench.canRedo
        let scopeRevision = bench.scope.revision
        let samples = bench.scope.displayedSamples(channel: 0)
        let findings = bench.checkCircuit()
        let finding = try #require(findings.first)
        #expect(findings.count == 1)
        #expect(finding.id.rule == "contact-missing-bias" && finding.severity == .warning)
        #expect(finding.target == .pin(pin(1)))
        #expect(finding.location.contains("A1 (1)") && finding.suggestion.contains("ENC_A"))
        #expect(bench.checkCircuit() == findings)
        #expect(try WorkbenchArchive(bench: bench).encoded() == archive)
        #expect(bench.circuitRevision == revision && bench.canUndo == undo && bench.canRedo == redo)
        #expect(bench.servicedTime == time && bench.readings == readings && encoder.shaftStep == shaftStep)
        #expect(bench.scope.revision == scopeRevision && bench.scope.displayedSamples(channel: 0) == samples)

        bench.rotateEncoder(encoder, by: 1)
        bench.serviceSimulation(until: 0.006)
        #expect(bench.readings[pin(1)] == .low)
        #expect(bench.checkCircuit().map(\.id) == [finding.id])
    }

    @Test(arguments: [PowerRail.fiveVolts, .ground])
    func encoderWithValidBiasIsAccepted(bias: PowerRail) throws {
        let bench = try encoderBiasFixture(bias: bias)
        #expect(bench.checkCircuit().isEmpty)
    }

    @Test(arguments: [PowerRail.fiveVolts, .ground])
    func incompleteResistorPathsKeepWarningAndReconnectCleanly(bias: PowerRail) throws {
        let bench = try encoderBiasFixture(bias: nil)
        let warning = try #require(bench.checkCircuit().first)
        #expect(warning.id.rule == "contact-missing-bias")
        let pull = Resistor()
        bench.add("Resistor", component: pull)
        bench.setResistance(10, unit: .kilohms, for: pull)
        let rail = pin(bias == .fiveVolts ? 5 : 4)
        wire(bench, pin(6), rail)
        #expect(bench.checkCircuit().map(\.id) == [warning.id])
        let supplyWire = try #require(bench.wires.last?.id)
        wire(bench, pin(6, 2), pin(1))
        #expect(bench.checkCircuit().isEmpty)
        bench.removeWire(supplyWire)
        #expect(bench.checkCircuit().map(\.id) == [warning.id])
        // A label creates a saved net, even if the label has no remote connection.
        #expect(bench.placeNetLabel("OPEN_END", at: .terminal(pin(6))))
        let archive = try WorkbenchArchive(bench: bench).encoded()
        let revision = bench.circuitRevision
        let readings = bench.readings
        let frontier = bench.servicedTime
        #expect(bench.checkCircuit().map(\.id) == [warning.id])
        #expect(try WorkbenchArchive(bench: bench).encoded() == archive)
        #expect(bench.circuitRevision == revision && bench.readings == readings && bench.servicedTime == frontier)
        wire(bench, pin(6), rail)
        #expect(bench.checkCircuit().isEmpty)
    }

    @Test func resistorToDefinedDriveOrAmbiguousRemotePathIsAccepted() throws {
        let bench = try encoderBiasFixture(bias: nil)
        bench.add("Resistor", component: Resistor())
        bench.add("Input switch", component: WorkbenchSwitch(showsValue: true))
        wire(bench, pin(6, 2), pin(1))
        #expect(bench.checkCircuit().map(\.id.rule) == ["contact-missing-bias"])
        wire(bench, pin(6), pin(7))
        #expect(bench.checkCircuit().isEmpty)
        let driverWire = try #require(bench.wires.last?.id)
        bench.removeWire(driverWire)
        bench.add("Connector", component: PinHeader(.two))
        wire(bench, pin(6), pin(8))
        #expect(bench.checkCircuit().isEmpty)
    }

    @Test func groundedContactWithReleasedOutputIsNotFlagged() throws {
        let bench = try encoderBiasFixture(bias: nil)
        bench.add("Oscillator", component: CXO_DIP8())
        wire(bench, pin(6), pin(4))
        wire(bench, pin(6, 5), pin(1))
        #expect(bench.readings[pin(6, 5)] == .highImpedance)
        #expect(bench.checkCircuit().isEmpty)
    }

    @Test func recognisedPowerOnResetIsAccepted() throws {
        let bench = Workbench(timeSource: { 0 })
        let chip = CD40106()
        bench.add("CD40106", component: chip)
        bench.add("C_Polarized", component: Capacitor(.polarized))
        bench.add("Resistor", component: Resistor())
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        wire(bench, pin(1), pin(2, 2))
        wire(bench, pin(1), pin(3))
        wire(bench, pin(3, 2), pin(4))
        wire(bench, pin(2), pin(5))
        #expect(bench.placeNetLabel("POR_RC", at: .terminal(pin(1))))
        let voltage = try #require(chip.analogInputs[1])
        #expect(voltage.isFinite)
        let findings = bench.checkCircuit()
        #expect(!findings.contains { $0.target == .pin(pin(1)) || $0.target == .net(pin(1)) })
        #expect(findings.contains { $0.id.rule == "unused-gate-input" && $0.target == .pin(pin(1, 13)) })
    }

    @Test func physicalRailsAndSupplyPolicyAreDistinctFromLogicLevels() throws {
        let bench = Workbench(timeSource: { 0 })
        let source = WorkbenchSwitch(showsValue: true)
        bench.add("Logic", component: source)
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("NOR/OR", component: CD4078B())
        bench.toggle(source)
        bench.setPowerMode(.explicit)
        wire(bench, pin(1), pin(4, 14))
        wire(bench, pin(2), pin(4, 7))
        #expect(bench.checkCircuit().contains { $0.id.rule == "supply" && $0.target == .pin(pin(4, 14)) })
        #expect(!bench.checkCircuit().contains { $0.id.rule == "rail-short" })
        wire(bench, pin(3), pin(2))
        let finding = try #require(bench.checkCircuit().first { $0.id.rule == "rail-short" })
        #expect(finding.severity == .error)
        #expect(finding.target == .net(pin(2)))
        #expect(bench.checkCircuit().contains { $0.id.rule == "contention" && $0.severity == .error })
        #expect(bench.checkCircuit() == bench.checkCircuit())
        bench.setPowerMode(.automatic)
        #expect(!bench.checkCircuit().contains { $0.id.rule == "supply" })
        #expect(bench.checkCircuit().contains { $0.id.rule == "rail-short" })
    }

    @Test func labelOnlyRailShortHasDeterministicNetAnchor() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("Supply", component: WorkbenchPower(.fiveVolts))
        #expect(bench.placeNetLabel("SUPPLY", at: .terminal(pin(2))))
        #expect(bench.placeNetLabel("SUPPLY", at: .terminal(pin(1))))
        let findings = bench.checkCircuit()
        #expect(findings.map(\.id) == [.init(rule: "rail-short", target: .net(pin(1)))])
        #expect(findings == bench.circuitDiagnosticSnapshot().findings())
    }

    @Test func labelOnlyInputsAndSingleLabelsUseElectricalEvidence() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Schmitt", component: CD40106())
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("Indicator", component: WorkbenchLED())
        wire(bench, pin(1, 8), pin(3))
        #expect(bench.checkCircuit().contains { $0.id.rule == "floating-input" && $0.target == .pin(pin(1, 9)) })
        #expect(bench.placeNetLabel("BUS", at: .terminal(pin(1, 1))))
        #expect(bench.placeNetLabel("BUS", at: .terminal(pin(1, 3))))
        #expect(bench.placeNetLabel("CHASSIS", at: .terminal(pin(2))))
        let findings = bench.checkCircuit()
        #expect(findings.filter { $0.id.rule == "undriven-input-net" }.map(\.target) == [.net(pin(1))])
        #expect(findings.contains { $0.id.rule == "unused-gate-input" && $0.target == .pin(pin(1, 5)) })
        #expect(!findings.contains { $0.target == .pin(pin(1, 2)) || $0.target == .pin(pin(2)) })
        #expect(bench.placeNetLabel("BUS", at: .terminal(pin(2))))
        #expect(!bench.checkCircuit().contains { $0.target == .net(pin(1)) })
        #expect(!bench.checkCircuit().contains { $0.target == .pin(pin(1, 1)) || $0.target == .pin(pin(1, 3)) })
    }

    @Test(arguments: [PowerRail.fiveVolts, .ground])
    func biasAndConditionalConnectionsDoNotBecomeFloatingFindings(rail: PowerRail) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Schmitt", component: CD40106())
        bench.add("Bias rail", component: WorkbenchPower(rail))
        bench.add("R", component: Resistor())
        bench.add("Open switch", component: MechanicalSwitch())
        bench.add("Released oscillator", component: CXO_DIP8())
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("Capacitor", component: Capacitor(.small))
        bench.add("Unclassified counter", component: CD4510())
        wire(bench, pin(2), pin(3))
        wire(bench, pin(3, 2), pin(1, 1))
        wire(bench, pin(4), pin(1, 3))
        wire(bench, pin(6), pin(5))
        wire(bench, pin(5, 5), pin(1, 5))
        let snapshot = bench.circuitDiagnosticSnapshot()
        #expect(snapshot.readings[pin(1)] == rail.level)
        #expect(snapshot.readings[pin(5, 5)] == .highImpedance)
        let ignored = Set([pin(1, 1), pin(1, 3), pin(1, 5), pin(7), pin(7, 2), pin(8, 15)])
        #expect(!bench.checkCircuit().contains {
            switch $0.target {
            case .pin(let terminal), .net(let terminal): return ignored.contains(terminal)
            default: return false
            }
        })
    }

    @Test func splitGateUsesImplicitPowerUntilSupplyUnitIsPlaced() {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.addNextUnit(for: .nand)
        #expect(!bench.checkCircuit().contains { $0.id.rule == "supply" })
        #expect(!bench.checkCircuit().contains { $0.target == .pin(pin(1, 12)) })
        bench.addUnit(MultiUnitChip.nand.powerUnit, kind: .nand, to: bench.packages(for: .nand).first)
        #expect(bench.checkCircuit().filter { $0.id.rule == "supply" }.count == 2)
    }

    @Test func snapshotAndCheckerLeaveArchiveSimulationAndScopeUntouched() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        bench.add("Clock", component: clock)
        bench.add("Schmitt", component: CD40106())
        wire(bench, pin(1), pin(2))
        #expect(bench.assignScopeProbe(.netPin(pin(1)), to: 0))
        bench.add("Extra gate", component: CD40106())
        bench.undo()
        bench.runClock(clock, hertz: 1)
        bench.serviceSimulation(until: 0.75)
        let revision = bench.circuitRevision
        let archive = try WorkbenchArchive(bench: bench).encoded()
        let frontier = bench.servicedTime
        let readings = bench.readings
        func electricalStates() -> [[LogicState]] {
            bench.parts.flatMap { part in
                part.pins.values.sorted { $0.number < $1.number }.map {
                    [$0.state, $0.strongState, $0.driveState]
                }
            }
        }
        let electrical = electricalStates()
        let undo = bench.canUndo
        let redo = bench.canRedo
        let scope = bench.scope
        let scopeSamples = scope.displayedSamples(channel: 0)
        let scopeRevision = scope.revision
        let scopeTime = scope.time
        let trigger = scope.triggerStatus
        let running = scope.running
        let capture = scope.completedCapture
        let pulseChannels = scope.pulseSeenChannels
        let snapshot = bench.circuitDiagnosticSnapshot()
        #expect(bench.checkCircuit() == snapshot.findings())
        #expect(bench.circuitRevision == revision)
        #expect(try WorkbenchArchive(bench: bench).encoded() == archive)
        #expect(bench.canUndo == undo && bench.canRedo == redo)
        #expect(bench.servicedTime == frontier && bench.readings == readings && electricalStates() == electrical)
        #expect(scope.displayedSamples(channel: 0) == scopeSamples)
        #expect(scope.completedCapture == capture && scope.pulseSeenChannels == pulseChannels)
        #expect(scope.revision == scopeRevision && scope.time == scopeTime && scope.triggerStatus == trigger && scope.running == running)
    }
}
