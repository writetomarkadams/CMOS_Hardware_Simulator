import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct StandaloneGateTests {
    // One non-A unit per pinout family, to catch implicit sequential numbering.
    @Test(arguments: [MultiUnitChip.and, .or, .nand, .xor, .hc00, .hc02, .hc04,
                      .hc08, .hc14, .hc32, .hc86, .inverter])
    func physicalMappingAndRotation(kind: MultiUnitChip) throws {
        let bench = Workbench()
        let unitIndex = kind == .hc02 || kind == .hc04 || kind == .hc14 || kind == .inverter ? 3 : 1
        bench.addUnit(kind.units[unitIndex], kind: kind)
        let part = try #require(bench.parts.first)
        let package = try #require(DIPPackage(part: part))
        let (inputs, output): ([Int], Int) = switch kind {
        case .and, .or, .nand, .xor: ([5, 6], 4)
        case .hc02: ([11, 12], 13)
        case .hc04, .hc14, .inverter: ([9], 8)
        default: ([4, 5], 6)
        }
        #expect(Set(package.endpoints.keys) == Set(inputs + [output]))
        #expect(package.pins.allSatisfy { $0 === part.component.pins[$0.number] })
        #expect(inputs.allSatisfy { package.isLeft($0) && part.pins[$0]?.direction == .input })
        #expect(!package.isLeft(output) && part.pins[output]?.direction == .output)

        let position = CGPoint(x: 63, y: 82)
        for turns in 0..<4 {
            let physical = SchematicPartGeometry(part: part, turns: turns, appearance: .physicalDIP)
            let schematic = SchematicPartGeometry(part: part, turns: turns, appearance: .schematic)
            #expect(physical.pins == package.endpoints)
            #expect(schematic.pins != physical.pins)
            let center = schematic.canvasOrigin(at: position, imported: false)
            #expect(physical.canvasOrigin(at: position, imported: false) == center)
            for (pin, point) in package.endpoints {
                let offset = CGPoint(x: point.x - package.size.width / 2, y: point.y - package.size.height / 2)
                    .schematicRotated(turns)
                let location = try #require(physical.location(of: pin, at: position, turns: turns, imported: false))
                #expect(location == CGPoint(x: center.x + offset.x, y: center.y + offset.y))
                #expect(location == WorkbenchWire.snap(location))
            }
        }
    }

    @Test(arguments: [MultiUnitChip.and, .or, .nand, .xor, .hc00, .hc02, .hc04,
                      .hc08, .hc14, .hc32, .hc86, .inverter])
    func fourStateTruthTablesInBothPowerModes(kind: MultiUnitChip) throws {
        let bench = Workbench()
        bench.addNextUnit(for: kind)
        let part = try #require(bench.parts.first)
        let inputs = part.pins.values.filter { $0.direction == .input }.sorted { $0.number < $1.number }
        let output = terminal(part.id, try #require(part.pins.values.first { $0.direction == .output }).number)
        let sources = inputs.map { _ in WorkbenchSwitch() }
        for (source, input) in zip(sources, inputs) {
            bench.add("Input", component: source)
            connect(bench, terminal(bench.parts.last!.id, 1), terminal(part.id, input.number))
        }
        let trigger = WorkbenchSwitch()
        bench.add("Unused", component: trigger)

        let states: [LogicState] = [.low, .high, .undefined, .highImpedance]
        for mode in PowerMode.allCases {
            bench.setPowerMode(mode)
            for a in states {
                for b in states {
                    sources[0].pins[1]!.drive(a)
                    sources.dropFirst().first?.pins[1]!.drive(b)
                    bench.toggle(trigger)
                    #expect(bench.powerStates[part.id] == .powered)
                    #expect(bench.readings[output] == expected(kind, a, b), "\(kind) \(mode) \(a)/\(b)")
                }
            }
        }
    }

    @Test func existingWiresAndArchiveFollowPhysicalPins() throws {
        let bench = Workbench()
        bench.setPowerMode(.explicit)
        bench.addUnit(MultiUnitChip.or.units[1], kind: .or)
        bench.add("High", component: WorkbenchPower(.fiveVolts))
        bench.add("Output", component: WorkbenchLED())
        let part = try #require(bench.parts.first)
        let input = terminal(part.id, 5), output = terminal(part.id, 4)
        connect(bench, terminal(2, 1), input)
        bench.select(output)
        bench.addBend(at: CGPoint(x: 500, y: 210))
        bench.select(terminal(3, 1))
        bench.placeNewPart(part.id, at: CGPoint(x: 190, y: 130))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let before = try encoder.encode(bench.wires)
        let net = try #require(bench.circuitNet(at: output))

        bench.setComponentAppearance(.physicalDIP)
        bench.rotatePart(part.id, by: 1)
        #expect(try encoder.encode(bench.wires) == before)
        #expect(bench.circuitNet(at: output) === net)
        #expect(bench.readings[terminal(3, 1)] == .high)
        let saved = try WorkbenchArchive(bench: bench).encoded()
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: saved))
        #expect(reopened.componentAppearance == .physicalDIP)
        #expect(reopened.rotations[part.id] == 1)
        #expect(reopened.parts.first?.reference == part.reference)
        #expect(try encoder.encode(reopened.wires) == before)
        #expect(reopened.readings[terminal(3, 1)] == .high)
        let wire = try #require(reopened.wires.last)
        let start = try location(of: output, in: reopened)
        let end = try location(of: terminal(3, 1), in: reopened)
        #expect(wire.first == output && wire.second == terminal(3, 1))
        let route = wire.route(from: start, to: end)
        #expect(route.first == start)
        #expect(route.last == end)
        #expect(route.contains(CGPoint(x: 500, y: 210)))
        #expect(zip(route, route.dropFirst()).allSatisfy { $0.x == $1.x || $0.y == $1.y })
        let restoredNet = try #require(reopened.circuitNet(at: output))
        #expect(reopened.circuitNet(at: terminal(3, 1)) === restoredNet)
    }

    @Test func placedSharedPowerUnitRetainsExplicitRailChecks() throws {
        let bench = Workbench()
        bench.setPowerMode(.explicit)
        bench.addNextUnit(for: .inverter)
        let gate = try #require(bench.parts.first)
        let package = try #require(gate.unitPlacement?.packageID)
        let output = terminal(gate.id, 2)
        bench.add("Low", component: WorkbenchPower(.ground))
        bench.add("High", component: WorkbenchPower(.fiveVolts))
        connect(bench, terminal(2, 1), terminal(gate.id, 1))
        #expect(bench.readings[output] == .high)

        bench.addUnit(MultiUnitChip.inverter.powerUnit, kind: .inverter, to: package)
        let power = try #require(bench.parts.last)
        #expect(DIPPackage(part: power) == nil)
        #expect(bench.readings[output] == .undefined)
        connect(bench, terminal(2, 1), terminal(power.id, 7))
        connect(bench, terminal(3, 1), terminal(power.id, 14))
        #expect(bench.readings[output] == .high)
        bench.removeWire(try #require(bench.wires.last).id)
        #expect(bench.readings[output] == .undefined)
        bench.removePart(power.id)
        #expect(bench.readings[output] == .high)
    }

    private func location(of terminal: WorkbenchTerminal, in bench: Workbench) throws -> CGPoint {
        let part = try #require(bench.parts.first { $0.id == terminal.partID })
        let turns = bench.rotations[part.id, default: 0]
        let geometry = SchematicPartGeometry(part: part, turns: turns, appearance: bench.componentAppearance)
        return try #require(geometry.location(of: terminal.pinNumber, at: bench.positions[part.id] ?? .zero,
                                               turns: turns, imported: false))
    }

    private func terminal(_ id: Int, _ pin: Int) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: id, pinNumber: pin)
    }

    private func connect(_ bench: Workbench, _ a: WorkbenchTerminal, _ b: WorkbenchTerminal) {
        bench.select(a)
        bench.select(b)
    }

    private func expected(_ kind: MultiUnitChip, _ a: LogicState, _ b: LogicState) -> LogicState {
        switch kind {
        case .and, .nand, .hc00, .hc08:
            let and: LogicState = [a, b].contains(.low) ? .low : (a == .high && b == .high ? .high : .undefined)
            return kind == .nand || kind == .hc00 ? and.inverted : and
        case .or, .hc02, .hc32:
            let or: LogicState = [a, b].contains(.high) ? .high : (a == .low && b == .low ? .low : .undefined)
            return kind == .hc02 ? or.inverted : or
        case .xor, .hc86:
            guard [a, b].allSatisfy({ $0 == .low || $0 == .high }) else { return .undefined }
            return a == b ? .low : .high
        default:
            return a.inverted
        }
    }
}
