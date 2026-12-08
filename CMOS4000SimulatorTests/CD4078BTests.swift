import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct CD4078BTests {
    // Independent fixture transcribed from TI's terminal assignment and output equations.
    private let inputs = [2, 3, 4, 5, 9, 10, 11, 12]

    private func expectOutputs(_ chip: CD4078B, or: LogicState, nor: LogicState) {
        #expect(chip.pins[1]?.driveState == or)
        #expect(chip.pins[13]?.driveState == nor)
    }

    @Test(arguments: Array(0..<256))
    func binaryTruthTable(mask: Int) {
        let chip = CD4078B()
        for (bit, pin) in inputs.enumerated() {
            chip.pins[pin]!.receive(mask & (1 << bit) == 0 ? .low : .high)
        }
        chip.evaluate()
        expectOutputs(chip, or: mask == 0 ? .low : .high, nor: mask == 0 ? .high : .low)
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func unknownAndFloatingInputs(unresolved: LogicState) {
        let chip = CD4078B()
        for (index, pin) in inputs.enumerated() {
            let other = inputs[(index + 1) % inputs.count]
            for input in inputs { chip.pins[input]!.receive(.low) }
            chip.pins[pin]!.receive(unresolved)
            chip.evaluate()
            expectOutputs(chip, or: .undefined, nor: .undefined)
            chip.pins[other]!.receive(.high)
            chip.evaluate()
            expectOutputs(chip, or: .high, nor: .low)
        }
        for input in inputs { chip.pins[input]!.receive(unresolved) }
        chip.evaluate()
        expectOutputs(chip, or: .undefined, nor: .undefined)
    }

    @Test
    func datasheetPinoutAndBothViewGeometries() throws {
        let chip = CD4078B()
        let bench = Workbench(timeSource: { 0 })
        bench.add("CD4078B", component: chip)
        let part = try #require(bench.parts.first)
        #expect(Set(chip.pins.keys) == Set(1...14))
        for (number, name) in zip(inputs, "ABCDEFGH") {
            #expect(chip.pins[number]?.number == number)
            #expect(chip.pins[number]?.name == String(name))
            #expect(chip.pins[number]?.direction == .input)
            chip.pins[number]!.receive(.low)
        }
        #expect(chip.pins[1]?.direction == .output && chip.pins[1]?.name == "K (OR)")
        #expect(chip.pins[13]?.direction == .output && chip.pins[13]?.name == "J (NOR)")
        #expect(chip.supplyPins.vss == 7 && chip.pins[7]?.name == "VSS" && chip.pins[7]?.direction == .power)
        #expect(chip.supplyPins.vdd == 14 && chip.pins[14]?.name == "VDD" && chip.pins[14]?.direction == .power)
        for number in [6, 8] {
            #expect(chip.pins[number]?.direction == .noConnect)
            chip.pins[number]!.receive(.high)
        }
        chip.evaluate()
        expectOutputs(chip, or: .low, nor: .high)
        #expect([6, 8].allSatisfy { chip.pins[$0]?.driveState == .highImpedance })

        let symbol = try #require(part.librarySymbol)
        let terminals = Dictionary(uniqueKeysWithValues: symbol.terminals.map { ($0.id, $0) })
        #expect(Set(terminals.keys) == Set(1...14).subtracting([6, 8]))
        #expect(terminals[1]?.style == "line" && terminals[1]?.name == "OR")
        #expect(terminals[13]?.style == "inverted" && terminals[13]?.name == "NOR")
        let dip = try #require(DIPPackage(part: part))
        #expect(dip.pins.map(\.number) == Array(1...14))
        for left in 1...7 {
            let leftPoint = try #require(dip.endpoints[left])
            let rightPoint = try #require(dip.endpoints[15 - left])
            #expect(dip.isLeft(left) && !dip.isLeft(15 - left))
            #expect(leftPoint.x < rightPoint.x && leftPoint.y == rightPoint.y)
            if left > 1 {
                let previous = try #require(dip.endpoints[left - 1])
                #expect(previous.y < leftPoint.y)
            }
        }
        for appearance in [ComponentAppearance.schematic, .physicalDIP] {
            for turns in 0..<4 {
                let layout = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                let expected = appearance == .schematic ? Set(terminals.keys) : Set(1...14)
                #expect(Set(layout.pins.keys) == expected)
                let endpoints = try expected.map { pin in
                    try #require(layout.location(of: pin, at: CGPoint(x: 100, y: 100),
                                                 turns: turns, imported: false))
                }
                #expect(Set(endpoints).count == expected.count)
                #expect(endpoints.allSatisfy { WorkbenchWire.snap($0) == $0 })
            }
        }
    }

    @Test
    func powerModesSaveReopenAndDuplicate() throws {
        let bench = Workbench(timeSource: { 0 })
        let chip = CD4078B()
        bench.add("CD4078B", component: chip)
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("GND", component: WorkbenchPower(.ground))
        let source = WorkbenchSwitch(showsValue: true)
        bench.add("Logic Input", component: source)
        bench.add("OR LED", component: WorkbenchLED())
        bench.add("NOR LED", component: WorkbenchLED())
        let ids = bench.parts.map(\.id)
        let (gate, vdd, vss, input, orLED, norLED) = (ids[0], ids[1], ids[2], ids[3], ids[4], ids[5])
        func wire(_ a: Int, _ pa: Int, _ b: Int, _ pb: Int) {
            bench.select(.init(partID: a, pinNumber: pa))
            bench.select(.init(partID: b, pinNumber: pb))
        }
        for pin in inputs.dropFirst() { wire(vss, 1, gate, pin) }
        wire(input, 1, gate, 2)
        wire(gate, 1, orLED, 1)
        wire(gate, 13, norLED, 1)
        expectOutputs(chip, or: .low, nor: .high)
        bench.toggle(source)
        expectOutputs(chip, or: .high, nor: .low)
        bench.setPowerMode(.explicit)
        expectOutputs(chip, or: .undefined, nor: .undefined)
        wire(vdd, 1, gate, 14)
        expectOutputs(chip, or: .undefined, nor: .undefined)
        wire(vss, 1, gate, 7)
        expectOutputs(chip, or: .high, nor: .low)
        let groundWire = try #require(bench.wires.last?.id)
        bench.removeWire(groundWire)
        expectOutputs(chip, or: .undefined, nor: .undefined)
        wire(vdd, 1, gate, 7)
        expectOutputs(chip, or: .undefined, nor: .undefined)
        #expect(bench.powerStates[gate] == .incorrect)
        bench.removeWire(try #require(bench.wires.last?.id))
        wire(vss, 1, gate, 7)
        expectOutputs(chip, or: .high, nor: .low)

        bench.setComponentAppearance(.physicalDIP)
        bench.rotatePart(gate, by: 1)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).chipsim")
        defer { try? FileManager.default.removeItem(at: url) }
        try bench.save(to: url)
        let data = try Data(contentsOf: url)
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: data), at: url)
        let restored = try #require(reopened.parts.first?.component as? CD4078B)
        #expect(reopened.powerMode == .explicit && reopened.componentAppearance == .physicalDIP)
        #expect(reopened.rotations[gate] == 1)
        #expect(try WorkbenchArchive(bench: reopened).encoded() == data)
        expectOutputs(restored, or: .high, nor: .low)

        let copy = try reopened.copyParts(Set(ids))
        let newIDs = try reopened.pasteParts(copy, by: CGSize(width: 600, height: 300))
        let duplicatePart = try #require(reopened.parts.first { newIDs.contains($0.id) && $0.component is CD4078B })
        let duplicate = try #require(duplicatePart.component as? CD4078B)
        #expect(duplicate !== restored)
        #expect(duplicatePart.reference != reopened.parts.first?.reference)
        expectOutputs(duplicate, or: .high, nor: .low)
        let restoredSource = try #require(reopened.parts.first { $0.id == input }?.component as? WorkbenchSwitch)
        reopened.toggle(restoredSource)
        expectOutputs(restored, or: .low, nor: .high)
        expectOutputs(duplicate, or: .high, nor: .low)
    }
}
