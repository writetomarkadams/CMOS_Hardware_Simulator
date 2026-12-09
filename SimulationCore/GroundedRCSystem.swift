import Foundation

/// Ideal solver for a standalone grounded RC node.
///
/// One capacitor runs from the node to ground. Each resistor on the node leads to a net held
/// HIGH (+5 V) or LOW (0 V) by a real driver such as a rail, a switch or a gate output. The
/// resistors combine into a Thévenin source, so the node follows
/// v(t) = Vth + (v0 − Vth)·exp(−t·G/C), with G the sum of the conductances of the driven
/// resistors and Vth = Σ(Vi·Gi)/G. A resistor whose far end is undriven (an open switch) is
/// treated as disconnected. A floating return or undefined source suspends integration.
/// Reconnecting ground or restoring definite sources resumes from the stored capacitor voltage.
///
/// The timing node may also feed CD40106 inputs and be discharged by a mechanical contact
/// wired directly to ground. Other loads, additional capacitors and RC chains are unsupported.
final class GroundedRCSystem: TimingSystem {
    static let highVolts = 5.0

    typealias SchmittInput = (chip: CD40106, pin: Int)

    /// Value snapshot for one interval with settled, constant sources.
    struct Trajectory {
        let initial: Double
        let target: Double
        let timeConstant: Double

        func voltage(after seconds: Double) -> Double {
            target + (initial - target) * exp(-seconds / timeConstant)
        }
    }

    struct Network {
        let capacitor: Capacitor
        let node: Net
        let groundReturn: Pin
        let resistors: [(resistor: Resistor, far: Net)]
        let inputs: [SchmittInput]

        var isGrounded: Bool {
            groundReturn.supplyRail == .ground && groundReturn.strongState == .low
        }

        var isClamped: Bool {
            isGrounded && node.pins.first?.supplyRail == .ground && node.pins.first?.strongState == .low
        }

        var hasUndefinedSource: Bool {
            guard !isClamped else { return false }
            return node.pins.first?.strongState != .highImpedance ||
                resistors.contains { $0.far.pins.first?.strongState == .undefined }
        }

        var voltage: Double? {
            guard isGrounded, !hasUndefinedSource else { return nil }
            return isClamped ? 0 : capacitor.voltage
        }

        /// Thévenin source of the driven resistors: open-circuit volts and total conductance.
        var thevenin: (volts: Double, conductance: Double)? {
            guard isGrounded, !isClamped, !hasUndefinedSource else { return nil }
            var conductance = 0.0, weighted = 0.0
            for item in resistors {
                let level = item.far.pins.first?.strongState
                guard level == .high || level == .low else { continue }
                let volts = level == .high ? GroundedRCSystem.highVolts : 0
                let siemens = 1 / (item.resistor.value * item.resistor.unit.multiplier)
                conductance += siemens
                weighted += siemens * volts
            }
            return conductance > 0 ? (weighted / conductance, conductance) : nil
        }

        private func crossingDelay(from initial: Double, to target: Double, tau: Double) -> Double {
            guard !inputs.isEmpty else { return .infinity }
            let rising = target > initial
            let threshold = rising ? CD40106.positiveThreshold : CD40106.negativeThreshold
            guard rising ? initial < threshold && threshold < target
                         : target < threshold && threshold < initial else { return .infinity }
            return tau * log1p((threshold - initial) / (target - threshold))
        }

        var eventDelay: Double {
            guard let source = thevenin else { return .infinity }
            let rising = source.volts > capacitor.voltage
            guard inputs.contains(where: { $0.chip.needsAnalogCrossing(on: $0.pin, rising: rising) })
            else { return .infinity }
            return crossingDelay(from: capacitor.voltage, to: source.volts,
                                 tau: capacitor.farads / source.conductance)
        }

        var trajectory: Trajectory? {
            guard let source = thevenin else { return nil }
            return Trajectory(initial: capacitor.voltage, target: source.volts,
                              timeConstant: capacitor.farads / source.conductance)
        }

        func integrate(_ seconds: Double) {
            guard let trajectory else { return }
            let initial = trajectory.initial
            let target = trajectory.target
            let tau = trajectory.timeConstant
            let volts = trajectory.voltage(after: seconds)
            guard !inputs.isEmpty else { capacitor.voltage = volts; return }

            // Keep roundoff from moving a crossing to an earlier settle or reaching
            // an asymptotic threshold. Land on the exact threshold at an event.
            let delay = crossingDelay(from: initial, to: target, tau: tau)
            if seconds == delay {
                capacitor.voltage = target > initial ? CD40106.positiveThreshold : CD40106.negativeThreshold
            } else if target > initial, initial < CD40106.positiveThreshold {
                let threshold = CD40106.positiveThreshold
                capacitor.voltage = seconds > delay ? max(volts, threshold) : min(volts, threshold.nextDown)
            } else if target < initial, initial > CD40106.negativeThreshold {
                let threshold = CD40106.negativeThreshold
                capacitor.voltage = seconds > delay ? min(volts, threshold) : max(volts, threshold.nextUp)
            } else {
                capacitor.voltage = volts
            }
        }
    }

    private(set) var networks: [Network] = []
    private var previousCapacitors: Set<ObjectIdentifier> = []

