import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct SinglePinPlacementTests {
    private func pin(_ part: Int, _ number: Int = 1) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: part, pinNumber: number)
    }

    private func location(_ terminal: WorkbenchTerminal, in bench: Workbench) throws -> CGPoint {
        let part = try #require(bench.parts.first { $0.id == terminal.partID })
        let turns = bench.rotations[part.id, default: 0]
        let origin = try #require(bench.positions[part.id])
        let layout = SchematicPartGeometry(part: part, turns: turns, appearance: bench.componentAppearance)
        return try #require(layout.location(of: terminal.pinNumber, at: origin, turns: turns,
                                           imported: part.importedSymbol != nil))
    }

    private func drag(_ source: WorkbenchTerminal, to target: CGPoint, in bench: Workbench) throws -> CGSize {
        let point = try location(source, in: bench)
        return CGSize(width: target.x - point.x + 2, height: target.y - point.y)
    }

    private func connect(_ a: WorkbenchTerminal, _ b: WorkbenchTerminal, in bench: Workbench) {
        bench.select(a)
        bench.addBend(at: CGPoint(x: 80, y: 150))
        bench.select(b)
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func resistorToTransistorBaseAndRoundTrip(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        bench.add("2N3904", component: Transistor(.twoN3904))
        bench.placeNewPart(1, at: CGPoint(x: 500, y: 400))
        bench.add("Resistor", component: Resistor())
        bench.placeNewPart(2, at: CGPoint(x: 200, y: 200))
        let base = pin(1, 2), source = pin(2)
        let target = try location(base, in: bench)
        let translation = try drag(source, to: target, in: bench)
        let preview = bench.placementMovement(of: [2], by: translation, zoom: 2)
        #expect(preview.snap?.targets == [target])
        #expect(bench.wires.isEmpty)
        bench.finishPlacement(of: [2], by: translation, zoom: 2)
        let wire = try #require(bench.wires.first)
        #expect(wire.first == source && wire.second == base)
        #expect(try location(source, in: bench) == target)
        let net = try #require(bench.circuitNet(at: source))
        #expect(net === bench.circuitNet(at: base))
        #expect(bench.circuitNet(at: pin(2, 2)) == nil)
        #expect(bench.placementMovement(of: [2], by: .zero, zoom: 2).snap == nil)

        let archived = try WorkbenchArchive(bench: bench).encoded()
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: archived))
        #expect(reopened.wires.first?.id == wire.id)
        #expect(reopened.wires.first?.sourceRoute == .pinAttachment)
        let reopenedNet = try #require(reopened.circuitNet(at: source))
        #expect(reopenedNet === reopened.circuitNet(at: base))
        reopened.moveParts(reopened.movement(of: [2], by: CGSize(width: 80, height: 60)))
        let separated = try location(source, in: reopened)
        #expect(wire.isDrawn(from: separated, to: target))
        #expect(reopened.circuitNet(at: source) === reopenedNet)

        bench.undo()
        #expect(bench.wires.isEmpty)
        #expect(bench.positions[2] == CGPoint(x: 200, y: 200))
        bench.redo()
        #expect(bench.wires.first?.id == wire.id)
        #expect(try location(source, in: bench) == target)
    }

    @Test func partiallyWiredVerticalResistorToLooseEnd() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.placeNewPart(2, at: CGPoint(x: 700, y: 100))
        bench.add("Original", component: Resistor())
        bench.placeNewPart(3, at: CGPoint(x: 600, y: 400))
        connect(pin(3), pin(2), in: bench)
        bench.removePart(3)
        let loose = try #require(bench.wires.first?.first)
        let target = try #require(bench.junctions[loose.pinNumber])
        bench.add("Replacement", component: Resistor())
        let id = try #require(bench.parts.last?.id)
        bench.placeNewPart(id, at: CGPoint(x: 240, y: 240))
        bench.rotatePart(id, by: 1)
        bench.newWireColour = .blue
        connect(pin(1), pin(id), in: bench)
        let prior = bench.wires

        let free = pin(id, 2)
        let translation = try drag(free, to: target, in: bench)
        #expect(bench.placementMovement(of: [id], by: translation, zoom: 2).snap?.targets == [target])
        bench.finishPlacement(of: [id], by: translation, zoom: 2)
        #expect(bench.wires[0].first == free)
        #expect(bench.wires[1].first == prior[1].first && bench.wires[1].second == prior[1].second)
        #expect(bench.wires.map(\.id) == prior.map(\.id))
        #expect(bench.wires.map(\.colour) == prior.map(\.colour))
        #expect(bench.wires.map(\.bends) == prior.map(\.bends))
        #expect(bench.junctions.isEmpty)
        #expect(bench.rotations[id] == 1)
        #expect(try location(free, in: bench) == target)
        #expect(bench.circuitNet(at: pin(id)) !== bench.circuitNet(at: free))
        bench.undo()
        #expect(bench.wires[0].first == loose && bench.junctions[loose.pinNumber] == target)
        #expect(bench.wires[1].second == pin(id))
        bench.redo()
        #expect(bench.wires[0].first == free && bench.junctions.isEmpty)
    }

    @Test func diodeAndCapacitorToICWithOptionSuppression() throws {
        for (component, turns, number) in [(Diode1N4148() as any LogicComponent, 0, 1),
                                            (Capacitor(.polarized), 1, 2)] {
            let bench = Workbench(timeSource: { 0 })
            bench.add("CD4510", component: CD4510())
            bench.placeNewPart(1, at: CGPoint(x: 550, y: 450))
            bench.add("Part", component: component)
            bench.placeNewPart(2, at: CGPoint(x: 200, y: 200))
            if turns != 0 { bench.rotatePart(2, by: turns) }
            let clock = pin(1, 15), source = pin(2, number)
            let target = try location(clock, in: bench)
            let translation = try drag(source, to: target, in: bench)
            #expect(bench.placementMovement(of: [2], by: translation, zoom: 4).snap?.targets == [target])
            #expect(bench.placementMovement(of: [2], by: translation, zoom: 4, snappingEnabled: false).snap == nil)
            bench.finishPlacement(of: [2], by: translation, zoom: 4, snappingEnabled: false)
            #expect(bench.wires.isEmpty)
            bench.undo()
            bench.finishPlacement(of: [2], by: translation, zoom: 4)
            #expect(bench.wires.count == 1 && bench.wires.first?.first == source && bench.wires.first?.second == clock)
            #expect(bench.rotations[2, default: 0] == turns)
        }
    }

    @Test func alignedPairWinsOverExtraSingleAndAmbiguousSinglesFallBack() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Resistor", component: Resistor())
        bench.placeNewPart(1, at: CGPoint(x: 250, y: 200))
        let p1 = try location(pin(1), in: bench), p2 = try location(pin(1, 2), in: bench)
        // Place three independent pins at the two translated resistor pins and
        // one grid step above the first match.
        for (index, point) in [p1, p2, CGPoint(x: p1.x, y: p1.y - 10)].enumerated() {
            bench.add("Input", component: WorkbenchSwitch(showsValue: true))
            let id = index + 2
            let start = CGPoint(x: 200, y: 200)
            bench.placeNewPart(id, at: start)
            let current = try location(pin(id), in: bench)
            bench.placeNewPart(id, at: CGPoint(x: start.x + point.x + 300 - current.x,
                                               y: start.y + point.y + 200 - current.y))
        }
        let translation = CGSize(width: 300, height: 200)
        #expect(bench.placementMovement(of: [1], by: translation, zoom: 0.5).snap?.targets.count == 2)
        bench.removePart(3)
        #expect(bench.placementMovement(of: [1], by: translation, zoom: 0.5).snap == nil)
        bench.finishPlacement(of: [1], by: translation, zoom: 0.5)
        #expect(bench.wires.isEmpty)
        #expect(bench.positions[1] == CGPoint(x: 550, y: 400))
    }
}
