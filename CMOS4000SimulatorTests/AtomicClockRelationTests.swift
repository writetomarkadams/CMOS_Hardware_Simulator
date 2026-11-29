import Foundation
import Testing
@testable import CMOS4000Simulator

struct AtomicClockRelationTests {
    private struct Cascade {
        let radix: Int
        let initial: [Int]
        let up: Bool
        let streams: [UUID]

        init(_ radix: Int, _ initial: [Int], up: Bool, independent: Bool = false) {
            self.radix = radix
            self.initial = initial
            self.up = up
            let shared = UUID()
            streams = initial.map { _ in independent ? UUID() : shared }
        }

        var ids: Range<Int> { initial.indices }
        var domain: ClosedRange<Int> { 0...(radix - 1) }

        func arena(reverse: Bool, limits: ClockRelationLimits = .init()) -> BoundedClockRelations {
            let models = ids.map {
                ClockRelationReceiver(id: $0, domain: domain, initial: initial[$0],
                                      binding: .init(stream: streams[$0], attachmentEpoch: 0, powerEpoch: 0, powered: true))
            }
            return BoundedClockRelations(groups: [0: reverse ? Array(models.reversed()) : models], limits: limits)
        }

        /// True denotes active LOW. All inputs come from one frozen tuple.
        func activeCarry(_ states: [Int: Int]) -> [Bool] {
            var active = true
            return ids.map { id in
                active = active && states[id] == (up ? radix - 1 : 0)
                return active
            }
        }

        func rule(reverse: Bool, reset: [Int: Int] = [:]) -> ClockRelationRowRule {
            let order = reverse ? Array(ids.reversed()) : Array(ids)
            return ClockRelationRowRule(receivers: Set(ids), applyWithoutClock: !reset.isEmpty,
                                        coarseCover: { id, range, event in
                if let reset = reset[id] { return reset...reset }
                return event == .rising ? domain : range
            }, successor: { input, _ in
                let preEdgeCarry = activeCarry(input.inputStates)
                return Dictionary(uniqueKeysWithValues: order.map { id in
                    let digit = input.inputStates[id]!
                    let enabled = id == 0 || preEdgeCarry[id - 1]
                    let next = enabled && input.events[id] == .rising
                        ? (digit + (up ? 1 : radix - 1)) % radix : digit
                    return (id, reset[id] ?? next)
                })
            })
        }

        func boundary(_ ordinal: Int, _ levels: [LogicState], reverse: Bool) -> ClockRelationBoundary {
            var boundary = ClockRelationBoundary(wholeRow: rule(reverse: reverse))
            for (id, stream) in streams.enumerated() {
                let symbol = levels.count == 1 ? levels[0] : levels[id]
                boundary.samples[stream] = SharedClockSample(
                    id: .init(stream: stream, ordinal: UInt64(ordinal)), level: symbol, driveObservations: [:])
            }
            return boundary
        }

        func value(_ row: ClockRelationRow) -> Int {
            ids.reversed().reduce(0) { $0 * radix + row.states[$1]! }
        }

        /// Enumerate choices directly. Test terminal prefixes via arithmetic
        /// on the predecessor's packed digits, independently of the rule.
        func oracle(_ previous: Set<ClockRelationRow>, _ samples: [UUID: SharedClockSample]) -> Set<ClockRelationRow> {
            var assignments: [[UUID: Bool]] = [[:]]
            for (stream, sample) in samples {
                let options = sample.level == .low ? [false] : sample.level == .high ? [true] : [false, true]
                assignments = assignments.flatMap { prefix in
                    options.map { bit in
                        var next = prefix
                        next[stream] = bit
                        return next
                    }
                }
            }
            return Set(previous.flatMap { prior in
                assignments.map { assignment in
                    let number = value(prior)
                    var factor = 1
                    var states = prior.states
                    for index in ids {
                        let remainder = number % factor
                        let carries = remainder == (up ? factor - 1 : 0)
                        if carries && prior.levels[streams[index]] == false && assignment[streams[index]] == true {
                            states[index] = (number / factor % radix + (up ? 1 : radix - 1)) % radix
                        }
                        factor *= radix
                    }
                    return ClockRelationRow(states: states, levels: assignment)
                }
            })
        }

        var start: Set<ClockRelationRow> {
            [ClockRelationRow(states: Dictionary(uniqueKeysWithValues: zip(ids, initial)), levels: [:])]
        }
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func cascadeFrom08UsesFrozenCarry(symbol: LogicState) throws {
        let cascade = Cascade(10, [8, 0], up: true)
        var arena = cascade.arena(reverse: true)
        var oracle = cascade.start
        for (index, level) in [LogicState.low, symbol, .low, symbol, .low].enumerated() {
            let boundary = cascade.boundary(index + 1, [level], reverse: true)
            oracle = cascade.oracle(oracle, boundary.samples)
            arena.advance([0: boundary])
            #expect(arena.exactRows(in: 0) == oracle)
        }
        let rows = try #require(arena.exactRows(in: 0))
        #expect(Set(rows.map(cascade.value)) == [8, 9, 10])
        let rolled = try #require(rows.first { cascade.value($0) == 10 })
        // The 09 predecessor enables the tens count. The committed 10
        // successor deasserts the units carry for later boundaries.
        #expect(cascade.activeCarry([0: 9, 1: 0]) == [true, false])
        #expect(cascade.activeCarry(rolled.states) == [false, false])
    }

