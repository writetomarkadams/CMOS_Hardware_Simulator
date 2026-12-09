import AppKit
import SwiftUI

let oscilloscopeChannelColours: [Color] = [.yellow, .cyan, .green, .pink]

/// Retain the last painted frame without making every Canvas paint invalidate the view.
private final class ScopePaintedFrame {
    var latest: ScopeDisplayFrame?
}

struct OscilloscopeView: View {
    let bench: Workbench
    @Binding var voltageRange: Double
    @Binding var cursors: ScopeTimeCursors
    @Binding var navigation: ScopeNavigation
    @State private var dragX: CGFloat = 0
    @State private var clipboardConfirmation: UUID?
    @State private var paintedFrame = ScopePaintedFrame()
    @GestureState private var dragging = false
    let placementLabel: String
    let changePlacement: () -> Void

    private let spans = [0.001, 0.01, 0.1, 1.0, 10.0, 60.0]
    private var scope: Oscilloscope { bench.scope }

    var body: some View {
        let status = ScopeStatusPresentation(scope: scope, triggerConnected: bench.scopeProbes[scope.triggerChannel] != nil)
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
                ScopeStatusBadge(title: status.acquisitionTitle, width: 70)
                    .help(status.triggerDetail)
                    .accessibilityLabel("Acquisition: " + status.acquisitionTitle)
                    .accessibilityValue(status.triggerDetail)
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
            triggerControls(status)
            TimelineView(.animation(minimumInterval: 1.0 / 30,
                                    paused: !scope.running || bench.scopeProbes.isEmpty)) { _ in
                let frame = ScopeDisplayFrame(scope: scope, circuitFilename: bench.documentFilename,
                                              navigation: navigation, cursors: cursors, voltageRange: voltageRange)
                waveform(frame: frame)
            }
        }
        .padding(12)
        .onChange(of: scope.displayedTrigger) { _, _ in navigation.fit() }
        .onChange(of: dragging) { _, active in
            if !active { dragX = 0 }
        }
    }

    private func waveform(frame: ScopeDisplayFrame) -> some View {
        let triggerTime = frame.trigger?.time
        return VStack(alignment: .leading, spacing: 4) {
            navigationControls(capture: frame.capture, triggerTime: triggerTime)
            GeometryReader { geometry in
                let axis = ScopeTimeAxis(window: frame.visibleWindow, width: geometry.size.width)
                VStack(alignment: .leading, spacing: 4) {
                    Canvas { context, size in
                        ScopeWaveformPlot.draw(in: context, size: size, axis: axis, capturedThrough: frame.capturedThrough,
                                               triggerTime: triggerTime, holdAnalogue: frame.holdAnalogue,
                                               traces: frame.traces, voltageRange: frame.voltageRange)
                        paintedFrame.latest = frame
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
                    .contextMenu {
                        Button("Capture to Clipboard") {
                            let capture = ScopeCaptureExport(frame: paintedFrame.latest ?? frame, date: Date())
                            do {
                                try capture.copy(to: .general)
                                clipboardConfirmation = UUID()
                            } catch { NSAlert(error: error).runModal() }
                        }
                        Button("Save Capture as PNG…") {
                            ScopeCaptureExport(frame: paintedFrame.latest ?? frame, date: Date()).presentSavePanel()
                        }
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
                    .overlay(alignment: .topTrailing) {
                        if clipboardConfirmation != nil {
                            Label("Capture copied", systemImage: "checkmark")
                                .font(.caption.weight(.medium))
                                .padding(7)
                                .background(.regularMaterial, in: .rect(cornerRadius: 5))
                                .padding(8)
                                .allowsHitTesting(false)
                        }
                    }
                    .task(id: clipboardConfirmation) {
                        guard clipboardConfirmation != nil else { return }
                        do { try await Task.sleep(for: .seconds(2)) } catch { return }
                        clipboardConfirmation = nil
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

    private func triggerControls(_ status: ScopeStatusPresentation) -> some View {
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
            ScopeStatusBadge(title: status.display.rawValue, width: 88)
                .accessibilityLabel("Display: " + status.display.rawValue)
                .help("Display: " + status.display.rawValue + " · " + status.triggerDetail)
            captureWarnings(status)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func captureWarnings(_ status: ScopeStatusPresentation) -> some View {
        if status.triggerUnconnected || !status.bufferLimit.isEmpty || !status.partialPreTrigger.isEmpty {
            let details = [
                status.bufferLimit.isEmpty ? nil : "Buffer limit: " + channelNames(status.bufferLimit),
                status.partialPreTrigger.isEmpty ? nil : "Partial pre-trigger: " + channelNames(status.partialPreTrigger),
                status.triggerUnconnected ? status.triggerDetail : nil
            ].compactMap { $0 }.joined(separator: " · ")
            Image(systemName: "exclamationmark.triangle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .help(details)
                .accessibilityLabel(details)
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
