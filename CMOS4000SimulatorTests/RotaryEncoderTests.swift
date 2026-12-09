import Foundation
import Testing
@testable import CMOS4000Simulator

struct RotaryEncoderTests {
    private static let clockwise = ["01", "00", "10", "11"]
    private static let anticlockwise = ["10", "00", "01", "11"]

    private struct Fixture {
        let bench = Workbench(timeSource: { 0 })
        let encoder = RotaryEncoder()
        let ground = WorkbenchPower(.ground)
        let supply = WorkbenchPower(.fiveVolts)
        let id: Int
        let groundID: Int
        let supplyID: Int

        init() {
            bench.add("Encoder", component: encoder)
            id = bench.parts.last!.id
            bench.add("GND", component: ground)
            groundID = bench.parts.last!.id
            bench.add("+5V", component: supply)
            supplyID = bench.parts.last!.id
            connect(terminal(.common), .init(partID: groundID, pinNumber: 1))
            connect(terminal(.switch2), .init(partID: groundID, pinNumber: 1))
        }

        func terminal(_ pin: RotaryEncoder.Terminal) -> WorkbenchTerminal {
            .init(partID: id, pinNumber: pin.rawValue)
        }

        func connect(_ a: WorkbenchTerminal, _ b: WorkbenchTerminal) {
            bench.select(a)
            bench.select(b)
        }

        func pullUp(_ pin: RotaryEncoder.Terminal) {
            let resistor = Resistor()
            resistor.setResistance(10, unit: .kilohms)
            bench.add("R", component: resistor)
            let resistorID = bench.parts.last!.id
            connect(.init(partID: supplyID, pinNumber: 1), .init(partID: resistorID, pinNumber: 1))
            connect(.init(partID: resistorID, pinNumber: 2), terminal(pin))
        }

        var ab: String {
            [.a, .b].map { encoder.pin($0).state == .high ? "1" : "0" }.joined()
        }

        var transitionTimes: [Double] {
            let window = 0.0...bench.servicedTime
            return [0, 1].flatMap { channel in
                bench.scope.samples(channel: channel, in: window).dropFirst().map(\.time)
            }.sorted()
        }
    }

    @Test func panelsStayWithEachEncoderThroughSelectionAndEdits() throws {
        let fixture = Fixture()
        let bench = fixture.bench
        let other = RotaryEncoder()
        bench.add("Other encoder", component: other)
        let otherID = try #require(bench.parts.last?.id)
        bench.setEncoderInterval(0.008, for: fixture.encoder)

        var panels = RotaryEncoderPanels()
        panels.open(partID: fixture.id, in: bench)
        panels.open(partID: fixture.id, in: bench)
        panels.open(partID: fixture.groundID, in: bench)
        #expect(panels.visible(in: bench).count == 1)

        bench.select(fixture.terminal(.a))
        bench.cancelWire()
        bench.rotatePart(fixture.id, by: 1)
        bench.undo()
        bench.redo()
        panels.discardMissing(in: bench)
        let original = try #require(panels.visible(in: bench).first)
        #expect(original.encoder === fixture.encoder)
        #expect(original.encoder.transitionInterval == 0.008)

        panels.open(partID: otherID, in: bench)
        #expect(panels.visible(in: bench).map(\.part.id) == [fixture.id, otherID])
        bench.setPressed(true, for: original.encoder)
        panels.close(original, in: bench)
        #expect(!fixture.encoder.isPressed)
        #expect(panels.visible(in: bench).first?.encoder === other)

        panels.open(partID: fixture.id, in: bench)
        #expect(panels.visible(in: bench).last?.encoder === fixture.encoder)
        #expect(fixture.encoder.transitionInterval == 0.008)
        panels.closeAll(in: bench)
        #expect(panels.visible(in: bench).isEmpty)
    }

