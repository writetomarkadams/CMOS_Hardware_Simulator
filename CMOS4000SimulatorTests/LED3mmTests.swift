import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import CMOS4000Simulator

@MainActor
struct LED3mmTests {
    private func pin(_ id: Int, _ number: Int = 1) -> WorkbenchTerminal {
        WorkbenchTerminal(partID: id, pinNumber: number)
    }

    private func connect(_ bench: Workbench, _ first: WorkbenchTerminal, _ second: WorkbenchTerminal) {
        bench.select(first)
        bench.select(second)
    }

    @Test func seriesResistorLetsForwardBiasedLEDLight() throws {
        let bench = Workbench()
        let source = WorkbenchSwitch(showsValue: true)
        let resistor = Resistor()
        resistor.setResistance(330, unit: .ohms)
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.add("Resistor", component: resistor)
        bench.add("Switch", component: source)
        bench.add("GND", component: WorkbenchPower(.ground))

        #expect(bench.parts[0].reference == "D1")
        #expect(bench.parts[0].pins[1]?.name == "K")
        #expect(bench.parts[0].pins[2]?.name == "A")
        #expect(Set(SchematicPartGeometry(part: bench.parts[0], turns: 1).pins.keys) == [1, 2])
        connect(bench, pin(3), pin(2))
        connect(bench, pin(2, 2), pin(1, 2))
        bench.toggle(source)
        #expect(bench.illuminatedLEDs.isEmpty)
        connect(bench, pin(4), pin(1))
        #expect(bench.illuminatedLEDs == [1])
        let voltage = try #require(bench.circuitNet(at: pin(1, 2))?.dcVoltage)
        #expect(abs(voltage - (1.8 + 3.2 * 20 / 350)) < 1e-6)

        let reopened = Workbench()
        try reopened.open(WorkbenchArchive(bench: bench))
        #expect(reopened.parts[0].component is LED3mm)
        #expect(reopened.illuminatedLEDs == [1])
        #expect(try bench.pasteParts(bench.copyParts([1]), by: .zero) == [5])
        #expect(bench.illuminatedLEDs == [1])

        bench.toggle(source)
        #expect(bench.illuminatedLEDs.isEmpty)
        bench.toggle(source)
        let leads = bench.wires.filter { $0.second.partID == 1 }
        for lead in leads { bench.removeWire(lead.id) }
        connect(bench, pin(2, 2), pin(1))
        connect(bench, pin(4), pin(1, 2))
        #expect(bench.illuminatedLEDs.isEmpty)
    }

