import Foundation
import CoreGraphics
import Dispatch
import Observation

struct WorkbenchTerminal: Hashable, Codable {
    let partID: Int
    let pinNumber: Int

    var isJunction: Bool { partID == 0 }

    static func junction(_ id: Int) -> Self { Self(partID: 0, pinNumber: id) }
}

struct WorkbenchNetLabel: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var terminal: WorkbenchTerminal

    static func normalizedName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .newlines.union(.controlCharacters)) == nil else {
            return nil
        }
        return trimmed
    }
}

enum MultiUnitChip: String, CaseIterable, Identifiable, Codable {
    case and = "4081"
    case hc00 = "74HC00"
    case hc02 = "74HC02"
    case hc04 = "74HC04"
    case hc08 = "74HC08"
    case hc14 = "74HC14"
    case hc32 = "74HC32"
    case hc86 = "74HC86"
    case nand = "4011"
    case or = "4071"
    case xor = "4070"
    case jk = "4027"
    case inverter = "40106"
    case dualBCD = "4518"
    case dualBinary = "4520"

    var id: String { rawValue }
    var hcPackage: HCGatePackage? { HCGatePackage(rawValue: rawValue) }

    init(_ package: HCGatePackage) { self = Self(rawValue: package.rawValue)! }

    var is74HC: Bool { rawValue.hasPrefix("74HC") }
    var partName: String { is74HC ? rawValue : "CD\(rawValue)" }

    var gateMarking: String? {
        switch self {
        case .and, .hc08: "AND"
        case .nand, .hc00: "NAND"
        case .or, .hc32: "OR"
        case .hc02: "NOR"
        case .xor, .hc86: "XOR"
        case .hc04: "NOT"
        case .inverter, .hc14: "SCHMITT NOT"
        case .jk, .dualBCD, .dualBinary: nil
        }
    }

    var unitName: String {
        switch self {
        case .and, .hc08: "AND Gate"
        case .nand, .hc00: "NAND Gate"
        case .hc02: "NOR Gate"
        case .hc04: "Inverter"
        case .hc14: "Schmitt Inverter (digital only)"
        case .or, .hc32: "OR Gate"
        case .xor, .hc86: "XOR Gate"
        case .jk: "JK Flip-Flop"
        case .inverter: "Schmitt Inverter"
        case .dualBCD: "Dual BCD Counter"
        case .dualBinary: "Dual Binary Counter"
        }
    }

    func makeComponent() -> any LogicComponent {
        switch self {
        case .and: CD4081()
        case .hc08: SN74HC08()
        case .hc00, .hc02, .hc04, .hc14, .hc32, .hc86: hcPackage!.makeComponent()
        case .nand: CD4011()
        case .or: CD4071()
        case .xor: CD4070()
        case .jk: CD4027()
        case .inverter: CD40106()
        case .dualBCD: DualCounter(.bcd)
        case .dualBinary: DualCounter(.binary)
        }
    }

    var powerUnit: ChipUnit {
        let chip = makeComponent() as! any PoweredChip
        return ChipUnit(id: units.count + 1, pinNumbers: [chip.supplyPins.vss, chip.supplyPins.vdd].sorted())
    }

    var allUnits: [ChipUnit] { units + [powerUnit] }

    var units: [ChipUnit] {
        switch self {
        case .and, .nand, .or, .xor, .hc00, .hc02, .hc08, .hc32, .hc86:
            QuadGate.allCases.map { gate in
                let (a, b, y) = hcPackage?.quadTerminals(gate) ??
                    (self == .hc08 ? SN74HC08.terminals(gate) : gate.terminals)
                return ChipUnit(id: gate.rawValue, pinNumbers: [a, b, y].sorted())
            }
        case .hc04, .hc14:
            HCGatePackage.inverterTerminals.enumerated().map { index, pair in
                ChipUnit(id: index + 1, pinNumbers: [pair.input, pair.output].sorted())
            }
        case .jk, .dualBCD, .dualBinary: [ChipUnit(id: 1, pinNumbers: Array(1...7)), ChipUnit(id: 2, pinNumbers: Array(9...15))]
        case .inverter:
            CD40106.gatePins.enumerated().map { index, pair in
                ChipUnit(id: index + 1, pinNumbers: [pair.0, pair.1].sorted())
            }
        }
    }
}

struct ChipUnit: Identifiable, Equatable {
    let id: Int
    let pinNumbers: [Int]

    var letter: String { String(UnicodeScalar(64 + id)!) }
}

struct ChipUnitPlacement {
    let kind: MultiUnitChip
    let packageID: Int
    let unit: ChipUnit

    var reference: String { "U\(packageID)\(unit.letter)" }
    var isPowerUnit: Bool { unit.id == kind.powerUnit.id }
}

struct WorkbenchPart: Identifiable {
    let id: Int
    let name: String
    let component: any LogicComponent

    let unitPlacement: ChipUnitPlacement?
    let chipNumber: Int?

    let designation: String?
    let importedReference: String?
    let importedSymbol: ImportedSymbol?
    var ledPhysicalAppearance: LEDPhysicalAppearance
    var labelVisibility: ComponentLabelVisibility

    init(id: Int, name: String, component: any LogicComponent, unitPlacement: ChipUnitPlacement?,
         chipNumber: Int?, importedReference: String? = nil, importedSymbol: ImportedSymbol? = nil,
         designation: String? = nil, ledPhysicalAppearance: LEDPhysicalAppearance = .side,
         labelVisibility: ComponentLabelVisibility = .init()) {
        self.id = id
        self.name = name
        self.component = component
        self.unitPlacement = unitPlacement
        self.chipNumber = chipNumber
        self.designation = designation
        self.importedReference = importedReference
        self.importedSymbol = importedSymbol
        self.ledPhysicalAppearance = ledPhysicalAppearance
        self.labelVisibility = labelVisibility
    }

    var referenceBase: String? {
        if let designation { return designation }
        if let importedReference { return importedReference }
        if let unitPlacement { return "U\(unitPlacement.packageID)" }
        if let chipNumber { return "U\(chipNumber)" }
        if component is PinHeader { return "J\(id)" }
        if component is Capacitor { return "C\(id)" }
        if component is Resistor { return "R\(id)" }
        if component is Diode1N4148 || component is LED3mm { return "D\(id)" }
        if component is any MomentaryMechanicalContact { return "SW\(id)" }
        if component is Transistor || component is TwoN7000 { return "Q\(id)" }
        return nil
    }

    var reference: String? {
        referenceBase.map { $0 + (unitPlacement?.unit.letter ?? "") }
    }

    var referencePrefix: String {
        let prefix = referenceBase?.prefix(while: { $0.isLetter || $0 == "#" }) ?? ""
        if prefix.contains(where: \.isLetter) { return String(prefix).uppercased() }
        if component is WorkbenchSwitch { return "SW" }
        if component is WorkbenchLED { return "D" }
        if component is WorkbenchClock { return "X" }
        if component is WorkbenchPower { return "#PWR" }
        if component is WorkbenchPullUp { return "R" }
        return "U"
    }

    var label: String {
        let displayName = (component as? Transistor)?.designation.rawValue ?? name
        if let reference { return "\(displayName) \(reference)" }
        return "\(displayName) \(id)"
    }

    var pins: [Int: Pin] {
        guard let unitPlacement else { return component.pins }
        return component.pins.filter {
            unitPlacement.unit.pinNumbers.contains($0.key)
        }
    }
}

struct SchematicMark: Codable {
    enum Kind: String, Codable { case label, noConnect, junction }
    let kind: Kind
    let position: CGPoint
    var text: String? = nil
}

enum WireColour: String, CaseIterable, Codable {
    case black, grey, brown, red, orange, yellow, green, blue, violet

    var title: String { rawValue.capitalized }
}

struct WorkbenchWire: Identifiable, Codable {
    let id: Int
    let first: WorkbenchTerminal
    let second: WorkbenchTerminal
    let bends: [CGPoint]
    let netName: String?
    enum SourceRoute: String, Codable { case straight, alias, pinAttachment }
    let sourceRoute: SourceRoute?
    var colour: WireColour

    init(id: Int, first: WorkbenchTerminal, second: WorkbenchTerminal, bends: [CGPoint], netName: String? = nil,
         sourceRoute: SourceRoute? = nil, colour: WireColour = .green) {
        self.id = id
        self.first = first
        self.second = second
        self.bends = bends
        self.netName = netName
        self.sourceRoute = sourceRoute
        self.colour = colour
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int.self, forKey: .id)
        first = try values.decode(WorkbenchTerminal.self, forKey: .first)
        second = try values.decode(WorkbenchTerminal.self, forKey: .second)
        bends = try values.decode([CGPoint].self, forKey: .bends)
        netName = try values.decodeIfPresent(String.self, forKey: .netName)
        sourceRoute = try values.decodeIfPresent(SourceRoute.self, forKey: .sourceRoute)
        colour = try values.decodeIfPresent(WireColour.self, forKey: .colour) ?? .green
    }

    static let gridSpacing: CGFloat = 10

    static func snap(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x / gridSpacing).rounded() * gridSpacing,
                y: (point.y / gridSpacing).rounded() * gridSpacing)
    }

    func route(from start: CGPoint, to end: CGPoint) -> [CGPoint] {
        if sourceRoute == nil, netName != nil, bends.isEmpty,
           abs(start.x - end.x) > 20, abs(start.y - end.y) > 1 {
            let middleX = Self.snap(CGPoint(x: (start.x + end.x) / 2, y: 0)).x
            return Self.gridRoute(from: start, through: [
                CGPoint(x: middleX, y: Self.snap(start).y),
                CGPoint(x: middleX, y: Self.snap(end).y), end
            ])
        }
        if sourceRoute == .straight {
            return Self.orthogonalRoute(from: start, through: bends + [end])
        }
        return Self.gridRoute(from: start, through: bends + [end])
    }

    // Off-grid pins need short leads to the routing grid. Stored waypoints
    // can also be off-grid in older archives or after splitting a source wire.
    static func gridRoute(from start: CGPoint, through waypoints: [CGPoint]) -> [CGPoint] {
        var anchors: [CGPoint] = []
        var previous = start
        for target in waypoints where target != previous {
            let horizontal = previous.y == target.y
            let vertical = previous.x == target.x
            let snappedStart = snap(previous)
            let snappedEnd = snap(target)
            let shortLead = abs(previous.x - target.x) + abs(previous.y - target.y) <= gridSpacing
            if !(horizontal && (previous.y == snappedStart.y || shortLead)),
               !(vertical && (previous.x == snappedStart.x || shortLead)) {
                anchors.append(snappedStart)
                anchors.append(snappedEnd)
            }
            anchors.append(target)
            previous = target
        }
        return orthogonalRoute(from: start, through: anchors)
    }

    func isDrawn(from start: CGPoint, to end: CGPoint) -> Bool {
        sourceRoute != .alias &&
            (sourceRoute != .pinAttachment || hypot(start.x - end.x, start.y - end.y) > 0.001)
    }

    // The points describe geometry only. A bend or crossing never creates an electrical junction.
    static func orthogonalRoute(from start: CGPoint, through waypoints: [CGPoint]) -> [CGPoint] {
        var points = [start]
        for target in waypoints {
            let previous = points[points.count - 1]
            guard target != previous else { continue }
            let dx = target.x - previous.x
            let dy = target.y - previous.y
            if dx != 0, dy != 0 {
                var horizontalFirst = abs(dx) >= abs(dy)
                if points.count >= 2 {
                    let incoming = points[points.count - 2]
                    // Avoid doubling back over the leg into an existing bend.
                    if previous.y == incoming.y, (previous.x - incoming.x) * dx < 0 {
                        horizontalFirst = false
                    } else if previous.x == incoming.x, (previous.y - incoming.y) * dy < 0 {
                        horizontalFirst = true
                    }
                }
                points.append(horizontalFirst ? CGPoint(x: target.x, y: previous.y)
                                              : CGPoint(x: previous.x, y: target.y))
            }
            points.append(target)
        }
        return points
    }
}

@Observable
final class WorkbenchSwitch: LogicComponent {
    let showsValue: Bool
    private(set) var isOn = false
    let pins = [1: Pin(number: 1, name: "OUT", direction: .output)]

    init(showsValue: Bool = false) {
        self.showsValue = showsValue
        pins[1]!.drive(.low)
    }

    func toggle() {
        isOn.toggle()
        pins[1]!.drive(isOn ? .high : .low)
    }

    func evaluate() {}
}

class WorkbenchClock: LogicComponent {
    /// Units the frequency editor offers and the workbench accepts.
    var allowedFrequencyUnits: [ClockFrequencyUnit] { ClockFrequencyUnit.allCases }

    func accepts(_ frequency: ClockFrequency) -> Bool {
        allowedFrequencyUnits.contains(frequency.unit) && frequency.isValid
    }

    let pins: [Int: Pin]
    let output: Pin
    private(set) var phase: LogicState = .low
    fileprivate lazy var periodicClock = PeriodicClockSource()

    var defaultFrequency: ClockFrequency { ClockFrequency(value: 1, unit: .hertz) }

    init(outputNumber: Int = 1, inputs: [Pin] = []) {
        output = Pin(number: outputNumber, name: "OUT", direction: .output)
        pins = Dictionary(uniqueKeysWithValues: (inputs + [output]).map { ($0.number, $0) })
        output.drive(.low)
    }

    func advance() {
        phase = phase.inverted
        evaluate()
    }

    func stop() {
        phase = .low
        evaluate()
    }

    func evaluate() { output.drive(phase) }
}

final class CXO_DIP8: WorkbenchClock, PoweredChip {
    let supplyPins = (vdd: 8, vss: 4)
    private let enable = Pin(number: 1, name: "EN", direction: .input)

    init() {
        super.init(outputNumber: 5, inputs: [
            enable, Pin(number: 4, name: "GND", direction: .power),
            Pin(number: 8, name: "VCC", direction: .power)
        ])
    }

    // Existing archives and KiCad imports can omit a frequency.
    override var defaultFrequency: ClockFrequency { ClockFrequency(value: 1, unit: .megahertz) }

