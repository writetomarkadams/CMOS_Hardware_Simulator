import SwiftUI

enum LEDPhysicalAppearance: String, Codable, CaseIterable {
    case side, top

    var title: String {
        switch self {
        case .side: "Side View"
        case .top: "Top View"
        }
    }
}

struct LEDPhysicalPackage {
    let appearance: LEDPhysicalAppearance
    let size = CGSize(width: 100, height: 100)

    var endpoints: [Int: CGPoint] {
        switch appearance {
        case .side: [2: CGPoint(x: 40, y: 90), 1: CGPoint(x: 60, y: 90)]
        case .top: [2: CGPoint(x: 10, y: 50), 1: CGPoint(x: 90, y: 50)]
        }
    }

    func outward(for pin: Int) -> CGPoint {
        switch appearance {
        case .side: CGPoint(x: 0, y: 1)
        case .top: CGPoint(x: pin == 2 ? -1 : 1, y: 0)
        }
    }

    let bodyScale: CGFloat = 0.5

    var bodyCenter: CGPoint { CGPoint(x: 50, y: appearance == .side ? 39 : 50) }

    private var bodyTransform: CGAffineTransform {
        CGAffineTransform(a: bodyScale, b: 0, c: 0, d: bodyScale,
                          tx: bodyCenter.x * (1 - bodyScale), ty: bodyCenter.y * (1 - bodyScale))
    }

    var sideFlange: CGRect { CGRect(x: 30, y: 56, width: 40, height: 7).applying(bodyTransform) }

    var lens: Path {
        Path { path in
            switch appearance {
            case .side:
                path.move(to: CGPoint(x: 33, y: 59))
                path.addLine(to: CGPoint(x: 33, y: 34))
                path.addQuadCurve(to: CGPoint(x: 50, y: 15), control: CGPoint(x: 33, y: 15))
                path.addQuadCurve(to: CGPoint(x: 67, y: 34), control: CGPoint(x: 67, y: 15))
                path.addLine(to: CGPoint(x: 67, y: 59))
            case .top:
                path.move(to: CGPoint(x: 72, y: 36))
                path.addQuadCurve(to: CGPoint(x: 48, y: 24), control: CGPoint(x: 63, y: 24))
                path.addCurve(to: CGPoint(x: 48, y: 76), control1: CGPoint(x: 13, y: 24),
                              control2: CGPoint(x: 13, y: 76))
                path.addQuadCurve(to: CGPoint(x: 72, y: 64), control: CGPoint(x: 63, y: 76))
            }
            path.closeSubpath()
        }.applying(bodyTransform)
    }

    func leadBase(for pin: Int, at end: CGPoint) -> CGPoint {
        switch appearance {
        case .side: CGPoint(x: end.x, y: 61).applying(bodyTransform)
        case .top: CGPoint(x: pin == 2 ? 24 : 71, y: end.y).applying(bodyTransform)
        }
    }

    func polarityPosition(for end: CGPoint) -> CGPoint {
        switch appearance {
        case .side: CGPoint(x: end.x < 50 ? end.x - 10 : end.x + 10, y: 75)
        case .top: CGPoint(x: end.x < 50 ? end.x + 8 : end.x - 8, y: 35)
        }
    }
}

struct LEDPhysicalView: View {
    let package: LEDPhysicalPackage
    let part: WorkbenchPart
    let bench: Workbench
    let isSelected: Bool
    let select: () -> Void
    let rotate: (Int) -> Void

    var body: some View {
        let lit = bench.illuminatedLEDs.contains(part.id)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                drawPackage(in: context, lit: lit)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Color.clear
                .frame(width: 28, height: 29)
                .contentShape(Rectangle())
                .onTapGesture(perform: select)
                .contextMenu {
                    ComponentLabelMenu(part: part, bench: bench)
                    Menu("Physical Appearance") {
                        Picker("Physical Appearance", selection: Binding(
                            get: { package.appearance },
                            set: { bench.setLEDPhysicalAppearance($0, for: part.id) }
                        )) {
                            ForEach(LEDPhysicalAppearance.allCases, id: \.self) { appearance in
                                Text(appearance.title).tag(appearance)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    PartRotationCommands(rotate: rotate)
                    Button("Remove Part", role: .destructive) { bench.removePart(part.id) }
                }
                .position(package.bodyCenter)
                .accessibilityLabel(part.label)
                .accessibilityValue(lit ? "On" : "Off")

            let isSide = package.appearance == .side
            ComponentLettering(part: part, value: "LED", layout: ComponentLetteringLayout(
                center: package.bodyCenter,
                axis: isSide ? CGPoint(x: 0, y: 1) : CGPoint(x: 1, y: 0),
                bodyHalfThickness: isSide ? package.sideFlange.width / 2 : package.lens.boundingRect.height / 2,
                turns: bench.rotations[part.id, default: 0]
            ))

            ForEach([2, 1], id: \.self) { pin in
                if let end = package.endpoints[pin] {
                    SchematicPinButton(terminal: WorkbenchTerminal(partID: part.id, pinNumber: pin), bench: bench)
                        .position(end)
                }
            }
        }
        .frame(width: package.size.width, height: package.size.height)
    }

    private func drawPackage(in context: GraphicsContext, lit: Bool) {
        let lens = package.lens
        let bounds = lens.boundingRect
        let rim = Color(red: 0.35, green: 0.06, blue: 0.09)
        if lit {
            var glow = context
            glow.addFilter(.blur(radius: 5 * package.bodyScale))
            glow.fill(lens, with: .color(.red.opacity(0.34)))
        }
        for (pin, end) in package.endpoints {
            let lead = Path { path in
                let base = package.leadBase(for: pin, at: end)
                path.move(to: base)
                if package.appearance == .side {
                    path.addLine(to: CGPoint(x: base.x, y: base.y + 5))
                    path.addLine(to: CGPoint(x: end.x, y: base.y + 10))
                }
                path.addLine(to: end)
            }
            context.stroke(lead, with: .color(Color(white: 0.38)), lineWidth: 4)
            context.stroke(lead, with: .color(Color(white: 0.81)), lineWidth: 2)
            context.draw(Text(pin == 2 ? "A" : "K").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.primary), at: package.polarityPosition(for: end))
        }
        let shades = lit
            ? [Color(red: 1, green: 0.48, blue: 0.42), .red, Color(red: 0.64, green: 0.02, blue: 0.07)]
            : [Color(red: 0.81, green: 0.37, blue: 0.41), Color(red: 0.62, green: 0.13, blue: 0.19), rim]
        context.fill(lens, with: .linearGradient(Gradient(colors: shades),
                     startPoint: CGPoint(x: bounds.minX, y: bounds.minY),
                     endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY)))
        context.stroke(lens, with: .color(isSelected ? .accentColor : rim), lineWidth: isSelected ? 2 : 1)
        let scale = package.bodyScale
        let sheen = CGRect(x: bounds.minX + 8 * scale, y: bounds.minY + 8 * scale,
                           width: 11 * scale, height: 6 * scale)
        context.fill(Path(ellipseIn: sheen), with: .color(.white.opacity(lit ? 0.55 : 0.28)))
        if package.appearance == .side {
            let flange = Path(roundedRect: package.sideFlange, cornerRadius: 2 * scale)
            context.fill(flange, with: .color(shades[1]))
            context.stroke(flange, with: .color(rim), lineWidth: 1)
        }
    }
}
