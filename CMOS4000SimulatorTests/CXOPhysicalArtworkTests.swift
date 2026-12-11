import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct CXOPhysicalArtworkTests {
    private let physical = ComponentAppearance.physicalDIP

    private func terminal(_ part: Int, _ pin: Int) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: part, pinNumber: pin)
    }

    @Test func physicalPinsAndBoundsPreserveTheSchematicPivot() throws {
        let oscillator = CXO_DIP8()
        let part = WorkbenchPart(id: 1, name: "CXO_DIP8", component: oscillator,
                                 unitPlacement: nil, chipNumber: nil, designation: "X1")
        let position = CGPoint(x: 200, y: 230)
        let offsets: [Int: CGPoint] = [
            1: CGPoint(x: -40, y: -40), 4: CGPoint(x: -40, y: 40),
            5: CGPoint(x: 40, y: 40), 8: CGPoint(x: 40, y: -40)
        ]
        #expect(oscillator.pins.keys.sorted().compactMap { oscillator.pins[$0]?.name } == ["EN", "GND", "OUT", "VCC"])
        let cd4060 = WorkbenchPart(id: 2, name: "CD4060", component: CD4060(), unitPlacement: nil, chipNumber: 1)
        let dip = try #require(DIPPackage(part: cd4060))
        for turns in 0..<4 {
            let schematic = SchematicPartGeometry(part: part, turns: turns)
            let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: physical)
            let package = try #require(geometry.cxoPackage)
            let bounds = geometry.placementBounds(for: part, at: position, turns: turns, appearance: physical)
            let pivot = geometry.canvasOrigin(at: position, imported: false)
            #expect(pivot == schematic.canvasOrigin(at: position, imported: false))
            #expect(schematic.cxoPackage == nil)
            #expect(schematic.pins == [1: CGPoint(x: 20, y: 100), 4: CGPoint(x: 120, y: 180),
                                      5: CGPoint(x: 220, y: 100), 8: CGPoint(x: 120, y: 20)])
            #expect(Set(geometry.pins.keys) == Set(offsets.keys))
            #expect(package.body.width == package.body.height)
            #expect(abs(package.body.width / dip.body.height - 0.6) < 0.02)
            #expect(bounds.size == CGSize(width: 128, height: 128))
            for (pin, offset) in offsets {
                let point = try #require(geometry.location(of: pin, at: position, turns: turns, imported: false))
                let rotated = offset.schematicRotated(turns)
                #expect(point == CGPoint(x: pivot.x + rotated.x, y: pivot.y + rotated.y))
                #expect(WorkbenchWire.snap(point) == point)
                #expect(bounds.contains(point))
                let labelPoint = try #require(package.pinLabelPosition(for: pin, turns: turns))
                let localPin = try #require(package.endpoints[pin])
                let separation = CGPoint(x: labelPoint.x - localPin.x, y: labelPoint.y - localPin.y)
                    .schematicRotated(turns)
                #expect(separation == CGPoint(x: 0, y: rotated.y < 0 ? 13 : -13))
            }
            let label = ComponentLetteringLayout(uprightIn: package.body, turns: turns)
            let offset = CGPoint(x: label.designation.x - package.body.midX, y: label.designation.y - package.body.midY)
            #expect(offset.schematicRotated(turns) == CGPoint(x: 0, y: -69))
            #expect(label.localTextAngle + Double(turns * 90) == 0)
            let outward = NetLabelDirection.pin(1, on: part, appearance: physical, turns: turns)
            #expect(outward == [.left, .up, .right, .down][turns])
            let badge = NetLabelGeometry(direction: outward, row: 0, terminalInset: CXOPhysicalPackage.terminalInset)
            #expect(hypot(badge.badgePoint.x, badge.badgePoint.y) == 32)
        }
    }

    @Test func markingFollowsTheFrequencyAndIndependentVisibility() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        let source = CXO_DIP8()
        bench.add("CXO_DIP8", component: source)
        let cases: [(Double, ClockFrequencyUnit, String)] = [
            (0.001, .kilohertz, "1 Hz"), (32.768, .kilohertz, "32.768\nkHz"),
            (1, .megahertz, "1 MHz"), (4, .megahertz, "4 MHz"), (50, .megahertz, "50 MHz")
        ]
        for (value, unit, expected) in cases {
            bench.setClockFrequency(.init(value: value, unit: unit), for: 1)
            let expected = expected.replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".")
            #expect(CXOPhysicalView.frequencyMarking(bench.clockFrequency(for: 1, source: source)) == expected)
        }
        #expect(bench.parts[0].labelVisibility == .init())
        bench.setComponentLabelVisibility(.init(showsDesignation: false), for: 1)
        #expect(!bench.parts[0].labelVisibility.showsDesignation && bench.parts[0].labelVisibility.showsValue)
        bench.setComponentLabelVisibility(.init(showsValue: false), for: 1)
        #expect(bench.parts[0].labelVisibility.showsDesignation && !bench.parts[0].labelVisibility.showsValue)
        bench.undo()
        #expect(!bench.parts[0].labelVisibility.showsDesignation && bench.parts[0].labelVisibility.showsValue)
        bench.redo()
        #expect(!bench.parts[0].labelVisibility.showsValue)
        #expect(CXOPhysicalView.frequencyMarking(bench.clockFrequency(for: 1, source: source)) == "50 MHz")
    }

    @Test func wiresLabelsAndProbesFollowPinsThroughPlacementAndReopen() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.add("CXO_DIP8", component: CXO_DIP8())
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.placeNewPart(1, at: CGPoint(x: 250, y: 180))
        bench.placeNewPart(2, at: CGPoint(x: 280, y: 350))
        let groundPin = terminal(1, 4)
        let supply = terminal(2, 1)
        bench.select(groundPin)
        bench.addBend(at: CGPoint(x: 300, y: 330))
        bench.select(supply)
        #expect(bench.placeNetLabel("OSC_GND", at: .terminal(groundPin)))
        #expect(bench.placeScopeProbe(.pin(groundPin)))
        bench.setClockFrequency(.init(value: 32.768, unit: .kilohertz), for: 1)
        let net = try #require(bench.circuitNet(at: groundPin))
        let wire = try #require(bench.wires.first)
        let labels = bench.netLabels
        let probes = bench.scopeProbes
        let position = try #require(bench.positions[1])
        for appearance in ComponentAppearance.allCases {
            bench.setComponentAppearance(appearance)
            for turns in 0..<4 {
                let geometry = SchematicPartGeometry(part: bench.parts[0], turns: turns, appearance: appearance)
                let endpoint = try #require(geometry.location(of: 4, at: position, turns: turns, imported: false))
                let route = wire.route(from: endpoint, to: CGPoint(x: 420, y: 400))
                #expect(route.first == endpoint)
                #expect(bench.circuitNet(at: groundPin) === net)
                #expect(bench.netLabels == labels && bench.scopeProbes == probes)
                #expect(bench.wires.first?.bends == wire.bends)
                bench.rotatePart(1, by: 1)
            }
        }
        bench.rotatePart(1, by: 1)
        bench.setComponentLabelVisibility(.init(showsDesignation: false, showsValue: false), for: 1)
        let duplicates = try bench.pasteParts(bench.copyParts([1, 2]), by: CGSize(width: 240, height: 0))
        let copied = try #require(bench.parts.first { duplicates.contains($0.id) && $0.component is CXO_DIP8 })
        #expect(bench.rotations[copied.id] == 1)
        #expect(copied.labelVisibility == .init(showsDesignation: false, showsValue: false))
        #expect(bench.netLabels.contains { $0.terminal == terminal(copied.id, 4) })
        bench.undo()
        #expect(bench.parts.count == 2)
        bench.redo()
        #expect(bench.parts.count == 4)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".chipsim")
        defer { try? FileManager.default.removeItem(at: url) }
        try bench.save(to: url)
        let archive = try JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: url))
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(archive, at: url)
        #expect(reopened.netLabels == bench.netLabels && reopened.scopeProbes == probes)
        #expect(reopened.parts.first?.labelVisibility == copied.labelVisibility)
        #expect(reopened.clockFrequencies[copied.id] == .init(value: 32.768, unit: .kilohertz))
        #expect(reopened.circuitNet(at: groundPin) === reopened.circuitNet(at: supply))
        #expect(reopened.wires.first?.bends == wire.bends)
        #expect(reopened.componentAppearance == physical)
    }

    @Test func importedOscillatorRetainsItsSchematicAndUsesPhysicalPinPositions() throws {
        let library = """
        (symbol "Oscillator:CXO_DIP8"
          (pin input line (at -12.7 0 0) (length 5.08) (name "EN") (number "1"))
          (pin power_in line (at 0 -10.16 90) (length 5.08) (name "GND") (number "4"))
          (pin output line (at 12.7 0 180) (length 5.08) (name "OUT") (number "5"))
          (pin power_in line (at 0 10.16 270) (length 5.08) (name "VCC") (number "8")))
        """
        let elements = try #require(KiCadExpression.parse(library)).children
        let imported = ImportedSymbol(elements: elements, value: "CXO_DIP8", fields: [])
        let part = WorkbenchPart(id: 2, name: "CXO_DIP8", component: CXO_DIP8(), unitPlacement: nil,
                                 chipNumber: nil, importedReference: "Y1", importedSymbol: imported)
        let position = CGPoint(x: 300, y: 320)
        let schema = SchematicPartGeometry(part: part, turns: 0)
        let can = SchematicPartGeometry(part: part, turns: 0, appearance: physical)
        #expect(schema.location(of: 1, at: position, turns: 0, imported: true) == CGPoint(x: 220, y: 320))
        #expect(can.location(of: 1, at: position, turns: 0, imported: true) == CGPoint(x: 260, y: 280))
        #expect(can.location(of: 4, at: position, turns: 0, imported: true) == CGPoint(x: 260, y: 360))
        #expect(can.location(of: 5, at: position, turns: 0, imported: true) == CGPoint(x: 340, y: 360))
        #expect(can.location(of: 8, at: position, turns: 0, imported: true) == CGPoint(x: 340, y: 280))
    }
}