    @Test func appearanceChangesKeepLiveConnectionsAndIllumination() throws {
        let bench = Workbench()
        let source = WorkbenchSwitch(showsValue: true)
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.add("Switch", component: source)
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.add("LED_D3.0mm", component: LED3mm())
        let anode = pin(1, 2)
        let cathode = pin(1)
        connect(bench, pin(2), anode)
        connect(bench, pin(3), cathode)
        bench.select(anode)
        bench.finishWire(atLooseEnd: CGPoint(x: 390, y: 220))
        let junction = try #require(bench.junctions.keys.first)
        #expect(bench.placeNetLabel("LED_A", at: .terminal(anode)))
        #expect(bench.placeScopeProbe(.pin(anode)))
        bench.setComponentAppearance(.physicalDIP)

        let component = bench.parts[0].component
        let net = try #require(bench.circuitNet(at: anode))
        let wires = bench.wires.map(\.id)
        let labels = bench.netLabels
        let probes = bench.scopeProbes
        #expect(bench.parts[0].ledPhysicalAppearance == .side)
        #expect(!bench.illuminatedLEDs.contains(1))
        bench.toggle(source)
        #expect(bench.illuminatedLEDs.contains(1))

        bench.setLEDPhysicalAppearance(.top, for: 1)
        #expect(bench.parts[0].ledPhysicalAppearance == .top)
        #expect(bench.parts[3].ledPhysicalAppearance == .side)
        #expect(bench.parts[0].component === component)
        #expect(bench.circuitNet(at: anode) === net)
        #expect(bench.circuitNet(at: .junction(junction)) === net)
        #expect(bench.illuminatedLEDs.contains(1))
        #expect(bench.wires.map(\.id) == wires)
        #expect(bench.netLabels == labels)
        #expect(bench.scopeProbes == probes)

        bench.undo()
        #expect(bench.parts[0].ledPhysicalAppearance == .side)
        bench.redo()
        #expect(bench.parts[0].ledPhysicalAppearance == .top)
        #expect(bench.circuitNet(at: anode) === net)
        #expect(bench.scopeProbes == probes)
        bench.toggle(source)
        #expect(!bench.illuminatedLEDs.contains(1))

        let bytes = try WorkbenchArchive(bench: bench).encoded()
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: bytes))
        #expect(reopened.parts.map(\.ledPhysicalAppearance) == [.top, .side, .side, .side])
        #expect(reopened.netLabels == labels)
        #expect(reopened.scopeProbes == probes)
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: CGSize(width: 160, height: 0)).first)
        #expect(bench.parts.first { $0.id == copy }?.ledPhysicalAppearance == .top)
    }

    @Test func physicalPinGeometryTracksRotationAndMovement() throws {
        let bench = Workbench()
        bench.add("LED_D3.0mm", component: LED3mm())
        let initial = CGPoint(x: 40, y: 50)
        let moved = CGPoint(x: 90, y: 120)
        bench.placeNewPart(1, at: initial)
        let schematic = SchematicPartGeometry(part: bench.parts[0], turns: 0)
        for appearance in LEDPhysicalAppearance.allCases {
            bench.setLEDPhysicalAppearance(appearance, for: 1)
            let part = bench.parts[0]
            let geometry = SchematicPartGeometry(part: part, turns: 0, appearance: .physicalDIP)
            let center = geometry.canvasOrigin(at: initial, imported: false)
            let anodeOffset = appearance == .side ? CGPoint(x: -10, y: 40) : CGPoint(x: -40, y: 0)
            let cathodeOffset = appearance == .side ? CGPoint(x: 10, y: 40) : CGPoint(x: 40, y: 0)
            for turns in 0..<4 {
                for (number, offset) in [(2, anodeOffset), (1, cathodeOffset)] {
                    let expected = offset.schematicRotated(turns)
                    let end = try #require(geometry.location(of: number, at: initial, turns: turns, imported: false))
                    #expect(end == CGPoint(x: center.x + expected.x, y: center.y + expected.y))
                    let movedEnd = geometry.location(of: number, at: moved, turns: turns, imported: false)
                    #expect(movedEnd == CGPoint(x: end.x + 50, y: end.y + 70))
                    let importedEnd = geometry.location(of: number, at: initial, turns: turns, imported: true)
                    #expect(importedEnd == CGPoint(x: initial.x + expected.x, y: initial.y + expected.y))
                    let wire = WorkbenchWire(id: 1, first: pin(1, number), second: pin(2), bends: [])
                    #expect(wire.route(from: end, to: CGPoint(x: 500, y: 500)).first == end)
                }
            }

            let unchanged = SchematicPartGeometry(part: part, turns: 0)
            #expect(unchanged.ledPackage == nil)
            #expect(unchanged.pins == schematic.pins)
            #expect(unchanged.size == schematic.size)
        }
        #expect(NetLabelDirection.pin(2, on: bench.parts[0], appearance: .physicalDIP, turns: 1) == .up)
        #expect(NetLabelDirection.pin(1, on: bench.parts[0], appearance: .physicalDIP, turns: 1) == .down)
    }

    @Test func schematicCathodeBarAndPhysicalCathodeFlatFacePinOne() throws {
        let symbol = KiCadSymbol.led3mm
        let cathode = try #require(symbol.terminals.first { $0.id == 1 && $0.name == "K" })
        let anode = try #require(symbol.terminals.first { $0.id == 2 && $0.name == "A" })
        let cathodeEnd = cathode.position.x + cathode.inward.dx * cathode.length
        let anodeEnd = anode.position.x + anode.inward.dx * anode.length
        let bar = try #require(symbol.markings.first { points in
            points.count == 2 && points[0].x == points[1].x && points[0].y != points[1].y
        })
        #expect(cathode.position.x < cathodeEnd)
        #expect(bar[0].x == cathodeEnd)
        #expect(bar[0].x < anodeEnd)
        #expect(anodeEnd < anode.position.x)

        let top = LEDPhysicalPackage(appearance: .top)
        let physicalCathode = try #require(top.endpoints[1])
        let physicalAnode = try #require(top.endpoints[2])
        let lensBounds = top.lens.boundingRect
        let side = LEDPhysicalPackage(appearance: .side)
        #expect(lensBounds.height == 26)
        #expect(side.lens.boundingRect.width == 17)
        #expect(side.lens.boundingRect.height == 22)
        #expect(side.sideFlange.width == 20)
        #expect(physicalAnode.x < lensBounds.minX)
        #expect(physicalCathode.x > lensBounds.maxX)
        #expect(top.lens.contains(CGPoint(x: lensBounds.maxX - 1, y: physicalCathode.y - 6)))
        #expect(top.lens.contains(CGPoint(x: lensBounds.maxX - 1, y: physicalCathode.y + 6)))
    }

    @Test func compactSchematicMatchesKiCadProportionsAndGrid() throws {
        let resistor = try #require(KiCadSymbol.smallResistor)
        let led = KiCadSymbol.led3mm
        #expect(abs(led.body.width - 2.54) < 0.001)
        #expect(led.body.width < resistor.body.height)
        let span = try #require(led.terminals.last).position.x - (try #require(led.terminals.first)).position.x
        #expect(abs(span - 7.62) < 0.001)

        let bench = Workbench()
        bench.add("LED_D3.0mm", component: LED3mm())
        let part = bench.parts[0]
        let position = CGPoint(x: 40, y: 60)
        for turns in 0..<4 {
            let geometry = SchematicPartGeometry(part: part, turns: turns)
            let cathode = try #require(geometry.location(of: 1, at: position, turns: turns, imported: false))
            let anode = try #require(geometry.location(of: 2, at: position, turns: turns, imported: false))
            #expect(cathode == WorkbenchWire.snap(cathode))
            #expect(anode == WorkbenchWire.snap(anode))
            let offset = CGPoint(x: anode.x - cathode.x, y: anode.y - cathode.y)
            #expect(offset == CGPoint(x: 60, y: 0).schematicRotated(turns))
        }
        let physical = SchematicPartGeometry(part: part, turns: 0, appearance: .physicalDIP)
        #expect(physical.canvasOrigin(at: position, imported: false) == CGPoint(x: 180, y: 140))
    }

    @Test func letteringVisibilityIsIndependentOfLEDTerminalsAndAppearance() throws {
        let bench = Workbench()
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("GND", component: WorkbenchPower(.ground))
        let anode = pin(1, 2)
        let cathode = pin(1)
        connect(bench, pin(2), anode)
        connect(bench, pin(3), cathode)
        #expect(bench.placeNetLabel("EMIT", at: .terminal(anode)))
        #expect(bench.placeScopeProbe(.pin(cathode)))
        let aNet = try #require(bench.circuitNet(at: anode))
        let kNet = try #require(bench.circuitNet(at: cathode))
        let labels = bench.netLabels
        let probes = bench.scopeProbes

        #expect(bench.parts[0].labelVisibility == .init())
        for (designation, value) in [(false, true), (true, false), (false, false), (true, true)] {
            let previous = bench.parts[0].labelVisibility
            let visibility = ComponentLabelVisibility(showsDesignation: designation, showsValue: value)
            bench.setComponentLabelVisibility(visibility, for: 1)
            #expect(bench.parts[0].labelVisibility == visibility)
            bench.undo()
            #expect(bench.parts[0].labelVisibility == previous)
            bench.redo()
            #expect(bench.parts[0].labelVisibility == visibility)
            #expect(bench.circuitNet(at: anode) === aNet)
            #expect(bench.circuitNet(at: cathode) === kNet)
            #expect(bench.netLabels == labels && bench.scopeProbes == probes)
            #expect(bench.illuminatedLEDs == [1])
        }
        let hidden = ComponentLabelVisibility(showsDesignation: false, showsValue: false)
        bench.setComponentLabelVisibility(hidden, for: 1)
        bench.setComponentAppearance(.physicalDIP)
        bench.setLEDPhysicalAppearance(.top, for: 1)
        let bytes = try WorkbenchArchive(bench: bench).encoded()
        let reopened = Workbench()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: bytes))
        #expect(reopened.parts[0].labelVisibility == hidden)
        #expect(reopened.parts[0].ledPhysicalAppearance == .top)
        #expect(reopened.parts[0].name == "LED_D3.0mm")
        #expect(reopened.netLabels == labels && reopened.scopeProbes == probes)
        #expect(reopened.illuminatedLEDs == [1])
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: CGSize(width: 100, height: 0)).first)
        #expect(bench.parts.first { $0.id == copy }?.labelVisibility == hidden)
    }

    enum Bias: CaseIterable {
        case forward, reverse, disconnected
    }

    @Test(arguments: Bias.allCases)
    func supplyPolarityIsIndependentOfRepresentationAndRotation(_ bias: Bias) throws {
        let bench = Workbench()
        bench.setPowerMode(.explicit)
        let resistor = Resistor()
        resistor.setResistance(330, unit: .ohms)
        bench.add("LED_D3.0mm", component: LED3mm())
        bench.add("Resistor", component: resistor)
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("GND", component: WorkbenchPower(.ground))
        let drivenLED = pin(1, bias == .reverse ? 1 : 2)
        let returnLED = pin(1, bias == .reverse ? 2 : 1)
        connect(bench, pin(3), pin(2))
        connect(bench, pin(2, 2), drivenLED)
        if bias != .disconnected {
            connect(bench, pin(4), returnLED)
        }

        let expected: Set<Int> = bias == .forward ? [1] : []
        let drivenNet = try #require(bench.circuitNet(at: drivenLED))
        let returnNet = bench.circuitNet(at: returnLED)
        let wires = bench.wires.map(\.id)
        for turns in 0..<4 {
            #expect(bench.rotations[1, default: 0] == turns)
            bench.setComponentAppearance(.schematic)
            #expect(bench.illuminatedLEDs == expected)
            bench.setComponentAppearance(.physicalDIP)
            for appearance in LEDPhysicalAppearance.allCases {
                bench.setLEDPhysicalAppearance(appearance, for: 1)
                #expect(bench.illuminatedLEDs == expected)
                #expect(bench.circuitNet(at: drivenLED) === drivenNet)
                #expect(bench.circuitNet(at: returnLED) === returnNet)
                #expect(bench.wires.map(\.id) == wires)
            }
            if turns < 3 { bench.rotatePart(1, by: 1) }
        }

        let reopened = Workbench()
        let bytes = try WorkbenchArchive(bench: bench).encoded()
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: bytes))
        #expect(reopened.illuminatedLEDs == expected)
        #expect(reopened.rotations[1] == 3)
        #expect(reopened.parts[0].ledPhysicalAppearance == .top)
        #expect(reopened.circuitNet(at: drivenLED) === reopened.circuitNet(at: pin(2, 2)))
        if bias != .disconnected {
            #expect(reopened.circuitNet(at: returnLED) === reopened.circuitNet(at: pin(4)))
        }
    }

    @Test func importsMatchingKiCadSymbolAndFootprint() throws {
        let input = """
        (export (components
          (comp (ref D8) (value LED) (footprint LED_THT:LED_D3.0mm) (libsource (lib Device) (part LED)))
          (comp (ref D9) (value LED) (footprint LED_THT:LED_D5.0mm) (libsource (lib Device) (part LED))))
          (nets (net (code 1) (name GND) (node (ref D8) (pin 1)))
                (net (code 2) (name +5V) (node (ref D8) (pin 2)))))
        """
        let preview = try CircuitImportPreview.read(input, filenameExtension: "net")
        #expect(preview.supportedCount == 1)
        let bench = Workbench()
        _ = bench.importCircuit(preview, replacing: true)
        let part = try #require(bench.parts.first { $0.component is LED3mm })
        #expect(part.reference == "D8")
        let ground = try #require(bench.parts.first { ($0.component as? WorkbenchPower)?.rail == .ground })
        let supply = try #require(bench.parts.first { ($0.component as? WorkbenchPower)?.rail == .fiveVolts })
        #expect(bench.circuitNet(at: pin(part.id, 1)) === bench.circuitNet(at: pin(ground.id)))
        #expect(bench.circuitNet(at: pin(part.id, 2)) === bench.circuitNet(at: pin(supply.id)))
        #expect(bench.illuminatedLEDs == [part.id])
    }
}
