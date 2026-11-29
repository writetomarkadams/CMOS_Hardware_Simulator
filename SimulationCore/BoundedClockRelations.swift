import Foundation

struct ClockRelationLimits {
    let receivers: Int
    let rows: Int
    let candidates: Int
    let laneFragments: Int
    let totalRows: Int
    let totalFragments: Int

    init(receivers: Int = 16, rows: Int = 64, candidates: Int = 256,
         laneFragments: Int = 64, totalRows: Int = 4_096, totalFragments: Int = 16_384) {
        precondition([receivers, rows, candidates, laneFragments, totalRows, totalFragments].allSatisfy { $0 > 0 })
        self.receivers = receivers
        self.rows = rows
        self.candidates = candidates
        self.laneFragments = laneFragments
        self.totalRows = totalRows
        self.totalFragments = totalFragments
    }
}

enum ClockRelationWidening: Hashable {
    case receivers, rows, candidates, laneFragments, totalRows, totalFragments
}

struct ClockRelationDiagnostics: Equatable {
    fileprivate(set) var widening: [ClockRelationWidening: Int] = [:]
    fileprivate(set) var receivers = 0
    fileprivate(set) var rows = 0
    /// Maximum reserved and actually evaluated exact candidates in one group boundary.
    fileprivate(set) var candidates = 0
    fileprivate(set) var evaluatedCandidates = 0
    fileprivate(set) var laneFragments = 0
    fileprivate(set) var totalRows = 0
    fileprivate(set) var totalFragments = 0
}

struct ClockRelationBinding: Equatable {
    let stream: UUID
    let attachmentEpoch: UInt64
    let powerEpoch: UInt64
    let powered: Bool

    var consumptionContext: SharedClockConsumptionContext {
        .init(stream: stream, attachmentEpoch: attachmentEpoch, powerEpoch: powerEpoch)
    }

    func supersedes(_ prior: Self) -> Bool {
        guard attachmentEpoch >= prior.attachmentEpoch, powerEpoch >= prior.powerEpoch,
              attachmentEpoch > prior.attachmentEpoch || stream == prior.stream else { return false }
        return attachmentEpoch > prior.attachmentEpoch || powerEpoch > prior.powerEpoch ||
            (powered && !prior.powered)
    }
}

/// The interval function must cover every exact result for states in its
/// input. With no interval function, ambiguous input maps to the full domain.
struct ClockRelationRule {
    let step: (Int, ClockSampleTransition) -> Int
    var interval: ((ClosedRange<Int>, ClockSampleTransition) -> ClosedRange<Int>)? = nil

    static let hold = Self(step: { state, _ in state }, interval: { states, _ in states })

    static func replace(_ state: Int) -> Self {
        Self(step: { _, _ in state }, interval: { _, _ in state...state })
    }
}

struct ClockRelationReceiver {
    let id: Int
    let domain: ClosedRange<Int>
    let initial: Int
    let binding: ClockRelationBinding
    var rule = ClockRelationRule.hold
}

struct ClockRelationAttachment {
    let binding: ClockRelationBinding
    /// Independent possible device states after invalidation. Nil preserves
    /// the stored states, while a full-domain range represents unknown power-up.
    var replacement: ClosedRange<Int>? = nil
    /// A caller binding to an already live stream can supply its current
    /// ordinal to fence out buffered samples from before the attachment.
    var earliestSampleOrdinal: UInt64 = 0
    /// Marks a new attachment without replacing the stored device state.
    var invalidateHistory = false
}

struct ClockRelationWatermark: Equatable {
    let binding: ClockRelationBinding
    let sample: SharedClockSampleID
}

struct ClockRelationControl {
    let binding: ClockRelationBinding
    let rule: ClockRelationRule
}

struct ClockRelationBoundary {
    /// At most one observation per electrical stream in a resolution boundary.
    var samples: [UUID: SharedClockSample] = [:]
    var attachments: [Int: ClockRelationAttachment] = [:]
    var controls: [Int: ClockRelationControl] = [:]
    var wholeRow: ClockRelationRowRule? = nil
    /// Nil broadcasts to all eligible receivers. A selected delivery can
    /// establish an electrical observation even when no receiver consumes it.
    var deliveryReceivers: Set<Int>? = nil
}

struct ClockRelationRowInput {
    let predecessor: ClockRelationRow
    /// Independent attachment replacements, applied before the transition.
    let inputStates: [Int: Int]
    let levels: [UUID: Bool]
    let events: [Int: ClockSampleTransition]
}

struct ClockRelationRowRule {
    let receivers: Set<Int>
    var maximumSuccessors = 1
    /// Set only for an explicit asynchronous transaction.
    var applyWithoutClock = false
    /// Optional sound cover for one owned lane, independent of peer states.
    /// The default cover is the receiver's full domain.
    var coarseCover: ((Int, ClosedRange<Int>, ClockSampleTransition) -> ClosedRange<Int>)? = nil
    /// Each result supplies all owned lanes. Index zero must exist; later
    /// indices can be absent. The callback must be pure and bounded.
    let successor: (ClockRelationRowInput, Int) -> [Int: Int]?
}

