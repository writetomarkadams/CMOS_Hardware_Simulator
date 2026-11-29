import Foundation
import Testing
@testable import CMOS4000Simulator

struct SharedClockConsumptionTests {
    private static let symbols: [LogicState] = [.low, .high, .undefined, .highImpedance]

    private func bind(_ id: UUID, attachment: UInt64 = 0, power: UInt64 = 0,
                      powered: Bool = true) -> ClockRelationBinding {
        .init(stream: id, attachmentEpoch: attachment, powerEpoch: power, powered: powered)
    }

    private func sample(_ id: UUID, _ ordinal: UInt64, _ level: LogicState) -> SharedClockSample {
        .init(id: .init(stream: id, ordinal: ordinal), level: level, driveObservations: [:])
    }

    private func rise(_ state: Int, _ event: ClockSampleTransition) -> CollectionOfOne<Int> {
        CollectionOfOne(state + (event == .rising ? 1 : 0))
    }

    private func model(_ id: Int, _ stream: UUID, falls: Bool = false) -> ClockRelationReceiver {
        .init(id: id, domain: 0...15, initial: 0, binding: bind(stream), rule: .init(step: { value, edge in
            edge == (falls ? .falling : .rising) ? value + 1 : value
        }, interval: { values, edge in
            edge == (falls ? .falling : .rising) ? (values.lowerBound + 1)...(values.upperBound + 1) : values
        }))
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func originalDonorsKeepDistinctReceiptsAndCorrelatedStates(symbol: LogicState) {
        let id = UUID()
        let context = bind(id).consumptionContext
        let latest = sample(id, 4, symbol)
        var early = CorrelatedClockHistory(initialState: 0)
        var current = CorrelatedClockHistory(initialState: 0)
        let delivered1 = early.consumeShared(sample(id, 1, .low), in: context, applying: rise)
        #expect(delivered1)
        let delivered2 = current.consumeShared(sample(id, 1, .low), in: context, applying: rise)
        #expect(delivered2)
        let delivered3 = early.consumeShared(sample(id, 2, symbol), in: context) { _, _ in CollectionOfOne(0) }
        #expect(delivered3)
        let delivered4 = current.consumeShared(latest, in: context) { _, _ in CollectionOfOne(0) }
        #expect(delivered4)
        #expect(early.clockCandidates.low == [0] && early.clockCandidates.high == [0])
        #expect(current.clockCandidates.low == [0] && current.clockCandidates.high == [0])
        #expect(early.sharedReceipt == .consumed(.init(sample: .init(stream: id, ordinal: 2),
                                                       context: context, localOrdinal: 2)))
        #expect(current.sharedReceipt == .consumed(.init(sample: latest.id, context: context, localOrdinal: 2)))
        #expect(SharedClockTransferDecision.assess(early.sharedReceipt, in: context, destination: latest) == .deliver)
        #expect(SharedClockTransferDecision.assess(current.sharedReceipt, in: context, destination: latest) == .alreadyConsumed)
        let delivered5 = early.consumeShared(latest, in: context, applying: rise)
        #expect(delivered5)
        let delivered6 = !current.consumeShared(latest, in: context, applying: rise)
        #expect(delivered6)
        #expect(early.clockCandidates.low == [0] && early.clockCandidates.high == [0, 1])
        #expect(current.clockCandidates.low == [0] && current.clockCandidates.high == [0])
    }

    @Test func rejectsUnprovenAndObsoleteTransfersWithoutStateChanges() {
        let id = UUID(), other = UUID()
        let context = bind(id).consumptionContext
        let current = sample(id, 2, .undefined)
        var legacy = CorrelatedClockHistory(initialState: 0)
        legacy.consume(.init(id: .init(ordinal: 1), level: .low), applying: rise)
        legacy.consume(.init(id: .init(ordinal: 2), level: .undefined)) { _, _ in CollectionOfOne(0) }
        #expect(legacy.sharedReceipt == .absent)
        #expect(SharedClockTransferDecision.assess(legacy.sharedReceipt, in: context, destination: current) ==
            .unsupported(.missingReceipt))
        let delivered7 = !legacy.consumeShared(current, in: context, applying: rise)
        #expect(delivered7)
        #expect(legacy.clockCandidates.low == [0] && legacy.clockCandidates.high == [0])

        var proven = CorrelatedClockHistory(initialState: 0)
        let delivered8 = proven.consumeShared(current, in: context, applying: rise)
        #expect(delivered8)
        let snapshot = proven.sharedReceipt
        #expect(SharedClockTransferDecision.assess(snapshot, in: context, destination: current,
                                                  requiresRowCorrelation: true) == .unsupported(.missingRealisation))
        #expect(SharedClockTransferDecision.assess(snapshot, in: context, destination: current,
                                                  requiresRowCorrelation: true, hasRowCorrelation: true) == .alreadyConsumed)
        #expect(SharedClockTransferDecision.assess(snapshot, in: bind(other, attachment: 1).consumptionContext,
                                                  destination: sample(other, 2, .undefined)) == .unsupported(.obsoleteReceipt))
        #expect(SharedClockTransferDecision.assess(snapshot, in: bind(id, power: 1).consumptionContext,
                                                  destination: current) == .unsupported(.obsoleteReceipt))
        #expect(SharedClockTransferDecision.assess(snapshot, in: context, destination: sample(id, 1, .high))
            == .unsupported(.staleDestination))
        #expect(proven.sharedReceipt == snapshot && proven.possibleStates == [0])
        proven.invalidateClock(resetTo: 7)
        #expect(proven.sharedReceipt == .obsolete)
        let delivered9 = proven.consumeShared(current, in: bind(id, power: 1).consumptionContext, applying: rise)
        #expect(delivered9)
        #expect(proven.possibleStates == [7])
    }

    @Test(arguments: Self.symbols)
    func delayedReceiverUsesCurrentRealisationWithoutResampling(symbol: LogicState) {
        let id = UUID()
        let models = [model(0, id), model(1, id, falls: true)]
        var forward = BoundedClockRelations(groups: [0: models])
        var reverse = BoundedClockRelations(groups: [0: Array(models.reversed())])
        let seed = sample(id, 1, .low), high = sample(id, 2, .high)
        let publication = sample(id, 3, symbol)
        let steps: [ClockRelationBoundary] = [
            .init(samples: [id: seed]),
            .init(samples: [id: high], deliveryReceivers: [1]),
            .init(samples: [id: publication], deliveryReceivers: [0])
        ]
        // Receiver 0 previously realized LOW and receiver 1 HIGH.
        // The current publication has one binary realization in each row.
        let bits = symbol == .low ? [false] : symbol == .high ? [true] : [false, true]
        let before = Set(bits.map {
            ClockRelationRow(states: [0: $0 ? 1 : 0, 1: 0], levels: [id: $0], pendingLevels: [1: true])
        })
        let after = Set(bits.map {
            ClockRelationRow(states: [0: $0 ? 1 : 0, 1: $0 ? 0 : 1], levels: [id: $0])
        })
        for step in steps {
            forward.advance([0: step])
            reverse.advance([0: step])
        }
        #expect(forward.exactRows(in: 0) == before && reverse.exactRows(in: 0) == before)
        #expect(forward.consumptionReceipt(in: 0, receiver: 0)?.sample == publication.id)
        #expect(forward.consumptionReceipt(in: 0, receiver: 1)?.sample == high.id)
        for boundary in [
            ClockRelationBoundary(samples: [id: high], deliveryReceivers: [1]),
            .init(samples: [id: publication], deliveryReceivers: [1]), .init(samples: [id: publication])
        ] {
            forward.advance([0: boundary])
            reverse.advance([0: boundary])
            if boundary.samples[id]?.id == high.id {
                #expect(forward.exactRows(in: 0) == before)
                #expect(forward.consumptionReceipt(in: 0, receiver: 1)?.sample == high.id)
            } else {
                #expect(forward.exactRows(in: 0) == after && reverse.exactRows(in: 0) == after)
            }
        }
        #expect(forward.consumptionReceipt(in: 0, receiver: 1)?.sample == publication.id)
    }

    @Test(arguments: Self.symbols)
    func handoffAndPowerEpochsKeepOnlyTheirOwnReceipts(symbol: LogicState) {
        let old = UUID(), new = UUID(), interim = UUID()
        var arena = BoundedClockRelations(groups: [0: [model(0, old), model(1, new), model(2, old)]])
        let current = sample(new, 1, symbol)
        arena.advance([0: .init(samples: [old: sample(old, 1, .low), new: current], deliveryReceivers: [0, 1])])
        arena.advance([0: .init(attachments: [0: .init(binding: bind(interim, attachment: 1)),
                                              2: .init(binding: bind(old, power: 1, powered: false))])])
        let moved = bind(new, attachment: 2)
        let restored = bind(new, attachment: 1, power: 1)
        arena.advance([0: .init(attachments: [0: .init(binding: moved), 2: .init(binding: restored)])])
        #expect(arena.consumptionReceipt(in: 0, receiver: 0) == nil)
        #expect(arena.consumptionReceipt(in: 0, receiver: 2) == nil)
        #expect(arena.consumptionReceipt(in: 0, receiver: 1)?.sample == current.id)
        arena.advance([0: .init(samples: [new: current, old: sample(old, 2, .high)])])
        let expected = Set(bitsFor(symbol).map { high in
            ClockRelationRow(states: [0: high ? 1 : 0, 1: 0, 2: 0], levels: [new: high])
        })
        #expect(arena.exactRows(in: 0) == expected)
        #expect(arena.consumptionReceipt(in: 0, receiver: 0)?.context == moved.consumptionContext)
        #expect(arena.consumptionReceipt(in: 0, receiver: 2)?.context == restored.consumptionContext)
        #expect(arena.watermark(in: 0, stream: old) == nil)
    }

    private func bitsFor(_ symbol: LogicState) -> [Bool] {
        switch symbol {
        case .low: [false]
        case .high: [true]
        default: [false, true]
        }
    }

    @Test func resolvedPublicationsAdvanceAReceiptOnlyOnConsumption() {
        let source = Pin(number: 1, name: "Clock", direction: .output)
        let weak = Pin(number: 2, name: "Weak", direction: .output, isWeakDriver: true)
        let input = Pin(number: 3, name: "Input", direction: .input)
        input.tracksClockProvenance = true
        let net = Net(name: "Clock")
        for pin in [source, weak, input] { net.connect(pin) }
        let stream = ClockSampleStream()
        func resolve() -> SharedClockSample {
            net.resolve()
            return stream.observe(input)
        }
        source.drive(.undefined)
        let first = resolve()
        let context = bind(first.id.stream).consumptionContext
        var history = CorrelatedClockHistory(initialState: 0)
        #expect(history.sharedReceipt == .absent)
        let delivered10 = history.consumeShared(first, in: context, applying: rise)
        #expect(delivered10)
        weak.publishClockDrive(.high)
        #expect(resolve() == first)
        let delivered11 = !history.consumeShared(resolve(), in: context, applying: rise)
        #expect(delivered11)
        source.drive(.low)
        let away = resolve()
        source.drive(.undefined)
        let back = resolve()
        #expect(back.id.ordinal > away.id.ordinal && back.driveObservations == first.driveObservations)
        #expect(history.sharedReceipt == .consumed(.init(sample: first.id, context: context, localOrdinal: 1)))
        let delivered12 = history.consumeShared(back, in: context, applying: rise)
        #expect(delivered12)
        source.publishClockDrive(.undefined)
        let freshX = resolve()
        #expect(freshX.id.ordinal > back.id.ordinal)
        let delivered13 = history.consumeShared(freshX, in: context, applying: rise)
        #expect(delivered13)
        weak.drive(.highImpedance)
        source.drive(.highImpedance)
        let z = resolve()
        source.publishClockDrive(.highImpedance)
        let newZ = resolve()
        #expect(z.level == .highImpedance && newZ.id.ordinal > z.id.ordinal)
        let delivered14 = history.consumeShared(newZ, in: context, applying: rise)
        #expect(delivered14)
        let other = ClockSampleStream().observe(input)
        #expect(other.level == newZ.level && other.driveObservations == newZ.driveObservations)
        let delivered15 = !history.consumeShared(other, in: context, applying: rise)
        #expect(delivered15)
        #expect(history.sharedReceipt == .consumed(.init(sample: newZ.id, context: context, localOrdinal: 4)))
    }

    @Test func widenedPathsPreserveReceiptsAndContainEveryConcreteSuccessor() {
        let id = UUID()
        var arena = BoundedClockRelations(groups: [0: [model(0, id), model(1, id)]], limits: .init(rows: 1))
        let seed = sample(id, 1, .low), publication = sample(id, 2, .highImpedance)
        arena.advance([0: .init(samples: [id: seed])])
        arena.advance([0: .init(samples: [id: publication], deliveryReceivers: [0])])
        #expect(arena.exactRows(in: 0) == nil)
        #expect(arena.consumptionReceipt(in: 0, receiver: 1)?.sample == seed.id)
        arena.advance([0: .init(samples: [id: publication], deliveryReceivers: [1])])
        #expect(arena.consumptionReceipt(in: 0, receiver: 1)?.sample == publication.id)
        for receiver in 0...1 {
            let projection = arena.projectedStates(in: 0, receiver: receiver)!
            #expect(projection.low.singleton(in: 0...15) == 0)
            #expect(projection.high.singleton(in: 0...15) == 1)
        }
    }
}
