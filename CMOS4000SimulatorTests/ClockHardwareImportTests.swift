import Foundation
import Testing
@testable import CMOS4000Simulator

struct ClockHardwareImportTests {
    private func netlist(_ comps: String, _ nets: String) -> String {
        "(export (version \"E\") (components \(comps)) (nets \(nets)))"
    }

    @Test("2x8 IDC header imports with odd/even pins and survives Save/Open")
    func idcHeader() throws {
        let source = netlist("""
        (comp (ref "J1") (value "Conn_02x08_Odd_Even")
          (footprint "Connector_IDC:IDC-Header_2x08_P2.54mm_Vertical")
          (libsource (lib "Connector_Generic") (part "Conn_02x08_Odd_Even")))
        """, """
        (net (code 1) (name "+5V") (node (ref "J1") (pin "15")))
        (net (code 2) (name "GND") (node (ref "J1") (pin "16")))
        """)
        let preview = CircuitImportPreview(try KiCadNetlistParser.parse(source))
        #expect(preview.canImport)
        #expect(!preview.warnings.contains { $0.contains("unsupported") })
        let bench = Workbench()
        bench.importCircuit(preview, replacing: false)
        let part = try #require(bench.parts.first { $0.reference == "J1" })
        #expect((part.component as? PinHeader)?.kind == .twoByEight)
        #expect(part.pins.keys.sorted() == Array(1...16))
        #expect(part.pins[15]?.state == .high)
        #expect(part.pins[16]?.state == .low)
    }

    @Test("CXO_DIP8 imports as an oscillator at 1 MHz with a frequency warning")
    func oscillatorWithoutFrequency() throws {
        let source = netlist("""
        (comp (ref "Y1") (value "CXO_DIP8") (footprint "Oscillator:Oscillator_DIP-8")
          (libsource (lib "Oscillator") (part "CXO_DIP8")))
        """, """
        (net (code 1) (name "+5V") (node (ref "Y1") (pin "8")))
        (net (code 2) (name "GND") (node (ref "Y1") (pin "4")))
        (net (code 3) (name "CLK") (node (ref "Y1") (pin "5")))
        """)
        let preview = CircuitImportPreview(try KiCadNetlistParser.parse(source))
        #expect(preview.canImport)
        #expect(preview.warnings.contains { $0.contains("Y1") && $0.contains("frequency") })
        let bench = Workbench()
        bench.importCircuit(preview, replacing: false)
        let part = try #require(bench.parts.first { $0.reference == "Y1" })
        let oscillator = try #require(part.component as? CXO_DIP8)
        #expect(bench.clockFrequency(for: part.id, source: oscillator) == ClockFrequency(value: 1, unit: .megahertz))
    }

    @Test("A frequency in the KiCad value sets the oscillator and suppresses the warning",
          arguments: [("32.768kHz", 32.768, ClockFrequencyUnit.kilohertz), ("CXO_DIP8 2 MHz", 2, .megahertz)])
    func oscillatorWithFrequency(value: String, number: Double, unit: ClockFrequencyUnit) throws {
        let source = netlist("""
        (comp (ref "Y1") (value "\(value)") (footprint "Oscillator:Oscillator_DIP-8")
          (libsource (lib "Oscillator") (part "CXO_DIP8")))
        """, """
        (net (code 1) (name "+5V") (node (ref "Y1") (pin "8")))
        (net (code 2) (name "GND") (node (ref "Y1") (pin "4")))
        """)
        let preview = CircuitImportPreview(try KiCadNetlistParser.parse(source))
        #expect(!preview.warnings.contains { $0.contains("frequency") })
        let bench = Workbench()
        bench.importCircuit(preview, replacing: false)
        let part = try #require(bench.parts.first { $0.reference == "Y1" })
        let oscillator = try #require(part.component as? CXO_DIP8)
        #expect(bench.clockFrequency(for: part.id, source: oscillator) == ClockFrequency(value: number, unit: unit))
    }

    @Test("Invalid oscillator frequencies fall back to the default")
    func invalidFrequencies() {
        for text in ["CXO_DIP8", "0kHz", "-1MHz", "fastMHz", "5Hz"] {
            #expect(CircuitImportPreview.frequency(in: text) == nil)
        }
    }
}

struct ClockFrequencyRuleTests {
    @Test("Frequency validity and per-source units share one rule")
    func sharedRules() {
        #expect(ClockFrequency(value: 1, unit: .hertz).isValid)
        #expect(!ClockFrequency(value: 0, unit: .kilohertz).isValid)
        #expect(!ClockFrequency(value: -1, unit: .megahertz).isValid)
        #expect(!ClockFrequency(value: .infinity, unit: .hertz).isValid)
        #expect(!ClockFrequency(value: .nan, unit: .hertz).isValid)

        let oscillator = CXO_DIP8()
        #expect(OscillatorFrequencyConfiguration.units == [.hertz, .kilohertz])
        #expect(oscillator.allowedFrequencyUnits == ClockFrequencyUnit.allCases)
        #expect(oscillator.accepts(ClockFrequency(value: 32.768, unit: .kilohertz)))
        #expect(oscillator.accepts(ClockFrequency(value: 1, unit: .hertz)))
        #expect(oscillator.accepts(ClockFrequency(value: 2, unit: .megahertz)))
        #expect(!oscillator.accepts(ClockFrequency(value: 0, unit: .megahertz)))

        let source = WorkbenchClock()
        #expect(source.accepts(ClockFrequency(value: 1, unit: .hertz)))
        #expect(!source.accepts(ClockFrequency(value: 0, unit: .hertz)))
    }
}