    var isEnabled: Bool { enable.state == .high || enable.state == .highImpedance }

    override func evaluate() {
        output.drive(isEnabled ? phase : enable.state == .low ? .highImpedance : .undefined)
    }
}

enum PowerRail: String, Codable {
    case fiveVolts = "+5V"
    case ground = "GND"

    var level: LogicState { self == .fiveVolts ? .high : .low }
}

final class WorkbenchPower: LogicComponent {
    let rail: PowerRail
    let pins: [Int: Pin]

    init(_ rail: PowerRail) {
        self.rail = rail
        let terminal = Pin(number: 1, name: rail.rawValue, direction: .power)
        terminal.drivenSupplyRail = rail == .fiveVolts ? .fiveVolts : .ground
        terminal.drive(rail.level)
        pins = [1: terminal]
    }

    func evaluate() {}
}

final class WorkbenchPullUp: LogicComponent {
    let pins = [1: Pin(number: 1, name: "OUT", direction: .output, isWeakDriver: true)]

    init() {
        pins[1]!.drive(.high)
    }

    func evaluate() {}
}

final class WorkbenchLED: LogicComponent {
    let pins = [1: Pin(number: 1, name: "IN", direction: .input)]

    func evaluate() {}
}

@Observable
final class Workbench {
    private(set) var parts: [WorkbenchPart] = []
    private(set) var wires: [WorkbenchWire] = []
    private(set) var netLabels: [WorkbenchNetLabel] = []

    struct NetHighlight {
        let wireIDs: Set<Int>
        let terminals: Set<WorkbenchTerminal>
    }

    private enum NetHighlightAnchor {
        case wire(Int)
        case terminal(WorkbenchTerminal)
    }

    private var manualHighlightAnchor: NetHighlightAnchor?
    private(set) var manualNetHighlight: NetHighlight?
    private(set) var diagnosticNetHighlight: NetHighlight?
    private(set) var selectedCircuitFinding: CircuitFinding.ID?

    var netHighlight: NetHighlight? {
        guard let manual = manualNetHighlight else { return diagnosticNetHighlight }
        guard let diagnostic = diagnosticNetHighlight else { return manual }
        return NetHighlight(wireIDs: manual.wireIDs.union(diagnostic.wireIDs),
                            terminals: manual.terminals.union(diagnostic.terminals))
    }

    func highlightNet(containingWire id: Int) {
        manualHighlightAnchor = .wire(id)
        refreshNetHighlight()
    }

    func highlightNet(containing terminal: WorkbenchTerminal) {
        manualHighlightAnchor = .terminal(terminal)
        refreshNetHighlight()
    }

    func clearNetHighlight() {
        manualHighlightAnchor = nil
        manualNetHighlight = nil
    }

    func selectCircuitFinding(_ id: CircuitFinding.ID?) {
        selectedCircuitFinding = id
        refreshDiagnosticHighlight()
    }

    func refreshCircuitFindings() -> [CircuitFinding] {
        let findings = checkCircuit()
        if !findings.contains(where: { $0.id == selectedCircuitFinding }) {
            selectCircuitFinding(nil)
        }
        return findings
    }

    private func refreshNetHighlight() {
        if let anchor = manualHighlightAnchor {
            let terminal: WorkbenchTerminal?
            switch anchor {
            case .wire(let id): terminal = wires.first { $0.id == id }?.first
            case .terminal(let endpoint): terminal = endpoint
            }
            manualNetHighlight = terminal.flatMap { highlightNets(at: [$0]) }
            if manualNetHighlight == nil { manualHighlightAnchor = nil }
        }
        refreshDiagnosticHighlight()
    }

    private func refreshDiagnosticHighlight() {
        guard let target = selectedCircuitFinding?.target,
              let terminals = diagnosticTerminals(for: target) else {
            selectedCircuitFinding = nil
            diagnosticNetHighlight = nil
            return
        }
        diagnosticNetHighlight = highlightNets(at: terminals)
    }

    /// Resolve stable anchors against the current document. An isolated pin
    /// still has a valid target and simply has no net to highlight.
    func diagnosticTerminals(for target: CircuitFinding.Target) -> [WorkbenchTerminal]? {
        switch target {
        case .pin(let terminal), .net(let terminal):
            let exists = terminal.isJunction ? junctions[terminal.pinNumber] != nil
                : parts.contains { $0.id == terminal.partID && $0.pins[terminal.pinNumber] != nil }
            guard exists else { return nil }
            if case .net = target, circuitNet(at: terminal) == nil { return nil }
            return [terminal]
        case .wire(let id):
            return wires.first { $0.id == id }.map { [$0.first, $0.second] }
        case .component(let id):
            return parts.first { $0.id == id }.map {
                $0.pins.keys.sorted().map { WorkbenchTerminal(partID: id, pinNumber: $0) }
            }
        }
    }

    private func highlightNets(at anchors: [WorkbenchTerminal]) -> NetHighlight? {
        let nets = Set(anchors.compactMap { netsByTerminal[$0].map(ObjectIdentifier.init) })
        guard !nets.isEmpty else { return nil }
        let terminals = Set(netsByTerminal.compactMap { nets.contains(ObjectIdentifier($0.value)) ? $0.key : nil })
        let wireIDs = Set(wires.lazy.filter { terminals.contains($0.first) }.map(\.id))
        return NetHighlight(wireIDs: wireIDs, terminals: terminals)
    }

    private(set) var illuminatedLEDs: Set<Int> = []
    private(set) var readings: [WorkbenchTerminal: LogicState] = [:]
    private(set) var isStable = true
    private(set) var powerMode: PowerMode = .automatic
    private(set) var powerStates: [Int: ChipPowerState] = [:]
    var hoveredTerminal: WorkbenchTerminal?

    func isTerminalConnected(_ terminal: WorkbenchTerminal) -> Bool {
        wires.contains { $0.first == terminal || $0.second == terminal }
            || netLabels.contains { $0.terminal == terminal }
    }

    func showsOpenPinMarker(_ terminal: WorkbenchTerminal, explicitNoConnect: Bool = false) -> Bool {
        !explicitNoConnect && !isTerminalConnected(terminal)
    }

    var componentAppearance: ComponentAppearance = .schematic
    private var chosenWireColours: [ComponentAppearance: WireColour] = [:]
    var newWireColour: WireColour {
        get { chosenWireColours[componentAppearance] ?? componentAppearance.defaultWireColour }
        set { chosenWireColours[componentAppearance] = newValue }
    }
    var wiringEnabled = true
    private(set) var wireStart: WireTarget?
    var selectedTerminal: WorkbenchTerminal? {
        if case .terminal(let terminal) = wireStart { return terminal }
        return nil
    }
    private(set) var selectedWireID: Int?
    private(set) var pendingBends: [CGPoint] = []
    private var engine = SimulationEngine()
    let scope = Oscilloscope()
    private(set) var scopeProbes: [Int: ScopeProbe] = [:]
    @ObservationIgnored private var netsByTerminal: [WorkbenchTerminal: Net] = [:]
    @ObservationIgnored private var scopeReaders: [Int: (Bool) -> ScopeValue] = [:]
    @ObservationIgnored private var scopeIdentities: [Int: ScopeSignalIdentity] = [:]
    @ObservationIgnored private var pulseReaders: [Int: () -> LogicState] = [:]
    private struct RunningClock {
        let source: WorkbenchClock
        let startedAt: Double
        let halfPeriod: Double
        private let exactSource: PeriodicClockSource?
        private(set) var event: PeriodicSourceEvent?
        private var edgesDelivered: UInt64 = 0

        init(source: WorkbenchClock, at time: Double, epoch: LogicalClockTime?, hertz: Double) {
            self.source = source
            startedAt = time
            halfPeriod = 0.5 / hertz
            if let epoch, let rate = try? PeriodicClockRate(workbenchHertz: hertz) {
                let exact = source.periodicClock
                if (try? exact.rearm(at: epoch, rate: rate, initialHigh: source.phase == .high)) != nil {
                    exactSource = exact
                    event = try? exact.pendingEvent()
                    return
                }
            }
            // Previously accepted archive values can exceed the exact rate or epoch bounds.
            // Keep their indexed Double schedule with single-source delivery.
            source.periodicClock.stop()
            exactSource = nil
        }

        var nextEdge: Double {
            if exactSource != nil { return event?.deadline.approximateSeconds ?? .infinity }
            return startedAt + (Double(edgesDelivered) + 1) * halfPeriod
        }

        func precedes(_ other: Self) -> Bool {
            if let event, let peer = other.event { return event.deadline < peer.deadline }
            // Among eligible events, compare mixed domains by their Double
            // coordinates. Exact events win a projected tie; legacy stays serial.
            if nextEdge != other.nextEdge { return nextEdge < other.nextEdge }
            return event != nil && other.event == nil
        }

        func retire() { exactSource?.stop() }

        mutating func advance() {
            if let exactSource, let event {
                precondition(exactSource.consume(event))
                self.event = try? exactSource.pendingEvent()
            } else {
                edgesDelivered += 1
            }
            source.advance()
        }
    }

    private let clockOrigin = DispatchTime.now().uptimeNanoseconds
    @ObservationIgnored private let timeSource: (() -> Double)?

    init(timeSource: (() -> Double)? = nil) {
        self.timeSource = timeSource
        let initialRevision = UUID()
        revision = initialRevision
        document = Document(url: nil, savedRevision: initialRevision)
    }
    @ObservationIgnored private var runningClocks: [RunningClock] = []
    private struct EncoderRotation {
        let encoder: RotaryEncoder
        var directions: ArraySlice<Bool>
        var transition = 0
        var deadline: Double
        let interval: Double
    }

    @ObservationIgnored private var encoderRotations: [EncoderRotation] = []
    private(set) var hasRunningClocks = false
    private(set) var clockIsBehind = false

    private var clockTime: Double {
        timeSource?() ?? (Double(DispatchTime.now().uptimeNanoseconds - clockOrigin) / 1_000_000_000)
    }
    private(set) var servicedTime = 0.0
    private enum FrontierTime {
        case exact(LogicalClockTime)
        case decimal(Double)
    }

    @ObservationIgnored private var frontierTime: FrontierTime = .exact(.zero)

    private var exactFrontier: LogicalClockTime? {
        switch frontierTime {
        case .exact(let time): time
        case .decimal(let time): LogicalClockTime(workbenchSeconds: time)
        }
    }
    private(set) var timingIssues: [Int: String] = [:]
    private var nextPartID = 1
    private var nextChipNumber = 1
    private var nextWireID = 1

    private(set) var textAnnotations: [WorkbenchTextAnnotation] = []
    private(set) var schematicMarks: [SchematicMark] = []
    private(set) var junctions: [Int: CGPoint] = [:]
    private(set) var positions: [Int: CGPoint] = [:]
    private(set) var rotations: [Int: Int] = [:]
    private(set) var clockFrequencies: [Int: ClockFrequency] = [:]
    private(set) var ledColours: [Int: LEDIndicatorSymbol.LampColour] = [:]

    // Undo can cross a document boundary. Keep each document's save point and
    // destination with its history so Undo cannot redirect a save to another file.
    @Observable
    fileprivate final class Document {
        var url: URL?
        var savedRevision: UUID

        init(url: URL?, savedRevision: UUID) {
            self.url = url
            self.savedRevision = savedRevision
        }
    }

    @ObservationIgnored private var pendingPlacementID: Int?
    private var revision: UUID
    private var document: Document
    var circuitRevision: UUID { revision }
    var documentURL: URL? { document.url }
    var isDirty: Bool { revision != document.savedRevision }
    var documentFilename: String { documentURL?.lastPathComponent ?? "Untitled" }
    var hasCircuit: Bool {
        !parts.isEmpty || !wires.isEmpty || !junctions.isEmpty || !schematicMarks.isEmpty || !textAnnotations.isEmpty
    }

    private func startDocument(at url: URL? = nil, clean: Bool) {
        clearNetHighlight()
        selectCircuitFinding(nil)
        document = Document(url: url, savedRevision: clean ? revision : UUID())
    }

    func save(to url: URL) throws {
        let data = try WorkbenchArchive(bench: self).encoded()
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        try data.write(to: url, options: .atomic)
        pendingPlacementID = nil
        document.url = url
        document.savedRevision = revision
    }

    private struct Edit {
        let revision: UUID
        let document: Document
        let switches: [(WorkbenchSwitch, Bool)]
        let parts: [WorkbenchPart]
        let powerMode: PowerMode
        let componentAppearance: ComponentAppearance
        let wires: [WorkbenchWire]
        let netLabels: [WorkbenchNetLabel]
        let junctions: [Int: CGPoint]
        let schematicMarks: [SchematicMark]
        let textAnnotations: [WorkbenchTextAnnotation]
        let positions: [Int: CGPoint]
        let rotations: [Int: Int]
        let clockFrequencies: [Int: ClockFrequency]
        let ledColours: [Int: LEDIndicatorSymbol.LampColour]
        let resistances: [(Resistor, Double, ResistanceUnit)]
        let capacitances: [(Capacitor, Double)]
        let encoderIntervals: [(RotaryEncoder, Double)]
        let scopeProbes: [Int: ScopeProbe]
        let nextPartID: Int
        let nextChipNumber: Int
        let nextWireID: Int
    }

    private struct HistoryEntry {
        let edit: Edit
        let presentationOnly: Bool
    }

    private var undoHistory: [HistoryEntry] = []
    private var redoHistory: [HistoryEntry] = []
    var canUndo: Bool { !undoHistory.isEmpty }
    var canRedo: Bool { !redoHistory.isEmpty }

