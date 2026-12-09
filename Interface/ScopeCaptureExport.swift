import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The exact value data supplied to one waveform paint, independent of later acquisition.
struct ScopeDisplayFrame {
    let circuitFilename: String
    let capture: ClosedRange<Double>
    let visibleWindow: ClosedRange<Double>
    let capturedThrough: Double
    let traces: [[ScopeSample]]
    let provenance: [ScopeSignalProvenance?]
    let trigger: Oscilloscope.Trigger?
    let triggerSettings: Oscilloscope.TriggerSettings
    let status: String
    let voltageRange: Double
    let cursors: ScopeTimeCursors.Measurement?

    init(scope: Oscilloscope, circuitFilename: String, navigation: ScopeNavigation,
         cursors: ScopeTimeCursors, voltageRange: Double) {
        self.circuitFilename = circuitFilename
        let range = scope.window
        capture = range
        let visible = navigation.visible(in: range)
        visibleWindow = visible
        capturedThrough = scope.displayedThrough
        let samples = (0..<Oscilloscope.channelCount).map { scope.displayedSamples(channel: $0) }
        traces = samples
        provenance = (0..<Oscilloscope.channelCount).map {
            samples[$0].isEmpty ? nil : scope.displayedProvenance(channel: $0)
        }
        trigger = scope.displayedTrigger
        let analogueChannel = samples[scope.triggerChannel].contains {
            if case .voltage = $0.value { return true }
            return false
        }
        triggerSettings = scope.displayedTrigger?.settings
            ?? .init(mode: scope.acquisitionMode, channel: scope.triggerChannel, edge: scope.triggerEdge,
                     voltage: analogueChannel ? scope.triggerVoltage : nil)
        var notes = [scope.running ? "Acquiring" : "Stopped"]
        if scope.running { notes.append(scope.triggerStatus.rawValue) }
        if let held = scope.displayedCapture {
            notes.append("Held capture")
            if !held.capacityLimitedChannels.isEmpty {
                notes.append("Buffer limit: " + Self.channels(held.capacityLimitedChannels))
            }
            if !held.missingPreTriggerChannels.isEmpty {
                notes.append("Partial pre-trigger: " + Self.channels(held.missingPreTriggerChannels))
            }
        } else if samples.allSatisfy(\.isEmpty) {
            notes.append("No displayed samples")
        } else if scope.displayedTrigger == nil {
            notes.append(scope.running ? "Live window" : "Frozen window")
        } else {
            notes.append("Post-trigger window")
        }
        status = notes.joined(separator: " · ")
        self.voltageRange = voltageRange
        self.cursors = cursors.isVisible ? cursors.measurement(on: ScopeTimeAxis(window: visible, width: 100)) : nil
    }

    var holdAnalogue: Bool { trigger == nil && visibleWindow == capture }

    var horizontalZoom: Double {
        let visibleSpan = visibleWindow.upperBound - visibleWindow.lowerBound
        return visibleSpan > 0 ? (capture.upperBound - capture.lowerBound) / visibleSpan : 1
    }

    private static func channels(_ channels: Set<Int>) -> String {
        channels.sorted().map { "CH \($0 + 1)" }.joined(separator: ", ")
    }
}

@MainActor
struct ScopeCaptureExport {
    static let imageWidth: CGFloat = 1200
    static let plotHeight: CGFloat = 400
    static let imageScale: CGFloat = 2

    let frame: ScopeDisplayFrame
    let date: Date

    enum ExportError: LocalizedError {
        case renderingFailed, clipboardFailed

        var errorDescription: String? {
            switch self {
            case .renderingFailed: "ChipSim could not render the oscilloscope capture."
            case .clipboardFailed: "ChipSim could not copy the oscilloscope capture to the clipboard."
            }
        }
    }

    var suggestedFilename: String {
        let stem = (frame.circuitFilename as NSString).deletingPathExtension
        let safe = stem.replacingOccurrences(of: ":", with: "-").replacingOccurrences(of: "/", with: "-")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return "\(String(safe.prefix(120))) Scope \(formatter.string(from: date)).png"
    }

