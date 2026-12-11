import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ComponentBoundsTests {
    @Test func artworkFitsTerminalsAndRotatesAboutExistingPivot() throws {
        let bench = Workbench()
        let components: [(String, any LogicComponent)] = [
            ("Resistor", Resistor()), ("C_Small", Capacitor(.small)),
            ("C_Polarized", Capacitor(.polarized)), ("LED_D3.0mm", LED3mm()),
            ("LED_D3.0mm", LED3mm()), ("1N4148", Diode1N4148()),
            ("2N3904", Transistor(.twoN3904)), ("NE555", NE555()), ("CD4070", CD4070())
        ]
        for (name, component) in components { bench.add(name, component: component) }
        bench.setLEDPhysicalAppearance(.top, for: 4)
        bench.addUnit(MultiUnitChip.nand.units[1], kind: .nand)
        let position = CGPoint(x: 120, y: 80)
        for appearance in ComponentAppearance.allCases {
            for part in bench.parts {
                let unrotated = SchematicPartGeometry(part: part, turns: 0, appearance: appearance)
                let base = try #require(unrotated.artworkBounds(for: part, at: position, turns: 0, appearance: appearance))
                let pivot = unrotated.canvasOrigin(at: position, imported: false)
                let center = CGPoint(x: base.midX - pivot.x, y: base.midY - pivot.y)
                #expect(base.width * base.height < unrotated.size.width * unrotated.size.height, "\(part.name)")
                for turns in 0..<4 {
                    let layout = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                    let bounds = layout.placementBounds(for: part, at: position, turns: turns, appearance: appearance)
                    let offset = center.schematicRotated(turns)
                    #expect(abs(bounds.midX - pivot.x - offset.x) < 0.001)
                    #expect(abs(bounds.midY - pivot.y - offset.y) < 0.001)
                    #expect(abs(bounds.width - (turns.isMultiple(of: 2) ? base.width : base.height)) < 0.001)
                    #expect(abs(bounds.height - (turns.isMultiple(of: 2) ? base.height : base.width)) < 0.001)
                    for pin in layout.pins.keys {
                        let expected = try #require(layout.location(of: pin, at: position, turns: turns, imported: false))
                        #expect(bounds.insetBy(dx: 2, dy: 2).contains(expected), "\(part.name) pin \(pin)")
                    }
                }
            }
        }
    }

    @Test func adjacentPhysicalOutlinesLeaveAGapAtEveryZoom() throws {
        let bench = Workbench()
        bench.add("Resistor", component: Resistor())
        bench.add("C_Small", component: Capacitor(.small))
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.setLEDPhysicalAppearance(.top, for: 3)
        let appearance = ComponentAppearance.physicalDIP
        let positions = [CGPoint(x: 20, y: 80), CGPoint(x: 90, y: 80), CGPoint(x: 170, y: 60)]
        let selected = zip(bench.parts, positions).map { part, position in
            SchematicPartGeometry(part: part, turns: 0, appearance: appearance)
                .placementBounds(for: part, at: position, turns: 0, appearance: appearance)
        }
        #expect(selected.map(\.width) == [68, 68, 88])
        #expect(selected[0].height == 24 && selected[1].height == 24)
        for scale: CGFloat in [0.5, 1, 2, 4] {
            var viewport = WorkbenchViewport()
            viewport.zoom(to: scale, around: CGPoint(x: 140, y: 220))
            for (left, right) in zip(selected, selected.dropFirst()) {
                let gapEnd = viewport.screenPoint(at: CGPoint(x: right.minX, y: right.midY))
                let gapStart = viewport.screenPoint(at: CGPoint(x: left.maxX, y: right.midY))
                #expect(gapEnd.x - gapStart.x >= 2 * scale)
                let gapMiddle = viewport.worldPoint(at: CGPoint(x: (gapEnd.x + gapStart.x) / 2, y: gapEnd.y))
                let marquee = CGRect(x: gapMiddle.x - 0.25, y: gapMiddle.y - 1, width: 0.5, height: 2)
                #expect(selected.allSatisfy { !$0.intersects(marquee) })
            }
        }
    }

    @Test func copiedGroupKeepsRelativePlacementAndSinglePreviewCanRotate() throws {
        let bench = Workbench()
        bench.add("Resistor", component: Resistor())
        bench.placeNewPart(1, at: CGPoint(x: 30, y: 100))
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.placeNewPart(2, at: CGPoint(x: 110, y: 80))
        bench.setLEDPhysicalAppearance(.top, for: 2)
        bench.rotatePart(2, by: 2)
        let first = WorkbenchTerminal(partID: 1, pinNumber: 2)
        let second = WorkbenchTerminal(partID: 2, pinNumber: 2)
        bench.select(first)
        bench.select(second)
        #expect(bench.placeNetLabel("ANODE", at: .terminal(second)))
        #expect(bench.placeScopeProbe(.pin(second)))
        let probes = bench.scopeProbes
        let group = try bench.copyParts([1, 2])
        let pasted = try bench.pasteParts(group, by: CGSize(width: 200, height: 140)).sorted()
        #expect(pasted.count == 2)
        for (source, copy) in zip([1, 2], pasted) {
            let original = try #require(bench.positions[source])
            #expect(bench.positions[copy] == CGPoint(x: original.x + 200, y: original.y + 140))
            #expect(bench.rotations[copy] == bench.rotations[source])
        }
        #expect(bench.wires.count == 2)
        #expect(bench.scopeProbes == probes)
        #expect(bench.circuitNet(at: first) === bench.circuitNet(at: second))
        bench.undo()
        #expect(bench.parts.count == 2 && bench.wires.count == 1)
        bench.redo()
        #expect(bench.parts.count == 4 && bench.wires.count == 2)
        let single = try bench.copyParts([2])
        let id = try #require(bench.pasteParts(single, by: CGSize(width: 0, height: 280), singlePartRotation: 3).first)
        #expect(bench.rotations[2] == 2 && bench.rotations[id] == 3)
        #expect(bench.parts.last?.ledPhysicalAppearance == .top)
        bench.rotatePart(id, by: 1)
        #expect(bench.rotations[id] == 0)
        bench.undo()
        #expect(bench.rotations[id] == 3)
        let data = try WorkbenchArchive(bench: bench).encoded()
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: data))
        #expect(reopened.rotations[id] == 3)
        #expect(reopened.scopeProbes == probes)
    }
}
