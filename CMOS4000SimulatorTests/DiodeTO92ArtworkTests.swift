import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import CMOS4000Simulator

@MainActor
struct DiodeTO92ArtworkTests {
    @Test(arguments: TransistorDesignation.allCases)
    func shortLeadsMeetExistingTO92Terminals(designation: TransistorDesignation) throws {
        let transistor = Transistor(designation)
        let part = WorkbenchPart(id: 1, name: "Transistor", component: transistor, unitPlacement: nil, chipNumber: nil)
        let package = try #require(TO92Package(part: part))
        #expect(package.leads.map(\.number) == [1, 2, 3])
        #expect(package.leads.map(\.name) == (designation == .bc547B ? ["C", "B", "E"] : ["E", "B", "C"]))
        #expect(package.artworkBounds.maxY - package.body.maxY == 18)
        #expect(part.componentLetteringValue == designation.rawValue)

        let position = CGPoint(x: 170, y: 200)
        for (number, x) in [(1, 20.0), (2, 40.0), (3, 60.0)] {
            let endpoint = try #require(package.endpoints[number])
            #expect(endpoint == CGPoint(x: x, y: 70))
            let start = package.leadStart(for: endpoint)
            #expect(package.body.contains(start))
            #expect(abs(start.x - package.body.midX) <= abs(endpoint.x - package.body.midX))
            #expect(package.leadPath(to: endpoint).currentPoint == endpoint)
            #expect(package.leadPath(to: endpoint, trim: 2.5).currentPoint == CGPoint(x: x, y: 67.5))
            for turns in 0..<4 {
                let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: .physicalDIP)
                let bounds = geometry.placementBounds(for: part, at: position, turns: turns, appearance: .physicalDIP)
                let location = try #require(geometry.location(of: number, at: position, turns: turns, imported: false))
                let pivot = geometry.canvasOrigin(at: position, imported: false)
                let offset = CGPoint(x: x - 40, y: 30).schematicRotated(turns)
                #expect(location == CGPoint(x: pivot.x + offset.x, y: pivot.y + offset.y))
                #expect(bounds.insetBy(dx: 2, dy: 2).contains(location))
                #expect(bounds.width == (turns.isMultiple(of: 2) ? 52 : 66))
                #expect(bounds.height == (turns.isMultiple(of: 2) ? 66 : 52))
                let labels = ComponentLetteringLayout(bounds: package.artworkBounds, axis: CGPoint(x: 1, y: 0), turns: turns)
                let designation = CGPoint(x: labels.designation.x - package.artworkBounds.midX,
                                          y: labels.designation.y - package.artworkBounds.midY).schematicRotated(turns)
                #expect(turns.isMultiple(of: 2) ? designation.y < 0 : designation.x < 0)
            }
        }
    }

    @Test func diodePolarityAndSchematicStayOnTheExistingTerminals() throws {
        let diode = Diode1N4148()
        let part = WorkbenchPart(id: 1, name: "Diode", component: diode, unitPlacement: nil, chipNumber: nil)
        #expect(part.componentLetteringValue == "1N4148")
        #expect(diode.pins[1]?.name == "K" && diode.pins[2]?.name == "A")
        let symbol = KiCadSymbol.diode1N4148
        #expect(symbol.terminals.first { $0.id == 1 }?.name == "K")
        #expect(symbol.terminals.first { $0.id == 2 }?.name == "A")
        for appearance in ComponentAppearance.allCases {
            for turns in 0..<4 {
                let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                let start = CGPoint(x: 30, y: 40)
                let cathode = try #require(geometry.location(of: 1, at: start, turns: turns, imported: false))
                let anode = try #require(geometry.location(of: 2, at: start, turns: turns, imported: false))
                #expect(CGPoint(x: anode.x - cathode.x, y: anode.y - cathode.y)
                        == CGPoint(x: 60, y: 0).schematicRotated(turns))
                let bounds = geometry.placementBounds(for: part, at: start, turns: turns, appearance: appearance)
                #expect(bounds.contains(cathode) && bounds.contains(anode))
            }
        }
    }

    @Test(arguments: [nil] + TransistorDesignation.allCases.map(Optional.some))
    func independentVisibilityAndArchiveConnections(designation: TransistorDesignation?) throws {
        let bench = Workbench()
        let component: any LogicComponent
        if let designation { component = Transistor(designation) }
        else { component = Diode1N4148() }
        bench.add(designation?.rawValue ?? "1N4148", component: component)
        bench.add("GND", component: WorkbenchPower(.ground))
        let pin = WorkbenchTerminal(partID: 1, pinNumber: 1)
        let ground = WorkbenchTerminal(partID: 2, pinNumber: 1)
        bench.select(pin)
        bench.select(ground)
        #expect(bench.placeNetLabel("DEVICE", at: .terminal(pin)))
        #expect(bench.placeScopeProbe(.pin(pin)))
        let probes = bench.scopeProbes
        let net = try #require(bench.circuitNet(at: pin))
        let wireID = try #require(bench.wires.first?.id)
        #expect(bench.parts[0].labelVisibility == .init())
        for appearance in ComponentAppearance.allCases {
            bench.setComponentAppearance(appearance)
            for visibility in [ComponentLabelVisibility(showsDesignation: false),
                               ComponentLabelVisibility(showsValue: false),
                               ComponentLabelVisibility(showsDesignation: false, showsValue: false)] {
                let previous = bench.parts[0].labelVisibility
                bench.setComponentLabelVisibility(visibility, for: 1)
                #expect(bench.parts[0].labelVisibility == visibility)
                bench.undo()
                #expect(bench.parts[0].labelVisibility == previous)
                bench.redo()
                #expect(bench.parts[0].labelVisibility == visibility)
                #expect(bench.circuitNet(at: pin) === net)
            }
        }
        bench.rotatePart(1, by: 3)
        let hidden = bench.parts[0].labelVisibility
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: CGSize(width: 200, height: 0)).first)
        #expect(bench.parts.last?.labelVisibility == hidden)
        #expect(bench.parts.last?.componentLetteringValue == bench.parts.first?.componentLetteringValue)
        #expect(bench.rotations[copy] == 3)
        bench.undo()
        #expect(bench.parts.count == 2)
        bench.redo()
        #expect(bench.parts.count == 3)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Semiconductors.chipsim")
        try bench.save(to: url)
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: url)), at: url)
        #expect(reopened.parts[0].labelVisibility == hidden && reopened.rotations[1] == 3)
        #expect(reopened.parts.last?.labelVisibility == hidden && reopened.rotations[copy] == 3)
        #expect(reopened.parts[0].componentLetteringValue == bench.parts[0].componentLetteringValue)
        #expect(reopened.scopeProbes == probes && reopened.netLabels == bench.netLabels)
        #expect(reopened.wires.first?.id == wireID && reopened.wires.first?.first == pin)
        #expect(reopened.circuitNet(at: pin) === reopened.circuitNet(at: ground))
    }
}