    private var currentEdit: Edit {
        Edit(revision: revision, document: document,
             switches: parts.compactMap { part in
                 guard let source = part.component as? WorkbenchSwitch else { return nil }
                 return (source, source.isOn)
             },
             parts: parts, powerMode: powerMode, componentAppearance: componentAppearance, wires: wires, netLabels: netLabels, junctions: junctions, schematicMarks: schematicMarks, textAnnotations: textAnnotations,
             positions: positions, rotations: rotations,
             clockFrequencies: clockFrequencies, ledColours: ledColours,
             resistances: parts.compactMap { part in
                 guard let resistor = part.component as? Resistor else { return nil }
                 return (resistor, resistor.value, resistor.unit)
             },
             capacitances: parts.compactMap { part in
                 guard let capacitor = part.component as? Capacitor else { return nil }
                 return (capacitor, capacitor.value)
             },
             encoderIntervals: parts.compactMap { part in
                 guard let encoder = part.component as? RotaryEncoder else { return nil }
                 return (encoder, encoder.transitionInterval)
             },
             scopeProbes: scopeProbes, nextPartID: nextPartID, nextChipNumber: nextChipNumber, nextWireID: nextWireID)
    }

    @discardableResult
    private func recordEdit(presentationOnly: Bool = false, completingWire: Bool = false) -> Bool {
        guard presentationOnly || prepareSimulationEdit() else { return false }
        if !presentationOnly, !completingWire, case .segment = wireStart { cancelWire() }
        pendingPlacementID = nil
        undoHistory.append(HistoryEntry(edit: currentEdit, presentationOnly: presentationOnly))
        if undoHistory.count > 100 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        revision = UUID()
        return true
    }

    func undo() {
        guard let entry = undoHistory.last, entry.presentationOnly || prepareSimulationEdit() else { return }
        undoHistory.removeLast()
        redoHistory.append(HistoryEntry(edit: currentEdit, presentationOnly: entry.presentationOnly))
        restoreHistory(entry)
    }

    func redo() {
        guard let entry = redoHistory.last, entry.presentationOnly || prepareSimulationEdit() else { return }
        redoHistory.removeLast()
        undoHistory.append(HistoryEntry(edit: currentEdit, presentationOnly: entry.presentationOnly))
        restoreHistory(entry)
    }

    private func restoreHistory(_ entry: HistoryEntry) {
        if entry.presentationOnly {
            // Preserve live simulation and scope acquisition for cosmetic edits.
            revision = entry.edit.revision
            document = entry.edit.document
            let pinLayoutChanged = componentAppearance != entry.edit.componentAppearance
                || (componentAppearance == .physicalDIP && zip(parts, entry.edit.parts).contains {
                    $0.ledPhysicalAppearance != $1.ledPhysicalAppearance
                })
            if pinLayoutChanged, case .segment = wireStart { cancelWire() }
            parts = entry.edit.parts
            componentAppearance = entry.edit.componentAppearance
            wires = entry.edit.wires
            textAnnotations = entry.edit.textAnnotations
        } else {
            restore(entry.edit)
        }
    }

    private func restore(_ edit: Edit, establishingCounterInputs: Bool = false) {
        pendingPlacementID = nil
        revision = edit.revision
        document = edit.document
        for (source, isOn) in edit.switches where source.isOn != isOn { source.toggle() }
        removeClocks { source in !edit.parts.contains { $0.component === source } }
        cancelWire()
        selectedWireID = nil
        powerMode = edit.powerMode
        componentAppearance = edit.componentAppearance
        scope.clear()
        scopeProbes = edit.scopeProbes
        parts = edit.parts
        wires = edit.wires
        netLabels = edit.netLabels
        junctions = edit.junctions
        schematicMarks = edit.schematicMarks
        textAnnotations = edit.textAnnotations
        positions = edit.positions
        rotations = edit.rotations
        clockFrequencies = edit.clockFrequencies
        ledColours = edit.ledColours
        for (resistor, value, unit) in edit.resistances {
            resistor.setResistance(value, unit: unit)
        }
        for (capacitor, value) in edit.capacitances { capacitor.setCapacitance(value) }
        for (encoder, interval) in edit.encoderIntervals { encoder.transitionInterval = interval }
        nextPartID = edit.nextPartID
        nextChipNumber = edit.nextChipNumber
        nextWireID = edit.nextWireID
        rebuildNets(establishingCounterInputs: establishingCounterInputs)
    }

    @discardableResult
    func addTextAnnotation(_ content: WorkbenchTextAnnotation.Content, at position: CGPoint) -> UUID? {
        guard content.isValid, WorkbenchTextAnnotation.supportsPosition(position) else { return nil }
        let annotation = WorkbenchTextAnnotation(id: UUID(), position: position, content: content)
        recordEdit(presentationOnly: true)
        textAnnotations.append(annotation)
        return annotation.id
    }

    func editTextAnnotation(_ id: UUID, content: WorkbenchTextAnnotation.Content) {
        guard let index = textAnnotations.firstIndex(where: { $0.id == id }),
              content.isValid, textAnnotations[index].content != content else { return }
        recordEdit(presentationOnly: true)
        textAnnotations[index].content = content
    }

    func moveTextAnnotation(_ id: UUID, to position: CGPoint) {
        guard let index = textAnnotations.firstIndex(where: { $0.id == id }),
              WorkbenchTextAnnotation.supportsPosition(position), textAnnotations[index].position != position else { return }
        recordEdit(presentationOnly: true)
        textAnnotations[index].position = position
    }

    @discardableResult
    func duplicateTextAnnotation(_ id: UUID) -> UUID? {
        guard let annotation = textAnnotations.first(where: { $0.id == id }) else { return nil }
        let position = annotation.position
        let offset = CGPoint(x: position.x + (position.x > 9_999_980 ? -20 : 20),
                             y: position.y + (position.y > 9_999_980 ? -20 : 20))
        return addTextAnnotation(annotation.content, at: offset)
    }

    func deleteTextAnnotation(_ id: UUID) {
        guard let index = textAnnotations.firstIndex(where: { $0.id == id }) else { return }
        recordEdit(presentationOnly: true)
        textAnnotations.remove(at: index)
    }

    func setComponentAppearance(_ appearance: ComponentAppearance) {
        guard appearance != componentAppearance else { return }
        recordEdit(presentationOnly: true)
        if case .segment = wireStart { cancelWire() }
        componentAppearance = appearance
    }

    func setLEDPhysicalAppearance(_ appearance: LEDPhysicalAppearance, for id: Int) {
        guard let index = parts.firstIndex(where: { $0.id == id && $0.component is LED3mm }),
              parts[index].ledPhysicalAppearance != appearance else { return }
        recordEdit(presentationOnly: true)
        if componentAppearance == .physicalDIP, case .segment = wireStart { cancelWire() }
        parts[index].ledPhysicalAppearance = appearance
    }

    func setComponentLabelVisibility(_ visibility: ComponentLabelVisibility, for id: Int) {
        guard let index = parts.firstIndex(where: {
            $0.id == id && ($0.componentLetteringValue != nil || $0.component is CXO_DIP8)
        }),
              parts[index].labelVisibility != visibility else { return }
        recordEdit(presentationOnly: true)
        parts[index].labelVisibility = visibility
    }

    func setPowerMode(_ mode: PowerMode) {
        guard mode != powerMode else { return }
        guard recordEdit() else { return }
        powerMode = mode
        engine.automaticallyPowerChips = mode == .automatic
        settle()
    }

    func placeNewPart(_ id: Int, at position: CGPoint) {
        guard parts.contains(where: { $0.id == id }), positions[id] != position else { return }
        // Initial placement belongs to the insertion's undo operation.
        guard pendingPlacementID == id || recordEdit() else { return }
        pendingPlacementID = nil
        positions[id] = position
    }

    func movePart(_ id: Int, from origin: CGPoint, to position: CGPoint) {
        guard parts.contains(where: { $0.id == id }), (positions[id] ?? origin) != position else { return }
        guard recordEdit() else { return }
        positions[id] = position
    }

    fileprivate enum PlacementTarget: Equatable {
        case terminal(WorkbenchTerminal)
        case junction(WorkbenchTerminal)
        case segment(WireSplit)
    }

    enum WireTarget: Equatable {
        case terminal(WorkbenchTerminal)
        case segment(WireSplit)
    }

    struct WireSplit: Equatable {
        let id: Int
        let point: CGPoint
        let before: [CGPoint]
        let after: [CGPoint]
        let fraction: Double
    }

    fileprivate struct PlacementContact {
        let source: WorkbenchTerminal
        let target: PlacementTarget
        let point: CGPoint
        let offset: CGPoint
    }

    struct PlacementSnap {
        fileprivate let contacts: [PlacementContact]
        fileprivate let delta: CGPoint

        var targets: [CGPoint] { contacts.map(\.point) }
    }

    struct Movement {
        let parts: Set<Int>
        let junctions: Set<Int>
        let gridDelta: CGPoint
        var snap: PlacementSnap? = nil

        var delta: CGPoint { snap?.delta ?? gridDelta }

        init(parts: Set<Int>, junctions: Set<Int>, delta: CGPoint) {
            self.parts = parts
            self.junctions = junctions
            gridDelta = delta
        }

        func includes(_ terminal: WorkbenchTerminal) -> Bool {
            terminal.isJunction ? junctions.contains(terminal.pinNumber) : parts.contains(terminal.partID)
        }

        func translate(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x + delta.x, y: point.y + delta.y)
        }