struct ClockRelationRow: Hashable {
    let states: [Int: Int]
    let levels: [UUID: Bool]
    /// Correlated predecessor bits for live receivers awaiting their first
    /// eligible observation on a new stream. Ordinary rows need no map.
    let pendingLevels: [Int: Bool]?

    init(states: [Int: Int], levels: [UUID: Bool], pendingLevels: [Int: Bool]? = nil) {
        self.states = states
        self.levels = levels
        self.pendingLevels = pendingLevels
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(states)
        hasher.combine(levels)
        if let pendingLevels { hasher.combine(pendingLevels) }
    }
}

/// Holds a bounded relation for each explicitly configured dependency group.
/// Group and receiver IDs must be stable topology keys supplied by the caller.
/// The caller keeps interacting receivers, including clock fan-out, together
/// and submits contemporaneous groups as one boundary for deterministic admission.
struct BoundedClockRelations {
    private let limits: ClockRelationLimits
    private var groups: [Int: ClockRelationGroup] = [:]
    private(set) var retainedRows = 0
    private(set) var retainedFragments = 0
    private(set) var diagnostics = ClockRelationDiagnostics()

    init(groups configurations: [Int: [ClockRelationReceiver]], limits: ClockRelationLimits = .init()) {
        self.limits = limits
        for id in configurations.keys.sorted() {
            let receivers = configurations[id]!
            precondition(!receivers.isEmpty)
            var group = ClockRelationGroup(receivers)
            group.fitInitial(budget: allowance, diagnostics: &diagnostics)
            store(group, at: id)
        }
    }

    func exactRows(in group: Int) -> Set<ClockRelationRow>? { groups[group]?.exactRows }

    func projectedStates(in group: Int, receiver id: Int) -> ClockRelationLane? {
        groups[group]?.projection(receiver: id)
    }

    func watermark(in group: Int, stream: UUID) -> SharedClockSampleID? {
        groups[group]?.samples[stream]?.id
    }

    func watermark(in group: Int, receiver: Int) -> ClockRelationWatermark? {
        groups[group]?.watermark(receiver: receiver)
    }

    func consumptionReceipt(in group: Int, receiver: Int) -> SharedClockConsumptionReceipt? {
        guard let watermark = watermark(in: group, receiver: receiver) else { return nil }
        return .init(sample: watermark.sample, context: watermark.binding.consumptionContext, localOrdinal: nil)
    }

    /// The mutable borrow prevents changing this coordinator while its
    /// captured view is in use. Escaped handles expire when the body returns.
    mutating func withTransferSnapshot<Result>(in group: Int,
        _ body: (ClockTransferSnapshot) throws -> Result) rethrows -> Result? {
        guard let source = groups[group] else { return nil }
        let snapshot = ClockTransferSnapshot(source)
        defer { snapshot.expire() }
        return try body(snapshot)
    }

    mutating func advance(_ boundaries: [Int: ClockRelationBoundary]) {
        // Free only the group being replaced. Every other group's committed
        // storage remains charged, and stable group keys break budget ties.
        for id in boundaries.keys.sorted() {
            guard var group = groups.removeValue(forKey: id) else { continue }
            retainedRows -= group.rowCount
            retainedFragments -= group.fragments
            group.advance(boundaries[id]!, budget: allowance, diagnostics: &diagnostics)
            store(group, at: id)
        }
    }

    private var allowance: ClockRelationAllowance {
        ClockRelationAllowance(limits: limits, rows: limits.totalRows - retainedRows,
                               fragments: limits.totalFragments - retainedFragments)
    }

    private mutating func store(_ group: ClockRelationGroup, at id: Int) {
        groups[id] = group
        retainedRows += group.rowCount
        retainedFragments += group.fragments
        diagnostics.totalRows = max(diagnostics.totalRows, retainedRows)
        diagnostics.totalFragments = max(diagnostics.totalFragments, retainedFragments)
        diagnostics.rows = max(diagnostics.rows, group.rowCount)
        diagnostics.receivers = max(diagnostics.receivers, group.rowCount == 0 ? 0 : group.receiverCount)
        diagnostics.laneFragments = max(diagnostics.laneFragments, group.largestLane)
    }
}

private struct ClockRelationAllowance {
    let limits: ClockRelationLimits
    let rows: Int
    let fragments: Int

    func rejection(rows proposed: Int, receivers: Int) -> ClockRelationWidening? {
        if receivers > limits.receivers { return .receivers }
        if proposed > limits.rows { return .rows }
        if proposed > rows { return .totalRows }
        if proposed > fragments / receivers { return .totalFragments }
        return nil
    }
}

private struct ClockRelationGroup {
    let transferIdentity = UUID()

    private enum History {
        case invalid, following, handoff
    }

