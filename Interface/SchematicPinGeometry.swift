import SwiftUI

/// Model units per KiCad millimetre for library symbols. One grid step is 50 mil.
struct SchematicSymbolGeometry {
    static let scale = WorkbenchWire.gridSpacing / 1.27

    let bounds: CGRect
    let padding: CGFloat
    let size: CGSize

    init(symbol: KiCadSymbol, part: WorkbenchPart, appearance: ComponentAppearance = .schematic) {
        // Keep the MAN74A placement and rotation pivot shared with its physical face.
        let layoutSymbol = part.component is MAN74A ? KiCadSymbol.man74a : symbol
        bounds = layoutSymbol.terminals.reduce(layoutSymbol.body) { rect, pin in
            rect.union(CGRect(origin: pin.position, size: .zero))
        }
        padding = symbol.polygon.isEmpty && !(part.component is Diode1N4148 || part.component is LED3mm) ? 20 : 30
        let usesAxialLayout = appearance == .physicalDIP && part.axialPackageSymbol != nil
        let hasSideLabel = symbol.isCircular
            || (!usesAxialLayout && (part.component is Capacitor || part.component is Resistor))
        let labelWidth: CGFloat = hasSideLabel ? 85 : 0
        size = CGSize(width: Self.pivotAlignedSize(bounds.width * Self.scale + 2 * padding + labelWidth),
                      height: Self.pivotAlignedSize(bounds.height * Self.scale + 2 * padding))
    }

    static func pivotAlignedSize(_ length: CGFloat) -> CGFloat {
        let step = 2 * WorkbenchWire.gridSpacing
        return ceil((length - 0.000001) / step) * step
    }

    func point(_ local: CGPoint) -> CGPoint {
        // Use a grid-aligned translation so KiCad's 50 mil lattice keeps its phase.
        let origin = WorkbenchWire.snap(CGPoint(x: bounds.minX * Self.scale, y: bounds.minY * Self.scale))
        return CGPoint(x: local.x * Self.scale - origin.x + padding,
                       y: local.y * Self.scale - origin.y + padding)
    }

    func artworkBounds(of symbol: KiCadSymbol) -> CGRect {
        let body = CGRect(origin: point(symbol.body.origin),
                          size: CGSize(width: symbol.body.width * Self.scale, height: symbol.body.height * Self.scale))
        let markings = symbol.markings.flatMap { $0 } + symbol.filledMarkings.flatMap { $0 } + symbol.polygon
        let leads = symbol.terminals.flatMap { [endpoint($0), point($0.position), point($0.bodyEnd)] }
        return body.including(markings.map(point)).including(leads)
    }

    func endpoint(_ pin: KiCadSymbol.Terminal) -> CGPoint {
        WorkbenchWire.snap(point(pin.position))
    }
}

/// One schematic placement with multiple symbols sharing the package's terminal IDs.
struct MultiUnitSchematicLayout {
    struct Unit: Identifiable {
        let part: WorkbenchPart
        let symbol: KiCadSymbol
        let origin: CGPoint

        var id: Int { part.unitPlacement!.unit.id }
    }

    let units: [Unit]
    let size: CGSize
    let pins: [Int: CGPoint]

