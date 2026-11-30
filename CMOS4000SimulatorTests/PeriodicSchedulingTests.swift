import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct PeriodicSchedulingTests {
    private final class Clock: WorkbenchClock {
        var deliveries = 0
        var onDelivery: (() -> Void)?
        override func advance() {
            super.advance()
            deliveries += 1
            onDelivery?()
        }
    }

    private func wire(_ bench: Workbench, _ a: Int, _ pinA: Int, _ b: Int, _ pinB: Int) {
        bench.select(WorkbenchTerminal(partID: a, pinNumber: pinA))
        bench.select(WorkbenchTerminal(partID: b, pinNumber: pinB))
    }

    @Test(arguments: [false, true])
    func exactCoincidencePublishesBeforeSettling(reverse: Bool) {
        let bench = Workbench(timeSource: { 0 })
        let a = Clock(), b = Clock()
        let gate = CD4017(), reset = WorkbenchSwitch()
        bench.add("A", component: a)
        bench.add("B", component: b)
        bench.add("Gate", component: gate)
        bench.add("Reset", component: reset)
        wire(bench, 1, 1, 3, 14)
        wire(bench, 2, 1, 3, 13)
        wire(bench, 4, 1, 3, 15)
        bench.toggle(reset)
        bench.toggle(reset)
        for source in reverse ? [b, a] : [a, b] { bench.runClock(source, hertz: 1) }
        bench.serviceSimulation(until: 0.5)
        #expect(a.deliveries == 1 && b.deliveries == 1)
        #expect(gate.pins[3]!.driveState == .high)
        #expect(!bench.clockIsBehind)
        bench.serviceSimulation(until: 0.5)
        #expect(a.deliveries == 1 && b.deliveries == 1)
    }

    @Test func differentRatesMeetAtInclusiveHorizon() {
        let bench = Workbench(timeSource: { 0 })
        let a = Clock(), b = Clock()
        bench.runClock(a, hertz: 2)
        bench.runClock(b, hertz: 49)
        bench.serviceSimulation(until: 0.5.nextDown)
        #expect(a.deliveries == 1 && b.deliveries == 48)
        bench.serviceSimulation(until: 0.5)
        #expect(a.deliveries == 2 && b.deliveries == 49)
    }

    @Test func exactNeighborsWithSameDoubleProjectionStaySeparate() {
        let bench = Workbench(timeSource: { 0 })
        let a = Clock(), b = Clock()
        bench.runClock(a, hertz: 1)
        bench.serviceSimulation(until: 1e-17)
        bench.runClock(b, hertz: 1)
        bench.serviceSimulation(until: 0.5)
        #expect(a.deliveries == 1 && b.deliveries == 0)
        bench.serviceSimulation(until: 0.5.nextUp)
        #expect(a.deliveries == 1 && b.deliveries == 1)
    }

    @Test func groupCountBudgetRetainsAllPendingSources() {
        let bench = Workbench(timeSource: { 0 })
        let a = Clock(), b = Clock()
        bench.runClock(a, hertz: 1)
        bench.runClock(b, hertz: 1)
        bench.serviceSimulation(until: 2048.5)
        #expect(a.deliveries == 4096 && b.deliveries == 4096)
        #expect(bench.servicedTime == 2048)
        #expect(bench.clockIsBehind)
        bench.serviceSimulation(until: 2048.5)
        #expect(a.deliveries == 4097 && b.deliveries == 4097)
        #expect(!bench.clockIsBehind)
    }

    @Test func wallBudgetAppliesAfterTheWholeGroupAndEditKeepsFutureDeadline() {
        var wall = 0.0
        let bench = Workbench(timeSource: { wall })
        let a = Clock(), b = Clock()
        bench.add("A", component: a)
        bench.add("B", component: b)
        bench.runClock(a, hertz: 1)
        bench.runClock(b, hertz: 1)
        a.onDelivery = { wall = 0.75 }
        bench.serviceSimulation(until: 0.75)
        #expect(a.deliveries == 1 && b.deliveries == 1)
        #expect(bench.servicedTime == 0.5)
        bench.add("Input", component: WorkbenchSwitch())
        // An actual rebuild while wall time is ahead of the frontier.
        bench.add("Gate", component: CD4017())
        wire(bench, 3, 1, 4, 15)
        #expect(bench.servicedTime == 0.5)
        bench.serviceSimulation(until: 1)
        #expect(a.deliveries == 2 && b.deliveries == 2)
        #expect(bench.servicedTime == 1)
    }

    @Test func inclusiveExactDeadlineIgnoresItsRoundedProjection() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = Clock()
        bench.serviceSimulation(until: 1.0007)
        bench.runClock(clock, hertz: 1)

        let epoch = try LogicalClockTime(seconds: 0, numerator: 10007, denominator: 10000)
        let deadline = try PeriodicClockRate(numerator: 1, denominator: 1).deadline(after: epoch, edgeIndex: 1)
        #expect(deadline == (try LogicalClockTime(seconds: 0, numerator: 15007, denominator: 10000)))
        #expect(deadline.approximateSeconds == 1.5007000000000001)
        for _ in 0..<2 {
            bench.serviceSimulation(until: 1.5007)
            #expect(clock.deliveries == 1 && !bench.clockIsBehind)
            #expect(bench.servicedTime == 1.5007)
        }
    }

    @Test(arguments: [false, true])
    func mixedProjectedCollisionDoesNotHideEligibleLegacyWork(reverseRegistration: Bool) {
        let bench = Workbench(timeSource: { 0 })
        let exact = Clock(), legacy = Clock()
        for source in reverseRegistration ? [legacy, exact] : [exact, legacy] {
            bench.add("Clock", component: source)
        }
        bench.serviceSimulation(until: 1e-17)
        bench.runClock(exact, hertz: 1)
        bench.serviceSimulation(until: 1e-16)
        let rate = 1.0.nextUp
        #expect(1e-16 + 0.5 / rate == 0.5)
        bench.runClock(legacy, hertz: rate)
        for _ in 0..<2 {
            bench.serviceSimulation(until: 0.5)
            #expect(exact.deliveries == 0 && legacy.deliveries == 1)
            #expect(!bench.clockIsBehind)
        }
        bench.serviceSimulation(until: 0.5.nextUp)
        #expect(exact.deliveries == 1 && legacy.deliveries == 1)
    }

    @Test(arguments: [false, true])
    func eligibleExactAndLegacyProjectedTieRemainSeparate(reverse: Bool) {
        let bench = Workbench(timeSource: { 0 })
        let exact = Clock(), legacy = Clock()
        let observer = GroupObserver()
        bench.add("Observer", component: observer)
        exact.onDelivery = { observer.pending.append(0) }
        legacy.onDelivery = { observer.pending.append(1) }
        bench.serviceSimulation(until: 1)
        for source in reverse ? [legacy, exact] : [exact, legacy] {
            bench.runClock(source, hertz: source === exact ? 1 : 1.0.nextUp)
        }
        #expect(1 + 0.5 / 1.0.nextUp == 1.5)
        bench.serviceSimulation(until: 1.5)
        #expect(observer.groups == [[0], [1]])
        #expect(!bench.clockIsBehind)
    }

    @Test func exactRearmUsesTheLatestDeferredLegacyFrontier() {
        var wall = 0.0
        let bench = Workbench(timeSource: { wall })
        let legacy = Clock(), exact = Clock()
        bench.serviceSimulation(until: 1)
        bench.runClock(legacy, hertz: 1.0.nextUp)
        legacy.onDelivery = { wall += 0.02 }
        bench.serviceSimulation(until: 1.75)
        #expect(legacy.deliveries == 1 && bench.servicedTime == 1.5)
        legacy.onDelivery = nil
        bench.runClock(exact, hertz: 1)
        bench.serviceSimulation(until: 2.0.nextDown)
        #expect(exact.deliveries == 0)
        bench.serviceSimulation(until: 2)
        #expect(exact.deliveries == 1)
    }

    @Test func exactEligibilityAtUnrepresentableDecimalHorizons() {
        let bench = Workbench(timeSource: { 0 })
        let clock = Clock()
        bench.runClock(clock, hertz: 50_000)
        let edge = 0.00001
        bench.serviceSimulation(until: edge.nextDown)
        #expect(clock.deliveries == 0 && !bench.clockIsBehind)
        bench.serviceSimulation(until: edge.nextUp)
        #expect(clock.deliveries == 1 && !bench.clockIsBehind)
    }

    @Test func editDoesNotDrainAnExactFutureEdgeWithTheSameProjection() {
        let bench = Workbench(timeSource: { 0 })
        let a = Clock(), b = Clock()
        let load = WorkbenchLED()
        bench.add("A", component: a)
        bench.add("B", component: b)
        bench.add("Load", component: load)
        bench.runClock(a, hertz: 1)
        bench.serviceSimulation(until: 1e-17)
        bench.runClock(b, hertz: 1)
        bench.serviceSimulation(until: 0.5)
        wire(bench, 2, 1, 3, 1)
        #expect(a.deliveries == 1 && b.deliveries == 0)
        #expect(load.pins[1]?.state == .low)
        bench.serviceSimulation(until: 0.5.nextUp)
        #expect(b.deliveries == 1 && load.pins[1]?.state == .high)
    }

    @Test func rewiringKeepsTheDueEdgeOnThePreviousTopology() {
        let bench = Workbench(timeSource: { 0 })
        let clock = Clock(), gate = CD4017(), reset = WorkbenchSwitch()
        bench.add("Clock", component: clock)
        bench.add("Gate", component: gate)
        bench.add("Reset", component: reset)
        bench.add("Ground", component: WorkbenchPower(.ground))
        wire(bench, 3, 1, 2, 15)
        wire(bench, 4, 1, 2, 13)
        bench.toggle(reset)
        bench.toggle(reset)
        bench.serviceSimulation(until: 1.0007)
        bench.runClock(clock, hertz: 1)
        bench.serviceSimulation(until: 1.5007)
        wire(bench, 1, 1, 2, 14)
        #expect(clock.deliveries == 1)
        // Attaching to an already-HIGH pin is its own electrical observation.
        // The old edge must not be replayed when the horizon advances.
        let afterWiring = CD4017.outputPins.map { gate.pins[$0]!.driveState }
        bench.serviceSimulation(until: 1.5007.nextUp)
        #expect(clock.deliveries == 1)
        #expect(CD4017.outputPins.map { gate.pins[$0]!.driveState } == afterWiring)
        bench.toggle(reset)
        bench.toggle(reset)
        bench.serviceSimulation(until: 2.5007)
        #expect(clock.deliveries == 3)
        #expect(gate.pins[CD4017.outputPins[1]]!.driveState == .high)
    }

    @Test func wallBudgetRefusesWiringUntilDueWorkDrains() {
        var wall = 0.0
        let bench = Workbench(timeSource: { wall })
        let clock = Clock()
        bench.add("Clock", component: clock)
        bench.add("Load", component: WorkbenchLED())
        bench.serviceSimulation(until: 1)
        // The legacy period is below the Double spacing at this epoch.
        bench.runClock(clock, hertz: 1e17)
        clock.onDelivery = { wall += 0.02 }
        bench.serviceSimulation(until: 1)
        #expect(clock.deliveries == 1 && bench.clockIsBehind)
        wire(bench, 1, 1, 2, 1)
        #expect(clock.deliveries == 2 && bench.clockIsBehind && bench.wires.isEmpty)
        clock.onDelivery = nil
        bench.select(WorkbenchTerminal(partID: 2, pinNumber: 1))
        #expect(clock.deliveries > 2 && !bench.clockIsBehind && bench.wires.count == 1)
    }

    private final class GroupObserver: LogicComponent {
        let pins: [Int: Pin] = [:]
        var pending: [Int] = []
        var groups: [[Int]] = []
        func evaluate() {
            guard !pending.isEmpty else { return }
            groups.append(pending.sorted())
            pending.removeAll(keepingCapacity: true)
        }
    }

    @Test(arguments: [false, true])
    func integerCalendarOracle(reverse: Bool) {
        let bench = Workbench(timeSource: { 0 })
        let rates = [2, 49, 7, 49]
        let sources = rates.map { _ in Clock() }
        let observer = GroupObserver()
        bench.add("Observer", component: observer)
        for (id, clock) in sources.enumerated() {
            clock.onDelivery = { observer.pending.append(id) }
        }
        for id in reverse ? Array(rates.indices.reversed()) : Array(rates.indices) {
            bench.runClock(sources[id], hertz: Double(rates[id]))
        }
        let calendar = Dictionary(grouping: rates.enumerated().flatMap { id, rate in
            (1...(4 * rate)).map { (tick: $0 * 196 / (2 * rate), id: id) }
        }, by: \.tick)
        for (horizon, tick) in [(0.25, 49), (0.5, 98), (0.5, 98), (1, 196), (2, 392)] {
            bench.serviceSimulation(until: horizon)
            let expected = calendar.keys.filter { $0 <= tick }.sorted().map { calendar[$0]!.map(\.id).sorted() }
            #expect(observer.groups == expected && !bench.clockIsBehind)
        }
        #expect(observer.groups.count == 200)
        #expect(sources.map(\.deliveries) == [8, 196, 28, 196])
    }

    private func resetNetwork(crossing delay: Double) -> Workbench {
        let bench = Workbench(timeSource: { 0 })
        let capacitor = Capacitor(.polarized)
        let resistor = Resistor()
        resistor.setResistance(delay / (capacitor.farads * log(5 / CD40106.negativeThreshold)), unit: .ohms)
        bench.add("Supply", component: WorkbenchPower(.fiveVolts))
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("C", component: capacitor)
        bench.add("R", component: resistor)
        bench.add("Schmitt", component: CD40106())
        wire(bench, 1, 1, 3, 1)
        wire(bench, 2, 1, 4, 2)
        wire(bench, 3, 2, 4, 1)
        wire(bench, 3, 2, 5, 1)
        wire(bench, 5, 2, 5, 3)
        return bench
    }

    @Test(arguments: [-1e-6, 0, 1e-6])
    func resetThresholdBeforeAtAndAfterPeriodicEdge(offset: Double) {
        let bench = resetNetwork(crossing: 0.5 + offset)
        let counter = CD4017(), clock = Clock()
        bench.add("Counter", component: counter)
        bench.add("Clock", component: clock)
        wire(bench, 5, 4, 6, 15)
        wire(bench, 2, 1, 6, 13)
        wire(bench, 7, 1, 6, 14)
        bench.runClock(clock, hertz: 1)
        bench.serviceSimulation(until: 0.6)
        #expect(counter.pins[CD4017.outputPins[offset > 0 ? 0 : 1]]!.driveState == .high)
    }

    @Test func rcEnableArmsOscillatorAtTheCrossing() {
        let bench = resetNetwork(crossing: 0.5)
        let oscillator = CXO_DIP8()
        bench.add("CXO_DIP8", component: oscillator)
        wire(bench, 5, 2, 6, 1)
        bench.setClockFrequency(.init(value: 0.001, unit: .kilohertz), for: 6)
        #expect(oscillator.output.driveState == .highImpedance)
        bench.serviceSimulation(until: 1.01)
        #expect(oscillator.output.driveState == .high)
        bench.serviceSimulation(until: 1.51)
        #expect(oscillator.output.driveState == .low)
    }
}
