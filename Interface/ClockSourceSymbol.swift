import SwiftUI

enum ClockFrequencyUnit: String, CaseIterable, Identifiable, Codable {
    case hertz = "Hz"
    case kilohertz = "kHz"
    case megahertz = "MHz"

    var id: Self { self }

    var multiplier: Double {
        switch self {
        case .hertz: 1
        case .kilohertz: 1_000
        case .megahertz: 1_000_000
        }
    }
}

struct ClockFrequency: Equatable, Codable {
    let value: Double
    let unit: ClockFrequencyUnit

    var hertz: Double { value * unit.multiplier }
    var label: String { "\(value.formatted(.number.precision(.significantDigits(1...17)))) \(unit.rawValue)" }

    static func parse(_ text: String, unit: ClockFrequencyUnit, locale: Locale = .current) -> Self? {
        var number = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let separator = locale.groupingSeparator, !separator.isEmpty {
            number = number.replacingOccurrences(of: separator, with: "")
        }
        if let separator = locale.decimalSeparator {
            number = number.replacingOccurrences(of: separator, with: ".")
        }
        guard let value = Double(number) else { return nil }
        let frequency = Self(value: value, unit: unit)
        return frequency.isValid ? frequency : nil
    }

    /// Positive and finite, and its half-period fits the scheduler's integer time base.
    var isValid: Bool {
        hertz.isFinite && hertz > 0 && 0.5 / hertz < Double(Int64.max)
    }
}

struct ClockSourceSymbol: View {
    let part: WorkbenchPart
    private var partID: Int { part.id }
    let source: WorkbenchClock
    let bench: Workbench
    let isSelected: Bool
    let select: () -> Void
    let rotate: (Int) -> Void

    private var frequency: ClockFrequency {
        bench.clockFrequency(for: partID, source: source)
    }
    @State private var isRunning = false
    @State private var editingFrequency = false
    static let endpoint = CGPoint(x: 80, y: 20)