    init(part: WorkbenchPart, kind: MultiUnitChip) {
        let unitParts = kind.allUnits.map { unit in
            let placement = ChipUnitPlacement(kind: kind, packageID: part.chipNumber ?? part.id, unit: unit)
            let unitPart = WorkbenchPart(id: part.id, name: part.name, component: part.component,
                                         unitPlacement: placement, chipNumber: part.chipNumber,
                                         designation: part.referenceBase)
            let symbol = unitPart.librarySymbol!
            return (part: unitPart, symbol: symbol, size: SchematicSymbolGeometry(symbol: symbol, part: unitPart).size)
        }
        let gateSizes = unitParts.prefix(kind.units.count).map(\.size)
        let gateWidth = gateSizes.map(\.width).max()!
        let gateHeight = gateSizes.map(\.height).max()!
        let powerSize = unitParts.last!.size
        let powerY = CGFloat((kind.units.count + 1) / 2) * gateHeight
        size = CGSize(width: 2 * gateWidth, height: powerY + powerSize.height)
        units = unitParts.enumerated().map { index, unit in
            let origin = index == kind.units.count
                ? CGPoint(x: gateWidth - powerSize.width / 2, y: powerY)
                : CGPoint(x: CGFloat(index % 2) * gateWidth, y: CGFloat(index / 2) * gateHeight)
            return Unit(part: unit.part, symbol: unit.symbol, origin: origin)
        }
        pins = Dictionary(uniqueKeysWithValues: units.flatMap { unit in
            let geometry = SchematicSymbolGeometry(symbol: unit.symbol, part: unit.part)
            return unit.symbol.terminals.map { pin in
                let endpoint = geometry.endpoint(pin)
                return (pin.id, CGPoint(x: endpoint.x + unit.origin.x, y: endpoint.y + unit.origin.y))
            }
        })
    }
}

struct SchematicPartGeometry {
    let size: CGSize
    let pins: [Int: CGPoint]

    let packageLayout: MultiUnitSchematicLayout?
    let to92Package: TO92Package?
    let ledPackage: LEDPhysicalPackage?
    let cxoPackage: CXOPhysicalPackage?

    private let originHeight: CGFloat

    init(part: WorkbenchPart, turns: Int, appearance: ComponentAppearance = .schematic) {
        // Keep the original placement pivot for existing CD4070 circuits and DIP artwork.
        let packageKind: MultiUnitChip?
        switch part.component {
        case is CD4011: packageKind = .nand
        case is CD4027: packageKind = .jk
        case let counter as DualCounter where counter.kind == .bcd: packageKind = .dualBCD
        case is CD4070: packageKind = .xor
        case is CD4071B: packageKind = .or
        case is CD4081: packageKind = .and
        case is SN74HC08: packageKind = .hc08
        case let chip as any HCGateChip: packageKind = MultiUnitChip(chip.package)
        case is CD40106: packageKind = .inverter
        default: packageKind = nil
        }
        let wholePackage = part.unitPlacement == nil && part.importedSymbol == nil ? packageKind : nil
        let packageOriginHeight = wholePackage == .xor
            ? part.librarySymbol.map { SchematicSymbolGeometry(symbol: $0, part: part).size.height }
            : nil
        if appearance == .schematic, let wholePackage {
            packageLayout = MultiUnitSchematicLayout(part: part, kind: wholePackage)
        } else {
            packageLayout = nil
        }
        to92Package = appearance == .physicalDIP ? TO92Package(part: part) : nil
        ledPackage = appearance == .physicalDIP && part.component is LED3mm
            ? LEDPhysicalPackage(appearance: part.ledPhysicalAppearance) : nil
        cxoPackage = appearance == .physicalDIP && part.component is CXO_DIP8 ? CXOPhysicalPackage() : nil
        if let cxoPackage {
            size = cxoPackage.size
            pins = cxoPackage.endpoints
            originHeight = SchematicPartGeometry(part: part, turns: turns).size.height
            return
        }
        if let ledPackage {
            size = ledPackage.size
            pins = ledPackage.endpoints
            // Retain the physical placement pivot from the original LED schematic frame.
            originHeight = 12 * WorkbenchWire.gridSpacing
            return
        }
        if let to92Package {
            size = to92Package.size
            pins = to92Package.endpoints
            originHeight = SchematicPartGeometry(part: part, turns: turns).size.height
            return
        }
        if appearance == .physicalDIP, let package = DIPPackage(part: part) {
            size = package.size
            pins = package.endpoints
            originHeight = packageOriginHeight ?? SchematicPartGeometry(part: part, turns: turns).size.height
            return
        }
        if let drawing = part.importedSymbol {
            size = drawing.bounds.size
            originHeight = size.height
            pins = drawing.pins.reduce(into: [:]) { result, pin in
                guard part.pins[pin.id] != nil else { return }
                result[pin.id] = drawing.pinOffset(pin, turns: turns)
            }
            return
        }
        if let packageLayout {
            size = packageLayout.size
            pins = packageLayout.pins
            originHeight = packageOriginHeight ?? size.height
            return
        }
        if let symbol = part.librarySymbol(for: appearance) {
            let geometry = SchematicSymbolGeometry(symbol: symbol, part: part, appearance: appearance)
            size = geometry.size
            pins = Dictionary(uniqueKeysWithValues: symbol.terminals.map { ($0.id, geometry.endpoint($0)) })
        } else {
            let pin: CGPoint
            switch part.component {
            case let source as WorkbenchSwitch:
                size = CGSize(width: 80, height: 40)
                pin = LogicSwitchSymbol.endpoint(showsValue: source.showsValue)
            case let power as WorkbenchPower:
                size = CGSize(width: 60, height: 60)
                pin = PowerRailSymbol.endpoint(for: power.rail)
            case is WorkbenchClock:
                size = CGSize(width: 100, height: 60)
                pin = ClockSourceSymbol.endpoint
            case is WorkbenchLED:
                size = CGSize(width: 40, height: 60)
                pin = LEDIndicatorSymbol.endpoint
            default:
                preconditionFailure("Missing schematic geometry for \(part.name)")
            }
            pins = [1: pin]
        }
        // The axial view has a shorter frame. Retain the schematic placement pivot.
        originHeight = appearance == .physicalDIP && part.axialPackageSymbol != nil
            ? SchematicPartGeometry(part: part, turns: turns).size.height
            : size.height
    }

