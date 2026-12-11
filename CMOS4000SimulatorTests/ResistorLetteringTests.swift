import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ResistorLetteringTests {
    @Test func formatsRKMFromElectricalMagnitude() {
        let cases: [(Double, ResistanceUnit, String)] = [
            (0.47, .ohms, "R47"), (4.7, .ohms, "4R7"), (330, .ohms, "330R"),
            (1, .kilohms, "1K"), (4.7, .kilohms, "4K7"), (10, .kilohms, "10K"),
            (100, .kilohms, "100K"), (1, .megohms, "1M"), (4_700, .ohms, "4K7"),
            (0.00047, .kilohms, "R47"), (1_000, .kilohms, "1M"), (12.345, .ohms, "12R345")
        ]
        for (value, unit, expected) in cases {
            #expect(RKMNotation.resistance(value, unit: unit) == expected)
        }
    }

    @Test func letteringStaysOnCorrectSidesAtEveryQuarterTurn() {
        let center = CGPoint(x: 50, y: 40)
        for articleAxis in [CGPoint(x: 60, y: 0), CGPoint(x: 0, y: 60)] {
            for turns in 0...4 {
                let layout = ComponentLetteringLayout(center: center, axis: articleAxis, bodyHalfThickness: 8, turns: turns)
                let designation = CGPoint(x: layout.designation.x - center.x, y: layout.designation.y - center.y)
                    .schematicRotated(turns)
                let value = CGPoint(x: layout.value.x - center.x, y: layout.value.y - center.y)
                    .schematicRotated(turns)
                let isVertical = (turns.isMultiple(of: 2) == (articleAxis.x == 0))
                #expect(designation == (isVertical ? CGPoint(x: -18, y: 0) : CGPoint(x: 0, y: -18)))
                #expect(value == (isVertical ? CGPoint(x: 18, y: 0) : CGPoint(x: 0, y: 18)))
                #expect(layout.localTextAngle + Double(turns * 90) == (isVertical ? -90 : 0))
            }
        }
    }

    @Test func visibilityEditsPreserveLiveCircuitAndRoundTrip() throws {
        let bench = Workbench()
        let resistor = Resistor()
        resistor.setResistance(4.7, unit: .kilohms)
        bench.add("Resistor", component: resistor)
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        let terminal = WorkbenchTerminal(partID: 1, pinNumber: 1)
        let source = WorkbenchTerminal(partID: 2, pinNumber: 1)
        bench.select(source)
        bench.select(terminal)
        let net = try #require(bench.circuitNet(at: terminal))
        let reference = bench.parts[0].reference
        let readings = bench.readings
        let initial = try WorkbenchArchive(bench: bench).encoded()
        #expect(!String(decoding: initial, as: UTF8.self).contains("labelVisibility"))
        let defaults = Workbench()
        try defaults.open(JSONDecoder().decode(WorkbenchArchive.self, from: initial))
        #expect(defaults.parts[0].labelVisibility == .init())

        for (designation, value) in [(true, false), (false, true), (false, false), (true, true)] {
            let previous = bench.parts[0].labelVisibility
            let visibility = ComponentLabelVisibility(showsDesignation: designation, showsValue: value)
            bench.setComponentLabelVisibility(visibility, for: 1)
            #expect(bench.parts[0].labelVisibility == visibility)
            #expect(bench.parts[0].reference == reference)
            #expect(bench.circuitNet(at: terminal) === net)
            #expect(bench.readings == readings)
            #expect(resistor.value == 4.7 && resistor.unit == .kilohms)

            bench.undo()
            #expect(bench.parts[0].labelVisibility == previous)
            bench.redo()
            #expect(bench.parts[0].labelVisibility == visibility)
            #expect(bench.circuitNet(at: terminal) === net)

            let saved = Workbench()
            let data = try WorkbenchArchive(bench: bench).encoded()
            try saved.open(JSONDecoder().decode(WorkbenchArchive.self, from: data))
            #expect(saved.parts[0].labelVisibility == visibility)
            #expect(saved.circuitNet(at: terminal) === saved.circuitNet(at: source))
        }

        let hidden = ComponentLabelVisibility(showsDesignation: false, showsValue: false)
        bench.setComponentLabelVisibility(hidden, for: 1)
        let original = bench.positions[1] ?? CGPoint(x: 20, y: 20)
        let moved = CGPoint(x: 120, y: 130)
        bench.movePart(1, from: original, to: moved)
        #expect(bench.positions[1] == moved)
        for _ in 0..<4 { bench.rotatePart(1, by: 1) }
        #expect(bench.rotations[1] == 0)
        #expect(bench.parts[0].labelVisibility == hidden)
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: CGSize(width: 120, height: 0)).first)
        #expect(bench.parts.first { $0.id == copy }?.labelVisibility == hidden)
    }
}
