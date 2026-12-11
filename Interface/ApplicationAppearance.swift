import AppKit
import SwiftUI

enum ApplicationAppearance: String, CaseIterable {
    case light = "Light"
    case dark = "Dark"
    case system = "System"

    static let preferenceKey = "applicationAppearance"

    static func stored(in defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    @MainActor
    func apply(to application: NSApplication) {
        switch self {
        case .light: application.appearance = NSAppearance(named: .aqua)
        case .dark: application.appearance = NSAppearance(named: .darkAqua)
        case .system: application.appearance = nil
        }
    }

    var explanation: String {
        switch self {
        case .light: "Always use Light mode in ChipSim."
        case .dark: "Always use Dark mode in ChipSim."
        case .system: "Follow the macOS appearance."
        }
    }
}

struct ApplicationAppearanceSettings: View {
    @Binding var selection: ApplicationAppearance

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Appearance")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 14) {
                ForEach(ApplicationAppearance.allCases, id: \.self) { appearance in
                    Button {
                        selection = appearance
                    } label: {
                        VStack(spacing: 7) {
                            WorkbenchAppearancePreview(appearance: appearance)
                                .frame(width: 126, height: 75)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(selection == appearance ? Color.accentColor : Color.primary.opacity(0.24),
                                                      lineWidth: selection == appearance ? 3 : 1)
                                }
                                .accessibilityHidden(true)
                            HStack(spacing: 4) {
                                Image(systemName: selection == appearance ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selection == appearance ? Color.accentColor : Color.secondary)
                                    .accessibilityHidden(true)
                                Text(appearance.rawValue)
                            }
                            .fontWeight(selection == appearance ? .semibold : .regular)
                        }
                        .padding(3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(appearance.rawValue)
                    .accessibilityAddTraits(selection == appearance ? .isSelected : [])
                    .accessibilityHint(appearance.explanation)
                    .help(appearance.explanation)
                }
            }
            Text(selection.explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct WorkbenchAppearancePreview: View {
    let appearance: ApplicationAppearance

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            switch appearance {
            case .light, .dark:
                drawWorkbench(in: context, bounds: bounds, dark: appearance == .dark)
            case .system:
                let halves = bounds.divided(atDistance: bounds.midX, from: .minXEdge)
                var light = context
                light.clip(to: Path(halves.slice))
                drawWorkbench(in: light, bounds: bounds, dark: false)
                var dark = context
                dark.clip(to: Path(halves.remainder))
                drawWorkbench(in: dark, bounds: bounds, dark: true)
            }
        }
    }

    private func drawWorkbench(in context: GraphicsContext, bounds: CGRect, dark: Bool) {
        context.fill(Path(bounds), with: .color(dark ? Color(white: 0.16) : Color(white: 0.98)))
        let gridInk = dark ? Color.white.opacity(0.25) : Color.black.opacity(0.23)
        let grid = Path { path in
            for x in stride(from: 5.0, to: bounds.width, by: 6) {
                for y in stride(from: 5.0, to: bounds.height, by: 6) {
                    path.addEllipse(in: CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        context.fill(grid, with: .color(gridInk))
        let wires = Path { path in
            path.addLines([CGPoint(x: 9, y: 20), CGPoint(x: 51, y: 20),
                           CGPoint(x: 51, y: 46), CGPoint(x: 84, y: 46)])
            path.move(to: CGPoint(x: 37, y: 57))
            path.addLines([CGPoint(x: 37, y: 65), CGPoint(x: 110, y: 65), CGPoint(x: 110, y: 51)])
        }
        context.stroke(wires, with: .color(dark ? Color(red: 0.36, green: 0.76, blue: 0.52) : Color(red: 0.16, green: 0.48, blue: 0.29)),
                       style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))

        let dip = CGRect(x: 16, y: 24, width: 46, height: 28)
        let pins = Path { path in
            for x in [21.0, 31, 41, 51] {
                path.addRoundedRect(in: CGRect(x: x, y: 19, width: 5, height: 7), cornerSize: CGSize(width: 1, height: 1))
                path.addRoundedRect(in: CGRect(x: x, y: 50, width: 5, height: 7), cornerSize: CGSize(width: 1, height: 1))
            }
        }
        context.fill(pins, with: .color(Color(red: 0.47, green: 0.67, blue: 0.74)))
        let body = Path(roundedRect: dip, cornerRadius: 4)
        context.fill(body, with: .color(Color(red: 1, green: 0.95, blue: 0.81)))
        context.stroke(body, with: .color(Color(white: 0.18)), lineWidth: 1.2)
        context.fill(Path(ellipseIn: CGRect(x: 21, y: 29, width: 3, height: 3)), with: .color(Color(white: 0.22)))
        context.draw(Text("4060").font(.system(size: 7, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color(white: 0.19)), at: CGPoint(x: dip.midX, y: dip.midY))

        let can = CGRect(x: 80, y: 19, width: 32, height: 32)
        let rim = Path(roundedRect: can, cornerRadius: 5)
        context.fill(rim, with: .color(Color(white: 0.53)))
        context.fill(Path(roundedRect: can.insetBy(dx: 2, dy: 2), cornerRadius: 3),
                     with: .linearGradient(Gradient(colors: [Color(white: 0.94), Color(white: 0.66)]),
                                           startPoint: can.origin, endPoint: CGPoint(x: can.maxX, y: can.maxY)))
        for x in [85.0, 104] {
            for y in [24.0, 43] {
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: .color(Color(white: 0.35)))
            }
        }
        context.draw(Text("1 Hz").font(.system(size: 7, weight: .medium, design: .monospaced))
            .foregroundStyle(Color(white: 0.16)), at: CGPoint(x: can.midX, y: can.midY))
    }
}
