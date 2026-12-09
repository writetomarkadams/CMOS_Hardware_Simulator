import SwiftUI

struct EncoderSliderMotion {
    private(set) var offset = 0

    mutating func move(to detent: Int) -> Int {
        let change = detent - offset
        offset = detent
        return change
    }

    mutating func recenter() { offset = 0 }
}

/// The dock remembers which encoder instances were opened independently of canvas selection.
struct RotaryEncoderPanels {
    struct Panel: Identifiable {
        let part: WorkbenchPart
        let encoder: RotaryEncoder
        var id: ObjectIdentifier { ObjectIdentifier(encoder) }

        func isPresent(in bench: Workbench) -> Bool {
            bench.parts.contains { $0.id == part.id && $0.component === encoder }
        }
    }

    private var panels: [Panel] = []

    func visible(in bench: Workbench) -> [Panel] {
        panels.filter { $0.isPresent(in: bench) }
    }

    mutating func open(partID: Int, in bench: Workbench) {
        guard let part = bench.parts.first(where: { $0.id == partID }),
              let encoder = part.component as? RotaryEncoder else { return }
        let panel = Panel(part: part, encoder: encoder)
        guard !panels.contains(where: { $0.id == panel.id }) else { return }
        panels.append(panel)
    }

    mutating func discardMissing(in bench: Workbench) {
        panels.removeAll { !$0.isPresent(in: bench) }
    }

    mutating func close(_ panel: Panel, in bench: Workbench) {
        bench.setPressed(false, for: panel.encoder)
        panels.removeAll { $0.id == panel.id }
    }

    mutating func closeAll(in bench: Workbench) {
        for panel in panels { bench.setPressed(false, for: panel.encoder) }
        panels.removeAll()
    }
}

struct RotaryEncoderControls: View {
    static let rowHeight: CGFloat = 36

    let part: WorkbenchPart
    let encoder: RotaryEncoder
    let bench: Workbench
    let close: () -> Void
    @State private var motion = EncoderSliderMotion()
    @State private var milliseconds = RotaryEncoder.defaultInterval * 1_000

    var body: some View {
        HStack(spacing: 12) {
            Text(part.label).font(.callout.weight(.medium))
            Button { bench.rotateEncoder(encoder, by: -1) } label: {
                Image(systemName: "minus")
            }
            .accessibilityLabel("One detent anticlockwise")
            Slider(value: Binding(get: { Double(motion.offset) }, set: { proposed in
                bench.rotateEncoder(encoder, by: motion.move(to: Int(proposed.rounded())))
            }), in: -10...10, step: 1, onEditingChanged: { editing in
                if !editing { motion.recenter() }
            })
            .accessibilityLabel("Encoder rotation")
            .help("Drag right clockwise or left anticlockwise")
            .frame(minWidth: 120, maxWidth: 260)
            Button { bench.rotateEncoder(encoder, by: 1) } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel("One detent clockwise")
            Divider().frame(height: 20)
            Button {} label: {
                Text("Push")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(encoder.isPressed ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 5))
            }
            .buttonStyle(SwitchPressStyle { bench.setPressed($0, for: encoder) })
            .accessibilityLabel("Encoder momentary push switch")
            .accessibilityValue(encoder.isPressed ? "Closed" : "Open")
            .help("Press and hold to close the push switch")
            TextField("Interval (ms)", value: $milliseconds, format: .number)
                .labelsHidden()
                .accessibilityLabel("Transition interval in milliseconds")
                .frame(width: 54)
                .onSubmit {
                    bench.setEncoderInterval(milliseconds / 1_000, for: encoder)
                    milliseconds = encoder.transitionInterval * 1_000
                }
            Text("ms per transition").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
            }
            .accessibilityLabel("Close controls for \(part.label)")
            .help("Close encoder controls")
        }
        .padding(.horizontal, 12)
        .frame(height: Self.rowHeight)
        .background(.bar)
        .onAppear { milliseconds = encoder.transitionInterval * 1_000 }
        .onChange(of: encoder.transitionInterval) { _, interval in milliseconds = interval * 1_000 }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            bench.setPressed(false, for: encoder)
        }
        .onChange(of: bench.selectedTerminal) { _, terminal in
            if terminal != nil { bench.setPressed(false, for: encoder) }
        }
        .onDisappear { bench.setPressed(false, for: encoder) }
    }
}

