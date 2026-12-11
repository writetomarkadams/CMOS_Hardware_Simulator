import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct CapacitorLetteringTests {
    @Test func ceramicMarkingsAndExternalValues() {
        let cases: [(Double, String, String)] = [
            (0.1, "101", "100p"), (1, "102", "1n"), (4.7, "472", "4n7"),
            (10, "103", "10n"), (47, "473", "47n"), (100, "104", "100n"),
            (220, "224", "220n"), (1_000, "105", "1u"), (4_700, "475", "4u7"),
            (1.234, "1n234", "1n234"), (0.012345, "12p345", "12p345"),
            (4.7.nextUp, "4n700000000000001", "4n700000000000001")
        ]
        let capacitor = Capacitor(.small)
        for (value, marking, label) in cases {
            capacitor.setCapacitance(value)
            #expect(CapacitorLettering.value(for: capacitor) == label)
            let part = WorkbenchPart(id: 1, name: "C_Small", component: capacitor,
                                     unitPlacement: nil, chipNumber: nil)
            guard case .smallCapacitor(let printed)? = AxialArtwork(part: part, appearance: .physicalDIP) else {
                Issue.record("Expected ceramic physical artwork")
                continue
            }
            #expect(printed == marking)
        }
    }

    @Test func electrolyticUsesConventionalNotation() {
        let capacitor = Capacitor(.polarized)
        for (value, expected) in [(1.0, "1 µF"), (4.7, "4.7 µF"), (10, "10 µF"), (47, "47 µF"),
                                  (100, "100 µF"), (1_000, "1000 µF")] {
            capacitor.setCapacitance(value)
            #expect(CapacitorLettering.value(for: capacitor) == expected)
        }
    }

    @Test(arguments: CapacitorKind.allCases)
    func archiveRotationAndLabelEditing(kind: CapacitorKind) throws {
        let bench = Workbench()
        let capacitor = Capacitor(kind)
        bench.add(kind.rawValue, component: capacitor)
        bench.add("GND", component: WorkbenchPower(.ground))
        let terminal = WorkbenchTerminal(partID: 1, pinNumber: 1)
        let ground = WorkbenchTerminal(partID: 2, pinNumber: 1)
        bench.select(terminal)
        bench.select(ground)
        #expect(bench.placeNetLabel("CAP", at: .terminal(terminal)))
        #expect(bench.placeScopeProbe(.pin(terminal)))
        let labels = bench.netLabels
        let probes = bench.scopeProbes
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let wires = try encoder.encode(bench.wires)
        for appearance in [ComponentAppearance.schematic, .physicalDIP] {
            bench.setComponentAppearance(appearance)
            let part = bench.parts[0]
            let symbol = try #require(part.librarySymbol(for: appearance))
            let first = try #require(symbol.terminals.first)
            let last = try #require(symbol.terminals.last)
            let axis = CGPoint(x: last.position.x - first.position.x, y: last.position.y - first.position.y)
            for turns in 0..<4 {
                #expect((bench.rotations[1] ?? 0) == turns)
                let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                let position = CGPoint(x: 80, y: 120)
                let start = try #require(geometry.location(of: first.id, at: position, turns: turns, imported: false))
                let stop = try #require(geometry.location(of: last.id, at: position, turns: turns, imported: false))
                let visibleAxis = axis.schematicRotated(turns)
                let vertical = abs(visibleAxis.y) > abs(visibleAxis.x)
                #expect((start.x == stop.x) == vertical)
                #expect(start != stop)
                let lettering = ComponentLetteringLayout(center: .zero, axis: axis, bodyHalfThickness: 10, turns: turns)
                #expect(lettering.designation.schematicRotated(turns) == (vertical ? CGPoint(x: -20, y: 0) : CGPoint(x: 0, y: -20)))
                #expect(lettering.value.schematicRotated(turns) == (vertical ? CGPoint(x: 20, y: 0) : CGPoint(x: 0, y: 20)))
                #expect(lettering.localTextAngle + Double(turns * 90) == (vertical ? -90 : 0))
                bench.rotatePart(1, by: 1)
            }
        }
        #expect(bench.parts[0].labelVisibility == .init())
        let net = try #require(bench.circuitNet(at: terminal))
        for (designation, value) in [(false, true), (true, false), (false, false)] {
            let previous = bench.parts[0].labelVisibility
            let visibility = ComponentLabelVisibility(showsDesignation: designation, showsValue: value)
            bench.setComponentLabelVisibility(visibility, for: 1)
            #expect(bench.parts[0].labelVisibility == visibility)
            bench.undo()
            #expect(bench.parts[0].labelVisibility == previous)
            bench.redo()
            #expect(bench.parts[0].labelVisibility == visibility)
            #expect(bench.circuitNet(at: terminal) === net)
        }

        let previousValue = capacitor.value
        bench.setCapacitance(4.7, for: capacitor)
        #expect(CapacitorLettering.value(for: capacitor) == (kind == .small ? "4n7" : "4.7 µF"))
        bench.undo()
        #expect(capacitor.value == previousValue)
        bench.redo()
        #expect(capacitor.value == 4.7)
        bench.rotatePart(1, by: 3)
        let visibility = bench.parts[0].labelVisibility
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: CGSize(width: 160, height: 0)).first)
        let copied = try #require(bench.parts.first { $0.id == copy })
        let copiedCapacitor = try #require(copied.component as? Capacitor)
        #expect(copiedCapacitor !== capacitor && copiedCapacitor.value == 4.7)
        #expect(copied.labelVisibility == visibility && bench.rotations[copy] == 3)
        #expect((try encoder.encode(bench.wires)) == wires)
        #expect(bench.netLabels.filter { $0.terminal == terminal } == labels)
        #expect(bench.netLabels.contains { $0.terminal == WorkbenchTerminal(partID: copy, pinNumber: 1) && $0.name == "CAP" })
        #expect(bench.scopeProbes == probes)
        #expect(bench.circuitNet(at: terminal) === bench.circuitNet(at: ground))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Capacitor.chipsim")
        try bench.save(to: url)
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: url)), at: url)
        #expect(reopened.parts[0].labelVisibility == visibility && reopened.rotations[1] == 3)
        #expect((reopened.parts[0].component as? Capacitor)?.value == 4.7)
        #expect((try encoder.encode(reopened.wires)) == wires && reopened.netLabels == bench.netLabels && reopened.scopeProbes == probes)
        #expect(reopened.circuitNet(at: terminal) === reopened.circuitNet(at: ground))
    }
}