        func wire(_ wire: WorkbenchWire) -> WorkbenchWire {
            guard includes(wire.first) && includes(wire.second) else { return wire }
            return WorkbenchWire(id: wire.id, first: wire.first, second: wire.second,
                                 bends: wire.bends.map(translate), netName: wire.netName, sourceRoute: wire.sourceRoute, colour: wire.colour)
        }
    }

    func movement(of ids: Set<Int>, by translation: CGSize) -> Movement {
        let movingJunctions = junctionGroups().reduce(into: Set<Int>()) { moving, group in
            let attached = group.endpoints.filter { !$0.isJunction }
            let selected = Set(attached.filter { ids.contains($0.partID) })
            if !selected.isEmpty && selected.count == attached.count {
                moving.formUnion(group.junctions)
            } else {
                for wire in internalWires(in: group, joining: selected) {
                    for endpoint in [wire.first, wire.second] where endpoint.isJunction {
                        moving.insert(endpoint.pinNumber)
                    }
                }
            }
        }
        return Movement(parts: ids, junctions: movingJunctions,
                        delta: WorkbenchWire.snap(CGPoint(x: translation.width, y: translation.height)))
    }

    func placementMovement(of ids: Set<Int>, by translation: CGSize, zoom: CGFloat,
                           snappingEnabled: Bool = true) -> Movement {
        var movement = movement(of: ids, by: translation)
        guard snappingEnabled, ids.count == 1, let id = ids.first,
              let part = parts.first(where: { $0.id == id }),
              part.component is Resistor || part.component is Capacitor
                || part.component is Diode1N4148 || part.component is LED3mm
                || part.component is Transistor || part.component is TwoN7000 else { return movement }

        let occupied = Set(wires.flatMap { [$0.first, $0.second] })
        let sources = part.pins.keys.sorted().map { WorkbenchTerminal(partID: id, pinNumber: $0) }
        guard sources.contains(where: { !occupied.contains($0) }) else { return movement }

        let origin = positions[id] ?? CGPoint(x: 20, y: 20)
        let gridOrigin = WorkbenchWire.snap(origin)
        let turns = rotations[id, default: 0]
        let layout = SchematicPartGeometry(part: part, turns: turns, appearance: componentAppearance)
        let tolerance = min(8 / zoom, WorkbenchWire.gridSpacing)
        let epsilon: CGFloat = 0.001
        func close(_ a: CGPoint, _ b: CGPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < epsilon }

        // All terminals are considered when checking for overlapping targets.
        var locations: [WorkbenchTerminal: CGPoint] = [:]
        var pinIdentities: [WorkbenchTerminal: ObjectIdentifier] = [:]
        let occupiedPins = Set(parts.flatMap { part in
            part.pins.compactMap { number, pin in
                occupied.contains(.init(partID: part.id, pinNumber: number)) ? ObjectIdentifier(pin) : nil
            }
        })
        var eligible: Set<WorkbenchTerminal> = []
        for other in parts where other.id != id {
            let position = positions[other.id] ?? CGPoint(x: 20, y: 20)
            let rotation = rotations[other.id, default: 0]
            let geometry = SchematicPartGeometry(part: other, turns: rotation, appearance: componentAppearance)
            for number in geometry.pins.keys {
                let terminal = WorkbenchTerminal(partID: other.id, pinNumber: number)
                locations[terminal] = geometry.location(of: number, at: position, turns: rotation,
                                                         imported: other.importedSymbol != nil)
                if let pin = other.pins[number] {
                    let identity = ObjectIdentifier(pin)
                    pinIdentities[terminal] = identity
                    if !occupiedPins.contains(identity), other.importedSymbol?.noConnectPins.contains(number) != true {
                        eligible.insert(terminal)
                    }
                }
            }
        }
        let incident = Dictionary(grouping: wires.flatMap { wire in
            [wire.first, wire.second].filter(\.isJunction).map { ($0, wire) }
        }, by: { $0.0 })
        let existingNets = Set(sources.compactMap { circuitNet(at: $0).map(ObjectIdentifier.init) })
        for (junction, point) in junctions where !movement.junctions.contains(junction) {
            let terminal = WorkbenchTerminal.junction(junction)
            locations[terminal] = point
            // Archives represent loose ends as single-wire junctions.
            if let attached = incident[terminal], attached.count == 1, attached[0].1.sourceRoute != .alias,
               let net = circuitNet(at: terminal), !existingNets.contains(ObjectIdentifier(net)) {
                eligible.insert(terminal)
            }
        }

        let routes = wires.compactMap { wire -> (wire: WorkbenchWire, points: [CGPoint])? in
            guard !movement.includes(wire.first), !movement.includes(wire.second),
                  let start = locations[wire.first], let end = locations[wire.second],
                  wire.isDrawn(from: start, to: end) else { return nil }
            return (wire, wire.route(from: start, to: end))
        }

        func alignedOffset(from pin: CGPoint, to target: CGPoint, near proposed: CGPoint) -> CGPoint? {
            let offset = CGPoint(x: target.x - pin.x, y: target.y - pin.y)
            guard hypot(target.x - proposed.x, target.y - proposed.y) <= tolerance,
                  close(offset, WorkbenchWire.snap(offset)) else { return nil }
            return offset
        }

        func sourcePoints(_ source: WorkbenchTerminal) -> (pin: CGPoint, proposed: CGPoint)? {
            guard !occupied.contains(source),
                  let pin = layout.location(of: source.pinNumber, at: origin, turns: turns,
                                            imported: part.importedSymbol != nil) else { return nil }
            return (pin, CGPoint(x: pin.x + translation.width, y: pin.y + translation.height))
        }

        func matches(for source: WorkbenchTerminal) -> [PlacementContact] {
            guard let (pin, proposed) = sourcePoints(source) else { return [] }
            return eligible.compactMap { target in
                guard let point = locations[target],
                      let offset = alignedOffset(from: pin, to: point, near: proposed) else { return nil }
                return PlacementContact(source: source, target: .terminal(target), point: point, offset: offset)
            }
        }

        func net(for target: PlacementTarget) -> Net? {
            switch target {
            case .terminal(let terminal), .junction(let terminal): return circuitNet(at: terminal)
            case .segment(let split):
                return routes.first { $0.wire.id == split.id }.flatMap { circuitNet(at: $0.wire.first) }
            }
        }

        func clear(_ contact: PlacementContact, checkingRoutes: Bool = true) -> Bool {
            let terminal: WorkbenchTerminal?
            switch contact.target {
            case .terminal(let value), .junction(let value): terminal = value
            case .segment: terminal = nil
            }
            guard !locations.contains(where: { $0.key != terminal && close($0.value, contact.point) }) else { return false }
            guard checkingRoutes else { return true }
            let targetNet = net(for: contact.target)
            return !routes.contains { route in
                circuitNet(at: route.wire.first) !== targetNet &&
                    zip(route.points, route.points.dropFirst()).contains { a, b in
                        Self.routeSegment(a, b, contains: contact.point)
                    }
            }
        }

        let terminalMatches = sources.map(matches)
        var pairs: [[PlacementContact]] = []
        // Restoration by pairs is limited to two-pin components. BJTs
        // use their physical pin numbers and can make one contact per drop.
        if terminalMatches.count == 2, !(part.component is Transistor) {
            for a in terminalMatches[0] where clear(a, checkingRoutes: false) {
                for b in terminalMatches[1] where a.target != b.target && close(a.offset, b.offset)
                    && clear(b, checkingRoutes: false) {
                    if let aNet = net(for: a.target), aNet === net(for: b.target) { continue }
                    if case .terminal(let aPin) = a.target, case .terminal(let bPin) = b.target,
                       let pin = pinIdentities[aPin], pin == pinIdentities[bPin] { continue }
                    pairs.append([a, b])
                }
            }
        }

        func branchMatches(for source: WorkbenchTerminal) -> [PlacementContact] {
            guard let (pin, proposed) = sourcePoints(source) else { return [] }
            var matches: [PlacementContact] = []
            for (terminal, point) in locations where terminal.isJunction && !eligible.contains(terminal) {
                guard let attached = incident[terminal], attached.count > 1,
                      let targetNet = circuitNet(at: terminal), !existingNets.contains(ObjectIdentifier(targetNet)),
                      let offset = alignedOffset(from: pin, to: point, near: proposed) else { continue }
                matches.append(.init(source: source, target: .junction(terminal), point: point, offset: offset))
            }
            for (wire, points) in routes {
                guard let targetNet = circuitNet(at: wire.first), !existingNets.contains(ObjectIdentifier(targetNet)) else { continue }
                for split in Self.wireSplits(wire.id, points: points, near: proposed, tolerance: tolerance) {
                    guard !locations.values.contains(where: { close($0, split.point) }),
                          let offset = alignedOffset(from: pin, to: split.point, near: proposed) else { continue }
                    matches.append(.init(source: source, target: .segment(split), point: split.point, offset: offset))
                }
            }
            return matches
        }

        let contacts: [PlacementContact]
        if pairs.count == 1 {
            contacts = pairs[0]
        } else {
            // Keep legacy matches discrete. Adjacent points along one net are
            // alternatives for the same gesture, so use its nearest branch point.
            let legacy = terminalMatches.flatMap { $0 }
            let branches = sources.flatMap(branchMatches)
            let all = legacy + branches
            guard pairs.isEmpty, let firstMatch = all.first else { return movement }
            let targetNet = net(for: firstMatch.target)
            guard all.allSatisfy({ net(for: $0.target) === targetNet }),
                  all.allSatisfy({ $0.source == firstMatch.source }), legacy.count <= 1 else { return movement }
            if let contact = legacy.first {
                guard clear(contact) else { return movement }
                contacts = [contact]
            } else {
                let distance: (PlacementContact) -> CGFloat = {
                    hypot($0.offset.x - translation.width, $0.offset.y - translation.height)
                }
                let nearest = all.map(distance).min()!
                let winners = all.filter { abs(distance($0) - nearest) < epsilon }
                guard winners.count == 1, let winner = winners.first, clear(winner) else { return movement }
                contacts = [winner]
            }
        }
        let offset = WorkbenchWire.snap(contacts[0].offset)
        movement.snap = PlacementSnap(contacts: contacts, delta: CGPoint(x: gridOrigin.x + offset.x - origin.x,
                                                                          y: gridOrigin.y + offset.y - origin.y))
        return movement
    }

    private static func routeSegment(_ a: CGPoint, _ b: CGPoint, contains point: CGPoint) -> Bool {
        (a.x == b.x && abs(point.x - a.x) < 0.001 && (min(a.y, b.y)...max(a.y, b.y)).contains(point.y))
            || (a.y == b.y && abs(point.y - a.y) < 0.001 && (min(a.x, b.x)...max(a.x, b.x)).contains(point.x))
    }

    private static func wireSplits(_ id: Int, points: [CGPoint], near proposed: CGPoint,
                                   tolerance: CGFloat, gridOnly: Bool = false) -> [WireSplit] {
        let legs = Array(zip(points, points.dropFirst()))
        let lengths = legs.map { hypot($0.1.x - $0.0.x, $0.1.y - $0.0.y) }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return [] }
        let grid = WorkbenchWire.gridSpacing
        var travelled: CGFloat = 0
        var splits: [WireSplit] = []
        for (index, leg) in legs.enumerated() {
            let (a, b) = leg
            let start = travelled
            travelled += lengths[index]
            guard a != b else { continue }
            let horizontal = a.y == b.y
            let fixed = horizontal ? a.y : a.x
            let moving = horizontal ? proposed.x : proposed.y
            guard abs(fixed - (horizontal ? proposed.y : proposed.x)) <= tolerance,
                  !gridOnly || fixed == (fixed / grid).rounded() * grid else { continue }
            let along = gridOnly ? max(tolerance, grid / 2) : tolerance
            let u = horizontal ? a.x : a.y, v = horizontal ? b.x : b.y
            let lower = ceil(max(min(u, v), moving - along) / grid) * grid
            let upper = floor(min(max(u, v), moving + along) / grid) * grid
            guard lower <= upper else { continue }
            for coordinate in stride(from: lower, through: upper, by: grid) {
                let point = horizontal ? CGPoint(x: coordinate, y: fixed) : CGPoint(x: fixed, y: coordinate)
                let fraction = (start + abs(coordinate - u)) / total
                guard fraction > 0, fraction < 1,
                      !splits.contains(where: { $0.fraction == fraction }) else { continue }
                var before = Array(points.dropFirst().prefix(index))
                var after = Array(points.dropFirst(index + 1).dropLast())
                if before.last == point { before.removeLast() }
                if after.first == point { after.removeFirst() }
                splits.append(WireSplit(id: id, point: point, before: before, after: after, fraction: fraction))
            }
        }
        return splits
    }

    func finishPlacement(of ids: Set<Int>, by translation: CGSize, zoom: CGFloat, snappingEnabled: Bool = true) {
        let movement = placementMovement(of: ids, by: translation, zoom: zoom, snappingEnabled: snappingEnabled)
        guard let snap = movement.snap else {
            moveParts(movement)
            return
        }
        guard recordEdit() else { return }
        applyMovement(movement)

        let looseEnds = Dictionary(uniqueKeysWithValues: snap.contacts.compactMap { contact in
            guard case .terminal(let terminal) = contact.target, terminal.isJunction else { return nil }
            return (terminal, contact.source)
        } as [(WorkbenchTerminal, WorkbenchTerminal)])
        if !looseEnds.isEmpty {
            wires = wires.map { wire in
                let first = looseEnds[wire.first] ?? wire.first, second = looseEnds[wire.second] ?? wire.second
                guard first != wire.first || second != wire.second else { return wire }
                return WorkbenchWire(id: wire.id, first: first, second: second, bends: wire.bends,
                                     netName: wire.netName, sourceRoute: wire.sourceRoute, colour: wire.colour)
            }
            for (channel, probe) in scopeProbes {
                if let terminal = probe.terminal, let pin = looseEnds[terminal] {
                    scopeProbes[channel] = .netPin(pin)
                }
            }
            for index in netLabels.indices {
                if let pin = looseEnds[netLabels[index].terminal] {
                    netLabels[index].terminal = pin
                }
            }
            for end in looseEnds.keys { junctions.removeValue(forKey: end.pinNumber) }
        }
        for contact in snap.contacts {
            let endpoint: WorkbenchTerminal
            switch contact.target {
            case .terminal(let terminal) where terminal.isJunction: continue
            case .terminal(let terminal), .junction(let terminal): endpoint = terminal
            case .segment(let split):
                guard let index = wires.firstIndex(where: { $0.id == split.id }) else { continue }
                endpoint = splitWire(at: index, split: split, route: .straight)
            }
            wires.append(WorkbenchWire(id: nextWireID, first: contact.source, second: endpoint,
                                       bends: [], sourceRoute: .pinAttachment, colour: newWireColour))
            nextWireID += 1
        }
        rebuildNets()
    }

    func moveParts(_ movement: Movement) {
        guard movement.delta != .zero, parts.contains(where: { movement.parts.contains($0.id) }) else { return }
        guard recordEdit() else { return }
        applyMovement(movement)
    }

    private func applyMovement(_ movement: Movement) {
        for part in parts where movement.parts.contains(part.id) {
            positions[part.id] = movement.translate(positions[part.id] ?? CGPoint(x: 20, y: 20))
        }
        for id in movement.junctions {
            if let point = junctions[id] { junctions[id] = movement.translate(point) }
        }
        wires = wires.map(movement.wire)
    }

    private struct JunctionGroup {
        var junctions: Set<Int> = []
        var endpoints: Set<WorkbenchTerminal> = []
        var wires: [WorkbenchWire] = []
    }

    private func junctionGroups() -> [JunctionGroup] {
        var incident: [Int: [WorkbenchWire]] = [:]
        for wire in wires {
            for endpoint in [wire.first, wire.second] where endpoint.isJunction {
                incident[endpoint.pinNumber, default: []].append(wire)
            }
        }
        var visited: Set<Int> = []
        var groups: [JunctionGroup] = []
        for id in incident.keys where visited.insert(id).inserted {
            var pending = [id]
            var group = JunctionGroup()
            var wireIDs: Set<Int> = []
            while let junction = pending.popLast() {
                group.junctions.insert(junction)
                for wire in incident[junction, default: []] where wireIDs.insert(wire.id).inserted {
                    group.wires.append(wire)
                    for endpoint in [wire.first, wire.second] {
                        group.endpoints.insert(endpoint)
                        if endpoint.isJunction && visited.insert(endpoint.pinNumber).inserted {
                            pending.append(endpoint.pinNumber)
                        }
                    }
                }
            }
            groups.append(group)
        }
        return groups
    }

    private func internalWires(in group: JunctionGroup, joining selected: Set<WorkbenchTerminal>) -> [WorkbenchWire] {
        guard selected.count >= 2 else { return [] }
        var internalWires = group.wires.filter { wire in
            [wire.first, wire.second].allSatisfy { $0.isJunction || selected.contains($0) }
        }
        // Drop dangling branches left after cutting external pins.
        while true {
            var degrees: [WorkbenchTerminal: Int] = [:]
            for wire in internalWires {
                degrees[wire.first, default: 0] += 1
                degrees[wire.second, default: 0] += 1
            }
            let leaves = Set(degrees.keys.filter { $0.isJunction && degrees[$0] == 1 })
            guard !leaves.isEmpty else { return internalWires }
            internalWires.removeAll { leaves.contains($0.first) || leaves.contains($0.second) }
        }
    }

    func copyParts(_ ids: Set<Int>) throws -> WorkbenchArchive {
        var internalWireIDs: Set<Int> = []
        for group in junctionGroups() {
            let attached = group.endpoints.filter { !$0.isJunction }
            let selected = attached.filter { ids.contains($0.partID) }
            guard !selected.isEmpty else { continue }
            // Only trim junction branches when cutting connections at the selection boundary.
            let routes = selected == attached ? group.wires : internalWires(in: group, joining: selected)
            internalWireIDs.formUnion(routes.map(\.id))
        }
        let copiedWires = wires.filter {
            internalWireIDs.contains($0.id)
                || (!$0.first.isJunction && !$0.second.isJunction
                    && ids.contains($0.first.partID) && ids.contains($0.second.partID))
        }
        let usedJunctions = Set(copiedWires.flatMap { [$0.first, $0.second] }
            .filter(\.isJunction).map(\.pinNumber))
        return try WorkbenchArchive(bench: self, partIDs: ids, wires: copiedWires,
                                    junctions: junctions.filter { usedJunctions.contains($0.key) })
    }

    private var reservedDesignations: Set<String> {
        var reserved: Set<String> = []
        for part in parts {
            guard let base = part.referenceBase?.uppercased() else { continue }
            reserved.insert(base)
            let prefix = part.referencePrefix
            let digits = base.dropFirst(prefix.count).prefix(while: \.isNumber)
            if let number = Int(digits) { reserved.insert(prefix + String(number)) }
        }
        return reserved
    }

    func reference(for placement: ChipUnitPlacement) -> String {
        if let base = parts.first(where: { $0.unitPlacement?.packageID == placement.packageID })?.referenceBase {
            return base + placement.unit.letter
        }
        let preferred = "U\(placement.packageID)"
        var reserved = reservedDesignations
        let base = reserved.contains(preferred) ? Self.nextDesignation(prefix: "U", reserved: &reserved) : preferred
        return base + placement.unit.letter
    }

    private static func nextDesignation(prefix: String, reserved: inout Set<String>) -> String {
        var number = 1
        while !reserved.insert(prefix + String(number)).inserted { number += 1 }
        return prefix + String(number)
    }

    @discardableResult
    func pasteParts(_ archive: WorkbenchArchive, by translation: CGSize, singlePartRotation: Int? = nil) throws -> Set<Int> {
        let copied = try archive.makeCircuit()
        guard !copied.parts.isEmpty else { return [] }
        let movement = Movement(parts: [], junctions: [],
                                delta: WorkbenchWire.snap(CGPoint(x: translation.width, y: translation.height)))
        var reserved = reservedDesignations
        var packages: [Int: (id: Int, reference: String)] = [:]
        var partIDs: [Int: Int] = [:]
        var junctionIDs: [Int: Int] = [:]
        guard recordEdit() else { return [] }
        cancelWire()
        selectedWireID = nil

        for part in copied.parts {
            let placement: ChipUnitPlacement?
            let designation: String
            if let unit = part.unitPlacement {
                let package: (id: Int, reference: String)
                if let existing = packages[unit.packageID] {
                    package = existing
                } else {
                    package = (nextChipNumber, Self.nextDesignation(prefix: part.referencePrefix, reserved: &reserved))
                    packages[unit.packageID] = package
                    nextChipNumber += 1
                }
                placement = ChipUnitPlacement(kind: unit.kind, packageID: package.id, unit: unit.unit)
                designation = package.reference
            } else {
                placement = nil
                designation = Self.nextDesignation(prefix: part.referencePrefix, reserved: &reserved)
            }
            let id = nextPartID
            nextPartID += 1
            partIDs[part.id] = id
            parts.append(WorkbenchPart(id: id, name: part.name, component: part.component, unitPlacement: placement,
                                       chipNumber: nil, importedSymbol: part.importedSymbol, designation: designation,
                                       ledPhysicalAppearance: part.ledPhysicalAppearance,
                                       labelVisibility: part.labelVisibility))
            positions[id] = movement.translate(copied.positions[part.id] ?? CGPoint(x: 20, y: 20))
            rotations[id] = copied.parts.count == 1 ? singlePartRotation ?? copied.rotations[part.id]
                : copied.rotations[part.id]
            clockFrequencies[id] = copied.frequencies[part.id]
            ledColours[id] = copied.colours[part.id]
        }
        for (oldID, point) in archive.junctions.sorted(by: { $0.key < $1.key }) {
            junctionIDs[oldID] = nextWireID
            junctions[nextWireID] = movement.translate(point)
            nextWireID += 1
        }
        func remap(_ endpoint: WorkbenchTerminal) -> WorkbenchTerminal? {
            if endpoint.isJunction { return junctionIDs[endpoint.pinNumber].map(WorkbenchTerminal.junction) }
            return partIDs[endpoint.partID].map { WorkbenchTerminal(partID: $0, pinNumber: endpoint.pinNumber) }
        }
        for label in archive.netLabels ?? [] {
            guard let terminal = remap(label.terminal) else { continue }
            netLabels.append(WorkbenchNetLabel(id: UUID(), name: label.name, terminal: terminal))
        }
        for wire in copied.wires {
            guard let first = remap(wire.first), let second = remap(wire.second) else { continue }
            wires.append(WorkbenchWire(id: nextWireID, first: first, second: second,
                                       bends: wire.bends.map(movement.translate), netName: wire.netName,
                                       sourceRoute: wire.sourceRoute, colour: wire.colour))
            nextWireID += 1
        }
        rebuildNets()
        return Set(partIDs.values)
    }

    func rotatePart(_ id: Int, by steps: Int) {
        guard parts.contains(where: { $0.id == id }), steps % 4 != 0 else { return }
        guard recordEdit() else { return }
        rotations[id] = (rotations[id, default: 0] + steps % 4 + 4) % 4
    }

    func clockFrequency(for id: Int, source: WorkbenchClock) -> ClockFrequency {
        clockFrequencies[id] ?? source.defaultFrequency
    }

    func setClockFrequency(_ frequency: ClockFrequency, for id: Int) {
        guard let source = parts.first(where: { $0.id == id })?.component as? WorkbenchClock,
              source.accepts(frequency),
              clockFrequency(for: id, source: source) != frequency else { return }
        guard recordEdit() else { return }
        clockFrequencies[id] = frequency
        if source is CXO_DIP8 {
            synchronizeOscillators(oscillatorParts)
            updateClockStatus()
        }
    }

    func setLEDColour(_ colour: LEDIndicatorSymbol.LampColour, for id: Int) {
        guard parts.contains(where: { $0.id == id && $0.component is WorkbenchLED }),
              colour != ledColours[id, default: .green] else { return }
        guard recordEdit() else { return }
        ledColours[id] = colour
    }

    func setResistance(_ value: Double, unit: ResistanceUnit, for resistor: Resistor) {
        let ohms = value * unit.multiplier
        guard ohms.isFinite, ohms > 0, parts.contains(where: { $0.component === resistor }),
              value != resistor.value || unit != resistor.unit else { return }
        guard recordEdit() else { return }
        resistor.setResistance(value, unit: unit)
        settle()
    }

    func setCapacitance(_ value: Double, for capacitor: Capacitor) {
        guard parts.contains(where: { $0.component === capacitor }),
              Capacitor.isValid(value, kind: capacitor.kind), value != capacitor.value else { return }
        guard recordEdit() else { return }
        capacitor.setCapacitance(value)
        settle()
    }

    private func hasConnections(to partID: Int) -> Bool {
        wires.contains { $0.first.partID == partID || $0.second.partID == partID }
            || netLabels.contains { $0.terminal.partID == partID }
    }

    func canSetSwitchDesignation(_ designation: SwitchDesignation, for id: Int) -> Bool {
        guard let part = parts.first(where: { $0.id == id }),
              let contact = part.component as? MechanicalSwitch else { return false }
        return contact.designation == designation || (part.importedSymbol == nil &&
            !hasConnections(to: id))
    }

    func setSwitchDesignation(_ designation: SwitchDesignation, for id: Int) {
        guard let index = parts.firstIndex(where: { $0.id == id }),
              let contact = parts[index].component as? MechanicalSwitch,
              contact.designation != designation, canSetSwitchDesignation(designation, for: id) else { return }
        let part = parts[index]
        guard recordEdit() else { return }
        parts[index] = WorkbenchPart(id: id, name: part.name, component: MechanicalSwitch(designation),
                                     unitPlacement: part.unitPlacement, chipNumber: part.chipNumber,
                                     importedReference: part.importedReference, designation: part.designation)
        cancelWire()
        rebuildNets()
    }

    func setPressed(_ pressed: Bool, for contact: any MomentaryMechanicalContact) {
        if let mechanical = contact as? MechanicalSwitch, mechanical.designation != .pushButton { return }
        guard contact.isPressed != pressed,
              parts.contains(where: { $0.component === contact }) else { return }
        guard prepareSimulationEdit() else { return }
        contact.setPressed(pressed)
        settle()
    }

    @discardableResult
    func releasePressedSwitches() -> Bool {
        let pressed = parts.compactMap { $0.component as? any MomentaryMechanicalContact }.filter(\.isPressed)
        guard !pressed.isEmpty, prepareSimulationEdit() else { return false }
        for contact in pressed { contact.setPressed(false) }
        settle()
        return true
    }

    func rotateEncoder(_ encoder: RotaryEncoder, by detents: Int) {
        guard detents != 0, parts.contains(where: { $0.component === encoder }) else { return }
        if !hasRunningClocks { _ = prepareSimulationEdit() }
        guard let count = Int(exactly: detents.magnitude) else { return }
        let directions = repeatElement(detents > 0, count: count)
        if let index = encoderRotations.firstIndex(where: { $0.encoder === encoder }) {
            encoderRotations[index].directions.append(contentsOf: directions)
        } else {
            encoderRotations.append(EncoderRotation(encoder: encoder, directions: ArraySlice(directions),
                                                    deadline: servicedTime + encoder.transitionInterval,
                                                    interval: encoder.transitionInterval))
        }
        updateClockStatus()
    }

    func canSetEncoderInterval(_ encoder: RotaryEncoder) -> Bool {
        !encoderRotations.contains { $0.encoder === encoder }
    }

    func setEncoderInterval(_ seconds: Double, for encoder: RotaryEncoder) {
        guard RotaryEncoder.intervalRange.contains(seconds), seconds != encoder.transitionInterval,
              canSetEncoderInterval(encoder), parts.contains(where: { $0.component === encoder }),
              recordEdit() else { return }
        encoder.transitionInterval = seconds
    }

    func toggleContact(_ contact: MechanicalSwitch) {
        guard contact.designation == .spdt, parts.contains(where: { $0.component === contact }) else { return }
        guard recordEdit() else { return }
        contact.toggle()
        settle()
    }

    func canSetTransistorDesignation(_ designation: TransistorDesignation, for id: Int) -> Bool {
        guard let part = parts.first(where: { $0.id == id }),
              let transistor = part.component as? Transistor else { return false }
        if designation.definition.preservesConnections(of: transistor.definition) { return true }
        // Imported graphics use the original symbol's pin offsets.
        return part.importedSymbol == nil && !hasConnections(to: id)
    }

    func setTransistorDesignation(_ designation: TransistorDesignation, for id: Int) {
        guard let index = parts.firstIndex(where: { $0.id == id }),
              let transistor = parts[index].component as? Transistor,
              transistor.designation != designation,
              canSetTransistorDesignation(designation, for: id) else { return }
        let part = parts[index]
        guard recordEdit() else { return }
        parts[index] = WorkbenchPart(id: id, name: part.name, component: Transistor(designation),
                                     unitPlacement: part.unitPlacement, chipNumber: part.chipNumber,
                                     importedReference: part.importedReference, importedSymbol: part.importedSymbol,
                                     designation: part.designation)
        cancelWire()
        rebuildNets()
    }

    func packages(for kind: MultiUnitChip) -> [Int] {
        Set(parts.compactMap { part in
            part.unitPlacement?.kind == kind ? part.unitPlacement?.packageID : nil
        }).sorted()
    }

    func availableUnits(in packageID: Int, kind: MultiUnitChip) -> [ChipUnit] {
        let placed = parts.compactMap { part in
            part.unitPlacement?.packageID == packageID ? part.unitPlacement?.unit : nil
        }
        return kind.allUnits.filter { !placed.contains($0) }
    }

    func nextUnit(for kind: MultiUnitChip) -> ChipUnitPlacement? {
        for packageID in packages(for: kind) {
            if let unit = availableUnits(in: packageID, kind: kind).first(where: { $0.id != kind.powerUnit.id }) {
                return ChipUnitPlacement(kind: kind, packageID: packageID, unit: unit)
            }
        }
        return kind.units.first.map {
            ChipUnitPlacement(kind: kind, packageID: nextChipNumber, unit: $0)
        }
    }

    func addNextUnit(for kind: MultiUnitChip) {
        guard let placement = nextUnit(for: kind) else { return }
        let packageID = placement.packageID == nextChipNumber ? nil : placement.packageID
        addUnit(placement.unit, kind: kind, to: packageID)
    }

    func addUnit(_ unit: ChipUnit, kind: MultiUnitChip, to packageID: Int? = nil) {
        guard kind.allUnits.contains(unit) else { return }
        let component: any LogicComponent
        let reference: Int
        if let packageID {
            guard availableUnits(in: packageID, kind: kind).contains(unit),
                  let package = parts.first(where: {
                      $0.unitPlacement?.packageID == packageID && $0.unitPlacement?.kind == kind
                  }) else { return }
            component = package.component
            reference = packageID
        } else {
            component = kind.makeComponent()
            reference = nextChipNumber
        }
        guard recordEdit() else { return }
        if packageID == nil { nextChipNumber += 1 }
        insertPart(kind.partName, component: component,
            unitPlacement: ChipUnitPlacement(kind: kind, packageID: reference, unit: unit))
    }

    func add(_ name: String, component: any LogicComponent, unitPlacement: ChipUnitPlacement? = nil) {
        guard recordEdit() else { return }
        insertPart(name, component: component, unitPlacement: unitPlacement)
    }

    func addOscillator() {
        guard recordEdit() else { return }
        insertPart("CXO_DIP8", component: CXO_DIP8(), unitPlacement: nil,
                   initialFrequency: OscillatorFrequencyConfiguration.placementDefault)
    }

    private func insertPart(_ name: String, component: any LogicComponent, unitPlacement: ChipUnitPlacement?,
                            initialFrequency: ClockFrequency? = nil) {
        let chipNumber: Int?
        if (component is any PoweredChip && !(component is CXO_DIP8) && unitPlacement == nil) || component is SevenSegmentDisplay {
            chipNumber = nextChipNumber
            nextChipNumber += 1
        } else {
            chipNumber = nil
        }
        let package = unitPlacement.flatMap { placement in
            parts.first { $0.unitPlacement?.packageID == placement.packageID }
        }
        let candidate = WorkbenchPart(id: nextPartID, name: name, component: component,
                                      unitPlacement: unitPlacement, chipNumber: chipNumber)
        var reserved = reservedDesignations
        let designation: String?
        if component is CXO_DIP8 {
            designation = Self.nextDesignation(prefix: "X", reserved: &reserved)
        } else if let package {
            designation = package.designation
        } else if let preferred = candidate.referenceBase, reserved.contains(preferred.uppercased()) {
            designation = Self.nextDesignation(prefix: candidate.referencePrefix, reserved: &reserved)
        } else {
            designation = nil
        }
        pendingPlacementID = nextPartID
        if let initialFrequency { clockFrequencies[nextPartID] = initialFrequency }
        parts.append(WorkbenchPart(id: nextPartID, name: name, component: component,
                                   unitPlacement: unitPlacement, chipNumber: chipNumber,
                                   importedReference: package?.importedReference, designation: designation))
        nextPartID += 1
        engine.automaticallyPowerChips = powerMode == .automatic
        if !engine.components.contains(where: { $0 === component }) {
            engine.addComponent(component)
        }
        updateImplicitGatePower()
        settle()
    }

    func select(_ terminal: WorkbenchTerminal) {
        selectWireTarget(.terminal(terminal))
    }

    func joinWire(_ id: Int, at point: CGPoint, before: [CGPoint], after: [CGPoint], splitFraction: Double = 0.5) {
        guard wireStart != nil else { return }
        selectWireTarget(.segment(WireSplit(id: id, point: point, before: before, after: after,
                                            fraction: splitFraction)))
    }

    func selectWireTarget(_ target: WireTarget) {
        guard wiringEnabled, canUseWireTarget(target) else { return }
        selectedWireID = nil
        guard let source = wireStart else {
            wireStart = target
            return
        }
        guard source != target else { cancelWire(); return }
        guard canUseWireTarget(source) else { cancelWire(); return }
        if case .terminal(let first) = source, case .terminal(let second) = target,
           wires.contains(where: {
               ($0.first == first && $0.second == second) || ($0.first == second && $0.second == first)
           }) {
            cancelWire()
            return
        }
        let bends = pendingBends
        guard recordEdit(completingWire: true) else { return }

        let first: WorkbenchTerminal
        let second: WorkbenchTerminal
        if case .segment(let a) = source, case .segment(let b) = target, a.id == b.id {
            // Split the farther point first so the original wire ID still contains the nearer point.
            let (low, high) = a.fraction < b.fraction ? (a, b) : (b, a)
            let far = materialize(.segment(high))
            let between = high.before.dropFirst(low.before.count).drop(while: { $0 == low.point })
            let near = materialize(.segment(WireSplit(id: low.id, point: low.point, before: low.before,
                                                      after: Array(between), fraction: low.fraction / high.fraction)))
            (first, second) = a.fraction < b.fraction ? (near, far) : (far, near)
        } else {
            first = materialize(source)
            second = materialize(target)
        }
        appendCompletedWire(from: first, to: second, bends: bends)
    }

    func finishWire(atLooseEnd point: CGPoint) {
        guard wiringEnabled, let source = wireStart, canUseWireTarget(source),
              let start = wireStartLocation(source) else { return }
        let endpoint = WorkbenchWire.snap(point)
        var bends = pendingBends
        if bends.last == endpoint { bends.removeLast() }
        guard WorkbenchWire.gridRoute(from: start, through: bends + [endpoint]).count > 1,
              recordEdit(completingWire: true) else { return }

        let first = materialize(source)
        let second = WorkbenchTerminal.junction(nextWireID)
        junctions[second.pinNumber] = endpoint
        appendCompletedWire(from: first, to: second, bends: bends)
    }

    private func wireStartLocation(_ target: WireTarget) -> CGPoint? {
        switch target {
        case .segment(let split): return split.point
        case .terminal(let terminal):
            if terminal.isJunction { return junctions[terminal.pinNumber] }
            guard let part = parts.first(where: { $0.id == terminal.partID }) else { return nil }
            let turns = rotations[part.id, default: 0]
            let layout = SchematicPartGeometry(part: part, turns: turns, appearance: componentAppearance)
            return layout.location(of: terminal.pinNumber, at: positions[part.id] ?? CGPoint(x: 20, y: 20),
                                   turns: turns, imported: part.importedSymbol != nil)
        }
    }

    private func materialize(_ target: WireTarget) -> WorkbenchTerminal {
        switch target {
        case .terminal(let terminal): return terminal
        case .segment(let split):
            // The target was validated before recording the edit. A split retains the original wire ID.
            let index = wires.firstIndex { $0.id == split.id }!
            return splitWire(at: index, split: split, route: .straight)
        }
    }

    private func appendCompletedWire(from first: WorkbenchTerminal, to second: WorkbenchTerminal, bends: [CGPoint]) {
        wires.append(WorkbenchWire(id: nextWireID, first: first, second: second,
                                   bends: bends, colour: newWireColour))
        nextWireID += 1
        cancelWire()
        rebuildNets()
    }

    @discardableResult
    func placeNetLabel(_ name: String, at target: WireTarget, moving id: UUID? = nil) -> Bool {
        guard let name = WorkbenchNetLabel.normalizedName(name), canUseWireTarget(target) else { return false }
        let index = id.flatMap { id in netLabels.firstIndex { $0.id == id } }
        if id != nil && index == nil { return false }
        if let index, case .terminal(let terminal) = target,
           netLabels[index].terminal == terminal && netLabels[index].name == name { return true }
        guard recordEdit() else { return false }
        cancelWire()
        let terminal: WorkbenchTerminal
        switch target {
        case .terminal(let endpoint):
            terminal = endpoint
        case .segment(let split):
            let wireIndex = wires.firstIndex { $0.id == split.id }!
            terminal = splitWire(at: wireIndex, split: split, route: .straight)
        }
        if let index {
            netLabels[index].terminal = terminal
            netLabels[index].name = name
        } else {
            netLabels.append(WorkbenchNetLabel(id: UUID(), name: name, terminal: terminal))
        }
        rebuildNets()
        return true
    }

    @discardableResult
    func renameNetLabel(_ id: UUID, to name: String) -> Bool {
        guard let label = netLabels.first(where: { $0.id == id }) else { return false }
        return placeNetLabel(name, at: .terminal(label.terminal), moving: id)
    }

    func removeNetLabel(_ id: UUID) {
        guard let index = netLabels.firstIndex(where: { $0.id == id }), recordEdit() else { return }
        netLabels.remove(at: index)
        rebuildNets()
    }

    private func canUseWireTarget(_ target: WireTarget) -> Bool {
        switch target {
        case .terminal(let terminal):
            return terminal.isJunction ? junctions[terminal.pinNumber] != nil
                : parts.contains { $0.id == terminal.partID && $0.pins[terminal.pinNumber] != nil }
        case .segment(let split):
            return split.fraction > 0 && split.fraction < 1 && wires.contains { $0.id == split.id }
        }
    }

    static func wireTarget(near point: CGPoint, radius: CGFloat,
                           routes: [(wire: WorkbenchWire, points: [CGPoint])],
                           junctions: [Int: CGPoint]) -> WireTarget? {
        let junctionHits = junctions.filter { hypot($0.value.x - point.x, $0.value.y - point.y) <= radius }
        if !junctionHits.isEmpty {
            guard junctionHits.count == 1, let id = junctionHits.keys.first else { return nil }
            return .terminal(.junction(id))
        }

        let candidates = routes.flatMap { wire, points in
            wireSplits(wire.id, points: points, near: point, tolerance: radius, gridOnly: true)
        }
        func distance(_ split: WireSplit) -> CGFloat { hypot(split.point.x - point.x, split.point.y - point.y) }
        guard let nearest = candidates.min(by: {
            let first = distance($0), second = distance($1)
            if first != second { return first < second }
            if $0.point.x != $1.point.x { return $0.point.x < $1.point.x }
            return $0.point.y < $1.point.y
        }), !candidates.contains(where: {
            $0 != nearest && abs(distance($0) - distance(nearest)) < 0.001
                && ($0.id != nearest.id || $0.point == nearest.point)
        }), !routes.contains(where: { wire, points in
            wire.id != nearest.id && zip(points, points.dropFirst()).contains {
                routeSegment($0, $1, contains: nearest.point)
            }
        }) else { return nil }
        return .segment(nearest)
    }

    private func splitWire(at index: Int, split: WireSplit, route: WorkbenchWire.SourceRoute?) -> WorkbenchTerminal {
        let target = wires[index]
        let endpoint = WorkbenchTerminal.junction(nextWireID)
        junctions[endpoint.pinNumber] = split.point
        wires[index] = WorkbenchWire(id: target.id, first: target.first, second: endpoint, bends: split.before,
                                     netName: target.netName, sourceRoute: route, colour: target.colour)
        wires.append(WorkbenchWire(id: nextWireID, first: endpoint, second: target.second, bends: split.after,
                                   netName: target.netName, sourceRoute: route, colour: target.colour))
        for (channel, probe) in scopeProbes {
            guard case .wirePoint(let wireID, let fraction) = probe, wireID == target.id else { continue }
            if abs(fraction - split.fraction) < 1e-9 {
                scopeProbes[channel] = .netPin(endpoint)
            } else if fraction < split.fraction {
                scopeProbes[channel] = .wirePoint(id: target.id, fraction: fraction / split.fraction)
            } else {
                scopeProbes[channel] = .wirePoint(id: nextWireID,
                                                 fraction: (fraction - split.fraction) / (1 - split.fraction))
            }
        }
        nextWireID += 1
        return endpoint
    }

    func addBend(at point: CGPoint) {
        guard wireStart != nil else { return }
        let snapped = WorkbenchWire.snap(point)
        if pendingBends.last != snapped { pendingBends.append(snapped) }
    }

    func cancelWire() {
        wireStart = nil
        pendingBends.removeAll()
    }

    func selectWire(_ id: Int?) {
        selectedWireID = id
    }

    func setWireColour(_ colour: WireColour, for id: Int) {
        guard let index = wires.firstIndex(where: { $0.id == id }), wires[index].colour != colour else { return }
        recordEdit(presentationOnly: true)
        wires[index].colour = colour
    }

    func removeSelectedWire() {
        guard let selectedWireID else { return }
        removeWire(selectedWireID)
    }

    func removePart(_ id: Int) {
        removeParts([id])
    }

    func removeParts(_ ids: Set<Int>) {
        guard parts.contains(where: { ids.contains($0.id) }) else { return }
        guard recordEdit() else { return }
        let removed = parts.filter { ids.contains($0.id) }
        let wiredPins = Set(wires.flatMap { [$0.first, $0.second] })
        var replacements: [WorkbenchTerminal: WorkbenchTerminal] = [:]
        for part in removed {
            let position = positions[part.id] ?? CGPoint(x: 20, y: 20)
            let turns = rotations[part.id, default: 0]
            let imported = part.importedSymbol != nil
            let layout = SchematicPartGeometry(part: part, turns: turns, appearance: componentAppearance)
            for number in part.pins.keys.sorted() {
                let pin = WorkbenchTerminal(partID: part.id, pinNumber: number)
                guard wiredPins.contains(pin) else { continue }
                // Archived endpoints for hidden pins still need an independent junction.
                let point = layout.location(of: number, at: position, turns: turns, imported: imported)
                    ?? layout.canvasOrigin(at: position, imported: imported)
                junctions[nextWireID] = point
                replacements[pin] = .junction(nextWireID)
                nextWireID += 1
            }
        }
        wires = wires.map { wire in
            guard replacements[wire.first] != nil || replacements[wire.second] != nil else { return wire }
            return WorkbenchWire(id: wire.id, first: replacements[wire.first] ?? wire.first,
                                 second: replacements[wire.second] ?? wire.second, bends: wire.bends,
                                 netName: wire.netName, sourceRoute: wire.sourceRoute, colour: wire.colour)
        }
        for (channel, probe) in scopeProbes {
            if let terminal = probe.terminal, let junction = replacements[terminal] {
                scopeProbes[channel] = .netPin(junction)
            }
        }
        removeClocks { source in removed.contains { $0.component === source } }
        for id in ids {
            positions.removeValue(forKey: id)
            rotations.removeValue(forKey: id)
            clockFrequencies.removeValue(forKey: id)
            ledColours.removeValue(forKey: id)
        }
        if let selectedTerminal, ids.contains(selectedTerminal.partID) {
            cancelWire()
        }
        netLabels.removeAll { ids.contains($0.terminal.partID) }
        parts.removeAll { ids.contains($0.id) }
        rebuildNets()
    }

    func removeWire(_ id: Int) {
        guard let wire = wires.first(where: { $0.id == id }) else { return }
        guard recordEdit() else { return }
        if selectedWireID == id {
            selectedWireID = nil
        }
        wires.removeAll { $0.id == id }
        pruneJunctions()
        rebuildNets(removedWires: [wire])
    }

    func junctionDots(visible: [WorkbenchWire], pinContacts: [WorkbenchWire],
                      at locations: [Int: CGPoint]? = nil) -> [CGPoint] {
        var branchCounts: [Int: Int] = [:]
        for wire in visible + pinContacts {
            for endpoint in [wire.first, wire.second] where endpoint.isJunction {
                branchCounts[endpoint.pinNumber, default: 0] += 1
            }
        }
        return branchCounts.compactMap { id, count in
            count >= 3 ? (locations ?? junctions)[id] : nil
        }
    }

    private func pruneJunctions() {
        let used = Set(wires.flatMap { [$0.first, $0.second] })
        junctions = junctions.filter { used.contains(.junction($0.key)) }
        netLabels.removeAll { $0.terminal.isJunction && !used.contains($0.terminal) }
        if let selectedTerminal, selectedTerminal.isJunction, !used.contains(selectedTerminal) {
            cancelWire()
        }
    }

    func clear() {
        guard hasCircuit || isDirty || documentURL != nil else { return }
        guard recordEdit() else { return }
        startDocument(clean: true)
        powerMode = .automatic
        scope.clear()
        scopeProbes.removeAll()
        removeClocks { _ in true }
        positions.removeAll()
        rotations.removeAll()
        clockFrequencies.removeAll()
        ledColours.removeAll()
        cancelWire()
        selectedWireID = nil
        parts.removeAll()
        wires.removeAll()
        netLabels.removeAll()
        junctions.removeAll()
        schematicMarks.removeAll()
        textAnnotations.removeAll()
        nextPartID = 1
        nextChipNumber = 1
        nextWireID = 1
        rebuildNets()
    }

    func toggle(_ source: WorkbenchSwitch) {
        let canToggle = parts.contains(where: { $0.component === source }) ? recordEdit() : prepareSimulationEdit()
        guard canToggle else { return }
        source.toggle()
        settle()
    }

    func advanceClock(_ source: WorkbenchClock) {
        guard !runningClocks.contains(where: { $0.source === source }) else { return }
        guard prepareSimulationEdit() else { return }
        source.advance()
        settle()
    }

    func runClock(_ source: WorkbenchClock, hertz: Double) {
        let halfPeriod = 0.5 / hertz
        guard hertz.isFinite, hertz > 0, halfPeriod < Double(Int64.max) else { return }
        guard prepareSimulationEdit() else { return }
        removeSchedule(for: source)
        runningClocks.append(RunningClock(source: source, at: servicedTime, epoch: exactFrontier, hertz: hertz))
        updateClockStatus()
    }

    func serviceClocks() {
        serviceSimulation(until: clockTime)
    }

    private struct ClockBoundary {
        let time: Double
        let exact: LogicalClockTime?

        func includes(_ clock: RunningClock) -> Bool {
            if let deadline = clock.event?.deadline {
                if let exact { return deadline <= exact }
                return deadline.isAtOrBeforeBinarySeconds(time)
            }
            return clock.nextEdge <= time
        }
    }

    // Drain at the existing frontier, using the original topology. Refuse the
    // edit if either budget leaves eligible work there.
    private func prepareSimulationEdit() -> Bool {
        if hasRunningClocks {
            let frontier = ClockBoundary(time: servicedTime, exact: exactFrontier)
            if earliestClockIndex(through: frontier) != nil || encoderRotationIndex(through: frontier.time) != nil {
                serviceSimulation(through: frontier)
            }
            return earliestClockIndex(through: frontier) == nil && encoderRotationIndex(through: frontier.time) == nil
        }
        if let timeSource {
            let now = timeSource()
            if now.isFinite && now > servicedTime { commitFrontier(now) }
        } else {
            let now = LogicalClockTime(nanoseconds: DispatchTime.now().uptimeNanoseconds - clockOrigin)
            if now.approximateSeconds > servicedTime { commitFrontier(now.approximateSeconds, exact: now) }
        }
        return true
    }

    private func commitFrontier(_ time: Double, exact: LogicalClockTime? = nil) {
        servicedTime = time
        if let exact {
            frontierTime = .exact(max(exactFrontier ?? exact, exact))
        } else if case .exact(let current) = frontierTime,
                  let next = LogicalClockTime(workbenchSeconds: time), current > next {
            // The exact frontier can lead its displayed coordinate.
            frontierTime = .exact(current)
        } else {
            // Consecutive Double coordinates are monotonic, as are their
            // decimal interpretations. Resolve this value only on demand.
            frontierTime = .decimal(time)
        }
    }

    private func earliestClockIndex(through boundary: ClockBoundary) -> Int? {
        // Find each domain's minimum on its own axis before comparing them.
        // Rounded projections must never select between two exact deadlines.
        var exact: Int?
        var exactDeadline: LogicalClockTime?
        var legacy: Int?
        var legacyDeadline = Double.infinity
        for index in runningClocks.indices {
            let clock = runningClocks[index]
            if let deadline = clock.event?.deadline {
                if let exactDeadline, deadline >= exactDeadline { continue }
                if boundary.includes(clock) {
                    exact = index
                    exactDeadline = deadline
                }
            } else {
                let deadline = clock.nextEdge
                if deadline < legacyDeadline && deadline <= boundary.time {
                    legacy = index
                    legacyDeadline = deadline
                }
            }
        }
        guard let exact, let legacy else { return exact ?? legacy }
        return runningClocks[exact].precedes(runningClocks[legacy]) ? exact : legacy
    }

    private func encoderRotationIndex(through time: Double) -> Int? {
        encoderRotations.indices.filter { encoderRotations[$0].deadline <= time }
            .min { encoderRotations[$0].deadline < encoderRotations[$1].deadline }
    }

    private func advanceEncoder(_ index: Int) {
        var rotation = encoderRotations[index]
        rotation.encoder.transition(clockwise: rotation.directions.first!)
        rotation.transition += 1
        if rotation.transition == 4 {
            rotation.directions.removeFirst()
            rotation.transition = 0
        }
        if rotation.directions.isEmpty {
            encoderRotations.remove(at: index)
        } else {
            rotation.deadline += rotation.interval
            encoderRotations[index] = rotation
        }
    }

    // A deterministic entry point also allows tests to verify elapsed-time scheduling.
    func serviceSimulation(until now: Double) {
        serviceSimulation(through: ClockBoundary(time: now, exact: LogicalClockTime(workbenchSeconds: now)))
    }

    private func serviceSimulation(through horizon: ClockBoundary) {
        let now = horizon.time
        guard now.isFinite, now >= servicedTime else { return }
        let budgetDeadline = clockTime + 0.012
        let oscillators = oscillatorParts
        var stable = true
        for _ in 0..<4_096 {
            let clockIndex = earliestClockIndex(through: horizon)
            let clockTarget = clockIndex.map { min(now, runningClocks[$0].nextEdge) } ?? now
            let encoderIndex = encoderRotationIndex(through: now)
            let encoderTarget = encoderIndex.map { encoderRotations[$0].deadline } ?? .infinity
            let useEncoder = encoderTarget < clockTarget || (encoderTarget == clockTarget && clockIndex == nil)
            let index = useEncoder ? nil : clockIndex
            let start = servicedTime
            guard start < now || index != nil || useEncoder else { break }
            let target = max(start, useEncoder ? encoderTarget : clockTarget)
            let exactTarget = useEncoder ? nil : (index == nil ? horizon.exact : index.flatMap { runningClocks[$0].event?.deadline })

            var schedulesChanged = false
            var reachedTarget = target == start
            if engine.hasTimingNetworks && target > start {
                let probedNets = scope.running ? scopeProbes.compactMapValues { scopeNet(for: $0) } : [:]
                var previousScopeTime = start
                var trajectories: [Int: GroundedRCSystem.Trajectory] = [:]
                let advance = engine.advanceTime(by: target - start, maximumEvents: 32,
                    continueAfterSettling: { elapsed, settled in
                        reachedTarget = elapsed == target - start
                        let time = reachedTarget ? target : start + elapsed
                        if time > self.servicedTime { self.commitFrontier(time, exact: reachedTarget ? exactTarget : nil) }
                        for (channel, trajectory) in trajectories {
                            self.scope.recordRCInterval(channel: channel, from: previousScopeTime, to: time,
                                                        trajectory: trajectory,
                                                        settledValue: self.scopeReaders[channel]?(settled),
                                                        identity: self.scopeIdentities[channel])
                        }
                        self.captureScope(at: time, stable: settled)
                        schedulesChanged = self.synchronizeOscillators(oscillators)
                        if settled, self.scope.running, !reachedTarget, !schedulesChanged {
                            trajectories = probedNets.compactMapValues { self.engine.groundedRCTrajectory(on: $0) }
                        } else {
                            trajectories.removeAll()
                        }
                        previousScopeTime = time
                        return !schedulesChanged
                    })
                stable = advance.stable && stable
            } else if target > start {
                commitFrontier(target, exact: exactTarget)
                reachedTarget = true
            }

            var delivered = false
            // RC settles first. If it changes any arm, select again from the
            // new schedules, including when the event is due at the horizon.
            if let index, reachedTarget, !schedulesChanged {
                let deadline = runningClocks[index].event?.deadline
                if target == start, let deadline { commitFrontier(start, exact: deadline) }
                for peer in runningClocks.indices {
                    if peer == index || (deadline != nil && runningClocks[peer].event?.deadline == deadline) {
                        runningClocks[peer].advance()
                    }
                }
                runningClocks.removeAll { !$0.nextEdge.isFinite }
                let edgeStable = engine.settle()
                stable = edgeStable && stable
                captureScope(at: servicedTime, stable: edgeStable)
                synchronizeOscillators(oscillators)
                delivered = true
            } else if useEncoder, let encoderIndex, reachedTarget, !schedulesChanged {
                advanceEncoder(encoderIndex)
                let edgeStable = engine.settle()
                stable = stable && edgeStable
                captureScope(at: servicedTime, stable: edgeStable)
                synchronizeOscillators(oscillators)
                delivered = true
            } else if !engine.hasTimingNetworks {
                captureScope(at: servicedTime, stable: stable)
            }

            if clockTime >= budgetDeadline { break }
            if servicedTime == start && !delivered && !schedulesChanged { break }
        }
        isStable = stable
        updateClockStatus()
        publishReadings()
        let behind = now - servicedTime > 0.1 || earliestClockIndex(through: horizon) != nil ||
            encoderRotationIndex(through: now) != nil
        if behind != clockIsBehind { clockIsBehind = behind }
    }

    private func removeSchedule(for source: WorkbenchClock) {
        guard let index = runningClocks.firstIndex(where: { $0.source === source }) else { return }
        runningClocks.remove(at: index).retire()
    }

    private func removeClocks(where shouldRemove: (WorkbenchClock) -> Bool) {
        runningClocks.removeAll { clock in
            guard shouldRemove(clock.source) else { return false }
            clock.retire()
            clock.source.stop()
            return true
        }
        updateClockStatus()
    }

    private var oscillatorParts: [(id: Int, source: CXO_DIP8)] {
        parts.compactMap { part in
            (part.component as? CXO_DIP8).map { (part.id, $0) }
        }
    }

    @discardableResult
    private func synchronizeOscillators(_ oscillators: [(id: Int, source: CXO_DIP8)]) -> Bool {
        var changed = false
        for (id, oscillator) in oscillators {
            let hertz = clockFrequency(for: id, source: oscillator).hertz
            let active = oscillator.isEnabled && (powerMode == .automatic || oscillator.powerState == .powered)
            let index = runningClocks.firstIndex { $0.source === oscillator }
            if let index, !active || runningClocks[index].halfPeriod != 0.5 / hertz {
                runningClocks.remove(at: index).retire()
                changed = true
            } else if index != nil {
                continue
            }
            if active {
                runningClocks.append(RunningClock(source: oscillator, at: servicedTime, epoch: exactFrontier, hertz: hertz))
                changed = true
            }
        }
        return changed
    }

    private func updateClockStatus() {
        let running = !runningClocks.isEmpty || !encoderRotations.isEmpty || engine.hasTimingNetworks
        if running != hasRunningClocks { hasRunningClocks = running }
        if !running && clockIsBehind { clockIsBehind = false }
    }

    func stopClock(_ source: WorkbenchClock) {
        guard prepareSimulationEdit() else { return }
        removeSchedule(for: source)
        updateClockStatus()
        guard source.phase != .low else { return }
        source.stop()
        settle()
    }

    private struct PendingSimulationEdit: LocalizedError {
        var errorDescription: String? { "The circuit still has due events. Resume simulation and try again." }
    }

    @discardableResult
    func open(_ archive: WorkbenchArchive, at url: URL? = nil,
              permitsReplacing: () -> Bool = { true }) throws -> Bool {
        let loaded = try archive.makeCircuit()
        guard permitsReplacing() else { return false }
        guard recordEdit() else { throw PendingSimulationEdit() }
        startDocument(at: url, clean: true)
        restore(Edit(revision: revision, document: document, switches: [], parts: loaded.parts, powerMode: archive.savedPowerMode,
                     componentAppearance: archive.savedComponentAppearance, wires: loaded.wires, netLabels: archive.netLabels ?? [], junctions: archive.junctions,
                     schematicMarks: archive.schematicMarks ?? [],
                     textAnnotations: archive.textAnnotations ?? [],
                     positions: loaded.positions, rotations: loaded.rotations,
                     clockFrequencies: loaded.frequencies, ledColours: loaded.colours, resistances: [], capacitances: [], encoderIntervals: [],
                     scopeProbes: loaded.scopeProbes, nextPartID: (loaded.parts.map(\.id).max() ?? 0) + 1,
                     nextChipNumber: loaded.nextChipNumber,
                     nextWireID: (archive.wires.map(\.id) + Array(archive.junctions.keys)).max().map { $0 + 1 } ?? 1),
                establishingCounterInputs: true)
        return true
    }

    @discardableResult
    func importCircuit(_ preview: CircuitImportPreview, replacing: Bool) -> WorkbenchPart? {
        guard preview.canImport else { return nil }
        let append = !replacing && !parts.isEmpty
        let bottom = (positions.values.map(\.y) + junctions.values.map(\.y) +
                      wires.flatMap { $0.bends.map(\.y) } + schematicMarks.map(\.position.y)).max() ?? 0
        let imported = preview.place(startingPart: append ? nextPartID : 1,
                                     startingChip: append ? nextChipNumber : 1,
                                     startingWire: append ? nextWireID : 1,
                                     below: append ? bottom + 600 : 30,
                                     existingReferences: append ? Set(parts.compactMap(\.reference)) : [])
        guard recordEdit() else { return nil }
        if replacing { startDocument(clean: false) }
        restore(Edit(revision: revision, document: document, switches: [], parts: (append ? parts : []) + imported.parts,
                     powerMode: append ? powerMode : .explicit, componentAppearance: componentAppearance,
                     wires: (append ? wires : []) + imported.wires,
                     netLabels: append ? netLabels : [],
                     junctions: (append ? junctions : [:]).merging(imported.junctions) { _, incoming in incoming },
                     schematicMarks: (append ? schematicMarks : []) + imported.schematicMarks,
                     textAnnotations: replacing ? [] : textAnnotations,
                     positions: (append ? positions : [:]).merging(imported.positions) { _, incoming in incoming },
                     rotations: (append ? rotations : [:]).merging(imported.rotations) { _, incoming in incoming },
                     clockFrequencies: (append ? clockFrequencies : [:]).merging(imported.clockFrequencies) { _, incoming in incoming },
                     ledColours: append ? ledColours : [:], resistances: [], capacitances: [], encoderIntervals: [],
                     scopeProbes: append ? scopeProbes : [:], nextPartID: imported.nextPartID,
                     nextChipNumber: imported.nextChipNumber, nextWireID: imported.nextWireID))
        return imported.parts.first
    }

    func label(for terminal: WorkbenchTerminal) -> String {
        if terminal.isJunction { return "Junction \(terminal.pinNumber)" }
        guard let part = parts.first(where: { $0.id == terminal.partID }),
              let pin = part.pins[terminal.pinNumber] else { return "" }
        return "\(part.label) · \(pin.name) (\(pin.number))"
    }

    func requiresExplicitSupply(for chip: any PoweredChip) -> Bool {
        powerMode == .explicit && !engine.implicitlyPoweredGates.contains(ObjectIdentifier(chip))
    }

    func circuitNet(at terminal: WorkbenchTerminal) -> Net? {
        netsByTerminal[terminal]
    }

    private func rebuildNets(removedWires: [WorkbenchWire] = [], establishingCounterInputs: Bool = false) {
        if !encoderRotations.isEmpty {
            encoderRotations.removeAll { rotation in
                guard !parts.contains(where: { $0.component === rotation.encoder }) else { return false }
                for _ in 0..<rotation.transition {
                    rotation.encoder.transition(clockwise: !rotation.directions.first!)
                }
                return true
            }
        }
        for case let encoder as RotaryEncoder in engine.components where !parts.contains(where: { $0.component === encoder }) {
            encoder.setPressed(false)
        }
        engine = SimulationEngine(preservingClockSamplesFrom: engine)
        engine.automaticallyPowerChips = powerMode == .automatic
        var registered: Set<ObjectIdentifier> = []
        for part in parts where registered.insert(ObjectIdentifier(part.component)).inserted {
            engine.addComponent(part.component)
            for pin in part.component.pins.values {
                pin.receive(.highImpedance)
            }
        }

        updateImplicitGatePower()

        // Geometric crossings are irrelevant. Only endpoints and explicit label names join nets.
        var groups: [Set<WorkbenchTerminal>] = []
        func join(_ endpoints: Set<WorkbenchTerminal>) {
            var terminals = endpoints
            groups.removeAll { group in
                guard !group.isDisjoint(with: terminals) else { return false }
                terminals.formUnion(group)
                return true
            }
            groups.append(terminals)
        }

        for wire in wires { join([wire.first, wire.second]) }
        var terminalsByName: [String: Set<WorkbenchTerminal>] = [:]
        var namesByTerminal: [WorkbenchTerminal: Set<String>] = [:]
        for label in netLabels {
            terminalsByName[label.name, default: []].insert(label.terminal)
            namesByTerminal[label.terminal, default: []].insert(label.name)
        }
        for name in terminalsByName.keys.sorted() {
            if let terminals = terminalsByName[name] { join(terminals) }
        }
        for wire in wires {
            if let name = wire.netName { namesByTerminal[wire.first, default: []].insert(name) }
        }
        netsByTerminal.removeAll()
        for (index, group) in groups.enumerated() {
            let names = Set(group.flatMap { namesByTerminal[$0] ?? [] }).sorted()
            let net = Net(name: names.isEmpty ? "Net \(index + 1)" : names.joined(separator: " / "))
            for terminal in group {
                netsByTerminal[terminal] = net
                if let part = parts.first(where: { $0.id == terminal.partID }),
                   let pin = part.pins[terminal.pinNumber] {
                    net.connect(pin)
                }
            }
            engine.addNet(net)
        }
        refreshNetHighlight()
        for (channel, probe) in scopeProbes {
            guard case .wirePoint(let id, let fraction) = probe,
                  let wire = removedWires.first(where: { $0.id == id }) else { continue }
            // Follow a surviving branch only when both endpoints agree or just one remains wired.
            let first = netsByTerminal[wire.first]
            let second = netsByTerminal[wire.second]
            guard first == nil || second == nil || first === second else { continue }
            let endpoints = fraction <= 0.5 ? [wire.first, wire.second] : [wire.second, wire.first]
            if let survivor = endpoints.first(where: { netsByTerminal[$0] != nil }) {
                scopeProbes[channel] = .netPin(survivor)
            }
        }
        let validProbes = scopeProbes.filter { scopeReader(for: $0.value) != nil }
        if validProbes != scopeProbes {
            for channel in scopeProbes.keys where validProbes[channel] == nil { scope.reset(channel: channel) }
            scopeProbes = validProbes
        }
        refreshScopeReaders()
        settle(establishingCounterInputs: establishingCounterInputs)
    }

    var nextScopeChannel: Int? {
        (0..<Oscilloscope.channelCount).first { scopeProbes[$0] == nil }
    }

    @discardableResult
    func placeScopeProbe(_ probe: ScopeProbe, moving channel: Int? = nil) -> Bool {
        guard let destination = channel ?? nextScopeChannel,
              channel == nil || scopeProbes[destination] != nil else { return false }
        return assignScopeProbe(probe, to: destination)
    }

    @discardableResult
    func assignScopeProbe(_ probe: ScopeProbe?, to channel: Int) -> Bool {
        guard (0..<Oscilloscope.channelCount).contains(channel),
              probe.map({ scopeReader(for: $0) != nil }) ?? true else { return false }
        guard probe != scopeProbes[channel] else { return true }
        guard recordEdit() else { return false }
        scopeProbes[channel] = probe
        scope.reset(channel: channel)
        refreshScopeReaders()
        refreshScope()
        return true
    }

    func serviceIdleScope() {
        guard !hasRunningClocks, scope.running, !scopeReaders.isEmpty,
              prepareSimulationEdit() else { return }
        refreshScope()
    }

    func refreshScope() {
        captureScope(at: servicedTime, stable: isStable)
    }

    private func refreshScopeReaders() {
        scopeReaders = scopeProbes.compactMapValues { scopeReader(for: $0) }
        scopeIdentities = scopeProbes.mapValues { scopeIdentity(for: $0) }
        pulseReaders = scopeProbes.compactMapValues { scopePulseReader(for: $0) }
        for (channel, read) in pulseReaders {
            scope.primePulse(channel: channel, level: read())
        }
        engine.onEvaluationPass = pulseReaders.isEmpty ? nil : { [weak self] in
            guard let self else { return }
            for (channel, read) in pulseReaders {
                scope.observePulse(channel: channel, level: read())
            }
        }
    }

    func scopeNet(for probe: ScopeProbe) -> Net? {
        if let terminal = probe.terminal { return netsByTerminal[terminal] }
        if case .wirePoint(_, let fraction) = probe, !(0...1).contains(fraction) { return nil }
        return wires.first { $0.id == probe.wireID }.flatMap { netsByTerminal[$0.first] }
    }

    private func scopeIdentity(for probe: ScopeProbe) -> ScopeSignalIdentity {
        let endpoint: String
        if let terminal = probe.terminal {
            endpoint = label(for: terminal)
        } else if let wire = wires.first(where: { $0.id == probe.wireID }) {
            endpoint = "Wire \(wire.id) · \(label(for: wire.first)) ↔ \(label(for: wire.second))"
        } else {
            endpoint = ""
        }
        var names = Set<String>()
        if let net = scopeNet(for: probe) {
            for label in netLabels where circuitNet(at: label.terminal) === net { names.insert(label.name) }
            for wire in wires where circuitNet(at: wire.first) === net {
                if let name = wire.netName { names.insert(name) }
            }
        }
        return ScopeSignalIdentity(probe: probe, endpoint: endpoint, netLabels: names.sorted())
    }

    private func scopePulseReader(for probe: ScopeProbe) -> (() -> LogicState)? {
        if let net = scopeNet(for: probe) { return { net.state } }
        return standaloneScopeReader(for: probe)
    }

    private func scopeReader(for probe: ScopeProbe) -> ((Bool) -> ScopeValue)? {
        if let net = scopeNet(for: probe) { return scopeNetReader(net) }
        guard let read = standaloneScopeReader(for: probe) else { return nil }
        return { stable in .logic(stable ? read() : .undefined) }
    }

    private func standaloneScopeReader(for probe: ScopeProbe) -> (() -> LogicState)? {
        guard case .pin(let terminal) = probe, !terminal.isJunction,
              let part = parts.first(where: { $0.id == terminal.partID }),
              let pin = part.pins[terminal.pinNumber] else { return nil }
        let readsNet = part.component is any SwitchedConnectivity && pin.direction == .bidirectional
        return { readsNet ? pin.state : pin.driveState }
    }

    private func scopeNetReader(_ net: Net) -> (Bool) -> ScopeValue {
        let engine = engine
        return { stable in
            guard stable else { return .logic(.undefined) }
            if engine.timingVoltageIsUndefined(on: net) { return .logic(.undefined) }
            if let voltage = engine.timingVoltage(on: net), voltage.isFinite { return .voltage(voltage) }
            if let voltage = net.dcVoltage { return .voltage(voltage) }
            return .logic(net.state)
        }
    }

    private func captureScope(at time: Double, stable: Bool) {
        guard !scopeReaders.isEmpty else { return }
        scope.capture(at: time, identities: scopeIdentities) { scopeReaders[$0]?(stable) }
    }

    private func settle(establishingCounterInputs: Bool = false) {
        isStable = engine.settle(establishingCounterInputs: establishingCounterInputs)
        synchronizeOscillators(oscillatorParts)
        updateClockStatus()
        publishReadings()
        refreshScope()
    }

    private func updateImplicitGatePower() {
        var gates = Set<ObjectIdentifier>()
        var packagesWithPower = Set<ObjectIdentifier>()
        for part in parts {
            let id = ObjectIdentifier(part.component)
            if let placement = part.unitPlacement, placement.kind.gateMarking != nil, !placement.isPowerUnit {
                gates.insert(id)
            } else {
                packagesWithPower.insert(id)
            }
        }
        // A placed power unit (or full package) exposes supply pins. Keep its
        // normal explicit rail checks, including for already-wired archives.
        engine.implicitlyPoweredGates = gates.subtracting(packagesWithPower)
    }

    private func publishReadings() {
        let issues = Dictionary(uniqueKeysWithValues: parts.compactMap { part -> (Int, String)? in
            let issue = (part.component as? any TimingDiagnosing)?.timingIssue
            guard let issue else { return nil }
            return (part.id, issue)
        })
        if issues != timingIssues { timingIssues = issues }
        let power = Dictionary(uniqueKeysWithValues: parts.compactMap { part -> (Int, ChipPowerState)? in
            guard let chip = part.component as? any PoweredChip else { return nil }
            return (part.id, engine.effectivePowerState(of: chip))
        })
        if power != powerStates { powerStates = power }
        let connectedPins = Set(engine.nets.flatMap { $0.pins.map(ObjectIdentifier.init) })
        var states: [WorkbenchTerminal: LogicState] = [:]
        for part in parts {
            for pin in part.pins.values {
                let terminal = WorkbenchTerminal(partID: part.id, pinNumber: pin.number)
                let readsNet = connectedPins.contains(ObjectIdentifier(pin)) ||
                    (part.component is any SwitchedConnectivity && pin.direction == .bidirectional)
                states[terminal] = readsNet ? pin.state : pin.driveState
            }
        }
        if readings != states { readings = states }

        let lit = Set(parts.compactMap { part -> Int? in
            guard part.component is LED3mm,
                  let cathode = circuitNet(at: WorkbenchTerminal(partID: part.id, pinNumber: 1))?.dcVoltage,
                  let anode = circuitNet(at: WorkbenchTerminal(partID: part.id, pinNumber: 2))?.dcVoltage,
                  anode - cathode - LED3mm.forwardVoltage > 1e-6 else { return nil }
            return part.id
        })
        if illuminatedLEDs != lit { illuminatedLEDs = lit }
    }
}