struct RotaryEncoderSymbol: View {
    let part: WorkbenchPart
    let encoder: RotaryEncoder
    let bench: Workbench
    let isSelected: Bool
    let select: () -> Void
    let rotate: (Int) -> Void

    var body: some View {
        let physical = bench.componentAppearance == .physicalDIP
        let symbol = physical ? KiCadSymbol.rotaryEncoderPhysical : KiCadSymbol.rotaryEncoder
        let geometry = SchematicSymbolGeometry(symbol: symbol, part: part, appearance: bench.componentAppearance)
        let ink = isSelected ? Color.schematicSelectionInk : Color(red: 0.65, green: 0, blue: 0)
        let center = geometry.point(.zero)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                for pin in symbol.terminals {
                    let terminal = WorkbenchTerminal(partID: part.id, pinNumber: pin.id)
                    let end = geometry.point(pin.bodyEnd)
                    let trim = bench.showsOpenPinMarker(terminal) ? 2.5 : 0
                    var lead = Path()
                    lead.addLines(schematicPinLead(from: geometry.endpoint(pin), toward: end, trim: trim, inward: pin.inward))
                    lead.addLine(to: end)
                    context.stroke(lead, with: .color(ink), lineWidth: 1.2)
                    let label = CGPoint(x: pin.bodyEnd.x, y: pin.bodyEnd.y - 0.75)
                    context.draw(Text(pin.name).font(.system(size: 8, design: .monospaced)).foregroundStyle(ink),
                                 at: geometry.point(label))
                }
                if physical {
                    drawEncoderShaft(encoder, point: geometry.point, in: context)
                } else {
                    drawEncoderContacts(encoder, point: geometry.point, ink: ink, in: context)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Button(action: select) {
                Color.clear.frame(width: 48, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(part.label)
            .position(center)
            .contextMenu {
                PartRotationCommands(rotate: rotate)
                Button("Remove Part", role: .destructive) { bench.removePart(part.id) }
            }

            ForEach(symbol.terminals) { pin in
                SchematicPinButton(terminal: .init(partID: part.id, pinNumber: pin.id), bench: bench)
                    .position(geometry.endpoint(pin))
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
    }
}

func drawEncoderShaft(_ encoder: RotaryEncoder, point: (CGPoint) -> CGPoint, in context: GraphicsContext) {
    let center = point(.zero)
    let r = hypot(point(CGPoint(x: 3.8, y: 0)).x - center.x, point(CGPoint(x: 3.8, y: 0)).y - center.y)
    let body = Path(roundedRect: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r),
                    cornerRadius: 5)
    context.fill(body, with: .color(.gray.opacity(0.65)))
    let shaft = Path(ellipseIn: CGRect(x: center.x - 0.60 * r, y: center.y - 0.60 * r, width: 1.2 * r, height: 1.2 * r))
    context.fill(shaft, with: .color(.black.opacity(0.8)))
    var indicator = Path()
    indicator.move(to: center)
    indicator.addLine(to: point(CGPoint(x: 2.1 * sin(encoder.shaftRadians), y: -2.1 * cos(encoder.shaftRadians))))
    context.stroke(indicator, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
}

private func drawEncoderContacts(_ encoder: RotaryEncoder, point: (CGPoint) -> CGPoint,
                                 ink: Color, in context: GraphicsContext) {
    func line(_ coordinates: [CGPoint]) {
        var path = Path()
        path.addLines(coordinates.map(point))
        context.stroke(path, with: .color(ink), lineWidth: 1.2)
    }
    let phase = encoder.shaftStep % 4
    line([.init(x: -5.08, y: 0), .init(x: -1, y: 0), .init(x: -1, y: -1.6)])
    line([.init(x: -1, y: 0), .init(x: -1, y: 1.6)])
    line([.init(x: -5.08, y: -2.54), .init(x: -3.4, y: -2.54),
          .init(x: phase == 1 || phase == 2 ? -1 : -1.8, y: -1.6)])
    line([.init(x: -5.08, y: 2.54), .init(x: -3.4, y: 2.54),
          .init(x: phase == 2 || phase == 3 ? -1 : -1.8, y: 1.6)])
    line([.init(x: 5.08, y: -2.54), .init(x: 3, y: -2.54), .init(x: 3, y: -0.7)])
    line([.init(x: 5.08, y: 2.54), .init(x: 3, y: 2.54), .init(x: 3, y: 0.7)])
    line([.init(x: 3, y: 0.7), .init(x: encoder.isPressed ? 3 : 1.7, y: -0.7)])
}