    /// Artwork and visible leads in world coordinates. The layout frame still owns the rotation pivot.
    func artworkBounds(for part: WorkbenchPart, at position: CGPoint, turns: Int,
                       appearance: ComponentAppearance) -> CGRect? {
        guard let local = localArtworkBounds(for: part, turns: turns, appearance: appearance) else { return nil }
        let margin: CGFloat = 4
        return worldBounds(of: local, at: position, turns: turns, imported: part.importedSymbol != nil)
            .insetBy(dx: -margin, dy: -margin)
    }

    func placementBounds(for part: WorkbenchPart, at position: CGPoint, turns: Int,
                         appearance: ComponentAppearance) -> CGRect {
        artworkBounds(for: part, at: position, turns: turns, appearance: appearance)
            ?? worldBounds(of: CGRect(origin: .zero, size: size), at: position, turns: turns,
                           imported: part.importedSymbol != nil)
    }

    private func worldBounds(of rect: CGRect, at position: CGPoint, turns: Int, imported: Bool) -> CGRect {
        let origin = canvasOrigin(at: position, imported: imported)
        let corners = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)]
        return corners.reduce(CGRect.null) { bounds, point in
            let offset = CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
                .schematicRotated(turns)
            return bounds.union(CGRect(origin: CGPoint(x: origin.x + offset.x, y: origin.y + offset.y), size: .zero))
        }
    }

    private func localArtworkBounds(for part: WorkbenchPart, turns: Int, appearance: ComponentAppearance) -> CGRect? {
        if let ledPackage {
            let body = ledPackage.appearance == .side
                ? ledPackage.lens.boundingRect.union(ledPackage.sideFlange) : ledPackage.lens.boundingRect
            return body.including(pins.values)
        }
        if let to92Package { return to92Package.artworkBounds }
        if let cxoPackage { return cxoPackage.body }
        if appearance == .physicalDIP, let package = DIPPackage(part: part) {
            return package.body.including(pins.values)
        }
        // These views supply their own anchors for bespoke artwork.
        if part.component is RotaryEncoder || part.component is MechanicalSwitch || part.component is SevenSegmentDisplay {
            return nil
        }
        let drawing = part.importedSymbol
        func localPin(_ point: CGPoint) -> CGPoint {
            drawing == nil ? point : CGPoint(x: point.x + size.width / 2, y: point.y + size.height / 2)
        }
        let endpoints = pins.values.map(localPin)
        if let artwork = AxialArtwork(part: part, appearance: appearance), let pin1 = pins[1], let pin2 = pins[2],
           pin1 != pin2 {
            let first = localPin(pin1)
            let dx = pin2.x - pin1.x
            let dy = pin2.y - pin1.y
            let transform = CGAffineTransform(translationX: first.x, y: first.y).rotated(by: atan2(dy, dx))
            return artwork.bodyRect(for: hypot(dx, dy)).applying(transform).including(endpoints)
        }
        if let drawing {
            func point(_ original: CGPoint) -> CGPoint {
                let scaled = CGPoint(x: original.x * drawing.drawingScale, y: original.y * drawing.drawingScale)
                return localPin(drawing.localReflection(scaled, turns: turns))
            }
            let graphics = drawing.graphics.reduce(CGRect.null) { bounds, graphic in
                bounds.union(graphic.path(mapping: point).boundingRect)
            }
            let leadPoints = drawing.pins.filter { pins[$0.id] != nil }.flatMap { [point($0.position), point($0.end)] }
            let bounds = graphics.including(leadPoints).including(endpoints)
            return bounds.isNull ? nil : bounds
        }
        if let packageLayout {
            return packageLayout.units.reduce(CGRect.null) { bounds, unit in
                let geometry = SchematicSymbolGeometry(symbol: unit.symbol, part: unit.part, appearance: appearance)
                let unitBounds = geometry.artworkBounds(of: unit.symbol).offsetBy(dx: unit.origin.x, dy: unit.origin.y)
                return bounds.union(unitBounds)
            }
        }
        if let symbol = part.librarySymbol(for: appearance) {
            let geometry = SchematicSymbolGeometry(symbol: symbol, part: part, appearance: appearance)
            return geometry.artworkBounds(of: symbol)
        }
        return nil
    }

    func canvasOrigin(at position: CGPoint, imported: Bool) -> CGPoint {
        let origin = WorkbenchWire.snap(position)
        if imported { return origin }
        return CGPoint(x: origin.x + 140, y: origin.y + 20 + originHeight / 2)
    }

    func location(of number: Int, at position: CGPoint, turns: Int, imported: Bool) -> CGPoint? {
        guard var offset = pins[number] else { return nil }
        let origin = canvasOrigin(at: position, imported: imported)
        if !imported || to92Package != nil || ledPackage != nil || cxoPackage != nil {
            offset = CGPoint(x: offset.x - size.width / 2, y: offset.y - size.height / 2)
        }
        offset = offset.schematicRotated(turns)
        return CGPoint(x: origin.x + offset.x, y: origin.y + offset.y)
    }
}

