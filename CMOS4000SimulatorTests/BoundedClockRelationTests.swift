import Foundation
import Testing
@testable import CMOS4000Simulator

struct BoundedClockRelationTests {
    private static func stream(_ id: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-0000-0000-%012X", id))!
    }

    private static func sample(_ stream: UUID, _ ordinal: Int, _ symbol: LogicState) -> SharedClockSample {
        SharedClockSample(id: SharedClockSampleID(stream: stream, ordinal: UInt64(ordinal)),
                          level: symbol, driveObservations: [:])
    }

    private static func binding(_ stream: UUID, attachment: UInt64 = 0, power: UInt64 = 0,
                                powered: Bool = true) -> ClockRelationBinding {
        ClockRelationBinding(stream: stream, attachmentEpoch: attachment, powerEpoch: power, powered: powered)
    }

    private static func counter(_ id: Int, stream: UUID, falls: Bool = false) -> ClockRelationReceiver {
        let edge: ClockSampleTransition = falls ? .falling : .rising
        return ClockRelationReceiver(id: id, domain: 0...7, initial: 0, binding: binding(stream),
                                     rule: ClockRelationRule(step: { state, event in
            event == edge ? (state + 1) % 8 : state
        }, interval: { input, event in
            guard event == edge else { return input }
            return input.upperBound == 7 ? 0...7 : (input.lowerBound + 1)...(input.upperBound + 1)
        }))
    }

    private struct World: Hashable {
        var a = 0
        var b = 0
        var c = 0
        var left: Bool?
        var right: Bool?
    }

    /// Enumerates concrete signals directly from a truth table, without
    /// using the simulator's transition, projection or sample logic.
    private static func oracle(_ incoming: Set<World>, left: LogicState, right: LogicState? = nil) -> Set<World> {
        func completions(_ symbol: LogicState) -> [Bool] {
            switch symbol {
            case .low: [false]
            case .high: [true]
            default: [false, true]
            }
        }
        var result: Set<World> = []
        for prior in incoming {
            for x in completions(left) {
                for y in right.map(completions) ?? [x] {
                    var next = prior
                    if prior.left == false && x { next.a = (prior.a + 1) % 8 }
                    if (right == nil ? prior.left : prior.right) == false && y { next.b = (prior.b + 1) % 8 }
                    if prior.left == true && !x { next.c = (prior.c + 1) % 8 }
                    next.left = x
                    next.right = right == nil ? nil : y
                    result.insert(next)
                }
            }
        }
        return result
    }

    private static func rows(_ worlds: Set<World>, _ x: UUID, _ y: UUID) -> Set<ClockRelationRow> {
        Set(worlds.map { world in
            var bits: [UUID: Bool] = [:]
            bits[x] = world.left
            bits[y] = world.right
            return ClockRelationRow(states: [1: world.a, 2: world.b, 3: world.c], levels: bits)
        })
    }

    @Test(arguments: [false, true])
    func exhaustiveSharedAndIndependentClockHistories(independent: Bool) {
        let x = Self.stream(1)
        let y = Self.stream(2)
        let models = [Self.counter(1, stream: x), Self.counter(2, stream: independent ? y : x),
                      Self.counter(3, stream: x, falls: true)]
        let symbols: [LogicState] = [.low, .high, .undefined, .highImpedance]
        // Every three-boundary shared trace and every two-boundary pair of
        // independent traces, all preceded by a known LOW observation.
        let encodedTraces = independent ? 256 : 64
        for trace in 0..<encodedTraces {
            var worlds: Set<World> = [World()]
            var relation = BoundedClockRelations(groups: [0: models])
            var reverse = BoundedClockRelations(groups: [0: Array(models.reversed())])
            var digits = trace
            for ordinal in 1...(independent ? 3 : 4) {
                let left = ordinal == 1 ? .low : symbols[digits % 4]
                if ordinal > 1 { digits /= 4 }
                let right: LogicState? = independent ? (ordinal == 1 ? .low : symbols[digits % 4]) : nil
                if right != nil && ordinal > 1 { digits /= 4 }
                var boundary = ClockRelationBoundary(samples: [x: Self.sample(x, ordinal, left)])
                if let right { boundary.samples[y] = Self.sample(y, ordinal, right) }
                worlds = Self.oracle(worlds, left: left, right: right)
                relation.advance([0: boundary])
                reverse.advance([0: boundary])
                let expected = Self.rows(worlds, x, y)
                #expect(relation.exactRows(in: 0) == expected)
                #expect(reverse.exactRows(in: 0) == expected)
            }
        }
    }

