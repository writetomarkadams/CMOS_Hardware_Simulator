import SwiftUI
import UniformTypeIdentifiers

struct WorkbenchArchive: Codable, FileDocument {
    private enum Component: Codable {
        case hc08
        case hcPackage(HCGatePackage)
        case oscillatorDIP8, led3mm, cd4070, cd4071b, cd4078b, cd40106, cd4011, cd4027, cd4081, cd4518
        case unit(MultiUnitChip, package: Int, unit: Int)
        case timer555, counter, divider, display, displayMAN72A, transistor, twoN7000, diode, led, pullUp, clock
        case driver(SevenSegmentDriverKind)
        case additionalCounter(CounterChip)
        case analogSwitch(AnalogSwitchKind)
        case mechanicalSwitch(SwitchDesignation, selectsThrow3: Bool)
        case rotaryEncoder(transitionInterval: Double)
        case pinHeader(PinHeaderKind)
        case resistance(Double, ResistanceUnit)
        case capacitance(CapacitorKind, Double)
        case power(PowerRail)
        case switchInput(showsValue: Bool, isOn: Bool)

        init(_ part: WorkbenchPart) throws {
            if let placement = part.unitPlacement {
                self = .unit(placement.kind, package: placement.packageID, unit: placement.unit.id)
                return
            }
            if let kind = CounterChip.kind(of: part.component) {
                self = .additionalCounter(kind)
                return
            }
            switch part.component {
            case let header as PinHeader: self = .pinHeader(header.kind)
            case let contact as MechanicalSwitch: self = .mechanicalSwitch(contact.designation, selectsThrow3: contact.selectsThrow3)
            case let encoder as RotaryEncoder: self = .rotaryEncoder(transitionInterval: encoder.transitionInterval)
            case let device as AnalogSwitch: self = .analogSwitch(device.kind)
            case is CD4011: self = .cd4011
            case is CD40106: self = .cd40106
            case is CD4027: self = .cd4027
            case let counter as DualCounter where counter.kind == .bcd: self = .cd4518
            case is CD4070: self = .cd4070
            case is CD4071B: self = .cd4071b
            case is CD4078B: self = .cd4078b
            case is CD4081: self = .cd4081
            case is SN74HC08: self = .hc08
            case let chip as any HCGateChip: self = .hcPackage(chip.package)
            case is NE555: self = .timer555
            case is CD4510: self = .counter
            case is CD4060: self = .divider
            case is MAN74A: self = .display
            case is MAN72A: self = .displayMAN72A
            case is Transistor: self = .transistor
            case is TwoN7000: self = .twoN7000
            case is Diode1N4148: self = .diode
            case is LED3mm: self = .led3mm
            case is WorkbenchLED: self = .led
            case is WorkbenchPullUp: self = .pullUp
            case is CXO_DIP8: self = .oscillatorDIP8
            case is WorkbenchClock: self = .clock
            case let driver as SevenSegmentDriver: self = .driver(driver.kind)
            case let capacitor as Capacitor: self = .capacitance(capacitor.kind, capacitor.value)
            case let resistor as Resistor: self = .resistance(resistor.value, resistor.unit)
            case let source as WorkbenchPower: self = .power(source.rail)
            case let source as WorkbenchSwitch: self = .switchInput(showsValue: source.showsValue, isOn: source.isOn)
            default: throw ArchiveError.unsupportedComponent
            }
        }
    }

    private struct Part: Codable {
        let id: Int
        let name: String
        let chipNumber: Int?
        let component: Component
        let position: CGPoint?
        let rotation: Int?
        let frequency: ClockFrequency?
        let colour: LEDIndicatorSymbol.LampColour?
        let designation: String?
        let transistorDesignation: TransistorDesignation?
        let ledPhysicalAppearance: LEDPhysicalAppearance?
        let labelVisibility: ComponentLabelVisibility?
        let importedReference: String?
        let importedSymbol: ImportedSymbol?
    }

    struct Circuit {
        var parts: [WorkbenchPart] = []
        var wires: [WorkbenchWire] = []
        var positions: [Int: CGPoint] = [:]
        var rotations: [Int: Int] = [:]
        var frequencies: [Int: ClockFrequency] = [:]
        var colours: [Int: LEDIndicatorSymbol.LampColour] = [:]
        var nextChipNumber = 1
        var scopeProbes: [Int: ScopeProbe] = [:]
    }