    private struct Receiver {
        let model: ClockRelationReceiver
        var binding: ClockRelationBinding
        var history = History.invalid
        var earliestSampleOrdinal: UInt64 = 0
        // Ordinary followers use the group cursor. Retain a separate
        // receipt only while a live receiver lags on the same stream.
        var laggingOrdinal: UInt64? = nil

        func previousLevel(in row: ClockRelationRow) -> Bool? {
            switch history {
            case .invalid: nil
            case .following: row.levels[binding.stream]!
            case .handoff: row.pendingLevels![model.id]!
            }
        }

        mutating func bind(_ change: ClockRelationAttachment) {
            let prior = binding
            binding = change.binding
            let invalidated = !prior.powered || !binding.powered || prior.powerEpoch != binding.powerEpoch ||
                change.replacement != nil || change.invalidateHistory
            if invalidated {
                history = .invalid
            } else if prior.stream != binding.stream && history != .invalid {
                history = .handoff
            }
            // Equivalent rebuilds preserve both consumption and a pending fence.
            if invalidated || prior.stream != binding.stream {
                laggingOrdinal = nil
                earliestSampleOrdinal = change.earliestSampleOrdinal
            }
        }
    }

    private struct Delivery {
        let receiver: Receiver
        let previous: Receiver
        let sampled: Bool
        let priorHistory: History
        let replacement: ClosedRange<Int>?
        let control: ClockRelationRule?

        var rule: ClockRelationRule? { control ?? (sampled ? receiver.model.rule : nil) }

        func event(from prior: Bool?, to next: Bool?) -> ClockSampleTransition {
            guard sampled, let next else { return .hold }
            return switch (prior, next) {
            case (nil, _): .firstSample
            case (false?, true): .rising
            case (true?, false): .falling
            default: .hold
            }
        }
    }

    private var receivers: [Receiver]
    private(set) var samples: [UUID: SharedClockSample] = [:]
    // First occurrence order is stable because choices and receivers have
    // stable ordering. Hash iteration never controls candidate work.
    private var rows: [ClockRelationRow]?
    private var lanes: [ClockRelationLane] = []

    init(_ models: [ClockRelationReceiver]) {
        receivers = models.sorted { $0.id < $1.id }.map { Receiver(model: $0, binding: $0.binding) }
        precondition(models.allSatisfy { $0.domain.contains($0.initial) })
        precondition(Set(models.map(\.id)).count == models.count)
    }

    var receiverCount: Int { receivers.count }
    var exactRows: Set<ClockRelationRow>? { rows.map(Set.init) }
    var rowCount: Int { rows?.count ?? 0 }
    var fragments: Int {
        if let rows { return rows.count * receivers.count }
        return lanes.reduce(0) { $0 + $1.fragments }
    }
    var largestLane: Int { lanes.map(\.fragments).max() ?? 0 }

    mutating func fitInitial(budget: ClockRelationAllowance, diagnostics: inout ClockRelationDiagnostics) {
        if let reason = budget.rejection(rows: 1, receivers: receivers.count) {
            diagnostics.widening[reason, default: 0] += 1
            var available = budget.fragments
            for receiver in receivers {
                var lane = ClockRelationLane()
                let state = receiver.model.initial
                lane.unseeded.insert(state...state, in: receiver.model.domain, limit: budget.limits.laneFragments)
                Self.fitFragments(&lane, available: &available, diagnostics: &diagnostics)
                lanes.append(lane)
            }
        } else {
            rows = [ClockRelationRow(states: Dictionary(uniqueKeysWithValues: receivers.map {
                ($0.model.id, $0.model.initial)
            }), levels: [:])]
        }
    }

    func projection(receiver id: Int) -> ClockRelationLane? {
        guard let index = receivers.firstIndex(where: { $0.model.id == id }) else { return nil }
        if let rows {
            return Self.project(rows, receiver: receivers[index])
        }
        return lanes[index]
    }

    func transferScope(_ id: Int) -> ClockTransferScope? {
        guard let receiver = receivers.first(where: { $0.model.id == id }) else { return nil }
        let history: ClockTransferReceiverState.Validity = switch receiver.history {
        case .invalid: .invalid
        case .following: .following
        case .handoff: .handoff
        }
        let receipt = watermark(receiver: id).map {
            SharedClockConsumptionReceipt(sample: $0.sample, context: $0.binding.consumptionContext, localOrdinal: nil)
        }
        return .init(binding: receiver.binding, validity: history, receipt: receipt,
                     earliestSampleOrdinal: receiver.earliestSampleOrdinal,
                     current: samples[receiver.binding.stream])
    }

    func transferReceiver(_ id: Int) -> ClockTransferReceiverState? {
        guard let receiver = receivers.first(where: { $0.model.id == id }),
              let lane = projection(receiver: id), let scope = transferScope(id) else { return nil }
        return .init(model: receiver.model, binding: scope.binding, validity: scope.validity,
                     predecessor: lane, receipt: scope.receipt, localOrdinal: nil,
                     earliestSampleOrdinal: scope.earliestSampleOrdinal, current: scope.current)
    }

    var transferReceiverIDs: Set<Int> { Set(receivers.map { $0.model.id }) }

