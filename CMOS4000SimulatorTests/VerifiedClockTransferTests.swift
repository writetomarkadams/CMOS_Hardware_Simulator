import Foundation
import Testing
@testable import CMOS4000Simulator

struct VerifiedClockTransferTests {
    private func bind(_ stream: UUID, _ generation: UInt64 = 0) -> ClockRelationBinding {
        .init(stream: stream, attachmentEpoch: generation, powerEpoch: 0, powered: true)
    }
    private func sample(_ stream: UUID, _ ordinal: UInt64, _ level: LogicState) -> SharedClockSample {
        .init(id: .init(stream: stream, ordinal: ordinal), level: level, driveObservations: [:])
    }
    private func receiver(_ id: Int, _ stream: UUID) -> ClockRelationReceiver {
        .init(id: id, domain: 0...15, initial: 0, binding: bind(stream),
              rule: .init(step: { value, event in event == .rising ? (value + 1) % 16 : value }))
    }
    private func counts(_ rows: Set<ClockRelationRow>?) -> Set<[Int]> {
        Set((rows ?? []).map { [$0.states[0]!, $0.states[1]!] })
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func historicalWitnessRequiresCorrespondenceEvenAtDefiniteLevel(symbol: LogicState) throws {
        let a = UUID(), b = UUID(), destination = UUID()
        let current = sample(destination, 1, .low)
        for common in [false, true] {
            let other = common ? a : b
            let models = [receiver(0, a), receiver(1, other)]
            var arena = BoundedClockRelations(groups: [0: models])
            for (index, level) in [LogicState.low, symbol, .low].enumerated() {
                let ordinal = UInt64(index + 1)
                var samples = [a: sample(a, ordinal, level)]
                samples[other] = sample(other, ordinal, level)
                arena.advance([0: .init(samples: samples)])
            }
            let before = arena.exactRows(in: 0)
            try arena.withTransferSnapshot(in: 0) { snapshot in
                let proof = snapshot.proveIndependence(left: [0], right: [1])
                #expect((proof != nil) == !common)
                if let proof {
                    let handle = try #require(snapshot.receiver(0))
                    let check = snapshot.assess(handle, expectedReceiver: snapshot.owner(of: 0)!,
                        publication: sample(a, 3, .low), policy: .exactPartition(proof))
                    #expect(check.historical == .provenIndependence && check.supported)
                }
            }
            #expect(arena.exactRows(in: 0) == before)
            let attach = ClockRelationAttachment(binding: bind(destination, 1))
            arena.advance([0: .init(attachments: [0: attach, 1: attach])])
            arena.advance([0: .init(samples: [destination: current])])
            let expected: Set<[Int]> = common ? [[0,0],[1,1]] : [[0,0],[0,1],[1,0],[1,1]]
            try arena.withTransferSnapshot(in: 0) { snapshot in
                let first = try #require(snapshot.receiver(0))
                let second = try #require(snapshot.receiver(1))
                let firstState = try #require(snapshot.state(of: first))
                let secondState = try #require(snapshot.state(of: second))
                #expect(firstState.predecessor == secondState.predecessor)
                #expect(firstState.receipt == secondState.receipt)
                let rejected = snapshot.assess(first, expectedReceiver: snapshot.owner(of: 0)!, publication: current, policy: .exact(correspondence: nil))
                #expect(rejected.electrical == .alreadyConsumed)
                #expect(rejected.historical == .unsupported(.missingCorrespondence) && !rejected.supported)
                let accepted = snapshot.assess(first, expectedReceiver: snapshot.owner(of: 0)!, publication: current, policy: .exact(correspondence: snapshot))
                #expect(accepted.supported && accepted.historical == .retainedExact)
                #expect(counts(snapshot.exactRows()) == expected)
                #expect(SharedClockTransferDecision.assess(.consumed(firstState.receipt!),
                    in: firstState.binding.consumptionContext, destination: current,
                    requiresRowCorrelation: true) == .unsupported(.missingRealisation))
            }
            #expect(counts(arena.exactRows(in: 0)) == expected)
        }
    }

    @Test(arguments: [LogicState.low, .high, .undefined, .highImpedance])
    func receiverAndSnapshotAuthorityAreIndependentOfElectricalMatching(symbol: LogicState) throws {
        let id = UUID()
        let low = sample(id, 2, .low), current = sample(id, 4, symbol)
        let models = [receiver(0,id), receiver(1,id)]
        var arena = BoundedClockRelations(groups: [0: models])
        arena.advance([0: .init(samples: [id: low])])
        arena.advance([0: .init(samples: [id: current], controls: [1: .init(binding: bind(id), rule: .replace(0))],
                                deliveryReceivers: [1])])
        let before = arena.exactRows(in: 0)
        let diagnostic = arena.diagnostics
        var unrelated = BoundedClockRelations(groups: [0: models])
        let unrelatedOwner = try #require(unrelated.withTransferSnapshot(in: 0) { $0.owner(of: 0)! })
        var escaped: ClockTransferSnapshot?
        var donor: ClockTransferSnapshot.Receiver?
        var owner: ClockTransferSnapshot.Owner?
        try arena.withTransferSnapshot(in: 0) { snapshot in
            let a = try #require(snapshot.receiver(0))
            let b = try #require(snapshot.receiver(1))
            escaped = snapshot
            donor = a
            owner = snapshot.owner(of: 0)
            #expect(snapshot.assess(a, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                                    policy: .exact(correspondence: snapshot)).electrical == .deliver)
            #expect(snapshot.assess(b, expectedReceiver: snapshot.owner(of: 1)!, publication: current,
                                    policy: .exact(correspondence: snapshot)).electrical == .alreadyConsumed)
            #expect(snapshot.assess(b, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                                    policy: .exact(correspondence: snapshot)).electrical == .unsupported(.wrongReceiver))
            #expect(snapshot.assess(a, expectedReceiver: unrelatedOwner, publication: current,
                                    policy: .conservative).electrical == .unsupported(.wrongReceiver))
            #expect(!snapshot.assess(a, expectedReceiver: snapshot.owner(of: 0)!, publication: low, policy: .conservative).supported)
            #expect(snapshot.assess(a, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                                    policy: .exact(correspondence: nil)).historical == .unsupported(.missingCorrespondence))
        }
        let expired = try #require(escaped)
        let old = try #require(donor)
        #expect(expired.exactRows() == nil && expired.state(of: old) == nil)
        #expect(expired.assess(old, expectedReceiver: owner!, publication: current,
                               policy: .conservative).electrical == .unsupported(.expiredSnapshot))
        try arena.withTransferSnapshot(in: 0) { snapshot in
            #expect(snapshot.relationIdentity == expired.relationIdentity && snapshot.generation != expired.generation)
            #expect(snapshot.assess(old, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                                    policy: .conservative).electrical == .unsupported(.wrongSnapshot))
            let currentDonor = try #require(snapshot.receiver(0))
            #expect(snapshot.assess(currentDonor, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                                    policy: .exact(correspondence: expired)).historical == .unsupported(.wrongGeneration))
        }
        #expect(arena.diagnostics == diagnostic && arena.exactRows(in: 0) == before)
        arena.advance([0: .init(samples: [id: current], deliveryReceivers: [0])])
        let realisations = symbol == .low ? [false] : symbol == .high ? [true] : [false, true]
        #expect(arena.exactRows(in: 0) == Set(realisations.map {
            let value = $0 ? 1 : 0
            return ClockRelationRow(states: [0: value, 1: 0], levels: [id: $0])
        }))
    }

    @Test func localSnapshotKeepsBothOrdinalsAndImmutableState() throws {
        let stream = UUID()
        var receiver = TransferableLocalClockReceiver(receiver(3, stream))
        let low = sample(stream, 10, .low), unknown = sample(stream, 42, .undefined)
        let seeded = receiver.consume(low)
        let consumed = receiver.consume(unknown)
        #expect(seeded && consumed)
        try receiver.withTransferSnapshot { snapshot in
            let donor = try #require(snapshot.receiver(3))
            let state = try #require(snapshot.state(of: donor))
            #expect(state.localOrdinal == 2 && state.receipt?.sample == unknown.id)
            #expect(state.model.domain == 0...15 && state.validity == .following)
            #expect(state.predecessor.low.singleton(in: 0...15) == 0)
            #expect(state.predecessor.high.singleton(in: 0...15) == 1)
            #expect(snapshot.assess(donor, expectedReceiver: snapshot.owner(of: 3)!, publication: unknown,
                                     policy: .exact(correspondence: snapshot)).supported)
        }
        let duplicate = receiver.consume(unknown)
        #expect(!duplicate)
    }

    @Test func electricalSeparationAloneDoesNotProveHistoryFactorisation() throws {
        let shared = UUID(), left = UUID(), right = UUID()
        var arena = BoundedClockRelations(groups: [0: [receiver(0, shared), receiver(1, shared)]])
        for (ordinal, level) in [(1 as UInt64, LogicState.low), (2, .undefined), (3, .low)] {
            arena.advance([0: .init(samples: [shared: sample(shared, ordinal, level)])])
        }
        arena.advance([0: .init(attachments: [0: .init(binding: bind(left, 1)), 1: .init(binding: bind(right, 1))])])
        try arena.withTransferSnapshot(in: 0) { snapshot in
            let donor = try #require(snapshot.receiver(0))
            let state = try #require(snapshot.state(of: donor))
            #expect(state.validity == .handoff && state.receipt == nil)
            let admitted = snapshot.assess(donor, expectedReceiver: snapshot.owner(of: 0)!, publication: nil,
                                           policy: .exact(correspondence: snapshot))
            #expect(admitted.supported && admitted.electrical == .awaitingPublication)
            #expect(snapshot.exactRows()?.allSatisfy { $0.pendingLevels == [0: false, 1: false] } == true)
            #expect(snapshot.proveIndependence(left: [0], right: [1]) == nil)
        }
        arena.advance([0: .init(samples: [left: sample(left, 1, .high), right: sample(right, 1, .low)])])
        try arena.withTransferSnapshot(in: 0) { snapshot in
            #expect(counts(snapshot.exactRows()) == [[1,0],[2,1]])
            #expect(snapshot.proveIndependence(left: [0], right: [1]) == nil)
        }
    }

    @Test func anAuthoritativeUnseededReceiverCanSeedFromAnEstablishedSample() throws {
        let id = UUID()
        let publication = sample(id, 1, .highImpedance)
        var arena = BoundedClockRelations(groups: [0: [receiver(0,id), receiver(1,id)]])
        arena.advance([0: .init(samples: [id: publication], deliveryReceivers: [1])])
        try arena.withTransferSnapshot(in: 0) { snapshot in
            let new = try #require(snapshot.receiver(0))
            let peer = try #require(snapshot.receiver(1))
            let seed = snapshot.assess(new, expectedReceiver: snapshot.owner(of: 0)!, publication: publication,
                                       policy: .exact(correspondence: snapshot))
            let consumed = snapshot.assess(peer, expectedReceiver: snapshot.owner(of: 1)!, publication: publication,
                                           policy: .exact(correspondence: snapshot))
            #expect(seed.supported && seed.electrical == .seed)
            #expect(consumed.supported && consumed.electrical == .alreadyConsumed)
        }
    }

    @Test func widenedSourceRequiresExplicitProjectionPolicy() throws {
        let stream = UUID()
        var arena = BoundedClockRelations(groups: [0: [receiver(0, stream), receiver(1, stream)]],
                                          limits: .init(rows: 1))
        let current = sample(stream, 2, .undefined)
        arena.advance([0: .init(samples: [stream: sample(stream, 1, .low)])])
        arena.advance([0: .init(samples: [stream: current])])
        let before = arena.diagnostics
        try arena.withTransferSnapshot(in: 0) { snapshot in
            let donor = try #require(snapshot.receiver(0))
            #expect(snapshot.exactRows() == nil)
            #expect(snapshot.assess(donor, expectedReceiver: snapshot.owner(of: 0)!, publication: current,
                policy: .exact(correspondence: snapshot)).historical == .unsupported(.widenedSource))
            let result = snapshot.assess(donor, expectedReceiver: snapshot.owner(of: 0)!, publication: current, policy: .conservative)
            #expect(result.supported && result.historical == .conservativeProjection)
            #expect(result.electrical == .alreadyConsumed)
            #expect(snapshot.state(of: donor)?.predecessor.high.contains(1, in: 0...15) == true)
            #expect(snapshot.state(of: donor)?.predecessor.low.contains(0, in: 0...15) == true)
        }
        #expect(arena.diagnostics == before)
    }
}