extension CGPoint {
    func schematicRotated(_ turns: Int) -> CGPoint {
        switch (turns % 4 + 4) % 4 {
        case 1: CGPoint(x: -y, y: x)
        case 2: CGPoint(x: -x, y: -y)
        case 3: CGPoint(x: y, y: -x)
        default: self
        }
    }
}

extension WorkbenchPart {
    func librarySymbol(for appearance: ComponentAppearance) -> KiCadSymbol? {
        if appearance == .schematic && component is MAN74A { return .man74aSchematic }
        if appearance == .physicalDIP && component is RotaryEncoder { return .rotaryEncoderPhysical }
        if appearance == .physicalDIP, let axialPackageSymbol { return axialPackageSymbol }
        return librarySymbol
    }

    var axialPackageSymbol: KiCadSymbol? {
        switch component {
        case is Resistor: .axialResistor
        case let capacitor as Capacitor:
            capacitor.kind == .polarized ? .axialPolarizedCapacitor : .axialSmallCapacitor
        default: nil
        }
    }

    var librarySymbol: KiCadSymbol? {
        let symbol: KiCadSymbol?
        switch component {
        case let header as PinHeader: symbol = KiCadSymbol.pinHeaders[header.kind]
        case is RotaryEncoder: symbol = KiCadSymbol.rotaryEncoder
        case let device as MechanicalSwitch: symbol = KiCadSymbol.mechanicalSwitches[device.designation]
        case let device as AnalogSwitch: symbol = KiCadSymbol.analogSwitches[device.kind]
        case is CD4078B: symbol = KiCadSymbol.cd4078b
        case is NE555: symbol = KiCadSymbol.ne555
        case is CD4510: symbol = KiCadSymbol.counter
        case is CD4060: symbol = KiCadSymbol.counter4060
        case let driver as SevenSegmentDriver: symbol = KiCadSymbol.displayDrivers[driver.kind]
        case is MAN72A: symbol = KiCadSymbol.man72a
        case is MAN74A: symbol = KiCadSymbol.man74a
        case let transistor as Transistor:
            switch transistor.definition.symbol {
            case .npn2N3904: symbol = KiCadSymbol.npn2N3904
            case .bc547: symbol = KiCadSymbol.bc547
            case .pnp2N3906: symbol = KiCadSymbol.pnp2N3906
            }
        case let capacitor as Capacitor: symbol = KiCadSymbol.capacitors[capacitor.kind]
        case is Resistor: symbol = KiCadSymbol.smallResistor
        case is LED3mm: symbol = KiCadSymbol.led3mm
        case is TwoN7000: symbol = KiCadSymbol.twoN7000
        case is Diode1N4148: symbol = KiCadSymbol.diode1N4148
        case is CXO_DIP8: symbol = KiCadSymbol.oscillatorDIP8
        case is WorkbenchClock, is WorkbenchLED, is WorkbenchSwitch, is WorkbenchPower: return nil
        default:
            if let placement = unitPlacement {
                symbol = KiCadSymbol.chipUnits[placement.kind]?[placement.unit.id]
            } else {
                symbol = CounterChip.kind(of: component).flatMap { KiCadSymbol.additionalCounters[$0] }
            }
        }
        return symbol ?? KiCadSymbol.fallback(pins: pins.values.sorted { $0.number < $1.number })
    }
}