    func transferBinding(_ id: Int) -> ClockRelationBinding? {
        receivers.first { $0.model.id == id }?.binding
    }

    func watermark(receiver id: Int) -> ClockRelationWatermark? {
        guard let receiver = receivers.first(where: { $0.model.id == id }) else { return nil }
        if let ordinal = receiver.laggingOrdinal {
            return ClockRelationWatermark(binding: receiver.binding,
                                          sample: .init(stream: receiver.binding.stream, ordinal: ordinal))
        }
        guard receiver.history == .following, let sample = samples[receiver.binding.stream] else { return nil }
        return ClockRelationWatermark(binding: receiver.binding, sample: sample.id)
    }

    mutating func advance(_ boundary: ClockRelationBoundary, budget: ClockRelationAllowance,
                          diagnostics: inout ClockRelationDiagnostics) {
        let previous = receivers
        var replacements: [Int: ClosedRange<Int>] = [:]
        for index in receivers.indices {
            let id = receivers[index].model.id
            guard let change = boundary.attachments[id], change.binding.supersedes(receivers[index].binding) else { continue }
            receivers[index].bind(change)
            if let states = change.replacement {
                let domain = receivers[index].model.domain
                precondition(domain.contains(states.lowerBound) && domain.contains(states.upperBound))
                replacements[id] = states
            }
        }

        let streams = Set(receivers.map(\.binding.stream))
        let priorSamples = boundary.deliveryReceivers == nil ? nil : samples
        samples = samples.filter { streams.contains($0.key) }
        var fresh: [UUID: SharedClockSample] = [:]
        var delivered: Set<UUID> = []
        for (stream, sample) in boundary.samples where streams.contains(stream) {
            precondition(sample.id.stream == stream)
            if let prior = samples[stream], prior.id.ordinal >= sample.id.ordinal {
                if prior.id == sample.id {
                    precondition(prior == sample, "A clock sample must be immutable")
                    delivered.insert(stream)
                }
                continue
            }
            samples[stream] = sample
            fresh[stream] = sample
            delivered.insert(stream)
        }

        var deliveries: [Delivery] = []
        for index in receivers.indices {
            let binding = receivers[index].binding
            let id = receivers[index].model.id
            let priorHistory = receivers[index].history
            let selected = boundary.deliveryReceivers?.contains(id) ?? true
            let sampled = selected && binding.powered && delivered.contains(binding.stream) &&
                samples[binding.stream]!.id.ordinal >= receivers[index].earliestSampleOrdinal &&
                (priorHistory != .following || fresh[binding.stream] != nil)
            if sampled {
                receivers[index].history = .following
                receivers[index].laggingOrdinal = nil
            } else if !selected && priorHistory == .following && fresh[binding.stream] != nil {
                receivers[index].history = .handoff
                receivers[index].laggingOrdinal = priorSamples![binding.stream]!.id.ordinal
            }
            let control = boundary.controls[id]
            deliveries.append(Delivery(receiver: receivers[index], previous: previous[index],
                                       sampled: sampled, priorHistory: priorHistory, replacement: replacements[id],
                                       control: binding.powered && control?.binding == binding ? control?.rule : nil))
        }

        let wholeRow = boundary.wholeRow
        if let wholeRow {
            precondition(wholeRow.maximumSuccessors > 0 && !wholeRow.receivers.isEmpty)
            precondition(wholeRow.receivers.isSubset(of: Set(receivers.map { $0.model.id })))
            precondition(wholeRow.receivers.isDisjoint(with: boundary.controls.keys),
                         "Owned lanes receive their controls through the row rule")
        }
        guard wholeRow?.applyWithoutClock == true || !fresh.isEmpty || deliveries.contains(where: {
            $0.sampled || $0.control != nil || $0.replacement != nil || $0.previous.binding != $0.receiver.binding
        }) else { return }

        let beganExact = rows != nil
        if let priorRows = rows {
            let choices = orderedChoices(fresh)
            if let next = advanceExact(priorRows, choices: choices, deliveries: deliveries, streams: streams, wholeRow: wholeRow,
                                       budget: budget, diagnostics: &diagnostics) {
                rows = next
                return
            }
            // Recompute from every old row. A partially generated exact
            // result can omit feasible successors and must never be used.
            lanes = previous.map { Self.project(priorRows, receiver: $0) }
            rows = nil
        }

        var available = budget.fragments
        for index in deliveries.indices {
            var lane = Self.advanceLane(lanes[index], delivery: deliveries[index], samples: samples, wholeRow: wholeRow,
                                        limit: budget.limits.laneFragments, diagnostics: &diagnostics)
            Self.fitFragments(&lane, available: &available, diagnostics: &diagnostics)
            lanes[index] = lane
        }
        // Recovery is a separate candidate expansion. Defer it after an
        // exact attempt so a boundary cannot spend the candidate budget twice.
        if !beganExact && wholeRow == nil { recover(budget: budget, diagnostics: &diagnostics) }
    }

