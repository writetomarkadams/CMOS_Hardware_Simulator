import SwiftUI

extension CircuitFinding.Severity: CaseIterable {
    static let allCases: [Self] = [.error, .warning, .information]

    var title: String {
        switch self {
        case .error: "Error"
        case .warning: "Warning"
        case .information: "Information"
        }
    }

    var icon: String {
        switch self {
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .information: "info.circle"
        }
    }

    func tint(in scheme: ColorScheme) -> Color {
        switch self {
        case .error:
            scheme == .dark ? Color(red: 1, green: 0.49, blue: 0.49) : Color(red: 0.70, green: 0.12, blue: 0.17)
        case .warning:
            scheme == .dark ? Color(red: 1, green: 0.73, blue: 0.28) : Color(red: 0.52, green: 0.30, blue: 0.01)
        case .information:
            .secondary
        }
    }
}

struct CircuitCheckPresentation {
    let findings: [CircuitFinding]
    let counts: [CircuitFinding.Severity: Int]

    init(_ findings: [CircuitFinding] = []) {
        let groups = Dictionary(grouping: findings, by: \.severity)
        counts = groups.mapValues(\.count)
        self.findings = CircuitFinding.Severity.allCases.flatMap { severity in
            groups[severity, default: []].sorted {
                if $0.location != $1.location { return $0.location < $1.location }
                if $0.id.rule != $1.id.rule { return $0.id.rule < $1.id.rule }
                return $0.target.order < $1.target.order
            }
        }
    }

    var emptyMessage: String? { findings.isEmpty ? "No circuit issues detected." : nil }
}

extension CircuitFinding.Target {
    fileprivate var order: (Int, Int, Int) {
        switch self {
        case .component(let id): (0, id, 0)
        case .pin(let terminal): (1, terminal.partID, terminal.pinNumber)
        case .wire(let id): (2, id, 0)
        case .net(let terminal): (3, terminal.partID, terminal.pinNumber)
        }
    }

    func location(pins: [WorkbenchTerminal: CGPoint], junctions: [Int: CGPoint],
                  partBounds: [Int: CGRect], wires: [WorkbenchWire]) -> CGPoint? {
        func point(at terminal: WorkbenchTerminal) -> CGPoint? {
            terminal.isJunction ? junctions[terminal.pinNumber] : pins[terminal]
        }
        switch self {
        case .component(let id):
            return partBounds[id].map { CGPoint(x: $0.midX, y: $0.midY) }
        case .pin(let terminal), .net(let terminal):
            return point(at: terminal)
        case .wire(let id):
            guard let wire = wires.first(where: { $0.id == id }),
                  let first = point(at: wire.first), let second = point(at: wire.second) else { return nil }
            let bounds = Path { $0.addLines(wire.route(from: first, to: second)) }.boundingRect
            return bounds.isNull ? first : CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }
}

extension Workbench {
    func diagnosticNetNames(for target: CircuitFinding.Target) -> [String] {
        let anchors = diagnosticTerminals(for: target) ?? []
        let nets = Set(anchors.compactMap { circuitNet(at: $0).map(ObjectIdentifier.init) })
        guard !nets.isEmpty else { return [] }
        func belongs(_ terminal: WorkbenchTerminal) -> Bool {
            circuitNet(at: terminal).map { nets.contains(ObjectIdentifier($0)) } ?? false
        }
        let labels = netLabels.filter { belongs($0.terminal) }.map(\.name)
        let importedNames = wires.compactMap { wire in belongs(wire.first) ? wire.netName : nil }
        return Set(labels + importedNames).sorted()
    }
}

struct CircuitSeverityIcon: View {
    let severity: CircuitFinding.Severity
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(systemName: severity.icon)
            .foregroundStyle(severity.tint(in: scheme))
            .accessibilityLabel(severity.title)
    }
}

struct CircuitFindingRow: View {
    let finding: CircuitFinding
    let location: String
    let netNames: [String]
    let state: LogicState?
    let selected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            CircuitSeverityIcon(severity: finding.severity)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text(finding.title).font(.subheadline.weight(.semibold))
                Text(location).foregroundStyle(.secondary)
                if !netNames.isEmpty {
                    Text("Net · \(netNames.joined(separator: ", "))").foregroundStyle(.secondary)
                }
                if let state {
                    Text("Current state · \(state.description)").font(.caption.monospaced())
                }
                Text(finding.suggestion).font(.callout)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(selected ? Color.accentColor.opacity(0.16) : .clear, in: .rect(cornerRadius: 6))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