extension EnvironmentValues {
    @Entry var schematicZoom: CGFloat = 1
}

struct SchematicPinButton: View {
    let terminal: WorkbenchTerminal
    let bench: Workbench
    var spacing: CGFloat = 20

    @Environment(\.schematicZoom) private var zoom

    static func hitSize(zoom: CGFloat, spacing: CGFloat) -> CGFloat {
        min(spacing, 16 / zoom)
    }

    var body: some View {
        let selected = bench.selectedTerminal == terminal
        let state = bench.readings[terminal] ?? .highImpedance
        let connected = bench.isTerminalConnected(terminal)
        let target = Self.hitSize(zoom: zoom, spacing: spacing)
        Button {
            bench.select(terminal)
        } label: {
            Color.clear
                .frame(width: target, height: target)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(bench.wiringEnabled)
        .onHover { inside in
            if inside && bench.wiringEnabled {
                bench.hoveredTerminal = terminal
            } else if bench.hoveredTerminal == terminal {
                bench.hoveredTerminal = nil
            }
        }
        .onDisappear {
            if bench.hoveredTerminal == terminal { bench.hoveredTerminal = nil }
        }
        .accessibilityLabel(bench.label(for: terminal))
        .accessibilityValue(state.description)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(bench.label(for: terminal)) · \(state.description)\(connected ? " · Connected" : "")")
    }
}

func schematicPinSpacing(at point: CGPoint, among points: [CGPoint]) -> CGFloat {
    points.lazy.filter { $0 != point }
        .map { max(abs($0.x - point.x), abs($0.y - point.y)) }
        .reduce(20, min)
}

/// The first segment leaves the terminal along the pin axis. Any small
/// source-artwork adjustment stays close to the symbol.
func schematicPinLead(from endpoint: CGPoint, toward original: CGPoint, trim: CGFloat, inward: CGVector) -> [CGPoint] {
    let start = CGPoint(x: endpoint.x + inward.dx * trim, y: endpoint.y + inward.dy * trim)
    let axis = inward.dx != 0 ? CGPoint(x: start.x, y: original.y) : CGPoint(x: original.x, y: start.y)
    return [start, axis]
}

private extension CGRect {
    func including(_ points: some Sequence<CGPoint>) -> CGRect {
        points.reduce(self) { $0.union(CGRect(origin: $1, size: .zero)) }
    }
}