    private func advanceExact(_ rows: [ClockRelationRow], choices: [(UUID, [Bool])],
                              deliveries: [Delivery], streams: Set<UUID>, wholeRow: ClockRelationRowRule?,
                              budget: ClockRelationAllowance,
                              diagnostics: inout ClockRelationDiagnostics) -> [ClockRelationRow]? {
        let maximum = budget.limits.candidates / rows.count
        guard let clockVariants = Self.variantCount(choices, maximum: maximum) else {
            diagnostics.widening[.candidates, default: 0] += 1
            return nil
        }
        var variants = clockVariants
        var replacements: [Int: (first: Int, count: Int)] = [:]
        for delivery in deliveries {
            guard let states = delivery.replacement else { continue }
            let (span, overflow) = states.upperBound.subtractingReportingOverflow(states.lowerBound)
            guard !overflow && span < maximum / variants else {
                diagnostics.widening[.candidates, default: 0] += 1
                return nil
            }
            replacements[delivery.receiver.model.id] = (states.lowerBound, span + 1)
            variants *= span + 1
        }
        let branchLimit = wholeRow?.maximumSuccessors ?? 1
        guard variants <= maximum / branchLimit else {
            diagnostics.widening[.candidates, default: 0] += 1
            return nil
        }
        diagnostics.candidates = max(diagnostics.candidates, rows.count * variants * branchLimit)
        var next: [ClockRelationRow] = []
        var seen: Set<ClockRelationRow> = []
        var evaluated = 0
        for row in rows {
            for variant in 0..<variants {
                var levels = row.levels.filter { streams.contains($0.key) }
                Self.assign(choices, variant: variant, levels: &levels)
                var states = row.states
                var pendingLevels: [Int: Bool]?
                var inputStates = row.states
                var events: [Int: ClockSampleTransition] = [:]
                var stateVariant = variant / clockVariants
                for delivery in deliveries {
                    let id = delivery.receiver.model.id
                    let before: Int
                    if let replacement = replacements[id] {
                        before = replacement.first + stateVariant % replacement.count
                        stateVariant /= replacement.count
                    } else {
                        before = states[id]!
                    }
                    var event = ClockSampleTransition.hold
                    if delivery.sampled {
                        let prior = delivery.priorHistory == .invalid ? nil : delivery.previous.previousLevel(in: row)
                        event = delivery.event(from: prior, to: levels[delivery.receiver.binding.stream])
                    } else if delivery.receiver.history == .handoff {
                        if pendingLevels == nil { pendingLevels = [:] }
                        pendingLevels![id] = delivery.previous.previousLevel(in: row)!
                    }
                    if wholeRow != nil {
                        inputStates[id] = before
                        events[id] = event
                    }
                    if wholeRow?.receivers.contains(id) == true { continue }
                    let after = delivery.rule?.step(before, event) ?? before
                    precondition(delivery.receiver.model.domain.contains(after))
                    states[id] = after
                }
                let input = ClockRelationRowInput(predecessor: row, inputStates: inputStates,
                                                   levels: levels, events: events)
                for branch in 0..<branchLimit {
                    evaluated += 1
                    var result = states
                    if let wholeRow {
                        guard let patch = wholeRow.successor(input, branch) else {
                            precondition(branch != 0, "Every predecessor choice needs a successor")
                            continue
                        }
                        precondition(Set(patch.keys) == wholeRow.receivers)
                        for delivery in deliveries where wholeRow.receivers.contains(delivery.receiver.model.id) {
                            let id = delivery.receiver.model.id
                            let state = patch[id]!
                            precondition(delivery.receiver.model.domain.contains(state))
                            result[id] = state
                        }
                    }
                    let successor = ClockRelationRow(states: result, levels: levels, pendingLevels: pendingLevels)
                    if seen.contains(successor) { continue }
                    if let reason = budget.rejection(rows: next.count + 1, receivers: receivers.count) {
                        diagnostics.widening[reason, default: 0] += 1
                        diagnostics.evaluatedCandidates = max(diagnostics.evaluatedCandidates, evaluated)
                        return nil
                    }
                    seen.insert(successor)
                    next.append(successor)
                }
            }
        }
        diagnostics.evaluatedCandidates = max(diagnostics.evaluatedCandidates, evaluated)
        return next
    }

    private static func project(_ rows: [ClockRelationRow], receiver: Receiver) -> ClockRelationLane {
        var lane = ClockRelationLane()
        for row in rows {
            let prior = receiver.previousLevel(in: row)
            let state = row.states[receiver.model.id]!
            // The source relation already has a bounded number of rows.
            lane[prior].insert(state...state, in: receiver.model.domain, limit: rows.count)
        }
        return lane
    }