// Interpret the shortest round-trip decimal spelling of legacy Double values.
// This keeps the persisted schema and avoids manufacturing binary-rational rates.
private struct WorkbenchClockDecimal {
    let numerator: UInt64
    let denominator: UInt64

    init?(_ value: Double) {
        guard value.isFinite, value >= 0 else { return nil }
        let fields = String(value).split(separator: "e")
        let digits = fields[0].split(separator: ".")
        let places = digits.count == 2 ? digits[1].count : 0
        guard var coefficient = UInt64(digits.joined()) else { return nil }
        var shift = (fields.count == 2 ? Int(fields[1]) ?? 0 : 0) - places
        while shift < 0 && coefficient % 10 == 0 {
            coefficient /= 10
            shift += 1
        }
        guard (-19...19).contains(shift) else { return nil }
        var scale: UInt64 = 1
        for _ in 0..<abs(shift) { scale *= 10 }
        if shift > 0 {
            let (product, overflow) = coefficient.multipliedReportingOverflow(by: scale)
            guard !overflow else { return nil }
            numerator = product
            denominator = 1
        } else {
            numerator = coefficient
            denominator = scale
        }
    }
}

private extension LogicalClockTime {
    init?(workbenchSeconds: Double) {
        guard let decimal = WorkbenchClockDecimal(workbenchSeconds),
              let time = try? Self(seconds: 0, numerator: decimal.numerator, denominator: decimal.denominator)
        else { return nil }
        self = time
    }
}

