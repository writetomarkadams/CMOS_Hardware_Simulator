import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct TwoN7000Tests {
    private func terminal(_ id: Int, _ number: Int = 1) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: id, pinNumber: number)
    }

    private func wire(_ bench: Workbench, _ a: WorkbenchTerminal, _ b: WorkbenchTerminal) {
        bench.select(a)
        bench.select(b)
    }

    private func resistor(_ value: Double, _ unit: ResistanceUnit = .ohms) -> Resistor {
        let resistor = Resistor()
        resistor.setResistance(value, unit: unit)
        return resistor
    }

    func demonstration() -> (Workbench, WorkbenchSwitch) {
        let bench = Workbench()
        let control = WorkbenchSwitch(showsValue: true)
        let components: [(String, any LogicComponent, CGPoint)] = [
            ("+5V", WorkbenchPower(.fiveVolts), CGPoint(x: 460, y: 70)),
            ("Resistor", resistor(330), CGPoint(x: 460, y: 130)),
            ("LED_D3.0mm", LED3mm(), CGPoint(x: 500, y: 210)),
            ("2N7000", TwoN7000(), CGPoint(x: 390, y: 320)),
            ("Logic Input", control, CGPoint(x: 540, y: 435)),
            ("Resistor", resistor(10, .kilohms), CGPoint(x: 390, y: 490)),
            ("GND", WorkbenchPower(.ground), CGPoint(x: 370, y: 600))
        ]
        for (index, item) in components.enumerated() {
            bench.add(item.0, component: item.1)
            bench.placeNewPart(index + 1, at: item.2)
        }
        bench.setPowerMode(.explicit)
        bench.setComponentAppearance(.physicalDIP)
        bench.setLEDColour(.red, for: 3)
        bench.rotatePart(2, by: 1)
        bench.rotatePart(3, by: 1)
        bench.rotatePart(5, by: 2)
        bench.rotatePart(6, by: 1)
        wire(bench, terminal(1), terminal(2))
        wire(bench, terminal(2, 2), terminal(3, 2))
        func point(_ id: Int, _ number: Int) -> CGPoint {
            let position = bench.positions[id]!
            let turns = bench.rotations[id, default: 0]
            return SchematicPartGeometry(part: bench.parts[id - 1], turns: turns, appearance: .physicalDIP)
                .location(of: number, at: position, turns: turns, imported: false)!
        }
        let drain = point(4, 3)
        let cathode = point(3, 1)
        bench.select(terminal(3))
        bench.addBend(at: CGPoint(x: cathode.x - 20, y: cathode.y))
        bench.addBend(at: CGPoint(x: cathode.x - 20, y: drain.y + 20))
        bench.addBend(at: CGPoint(x: drain.x, y: drain.y + 20))
        bench.select(terminal(4, 3))
        wire(bench, terminal(7), terminal(4))
        let gate = point(4, 2)
        bench.select(terminal(5))
        bench.addBend(at: CGPoint(x: gate.x, y: point(5, 1).y))
        bench.select(terminal(4, 2))
        wire(bench, terminal(4, 2), terminal(6))
        wire(bench, terminal(6, 2), terminal(7))
        return (bench, control)
    }

    @Test func ledSwitchTransitionsAndArchive() throws {
        let (bench, control) = demonstration()
        let drain = terminal(4, 3)
        let gate = terminal(4, 2)
        let mosfet = try #require(bench.parts[3].component as? TwoN7000)
        #expect(bench.isStable)
        #expect(bench.illuminatedLEDs.isEmpty)
        #expect(bench.circuitNet(at: drain)?.dcVoltage != nil)
        bench.toggle(control)
        #expect(bench.isStable)
        #expect(bench.illuminatedLEDs == [3])
        let voltage = try #require(bench.circuitNet(at: drain)?.dcVoltage)
        #expect(abs(voltage - 3.2 * 5.3 / 355.3) < 1e-6)
        #expect(mosfet.gate.driveState == .highImpedance)

        #expect(bench.placeNetLabel("GATE", at: .terminal(gate)))
        #expect(bench.placeScopeProbe(.pin(drain)))
        let wiredPins = bench.wires.map { [$0.first, $0.second] }
        let netsBefore = bench.circuitNet(at: drain)
        let turnsBefore = bench.rotations[4, default: 0]
        bench.setComponentLabelVisibility(.init(showsValue: false), for: 4)
        for appearance in ComponentAppearance.allCases {
            bench.setComponentAppearance(appearance)
            for _ in 0..<4 {
                bench.rotatePart(4, by: 1)
                #expect(bench.wires.map { [$0.first, $0.second] } == wiredPins)
                #expect(bench.circuitNet(at: drain) === netsBefore)
                #expect(bench.illuminatedLEDs == [3])
            }
        }
        bench.undo()
        bench.redo()
        #expect(bench.rotations[4, default: 0] == turnsBefore)
        let duplicate = try #require(bench.pasteParts(bench.copyParts([4]), by: CGSize(width: 180, height: 0)).first)
        let copied = try #require(bench.parts.first { $0.id == duplicate })
        #expect(copied.component is TwoN7000)
        #expect(copied.labelVisibility == bench.parts[3].labelVisibility)
        bench.undo()
        bench.redo()

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".chipsim")
        defer { try? FileManager.default.removeItem(at: url) }
        try bench.save(to: url)
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: url)), at: url)
        #expect(reopened.parts[3].component is TwoN7000)
        #expect(reopened.parts[3].labelVisibility == bench.parts[3].labelVisibility)
        #expect(reopened.wires.map { [$0.first, $0.second] } == wiredPins)
        #expect(reopened.netLabels.contains { $0.name == "GATE" && $0.terminal == gate })
        #expect(reopened.scopeProbes == bench.scopeProbes)
        #expect(reopened.illuminatedLEDs == [3])
        bench.toggle(control)
        #expect(bench.illuminatedLEDs.isEmpty)
    }

    @Test func sourceReferenceAndBodyDiode() throws {
        let bench = Workbench()
        let supply = WorkbenchPower(.fiveVolts)
        let gate = WorkbenchSwitch()
        bench.add("2N7000", component: TwoN7000())
        bench.add("+5V", component: supply)
        bench.add("Gate", component: gate)
        bench.add("1K", component: resistor(1, .kilohms))
        bench.add("GND", component: WorkbenchPower(.ground))
        wire(bench, terminal(1), terminal(2))
        wire(bench, terminal(1, 2), terminal(3))
        wire(bench, terminal(1, 3), terminal(4))
        wire(bench, terminal(4, 2), terminal(5))
        let drain = terminal(1, 3)
        let expected = 4.35 / 1.01
        for _ in 0..<2 {
            let volts = try #require(bench.circuitNet(at: drain)?.dcVoltage)
            #expect(abs(volts - expected) < 1e-6)
            bench.toggle(gate)
        }

        // With S below D and VGS=0 the body diode blocks.
        let reversed = Workbench()
        reversed.add("2N7000", component: TwoN7000())
        reversed.add("GND", component: WorkbenchPower(.ground))
        reversed.add("+5V", component: WorkbenchPower(.fiveVolts))
        reversed.add("1K", component: resistor(1, .kilohms))
        wire(reversed, terminal(1), terminal(2))
        wire(reversed, terminal(1, 2), terminal(2))
        wire(reversed, drain, terminal(4))
        wire(reversed, terminal(4, 2), terminal(3))
        let reverse = try #require(reversed.circuitNet(at: drain)?.dcVoltage)
        #expect(reverse > 4.99999)
    }

    @Test func floatingContentionAndIntermediateBiasStayUnresolved() throws {
        let bench = Workbench()
        let mosfet = TwoN7000()
        bench.add("2N7000", component: mosfet)
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("1K", component: resistor(1, .kilohms))
        bench.add("10K", component: resistor(10, .kilohms))
        bench.add("10K", component: resistor(10, .kilohms))
        let drain = terminal(1, 3)
        let gate = terminal(1, 2)
        wire(bench, terminal(1), terminal(2))
        wire(bench, drain, terminal(4))
        wire(bench, terminal(4, 2), terminal(3))
        #expect(mosfet.gate.state == .highImpedance)
        #expect(bench.circuitNet(at: drain)?.state == .undefined)
        wire(bench, gate, terminal(5))
        wire(bench, terminal(5, 2), terminal(3))
        wire(bench, gate, terminal(6))
        wire(bench, terminal(6, 2), terminal(2))
        #expect(bench.circuitNet(at: drain)?.dcVoltage == nil)
        #expect(bench.circuitNet(at: drain)?.state == .undefined)
        wire(bench, gate, terminal(2))
        wire(bench, gate, terminal(3))
        #expect(mosfet.gate.state == .undefined)
        #expect(bench.circuitNet(at: drain)?.state == .undefined)
        #expect(mosfet.gate.driveState == .highImpedance)
    }

    @Test func pullDownBiasAndElevatedSource() throws {
        let (bench, _) = demonstration()
        let control = try #require(bench.wires.first { $0.first == terminal(5) })
        bench.removeWire(control.id)
        #expect(bench.circuitNet(at: terminal(4, 2))?.dcVoltage == 0)
        #expect(bench.illuminatedLEDs.isEmpty)

        let sourceGround = try #require(bench.wires.first { $0.second == terminal(4) })
        bench.removeWire(sourceGround.id)
        // An equal divider puts S at about 2.5 V. Gate HIGH is insufficient on-drive.
        bench.add("1K", component: resistor(1, .kilohms))
        bench.add("1K", component: resistor(1, .kilohms))
        wire(bench, terminal(4), terminal(8))
        wire(bench, terminal(8, 2), terminal(1))
        wire(bench, terminal(4), terminal(9))
        wire(bench, terminal(9, 2), terminal(7))
        let source = try #require(bench.circuitNet(at: terminal(4))?.dcVoltage)
        #expect(abs(source - 2.5) < 1e-5)
        wire(bench, terminal(4, 2), terminal(1))
        #expect(bench.circuitNet(at: terminal(4, 3))?.dcVoltage == nil)
        #expect(bench.circuitNet(at: terminal(4, 3))?.state == .undefined)
        #expect(bench.illuminatedLEDs.isEmpty)
    }

    @Test func physicalSchematicAndKiCadPinIdentities() throws {
        let bench = Workbench()
        bench.add("2N7000", component: TwoN7000())
        let part = bench.parts[0]
        let package = try #require(TO92Package(part: part))
        #expect(package.leads.map(\.name) == ["S", "G", "D"])
        #expect(package.leads.allSatisfy { part.pins[$0.number] === $0 })
        #expect(KiCadSymbol.twoN7000.terminals.map(\.name) == ["S", "G", "D"])
        for appearance in ComponentAppearance.allCases {
            for turns in 0..<4 {
                let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                #expect(Set(geometry.pins.keys) == [1, 2, 3])
                #expect(Set(geometry.pins.values.map { "\($0.x),\($0.y)" }).count == 3)
            }
        }

        let text = """
        (export (version "E")
          (components
            (comp (ref Q1) (value 2N7000) (footprint "Package_TO_SOT_THT:TO-92_Inline")
              (libsource (lib Transistor_FET) (part 2N7000)))
            (comp (ref Q2) (value 2N7002) (footprint "Package_TO_SOT_SMD:SOT-23")
              (libsource (lib Transistor_FET) (part 2N7002)))
            (comp (ref Q3) (value BS170) (footprint "Package_TO_SOT_THT:TO-92_Inline")
              (libsource (lib Transistor_FET) (part BS170))))
          (nets (net (code 1) (name GND) (node (ref Q1) (pin 1)))))
        """
        let preview = try CircuitImportPreview.read(text, filenameExtension: "net")
        #expect(preview.entries.map(\.model) == ["2N7000", nil, nil])
        let imported = Workbench()
        imported.importCircuit(preview, replacing: true)
        let importedPart = try #require(imported.parts.first { $0.component is TwoN7000 })
        #expect(importedPart.reference == "Q1")
        #expect(importedPart.pins[1]?.name == "S")
        #expect(imported.circuitNet(at: terminal(importedPart.id))?.state == .low)
    }
}