    private static func advanceLane(_ before: ClockRelationLane, delivery: Delivery,
                                    samples: [UUID: SharedClockSample], wholeRow: ClockRelationRowRule?,
                                    limit: Int,
                                    diagnostics: inout ClockRelationDiagnostics) -> ClockRelationLane {
        let domain = delivery.receiver.model.domain
        let binding = delivery.receiver.binding
        var next = ClockRelationLane()
        for oldLevel in [nil, false, true] as [Bool?] {
            let source = before[oldLevel]
            guard source != .empty else { continue }
            let prior = delivery.priorHistory == .invalid ? nil : oldLevel
            let targets: [Bool?]
            if delivery.sampled {
                targets = levels(for: samples[binding.stream]!.level).map(Optional.some)
            } else {
                targets = [prior]
            }
            for target in targets {
                let event = delivery.event(from: prior, to: target)
                let ranges = delivery.replacement.map { [$0] } ?? source.ranges(in: domain)
                for range in ranges {
                    let result: ClosedRange<Int>
                    if let wholeRow, wholeRow.receivers.contains(delivery.receiver.model.id) {
                        result = wholeRow.coarseCover?(delivery.receiver.model.id, range, event) ?? domain
                    } else if let rule = delivery.rule {
                        if range.lowerBound == range.upperBound {
                            let state = rule.step(range.lowerBound, event)
                            result = state...state
                        } else {
                            result = rule.interval?(range, event) ?? domain
                        }
                    } else {
                        result = range
                    }
                    if next[target].insert(result, in: domain, limit: limit) {
                        diagnostics.widening[.laneFragments, default: 0] += 1
                    }
                }
            }
        }
        if next.fragments > limit {
            diagnostics.widening[.laneFragments, default: 0] += 1
            next.useImplicitDomains()
        }
        return next
    }

    private static func fitFragments(_ lane: inout ClockRelationLane, available: inout Int,
                                     diagnostics: inout ClockRelationDiagnostics) {
        if lane.fragments > available {
            diagnostics.widening[.totalFragments, default: 0] += 1
            lane.useImplicitDomains()
        }
        available -= lane.fragments
    }

    private mutating func recover(budget: ClockRelationAllowance, diagnostics: inout ClockRelationDiagnostics) {
        // In coarse form the predecessor bit is lane-conditioned. A
        // singleton state alone cannot reconstruct its historical lineage.
        guard !receivers.contains(where: { $0.history == .handoff }),
              budget.rejection(rows: 1, receivers: receivers.count) == nil else { return }
        var states: [Int: Int] = [:]
        for (receiver, lane) in zip(receivers, lanes) {
            guard let state = lane.singleton(in: receiver.model.domain) else { return }
            states[receiver.model.id] = state
        }
        // Every receiver has coalesced to a single state for all levels.
        // These exogenous stream levels are independent by construction.
        let choices = orderedChoices(samples)
        guard let count = Self.variantCount(choices, maximum: budget.limits.candidates),
              budget.rejection(rows: count, receivers: receivers.count) == nil else { return }

        var recovered: [ClockRelationRow] = []
        for variant in 0..<count {
            var levels: [UUID: Bool] = [:]
            Self.assign(choices, variant: variant, levels: &levels)
            recovered.append(ClockRelationRow(states: states, levels: levels))
        }
        diagnostics.candidates = max(diagnostics.candidates, count)
        diagnostics.evaluatedCandidates = max(diagnostics.evaluatedCandidates, count)
        rows = recovered
        lanes = []
    }

    private func orderedChoices(_ samples: [UUID: SharedClockSample]) -> [(UUID, [Bool])] {
        var seen: Set<UUID> = []
        return receivers.compactMap { receiver in
            let stream = receiver.binding.stream
            guard let sample = samples[stream], seen.insert(stream).inserted else { return nil }
            return (stream, Self.levels(for: sample.level))
        }
    }

    private static func levels(for symbol: LogicState) -> [Bool] {
        switch symbol {
        case .low: [false]
        case .high: [true]
        case .undefined, .highImpedance: [false, true]
        }
    }

    private static func variantCount(_ choices: [(UUID, [Bool])], maximum: Int) -> Int? {
        guard maximum > 0 else { return nil }
        var count = 1
        for (_, levels) in choices {
            guard count <= maximum / levels.count else { return nil }
            count *= levels.count
        }
        return count
    }

    private static func assign(_ choices: [(UUID, [Bool])], variant: Int, levels: inout [UUID: Bool]) {
        var index = variant
        for (stream, options) in choices {
            levels[stream] = options[index % options.count]
            index /= options.count
        }
    }
}

// MARK: - Transaction-scoped transfer authority

/// A descriptive view. Transfer admission takes sealed Receiver handles,
/// never a separately supplied view, receipt or snapshot identifier.
struct ClockTransferReceiverState {
    enum Validity: Equatable { case invalid, following, handoff }
    let model: ClockRelationReceiver
    let binding: ClockRelationBinding
    let validity: Validity
    let predecessor: ClockRelationLane
    let receipt: SharedClockConsumptionReceipt?
    let localOrdinal: UInt64?
    let earliestSampleOrdinal: UInt64
    let current: SharedClockSample?
}

private struct ClockTransferScope {
    let binding: ClockRelationBinding
    let validity: ClockTransferReceiverState.Validity
    let receipt: SharedClockConsumptionReceipt?
    let earliestSampleOrdinal: UInt64
    let current: SharedClockSample?
}

