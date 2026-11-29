import Foundation

struct SharedClockConsumptionContext: Equatable {
    let stream: UUID
    let attachmentEpoch: UInt64
    let powerEpoch: UInt64
}

struct SharedClockConsumptionReceipt: Equatable {
    let sample: SharedClockSampleID
    let context: SharedClockConsumptionContext
    /// Set only when the receiver also maintains a local observation sequence.
    let localOrdinal: UInt64?
}

enum SharedClockReceiptStatus: Equatable {
    case absent
    case obsolete
    indirect case consumed(SharedClockConsumptionReceipt)
}

enum SharedClockTransferDecision: Equatable {
    enum Rejection: Equatable {
        case missingReceipt, obsoleteReceipt, staleDestination, missingRealisation
    }

    case deliver, alreadyConsumed, unsupported(Rejection)

    /// Existing receipt-only preflight. A caller requiring historical
    /// correspondence must supply evidence at every electrical level.
    /// Verified transfer additionally binds the receipt to its snapshot.
    static func assess(_ status: SharedClockReceiptStatus,
                       in context: SharedClockConsumptionContext,
                       destination: SharedClockSample,
                       requiresRowCorrelation: Bool = false,
                       hasRowCorrelation: Bool = false) -> Self {
        switch status {
        case .absent: return .unsupported(.missingReceipt)
        case .obsolete: return .unsupported(.obsoleteReceipt)
        case .consumed(let receipt):
            guard receipt.context == context,
                  receipt.sample.stream == context.stream,
                  destination.id.stream == context.stream else { return .unsupported(.obsoleteReceipt) }
            guard receipt.sample.ordinal <= destination.id.ordinal else { return .unsupported(.staleDestination) }
            if requiresRowCorrelation && !hasRowCorrelation {
                return .unsupported(.missingRealisation)
            }
            return receipt.sample == destination.id ? .alreadyConsumed : .deliver
        }
    }
}
