import Foundation
import Testing
@testable import CMOS4000Simulator

struct ClockHistoryContinuityTests {
    private static let symbols: [LogicState] = [.low, .high, .undefined, .highImpedance]

    private func binding(_ stream: UUID, _ generation: UInt64 = 0,
                         power: UInt64 = 0, powered: Bool = true) -> ClockRelationBinding {
        .init(stream: stream, attachmentEpoch: generation, powerEpoch: power, powered: powered)
    }

    private func sample(_ stream: UUID, _ ordinal: UInt64, _ level: LogicState) -> SharedClockSample {
        .init(id: .init(stream: stream, ordinal: ordinal), level: level, driveObservations: [:])
    }

    private func model(_ id: Int, _ stream: UUID, falls: Bool = false, initial: Int = 0) -> ClockRelationReceiver {
        .init(id: id, domain: 0...127, initial: initial, binding: binding(stream),
              rule: .init(step: { value, event in
            event == (falls ? .falling : .rising) ? min(value + 1, 127) : value
        }, interval: { range, event in
            event == (falls ? .falling : .rising)
                ? min(range.lowerBound + 1, 127)...min(range.upperBound + 1, 127) : range
        }))
    }

    private func bits(_ symbol: LogicState) -> [Bool] {
        switch symbol {
        case .low: [false]
        case .high: [true]
        default: [false, true]
        }
    }

    // Concrete oracle, independent of ClockSampleTransition and history projections.
    private func oracle(_ count: Int, from old: Bool, to new: Bool, falls: Bool) -> Int {
        old != new && new != falls ? count + 1 : count
    }

    @Test(arguments: Self.symbols, Self.symbols)
    func completeMatrixAcrossMultipleTopologyBoundaries(old: LogicState, new: LogicState) {
        for falls in [false, true] { checkTransition(old: old, new: new, falls: falls) }
    }

    private func checkTransition(old: LogicState, new: LogicState, falls: Bool) {
        let start = UUID(), interim = UUID(), destination = UUID()
        var arena = BoundedClockRelations(groups: [0: [model(1, start, falls: falls)]])
        arena.advance([0: .init(samples: [start: sample(start, 1, .low)])])
        arena.advance([0: .init(samples: [start: sample(start, 2, old)])])
        let prior = Set(bits(old).map {
            ClockRelationRow(states: [1: oracle(0, from: false, to: $0, falls: falls)], levels: [start: $0])
        })
        #expect(arena.exactRows(in: 0) == prior)

        arena.advance([0: .init(attachments: [1: .init(binding: binding(interim, 1))])])
        let moved = binding(destination, 2)
        arena.advance([0: .init(attachments: [1: .init(binding: moved, earliestSampleOrdinal: 2)])])
        let rebuilt = binding(destination, 3)
        arena.advance([0: .init(attachments: [1: .init(binding: rebuilt)])])
        arena.advance([0: .init(samples: [destination: sample(destination, 1, .high),
                                          start: sample(start, 3, .high), interim: sample(interim, 1, .high)])])
        let pending = Set(prior.map {
            ClockRelationRow(states: $0.states, levels: [destination: true], pendingLevels: [1: $0.levels[start]!])
        })
        #expect(arena.exactRows(in: 0) == pending)
        #expect(arena.watermark(in: 0, receiver: 1) == nil)
        #expect(arena.watermark(in: 0, stream: start) == nil)
        #expect(arena.watermark(in: 0, stream: interim) == nil)

        let final = sample(destination, 2, new)
        arena.advance([0: .init(samples: [destination: final])])
        let expected = Set(prior.flatMap { row in
            bits(new).map { bit in
                ClockRelationRow(states: [1: oracle(row.states[1]!, from: row.levels[start]!, to: bit, falls: falls)],
                                 levels: [destination: bit])
            }
        })
        #expect(arena.exactRows(in: 0) == expected)
        #expect(arena.watermark(in: 0, receiver: 1) == .init(binding: rebuilt, sample: final.id))
        arena.advance([0: .init(samples: [destination: final, start: sample(start, 4, .low)])])
        #expect(arena.exactRows(in: 0) == expected)
    }

    @Test(arguments: [LogicState.low, .undefined, .highImpedance])
    func originalWitnessConvergesToOnePair(previous: LogicState) {
        let a = UUID(), b = UUID(), shared = UUID()
        var arena = BoundedClockRelations(groups: [0: [model(0, a), model(1, b)]])
        arena.advance([0: .init(samples: [a: sample(a, 1, .low), b: sample(b, 1, .high)])])
        if previous != .low {
            arena.advance([0: .init(samples: [a: sample(a, 2, previous)])])
        }
        arena.advance([0: .init(attachments: [0: .init(binding: binding(shared, 1)),
                                              1: .init(binding: binding(shared, 1))])])
        let high = sample(shared, 1, .high)
        arena.advance([0: .init(samples: [shared: high])])
        let expected: Set<ClockRelationRow> = [.init(states: [0: 1, 1: 0], levels: [shared: true])]
        #expect(arena.exactRows(in: 0) == expected)
        arena.advance([0: .init(samples: [shared: high, a: sample(a, 3, .high), b: sample(b, 2, .low)])])
        #expect(arena.exactRows(in: 0) == expected)
    }