enum ClockTransferElectricalDecision: Equatable {
    enum Rejection: Equatable {
        case expiredSnapshot, wrongReceiver, wrongSnapshot, unpowered
        case wrongPublication, missingReceipt, invalidReceipt, beforeFence
    }

    case awaitingPublication, seed, deliver, alreadyConsumed, unsupported(Rejection)

    var permitsAdmission: Bool {
        if case .unsupported = self { return false }
        return true
    }
}

enum ClockTransferHistoricalDecision: Equatable {
    enum Rejection: Equatable { case missingCorrespondence, wrongGeneration, widenedSource }
    case retainedExact, provenIndependence, conservativeProjection, unsupported(Rejection)
}

/// Holds one copy-on-write source generation. A receiver handle contains
/// only its source lease and receiver key. Expiry releases the backing even
/// when callers retain the handle itself.
final class ClockTransferSnapshot {
    struct Owner: Equatable {
        fileprivate let relation: UUID
        fileprivate let receiver: Int
    }

    struct Receiver {
        fileprivate let snapshot: ClockTransferSnapshot
        fileprivate let id: Int
    }

    struct IndependentPartition {
        fileprivate let snapshot: ClockTransferSnapshot
        fileprivate let left: Set<Int>
        fileprivate let right: Set<Int>
    }

    struct Admission: Equatable {
        let electrical: ClockTransferElectricalDecision
        let historical: ClockTransferHistoricalDecision

        var supported: Bool {
            guard electrical.permitsAdmission else { return false }
            if case .unsupported = historical { return false }
            return true
        }
    }

    enum Policy {
        /// Accept the complete, retained exact relation from this lease.
        case exact(correspondence: ClockTransferSnapshot?)
        case exactPartition(IndependentPartition)
        /// Explicit permission to project into clock-conditioned lanes.
        case conservative
    }

    let relationIdentity: UUID
    let generation = UUID()
    private var source: ClockRelationGroup?
    private var local: (state: ClockTransferReceiverState, rows: Set<ClockRelationRow>?)?

    fileprivate init(_ source: ClockRelationGroup) {
        relationIdentity = source.transferIdentity
        self.source = source
    }

    fileprivate init(local state: ClockTransferReceiverState, rows: Set<ClockRelationRow>?, identity: UUID) {
        relationIdentity = identity
        self.local = (state, rows)
    }

    private var active: Bool { source != nil || local != nil }
    private var isExact: Bool { (source?.rowCount ?? 0) > 0 || local?.rows != nil }

    fileprivate func expire() {
        source = nil
        local = nil
    }

    func receiver(_ id: Int) -> Receiver? {
        guard local?.state.model.id == id || source?.transferBinding(id) != nil else { return nil }
        return Receiver(snapshot: self, id: id)
    }

    func owner(of id: Int) -> Owner? {
        guard receiver(id) != nil else { return nil }
        return Owner(relation: relationIdentity, receiver: id)
    }

    func state(of receiver: Receiver) -> ClockTransferReceiverState? {
        guard receiver.snapshot === self else { return nil }
        if local?.state.model.id == receiver.id { return local?.state }
        return source?.transferReceiver(receiver.id)
    }

    func exactRows() -> Set<ClockRelationRow>? { source?.exactRows ?? local?.rows }

    /// Certify factorisation of the complete retained relation itself.
    /// Stream disjointness allows this representation to check two factors,
    /// but does not by itself establish independence.
    func proveIndependence(left: Set<Int>, right: Set<Int>) -> IndependentPartition? {
        guard let source, let rows = source.exactRows,
              !left.isEmpty, !right.isEmpty, left.isDisjoint(with: right),
              left.union(right) == source.transferReceiverIDs else { return nil }
        let leftStreams = Set(left.compactMap { source.transferBinding($0)?.stream })
        let rightStreams = Set(right.compactMap { source.transferBinding($0)?.stream })
        guard leftStreams.isDisjoint(with: rightStreams) else { return nil }
        func count(_ ids: Set<Int>, streams: Set<UUID>) -> Int {
            Set(rows.map { row in
                let pending = row.pendingLevels?.filter { ids.contains($0.key) }
                return ClockRelationRow(states: row.states.filter { ids.contains($0.key) },
                    levels: row.levels.filter { streams.contains($0.key) },
                    pendingLevels: pending?.isEmpty == false ? pending : nil)
            }).count
        }
        // For disjoint projections the relation is already a subset of
        // their product. Equal cardinality proves equality without expansion.
        guard count(left, streams: leftStreams) * count(right, streams: rightStreams) == rows.count else {
            return nil
        }
        return IndependentPartition(snapshot: self, left: left, right: right)
    }

