import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct TwoPinPlacementTests {
    private let origin = CGPoint(x: 200, y: 200)
    private let staging = CGPoint(x: 400, y: 400)
    private let drop = CGSize(width: -200, height: -200)

    private func pin(_ part: Int, _ number: Int = 1) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: part, pinNumber: number)
    }

    private func wire(_ bench: Workbench, _ a: WorkbenchTerminal, _ b: WorkbenchTerminal) {
        bench.select(a)
        bench.addBend(at: CGPoint(x: 100, y: 100))
        bench.select(b)
    }

    private func fixture(_ component: any LogicComponent, turns: Int,
                         appearance: ComponentAppearance) -> (Workbench, Int) {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.placeNewPart(2, at: CGPoint(x: 600, y: 20))
        bench.add("Original", component: component)
        bench.placeNewPart(3, at: origin)
        bench.rotatePart(3, by: turns)
        bench.newWireColour = .blue
        wire(bench, pin(1), pin(3))
        bench.newWireColour = .red
        wire(bench, pin(3, 2), pin(2))
        bench.removePart(3)
        bench.add("Replacement", component: component)
        let id = bench.parts.last!.id
        bench.placeNewPart(id, at: staging)
        bench.rotatePart(id, by: turns)
        return (bench, id)
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func capacitorAndLEDReplacement(appearance: ComponentAppearance) throws {
        for (part, turns) in [(Capacitor(.small) as any LogicComponent, 0),
                              (Capacitor(.polarized), 1), (LED3mm(), 2)] {
            let (bench, id) = fixture(part, turns: turns, appearance: appearance)
            let before = bench.wires
            let loose = bench.junctions
            let preview = bench.placementMovement(of: [id], by: drop, zoom: 2)
            #expect(preview.snap?.targets.count == 2)
            #expect(bench.junctions == loose)
            bench.finishPlacement(of: [id], by: drop, zoom: 2)
            #expect(bench.positions[id] == origin)
            #expect(bench.junctions.isEmpty)
            #expect(bench.wires.map(\.id) == before.map(\.id))
            #expect(bench.wires.map(\.colour) == before.map(\.colour))
            #expect(bench.wires.map(\.bends) == before.map(\.bends))
            #expect(bench.wires[0].second == pin(id))
            #expect(bench.wires[1].first == pin(id, 2))
            #expect(bench.circuitNet(at: pin(id)) !== bench.circuitNet(at: pin(id, 2)))

            let reopened = Workbench(timeSource: { 0 })
            let data = try WorkbenchArchive(bench: bench).encoded()
            try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: data))
            #expect(reopened.wires[0].second == pin(id))
            #expect(reopened.wires[1].first == pin(id, 2))
            #expect(reopened.rotations[id, default: 0] == turns)
            bench.undo()
            #expect(bench.positions[id] == staging)
            #expect(bench.junctions == loose)
            bench.redo()
            #expect(bench.junctions.isEmpty)
            #expect(bench.wires[1].first == pin(id, 2))
        }
    }

    @Test func toleranceFollowsScreenZoomAndFallsBackToGridPlacement() {
        let (bench, id) = fixture(Resistor(), turns: 0, appearance: .schematic)
        let near = CGSize(width: drop.width + 5, height: drop.height)
        #expect(bench.placementMovement(of: [id], by: near, zoom: 1).snap != nil)
        #expect(bench.placementMovement(of: [id], by: near, zoom: 2).snap == nil)
        let far = CGSize(width: drop.width + 20, height: drop.height)
        bench.finishPlacement(of: [id], by: far, zoom: 0.25)
        #expect(bench.positions[id] == CGPoint(x: 220, y: 200))
        #expect(bench.junctions.count == 2)
    }

    @Test func ambiguousLeavesAndConnectedJunctionAreRefused() {
        let (bench, id) = fixture(Diode1N4148(), turns: 0, appearance: .physicalDIP)
        bench.add("Other diode", component: Diode1N4148())
        let other = bench.parts.last!.id
        bench.placeNewPart(other, at: origin)
        wire(bench, pin(1), pin(other))
        bench.removePart(other)
        #expect(bench.junctions.count == 3)
        #expect(bench.placementMovement(of: [id], by: drop, zoom: 1).snap == nil)

        let (branchBench, branchID) = fixture(Resistor(), turns: 1, appearance: .schematic)
        let junction = branchBench.wires[0].second
        wire(branchBench, pin(2), junction)
        let branchPosition = branchBench.junctions[junction.pinNumber]
        let preview = branchBench.placementMovement(of: [branchID], by: drop, zoom: 1)
        #expect(preview.snap?.targets.count == 1)
        #expect(preview.snap?.targets.first != branchPosition)
    }

    @Test func occupiedPinsAndSameNetLeavesAreRefused() {
        let (bench, id) = fixture(Resistor(), turns: 0, appearance: .schematic)
        bench.add("Occupied", component: Resistor())
        let other = bench.parts.last!.id
        bench.placeNewPart(other, at: origin)
        wire(bench, pin(1), pin(other))
        #expect(bench.placementMovement(of: [id], by: drop, zoom: 1).snap == nil)
        let freePinTarget = bench.junctions[bench.wires[1].first.pinNumber]
        let preview = bench.placementMovement(of: [other], by: .zero, zoom: 1)
        #expect(preview.snap?.targets.count == 1)
        #expect(preview.snap?.targets.first == freePinTarget)
        bench.removePart(other)
        // Undo the removal, connection, insertion, then join the two carrier nets.
        bench.undo()
        bench.undo()
        bench.undo()
        wire(bench, pin(1), pin(2))
        #expect(bench.placementMovement(of: [id], by: drop, zoom: 1).snap == nil)
    }
}
