import AppKit
import SwiftUI

let oscilloscopeChannelColours: [Color] = [.yellow, .cyan, .green, .pink]

struct OscilloscopeView: View {
    let bench: Workbench
    @Binding var voltageRange: Double
    @Binding var cursors: ScopeTimeCursors
    @Binding var navigation: ScopeNavigation
    @State private var dragX: CGFloat = 0
    @GestureState private var dragging = false
    let placementLabel: String
    let changePlacement: () -> Void

    private let spans = [0.001, 0.01, 0.1, 1.0, 10.0, 60.0]
    private var scope: Oscilloscope { bench.scope }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(placementLabel, action: changePlacement)
                Spacer()
                Toggle("Cursors", isOn: $cursors.isVisible)
                    .toggleStyle(.button)
                    .help("Show or hide the two time cursors")
                Button(scope.running ? "Freeze" : "Run") {
                    scope.setRunning(!scope.running)
                    bench.refreshScope()
                }
                Button("Clear") {
                    scope.clear()
                    bench.refreshScope()
                }
                .help("Clear the waveforms and re-arm the pulse indicators")
                Text(scope.triggerStatus.rawValue)
                    .font(.caption.weight(.medium))
                    .accessibilityLabel("Trigger status: " + scope.triggerStatus.rawValue)
            }
            HStack {
                ForEach(0..<Oscilloscope.channelCount, id: \.self) { channel in
                    VStack(alignment: .leading, spacing: 3) {
                        probeMenu(channel)
                        if bench.scopeProbes[channel] != nil {
                            let seen = scope.pulseSeenChannels.contains(channel)
                            Label(seen ? "Pulse seen" : "No pulse seen",
                                  systemImage: seen ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(seen ? oscilloscopeChannelColours[channel] : .secondary)
                                .help("Latches when the signal rises from LOW to HIGH while the scope is running")
                        }
                    }
                }
            }
            HStack {
                Picker("Acquisition window", selection: Binding(get: { scope.span }, set: scope.setSpan)) {
                    ForEach(spans, id: \.self) { span in
                        Text(span < 1 ? "\(Int(span * 1000)) ms" : "\(Int(span)) s").tag(span)
                    }
                }
                .fixedSize()
                Picker("Voltage range", selection: $voltageRange) {
                    ForEach([2.0, 5.0, 10.0], id: \.self) { Text("0–\(Int($0)) V").tag($0) }
                }
                .fixedSize()
            }
            triggerControls
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: !scope.running || bench.scopeProbes.isEmpty)) { _ in
                let capture = scope.window
                let trigger = scope.displayedTrigger
                let traces = (0..<Oscilloscope.channelCount).map { scope.displayedSamples(channel: $0) }
                waveform(capture: capture, triggerTime: trigger?.time,
                         capturedThrough: scope.displayedThrough, traces: traces)
            }
        }
        .padding(12)
        .onChange(of: scope.displayedTrigger) { _, _ in navigation.fit() }
        .onChange(of: dragging) { _, active in
            if !active { dragX = 0 }
        }
    }

    private func waveform(capture: ClosedRange<Double>, triggerTime: Double?,
                          capturedThrough: Double, traces: [[ScopeSample]]) -> some View {
        let window = navigation.visible(in: capture)
        return VStack(alignment: .leading, spacing: 4) {
            navigationControls(capture: capture, triggerTime: triggerTime)
            GeometryReader { geometry in
                let axis = ScopeTimeAxis(window: window, width: geometry.size.width)
                VStack(alignment: .leading, spacing: 4) {
                    Canvas { context, size in
                        draw(in: context, size: size, axis: axis, capturedThrough: capturedThrough,
                             triggerTime: triggerTime, holdAnalogue: triggerTime == nil && window == capture,
                             traces: traces)
                    }
                    .id(scope.revision)
                    .contentShape(Rectangle())
                    .gesture(panGesture(plotWidth: axis.plotWidth))
                    .background {
                        ScopePlotInput(zoom: { factor, x in
                            let display = currentAxis(width: geometry.size.width)
                            navigate { $0.zoom(by: factor, at: display.fraction(at: x), in: $1) }
                        }, pan: { delta in
                            navigate { $0.pan(by: -Double(delta / axis.plotWidth), in: $1) }
                        })
                        .accessibilityHidden(true)
                    }
                    .accessibilityLabel("Four-channel waveform plot")
                    .help("Scroll to zoom at the pointer. Pinch to zoom. Drag or scroll horizontally to pan.")
                    .overlay {
                        if cursors.isVisible {
                            GeometryReader { plot in
                                cursor(.a, axis: axis, height: plot.size.height, handleY: 14)
                                cursor(.b, axis: axis, height: plot.size.height, handleY: plot.size.height - 14)
                            }
                            .coordinateSpace(name: "scopePlot")
                        }
                    }
                    .background(Color(white: 0.08))
                    .clipShape(.rect(cornerRadius: 6))

                    if cursors.isVisible {
                        cursorReadout(cursors.measurement(on: axis))
                    }
                }
            }
            .frame(minHeight: 120, maxHeight: .infinity)
        }
    }

    private func navigationControls(capture: ClosedRange<Double>, triggerTime: Double?) -> some View {
        let axis = ScopeTimeAxis(window: navigation.visible(in: capture), width: 100)
        let measurement = cursors.measurement(on: axis)
        return HStack(spacing: 8) {
            Button { navigate { $0.zoom(by: 2, at: 0.5, in: $1) } } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .accessibilityLabel("Zoom In")
            .help("Zoom In")
            Button { navigate { $0.zoom(by: 0.5, at: 0.5, in: $1) } } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .accessibilityLabel("Zoom Out")
            .help("Zoom Out")
            Button("Fit Capture") { navigate { navigation, _ in navigation.fit() } }
            Button("Go to Trigger") {
                guard let triggerTime else { return }
                navigate { $0.revealTrigger(triggerTime, in: $1) }
            }
            .disabled(triggerTime == nil)
            Button("Zoom Between Cursors") {
                navigate { $0.zoomBetween(measurement.a, measurement.b, in: $1) }
            }
            .disabled(!cursors.isVisible || measurement.interval == 0 ||
                      !capture.contains(measurement.a) || !capture.contains(measurement.b))
            Spacer(minLength: 0)
            Text(ScopeTimeCursors.formatTime(axis.timePerDivision) + "/div")
                .font(.caption.monospacedDigit())
        }
    }

    private func navigate(_ update: (inout ScopeNavigation, ClosedRange<Double>) -> Void) {
        let capture = scope.window
        let previous = navigation.visible(in: capture)
        var next = navigation
        update(&next, capture)
        if next.visible(in: capture) != previous {
            cursors.anchor(on: ScopeTimeAxis(window: previous, width: 100))
        }
        navigation = next
    }

    private func currentAxis(width: CGFloat) -> ScopeTimeAxis {
        ScopeTimeAxis(window: navigation.visible(in: scope.window), width: width)
    }

    private func panGesture(plotWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { drag in
                let delta = drag.translation.width - dragX
                dragX = drag.translation.width
                navigate { $0.pan(by: -Double(delta / plotWidth), in: $1) }
            }
            .onEnded { _ in dragX = 0 }
    }

    private var triggerControls: some View {
        HStack(spacing: 8) {
            Picker("Source", selection: Binding(get: { scope.triggerChannel }, set: scope.setTriggerChannel)) {
                ForEach(0..<Oscilloscope.channelCount, id: \.self) { Text("CH \($0 + 1)").tag($0) }
            }
            .fixedSize()
            .accessibilityLabel("Trigger source")
            Picker("Edge", selection: Binding(get: { scope.triggerEdge }, set: scope.setTriggerEdge)) {
                ForEach(Oscilloscope.TriggerEdge.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .fixedSize()
            TextField("Trigger voltage", value: Binding(get: { scope.triggerVoltage }, set: scope.setTriggerVoltage),
                      format: .number)
                .frame(width: 52)
                .help("Voltage threshold for an analogue trigger")
            Text("V").font(.caption)
            Picker("Mode", selection: Binding(get: { scope.acquisitionMode }, set: scope.setAcquisitionMode)) {
                ForEach(Oscilloscope.AcquisitionMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .fixedSize()
            .accessibilityLabel("Acquisition mode")
            Button("Rearm") {
                scope.rearm()
                bench.refreshScope()
            }
            if let capture = scope.displayedCapture {
                captureNote(capture)
            } else if scope.triggerStatus == .armed, bench.scopeProbes[scope.triggerChannel] == nil {
                Text("Trigger source unconnected").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func captureNote(_ capture: Oscilloscope.TriggeredCapture) -> some View {
        if capture.capacityLimitedChannels.isEmpty, capture.missingPreTriggerChannels.isEmpty {
            Text("Capture held").font(.caption).foregroundStyle(.secondary)
        }
        if !capture.capacityLimitedChannels.isEmpty {
            Text("Buffer limit").font(.caption).foregroundStyle(.orange)
                .help("Samples were overwritten in " + channelNames(capture.capacityLimitedChannels))
        }
        if !capture.missingPreTriggerChannels.isEmpty {
            Text("Partial pre-trigger").font(.caption).foregroundStyle(.orange)
                .help("The full pre-trigger interval is unavailable in " + channelNames(capture.missingPreTriggerChannels))
        }
    }

    private func channelNames(_ channels: Set<Int>) -> String {
        channels.sorted().map { "CH \($0 + 1)" }.joined(separator: ", ")
    }

    private func cursor(_ cursor: ScopeTimeCursors.Cursor, axis: ScopeTimeAxis,
                        height: CGFloat, handleY: CGFloat) -> some View {
        let name = cursor == .a ? "A" : "B"
        let time = cursors.timestamp(of: cursor, on: axis)
        let onScreen = axis.window.contains(time)
        let visibleTime = min(axis.window.upperBound, max(axis.window.lowerBound, time))
        let fraction = axis.fraction(at: axis.x(for: visibleTime))
        let x = axis.x(at: fraction)
        let dashed = cursor == .b
        let color: Color = dashed ? .orange : .white
        return ZStack {
            if onScreen {
                Path { path in
                    path.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: height)])
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [5, 3] : []))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            Text(onScreen ? name : (fraction == 0 ? "‹" + name : name + "›"))
                .font(.caption.bold())
                .foregroundStyle(.black)
                .frame(width: 30, height: 24)
                .background(color, in: .rect(cornerRadius: 4))
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("scopePlot"))
                    .onChanged { drag in
                        cursors.move(cursor, to: axis.time(at: axis.fraction(at: drag.location.x)), on: axis)
                    })
                .accessibilityLabel("Time cursor " + name)
                .accessibilityValue(ScopeTimeCursors.formatTime(time))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: cursors.move(cursor, to: axis.time(at: min(1, fraction + 0.01)), on: axis)
                    case .decrement: cursors.move(cursor, to: axis.time(at: max(0, fraction - 0.01)), on: axis)
                    @unknown default: break
                    }
                }
                .help("Drag time cursor " + name)
                .position(x: min(x, axis.x(at: 1) - 7), y: handleY)
        }
    }

    private func cursorReadout(_ measurement: ScopeTimeCursors.Measurement) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 12) {
                Text("A  " + ScopeTimeCursors.formatTime(measurement.a))
                Text("B  " + ScopeTimeCursors.formatTime(measurement.b))
                Text("Δt  " + ScopeTimeCursors.formatTime(measurement.interval))
                Text("1/Δt  " + (measurement.reciprocal.map(ScopeTimeCursors.formatFrequency) ?? "Undefined"))
            }
            .monospacedDigit()
            Text("1/Δt is the waveform frequency only when A and B span exactly one full period.")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    private func probeMenu(_ channel: Int) -> some View {
        let target = bench.scopeProbes[channel]
        return Menu {
            Button("Disconnect") { bench.assignScopeProbe(nil, to: channel) }
                .disabled(target == nil)
            Menu("Wire / Net") {
                ForEach(bench.wires.filter { $0.sourceRoute != .alias }) { wire in
                    Button("Wire \(wire.id) · \(bench.label(for: wire.first)) ↔ \(bench.label(for: wire.second))") {
                        bench.assignScopeProbe(.wire(wire.id), to: channel)
                    }
                }
            }
            .disabled(bench.wires.isEmpty)
            ForEach(bench.parts) { part in
                Menu(part.label) {
                    ForEach(part.pins.keys.sorted(), id: \.self) { number in
                        let terminal = WorkbenchTerminal(partID: part.id, pinNumber: number)
                        Button(bench.label(for: terminal)) { bench.assignScopeProbe(.pin(terminal), to: channel) }
                    }
                }
            }
        } label: {
            Text("CH \(channel + 1) · \(probeLabel(target))")
                .lineLimit(1)
                .foregroundStyle(oscilloscopeChannelColours[channel])
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color(white: 0.12), in: .rect(cornerRadius: 4))
        }
        .help(probeLabel(target))
    }

    private func probeLabel(_ probe: ScopeProbe?) -> String {
        switch probe {
        case .pin(let terminal), .netPin(let terminal): bench.label(for: terminal)
        case .wire(let id), .wirePoint(let id, _): "Wire \(id)"
        case nil: "Attach probe"
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize, axis: ScopeTimeAxis,
                      capturedThrough: Double, triggerTime: Double?, holdAnalogue: Bool,
                      traces: [[ScopeSample]]) {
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

@MainActor
@Observable
final class WorkbenchScopeWindow {
    var voltageRange = 5.0
    var cursors = ScopeTimeCursors()
    var navigation = ScopeNavigation()
    private var window: NSWindow?

    func show(bench: Workbench, dock: @escaping () -> Void) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 880, height: 430),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Oscilloscope"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 295)
        window.contentView = NSHostingView(rootView: OscilloscopeView(
            bench: bench,
            voltageRange: Binding(get: { [weak self] in self?.voltageRange ?? 5 },
                                  set: { [weak self] in self?.voltageRange = $0 }),
            cursors: Binding(get: { [weak self] in self?.cursors ?? ScopeTimeCursors() },
                             set: { [weak self] in self?.cursors = $0 }),
            navigation: Binding(get: { [weak self] in self?.navigation ?? ScopeNavigation() },
                                 set: { [weak self] in self?.navigation = $0 }),
            placementLabel: "Dock in Workbench",
            changePlacement: dock
        ))
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.orderOut(nil)
    }

    func dispose() {
        window?.close()
        window = nil
    }
}