    @Test func deletingEncoderClosesItsPanelWithoutReopeningOnUndo() throws {
        let fixture = Fixture()
        let bench = fixture.bench
        var panels = RotaryEncoderPanels()
        panels.open(partID: fixture.id, in: bench)
        bench.setPressed(true, for: fixture.encoder)
        bench.removePart(fixture.id)
        #expect(panels.visible(in: bench).isEmpty)
        panels.discardMissing(in: bench)
        bench.undo()
        #expect(bench.parts.contains { $0.component === fixture.encoder })
        #expect(!fixture.encoder.isPressed)
        #expect(panels.visible(in: bench).isEmpty)
        panels.open(partID: fixture.id, in: bench)
        bench.redo()
        panels.discardMissing(in: bench)
        #expect(panels.visible(in: bench).isEmpty)
    }

    @Test func openingArchiveWithSamePartIDDoesNotRetargetPanel() throws {
        let fixture = Fixture()
        let bench = fixture.bench
        let archive = try WorkbenchArchive(bench: bench)
        var panels = RotaryEncoderPanels()
        panels.open(partID: fixture.id, in: bench)

        #expect(try bench.open(archive, permitsReplacing: { false }) == false)
        #expect(panels.visible(in: bench).first?.encoder === fixture.encoder)
        #expect(try bench.open(archive))
        let replacement = try #require(bench.parts.first { $0.id == fixture.id })
        #expect(replacement.component !== fixture.encoder)
        #expect(panels.visible(in: bench).isEmpty)
        panels.closeAll(in: bench)

        panels.open(partID: fixture.id, in: bench)
        bench.undo()
        panels.discardMissing(in: bench)
        #expect(panels.visible(in: bench).isEmpty)
        bench.redo()
        #expect(panels.visible(in: bench).isEmpty)
        panels.open(partID: fixture.id, in: bench)
        bench.clear()
        panels.discardMissing(in: bench)
        #expect(panels.visible(in: bench).isEmpty)
    }

    @Test("Slider movement queues every detent in order and recentring emits no edges")
    func sliderQueueAndScope() {
        let fixture = Fixture()
        let bench = fixture.bench
        let encoder = fixture.encoder
        fixture.pullUp(.a)
        fixture.pullUp(.b)
        fixture.pullUp(.switch1)
        #expect(fixture.ab == "11")
        #expect(encoder.pins.values.allSatisfy { $0.driveState == .highImpedance })
        #expect(bench.assignScopeProbe(.netPin(fixture.terminal(.a)), to: 0))
        #expect(bench.assignScopeProbe(.netPin(fixture.terminal(.b)), to: 1))
        bench.scope.setRunning(true)
        bench.refreshScope()
        var motion = EncoderSliderMotion()
        bench.rotateEncoder(encoder, by: motion.move(to: 5))
        motion.recenter()
        #expect(motion.offset == 0)
        bench.rotateEncoder(encoder, by: motion.move(to: -3))
        motion.recenter()
        // Reverse direction twice before any electrical event is serviced.
        bench.rotateEncoder(encoder, by: motion.move(to: -2))
        bench.rotateEncoder(encoder, by: motion.move(to: 2))
        motion.recenter()

        bench.setPressed(true, for: encoder)
        #expect(encoder.pin(.switch1).state == .low)
        #expect(fixture.ab == "11")
        let expected = Array(repeating: Self.clockwise, count: 5).flatMap { $0 }
            + Array(repeating: Self.anticlockwise, count: 5).flatMap { $0 }
            + Array(repeating: Self.clockwise, count: 4).flatMap { $0 }
        var observed: [String] = []
        for (i, _) in expected.enumerated() {
            bench.serviceSimulation(until: (Double(i) + 1.25) * encoder.transitionInterval)
            observed.append(fixture.ab)
            if i == 3 {
                #expect(encoder.pin(.switch1).state == .low)
                bench.setPressed(false, for: encoder)
                #expect(encoder.pin(.switch1).state == .high)
                #expect(fixture.ab == "11")
            }
        }
        #expect(observed == expected)
        #expect(encoder.shaftStep == 16)
        #expect(!bench.hasRunningClocks)
        let times = fixture.transitionTimes
        #expect(times.count == expected.count)
        for (i, time) in times.enumerated() {
            #expect(abs(time - Double(i + 1) * encoder.transitionInterval) < 1e-9)
        }
        bench.serviceSimulation(until: 1)
        #expect(fixture.transitionTimes == times)
    }

