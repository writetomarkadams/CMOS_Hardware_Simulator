import Foundation

/// Ideal solver for one power-on-reset network: a polarized capacitor from +5 V to a node,
/// one resistor from that node to ground, and the node feeding only CD40106 inputs.
///
/// When power appears the capacitor is discharged, so the node steps to +5 V and decays as
/// v(t) = 5·exp(−t/RC). The Schmitt inputs flip when it falls to the negative threshold.
/// Anything else attached to the node is rejected with a warning rather than approximated.
final class SupplyCoupledResetSystem: TimingSystem {
    static let supplyVolts = 5.0

    struct Network {
        let capacitor: Capacitor
        let resistor: Resistor
        let node: Net
        let inputs: [(chip: CD40106, pin: Int)]

        var tau: Double { resistor.value * resistor.unit.multiplier * capacitor.farads }
        /// `capacitor.voltage` is the charge held across the capacitor; the node is the remainder.
        var nodeVoltage: Double { max(0, SupplyCoupledResetSystem.supplyVolts - capacitor.voltage) }

        var eventDelay: Double {
            let volts = nodeVoltage
            let threshold = CD40106.negativeThreshold
            guard volts > threshold + CD40106.thresholdTolerance else { return .infinity }
            return max(0, tau * log(volts / threshold))
        }

        func integrate(_ seconds: Double) {
            let supply = SupplyCoupledResetSystem.supplyVolts
            capacitor.voltage = supply - (supply - capacitor.voltage) * exp(-seconds / tau)
        }
    }

    private(set) var networks: [Network] = []
    private var previousCapacitors: Set<ObjectIdentifier> = []

    func configure(components: [any LogicComponent], nets: [Net], automaticPower: Bool) {
        let chips = components.compactMap { $0 as? CD40106 }
        let capacitors = components.compactMap { $0 as? Capacitor }
        let resistors = components.compactMap { $0 as? Resistor }
        for chip in chips { chip.analogInputs = [:]; chip.timingIssue = nil }

        let topology = NetTopology(nets: nets)
        let net = topology.net, same = topology.same, rail = topology.rail
        func schmittInputs(on node: Net?) -> [(chip: CD40106, pin: Int)] {
            var result: [(chip: CD40106, pin: Int)] = []
            guard let node else { return result }
            for chip in chips {
                for gate in CD40106.gatePins where node.pins.contains(where: { $0 === chip.pins[gate.0]! }) {
                    result.append((chip: chip, pin: gate.0))
                }
            }
            return result
        }
        func warn(_ inputs: [(chip: CD40106, pin: Int)], _ message: String) {
            for item in inputs { item.chip.timingIssue = message }
        }

        var found: [Network] = []
        for cap in capacitors where cap.kind == .polarized {
            let plus = cap.pins[1]!, minus = cap.pins[2]!
            let inputs = schmittInputs(on: net(minus))
            guard !inputs.isEmpty else {
                let reversed = schmittInputs(on: net(plus))
                if !reversed.isEmpty, rail(minus, .fiveVolts) {
                    warn(reversed, "Reversed capacitor polarity on a Schmitt reset input. Connect the + terminal to +5 V.")
                }
                continue
            }
            guard rail(plus, .fiveVolts) else {
                // Supply absent (or not a supply capacitor): the capacitor is discharged.
                if net(plus) != nil, net(plus)!.pins.contains(where: { $0.drivenSupplyRail == .fiveVolts }) {
                    cap.voltage = 0
                }
                continue
            }
            let unsupported = "Unsupported power-on reset wiring. Use one polarized capacitor from +5 V to the Schmitt input and one resistor from that input to ground, with nothing else on the node."
            guard let node = net(minus) else { continue }
            let attachedCaps = capacitors.filter { c in node.pins.contains { $0 === c.pins[1]! || $0 === c.pins[2]! } }
            let nodeResistors = resistors.filter { r in node.pins.contains { $0 === r.pins[1]! || $0 === r.pins[2]! } }
            guard attachedCaps.count == 1, nodeResistors.count == 1, let resistor = nodeResistors.first,
                  !same(resistor.pins[1]!, resistor.pins[2]!) else { warn(inputs, unsupported); continue }
            let far = same(resistor.pins[1]!, minus) ? resistor.pins[2]! : resistor.pins[1]!
            let allowed: [Pin] = [minus, resistor.pins[1]!, resistor.pins[2]!] + inputs.map { $0.chip.pins[$0.pin]! }
            guard rail(far, .ground),
                  node.pins.allSatisfy({ pin in allowed.contains { $0 === pin } }) else { warn(inputs, unsupported); continue }
            let candidate = Network(capacitor: cap, resistor: resistor, node: node, inputs: inputs)
            guard candidate.tau.isFinite, candidate.tau > 0 else { warn(inputs, unsupported); continue }

            if !previousCapacitors.contains(ObjectIdentifier(cap)) { cap.voltage = 0 }
            resistor.isTimingElement = true
            found.append(candidate)
        }
        networks = found
        previousCapacitors = Set(found.map { ObjectIdentifier($0.capacitor) })
        prepareInputs()
    }

    func prepareInputs() {
        for network in networks {
            for item in network.inputs { item.chip.analogInputs[item.pin] = network.nodeVoltage }
        }
    }

    /// Below this the node is indistinguishable from ground. Reporting the network inactive
    /// then lets the workbench stop time-stepping, which matters with a 32.768 kHz clock.
    static let settledVolts = 1e-3
    var hasNetworks: Bool { networks.contains { $0.nodeVoltage > Self.settledVolts } }
    var nextEventDelay: Double { networks.map(\.eventDelay).min() ?? .infinity }
    func integrate(_ seconds: Double) { for network in networks { network.integrate(seconds) } }

    /// Node voltage for scope probes on the reset node.
    func voltage(on net: Net) -> Double? {
        networks.first { $0.node === net }?.nodeVoltage
    }
}
