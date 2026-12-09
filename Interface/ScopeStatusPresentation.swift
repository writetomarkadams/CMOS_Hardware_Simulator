import SwiftUI

struct ScopeStatusPresentation {
    enum Display: String {
        case held = "Capture held"
        case postTrigger = "Post-trigger"
        case live = "Live window"
        case frozen = "Frozen window"
        case waiting = "Waiting"
        case empty = "No capture"
    }

    let acquiring: Bool
    let display: Display
    let triggerDetail: String
    let triggerUnconnected: Bool
    let bufferLimit: Set<Int>
    let partialPreTrigger: Set<Int>

    init(scope: Oscilloscope, triggerConnected: Bool) {
        acquiring = scope.running
        if let capture = scope.displayedCapture {
            display = .held
            bufferLimit = capture.capacityLimitedChannels
            partialPreTrigger = capture.missingPreTriggerChannels
        } else {
            bufferLimit = []
            partialPreTrigger = []
            if scope.displayedTrigger != nil {
                display = .postTrigger
            } else if scope.acquisitionMode == .auto {
                display = acquiring ? .live : .frozen
            } else {
                display = acquiring ? .waiting : .empty
            }
        }

        triggerUnconnected = scope.triggerStatus == .armed && !triggerConnected
        switch scope.triggerStatus {
        case .stopped: triggerDetail = "Acquisition stopped"
        case .triggered: triggerDetail = "Collecting post-trigger samples"
        case .armed: triggerDetail = triggerConnected ? "Trigger armed" : "Trigger source unconnected"
        }
    }

    var acquisitionTitle: String { acquiring ? "Acquiring" : "Stopped" }
}

struct ScopeStatusBadge: View {
    let title: String
    let width: CGFloat

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(width: width, height: 21)
            .background(.quaternary, in: .rect(cornerRadius: 5))
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
    }
}