    private enum ArchiveError: LocalizedError {
        case unsupportedVersion, unsupportedComponent, invalidCircuit

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: "This Workbench file uses an unsupported version."
            case .unsupportedComponent: "This circuit contains a component that cannot be saved."
            case .invalidCircuit: "This Workbench file contains invalid components or connections."
            }
        }
    }

    static var readableContentTypes: [UTType] { [.chipSimWorkbench, .json] }
    static var writableContentTypes: [UTType] { [.chipSimWorkbench] }
    private let version: Int
    private let powerMode: PowerMode?
    var savedPowerMode: PowerMode { powerMode ?? .explicit }
    private let componentAppearance: ComponentAppearance?
    var savedComponentAppearance: ComponentAppearance { componentAppearance ?? .schematic }
    private let parts: [Part]
    let wires: [WorkbenchWire]
    let junctions: [Int: CGPoint]
    let netLabels: [WorkbenchNetLabel]?
    let schematicMarks: [SchematicMark]?
    let textAnnotations: [WorkbenchTextAnnotation]?
    private let scopeProbes: [Int: ScopeProbe]?

    init(bench: Workbench, partIDs: Set<Int>? = nil, wires: [WorkbenchWire]? = nil,
         junctions: [Int: CGPoint]? = nil) throws {
        powerMode = bench.powerMode
        componentAppearance = partIDs == nil ? bench.componentAppearance : nil
        self.wires = wires ?? bench.wires
        self.junctions = junctions ?? bench.junctions
        let labels = bench.netLabels.filter { label in
            guard let partIDs else { return true }
            let endpoint = label.terminal
            return endpoint.isJunction ? junctions?[endpoint.pinNumber] != nil : partIDs.contains(endpoint.partID)
        }
        netLabels = labels.isEmpty ? nil : labels
        version = labels.isEmpty ? 2 : 3
        schematicMarks = partIDs == nil && !bench.schematicMarks.isEmpty ? bench.schematicMarks : nil
        textAnnotations = partIDs == nil && !bench.textAnnotations.isEmpty ? bench.textAnnotations : nil
        scopeProbes = partIDs == nil && !bench.scopeProbes.isEmpty ? bench.scopeProbes : nil
        parts = try bench.parts.filter { partIDs?.contains($0.id) ?? true }.map { part in
            Part(id: part.id, name: part.name, chipNumber: part.chipNumber,
                 component: try Component(part), position: bench.positions[part.id],
                 rotation: bench.rotations[part.id], frequency: bench.clockFrequencies[part.id],
                 colour: bench.ledColours[part.id], designation: part.designation,
                 transistorDesignation: (part.component as? Transistor)?.designation,
                 ledPhysicalAppearance: part.ledPhysicalAppearance == .side ? nil : part.ledPhysicalAppearance,
                 labelVisibility: part.labelVisibility == ComponentLabelVisibility() ? nil : part.labelVisibility,
                 importedReference: part.importedReference, importedSymbol: part.importedSymbol)
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ArchiveError.invalidCircuit }
        self = try JSONDecoder().decode(Self.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try encoded())
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    func makeCircuit() throws -> Circuit {
        guard (1...3).contains(version) else { throw ArchiveError.unsupportedVersion }
        let annotations = textAnnotations ?? []
        guard Set(annotations.map(\.id)).count == annotations.count,
              annotations.allSatisfy({ $0.content.isValid && WorkbenchTextAnnotation.supportsPosition($0.position) })
        else { throw ArchiveError.invalidCircuit }
        var circuit = Circuit()
        var packages: [Int: (kind: MultiUnitChip, chip: any LogicComponent, units: Set<Int>)] = [:]
        var seenParts: [Int: WorkbenchPart] = [:]
        var chipNumbers: Set<Int> = []
        func validID(_ id: Int) -> Bool { (1..<Int.max - 2).contains(id) }
        func validPoint(_ point: CGPoint) -> Bool {
            point.x.isFinite && point.y.isFinite && abs(point.x) <= 10_000_000 && abs(point.y) <= 10_000_000
        }

        for part in parts {
            guard validID(part.id), seenParts[part.id] == nil,
                  part.importedSymbol?.isValid ?? true,
                  part.position.map(validPoint) ?? true,
                  part.rotation.map({ (0...3).contains($0) }) ?? true else { throw ArchiveError.invalidCircuit }
            let component: any LogicComponent
            var placement: ChipUnitPlacement?
            switch part.component {
            case .unit(let kind, let packageID, let unitID):
                guard part.chipNumber == nil, validID(packageID),
                      let unit = kind.allUnits.first(where: { $0.id == unitID }) else { throw ArchiveError.invalidCircuit }
                if packages[packageID] == nil {
                    guard chipNumbers.insert(packageID).inserted else { throw ArchiveError.invalidCircuit }
                    packages[packageID] = (kind, kind.makeComponent(), [])
                }
                guard var package = packages[packageID], package.kind == kind,
                      package.units.insert(unitID).inserted else { throw ArchiveError.invalidCircuit }
                packages[packageID] = package
                component = package.chip
                placement = ChipUnitPlacement(kind: kind, packageID: packageID, unit: unit)
            case .additionalCounter(let kind): component = kind.makeComponent()
            case .pinHeader(let kind): component = PinHeader(kind)
            case .mechanicalSwitch(let designation, let selectsThrow3):
                component = MechanicalSwitch(designation, selectsThrow3: selectsThrow3)
            case .rotaryEncoder(let interval):
                guard RotaryEncoder.intervalRange.contains(interval) else { throw ArchiveError.invalidCircuit }
                component = RotaryEncoder(transitionInterval: interval)
            case .analogSwitch(let kind): component = AnalogSwitch(kind)
            case .cd4011: component = CD4011()
            case .cd40106: component = CD40106()
            case .cd4027: component = CD4027()
            case .cd4518: component = DualCounter(.bcd)
            case .cd4070: component = CD4070()
            case .cd4071b: component = CD4071B()
            case .cd4078b: component = CD4078B()
            case .cd4081: component = CD4081()
            case .hc08: component = SN74HC08()
            case .hcPackage(let package): component = package.makeComponent()
            case .timer555: component = NE555()
            case .counter: component = CD4510()
            case .divider: component = CD4060()
            case .display: component = MAN74A()
            case .displayMAN72A: component = MAN72A()
            case .driver(let kind): component = SevenSegmentDriver(kind)
            case .transistor: component = Transistor(part.transistorDesignation ?? .defaultDevice)
            case .twoN7000: component = TwoN7000()
            case .diode: component = Diode1N4148()
            case .led3mm: component = LED3mm()
            case .led: component = WorkbenchLED()
            case .pullUp: component = WorkbenchPullUp()
            case .oscillatorDIP8: component = CXO_DIP8()
            case .clock: component = WorkbenchClock()
            case .power(let rail): component = WorkbenchPower(rail)
            case .capacitance(let kind, let value):
                guard Capacitor.isValid(value, kind: kind) else { throw ArchiveError.invalidCircuit }
                let capacitor = Capacitor(kind)
                capacitor.setCapacitance(value)
                component = capacitor
            case .resistance(let value, let unit):
                guard value > 0, (value * unit.multiplier).isFinite else { throw ArchiveError.invalidCircuit }
                let resistor = Resistor()
                resistor.setResistance(value, unit: unit)
                component = resistor
            case .switchInput(let showsValue, let isOn):
                let source = WorkbenchSwitch(showsValue: showsValue)
                if isOn { source.toggle() }
                component = source
            }
            if let number = part.chipNumber {
                guard validID(number), chipNumbers.insert(number).inserted else { throw ArchiveError.invalidCircuit }
            }
            if let frequency = part.frequency {
                guard let clock = component as? WorkbenchClock, clock.accepts(frequency) else {
                    throw ArchiveError.invalidCircuit
                }
            }
            if part.colour != nil && !(component is WorkbenchLED) { throw ArchiveError.invalidCircuit }
            if part.ledPhysicalAppearance != nil && !(component is LED3mm) { throw ArchiveError.invalidCircuit }
            let restored = WorkbenchPart(id: part.id, name: part.name, component: component,
                                         unitPlacement: placement, chipNumber: part.chipNumber, importedReference: part.importedReference, importedSymbol: part.importedSymbol,
                                         designation: part.designation,
                                         ledPhysicalAppearance: part.ledPhysicalAppearance ?? .side,
                                         labelVisibility: part.labelVisibility ?? .init())
            if let drawing = restored.importedSymbol,
               !Set(restored.pins.keys).isSubset(of: drawing.pins.map(\.id)) {
                throw ArchiveError.invalidCircuit
            }
            seenParts[part.id] = restored
            circuit.parts.append(restored)
            circuit.positions[part.id] = part.position
            circuit.rotations[part.id] = part.rotation
            circuit.frequencies[part.id] = part.frequency
            circuit.colours[part.id] = part.colour
        }

        circuit.wires = wires
        if version == 1 {
            // Older files wired supplies on logic units. Move those endpoints to one shared power unit.
            var migrated: [Int: Int] = [:]
            for part in Array(circuit.parts) {
                guard let placement = part.unitPlacement,
                      let chip = part.component as? any PoweredChip else { continue }
                let supplyNumbers = [chip.supplyPins.vdd, chip.supplyPins.vss]
                let hasSupplyWires = wires.contains { wire in
                    [wire.first, wire.second].contains { $0.partID == part.id && supplyNumbers.contains($0.pinNumber) }
                }
                guard hasSupplyWires else { continue }
                let powerID: Int
                if let existing = migrated[placement.packageID] {
                    powerID = existing
                } else {
                    powerID = (circuit.parts.map(\.id).max() ?? 0) + 1
                    let power = WorkbenchPart(id: powerID, name: part.name, component: part.component,
                                             unitPlacement: ChipUnitPlacement(kind: placement.kind, packageID: placement.packageID,
                                                                              unit: placement.kind.powerUnit), chipNumber: nil)
                    circuit.parts.append(power)
                    seenParts[powerID] = power
                    let origin = circuit.positions[part.id] ?? .zero
                    circuit.positions[powerID] = CGPoint(x: origin.x + 200, y: origin.y)
                    migrated[placement.packageID] = powerID
                }
                func migrate(_ endpoint: WorkbenchTerminal) -> WorkbenchTerminal {
                    endpoint.partID == part.id && supplyNumbers.contains(endpoint.pinNumber)
                        ? WorkbenchTerminal(partID: powerID, pinNumber: endpoint.pinNumber) : endpoint
                }
                circuit.wires = circuit.wires.map {
                    WorkbenchWire(id: $0.id, first: migrate($0.first), second: migrate($0.second), bends: $0.bends, netName: $0.netName, sourceRoute: $0.sourceRoute, colour: $0.colour)
                }
            }
        }

        guard (schematicMarks ?? []).allSatisfy({ validPoint($0.position) }),
              junctions.allSatisfy({ validID($0.key) && validPoint($0.value) }) else { throw ArchiveError.invalidCircuit }
        func validEndpoint(_ endpoint: WorkbenchTerminal) -> Bool {
            endpoint.isJunction ? junctions[endpoint.pinNumber] != nil
                : seenParts[endpoint.partID]?.pins[endpoint.pinNumber] != nil
        }
        let labels = netLabels ?? []
        guard labels.isEmpty || version >= 3,
              Set(labels.map(\.id)).count == labels.count,
              labels.allSatisfy({ validEndpoint($0.terminal) &&
                  WorkbenchNetLabel.normalizedName($0.name) == $0.name }) else { throw ArchiveError.invalidCircuit }
        var wireIDs: Set<Int> = []
        for wire in circuit.wires {
            guard validID(wire.id), wireIDs.insert(wire.id).inserted,
                  wire.first != wire.second, validEndpoint(wire.first), validEndpoint(wire.second),
                  wire.bends.allSatisfy(validPoint) else { throw ArchiveError.invalidCircuit }
        }
        // Older schematic archives used the same kind for pin contacts and remote labels.
        // A pin still at its contact can be identified without changing any net endpoints.
        circuit.wires = circuit.wires.map { wire in
            guard wire.sourceRoute == .alias, !wire.first.isJunction, wire.second.isJunction,
                  let origin = circuit.positions[wire.first.partID],
                  let drawing = seenParts[wire.first.partID]?.importedSymbol,
                  let pin = drawing.pins.first(where: { $0.id == wire.first.pinNumber }),
                  let junction = junctions[wire.second.pinNumber] else { return wire }
            var offset = pin.position
            for _ in 0..<circuit.rotations[wire.first.partID, default: 0] {
                offset = CGPoint(x: -offset.y, y: offset.x)
            }
            if drawing.mirror == "x" { offset.y.negate() }
            if drawing.mirror == "y" { offset.x.negate() }
            let position = CGPoint(x: origin.x + offset.x * ImportedSymbol.scale,
                                   y: origin.y + offset.y * ImportedSymbol.scale)
            let turns = circuit.rotations[wire.first.partID, default: 0]
            let current = drawing.pinOffset(pin, turns: turns).schematicRotated(turns)
            let currentOrigin = WorkbenchWire.snap(origin)
            let gridPosition = CGPoint(x: currentOrigin.x + current.x, y: currentOrigin.y + current.y)
            let contact = drawing.gridPinOffsets == nil ? position : gridPosition
            guard hypot(contact.x - junction.x, contact.y - junction.y) <= 0.001 else { return wire }
            return WorkbenchWire(id: wire.id, first: wire.first, second: wire.second,
                                 bends: wire.bends, netName: wire.netName, sourceRoute: .pinAttachment, colour: wire.colour)
        }
        for (channel, probe) in scopeProbes ?? [:] {
            guard (0..<Oscilloscope.channelCount).contains(channel) else { throw ArchiveError.invalidCircuit }
            switch probe {
            case .pin(let pin), .netPin(let pin):
                guard validEndpoint(pin) else { throw ArchiveError.invalidCircuit }
            case .wire(let id):
                guard wireIDs.contains(id) else { throw ArchiveError.invalidCircuit }
            case .wirePoint(let id, let fraction):
                guard wireIDs.contains(id), (0...1).contains(fraction) else { throw ArchiveError.invalidCircuit }
            }
            circuit.scopeProbes[channel] = probe
        }
        circuit.nextChipNumber = (chipNumbers.max() ?? 0) + 1
        return circuit
    }
}