    @Test("Twenty detents make one revolution in both directions")
    func revolution() {
        let fixture = Fixture()
        for count in [19, 1, -19, -1] {
            let before = fixture.encoder.shaftStep
            fixture.bench.rotateEncoder(fixture.encoder, by: count)
            fixture.bench.serviceSimulation(until: fixture.bench.servicedTime + 0.5)
            #expect(fixture.encoder.shaftStep == (before + count * 4 + 80) % 80)
        }
        #expect(fixture.encoder.shaftRadians == 0)
        #expect(fixture.encoder.closedConnections.isEmpty)
    }

    @Test("A, B and push contacts independently drive grounded RC and Schmitt inputs")
    func debounce() {
        let fixture = Fixture()
        let chip = CD40106()
        fixture.bench.add("Schmitt", component: chip)
        let chipID = fixture.bench.parts.last!.id
        let inputs = [RotaryEncoder.Terminal.a, .b, .switch1]
        for (index, pin) in inputs.enumerated() {
            fixture.pullUp(pin)
            let cap = Capacitor(.small)
            fixture.bench.add("C", component: cap)
            let capID = fixture.bench.parts.last!.id
            fixture.connect(fixture.terminal(pin), .init(partID: capID, pinNumber: 1))
            fixture.connect(.init(partID: fixture.groundID, pinNumber: 1), .init(partID: capID, pinNumber: 2))
            fixture.connect(fixture.terminal(pin), .init(partID: chipID, pinNumber: CD40106.gatePins[index].0))
        }
        func outputs() -> [LogicState] {
            CD40106.gatePins.prefix(3).map { chip.pins[$0.1]!.driveState }
        }
        fixture.bench.serviceSimulation(until: 0.020)
        #expect(outputs() == [.low, .low, .low])
        fixture.bench.rotateEncoder(fixture.encoder, by: 1)
        fixture.bench.serviceSimulation(until: 0.0251)
        #expect(outputs() == [.high, .low, .low])
        fixture.bench.setPressed(true, for: fixture.encoder)
        #expect(outputs() == [.high, .low, .high])
        fixture.bench.serviceSimulation(until: 0.0301)
        #expect(outputs() == [.high, .high, .high])
        fixture.bench.setPressed(false, for: fixture.encoder)
        fixture.bench.serviceSimulation(until: 0.0311)
        #expect(outputs() == [.high, .high, .low])
        fixture.bench.serviceSimulation(until: 0.0351)
        #expect(outputs() == [.high, .high, .low])
        fixture.bench.serviceSimulation(until: 0.0361)
        #expect(outputs() == [.low, .high, .low])
        fixture.bench.serviceSimulation(until: 0.0411)
        #expect(outputs() == [.low, .low, .low])
    }

    @Test("Save/Open and duplication preserve encoder interval and wiring without pending movement")
    func archiveAndDuplicate() throws {
        let fixture = Fixture()
        fixture.pullUp(.a)
        let bench = fixture.bench
        bench.setEncoderInterval(0.008, for: fixture.encoder)
        bench.rotateEncoder(fixture.encoder, by: 2)
        let data = try WorkbenchArchive(bench: bench).encoded()
        let archive = try JSONDecoder().decode(WorkbenchArchive.self, from: data)
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(archive)
        let part = try #require(reopened.parts.first { $0.id == fixture.id })
        let encoder = try #require(part.component as? RotaryEncoder)
        #expect(encoder.transitionInterval == 0.008)
        #expect(reopened.wires.count == bench.wires.count)
        #expect(encoder.pin(.common).supplyRail == .ground)
        #expect(encoder.shaftStep == 0)
        #expect(!reopened.hasRunningClocks)
        let copy = try reopened.copyParts([part.id])
        let ids = try reopened.pasteParts(copy, by: .init(width: 100, height: 0))
        let duplicated = try #require(reopened.parts.first { ids.contains($0.id) }?.component as? RotaryEncoder)
        #expect(duplicated !== encoder)
        #expect(duplicated.transitionInterval == encoder.transitionInterval)
        #expect(duplicated.pins.keys.sorted() == Array(1...5))
    }