    var body: some View {
        VStack(spacing: 4) {
            squareWaveSymbol

            Text(frequency.label)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(width: 100, height: 60, alignment: .topLeading)
        .sheet(isPresented: $editingFrequency) {
            ClockFrequencyEditor(frequency: frequency) {
                bench.setClockFrequency($0, for: partID)
            }
        }
        .onChange(of: frequency.hertz) {
            if isRunning { bench.runClock(source, hertz: frequency.hertz) }
        }
        .onDisappear {
            isRunning = false
            bench.stopClock(source)
        }
    }

    private var squareWaveSymbol: some View {
        let terminal = WorkbenchTerminal(partID: partID, pinNumber: source.output.number)
        let endpoint = Self.endpoint
        return ZStack(alignment: .topLeading) {
            Button(action: toggleClock) {
                Path { path in
                    path.addLines([
                        CGPoint(x: 5, y: 20), CGPoint(x: 14, y: 20),
                        CGPoint(x: 14, y: 7), CGPoint(x: 26, y: 7),
                        CGPoint(x: 26, y: 20), CGPoint(x: 38, y: 20),
                        CGPoint(x: 38, y: 7), CGPoint(x: 50, y: 7),
                        CGPoint(x: 50, y: 20), CGPoint(x: 57, y: 20)
                    ])
                }
                .stroke(isRunning ? Color.green : isSelected ? Color.schematicSelectionInk : Color.primary, lineWidth: 1.5)
                .frame(width: 62, height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clock \(partID)")
            .accessibilityValue("\(frequency.label), \(isRunning ? "running" : "paused")")
            .accessibilityHint(isRunning ? "Pauses the clock" : "Runs the clock")
            .help(isRunning ? "Pause clock" : "Run clock")
            .contextMenu {
                PartRotationCommands(rotate: rotate)
                Button("Set Frequency…") { editingFrequency = true }
                Button(isRunning ? "Pause" : "Run", action: toggleClock)
                Divider()
                Button("Remove Part", role: .destructive) { bench.removePart(partID) }
            }

            Path { path in
                path.move(to: CGPoint(x: 57, y: 20))
                path.addLine(to: CGPoint(x: endpoint.x - (bench.showsOpenPinMarker(terminal) ? 2.5 : 0), y: endpoint.y))
            }
            .stroke(isSelected ? Color.schematicSelectionInk : Color.primary, lineWidth: 1.5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            SchematicPinButton(terminal: terminal, bench: bench).position(endpoint)
        }
        .frame(width: 100, height: 30)
    }

    private func toggleClock() {
        select()
        guard !workbenchShiftPressed else { return }
        isRunning.toggle()
        if isRunning {
            bench.runClock(source, hertz: frequency.hertz)
        } else {
            bench.stopClock(source)
        }
    }

}

/// User-facing configuration for standard CXO placements. Archive and import
/// validation continue to use ClockFrequency.isValid and the source's units.
enum OscillatorFrequencyConfiguration {
    static let placementDefault = ClockFrequency(value: 1, unit: .hertz)
    static let units: [ClockFrequencyUnit] = [.hertz, .kilohertz]
    static let presets = [0.1, 1, 2, 4, 10, 50, 60, 100].map { ClockFrequency(value: $0, unit: .hertz) }
        + [1, 10, 32.768, 100].map { ClockFrequency(value: $0, unit: .kilohertz) }
    static let range = 0.1...100_000.0

    static func parse(_ text: String, unit: ClockFrequencyUnit, locale: Locale = .current) -> ClockFrequency? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let grouping = locale.groupingSeparator, !grouping.isEmpty, text.contains(grouping) { return nil }
        guard units.contains(unit), let frequency = ClockFrequency.parse(text, unit: unit, locale: locale),
              range.contains(frequency.hertz) else { return nil }
        return frequency
    }

    static func initialEntry(for frequency: ClockFrequency) -> ClockFrequency? {
        guard range.contains(frequency.hertz) else { return nil }
        if units.contains(frequency.unit) { return frequency }
        if frequency.hertz < 1_000 { return ClockFrequency(value: frequency.hertz, unit: .hertz) }
        return ClockFrequency(value: frequency.hertz / 1_000, unit: .kilohertz)
    }
}

struct ClockFrequencyEditor: View {
    enum Mode { case legacy, oscillator }

    let frequency: ClockFrequency
    let mode: Mode
    let apply: (ClockFrequency) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var frequencyText: String
    @State private var frequencyUnit: ClockFrequencyUnit
    @FocusState private var frequencyFocused: Bool

    init(frequency: ClockFrequency, mode: Mode = .legacy, apply: @escaping (ClockFrequency) -> Void) {
        self.frequency = frequency
        self.mode = mode
        self.apply = apply
        let entry = mode == .oscillator ? OscillatorFrequencyConfiguration.initialEntry(for: frequency) : frequency
        _frequencyText = State(initialValue: entry.map { Self.inputText(for: $0) } ?? "")
        _frequencyUnit = State(initialValue: entry?.unit ?? .hertz)
    }

    private static func inputText(for frequency: ClockFrequency) -> String {
        frequency.value.formatted(.number.grouping(.never).precision(.significantDigits(1...17)))
    }

    private var units: [ClockFrequencyUnit] {
        mode == .oscillator ? OscillatorFrequencyConfiguration.units : ClockFrequencyUnit.allCases
    }

    private var enteredFrequency: ClockFrequency? {
        if mode == .oscillator {
            return OscillatorFrequencyConfiguration.parse(frequencyText, unit: frequencyUnit)
        }
        return ClockFrequency.parse(frequencyText, unit: frequencyUnit)
    }

    private var newFrequency: ClockFrequency? {
        guard let enteredFrequency else { return nil }
        if mode == .oscillator,
           enteredFrequency.hertz == frequency.hertz
            || enteredFrequency == OscillatorFrequencyConfiguration.initialEntry(for: frequency) { return nil }
        return enteredFrequency
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(mode == .oscillator ? "Oscillator Frequency" : "Clock Frequency")
                .font(.headline)
            if !OscillatorFrequencyConfiguration.range.contains(frequency.hertz) {
                Label("The current \(frequency.label) setting is outside the recommended CXO-DIP8 range. It stays in use until you apply a replacement.",
                      systemImage: "exclamationmark.triangle")
                    .font(.callout)
            }
            if mode == .oscillator {
                Menu("Presets") {
                    ForEach(OscillatorFrequencyConfiguration.presets, id: \.hertz) { preset in
                        Button(preset.label) {
                            frequencyText = Self.inputText(for: preset)
                            frequencyUnit = preset.unit
                        }
                    }
                }
            }

            HStack {
                TextField("Frequency", text: $frequencyText)
                    .focused($frequencyFocused)
                Picker("Unit", selection: $frequencyUnit) {
                    ForEach(units) { unit in
                        Text(unit.rawValue).tag(unit)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            if mode == .oscillator {
                let invalid = !frequencyText.isEmpty && enteredFrequency == nil
                Text(invalid ? "Enter a number from 0.1 Hz to 100 kHz." : "Range: 0.1 Hz–100 kHz")
                    .font(.caption)
                    .foregroundStyle(invalid ? Color.red : Color.secondary)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Apply") {
                    guard let newFrequency else { return }
                    apply(newFrequency)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newFrequency == nil)
            }
        }
        .padding(20)
        .frame(width: mode == .oscillator ? 375 : 330)
        .defaultFocus($frequencyFocused, true)
    }
}
