import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct CD4071BTests {
    // Pin pairs and outputs from the TI functional diagram, independent of QuadGate.
    private let gates = [(1, 2, 3), (5, 6, 4), (8, 9, 10), (12, 13, 11)]

    private func outputs(_ chip: CD4071B) -> [LogicState] {
        gates.map { chip.pins[$0.2]!.driveState }
    }

    @Test
    func allBinaryCombinations() {
        let chip = CD4071B()
        for mask in 0..<256 {
            for (index, (a, b, _)) in gates.enumerated() {
                chip.pins[a]!.receive(mask & (1 << (2 * index)) == 0 ? .low : .high)
                chip.pins[b]!.receive(mask & (2 << (2 * index)) == 0 ? .low : .high)
            }
            chip.evaluate()
            let expected: [LogicState] = gates.indices.map { mask & (3 << (2 * $0)) == 0 ? .low : .high }
            #expect(outputs(chip) == expected, "Input mask \(mask)")
        }
    }

    @Test(arguments: [LogicState.undefined, .highImpedance])
    func unknownAndFloatingInputs(unresolved: LogicState) {
        let chip = CD4071B()
        for (a, b, _) in gates {
            chip.pins[a]!.receive(.low)
            chip.pins[b]!.receive(.low)
        }
        for (index, (a, b, _)) in gates.enumerated() {
            for (input, other) in [(a, b), (b, a)] {
                chip.pins[input]!.receive(unresolved)
                for (state, result) in [(LogicState.low, LogicState.undefined),
                                        (.high, .high), (.undefined, .undefined), (.highImpedance, .undefined)] {
                    chip.pins[other]!.receive(state)
                    chip.evaluate()
                    let expected: [LogicState] = gates.indices.map { $0 == index ? result : .low }
                    #expect(outputs(chip) == expected)
                }
                chip.pins[input]!.receive(.low)
                chip.pins[other]!.receive(.low)
            }
        }
    }

    @Test
    func datasheetPinoutAndRotationInBothViews() throws {
        let chip = CD4071B()
        let bench = Workbench(timeSource: { 0 })
        bench.add("CD4071B", component: chip)
        let part = try #require(bench.parts.first)
        #expect(Set(chip.pins.keys) == Set(1...14))
        for (inputA, inputB, output) in gates {
            #expect(chip.pins[inputA]?.direction == .input)
            #expect(chip.pins[inputB]?.direction == .input)
            #expect(chip.pins[output]?.direction == .output)
        }
        #expect(chip.supplyPins.vss == 7 && chip.pins[7]?.name == "VSS" && chip.pins[7]?.direction == .power)
        #expect(chip.supplyPins.vdd == 14 && chip.pins[14]?.name == "VDD" && chip.pins[14]?.direction == .power)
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
        let origin = CGPoint(x: 100, y: 100)
        for appearance in [ComponentAppearance.schematic, .physicalDIP] {
            let base = SchematicPartGeometry(part: part, turns: 0, appearance: appearance)
            if appearance == .schematic { #expect(base.packageLayout != nil) }
            for turns in 0..<4 {
                let layout = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
                #expect(Set(layout.pins.keys) == Set(1...14))
                let endpoints = try (1...14).map {
                    try #require(layout.location(of: $0, at: origin, turns: turns, imported: false))
                }
                #expect(Set(endpoints).count == 14)
                #expect(endpoints.allSatisfy { WorkbenchWire.snap($0) == $0 })
                if turns != 0 {
                    let pin1 = try #require(base.location(of: 1, at: origin, turns: 0, imported: false))
                    #expect(endpoints[0] != pin1)
                }
            }
        }
    }

    @Test
    func sharedSupplySaveReopenAndDuplicate() throws {
        let bench = Workbench(timeSource: { 0 })
        let chip = CD4071B()
        let source = WorkbenchSwitch(showsValue: true)
        bench.add("CD4071B", component: chip)
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.add("Logic Input", component: source)
        let ids = bench.parts.map(\.id)
        let (gate, vdd, vss, input) = (ids[0], ids[1], ids[2], ids[3])
        func wire(_ a: Int, _ pa: Int, _ b: Int, _ pb: Int) {
            bench.select(.init(partID: a, pinNumber: pa))
            bench.select(.init(partID: b, pinNumber: pb))
        }
        for (a, b, _) in gates {
            wire(input, 1, gate, a)
            wire(vss, 1, gate, b)
        }
        let low = Array(repeating: LogicState.low, count: 4)
        let high = Array(repeating: LogicState.high, count: 4)
        let unknown = Array(repeating: LogicState.undefined, count: 4)
        #expect(outputs(chip) == low)
        bench.toggle(source)
        #expect(outputs(chip) == high)
        bench.setPowerMode(.explicit)
        #expect(outputs(chip) == unknown)
        wire(vdd, 1, gate, 14)
        let supplyWire = try #require(bench.wires.last?.id)
        #expect(outputs(chip) == unknown)
        wire(vss, 1, gate, 7)
        #expect(outputs(chip) == high)

        bench.removeWire(try #require(bench.wires.last?.id))
        #expect(outputs(chip) == unknown)
        wire(vdd, 1, gate, 7)
        #expect(bench.powerStates[gate] == .incorrect && outputs(chip) == unknown)
        bench.removeWire(try #require(bench.wires.last?.id))
        wire(vss, 1, gate, 7)
        #expect(outputs(chip) == high)

        bench.removeWire(supplyWire)
        #expect(outputs(chip) == unknown)
        wire(vdd, 1, gate, 14)
        #expect(outputs(chip) == high)

        bench.setComponentAppearance(.physicalDIP)
        bench.rotatePart(gate, by: 1)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).chipsim")
        defer { try? FileManager.default.removeItem(at: url) }
        try bench.save(to: url)
        let data = try Data(contentsOf: url)
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: data), at: url)
        let restored = try #require(reopened.parts.first?.component as? CD4071B)
        #expect(reopened.powerMode == .explicit && reopened.componentAppearance == .physicalDIP)
        #expect(reopened.rotations[gate] == 1)
        #expect(try WorkbenchArchive(bench: reopened).encoded() == data)
        #expect(outputs(restored) == high)

        let copy = try reopened.copyParts(Set(ids))
        let newIDs = try reopened.pasteParts(copy, by: CGSize(width: 600, height: 300))
        let duplicatePart = try #require(reopened.parts.first { newIDs.contains($0.id) && $0.component is CD4071B })
        let duplicate = try #require(duplicatePart.component as? CD4071B)
        #expect(duplicate !== restored && duplicatePart.reference != reopened.parts.first?.reference)
        #expect(reopened.rotations[duplicatePart.id] == 1)
        #expect(outputs(duplicate) == high)
        let restoredSource = try #require(reopened.parts.first { $0.id == input }?.component as? WorkbenchSwitch)
        reopened.toggle(restoredSource)
        #expect(outputs(restored) == low && outputs(duplicate) == high)
    }
}