    func configure(components: [any LogicComponent], nets: [Net], automaticPower: Bool) {
        let capacitors = components.compactMap { $0 as? Capacitor }
        let resistors = components.compactMap { $0 as? Resistor }
        let topology = NetTopology(nets: nets)
        let net = topology.net
        let switches = components.compactMap { $0 as? any MomentaryMechanicalContact }
        let contactPins = Set(switches.flatMap { $0.pins.values.map(ObjectIdentifier.init) })
        var contactPeers: [ObjectIdentifier: [Pin]] = [:]
        for contact in switches {
            for (first, second) in contact.possibleConnections {
                contactPeers[ObjectIdentifier(first), default: []].append(second)
                contactPeers[ObjectIdentifier(second), default: []].append(first)
            }
        }
        var schmittInputs: [ObjectIdentifier: SchmittInput] = [:]
        for chip in components.compactMap({ $0 as? CD40106 }) {
            chip.groundedRCInputPins.removeAll()
            for (input, _) in CD40106.gatePins where chip.analogInputs[input] == nil {
                schmittInputs[ObjectIdentifier(chip.pins[input]!)] = (chip, input)
            }
        }
        let capacitorPins = Set(capacitors.flatMap { $0.pins.values.map(ObjectIdentifier.init) })

        func isGroundingContact(_ pin: Pin) -> Bool {
            guard let peers = contactPeers[ObjectIdentifier(pin)] else { return false }
            var hasGround = false
            for peer in peers {
                guard let far = net(peer) else { continue } // an unwired throw is open
                guard far.pins.contains(where: { $0.drivenSupplyRail == .ground }) else { return false }
                hasGround = true
            }
            return hasGround
        }

        // Identify the passive parts before checking timing-node loads.
        var passive = Set<ObjectIdentifier>()
        for cap in capacitors { for pin in cap.pins.values { passive.insert(ObjectIdentifier(pin)) } }
        for resistor in resistors { for pin in resistor.pins.values { passive.insert(ObjectIdentifier(pin)) } }

        var found: [Network] = []
        for cap in capacitors {
            // A polarized capacitor must have its + terminal on the node and − on ground.
            let candidates: [(node: Pin, ground: Pin)] = cap.kind == .polarized
                ? [(cap.pins[1]!, cap.pins[2]!)]
                : [(cap.pins[1]!, cap.pins[2]!), (cap.pins[2]!, cap.pins[1]!)]
            // Retain the physical capacitor across contact changes. Its return is usable
            // only while the resolved island actually carries the ground rail.
            guard let pair = candidates.first(where: { pair in
                guard let node = net(pair.node), let ground = net(pair.ground), ground !== node,
                      node.pins.allSatisfy({ pin in
                          let id = ObjectIdentifier(pin)
                          return passive.contains(id) || schmittInputs[id] != nil || isGroundingContact(pin)
                      }) else { return false }
                return ground.pins.contains {
                    $0.drivenSupplyRail == .ground || contactPins.contains(ObjectIdentifier($0))
                }
            }), let node = net(pair.node) else { continue }

            // A second capacitor or a resistor leading into another RC node couples the solutions.
            let attachedCaps = capacitors.filter { c in node.pins.contains { $0 === c.pins[1]! || $0 === c.pins[2]! } }
            guard attachedCaps.count == 1 else { continue }

            var legs: [(resistor: Resistor, far: Net)] = []
            var valid = true
            for resistor in resistors {
                let touching = resistor.pins.values.filter { pin in node.pins.contains { $0 === pin } }
                guard !touching.isEmpty else { continue }
                // Another system already owns this resistor, or both ends sit on the node.
                guard touching.count == 1, !resistor.isTimingElement else { valid = false; break }
                let farPin = touching[0] === resistor.pins[1]! ? resistor.pins[2]! : resistor.pins[1]!
                guard let far = net(farPin), far !== node,
                      far.pins.contains(where: { !passive.contains(ObjectIdentifier($0)) }),
                      far === net(pair.ground) ||
                        far.pins.contains(where: { $0.drivenSupplyRail != nil }) ||
                        !far.pins.contains(where: { capacitorPins.contains(ObjectIdentifier($0)) })
                else { valid = false; break }
                legs.append((resistor, far))
            }
            guard valid, !legs.isEmpty, cap.farads.isFinite, cap.farads > 0 else { continue }

            if !previousCapacitors.contains(ObjectIdentifier(cap)) { cap.voltage = 0 }
            for leg in legs { leg.resistor.isTimingElement = true }
            let inputs = node.pins.compactMap { schmittInputs[ObjectIdentifier($0)] }
            for input in inputs { input.chip.groundedRCInputPins.insert(input.pin) }
            found.append(Network(capacitor: cap, node: node, groundReturn: pair.ground,
                                 resistors: legs, inputs: inputs))
        }
        networks = found
        previousCapacitors = Set(found.map { ObjectIdentifier($0.capacitor) })
    }

    func prepareInputs() {
        for network in networks {
            if network.isClamped { network.capacitor.voltage = 0 }
            guard !network.inputs.isEmpty else { continue }
            let voltage = network.voltage ?? .nan
            for input in network.inputs { input.chip.analogInputs[input.pin] = voltage }
        }
    }

    /// A node is active while a driven source is still pulling it somewhere new. Reporting it
    /// inactive once settled lets the workbench stop time-stepping.
    static let settledVolts = 1e-3
    var hasNetworks: Bool {
        networks.contains { network in
            guard let source = network.thevenin else { return false }
            return abs(source.volts - network.capacitor.voltage) > Self.settledVolts ||
                network.eventDelay.isFinite
        }
    }

    var nextEventDelay: Double { networks.map(\.eventDelay).min() ?? .infinity }
    func integrate(_ seconds: Double) { for network in networks { network.integrate(seconds) } }

    func trajectory(on net: Net) -> Trajectory? {
        networks.first { $0.node === net }?.trajectory
    }

    func voltage(on net: Net) -> Double? {
        networks.first { $0.node === net }?.voltage
    }

    func voltageIsUndefined(on net: Net) -> Bool {
        networks.contains { $0.node === net && $0.isGrounded && $0.hasUndefinedSource }
    }
}