private extension PeriodicClockRate {
    init(workbenchHertz: Double) throws {
        guard let decimal = WorkbenchClockDecimal(workbenchHertz) else {
            throw PeriodicClockError.unsupportedFrequency
        }
        try self.init(numerator: decimal.numerator, denominator: decimal.denominator)
    }
}

private extension LogicalClockTime {
    // A Double with an unsupported decimal spelling still has an exact binary
    // value. Compare its fractional significand by cross multiplication.
    func isAtOrBeforeBinarySeconds(_ time: Double) -> Bool {
        guard time >= 0 else { return false }
        if time >= Double(UInt64.max) { return true }
        let whole = UInt64(time)
        if seconds != whole { return seconds < whole }
        if numerator == 0 { return true }

        let fraction = time - Double(whole)
        if fraction == 0 { return false }
        let shift = 52 - fraction.exponent
        let mantissa = fraction.significandBitPattern | (1 << 52)
        let significantBits = UInt64.bitWidth - numerator.leadingZeroBitCount
        // Subnormal fractions (and any shift beyond this bound) are
        // smaller than every positive fraction with a UInt64 denominator.
        guard significantBits + shift <= 128 else { return false }
        let left: (high: UInt64, low: UInt64)
        if shift >= 64 {
            left = (numerator << (shift - 64), 0)
        } else {
            left = (numerator >> (64 - shift), numerator << shift)
        }
        let right = denominator.multipliedFullWidth(by: mantissa)
        return left.high == right.high ? left.low <= right.low : left.high < right.high
    }
}