    @Test(arguments: Self.symbols)
    func establishedDestinationDeliversToLiveNewAndRestoredReceivers(symbol: LogicState) {
        let a = UUID(), b = UUID(), unused = UUID(), oldPower = UUID(), destination = UUID()
        let models = [model(0, a), model(1, b, falls: true), model(2, destination),
                      model(3, unused, initial: 7), model(4, oldPower, falls: true, initial: 9)]
        var normal = BoundedClockRelations(groups: [0: models])
        var reverse = BoundedClockRelations(groups: [0: Array(models.reversed())])
        func run(_ boundary: ClockRelationBoundary) {
            normal.advance([0: boundary])
            reverse.advance([0: boundary])
            #expect(normal.exactRows(in: 0) == reverse.exactRows(in: 0))
        }
        run(.init(samples: [a: sample(a, 1, .low), b: sample(b, 1, .high),
                            destination: sample(destination, 1, .low), oldPower: sample(oldPower, 1, .high)]))
        let existing = sample(destination, 2, symbol)
        run(.init(samples: [a: sample(a, 2, .undefined), b: sample(b, 2, .highImpedance), destination: existing]))
        run(.init(attachments: [4: .init(binding: binding(oldPower, power: 1, powered: false))]))
        let before = normal.exactRows(in: 0)!
        run(.init(attachments: [
            0: .init(binding: binding(destination, 1)), 1: .init(binding: binding(destination, 1)),
            2: .init(binding: binding(destination, 1)), 3: .init(binding: binding(destination, 1)),
            4: .init(binding: binding(destination, 1, power: 1))
        ]))
        #expect(normal.watermark(in: 0, receiver: 2)?.sample == existing.id)
        run(.init(samples: [destination: existing]))
        let expected = Set(before.map { row in
            var states = row.states
            let current = row.levels[destination]!
            states[0] = oracle(states[0]!, from: row.levels[a]!, to: current, falls: false)
            states[1] = oracle(states[1]!, from: row.levels[b]!, to: current, falls: true)
            return ClockRelationRow(states: states, levels: [destination: current])
        })
        #expect(normal.exactRows(in: 0) == expected)
        run(.init(samples: [destination: existing]))
        #expect(normal.exactRows(in: 0) == expected)

        // An explicit new attachment may preserve the device value while
        // giving up the old clock history even on the same electrical net.
        run(.init(attachments: [0: .init(binding: binding(destination, 2), invalidateHistory: true)]))
        #expect(normal.watermark(in: 0, receiver: 0) == nil)
        run(.init(samples: [destination: existing]))
        #expect(normal.exactRows(in: 0) == expected)
    }

    @Test func wideningKeepsPriorClockConditioningUntilDelivery() throws {
        let old = UUID(), new = UUID()
        let receiver = model(0, old)
        var arena = BoundedClockRelations(groups: [0: [receiver]])
        arena.advance([0: .init(samples: [old: sample(old, 1, .low)])])
        for bit in 0..<6 {
            let offset = 1 << bit
            let rule = ClockRelationRule(step: { state, transition in
                transition == .rising ? min(127, state + offset) : state
            })
            let ordinal = UInt64(bit * 2 + 2)
            arena.advance([0: .init(samples: [old: sample(old, ordinal, .undefined)],
                                    controls: [0: .init(binding: receiver.binding, rule: rule)])])
            arena.advance([0: .init(samples: [old: sample(old, ordinal + 1, .low)])])
        }
        #expect(Set(arena.exactRows(in: 0)!.map { $0.states[0]! }) == Set(0...63))
        arena.advance([0: .init(attachments: [0: .init(binding: binding(new, 1))])])
        #expect(arena.exactRows(in: 0)?.count == 64)
        #expect(arena.exactRows(in: 0)!.allSatisfy { $0.pendingLevels == [0: false] && $0.levels.isEmpty })
        arena.advance([0: .init(samples: [new: sample(new, 1, .undefined)])])
        #expect(arena.exactRows(in: 0) == nil)
        let lane = try #require(arena.projectedStates(in: 0, receiver: 0))
        #expect(lane.low == .ranges([0...63]))
        #expect(lane.high == .ranges([1...64]))

        let last = UUID()
        for generation in 2...3 {
            arena.advance([0: .init(attachments: [0: .init(binding: binding(last, UInt64(generation)))])])
            #expect(arena.projectedStates(in: 0, receiver: 0) == lane)
        }
        arena.advance([0: .init(samples: [last: sample(last, 1, .high)])])
        #expect(arena.projectedStates(in: 0, receiver: 0)?.high == .ranges([1...64]))
        #expect(arena.diagnostics.rows == 64 && arena.diagnostics.evaluatedCandidates <= 256)
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func wholeRowCascadeKeepsFrozenPredecessorAcrossLiveRewire(symbol: LogicState) {
        let old = UUID(), new = UUID()
        var arena = BoundedClockRelations(groups: [0: [model(1, old), model(0, old, initial: 8)]])
        let rule = ClockRelationRowRule(receivers: [0, 1], successor: { input, _ in
            let units = input.predecessor.states[0]!
            let tens = input.predecessor.states[1]!
            let rise = input.events[0] == .rising
            return [0: (units + (rise ? 1 : 0)) % 10,
                    1: tens + (input.events[1] == .rising && units == 9 ? 1 : 0)]
        })
        for (ordinal, level) in [(1 as UInt64, LogicState.low), (2, symbol), (3, .low)] {
            arena.advance([0: .init(samples: [old: sample(old, ordinal, level)], wholeRow: rule)])
        }
        arena.advance([0: .init(attachments: [0: .init(binding: binding(new, 1)), 1: .init(binding: binding(new, 1))])])
        for (ordinal, level) in [(1 as UInt64, symbol), (2, .low)] {
            arena.advance([0: .init(samples: [new: sample(new, ordinal, level)], wholeRow: rule)])
        }
        let oracle = Set([0, 1].flatMap { first in [0, 1].map { 8 + first + $0 } })
        #expect(arena.exactRows(in: 0) == Set(oracle.map {
            ClockRelationRow(states: [0: $0 % 10, 1: $0 / 10], levels: [new: false])
        }))
    }
}
