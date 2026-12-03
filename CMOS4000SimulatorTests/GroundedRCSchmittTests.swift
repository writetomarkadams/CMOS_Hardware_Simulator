import Foundation
import Testing
@testable import CMOS4000Simulator

struct GroundedRCSchmittTests {
    private final class Circuit {
        let rc: GroundedRCSystemTests.Circuit
        let chip = CD40106()
        let power = WorkbenchPower(.fiveVolts)
        let supplyContact = MechanicalSwitch()

        init(sourceContact: MechanicalSwitch? = nil) throws {
            rc = GroundedRCSystemTests.Circuit(kiloohms: 10, capacitance: 100,
                                               kind: .small, sourceContact: sourceContact)
            rc.engine.addComponent(chip)
            rc.engine.addComponent(power)
            rc.engine.addComponent(supplyContact)
            rc.node.connect(chip.pins[1]!)
            let ground = try #require(rc.engine.nets.first { $0.pins.contains { $0 === rc.ground.pins[1]! } })
            ground.connect(chip.pins[7]!)
            rc.wire([power.pins[1]!, supplyContact.pins[1]!])
            rc.wire([chip.pins[14]!, supplyContact.pins[2]!])
            supplyContact.setPressed(true)
            rc.advance(0)
        }

        var output: LogicState { chip.pins[2]!.driveState }
    }

    @Test("Grounded RC schedules both Schmitt edges at the analytical crossing times")
    func crossingTimesAndHysteresis() throws {
        let circuit = try Circuit()
        let rc = circuit.rc
        #expect(rc.volts == 0)
        #expect(circuit.output == .high)

        rc.source.toggle()
        var risingEdges: [Double] = []
        var previous = circuit.output
        _ = rc.engine.advanceTime(by: 2 * rc.tau) { elapsed, stable in
            #expect(stable)
            if circuit.output != previous {
                risingEdges.append(elapsed)
                #expect(rc.volts == CD40106.positiveThreshold)
                previous = circuit.output
            }
        }
        let rising = try #require(risingEdges.first)
        #expect(risingEdges.count == 1)
        #expect(abs(rising - 0.000867500567704723) < 1e-12)
        #expect(circuit.output == .low)

        rc.advance(48 * rc.tau)
        #expect(rc.volts == 5)
        rc.source.toggle()
        let intoBand = 0.0007
        rc.advance(intoBand)
        #expect(rc.volts < 2.9 && rc.volts > 1.9)
        #expect(circuit.output == .low)

        var fallingEdges: [Double] = []
        _ = rc.engine.advanceTime(by: 2 * rc.tau) { elapsed, stable in
            #expect(stable)
            if circuit.output != previous {
                fallingEdges.append(intoBand + elapsed)
                #expect(rc.volts == CD40106.negativeThreshold)
                previous = circuit.output
            }
        }
        let falling = try #require(fallingEdges.first)
        #expect(fallingEdges.count == 1)
        #expect(abs(falling - 0.000967584026261706) < 1e-12)
        #expect(circuit.output == .high)

        for _ in 0..<4 { rc.advance(0) }
        #expect(circuit.output == .high)
        print("Grounded RC measured rising \(rising * 1_000) ms, falling \(falling * 1_000) ms")
    }

    @Test("Reversing the source before the pending crossing cancels the edge")
    func sourceReversal() throws {
        let circuit = try Circuit()
        let rc = circuit.rc
        rc.source.toggle()
        rc.advance(0.65 * rc.tau)
        #expect(rc.volts > 1.9 && rc.volts < 2.9)
        #expect(circuit.output == .high)
        rc.source.toggle()
        var samples: [LogicState] = []
        let duration = 5 * rc.tau
        let result = rc.engine.advanceTime(by: duration, maximumEvents: 1) { _, _ in
            samples.append(circuit.output)
        }
        #expect(result.elapsed == duration)
        #expect(samples == [.high, .high])
    }