    @Test func extendedCascadesMatchOracleInBothOrders() {
        for radix in [10, 16] {
            for stages in [2, 3, 6] {
                for up in [false, true] {
                    for independent in [false, true] {
                        let terminal = up ? radix - 1 : 0
                        let cascade = Cascade(radix, Array(repeating: terminal, count: stages),
                                              up: up, independent: independent)
                        var forward = cascade.arena(reverse: false)
                        var reverse = cascade.arena(reverse: true)
                        var oracle = cascade.start
                        let trace: [[LogicState]] = [[.low], [.high], [.low],
                            independent ? [.undefined] + Array(repeating: .high, count: stages - 1) : [.undefined],
                            [.low], independent ? [.high] + Array(repeating: .highImpedance, count: 1) +
                                Array(repeating: .low, count: stages - 2) : [.highImpedance], [.high]]
                        for (index, levels) in trace.enumerated() {
                            let a = cascade.boundary(index + 1, levels, reverse: false)
                            let b = cascade.boundary(index + 1, levels, reverse: true)
                            oracle = cascade.oracle(oracle, a.samples)
                            forward.advance([0: a])
                            reverse.advance([0: b])
                            #expect(forward.exactRows(in: 0) == oracle)
                            #expect(reverse.exactRows(in: 0) == oracle)
                        }
                        let last = cascade.boundary(trace.count, [.high], reverse: false)
                        forward.advance([0: last])
                        forward.advance([0: cascade.boundary(1, [.low], reverse: true)])
                        #expect(forward.exactRows(in: 0) == oracle)
                        forward.advance([0: .init(wholeRow: cascade.rule(reverse: true, reset: [0: 3]))])
                        let reset = Set(oracle.map { row in
                            var states = row.states
                            states[0] = 3
                            return ClockRelationRow(states: states, levels: row.levels)
                        })
                        #expect(forward.exactRows(in: 0) == reset)
                    }
                }
            }
        }
    }

    @Test func declaredBranchWorkIsPreflightedAndDeduplicated() {
        let cascade = Cascade(10, [8, 0], up: true)
        for branches in [127, 128, 129] {
            var arena = cascade.arena(reverse: false)
            var evaluated = 0
            var boundary = cascade.boundary(1, [.undefined], reverse: false)
            boundary.wholeRow = ClockRelationRowRule(receivers: [0, 1], maximumSuccessors: branches,
                                                      successor: { input, _ in
                evaluated += 1
                return input.inputStates
            })
            arena.advance([0: boundary])
            if branches <= 128 {
                #expect(evaluated == 2 * branches)
                #expect(arena.exactRows(in: 0)?.count == 2)
                #expect(arena.diagnostics.evaluatedCandidates == 2 * branches)
            } else {
                #expect(evaluated == 0)
                #expect(arena.exactRows(in: 0) == nil)
                #expect(arena.diagnostics.widening[.candidates] == 1)
                #expect(arena.projectedStates(in: 0, receiver: 0)?.low == .domain)
                #expect(arena.projectedStates(in: 0, receiver: 0)?.high == .domain)
            }
        }
    }

    @Test func oneChoiceCanProduceMultipleAtomicSuccessors() {
        let cascade = Cascade(10, [0, 0], up: true)
        var arena = cascade.arena(reverse: false)
        let rule = ClockRelationRowRule(receivers: [0, 1], maximumSuccessors: 3,
                                        applyWithoutClock: true, successor: { input, branch in
            if branch == 2 { return nil }
            var states = input.inputStates
            states[branch] = input.predecessor.states[1 - branch]! + 1
            return states
        })
        arena.advance([0: .init(wholeRow: rule)])
        #expect(arena.exactRows(in: 0) == [
            ClockRelationRow(states: [0: 1, 1: 0], levels: [:]),
            ClockRelationRow(states: [0: 0, 1: 1], levels: [:])
        ])
    }

    @Test func branchAdmissionChecksTheDefaultRowCap() {
        let cascade = Cascade(128, [0], up: true)
        for branches in [63, 64, 65] {
            var arena = cascade.arena(reverse: false)
            let rule = ClockRelationRowRule(receivers: [0], maximumSuccessors: branches,
                                            applyWithoutClock: true, successor: { _, branch in
                [0: branch]
            })
            arena.advance([0: .init(wholeRow: rule)])
            if branches <= 64 {
                let expected = Set((0..<branches).map { ClockRelationRow(states: [0: $0], levels: [:]) })
                #expect(arena.exactRows(in: 0) == expected)
            } else {
                #expect(arena.exactRows(in: 0) == nil)
                #expect(arena.diagnostics.widening[.rows] == 1)
                #expect(arena.projectedStates(in: 0, receiver: 0)?.unseeded == .domain)
            }
        }
    }

    @Test func widenedCascadeRetainsEveryOracleSuccessor() throws {
        let cascade = Cascade(10, [8, 0], up: true)
        var arena = cascade.arena(reverse: true, limits: .init(rows: 2))
        var oracle = cascade.start
        for index in 0..<24 {
            let symbol: LogicState = index % 2 == 0 ? .low : .undefined
            let boundary = cascade.boundary(index + 1, [symbol], reverse: true)
            oracle = cascade.oracle(oracle, boundary.samples)
            arena.advance([0: boundary])
            if let exact = arena.exactRows(in: 0) {
                #expect(exact == oracle)
            } else {
                for id in cascade.ids {
                    let lane = try #require(arena.projectedStates(in: 0, receiver: id))
                    #expect(oracle.allSatisfy {
                        lane[$0.levels[cascade.streams[id]]].contains($0.states[id]!, in: cascade.domain)
                    })
                }
            }
        }
        #expect(arena.diagnostics.rows == 2)
        #expect(arena.diagnostics.widening[.rows] == 1)
    }
}