    func pngData() throws -> Data {
        let renderer = ImageRenderer(content: exportImage)
        renderer.scale = Self.imageScale
        renderer.isOpaque = true
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw ExportError.renderingFailed
        }
        return data
    }

    func save(to destination: URL?) throws {
        guard let destination else { return }
        try pngData().write(to: destination, options: .atomic)
    }

    func copy(to pasteboard: NSPasteboard) throws {
        let data = try pngData()
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { throw ExportError.clipboardFailed }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { throw ExportError.clipboardFailed }
    }

    func presentSavePanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.allowsOtherFileTypes = false
        panel.nameFieldStringValue = suggestedFilename
        let complete: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do { try save(to: url) } catch { NSAlert(error: error).runModal() }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: complete)
        } else {
            panel.begin(completionHandler: complete)
        }
    }

    private var exportImage: some View {
        let axis = ScopeTimeAxis(window: frame.visibleWindow, width: Self.imageWidth - 48)
        let settings = frame.triggerSettings
        let voltageScale = frame.traces.joined().contains {
            if case .voltage = $0.value { return true }
            return false
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("ChipSim Oscilloscope").font(.system(size: 27, weight: .bold))
            wrapped(frame.circuitFilename, size: 17, weight: .semibold)
            wrapped(date.formatted(date: .abbreviated, time: .standard) + " " + TimeZone.current.identifier)
            wrapped(frame.status)
            wrapped("View \(time(axis.window.lowerBound)) to \(time(axis.window.upperBound)) · " +
                    "\(time(axis.timePerDivision))/div · " +
                    "\(frame.horizontalZoom.formatted(.number.precision(.fractionLength(0...3))))× horizontal zoom" +
                    (voltageScale ? " · 0–\(frame.voltageRange.formatted()) V analogue range" : ""))
            wrapped("Trigger \(settings.mode.rawValue) · CH \(settings.channel + 1) · \(settings.edge.rawValue)" +
                    (settings.voltage.map { " · \($0.formatted()) V" } ?? "") +
                    (frame.trigger.map { " · T \(time($0.time))" } ?? ""))

            Canvas { context, size in
                ScopeWaveformPlot.draw(in: context, size: size, axis: axis, capturedThrough: frame.capturedThrough,
                                       triggerTime: frame.trigger?.time, holdAnalogue: frame.holdAnalogue,
                                       traces: frame.traces, voltageRange: frame.voltageRange)
                if let cursors = frame.cursors {
                    drawCursor("A", at: cursors.a, colour: .white, dashed: false, axis: axis, size: size, in: context)
                    drawCursor("B", at: cursors.b, colour: .orange, dashed: true, axis: axis, size: size, in: context)
                }
            }
            .frame(height: Self.plotHeight)
            .background(Color(white: 0.08))
            .clipShape(.rect(cornerRadius: 6))
            HStack {
                Text(time(axis.window.lowerBound))
                Spacer()
                Text(time(axis.time(at: 0.5)))
                Spacer()
                Text(time(axis.window.upperBound))
            }
            .font(.system(size: 12, design: .monospaced))
            .padding(.leading, ScopeTimeAxis.left)
            .padding(.trailing, 8)

            if let cursors = frame.cursors {
                wrapped("A \(time(cursors.a)) · B \(time(cursors.b)) · Δt \(time(cursors.interval)) · 1/Δt " +
                        (cursors.reciprocal.map(ScopeTimeCursors.formatFrequency) ?? "Undefined"))
                wrapped("1/Δt gives waveform frequency when the cursors span exactly one period.", size: 11)
            }
            ForEach(frame.traces.indices.filter { !frame.traces[$0].isEmpty }, id: \.self) { channel in
                HStack(alignment: .top, spacing: 10) {
                    Text("CH \(channel + 1)").font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(oscilloscopeChannelColours[channel])
                    wrapped(signalDescription(channel))
                }
            }
        }
        .padding(24)
        .frame(width: Self.imageWidth, alignment: .leading)
        .foregroundStyle(.white)
        .background(Color(white: 0.14))
        .environment(\.colorScheme, .dark)
    }

    private func time(_ seconds: Double) -> String { ScopeTimeCursors.formatTime(seconds) }

    private func signalDescription(_ channel: Int) -> String {
        switch frame.provenance[channel] {
        case .identified(let identity):
            identity.endpoint + (identity.netLabels.isEmpty ? "" : " · Net " + identity.netLabels.joined(separator: " / "))
        case .mixed: "Signal identity changed within retained history"
        case .unavailable, nil: "Signal identity unavailable"
        }
    }

    private func wrapped(_ string: String, size: CGFloat = 13, weight: Font.Weight = .regular) -> some View {
        Text(verbatim: string)
            .font(.system(size: size, weight: weight))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func drawCursor(_ name: String, at time: Double, colour: Color, dashed: Bool,
                            axis: ScopeTimeAxis, size: CGSize, in context: GraphicsContext) {
        let visible = axis.visibleX(for: time)
        let before = time < axis.window.lowerBound
        let x = visible ?? axis.x(at: before ? 0 : 1)
        if visible != nil {
            let line = Path { $0.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)]) }
            context.stroke(line, with: .color(colour), style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [5, 3] : []))
        }
        let marker = visible != nil ? name : (before ? "‹" + name : name + "›")
        context.draw(Text(marker).font(.caption.bold()).foregroundStyle(colour),
                     at: CGPoint(x: min(x, size.width - 24) + 3, y: dashed ? size.height - 18 : 14),
                     anchor: .leading)
    }
}
