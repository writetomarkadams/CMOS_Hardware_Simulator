import SwiftUI

struct CXOPhysicalPackage {
    static let terminalInset: CGFloat = 20
    let size = CGSize(width: 140, height: 140)
    let body = CGRect(x: 10, y: 10, width: 120, height: 120)
    let endpoints: [Int: CGPoint] = [
        1: CGPoint(x: 30, y: 30),
        4: CGPoint(x: 30, y: 110),
        5: CGPoint(x: 110, y: 110),
        8: CGPoint(x: 110, y: 30)
    ]

    func outward(for pin: Int) -> CGPoint {
        guard let point = endpoints[pin] else { return .zero }
        return CGPoint(x: point.x < body.midX ? -1 : 1, y: 0)
    }

    func pinLabelPosition(for pin: Int, turns: Int) -> CGPoint? {
        guard let point = endpoints[pin] else { return nil }
        let visibleOffset = CGPoint(x: point.x - body.midX, y: point.y - body.midY).schematicRotated(turns)
        let gap = CGPoint(x: 0, y: visibleOffset.y < 0 ? 13 : -13).schematicRotated(-turns)
        return CGPoint(x: point.x + gap.x, y: point.y + gap.y)
    }

    func drawHousing(in context: GraphicsContext, isSelected: Bool) {
        let rim = Path(roundedRect: body, cornerRadius: 10)
        let bevel = Path(roundedRect: body.insetBy(dx: 2, dy: 2), cornerRadius: 8)
        let lid = body.insetBy(dx: 6, dy: 6)
        let face = Path(roundedRect: lid, cornerRadius: 6)

        context.fill(rim, with: metal([0.44, 0.75, 0.33], across: body))
        context.fill(bevel, with: metal([0.97, 0.72, 0.49, 0.84], across: body))
        context.fill(face, with: metal([0.80, 0.89, 0.71], across: lid))
        context.stroke(face, with: .color(Color(white: 0.42).opacity(0.55)), lineWidth: 0.8)

        var brush = context
        brush.clip(to: face)
        for (index, y) in stride(from: lid.minY + 1, to: lid.maxY, by: 1.25).enumerated() {
            let shade = index.isMultiple(of: 3) ? 1.0 : 0.16
            let opacity = index.isMultiple(of: 5) ? 0.10 : 0.055
            let grain = Path { path in
                path.move(to: CGPoint(x: lid.minX, y: y))
                path.addLine(to: CGPoint(x: lid.maxX, y: y))
            }
            brush.stroke(grain, with: .color(Color(white: shade).opacity(opacity)), lineWidth: 0.45)
        }

        for point in endpoints.values {
            let ring = CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)
            context.fill(Path(ellipseIn: ring), with: metal([0.98, 0.57, 0.91], across: ring))
            context.stroke(Path(ellipseIn: ring), with: .color(Color(white: 0.38)), lineWidth: 0.7)
            context.fill(Path(ellipseIn: ring.insetBy(dx: 2, dy: 2)), with: .color(Color(white: 0.24)))
        }

        let pinOneDot = CGRect(x: 18, y: 18, width: 5, height: 5)
        context.fill(Path(ellipseIn: pinOneDot), with: .color(Color(white: 0.19)))
        context.stroke(rim, with: .color(isSelected ? .cyan : Color(white: 0.32)),
                       lineWidth: isSelected ? 2 : 1)
    }

    private func metal(_ shades: [Double], across rect: CGRect) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: shades.map { Color(white: $0) }),
                        startPoint: CGPoint(x: rect.minX, y: rect.minY),
                        endPoint: CGPoint(x: rect.maxX, y: rect.maxY))
    }
}

struct CXOPhysicalView: View {
    let package: CXOPhysicalPackage
    let part: WorkbenchPart
    let source: CXO_DIP8
    let bench: Workbench
    let select: () -> Void
    let rotate: (Int) -> Void
    let editFrequency: () -> Void

    static func frequencyMarking(_ frequency: ClockFrequency) -> String {
        // The existing editor accepts kHz and MHz. Print sub-kHz values in Hz
        // while leaving the stored frequency and its unit intact.
        let displayed = frequency.hertz < 1_000 ? ClockFrequency(value: frequency.hertz, unit: .hertz) : frequency
        let label = displayed.label
        guard label.count > 8, let breakPoint = label.lastIndex(of: " ") else { return label }
        return "\(label[..<breakPoint])\n\(label[label.index(after: breakPoint)...])"
    }

    var body: some View {
        let turns = bench.rotations[part.id, default: 0]
        let lettering = ComponentLetteringLayout(uprightIn: package.body, turns: turns)
        let frequency = bench.clockFrequency(for: part.id, source: source)
        let terminals = source.pins.values.sorted { $0.number < $1.number }
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: package.body.width, height: package.body.height)
                .contentShape(Rectangle())
                .onTapGesture(perform: select)
                .contextMenu {
                    PartRotationCommands(rotate: rotate)
                    ComponentLabelMenu(part: part, bench: bench)
                    Button("Set Frequency…", action: editFrequency)
                    Button("Remove Part", role: .destructive) { bench.removePart(part.id) }
                }
                .position(x: package.body.midX, y: package.body.midY)
                .accessibilityLabel(part.label)

            if part.labelVisibility.showsValue {
                Text(verbatim: Self.frequencyMarking(frequency))
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(Color(white: 0.15))
                    .frame(width: 94, height: 37)
                    .rotationEffect(.degrees(lettering.localTextAngle))
                    .position(x: package.body.midX, y: package.body.midY)
                    .allowsHitTesting(false)
            }

            ComponentLettering(part: part, value: nil, layout: lettering)

            ForEach(terminals) { pin in
                if let point = package.endpoints[pin.number], let label = package.pinLabelPosition(for: pin.number, turns: turns) {
                    Text("\(pin.number) \(pin.name)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(white: 0.16))
                        .fixedSize()
                        .rotationEffect(.degrees(lettering.localTextAngle))
                        .position(label)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    SchematicPinButton(terminal: WorkbenchTerminal(partID: part.id, pinNumber: pin.number), bench: bench)
                        .position(point)
                }
            }
        }
        .frame(width: package.size.width, height: package.size.height)
    }
}
