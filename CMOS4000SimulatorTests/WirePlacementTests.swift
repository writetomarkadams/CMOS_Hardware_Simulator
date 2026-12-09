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

    private func wireTarget(at point: CGPoint, in bench: Workbench) throws -> Workbench.WireTarget? {
        let routes = try bench.wires.compactMap { wire -> (WorkbenchWire, [CGPoint])? in
            let first = try location(wire.first, in: bench)
            let second = try location(wire.second, in: bench)
            return wire.isDrawn(from: first, to: second) ? (wire, wire.route(from: first, to: second)) : nil
        }
        return Workbench.wireTarget(near: point, radius: 6, routes: routes, junctions: bench.junctions)
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func highlightTracesBranchesAndLabelIslandsWithoutMutatingCircuit(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        let source = try input(at: point(180, 300), in: bench)
        let end = try input(at: point(580, 300), in: bench)
        let branchEnd = try input(at: point(280, 420), in: bench)
        let crossingStart = try input(at: point(380, 200), in: bench)
        let crossingEnd = try input(at: point(380, 450), in: bench)
        let islandStart = try input(at: point(650, 510), in: bench)
        let islandEnd = try input(at: point(850, 510), in: bench)
        let labelOnlyPin = try input(at: point(650, 600), in: bench)
        wire(source, end, in: bench)
        let seed = try #require(bench.wires.last?.id)
        wire(crossingStart, crossingEnd, in: bench)
        let crossing = try #require(bench.wires.last?.id)
        let split = try #require(try wireTarget(at: point(280, 300), in: bench))
        bench.selectWireTarget(split)
        bench.select(branchEnd)
        let junction = WorkbenchTerminal.junction(try #require(bench.junctions.keys.first))
        wire(islandStart, islandEnd, in: bench)
        let island = try #require(bench.wires.last?.id)
        #expect(bench.placeNetLabel("TRACE", at: .terminal(junction)))
        #expect(bench.placeNetLabel("TRACE", at: .terminal(islandStart)))
        #expect(bench.placeNetLabel("TRACE", at: .terminal(labelOnlyPin)))
        #expect(bench.placeNetLabel("trace", at: .terminal(crossingStart)))
        #expect(try wireTarget(at: point(380, 300), in: bench) == nil)

        bench.setWireColour(.blue, for: seed)
        bench.setWireColour(.red, for: island)
        bench.undo()
        let before = try WorkbenchArchive(bench: bench).encoded()
        let revision = bench.circuitRevision
        let readings = bench.readings
        let wasDirty = bench.isDirty
        let net = try #require(bench.circuitNet(at: source))
        #expect(bench.canUndo && bench.canRedo)

        bench.select(labelOnlyPin)
        bench.addBend(at: point(710, 600))
        let bends = bench.pendingBends
        bench.highlightNet(containingWire: seed)
        let trace = try #require(bench.netHighlight)
        #expect(trace.wireIDs == Set(bench.wires.map(\.id)).subtracting([crossing]))
        #expect(trace.terminals == [source, end, branchEnd, junction, islandStart, islandEnd, labelOnlyPin])
        #expect(bench.wireStart == .terminal(labelOnlyPin))
        #expect(bench.pendingBends == bends)
        #expect(try WorkbenchArchive(bench: bench).encoded() == before)
        #expect(bench.circuitRevision == revision && bench.readings == readings)

        bench.cancelWire()
        #expect(bench.netHighlight?.wireIDs == trace.wireIDs)
        bench.highlightNet(containingWire: crossing)
        #expect(bench.netHighlight?.wireIDs == [crossing])
        #expect(bench.netHighlight?.terminals == [crossingStart, crossingEnd])
        bench.clearNetHighlight()
        #expect(bench.netHighlight == nil)
        #expect(try WorkbenchArchive(bench: bench).encoded() == before)
        #expect(bench.circuitRevision == revision && bench.isDirty == wasDirty)
        #expect(bench.readings == readings && bench.circuitNet(at: source) === net)
        #expect(bench.canUndo && bench.canRedo)

        bench.highlightNet(containingWire: seed)
        #expect(bench.renameNetLabel(try #require(bench.netLabels.first { $0.terminal == islandStart }).id,
                                    to: "ISLAND"))
        #expect(bench.netHighlight?.wireIDs.contains(island) == false)
        bench.removeWire(seed)
        #expect(bench.netHighlight == nil)
        bench.undo()
        #expect(bench.netHighlight == nil)

        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: before))
        #expect(reopened.netHighlight == nil)
        bench.highlightNet(containingWire: seed)
        try bench.open(JSONDecoder().decode(WorkbenchArchive.self, from: before))
        #expect(bench.netHighlight == nil)
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func looseEndSurvivesHistoryAndArchiveAndCanBeReused(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        bench.newWireColour = .orange
        let source = try input(at: point(180, 300), in: bench)
        let other = try input(at: point(380, 200), in: bench)
        let crossing = try input(at: point(380, 450), in: bench)
        wire(other, crossing, in: bench)
        let startArchive = try WorkbenchArchive(bench: bench).encoded()
        let endpoint = point(480, 350)

        bench.select(source)
        bench.finishWire(atLooseEnd: point(181, 299))
        #expect(try WorkbenchArchive(bench: bench).encoded() == startArchive)
        #expect(bench.wireStart == .terminal(source))
        bench.addBend(at: point(460, 300))
        bench.cancelWire()
        #expect(try WorkbenchArchive(bench: bench).encoded() == startArchive)

        bench.select(source)
        bench.addBend(at: point(460, 300))
        bench.addBend(at: endpoint)
        bench.finishWire(atLooseEnd: point(481, 349))
        bench.finishWire(atLooseEnd: endpoint)
        let stub = try #require(bench.wires.last)
        let loose = stub.second
        #expect(bench.wires.count == 2)
        #expect(stub.first == source && loose.isJunction && stub.colour == .orange)
        #expect(stub.bends == [point(460, 300)])
        #expect(bench.junctions[loose.pinNumber] == endpoint)
        #expect(bench.wireStart == nil && bench.pendingBends.isEmpty)
        let net = try #require(bench.circuitNet(at: source))
        #expect(bench.circuitNet(at: loose) === net)
        #expect(bench.circuitNet(at: other) !== net)
        #expect(try wireTarget(at: point(380, 300), in: bench) == nil)
        let completed = try WorkbenchArchive(bench: bench).encoded()

        bench.undo()
        #expect(try WorkbenchArchive(bench: bench).encoded() == startArchive)
        bench.redo()
        #expect(try WorkbenchArchive(bench: bench).encoded() == completed)

        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: completed))
        let target = try #require(try wireTarget(at: endpoint, in: reopened))
        #expect(target == .terminal(loose))
        #expect(reopened.placeNetLabel("STUB", at: target))
        let receiver = pin(add(Resistor(), in: reopened, at: point(750, 710)))

        reopened.selectWireTarget(target)
        reopened.select(receiver)
        #expect(reopened.circuitNet(at: receiver) === reopened.circuitNet(at: source))
        reopened.undo()

        let translation = try drag(receiver, to: endpoint, in: reopened)
        reopened.finishPlacement(of: [receiver.partID], by: translation, zoom: 2)
        #expect(reopened.junctions[loose.pinNumber] == nil)
        #expect(reopened.netLabels.first?.terminal == receiver)
        #expect(reopened.circuitNet(at: receiver) === reopened.circuitNet(at: source))
        let snapped = try WorkbenchArchive(bench: reopened).encoded()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: snapped))
    }

    @Test func looseEndFromSegmentSplitsOnlyWhenCompleted() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(180, 300), in: bench)
        let b = try input(at: point(580, 300), in: bench)
        wire(a, b, in: bench)
        let original = try WorkbenchArchive(bench: bench).encoded()
        let target = try #require(try wireTarget(at: point(380, 300), in: bench))
        bench.selectWireTarget(target)
        bench.finishWire(atLooseEnd: point(380, 300))
        #expect(try WorkbenchArchive(bench: bench).encoded() == original)

        bench.finishWire(atLooseEnd: point(380, 450))
        let branch = try #require(bench.wires.last)
        #expect(bench.wires.count == 3 && bench.junctions.count == 2)
        #expect(bench.junctions[branch.first.pinNumber] == point(380, 300))
        #expect(bench.junctions[branch.second.pinNumber] == point(380, 450))
        let net = try #require(bench.circuitNet(at: a))
        #expect(bench.circuitNet(at: b) === net && bench.circuitNet(at: branch.second) === net)
        bench.undo()
        #expect(try WorkbenchArchive(bench: bench).encoded() == original)
        bench.redo()
        #expect(bench.wires.count == 3 && bench.junctions.count == 2)
    }

    @Test func namedNetLabelsCarryLogicIntoScopeAndReportContention() throws {
        let bench = Workbench(timeSource: { 0 })
        let driver = WorkbenchSwitch(showsValue: true)
        bench.add("Logic Input", component: driver)
        let high = pin(try #require(bench.parts.last?.id))
        bench.toggle(driver)
        let low = pin(add(WorkbenchSwitch(showsValue: true), in: bench, at: point(400, 200)))
        let input = pin(add(CD4510(), in: bench, at: point(700, 300)), 10)
        #expect(bench.assignScopeProbe(.pin(input), to: 0))
        #expect(bench.placeNetLabel("STEP", at: .terminal(high)))
        #expect(bench.placeNetLabel(" STEP ", at: .terminal(input)))
        #expect(bench.placeNetLabel("step", at: .terminal(low)))
        let probe = try #require(bench.scopeProbes[0])
        #expect(bench.scopeNet(for: probe) === bench.circuitNet(at: high))
        #expect(bench.scopeNet(for: probe)?.state == .high)
        #expect(bench.circuitNet(at: low) !== bench.circuitNet(at: high))
        #expect(bench.readings[input] == .high)
        #expect(!bench.showsOpenPinMarker(input))

        let id = try #require(bench.netLabels.last?.id)
        #expect(bench.renameNetLabel(id, to: "STEP"))
        #expect(bench.scopeNet(for: probe)?.state == .undefined)
        bench.undo()
        #expect(bench.scopeNet(for: probe)?.state == .high)
        bench.redo()
        #expect(bench.scopeNet(for: probe)?.state == .undefined)
        bench.removeNetLabel(id)
        #expect(bench.scopeNet(for: probe)?.state == .high)

        let data = try WorkbenchArchive(bench: bench).encoded()
        let otherDocument = Workbench(timeSource: { 0 })
        try otherDocument.open(JSONDecoder().decode(WorkbenchArchive.self, from: data))
        #expect(otherDocument.netLabels == bench.netLabels)
        #expect(otherDocument.scopeProbes == bench.scopeProbes)
        #expect(otherDocument.scopeNet(for: probe)?.state == .high)
        #expect(otherDocument.scopeNet(for: probe) !== bench.scopeNet(for: probe))
        #expect(try WorkbenchArchive(bench: otherDocument).encoded() == data)

        bench.clear()
        #expect(bench.netLabels.isEmpty)
        bench.undo()
        #expect(bench.scopeNet(for: probe)?.state == .high)
    }

    @Test func scopeCapturesClockEdgesAcrossNetLabels() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        let source = pin(add(clock, in: bench, at: point(100, 100)))
        let input = pin(add(WorkbenchLED(), in: bench, at: point(500, 100)))
        #expect(bench.placeNetLabel("CLOCK", at: .terminal(source)))
        #expect(bench.placeNetLabel("CLOCK", at: .terminal(input)))
        #expect(bench.placeScopeProbe(.netPin(input)))
        bench.runClock(clock, hertz: 1000)
        bench.serviceSimulation(until: 0.002)
        let trace = bench.scope.samples(channel: 0, in: 0...1)
        #expect(trace.map(\.value) == [.logic(.low), .logic(.high), .logic(.low), .logic(.high), .logic(.low)])
    }

    @Test func invalidNetLabelAnchorDoesNotReplaceCircuit() throws {
        let bench = Workbench(timeSource: { 0 })
        let input = pin(add(WorkbenchLED(), in: bench, at: point(400, 100)))
        #expect(!bench.placeNetLabel("  ", at: .terminal(input)))
        #expect(bench.placeNetLabel("OK", at: .terminal(input)))
        let original = try WorkbenchArchive(bench: bench).encoded()
        var json = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
        var labels = try #require(json["netLabels"] as? [[String: Any]])
        labels[0]["terminal"] = ["partID": 0, "pinNumber": 999]
        json["netLabels"] = labels
        let invalid = try JSONDecoder().decode(WorkbenchArchive.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(throws: (any Error).self) { try bench.open(invalid) }
        #expect(try WorkbenchArchive(bench: bench).encoded() == original)
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func netLabelPlacementOnWireKeepsCrossingsSeparate(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        let a = try input(at: point(180, 300), in: bench)
        let b = try input(at: point(580, 300), in: bench)
        let c = try input(at: point(380, 200), in: bench)
        let d = try input(at: point(380, 450), in: bench)
        wire(a, b, in: bench)
        wire(c, d, in: bench)
        #expect(try wireTarget(at: point(380, 300), in: bench) == nil)
        let original = try #require(bench.wires.first)
        let probe = ScopeProbe.wirePoint(id: original.id, fraction: 0.5)
        #expect(bench.assignScopeProbe(probe, to: 0))
        let segment = try #require(try wireTarget(at: point(300, 300), in: bench))
        #expect(bench.placeNetLabel("A", at: segment))
        let label = try #require(bench.netLabels.first)
        #expect(label.terminal.isJunction)
        #expect(bench.circuitNet(at: label.terminal) === bench.circuitNet(at: a))
        #expect(bench.scopeProbes[0].flatMap { bench.scopeNet(for: $0) } === bench.circuitNet(at: b))
        #expect(bench.circuitNet(at: b) !== bench.circuitNet(at: c))
        #expect(bench.placeNetLabel("B", at: .terminal(label.terminal)))
        #expect(bench.placeNetLabel("B", at: .terminal(d)))
        #expect(bench.circuitNet(at: a) === bench.circuitNet(at: c))

        #expect(bench.placeNetLabel("B", at: .terminal(d), moving: bench.netLabels[1].id))
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
        bench.undo()
        #expect(bench.circuitNet(at: a) === bench.circuitNet(at: c))
        bench.redo()
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func netLabelAlignmentFollowsBothCounterPinSidesAndQuarterTurns(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        let id = add(CD4510(), in: bench, at: point(400, 300))
        let part = try #require(bench.parts.first)
        // Both sides use pins whose lead points the same way in the two appearances.
        let leftPin = 1
        let rightPin = 2
        let rightNumber = appearance == .physicalDIP ? 16 : rightPin
        let left = [NetLabelDirection.left, .up, .right, .down]
        let right = [NetLabelDirection.right, .down, .left, .up]

        for turns in 0..<4 {
            #expect(NetLabelDirection.pin(leftPin, on: part, appearance: appearance, turns: turns) == left[turns])
            #expect(NetLabelDirection.pin(rightNumber, on: part, appearance: appearance, turns: turns) == right[turns])
        }
        #expect(bench.placeNetLabel("PRESET", at: .terminal(pin(id, leftPin))))
        let terminal = try #require(bench.netLabels.first?.terminal)
        #expect(terminal == pin(id, leftPin))
        #expect(try location(terminal, in: bench) == location(pin(id, leftPin), in: bench))
    }

    @Test func netLabelLeaderJoinsBadgeAndClearsAdjacentPins() {
        let cases: [(NetLabelDirection, CGPoint, Double)] = [
            (.left, point(-12, 0), 0), (.right, point(12, 0), 0),
            (.up, point(0, -12), 90), (.down, point(0, 12), 90),
            (.junction, point(12, -12), 0)
        ]

        for (direction, endpoint, rotation) in cases {
            let first = NetLabelGeometry(direction: direction, row: 0)
            let second = NetLabelGeometry(direction: direction, row: 1)
            #expect(first.leader.first == .zero)
            #expect(first.leader.last == endpoint)
            #expect(first.badgePoint == endpoint)
            #expect(first.rotation == rotation)
            #expect(second.leader.first == .zero)
            #expect(second.leader.last == second.badgePoint)
            #expect(hypot(second.badgePoint.x - endpoint.x, second.badgePoint.y - endpoint.y) >
                    NetLabelGeometry.badgeHeight)
        }
    }

    @Test func netLabelSuggestionsKeepExactAndCaseDistinctNames() {
        let names = NetLabelNameSuggestions(["CLOCK", "Clock", "CLOCK", "CLK_STEP", "POR"])
        #expect(Set(names.matching("")) == ["CLOCK", "Clock", "CLK_STEP", "POR"])
        #expect(names.matching("").count == 4)
        #expect(Set(names.matching("  cLoC ")) == ["CLOCK", "Clock"])
        #expect(names.matching("step") == ["CLK_STEP"])
        #expect(names.matching("unknown").isEmpty)
        #expect(names.nameToSubmit("clock", selected: nil) == "clock")
        #expect(!names.isExisting("clock"))
        #expect(names.isExisting("CLOCK"))
        #expect(names.nameToSubmit("clock", selected: "Clock") == "Clock")
        #expect(names.nameToSubmit("clock", selected: "CLOCK") == "CLOCK")
        #expect(names.nameToSubmit(" NEW_NAME ", selected: "CLOCK") == "NEW_NAME")
        #expect(names.nameToSubmit(" \n ", selected: nil) == nil)
        #expect(names.nameToSubmit("NET\nOTHER", selected: nil) == nil)
    }

    @Test func duplicatedNetLabelPreservesOriginalThroughPlacementHistoryAndArchive() throws {
        let bench = Workbench(timeSource: { 0 })
        let source = try input(at: point(180, 220), in: bench)
        let left = try input(at: point(180, 300), in: bench)
        let right = try input(at: point(580, 300), in: bench)
        let independent = try input(at: point(180, 400), in: bench)
        wire(left, right, in: bench)
        #expect(bench.placeNetLabel("  Clock  ", at: .terminal(source)))
        #expect(bench.placeNetLabel("clock", at: .terminal(independent)))
        let original = try #require(bench.netLabels.first)
        let revision = bench.circuitRevision
        let archiveBefore = try WorkbenchArchive(bench: bench).encoded()

        // Closing the placement request before clicking a target leaves history and wiring intact.
        let abandoned = NetLabelPlacement(name: original.name)
        #expect(abandoned.name == "Clock" && abandoned.moving == nil)
        #expect(bench.circuitRevision == revision)
        #expect(try WorkbenchArchive(bench: bench).encoded() == archiveBefore)

        let duplicate = NetLabelPlacement(name: original.name)
        let target = try #require(try wireTarget(at: point(380, 300), in: bench))
        #expect(duplicate.place(at: target, in: bench))
        let added = try #require(bench.netLabels.last)
        #expect(added.name == original.name && added.id != original.id && added.terminal.isJunction)
        #expect(bench.netLabels.first == original)
        #expect(bench.circuitNet(at: source) === bench.circuitNet(at: right))
        #expect(bench.circuitNet(at: source) !== bench.circuitNet(at: independent))

        bench.undo()
        #expect(try WorkbenchArchive(bench: bench).encoded() == archiveBefore)
        bench.redo()
        #expect(bench.netLabels.last == added)

        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: WorkbenchArchive(bench: bench).encoded()))
        #expect(reopened.netLabels == bench.netLabels)
        #expect(reopened.circuitNet(at: source) === reopened.circuitNet(at: left))
        #expect(reopened.circuitNet(at: source) !== reopened.circuitNet(at: independent))
        #expect(duplicate.place(at: .terminal(added.terminal), in: reopened))
        #expect(duplicate.place(at: .terminal(right), in: reopened))
        #expect(Set(reopened.netLabels.map(\.id)).count == 5)
        #expect(reopened.netLabels.first == original)
    }

    @Test func legacyArchiveAndImportedWireNamesKeepExistingConnectivity() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(180, 300), in: bench)
        let b = try input(at: point(580, 300), in: bench)
        let c = try input(at: point(180, 450), in: bench)
        let d = try input(at: point(580, 450), in: bench)
        wire(a, b, in: bench)
        wire(c, d, in: bench)
        var json = try #require(JSONSerialization.jsonObject(with: WorkbenchArchive(bench: bench).encoded()) as? [String: Any])
        #expect(json["version"] as? Int == 2)
        #expect(json["netLabels"] == nil)
        var wires = try #require(json["wires"] as? [[String: Any]])
        for index in wires.indices { wires[index]["netName"] = "same imported name" }
        json["wires"] = wires
        let legacy = try JSONDecoder().decode(WorkbenchArchive.self, from: JSONSerialization.data(withJSONObject: json))
        try bench.open(legacy)
        #expect(bench.netLabels.isEmpty)
        #expect(bench.circuitNet(at: a) === bench.circuitNet(at: b))
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func wiringFromSegmentOrJunctionAndBackToSegment(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        let a = try input(at: point(180, 300), in: bench)
        let b = try input(at: point(580, 400), in: bench)
        let chip = add(CD4510(), in: bench, at: point(700, 130))
        let branchPin = pin(chip, 15), secondPin = pin(chip, 10), thirdPin = pin(chip, 9), fourthPin = pin(chip, 1)
        let corner = point(580, 300)
        bench.newWireColour = .violet
        wire(a, b, in: bench, via: [corner])
        let original = try #require(bench.wires.first)
        let splitPoint = point(380, 300)
        let source = try #require(try wireTarget(at: point(381, 302), in: bench))
        let initialProbes: [Int: ScopeProbe] = [
            0: .wirePoint(id: original.id, fraction: 0.2),
            1: .wirePoint(id: original.id, fraction: 0.4),
            2: .wirePoint(id: original.id, fraction: 0.7)
        ]
        for (channel, probe) in initialProbes {
            #expect(bench.assignScopeProbe(probe, to: channel))
        }

        let originalArchive = try WorkbenchArchive(bench: bench).encoded()
        bench.selectWireTarget(source)
        bench.addBend(at: point(380, 200))
        #expect(bench.wireStart == source)
        #expect(try WorkbenchArchive(bench: bench).encoded() == originalArchive)
        bench.cancelWire()
        #expect(bench.wireStart == nil && bench.pendingBends.isEmpty)
        #expect(try WorkbenchArchive(bench: bench).encoded() == originalArchive)

        bench.newWireColour = .blue
        bench.wiringEnabled = false
        bench.selectWire(original.id)
        bench.selectWireTarget(source)
        #expect(bench.wireStart == nil && bench.selectedWireID == original.id)
        bench.wiringEnabled = true
        bench.selectWireTarget(source)
        bench.addBend(at: point(380, 200))
        bench.select(branchPin)
        let head = try #require(bench.wires.first)
        let branch = try #require(bench.wires.last)
        let junction = head.second
        let tail = try #require(bench.wires.first { $0.second == b })
        #expect(head.id == original.id && head.colour == .violet && tail.colour == .violet)
        #expect(branch.first == junction && branch.second == branchPin && branch.colour == .blue)
        #expect(branch.bends == [point(380, 200)])
        #expect(bench.junctions[junction.pinNumber] == splitPoint)
        #expect(head.route(from: point(180, 300), to: splitPoint) == [point(180, 300), splitPoint])
        #expect(tail.route(from: splitPoint, to: point(580, 400)) == [splitPoint, corner, point(580, 400)])
        #expect(bench.scopeProbes[0] == .wirePoint(id: original.id, fraction: 0.5))
        #expect(bench.scopeProbes[1] == .netPin(junction))
        guard case .wirePoint(let id, let fraction) = bench.scopeProbes[2] else {
            Issue.record("Probe on the second half of the wire was lost")
            return
        }
        #expect(id == tail.id && abs(fraction - 0.5) < 1e-9)

        bench.undo()
        #expect(try WorkbenchArchive(bench: bench).encoded() == originalArchive)
        bench.redo()
        #expect(bench.wires.count == 3 && bench.scopeProbes[1] == .netPin(junction))

        let existingJunction = try #require(try wireTarget(at: splitPoint, in: bench))
        #expect(existingJunction == .terminal(junction))
        bench.selectWireTarget(existingJunction)
        bench.select(secondPin)
        #expect(bench.wires.last?.first == junction && bench.junctions.count == 1)
        bench.select(thirdPin)
        bench.selectWireTarget(try #require(try wireTarget(at: point(580, 360), in: bench)))
        #expect(bench.wires.last?.first == thirdPin && bench.junctions.count == 2)

        bench.select(fourthPin)
        bench.selectWireTarget(try #require(try wireTarget(at: splitPoint, in: bench)))
        #expect(bench.wires.last?.first == fourthPin && bench.wires.last?.second == junction)
        #expect(bench.junctions.count == 2)

        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: WorkbenchArchive(bench: bench).encoded()))
        #expect(reopened.componentAppearance == appearance)
        #expect(reopened.junctions == bench.junctions && reopened.scopeProbes == bench.scopeProbes)
        let net = try #require(reopened.circuitNet(at: a))
        for terminal in [b, branchPin, secondPin, thirdPin, fourthPin, junction] {
            #expect(reopened.circuitNet(at: terminal) === net)
        }
    }

    @Test func wireToWireBridgesOnlyTheChosenSegments() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(100, 300), in: bench)
        let b = try input(at: point(500, 300), in: bench)
        let c = try input(at: point(300, 100), in: bench)
        let d = try input(at: point(300, 500), in: bench)
        let e = try input(at: point(400, 100), in: bench)
        let f = try input(at: point(400, 250), in: bench)
        wire(a, b, in: bench)
        wire(c, d, in: bench)
        wire(e, f, in: bench)

        #expect(try wireTarget(at: point(300, 300), in: bench) == nil)
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
        let first = try #require(try wireTarget(at: point(220, 300), in: bench))
        let second = try #require(try wireTarget(at: point(400, 200), in: bench))
        bench.selectWireTarget(first)
        bench.addBend(at: point(220, 200)) // This route crosses the independent vertical wire.
        bench.selectWireTarget(second)
        #expect(bench.junctions.count == 2 && bench.wires.count == 6)
        #expect(bench.circuitNet(at: a) === bench.circuitNet(at: e))
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
        #expect(try wireTarget(at: point(300, 200), in: bench) == nil)

        bench.undo()
        #expect(bench.junctions.isEmpty && bench.wires.count == 3)
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: e))
        bench.redo()
        #expect(bench.junctions.count == 2 && bench.wires.count == 6)
        #expect(bench.circuitNet(at: a) === bench.circuitNet(at: e))
        #expect(bench.circuitNet(at: a) !== bench.circuitNet(at: c))
    }

    @Test func twoBranchPointsOnOneBentWireKeepTheMiddleAndProbe() throws {
        let bench = Workbench(timeSource: { 0 })
        let a = try input(at: point(100, 300), in: bench)
        let b = try input(at: point(500, 500), in: bench)
        let corner = point(500, 300)
        wire(a, b, in: bench, via: [corner])
        let id = try #require(bench.wires.first?.id)
        #expect(bench.assignScopeProbe(.wirePoint(id: id, fraction: 2.0 / 3.0), to: 0))
        let early = point(300, 300), late = point(500, 400)
        bench.selectWireTarget(try #require(try wireTarget(at: late, in: bench)))
        bench.addBend(at: point(300, 400))
        bench.selectWireTarget(try #require(try wireTarget(at: early, in: bench)))
        #expect(bench.wires.count == 4 && bench.junctions.count == 2)
        let branch = try #require(bench.wires.last)
        #expect(bench.junctions[branch.first.pinNumber] == late && bench.junctions[branch.second.pinNumber] == early)
        let middle = try #require(bench.wires.first { $0.first == branch.second && $0.second == branch.first })
        #expect(middle.route(from: early, to: late) == [early, corner, late])
        guard case .wirePoint(let probeID, let fraction) = bench.scopeProbes[0] else {
            Issue.record("Probe on the middle segment was lost")
            return
        }
        #expect(probeID == middle.id && abs(fraction - 2.0 / 3.0) < 1e-9)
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
