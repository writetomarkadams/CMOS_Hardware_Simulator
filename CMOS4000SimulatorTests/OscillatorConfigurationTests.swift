import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct OscillatorConfigurationTests {
    private let locale = Locale(identifier: "en_AU")

    @Test func newPlacementStartsAtOneHertzWithoutAddingConnections() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.addOscillator()
        bench.placeNewPart(1, at: CGPoint(x: 100, y: 100))
        let part = try #require(bench.parts.first)
        let source = try #require(part.component as? CXO_DIP8)
        let oneHertz = ClockFrequency(value: 1, unit: .hertz)
        #expect(bench.clockFrequencies[1] == oneHertz)
        #expect(bench.clockFrequency(for: 1, source: source) == oneHertz)
        #expect(part.pins.keys.sorted() == [1, 4, 5, 8])
        #expect(bench.wires.isEmpty)
        #expect(!bench.hasRunningClocks)
        bench.undo()
        #expect(bench.parts.isEmpty && bench.clockFrequencies.isEmpty)
        bench.redo()
        #expect(bench.parts.count == 1 && bench.clockFrequencies[1] == oneHertz)
    }

    @Test func allPresetsAreValidAndUseTheExpectedUnits() throws {
        let expected: [(Double, ClockFrequencyUnit)] = [
            (0.1, .hertz), (1, .hertz), (2, .hertz), (4, .hertz), (10, .hertz), (50, .hertz),
            (60, .hertz), (100, .hertz), (1, .kilohertz), (10, .kilohertz),
            (32.768, .kilohertz), (100, .kilohertz)
        ]
        let presetFrequencies = expected.map { ClockFrequency(value: $0.0, unit: $0.1) }
        #expect(OscillatorFrequencyConfiguration.presets == presetFrequencies)
        #expect(OscillatorFrequencyConfiguration.units == [.hertz, .kilohertz])
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.addOscillator()
        let source = try #require(bench.parts[0].component as? CXO_DIP8)
        for preset in presetFrequencies {
            let result = OscillatorFrequencyConfiguration.parse(String(preset.value), unit: preset.unit, locale: locale)
            #expect(result == preset)
            bench.setClockFrequency(preset, for: 1)
            #expect(bench.clockFrequency(for: 1, source: source) == preset)
        }
    }

    @Test func customEntrySupportsBothUnitsAndRejectsInvalidValues() throws {
        let valid: [(String, ClockFrequencyUnit, Double)] = [
            ("0.1", .hertz, 0.1), ("0.0001", .kilohertz, 0.1),
            ("100000", .hertz, 100_000), ("100", .kilohertz, 100_000),
            ("2.75", .hertz, 2.75), ("12.5", .kilohertz, 12_500)
        ]
        for (number, unit, hertz) in valid {
            #expect(OscillatorFrequencyConfiguration.parse(number, unit: unit, locale: locale)?.hertz == hertz)
        }
        #expect(OscillatorFrequencyConfiguration.parse("32,768", unit: .kilohertz,
                                                        locale: Locale(identifier: "de_DE"))?.hertz == 32_768)
        for number in ["", "zero", "0", "-1", "0.099", "100000.01", "nan", "inf", "1e999", "1,,2", "12 Hz"] {
            #expect(OscillatorFrequencyConfiguration.parse(number, unit: .hertz, locale: locale) == nil)
        }
        #expect(OscillatorFrequencyConfiguration.parse("100.001", unit: .kilohertz, locale: locale) == nil)
        #expect(OscillatorFrequencyConfiguration.parse("0.001", unit: .megahertz, locale: locale) == nil)
    }

    @Test func olderArchivesRetainLegacyAndMHzPartsWithoutMigration() throws {
        let file = """
        {
          "version": 3,
          "powerMode": "Explicit Power",
          "componentAppearance": "Physical DIP",
          "junctions": {},
          "wires": [],
          "parts": [
            {"id":1,"name":"Clock","component":{"clock":{}},"frequency":{"unit":"MHz","value":2.5}},
            {"id":2,"name":"CXO_DIP8","component":{"oscillatorDIP8":{}},"frequency":{"unit":"MHz","value":4}},
            {"id":3,"name":"CXO_DIP8","component":{"oscillatorDIP8":{}}}
          ]
        }
        """
        let bench = Workbench(timeSource: { 0 })
        try bench.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(file.utf8)))
        let clock = try #require(bench.parts[0].component as? WorkbenchClock)
        let oscillator = try #require(bench.parts[1].component as? CXO_DIP8)
        let implied = try #require(bench.parts[2].component as? CXO_DIP8)
        let fourMHz = ClockFrequency(value: 4, unit: .megahertz)
        #expect(!(clock is CXO_DIP8))
        #expect(bench.clockFrequency(for: 1, source: clock) == .init(value: 2.5, unit: .megahertz))
        #expect(bench.clockFrequency(for: 2, source: oscillator) == fourMHz)
        #expect(bench.clockFrequency(for: 3, source: implied) == .init(value: 1, unit: .megahertz))
        #expect(OscillatorFrequencyConfiguration.initialEntry(for: fourMHz) == nil)
        #expect(CXOPhysicalView.frequencyMarking(fourMHz) == "4 MHz")
        #expect(!bench.hasRunningClocks)

        bench.setClockFrequency(.init(value: 5, unit: .megahertz), for: 1)
        let copies = try bench.pasteParts(bench.copyParts([1, 2, 3]), by: CGSize(width: 200, height: 0))
        #expect(copies.count == 3)
        bench.undo()
        #expect(bench.parts.count == 3)
        bench.redo()
        #expect(bench.parts.count == 6)
        let reopened = try saveAndReopen(bench)
        let clocks = reopened.parts.filter { $0.component is WorkbenchClock && !($0.component is CXO_DIP8) }
        let oscillators = reopened.parts.filter { $0.component is CXO_DIP8 }
        #expect(clocks.count == 2 && oscillators.count == 4)
        #expect(clocks.allSatisfy { reopened.clockFrequencies[$0.id] == .init(value: 5, unit: .megahertz) })
        #expect(oscillators.filter { reopened.clockFrequencies[$0.id] == fourMHz }.count == 2)
        #expect(oscillators.filter { reopened.clockFrequencies[$0.id] == nil }.count == 2)
    }

    @Test func lidUndoAndSavedCopiesFollowTheConfiguredValue() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.addOscillator()
        let source = try #require(bench.parts[0].component as? CXO_DIP8)
        let low = try #require(OscillatorFrequencyConfiguration.parse("0.1", unit: .hertz, locale: locale))
        let high = try #require(OscillatorFrequencyConfiguration.parse("100", unit: .kilohertz, locale: locale))
        bench.setClockFrequency(low, for: 1)
        let decimal = Locale.current.decimalSeparator ?? "."
        #expect(CXOPhysicalView.frequencyMarking(bench.clockFrequency(for: 1, source: source)) == "0\(decimal)1 Hz")
        bench.setClockFrequency(high, for: 1)
        #expect(CXOPhysicalView.frequencyMarking(bench.clockFrequency(for: 1, source: source)) == "100 kHz")
        bench.undo()
        #expect(bench.clockFrequencies[1] == low)
        bench.redo()
        #expect(bench.clockFrequencies[1] == high)
        let copy = try #require(bench.pasteParts(bench.copyParts([1]), by: .zero).first)
        let reopened = try saveAndReopen(bench)
        #expect(reopened.clockFrequencies[1] == high && reopened.clockFrequencies[copy] == high)
    }

    @Test func oneHertzRetainsTheHalfPeriodAndExistingPowerAndEnableRules() {
        let bench = Workbench(timeSource: { 0 })
        bench.setPowerMode(.explicit)
        bench.addOscillator()
        let out = WorkbenchTerminal(partID: 1, pinNumber: 5)
        #expect(bench.readings[out] == .undefined)
        bench.add("+5V", component: WorkbenchPower(.fiveVolts))
        bench.add("GND", component: WorkbenchPower(.ground))
        bench.select(WorkbenchTerminal(partID: 2, pinNumber: 1))
        bench.select(WorkbenchTerminal(partID: 1, pinNumber: 8))
        bench.select(WorkbenchTerminal(partID: 3, pinNumber: 1))
        bench.select(WorkbenchTerminal(partID: 1, pinNumber: 4))
        #expect(bench.hasRunningClocks)
        bench.serviceSimulation(until: 0.49)
        #expect(bench.readings[out] == .low)
        bench.serviceSimulation(until: 0.51)
        #expect(bench.readings[out] == .high)
        bench.serviceSimulation(until: 1.01)
        #expect(bench.readings[out] == .low)
        bench.select(WorkbenchTerminal(partID: 3, pinNumber: 1))
        bench.select(WorkbenchTerminal(partID: 1, pinNumber: 1))
        #expect(!bench.hasRunningClocks)
        #expect(bench.readings[out] == .highImpedance)
    }

    private func saveAndReopen(_ bench: Workbench) throws -> Workbench {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".chipsim")
        defer { try? FileManager.default.removeItem(at: url) }
        try bench.save(to: url)
        let reopened = Workbench(timeSource: { 0 })
        try reopened.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: url)), at: url)
        return reopened
    }
}