    func assess(_ receiver: Receiver, expectedReceiver: Owner,
                publication: SharedClockSample?, policy: Policy) -> Admission {
        let electrical = assessElectrical(receiver, expectedReceiver: expectedReceiver, publication: publication)
        let historical: ClockTransferHistoricalDecision
        switch policy {
        case .exact(let correspondence):
            if let correspondence {
                if correspondence !== self || !active {
                    historical = .unsupported(.wrongGeneration)
                } else if !isExact {
                    historical = .unsupported(.widenedSource)
                } else {
                    historical = .retainedExact
                }
            } else {
                historical = .unsupported(.missingCorrespondence)
            }
        case .exactPartition(let proof):
            historical = active && proof.snapshot === self &&
                (proof.left.contains(receiver.id) || proof.right.contains(receiver.id))
                ? .provenIndependence : .unsupported(.wrongGeneration)
        case .conservative:
            historical = active ? .conservativeProjection : .unsupported(.wrongGeneration)
        }
        return Admission(electrical: electrical, historical: historical)
    }

    private func scope(of id: Int) -> ClockTransferScope? {
        if let state = local?.state, state.model.id == id {
            return .init(binding: state.binding, validity: state.validity, receipt: state.receipt,
                         earliestSampleOrdinal: state.earliestSampleOrdinal, current: state.current)
        }
        return source?.transferScope(id)
    }

    private func assessElectrical(_ receiver: Receiver, expectedReceiver: Owner,
                                  publication: SharedClockSample?) -> ClockTransferElectricalDecision {
        guard active else { return .unsupported(.expiredSnapshot) }
        guard receiver.snapshot === self else { return .unsupported(.wrongSnapshot) }
        guard expectedReceiver.relation == relationIdentity, receiver.id == expectedReceiver.receiver,
              let view = scope(of: receiver.id) else {
            return .unsupported(.wrongReceiver)
        }
        guard view.binding.powered else { return .unsupported(.unpowered) }
        guard publication == view.current else { return .unsupported(.wrongPublication) }
        guard let publication else { return .awaitingPublication }
        guard publication.id.ordinal >= view.earliestSampleOrdinal else { return .unsupported(.beforeFence) }
        guard let receipt = view.receipt else {
            switch view.validity {
            case .invalid: return .seed
            case .handoff: return .deliver
            case .following: return .unsupported(.missingReceipt)
            }
        }
        let decision = SharedClockTransferDecision.assess(.consumed(receipt),
            in: view.binding.consumptionContext, destination: publication)
        switch decision {
        case .deliver: return .deliver
        case .alreadyConsumed: return .alreadyConsumed
        case .unsupported: return .unsupported(.invalidReceipt)
        }
    }
}

/// Opt-in local donor. Its model, binding, history and consumption receipt
/// are owned together. This adapter covers a fixed single-receiver binding.
/// Production receiver paths continue to use their existing histories.
struct TransferableLocalClockReceiver {
    private let identity = UUID()
    private let model: ClockRelationReceiver
    private var history: CorrelatedClockHistory<Int>
    private var current: SharedClockSample?

    init(_ model: ClockRelationReceiver) {
        precondition(model.domain.contains(model.initial))
        self.model = model
        history = CorrelatedClockHistory(initialState: model.initial)
    }

    @discardableResult
    mutating func consume(_ sample: SharedClockSample) -> Bool {
        let model = self.model
        guard model.binding.powered, history.consumeShared(sample, in: model.binding.consumptionContext, applying: {
            let successor = model.rule.step($0, $1)
            precondition(model.domain.contains(successor))
            return CollectionOfOne(successor)
        }) else { return false }
        current = sample
        return true
    }

    mutating func withTransferSnapshot<Result>(
        _ body: (ClockTransferSnapshot) throws -> Result
    ) rethrows -> Result {
        let limits = ClockRelationLimits()
        let exact = history.candidateCount <= limits.rows
        var lane = ClockRelationLane()
        var rows: Set<ClockRelationRow> = []
        if exact {
            history.forEachClockCandidate { state, level in
                lane[level].insert(state...state, in: model.domain, limit: limits.laneFragments)
                let levels = level.map { [model.binding.stream: $0] } ?? [:]
                rows.insert(.init(states: [model.id: state], levels: levels))
            }
        } else {
            var bounds: [Bool?: ClosedRange<Int>] = [:]
            history.forEachClockCandidate { state, level in
                let prior = bounds[level] ?? (state...state)
                bounds[level] = min(state, prior.lowerBound)...max(state, prior.upperBound)
            }
            for (level, range) in bounds {
                lane[level].insert(range, in: model.domain, limit: 1)
            }
        }
        let receipt: SharedClockConsumptionReceipt?
        if case .consumed(let value) = history.sharedReceipt { receipt = value }
        else { receipt = nil }
        let state = ClockTransferReceiverState(model: model, binding: model.binding,
            validity: current == nil ? .invalid : .following, predecessor: lane,
            receipt: receipt, localOrdinal: receipt?.localOrdinal, earliestSampleOrdinal: 0, current: current)
        let snapshot = ClockTransferSnapshot(local: state, rows: exact ? rows : nil, identity: identity)
        defer { snapshot.expire() }
        return try body(snapshot)
    }
}