    @Test("KiCad netlist imports A, B, C, S1 and S2 with their named pad identities")
    func kiCadNetlist() throws {
        let preview = try CircuitImportPreview.read("""
        (export (components
          (comp (ref SW1) (value RotaryEncoder_Switch)
            (footprint "Rotary_Encoder:RotaryEncoder_Alps_EC11E-Switch_Vertical_H20mm")
            (libsource (lib Device) (part RotaryEncoder_Switch))))
          (nets (net (code 1) (name "/A") (node (ref SW1) (pin A)))
                (net (code 2) (name "/B") (node (ref SW1) (pin B)))
                (net (code 3) (name "GND") (node (ref SW1) (pin C)) (node (ref SW1) (pin S2)))
                (net (code 4) (name "/BUTTON") (node (ref SW1) (pin S1)))))
        """, filenameExtension: "net")
        let bench = Workbench(timeSource: { 0 })
        bench.importCircuit(preview, replacing: false)
        let part = try #require(bench.parts.first { $0.reference == "SW1" })
        let encoder = try #require(part.component as? RotaryEncoder)
        #expect(RotaryEncoder.Terminal.allCases.map { encoder.pin($0).name } == ["A", "B", "C", "S1", "S2"])
        #expect(encoder.pin(.common).supplyRail == .ground)
        #expect(encoder.pin(.switch2).supplyRail == .ground)
        #expect(encoder.pin(.switch1).state == .highImpedance)
        bench.setPressed(true, for: encoder)
        #expect(encoder.pin(.switch1).state == .low)
    }

    @Test("Native physical pad orientation follows the verified KiCad footprint")
    func physicalGeometry() {
        let fixture = Fixture()
        let symbol = KiCadSymbol.rotaryEncoderPhysical
        let pins = Dictionary(uniqueKeysWithValues: symbol.terminals.map { ($0.name, $0.position) })
        #expect(pins["A"]!.y < pins["C"]!.y)
        #expect(pins["C"]!.y < pins["B"]!.y)
        #expect(pins["S2"]!.y < pins["S1"]!.y)
        #expect(pins["S1"]!.x > pins["A"]!.x)

        let part = fixture.bench.parts.first { $0.id == fixture.id }!
        for appearance in [ComponentAppearance.schematic, .physicalDIP] {
            for turns in 0..<4 {
                let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                #expect(geometry.pins.keys.sorted() == Array(1...5))
                #expect(geometry.pins.values.allSatisfy { point in
                    point.x.truncatingRemainder(dividingBy: 10) == 0 &&
                    point.y.truncatingRemainder(dividingBy: 10) == 0
                })
            }
        }
    }

    @Test("Embedded KiCad encoder geometry keeps every lettered terminal through rotation")
    func kiCadSchematic() throws {
        let preview = try CircuitImportPreview.read("""
        (kicad_sch (version 20250114)
          (lib_symbols (symbol "Device:RotaryEncoder_Switch"
            (symbol "RotaryEncoder_Switch_1_1"
              (pin passive line (at -7.62 2.54 0) (length 2.54) (name "A") (number "A"))
              (pin passive line (at -7.62 -2.54 0) (length 2.54) (name "B") (number "B"))
              (pin passive line (at -7.62 0 0) (length 2.54) (name "C") (number "C"))
              (pin passive line (at 7.62 2.54 180) (length 2.54) (name "S1") (number "S1"))
              (pin passive line (at 7.62 -2.54 180) (length 2.54) (name "S2") (number "S2")))))
          (symbol (lib_id "Device:RotaryEncoder_Switch") (at 100.33 100.33 90) (unit 1)
            (property "Reference" "SW1" (at 100.33 100.33 0))
            (property "Value" "RotaryEncoder_Switch" (at 100.33 100.33 0))))
        """, filenameExtension: "kicad_sch")
        let bench = Workbench(timeSource: { 0 })
        bench.importCircuit(preview, replacing: false)
        let part = try #require(bench.parts.first { $0.reference == "SW1" })
        let drawing = try #require(part.importedSymbol)
        #expect(drawing.pins.map(\.id).sorted() == Array(1...5))
        #expect(drawing.gridPinOffsets?.count == 5)
        #expect(bench.rotations[part.id] == 3)
    }
}
