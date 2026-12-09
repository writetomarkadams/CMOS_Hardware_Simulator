import SwiftUI

enum ScopeWaveformPlot {
    static func draw(in context: GraphicsContext, size: CGSize, axis: ScopeTimeAxis,
                      capturedThrough: Double, triggerTime: Double?, holdAnalogue: Bool,
                      traces: [[ScopeSample]], voltageRange: Double) {
        let window = axis.window
        let left = ScopeTimeAxis.left
        let width = axis.plotWidth
        let laneHeight = size.height / CGFloat(Oscilloscope.channelCount)
        var grid = Path()
        for division in 0...ScopeTimeAxis.divisions {
            let x = axis.x(at: Double(division) / Double(ScopeTimeAxis.divisions))
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: size.height))
        }
        for channel in 1..<Oscilloscope.channelCount {
            let y = CGFloat(channel) * laneHeight
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(grid, with: .color(.white.opacity(0.19)), lineWidth: 0.5)

        if let triggerTime, let x = axis.visibleX(for: triggerTime) {
            var marker = Path()
            marker.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)])
            context.stroke(marker, with: .color(.red.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            context.draw(Text("T").font(.caption.bold()).foregroundStyle(.red),
                         at: CGPoint(x: x + 4, y: 2), anchor: .topLeading)
        }

        for channel in 0..<Oscilloscope.channelCount {
            let samples = traces[channel]
            let colour = oscilloscopeChannelColours[channel]
            let top = CGFloat(channel) * laneHeight
            let last = samples.last(where: { $0.time <= window.upperBound })?.value
            let label: String
            switch last {
            case .voltage(let volts): label = volts.formatted(.number.precision(.fractionLength(1))) + " V"
            case .logic(.high): label = "HIGH"
            case .logic(.low): label = "LOW"
            case .logic(.highImpedance): label = "Z"
            case .logic(.undefined): label = "X"
            case nil: label = "—"
            }
            context.draw(Text("CH \(channel + 1)  \(label)").font(.system(size: 8)).foregroundStyle(colour),
                         at: CGPoint(x: 3, y: top + laneHeight / 2), anchor: .leading)

            var traceContext = context
            traceContext.clip(to: Path(CGRect(x: left, y: top, width: width, height: laneHeight)))
            func point(_ time: Double, _ value: ScopeValue) -> CGPoint {
                let level: Double
                switch value {
                case .voltage(let volts): level = volts / voltageRange
                case .logic(.high): level = 1
                case .logic(.low): level = 0
                case .logic(.highImpedance): level = 0.35
                case .logic(.undefined): level = 0.65
                }
                return CGPoint(x: axis.x(for: time),
                               y: top + laneHeight * (0.85 - 0.7 * level))
            }

            var known = Path()
            var other = Path()
            var lastDigitalEdgeColumn: Int?
            for (index, sample) in samples.enumerated() {
                let next = index + 1 < samples.count ? samples[index + 1] : nil
                guard let segment = ScopeTraceSegment.clip(sample, next: next, through: capturedThrough,
                                                          window: window, holdAnalogue: holdAnalogue)
                else { continue }
                let start = point(segment.start.time, segment.start.value)
                let end = point(segment.end.time, segment.end.value)
                switch sample.value {
                case .logic(.undefined), .logic(.highImpedance):
                    other.move(to: start)
                    other.addLine(to: end)
                default:
                    known.move(to: start)
                    known.addLine(to: end)
                    if let edge = segment.digitalEdge {
                        let column = Int(end.x.rounded())
                        if column != lastDigitalEdgeColumn {
                            known.addLine(to: point(segment.end.time, edge))
                            lastDigitalEdgeColumn = column
                        }
                    }
                }
            }
            traceContext.stroke(known, with: .color(colour), lineWidth: 1.2)
            traceContext.stroke(other, with: .color(colour.opacity(0.7)),
                                style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        }
    }
}
