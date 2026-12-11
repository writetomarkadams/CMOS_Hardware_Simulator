import SwiftUI

struct TO92Package {
    let size = CGSize(width: 80, height: 80)
    let body = CGRect(x: 18, y: 12, width: 44, height: 40)
    let leads: [Pin]
    let endpoints: [Int: CGPoint]

    init?(part: WorkbenchPart) {
        switch part.component {
        case let transistor as Transistor where transistor.definition.package == .to92:
            leads = transistor.definition.leads.map { transistor.pin($0) }
        case let mosfet as TwoN7000:
            leads = [mosfet.source, mosfet.gate, mosfet.drain]
        default:
            return nil
        }
        let grid = WorkbenchWire.gridSpacing
        // Keep the existing offsets from the rotation pivot for saved wire routes.
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        endpoints = Dictionary(uniqueKeysWithValues: leads.enumerated().map { index, lead in
            (lead.number, CGPoint(x: center.x + CGFloat(2 * (index - 1)) * grid,
                                y: center.y + 3 * grid))
        })
    }

    var artworkBounds: CGRect {
        endpoints.values.reduce(body) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    func leadStart(for endpoint: CGPoint) -> CGPoint {
        CGPoint(x: body.midX + 0.7 * (endpoint.x - body.midX), y: body.maxY - 3)
    }

    func leadPath(to endpoint: CGPoint, trim: CGFloat = 0) -> Path {
        let start = leadStart(for: endpoint)
        return Path { path in
            path.addLines([
                start,
                CGPoint(x: start.x, y: body.maxY + 3),
                CGPoint(x: endpoint.x, y: endpoint.y - 5),
                CGPoint(x: endpoint.x, y: endpoint.y - trim)
            ])
        }
    }

    func drawArtwork(in context: GraphicsContext, isSelected: Bool, isOpen: (Int) -> Bool) {
        for (number, endpoint) in endpoints {
            let lead = leadPath(to: endpoint, trim: isOpen(number) ? 2.5 : 0)
            context.stroke(lead, with: .color(Color(white: 0.29)), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            context.stroke(lead, with: .color(Color(white: 0.76)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }

        let housing = Path(roundedRect: body, cornerRadius: 2)
        let face = body.insetBy(dx: 1.5, dy: 1.5)
        context.fill(housing, with: .linearGradient(Gradient(colors: [Color(white: 0.27), Color(white: 0.08)]),
                     startPoint: CGPoint(x: body.minX, y: body.minY),
                     endPoint: CGPoint(x: body.maxX, y: body.maxY)))
        context.fill(Path(roundedRect: face, cornerRadius: 1), with: .linearGradient(
            Gradient(colors: [Color(white: 0.17), Color(white: 0.12)]),
            startPoint: CGPoint(x: face.midX, y: face.minY), endPoint: CGPoint(x: face.midX, y: face.maxY)
        ))
        context.stroke(housing, with: .color(isSelected ? .cyan : Color(white: 0.08)), lineWidth: isSelected ? 2 : 1)
    }
}

struct TO92PackageView: View {
    let package: TO92Package
    let part: WorkbenchPart
    let markingValue: String
    let bench: Workbench
    let select: () -> Void
    let rotate: (Int) -> Void
    let editProperties: (() -> Void)?

    var body: some View {
        let face = package.body
        let turns = bench.rotations[part.id, default: 0]
        let lettering = ComponentLetteringLayout(bounds: package.artworkBounds, axis: CGPoint(x: 1, y: 0), turns: turns)
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                if part.labelVisibility.showsValue {
                    var marking = context
                    marking.translateBy(x: face.midX, y: face.midY)
                    marking.rotate(by: .degrees(lettering.localTextAngle))
                    let designation = markingValue
                    let split = designation.index(designation.startIndex, offsetBy: 2)
                    let lines = [designation[..<split], designation[split...]]
                    for (index, line) in lines.enumerated() {
                        marking.draw(Text(verbatim: String(line))
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(white: 0.83)),
                            at: CGPoint(x: 0, y: index == 0 ? -5 : 5))
                    }
                }
                for lead in package.leads {
                    let endpoint = package.endpoints[lead.number]!
                    let start = package.leadStart(for: endpoint)
                    var terminalMarking = context
                    terminalMarking.translateBy(x: (start.x + endpoint.x) / 2 + 6.5, y: face.maxY + 9)
                    terminalMarking.rotate(by: .degrees(-Double(turns * 90)))
                    terminalMarking.draw(Text(lead.name).font(.system(size: 8, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.primary), at: .zero)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            Color.clear
                .frame(width: face.width, height: face.height)
                .contentShape(Rectangle())
                .onTapGesture(perform: select)
                .contextMenu {
                    PartRotationCommands(rotate: rotate)
                    ComponentLabelMenu(part: part, bench: bench)
                    if let editProperties { Button("Properties…", action: editProperties) }
                    Button("Remove Part", role: .destructive) { bench.removePart(part.id) }
                }
                .position(x: face.midX, y: face.midY)
                .accessibilityLabel(part.label)

            ComponentLettering(part: part, value: nil, layout: lettering)

            ForEach(package.leads) { lead in
                SchematicPinButton(terminal: WorkbenchTerminal(partID: part.id, pinNumber: lead.number), bench: bench)
                    .position(package.endpoints[lead.number]!)
            }
        }
        .frame(width: package.size.width, height: package.size.height)
    }
}

struct TransistorProperties: View {
    let partID: Int
    let bench: Workbench
    @Environment(\.dismiss) private var dismiss
    @State private var designation: TransistorDesignation

    init(partID: Int, bench: Workbench, designation: TransistorDesignation) {
        self.partID = partID
        self.bench = bench
        _designation = State(initialValue: designation)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Transistor Properties").font(.headline)
            Picker("Designation", selection: $designation) {
                ForEach(TransistorDesignation.allCases) { option in
                    Text(option.rawValue).tag(option)
                        .disabled(!bench.canSetTransistorDesignation(option, for: partID))
                }
            }
            if designation == .bc547B {
                Text("onsemi BC547BG · Ideal switching and limited DC approximation")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if designation == .twoN3906 {
                Text("onsemi 2N3906 · Ideal digital high-side switching only")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if TransistorDesignation.allCases.contains(where: { !bench.canSetTransistorDesignation($0, for: partID) }) {
                Text("Some designations are unavailable because they would change the existing terminal layout.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") {
                    bench.setTransistorDesignation(designation, for: partID)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!bench.canSetTransistorDesignation(designation, for: partID))
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}
