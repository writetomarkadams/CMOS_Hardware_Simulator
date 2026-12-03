import Foundation

/// Ideal solver for a standalone grounded RC node.
///
/// One capacitor runs from the node to ground. Each resistor on the node leads to a net held
/// HIGH (+5 V) or LOW (0 V) by a real driver such as a rail, a switch or a gate output. The
/// resistors combine into a Thévenin source, so the node follows
/// v(t) = Vth + (v0 − Vth)·exp(−t·G/C), with G the sum of the conductances of the driven
/// resistors and Vth = Σ(Vi·Gi)/G. A resistor whose far end is undriven (an open switch) is
/// treated as disconnected. With no driven resistor the capacitor holds its charge.
///
/// The node may hold only the capacitor and resistor terminals. Gate inputs, other capacitors
/// and chains of RC nodes are not modelled and are left to the other timing systems.
final class GroundedRCSystem: TimingSystem {
    static let highVolts = 5.0

    struct Network {
        let capacitor: Capacitor
        let node: Net
        let resistors: [(resistor: Resistor, far: Net)]

        /// The level a driven net imposes, or nil when nothing strong drives it.
        private func level(of net: Net) -> Double? {
            switch net.pins.first?.strongState {
            case .high: GroundedRCSystem.highVolts
            case .low: 0
            default: nil
            }
        }

        /// Thévenin source of the driven resistors: open-circuit volts and total conductance.
        var thevenin: (volts: Double, conductance: Double)? {
            var conductance = 0.0, weighted = 0.0
            for item in resistors {
                guard let volts = level(of: item.far) else { continue }
                let siemens = 1 / (item.resistor.value * item.resistor.unit.multiplier)
                conductance += siemens
                weighted += siemens * volts
            }
            return conductance > 0 ? (weighted / conductance, conductance) : nil
        }

        /// Time constant toward the present target.
        var tau: Double? { thevenin.map { capacitor.farads / $0.conductance } }
        var nodeVoltage: Double { capacitor.voltage }

        func integrate(_ seconds: Double) {
            guard let source = thevenin else { return }
            let decay = exp(-seconds * source.conductance / capacitor.farads)
            capacitor.voltage = source.volts + (capacitor.voltage - source.volts) * decay
        }
    }

    private(set) var networks: [Network] = []
    private var previousCapacitors: Set<ObjectIdentifier> = []

    func configure(components: [any LogicComponent], nets: [Net], automaticPower: Bool) {
        let capacitors = components.compactMap { $0 as? Capacitor }
        let resistors = components.compactMap { $0 as? Resistor }
        let topology = NetTopology(nets: nets)
        let net = topology.net, rail = topology.rail

        // Pins that belong to passive RC parts: a net made only of these is an internal node.
        var passive = Set<ObjectIdentifier>()
        for cap in capacitors { for pin in cap.pins.values { passive.insert(ObjectIdentifier(pin)) } }
        for resistor in resistors { for pin in resistor.pins.values { passive.insert(ObjectIdentifier(pin)) } }

        var found: [Network] = []
        for cap in capacitors {
            // A polarized capacitor must have its + terminal on the node and − on ground.
            let candidates: [(node: Pin, ground: Pin)] = cap.kind == .polarized
                ? [(cap.pins[1]!, cap.pins[2]!)]
                : [(cap.pins[1]!, cap.pins[2]!), (cap.pins[2]!, cap.pins[1]!)]
            guard let pair = candidates.first(where: { rail($0.ground, .ground) }),
                  let node = net(pair.node), net(pair.ground) !== node else { continue }

            // Only this capacitor and resistors may touch the node.
            let attachedCaps = capacitors.filter { c in node.pins.contains { $0 === c.pins[1]! || $0 === c.pins[2]! } }
            guard attachedCaps.count == 1,
                  node.pins.allSatisfy({ passive.contains(ObjectIdentifier($0)) }) else { continue }

            var legs: [(resistor: Resistor, far: Net)] = []
            var valid = true
            for resistor in resistors {
                let touching = resistor.pins.values.filter { pin in node.pins.contains { $0 === pin } }
                guard !touching.isEmpty else { continue }
                // Another system already owns this resistor, or both ends sit on the node.
                guard touching.count == 1, !resistor.isTimingElement else { valid = false; break }
                let farPin = touching[0] === resistor.pins[1]! ? resistor.pins[2]! : resistor.pins[1]!
                guard let far = net(farPin), far !== node,
                      far.pins.contains(where: { !passive.contains(ObjectIdentifier($0)) }) else { valid = false; break }
                legs.append((resistor, far))
            }
            guard valid, !legs.isEmpty, cap.farads.isFinite, cap.farads > 0 else { continue }

            if !previousCapacitors.contains(ObjectIdentifier(cap)) { cap.voltage = 0 }
            for leg in legs { leg.resistor.isTimingElement = true }
            found.append(Network(capacitor: cap, node: node, resistors: legs))
        }
        networks = found
        previousCapacitors = Set(found.map { ObjectIdentifier($0.capacitor) })
    }

    /// Nothing reads this node as a logic input yet; the scope reads it through `voltage(on:)`.
    func prepareInputs() {}

    /// A node is active while a driven source is still pulling it somewhere new. Reporting it
    /// inactive once settled lets the workbench stop time-stepping.
    static let settledVolts = 1e-3
    var hasNetworks: Bool {
        networks.contains { network in
            guard let source = network.thevenin else { return false }
            return abs(source.volts - network.nodeVoltage) > Self.settledVolts
        }
    }

    /// No logic input watches the node, so no step has to end at a threshold.
    var nextEventDelay: Double { .infinity }
    func integrate(_ seconds: Double) { for network in networks { network.integrate(seconds) } }

    func voltage(on net: Net) -> Double? {
        networks.first { $0.node === net }?.nodeVoltage
    }
}
