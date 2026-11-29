/// A normalized finite set of ordinal device states. Empty and full-domain
/// sets are implicit, so either can be retained with no fragment budget.
enum ClockRelationIntervals: Equatable {
    case empty
    case ranges([ClosedRange<Int>])
    case domain

    var fragments: Int {
        if case .ranges(let ranges) = self { return ranges.count }
        return 0
    }

    func ranges(in domain: ClosedRange<Int>) -> [ClosedRange<Int>] {
        switch self {
        case .empty: []
        case .ranges(let ranges): ranges
        case .domain: [domain]
        }
    }

    func contains(_ value: Int, in domain: ClosedRange<Int>) -> Bool {
        ranges(in: domain).contains { $0.contains(value) }
    }

    func singleton(in domain: ClosedRange<Int>) -> Int? {
        switch self {
        case .domain where domain.lowerBound == domain.upperBound: domain.lowerBound
        case .ranges(let ranges) where ranges.count == 1 && ranges[0].lowerBound == ranges[0].upperBound:
            ranges[0].lowerBound
        default: nil
        }
    }

    /// Inserts a range using at most one scratch fragment beyond the retained
    /// limit. Returns true if a conservative hull replaced a fragmented union.
    @discardableResult
    mutating func insert(_ range: ClosedRange<Int>, in domain: ClosedRange<Int>, limit: Int) -> Bool {
        precondition(domain.contains(range.lowerBound) && domain.contains(range.upperBound))
        if self == .domain { return false }
        var merged = range
        var normalized: [ClosedRange<Int>] = []
        var inserted = false
        for existing in ranges(in: domain) {
            if Self.separated(existing.upperBound, merged.lowerBound) {
                normalized.append(existing)
            } else if Self.separated(merged.upperBound, existing.lowerBound) {
                if !inserted {
                    normalized.append(merged)
                    inserted = true
                }
                normalized.append(existing)
            } else {
                merged = min(merged.lowerBound, existing.lowerBound)...max(merged.upperBound, existing.upperBound)
            }
        }
        if !inserted { normalized.append(merged) }
        if normalized.count > limit {
            let hull = normalized[0].lowerBound...normalized[normalized.count - 1].upperBound
            self = limit == 0 || hull == domain ? .domain : .ranges([hull])
            return true
        }
        self = normalized == [domain] ? .domain : .ranges(normalized)
        return false
    }

    private static func separated(_ upper: Int, _ lower: Int) -> Bool {
        upper < lower && upper + 1 < lower
    }
}

struct ClockRelationLane: Equatable {
    var unseeded = ClockRelationIntervals.empty
    var low = ClockRelationIntervals.empty
    var high = ClockRelationIntervals.empty

    subscript(level: Bool?) -> ClockRelationIntervals {
        get {
            switch level {
            case nil: unseeded
            case false?: low
            case true?: high
            }
        }
        set {
            switch level {
            case nil: unseeded = newValue
            case false?: low = newValue
            case true?: high = newValue
            }
        }
    }

    var fragments: Int { unseeded.fragments + low.fragments + high.fragments }

    func singleton(in domain: ClosedRange<Int>) -> Int? {
        let feasible = [unseeded, low, high].filter { $0 != .empty }
        guard let value = feasible.first?.singleton(in: domain),
              feasible.allSatisfy({ $0.singleton(in: domain) == value }) else { return nil }
        return value
    }

    mutating func useImplicitDomains() {
        if unseeded != .empty { unseeded = .domain }
        if low != .empty { low = .domain }
        if high != .empty { high = .domain }
    }
}