    @Test func deliveryEpochsAndAsyncUpdatesDoNotReplayAnEdge() throws {
        let x = Self.stream(1)
        let y = Self.stream(2)
        let models = [Self.counter(1, stream: x), Self.counter(2, stream: x)]
        var relation = BoundedClockRelations(groups: [0: models])
        func apply(_ ordinal: Int, _ level: LogicState) {
            relation.advance([0: ClockRelationBoundary(samples: [x: Self.sample(x, ordinal, level)])])
        }
        apply(1, .low)
        apply(2, .high)
        let edge = try #require(relation.exactRows(in: 0))
        #expect(edge.first?.states == [1: 1, 2: 1])
        apply(2, .high)
        apply(1, .low)
        #expect(relation.exactRows(in: 0) == edge)
        #expect(relation.watermark(in: 0, stream: x)?.ordinal == 2)

        let control = ClockRelationControl(binding: Self.binding(x), rule: .replace(5))
        relation.advance([0: ClockRelationBoundary(controls: [1: control])])
        #expect(relation.exactRows(in: 0)?.first?.states == [1: 5, 2: 1])
        apply(2, .high)
        #expect(relation.exactRows(in: 0)?.first?.states == [1: 5, 2: 1])

        let off = Self.binding(x, power: 1, powered: false)
        relation.advance([0: ClockRelationBoundary(attachments: [1: .init(binding: off, replacement: 0...0)])])
        apply(3, .low)
        apply(4, .undefined)
        #expect(relation.exactRows(in: 0)?.count == 2)
        #expect(relation.projectedStates(in: 0, receiver: 1)?.unseeded.singleton(in: 0...7) == 0)
        #expect(relation.watermark(in: 0, receiver: 1) == nil)
        #expect(relation.watermark(in: 0, receiver: 2)?.sample.ordinal == 4)

        let awake = Self.binding(x, power: 1)
        relation.advance([0: ClockRelationBoundary(samples: [x: Self.sample(x, 3, .low)],
                                                   attachments: [1: .init(binding: awake)])])
        #expect(relation.projectedStates(in: 0, receiver: 1)?.unseeded.singleton(in: 0...7) == 0)
        apply(4, .undefined)
        #expect(relation.watermark(in: 0, receiver: 1) ==
            ClockRelationWatermark(binding: awake, sample: Self.sample(x, 4, .undefined).id))
        #expect(relation.exactRows(in: 0) == [
            ClockRelationRow(states: [1: 0, 2: 1], levels: [x: false]),
            ClockRelationRow(states: [1: 0, 2: 2], levels: [x: true])
        ])
        relation.advance([0: ClockRelationBoundary(attachments: [1: .init(binding: off, replacement: 7...7)],
                                                   controls: [1: control])])
        #expect(relation.projectedStates(in: 0, receiver: 1)?.singleton(in: 0...7) == 0)
        apply(5, .high)
        #expect(relation.exactRows(in: 0) == [
            ClockRelationRow(states: [1: 1, 2: 2], levels: [x: true]),
            ClockRelationRow(states: [1: 0, 2: 2], levels: [x: true])
        ])

        let rewire = Self.binding(y, attachment: 1, power: 1)
        relation.advance([0: ClockRelationBoundary(samples: [x: Self.sample(x, 6, .low),
                                                              y: Self.sample(y, 1, .low)],
                                                   attachments: [1: .init(binding: rewire, replacement: 0...0,
                                                                          earliestSampleOrdinal: 2)])])
        #expect(relation.watermark(in: 0, receiver: 1) == nil)
        relation.advance([0: .init(samples: [y: Self.sample(y, 2, .high)])])
        #expect(relation.watermark(in: 0, receiver: 1)?.binding == rewire)
        #expect(relation.exactRows(in: 0) == [ClockRelationRow(states: [1: 0, 2: 2], levels: [x: false, y: true])])
        apply(7, .high)
        #expect(relation.exactRows(in: 0) == [ClockRelationRow(states: [1: 0, 2: 3], levels: [x: true, y: true])])
    }

    @Test func invalidatedStateDomainsExpandOnlyWithinBudget() throws {
        let x = Self.stream(1)
        let off = Self.binding(x, power: 1, powered: false)
        let awake = Self.binding(x, power: 1)
        for highState in [7, 10_000] {
            let model = ClockRelationReceiver(id: 1, domain: 0...highState, initial: 0, binding: Self.binding(x))
            var relation = BoundedClockRelations(groups: [0: [model]])
            relation.advance([0: .init(samples: [x: Self.sample(x, 1, .low)])])
            relation.advance([0: .init(attachments: [1: .init(binding: off, replacement: model.domain)])])
            #expect(relation.watermark(in: 0, receiver: 1) == nil)
            if highState == 7 {
                #expect(relation.exactRows(in: 0) == Set((0...7).map {
                    ClockRelationRow(states: [1: $0], levels: [x: false])
                }))
            } else {
                #expect(relation.exactRows(in: 0) == nil)
                #expect(relation.diagnostics.widening[.candidates] == 1)
            }

            relation.advance([0: .init(samples: [x: Self.sample(x, 2, .high)],
                                       attachments: [1: .init(binding: awake)])])
            let lane = try #require(relation.projectedStates(in: 0, receiver: 1))
            #expect(lane.high == .domain)
            #expect(lane.low == .empty && lane.unseeded == .empty)
            relation.advance([0: .init(controls: [1: .init(binding: awake, rule: .replace(0))])])
            #expect(relation.exactRows(in: 0) == [ClockRelationRow(states: [1: 0], levels: [x: true])])
        }
    }

    @Test func exactMergeAndClockConditionedCoarseRecovery() {
        let x = Self.stream(1)
        let models = [Self.counter(1, stream: x), Self.counter(2, stream: x)]
        var exact = BoundedClockRelations(groups: [0: models])
        var bounded = BoundedClockRelations(groups: [0: models], limits: .init(rows: 1))
        let trace: [LogicState] = [.low, .undefined, .high]
        for (index, symbol) in trace.enumerated() {
            let boundary = ClockRelationBoundary(samples: [x: Self.sample(x, index + 1, symbol)])
            exact.advance([0: boundary])
            bounded.advance([0: boundary])
            if index == 1 {
                #expect(exact.exactRows(in: 0)?.count == 2)
                #expect(bounded.exactRows(in: 0) == nil)
                for id in [1, 2] {
                    let lane = bounded.projectedStates(in: 0, receiver: id)
                    #expect(lane?.low.singleton(in: 0...7) == 0)
                    #expect(lane?.high.singleton(in: 0...7) == 1)
                }
            }
        }
        let result: Set = [ClockRelationRow(states: [1: 1, 2: 1], levels: [x: true])]
        #expect(exact.exactRows(in: 0) == result)
        #expect(bounded.exactRows(in: 0) == result)
        #expect(bounded.diagnostics.widening == [.rows: 1])
    }

    @Test(arguments: [15, 16, 17])
    func receiverLimit(count: Int) {
        let x = Self.stream(1)
        let models = (1...count).map { Self.counter($0, stream: x) }
        var relation = BoundedClockRelations(groups: [0: models])
        relation.advance([0: .init(samples: [x: Self.sample(x, 1, .low)])])
        relation.advance([0: .init(samples: [x: Self.sample(x, 2, .undefined)])])
        #expect(relation.exactRows(in: 0)?.count == (count <= 16 ? 2 : nil))
        #expect((relation.diagnostics.widening[.receivers] != nil) == (count > 16))
        for receiver in models {
            let lane = relation.projectedStates(in: 0, receiver: receiver.id)
            #expect(lane?.low.singleton(in: 0...7) == 0)
            #expect(lane?.high.singleton(in: 0...7) == 1)
        }
    }

    @Test func exactRowsReachLimitAndCandidateExpansionIsPreflighted() {
        let models = (1...9).map { Self.counter($0, stream: Self.stream($0)) }
        func boundary(_ count: Int) -> ClockRelationBoundary {
            ClockRelationBoundary(samples: Dictionary(uniqueKeysWithValues: (1...count).map {
                let stream = Self.stream($0)
                return (stream, Self.sample(stream, 1, .undefined))
            }))
        }
        for (streams, rows) in [(5, 32), (6, 64), (7, 128), (8, 256), (9, 512)] {
            var relation = BoundedClockRelations(groups: [0: models])
            relation.advance([0: boundary(streams)])
            #expect(relation.retainedRows == (rows <= 64 ? rows : 0))
            if rows > 256 {
                #expect(relation.diagnostics.widening[.candidates] == 1)
                #expect(relation.diagnostics.candidates == 0)
            } else {
                #expect(relation.diagnostics.candidates == rows)
                #expect((relation.diagnostics.widening[.rows] != nil) == (rows > 64))
            }
            for receiver in models.prefix(streams) {
                let lane = relation.projectedStates(in: 0, receiver: receiver.id)
                #expect(lane?.low.singleton(in: 0...7) == 0)
                #expect(lane?.high.singleton(in: 0...7) == 0)
            }
        }
    }

    @Test func candidateBudgetCountsWorkEvenWhenSuccessorsMerge() {
        let clock = Self.stream(1)
        let independent = (2...4).map(Self.stream)
        let models = [ClockRelationReceiver(id: 1, domain: 0...127, initial: 0, binding: Self.binding(clock))] +
            independent.enumerated().map { Self.counter($0.offset + 2, stream: $0.element) }
        func populate() -> BoundedClockRelations {
            var relation = BoundedClockRelations(groups: [0: models])
            for ordinal in 1...13 {
                let pulse = ordinal % 2 == 0
                let weight = pulse ? 1 << (ordinal / 2 - 1) : 0
                let rule = ClockRelationRule(step: { state, event in
                    event == .rising ? min(127, state + weight) : state
                })
                relation.advance([0: .init(samples: [clock: Self.sample(clock, ordinal, pulse ? .undefined : .low)],
                                           controls: [1: .init(binding: Self.binding(clock), rule: rule)])])
            }
            return relation
        }
        for streamCount in 1...3 {
            var relation = populate()
            #expect(relation.retainedRows == 64)
            let samples = Dictionary(uniqueKeysWithValues: independent.prefix(streamCount).map {
                ($0, Self.sample($0, 1, .undefined))
            })
            relation.advance([0: .init(samples: samples, controls: [
                1: .init(binding: Self.binding(clock), rule: .replace(0))
            ])])
            if streamCount <= 2 {
                #expect(relation.retainedRows == 1 << streamCount)
                #expect(relation.diagnostics.evaluatedCandidates == 64 << streamCount)
            } else {
                #expect(relation.retainedRows == 0)
                #expect(relation.diagnostics.widening[.candidates] == 1)
                #expect(relation.diagnostics.evaluatedCandidates == 64)
            }
        }
    }

    @Test func intervalLimitCountsNormalizedFragmentsAndConservesFeasibleStates() throws {
        let x = Self.stream(1)
        let model = ClockRelationReceiver(id: 1, domain: -1...4_096, initial: 0, binding: Self.binding(x),
                                          rule: ClockRelationRule(step: { state, event in
            switch event {
            case .firstSample: state
            case .rising: -1
            case .falling: 0
            case .hold: state == -1 ? state : min(4_096, state + 2)
            }
        }))
        var relation = BoundedClockRelations(groups: [0: [model]], limits: .init(rows: 1))
        relation.advance([0: .init(samples: [x: Self.sample(x, 1, .low)])])
        for ordinal in 2...65 {
            relation.advance([0: .init(samples: [x: Self.sample(x, ordinal, .undefined)])])
            let lane = try #require(relation.projectedStates(in: 0, receiver: 1))
            if ordinal <= 64 {
                #expect(lane.fragments == ordinal)
            } else {
                #expect(relation.diagnostics.widening[.laneFragments] == 1)
                #expect(lane.fragments == 0)
            }
            #expect(lane.high.contains(-1, in: model.domain))
            #expect(lane.low.contains((ordinal - 1) * 2, in: model.domain))
            if ordinal >= 3 {
                for state in stride(from: 0, through: (ordinal - 3) * 2, by: 2) {
                    #expect(lane.low.contains(state, in: model.domain))
                }
            }
        }
        #expect(relation.diagnostics.laneFragments == 64)
        relation.advance([0: .init(samples: [x: Self.sample(x, 66, .low)], controls: [
            1: .init(binding: model.binding, rule: .replace(0))
        ])])
        #expect(relation.exactRows(in: 0) == [ClockRelationRow(states: [1: 0], levels: [x: false])])
    }

    private static func fill(groups count: Int, receivers: Int, reverse: Bool = false) -> BoundedClockRelations {
        let ids = reverse ? Array((1...count).reversed()) : Array(1...count)
        let setup = Dictionary(uniqueKeysWithValues: ids.map { id in
            let stream = Self.stream(id)
            let models = (1...receivers).map {
                ClockRelationReceiver(id: $0, domain: 0...127, initial: 0, binding: binding(stream))
            }
            return (id, reverse ? Array(models.reversed()) : models)
        })
        var relation = BoundedClockRelations(groups: setup)
        for ordinal in 1...13 {
            let pulse = ordinal % 2 == 0
            let weight = pulse ? 1 << (ordinal / 2 - 1) : 0
            let rule = ClockRelationRule(step: { state, event in
                event == .rising ? min(127, state + weight) : state
            }, interval: { interval, event in
                event == .rising ? min(127, interval.lowerBound + weight)...min(127, interval.upperBound + weight) : interval
            })
            let boundaries = Dictionary(uniqueKeysWithValues: ids.map { id in
                let stream = Self.stream(id)
                return (id, ClockRelationBoundary(samples: [stream: sample(stream, ordinal, pulse ? .undefined : .low)],
                                                  controls: Dictionary(uniqueKeysWithValues: (1...receivers).map {
                    ($0, ClockRelationControl(binding: binding(stream), rule: rule))
                })))
            })
            relation.advance(boundaries)
        }
        return relation
    }

    @Test func engineWideRowAndFragmentBudgetsAreDeterministic() throws {
        let belowRows = Self.fill(groups: 63, receivers: 1)
        let atRows = Self.fill(groups: 64, receivers: 1)
        let aboveRows = Self.fill(groups: 65, receivers: 1)
        #expect(belowRows.retainedRows == 4_032)
        #expect(atRows.retainedRows == 4_096)
        #expect(aboveRows.diagnostics.totalRows <= 4_096)
        #expect(aboveRows.diagnostics.widening[.totalRows] != nil)

        let belowFragments = Self.fill(groups: 15, receivers: 16)
        let atFragments = Self.fill(groups: 16, receivers: 16)
        let aboveFragments = Self.fill(groups: 17, receivers: 16)
        let reversed = Self.fill(groups: 17, receivers: 16, reverse: true)
        #expect(belowFragments.retainedFragments == 15_360)
        #expect(atFragments.retainedFragments == 16_384)
        #expect(aboveFragments.diagnostics.totalFragments <= 16_384)
        #expect(aboveFragments.diagnostics.widening[.totalFragments] != nil)
        #expect(aboveFragments.diagnostics == reversed.diagnostics)
        for (relation, groups, receivers) in [(aboveRows, 65, 1), (aboveFragments, 17, 16)] {
            for group in 1...groups {
                for receiver in 1...receivers {
                    let lane = try #require(relation.projectedStates(in: group, receiver: receiver))
                    for state in 0...63 {
                        #expect(lane.low.contains(state, in: 0...127))
                    }
                    if receivers == 16 {
                        #expect(lane == reversed.projectedStates(in: group, receiver: receiver))
                    }
                }
            }
        }
    }

    @Test func sustainedWidenedStateContainsEveryOracleWorld() throws {
        let x = Self.stream(1)
        let y = Self.stream(2)
        let models = [Self.counter(1, stream: x), Self.counter(2, stream: y), Self.counter(3, stream: x, falls: true)]
        var relation = BoundedClockRelations(groups: [0: models], limits: .init(rows: 4, candidates: 8))
        var worlds: Set<World> = [World()]
        var random: UInt64 = 17
        let symbols: [LogicState] = [.low, .high, .undefined, .highImpedance]
        for ordinal in 1...512 {
            random = random &* 2_862_933_555_777_941_757 &+ 3_037_000_493
            let left = symbols[Int((random >> 32) & 3)]
            let right = symbols[Int((random >> 44) & 3)]
            worlds = Self.oracle(worlds, left: left, right: right)
            relation.advance([0: .init(samples: [x: Self.sample(x, ordinal, left), y: Self.sample(y, ordinal, right)])])
            if let exact = relation.exactRows(in: 0) {
                #expect(exact == Self.rows(worlds, x, y))
            } else {
                let a = try #require(relation.projectedStates(in: 0, receiver: 1))
                let b = try #require(relation.projectedStates(in: 0, receiver: 2))
                let c = try #require(relation.projectedStates(in: 0, receiver: 3))
                #expect(worlds.allSatisfy {
                    a[$0.left].contains($0.a, in: 0...7) &&
                        b[$0.right].contains($0.b, in: 0...7) &&
                        c[$0.left].contains($0.c, in: 0...7)
                })
            }
        }
        #expect(relation.diagnostics.candidates <= 8)
        #expect(relation.diagnostics.evaluatedCandidates <= 8)
        #expect(relation.diagnostics.rows <= 4)
        #expect(!relation.diagnostics.widening.isEmpty)
    }
}
