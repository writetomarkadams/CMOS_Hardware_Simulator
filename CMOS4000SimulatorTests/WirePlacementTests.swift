import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct WirePlacementTests {
    private func pin(_ part: Int, _ number: Int = 1) -> WorkbenchTerminal {
        .init(partID: part, pinNumber: number)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func location(_ terminal: WorkbenchTerminal, in bench: Workbench) throws -> CGPoint {
        if terminal.isJunction { return try #require(bench.junctions[terminal.pinNumber]) }
        let part = try #require(bench.parts.first { $0.id == terminal.partID })
        let rotation = bench.rotations[part.id, default: 0]
        let layout = SchematicPartGeometry(part: part, turns: rotation, appearance: bench.componentAppearance)
        return try #require(layout.location(of: terminal.pinNumber, at: bench.positions[part.id] ?? point(20, 20),
                                           turns: rotation, imported: false))
    }

    @discardableResult
    private func add(_ component: any LogicComponent, in bench: Workbench, at position: CGPoint) -> Int {
        bench.add("Part", component: component)
        let id = bench.parts.last!.id
        bench.placeNewPart(id, at: position)
        return id
    }

    private func input(at target: CGPoint, in bench: Workbench) throws -> WorkbenchTerminal {
        let origin = point(40, 40)
        let id = add(WorkbenchSwitch(showsValue: true), in: bench, at: origin)
        let terminal = pin(id)
        let current = try location(terminal, in: bench)
        bench.placeNewPart(id, at: point(origin.x + target.x - current.x, origin.y + target.y - current.y))
        return terminal
    }

    private func wire(_ a: WorkbenchTerminal, _ b: WorkbenchTerminal, in bench: Workbench, via bends: [CGPoint] = []) {
        bench.select(a)
        for bend in bends { bench.addBend(at: bend) }
        bench.select(b)
    }

    private func drag(_ source: WorkbenchTerminal, to target: CGPoint, in bench: Workbench) throws -> CGSize {
        let start = try location(source, in: bench)
        return CGSize(width: target.x - start.x + 2, height: target.y - start.y)
    }

    @Test(arguments: [false, true])
    func resistorSplitsRouteAndPreservesProbes(vertical: Bool) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(vertical ? .physicalDIP : .schematic)
        func axis(_ x: CGFloat, _ y: CGFloat) -> CGPoint { vertical ? point(y, x) : point(x, y) }
        let a = try input(at: axis(180, 300), in: bench)
        let b = try input(at: axis(580, 400), in: bench)
        bench.newWireColour = .violet
        let corner = axis(580, 300)
        wire(a, b, in: bench, via: [corner])
        let original = try #require(bench.wires.first)
        #expect(bench.assignScopeProbe(.wirePoint(id: original.id, fraction: 0.2), to: 0))
        #expect(bench.assignScopeProbe(.wirePoint(id: original.id, fraction: 0.4), to: 1))
        #expect(bench.assignScopeProbe(.wirePoint(id: original.id, fraction: 0.7), to: 2))
        let id = add(Resistor(), in: bench, at: point(700, 700))
        let first = try location(pin(id), in: bench), second = try location(pin(id, 2), in: bench)
        if (first.x == second.x) == vertical { bench.rotatePart(id, by: 1) }
        let source = pin(id), target = axis(380, 300)
        let translation = try drag(source, to: target, in: bench)
        #expect(bench.placementMovement(of: [id], by: translation, zoom: 2).snap?.targets == [target])
        bench.finishPlacement(of: [id], by: translation, zoom: 2, snappingEnabled: false)
        #expect(bench.wires.count == 1)
        bench.undo()
        bench.finishPlacement(of: [id], by: translation, zoom: 2)
        let head = try #require(bench.wires.first), tail = try #require(bench.wires.dropFirst().first)
        let contact = try #require(bench.wires.last)
        #expect(bench.wires.count == 3 && Set(bench.wires.map(\.id)).count == 3)
        #expect(head.id == original.id && head.colour == .violet && tail.colour == .violet)
        #expect(head.second == tail.first && contact.second == tail.first && contact.first == source)
        #expect(bench.junctions.count == 1 && bench.junctions[tail.first.pinNumber] == target)
        let start = try location(a, in: bench), end = try location(b, in: bench)
        #expect(head.route(from: start, to: target) == [start, target])
        #expect(tail.route(from: target, to: end) == [target, corner, end])
        #expect(bench.scopeProbes[0] == .wirePoint(id: head.id, fraction: 0.5))
        #expect(bench.scopeProbes[1] == .netPin(head.second))
        guard case .wirePoint(let probeID, let fraction) = bench.scopeProbes[2] else {
            Issue.record("Probe beyond split was lost")
            return
        }
        #expect(probeID == tail.id && abs(fraction - 0.5) < 1e-9)
        let net = try #require(bench.circuitNet(at: source))
        #expect(net === bench.circuitNet(at: a) && net === bench.circuitNet(at: b))
        bench.undo()
        #expect(bench.junctions.isEmpty && bench.wires.map(\.id) == [original.id])
        #expect(bench.scopeProbes[1] == .wirePoint(id: original.id, fraction: 0.4))
        bench.redo()
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: WorkbenchArchive(bench: bench).encoded()))
        #expect(reopened.scopeProbes == bench.scopeProbes)
        #expect(reopened.circuitNet(at: source) === reopened.circuitNet(at: b))
        reopened.moveParts(reopened.movement(of: [id], by: CGSize(width: 100, height: 100)))
        let moved = try location(source, in: reopened)
        #expect(contact.isDrawn(from: moved, to: target))
        #expect(reopened.junctions[tail.first.pinNumber] == target)
        #expect(reopened.circuitNet(at: source) === reopened.circuitNet(at: b))
    }

    @Test func capacitorReusesJunctionAndPartiallyWiredDiodeRetainsPolarity() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(160, 300), in: bench)
        let b = try input(at: point(640, 300), in: bench)
        let branch = try input(at: point(400, 130), in: bench)
        let target = point(400, 300)
        wire(a, b, in: bench)
        let id = try #require(bench.wires.first?.id)
        bench.select(branch)
        bench.joinWire(id, at: target, before: [], after: [])
        let junction = try #require(bench.wires.first?.second)
        #expect(bench.assignScopeProbe(.netPin(junction), to: 0))
        let cap = add(Capacitor(.polarized), in: bench, at: point(700, 700))
        if try location(pin(cap), in: bench).y == location(pin(cap, 2), in: bench).y {
            bench.rotatePart(cap, by: 1)
        }
        let capDrag = try drag(pin(cap), to: target, in: bench)
        bench.finishPlacement(of: [cap], by: capDrag, zoom: 2)
        #expect(bench.junctions.count == 1 && bench.wires.count == 4)
        #expect(bench.wires.last?.second == junction)
        #expect(bench.scopeProbes[0] == .netPin(junction))

        let anchor = try input(at: point(750, 600), in: bench)
        let diode = add(Diode1N4148(), in: bench, at: point(900, 730))
        bench.rotatePart(diode, by: 3)
        wire(anchor, pin(diode, 2), in: bench)
        let previous = try #require(bench.wires.last)
        let free = pin(diode), diodeTarget = point(500, 300)
        let translation = try drag(free, to: diodeTarget, in: bench)
        bench.finishPlacement(of: [diode], by: translation, zoom: 2)
        #expect(bench.rotations[diode] == 3 && bench.wires.last?.first == free)
        #expect(bench.wires.contains { $0.id == previous.id && $0.first == anchor && $0.second == pin(diode, 2) })
        #expect(try location(free, in: bench) == diodeTarget)
        #expect(bench.circuitNet(at: free) === bench.circuitNet(at: junction))
        #expect(bench.circuitNet(at: free) !== bench.circuitNet(at: pin(diode, 2)))
    }

    @Test(arguments: [false, true])
    func refusesIndependentCrossingAndOverlap(overlap: Bool) throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(100, 300), in: bench)
        let b = try input(at: point(650, 300), in: bench)
        let c = try input(at: overlap ? point(160, 300) : point(400, 140), in: bench)
        let d = try input(at: overlap ? point(590, 300) : point(400, 460), in: bench)
        wire(a, b, in: bench)
        wire(c, d, in: bench)
        let resistor = add(Resistor(), in: bench, at: point(800, 750))
        if try location(pin(resistor), in: bench).y == location(pin(resistor, 2), in: bench).y {
            bench.rotatePart(resistor, by: 1)
        }
        let translation = try drag(pin(resistor), to: point(400, 300), in: bench)
        #expect(bench.placementMovement(of: [resistor], by: translation, zoom: 2).snap == nil)
        bench.finishPlacement(of: [resistor], by: translation, zoom: 2)
        #expect(bench.wires.count == 2 && bench.junctions.isEmpty)
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
    }
}