    @Test("Contact on a source leg holds charge when open, and a GND contact discharges immediately")
    func contactsAndFanout() throws {
        let charge = MechanicalSwitch()
        let discharge = MechanicalSwitch()
        let circuit = try Circuit(sourceContact: charge)
        let rc = circuit.rc
        let secondChip = CD40106()
        rc.engine.addComponent(secondChip)
        rc.engine.addComponent(discharge)
        rc.node.connect(circuit.chip.pins[3]!)
        rc.node.connect(secondChip.pins[1]!)
        rc.node.connect(discharge.pins[1]!)
        let ground = try #require(rc.engine.nets.first { $0.pins.contains { $0 === rc.ground.pins[1]! } })
        ground.connect(discharge.pins[2]!)
        ground.connect(secondChip.pins[7]!)
        let vdd = try #require(rc.engine.nets.first { $0.pins.contains { $0 === circuit.chip.pins[14]! } })
        vdd.connect(secondChip.pins[14]!)
        let outputs = [circuit.chip.pins[2]!, circuit.chip.pins[4]!, secondChip.pins[2]!]

        rc.source.toggle()
        rc.advance(rc.tau)
        #expect(rc.volts == 0)
        #expect(outputs.map(\.driveState) == [.high, .high, .high])
        charge.setPressed(true)
        rc.advance(rc.tau)
        #expect(outputs.map(\.driveState) == [.low, .low, .low])
        let charged = rc.volts
        charge.setPressed(false)
        rc.advance(5 * rc.tau)
        #expect(rc.volts == charged)
        #expect(outputs.map(\.driveState) == [.low, .low, .low])

        charge.setPressed(true)
        discharge.setPressed(true)
        rc.advance(0)
        #expect(rc.volts == 0)
        #expect(rc.capacitor.voltage == 0)
        #expect(outputs.map(\.driveState) == [.high, .high, .high])
        rc.advance(4 * rc.tau)
        #expect(rc.volts == 0)
        discharge.setPressed(false)
        rc.advance(0)
        #expect(rc.volts == 0)
        rc.advance(rc.tau)
        #expect(outputs.map(\.driveState) == [.low, .low, .low])
    }

    @Test("Contention publishes X, Z holds charge, and supply loss clears hysteresis")
    func contentionAndPowerLoss() throws {
        let charge = MechanicalSwitch()
        let circuit = try Circuit(sourceContact: charge)
        let rc = circuit.rc
        let opposing = Pin(number: 1, name: "Opposing driver", direction: .output)
        let sourceNet = try #require(rc.engine.nets.first { $0.pins.contains { $0 === charge.pins[2]! } })
        sourceNet.connect(opposing)

        charge.setPressed(true)
        rc.source.toggle()
        rc.advance(0.65 * rc.tau)
        let inBand = rc.volts
        #expect(circuit.output == .high)
        opposing.drive(.low)
        rc.advance(3 * rc.tau)
        #expect(rc.engine.timingVoltageIsUndefined(on: rc.node))
        #expect(circuit.output == .undefined)
        #expect(rc.capacitor.voltage == inBand)

        opposing.drive(.highImpedance)
        charge.setPressed(false)
        rc.advance(0)
        #expect(rc.volts == inBand)
        #expect(circuit.output == .high)

        circuit.supplyContact.setPressed(false)
        rc.advance(0)
        #expect(circuit.output == .undefined)
        circuit.supplyContact.setPressed(true)
        rc.advance(0)
        #expect(rc.volts == inBand)
        #expect(circuit.output == .undefined)

        charge.setPressed(true)
        rc.advance(rc.tau)
        #expect(circuit.output == .low)
    }

    @Test("A threshold that is an asymptote never produces a Schmitt edge", arguments: [true, false])
    func unreachableThreshold(rising: Bool) throws {
        let circuit = try Circuit()
        let rc = circuit.rc
        let threshold = rising ? CD40106.positiveThreshold : CD40106.negativeThreshold
        // Use resistances in the voltage ratio so the second leg pulls toward
        // the threshold itself or the adjacent Double on the safe side.
        let high = rising ? rc.source.pins[1]! : circuit.power.pins[1]!
        let top = rising ? rc.resistor : Resistor()
        let bottom = rising ? Resistor() : rc.resistor
        top.setResistance(rising ? 10 : 31, unit: .kilohms)
        bottom.setResistance(rising ? 13.809523809523807 : 19, unit: .kilohms)
        if rising { rc.source.toggle() }
        let extra = rising ? bottom : top
        rc.engine.addComponent(extra)
        rc.node.connect(extra.pins[1]!)
        let opposite = rising ? rc.ground.pins[1]! : high
        let oppositeNet = try #require(rc.engine.nets.first { $0.pins.contains { $0 === opposite } })
        oppositeNet.connect(extra.pins[2]!)

        if !rising {
            rc.capacitor.voltage = 5
            rc.advance(0)
            #expect(circuit.output == .low)
        }
        let duration = 1.0
        var outputs: [LogicState] = []
        let result = rc.engine.advanceTime(by: duration, maximumEvents: 1) { _, _ in
            outputs.append(circuit.output)
        }
        #expect(result.elapsed == duration)
        #expect(abs(rc.volts - threshold) < 1e-12)
        #expect(outputs == (rising ? [.high, .high] : [.low, .low]))
    }

    @Test("A contact wired directly to a logic driver is outside the grounded RC topology")
    func rejectsUnsupportedContact() throws {
        let circuit = try Circuit()
        let rc = circuit.rc
        let contact = MechanicalSwitch()
        rc.engine.addComponent(contact)
        rc.node.connect(contact.pins[1]!)
        let sourceNet = try #require(rc.engine.nets.first { $0.pins.contains { $0 === rc.source.pins[1]! } })
        sourceNet.connect(contact.pins[2]!)
        rc.advance(0)
        #expect(rc.engine.timingVoltage(on: rc.node) == nil)
        #expect(circuit.chip.analogInputs[1] == nil)
    }
}