extension WirePlacementTests {
    @Test(arguments: [TransistorDesignation.twoN3904, .bc547B, .twoN3906])
    func transistorUsesPhysicalPinNumbers(designation: TransistorDesignation) throws {
        let bench = Workbench(timeSource: { 0 })
        let transistor = Transistor(designation)
        let target = point(400, 300)
        let targetPin: WorkbenchTerminal
        let role: TransistorDefinition.Terminal
        let physicalPin: Int
        switch designation {
        case .twoN3904:
            targetPin = try input(at: target, in: bench)
            role = .base
            physicalPin = 2
        case .bc547B:
            bench.setComponentAppearance(.physicalDIP)
            targetPin = try input(at: target, in: bench)
            role = .collector
            physicalPin = 1
        case .twoN3906:
            let former = try input(at: target, in: bench)
            targetPin = try input(at: point(160, 300), in: bench)
            wire(targetPin, former, in: bench)
            bench.removePart(former.partID)
            role = .emitter
            physicalPin = 1
        }

        let originalWires = bench.wires.map(\.id)
        let id = add(transistor, in: bench, at: point(750, 710))
        bench.rotatePart(id, by: 1)
        let source = pin(id, physicalPin)
        #expect(transistor.pin(role).number == physicalPin)
        let translation = try drag(source, to: target, in: bench)
        #expect(bench.placementMovement(of: [id], by: translation, zoom: 2).snap?.targets == [target])
        bench.finishPlacement(of: [id], by: translation, zoom: 2, snappingEnabled: false)
        #expect(bench.wires.map(\.id) == originalWires)
        bench.undo()

        bench.finishPlacement(of: [id], by: translation, zoom: 2)
        let net = try #require(bench.circuitNet(at: source))
        #expect(net === bench.circuitNet(at: targetPin))
        #expect(bench.wires.count == 1)
        if let original = originalWires.first { #expect(bench.wires.first?.id == original) }
        #expect(try location(source, in: bench) == target)
        for number in [1, 2, 3] where number != physicalPin {
            #expect(bench.circuitNet(at: pin(id, number)) == nil)
        }
        bench.undo()
        #expect(bench.circuitNet(at: source) == nil)
        bench.redo()
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: WorkbenchArchive(bench: bench).encoded()))
        let part = try #require(reopened.parts.first { $0.id == id })
        #expect((part.component as? Transistor)?.designation == designation)
        #expect(reopened.rotations[id] == 1)
        #expect(reopened.circuitNet(at: source) != nil)
        #expect(reopened.circuitNet(at: source) === reopened.circuitNet(at: targetPin))
    }

    @Test func partiallyWiredBC547BBranchesFromJunctionThenSegment() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(160, 300), in: bench)
        let b = try input(at: point(640, 300), in: bench)
        let branch = try input(at: point(400, 130), in: bench)
        let junctionPoint = point(400, 300)
        wire(a, b, in: bench)
        let wireID = try #require(bench.wires.first?.id)
        bench.select(branch)
        bench.joinWire(wireID, at: junctionPoint, before: [], after: [])
        let junction = try #require(bench.wires.first?.second)
        let supply = try input(at: point(950, 300), in: bench)
        let end = try input(at: point(950, 510), in: bench)
        wire(supply, end, in: bench)
        let anchor = try input(at: point(1100, 630), in: bench)
        let id = add(Transistor(.bc547B), in: bench, at: point(750, 770))
        let collector = pin(id, 1), base = pin(id, 2), emitter = pin(id, 3)
        wire(base, anchor, in: bench)
        let baseWire = try #require(bench.wires.last)

        bench.finishPlacement(of: [id], by: try drag(collector, to: junctionPoint, in: bench), zoom: 4)
        let collectorNet = try #require(bench.circuitNet(at: collector))
        #expect(collectorNet === bench.circuitNet(at: junction))
        #expect(bench.junctions.count == 1)
        let collectorWire = try #require(bench.wires.last)

        // The final pin must not attach to either of the two existing nets.
        #expect(try bench.placementMovement(of: [id], by: drag(emitter, to: point(520, 300), in: bench),
                                             zoom: 4).snap == nil)
        let target = point(950, 420)
        bench.finishPlacement(of: [id], by: try drag(emitter, to: target, in: bench), zoom: 4)
        let emitterNet = try #require(bench.circuitNet(at: emitter))
        #expect(emitterNet === bench.circuitNet(at: supply))
        #expect(bench.circuitNet(at: base) === bench.circuitNet(at: anchor))
        #expect(bench.circuitNet(at: collector) === bench.circuitNet(at: junction))
        for original in [baseWire, collectorWire] {
            #expect(bench.wires.contains { $0.id == original.id && $0.first == original.first
                && $0.second == original.second && $0.bends == original.bends })
        }
        #expect(bench.junctions.count == 2)
        bench.undo()
        #expect(bench.junctions.count == 1 && bench.circuitNet(at: emitter) == nil)
        #expect(bench.circuitNet(at: collector) === bench.circuitNet(at: junction))
    }

    @Test func transistorRejectsAlignedPairAndAmbiguousCrossing() throws {
        let bench = Workbench(timeSource: { 0 })
        let id = add(Transistor(), in: bench, at: point(750, 750))
        let shift = CGSize(width: -300, height: -300)
        for number in [1, 2] {
            let start = try location(pin(id, number), in: bench)
            _ = try input(at: point(start.x + shift.width, start.y + shift.height), in: bench)
        }
        #expect(bench.placementMovement(of: [id], by: shift, zoom: 4).snap == nil)
        bench.finishPlacement(of: [id], by: shift, zoom: 4)
        #expect(bench.wires.isEmpty)

        let a = try input(at: point(130, 300), in: bench)
        let b = try input(at: point(670, 300), in: bench)
        let c = try input(at: point(400, 120), in: bench)
        let d = try input(at: point(400, 490), in: bench)
        wire(a, b, in: bench)
        wire(c, d, in: bench)
        let translation = try drag(pin(id, 2), to: point(400, 300), in: bench)
        #expect(bench.placementMovement(of: [id], by: translation, zoom: 4).snap == nil)
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
    }
}
