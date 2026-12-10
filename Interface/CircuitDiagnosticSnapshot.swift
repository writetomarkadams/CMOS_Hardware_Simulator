/// Value-only copy of saved connectivity and available settled evidence.
struct CircuitDiagnosticSnapshot {
    enum Role {
        case requiredInput(gateOutputs: [Int])
        case optionalInput
        case pushPullOutput
        case triStateOutput
        case sinkOutput
        case supply(SupplyRail)
        case railSource(SupplyRail)
        case bias
        case resistor(peer: Int)
        case passive
        case contact(peer: Int?)
        case capacitor(peer: Int)
        case noConnect
        case unclassified
    }

    struct Terminal {
        let role: Role
        let state: LogicState
        let supplyRail: SupplyRail?
        let acceptsAnalogue: Bool
    }

    struct Part {
        struct Display {
            let commonAnode: Bool
            let commonNumbers: [Int]
            let segmentNumbers: [Int]
        }

        let id: Int
        let terminals: [WorkbenchTerminal]
        let requiresExternalPower: Bool
        let isCD4026: Bool
        let display: Display?
    }

    struct SavedNet {
        let anchor: WorkbenchTerminal
        let name: String
        let state: LogicState
        let sources: [SupplyRail]
        let strongDrives: [LogicState]
        let onlyKnownInputs: Bool
        let terminals: [WorkbenchTerminal]
    }

    let parts: [Part]
    let terminals: [WorkbenchTerminal: Terminal]
    let wires: [WorkbenchWire]
    let labels: [WorkbenchNetLabel]
    let powerMode: PowerMode
    let readings: [WorkbenchTerminal: LogicState]
    let timingIssues: [Int: String]
    let names: [WorkbenchTerminal: String]
    let nets: [SavedNet]
    let netByTerminal: [WorkbenchTerminal: WorkbenchTerminal]
    let netByAnchor: [WorkbenchTerminal: SavedNet]

    func name(of terminal: WorkbenchTerminal) -> String {
        names[terminal] ?? "Part \(terminal.partID), pin \(terminal.pinNumber)"
    }
}

extension Workbench {
    func circuitDiagnosticSnapshot() -> CircuitDiagnosticSnapshot {
        typealias Snapshot = CircuitDiagnosticSnapshot
        var terminals: [WorkbenchTerminal: Snapshot.Terminal] = [:]
        var names: [WorkbenchTerminal: String] = [:]
        let snapshotParts = parts.sorted { $0.id < $1.id }.map { part in
            let roles = electricalRoles(for: part.component)
            let pins = part.pins
            let placed = pins.keys.sorted().map { WorkbenchTerminal(partID: part.id, pinNumber: $0) }
            for terminal in placed {
                let pin = pins[terminal.pinNumber]!
                let schmitt = part.component as? CD40106
                terminals[terminal] = Snapshot.Terminal(
                    role: roles[pin.number] ?? (pin.direction == .noConnect ? .noConnect : .unclassified),
                    state: pin.state, supplyRail: pin.supplyRail,
                    acceptsAnalogue: schmitt?.analogInputs[pin.number] != nil)
                names[terminal] = label(for: terminal)
            }
            let display = (part.component as? SevenSegmentDisplay).map {
                Snapshot.Part.Display(commonAnode: $0.commonAnode, commonNumbers: $0.commonNumbers,
                                      segmentNumbers: $0.segmentNumbers)
            }
            return Snapshot.Part(id: part.id, terminals: placed,
                                 requiresExternalPower: (part.component as? any PoweredChip)
                                     .map { requiresExplicitSupply(for: $0) } ?? false,
                                 isCD4026: part.component is CD4026, display: display)
        }

        let endpoints = Set(wires.flatMap { [$0.first, $0.second] } + netLabels.map(\.terminal))
        var groups: [ObjectIdentifier: (Net, [WorkbenchTerminal])] = [:]
        for endpoint in endpoints.sorted(by: {
                ($0.isJunction ? 1 : 0, $0.partID, $0.pinNumber)
                    < ($1.isJunction ? 1 : 0, $1.partID, $1.pinNumber)
        }) {
            names[endpoint] = names[endpoint] ?? label(for: endpoint)
            guard let net = circuitNet(at: endpoint) else { continue }
            groups[ObjectIdentifier(net), default: (net, [])].1.append(endpoint)
        }
        var nets: [Snapshot.SavedNet] = []
        var netByTerminal: [WorkbenchTerminal: WorkbenchTerminal] = [:]
        for (net, endpoints) in groups.values {
            let anchor = endpoints[0]
            for terminal in endpoints { netByTerminal[terminal] = anchor }
            let placed = endpoints.filter { !$0.isJunction }
            let onlyKnownInputs = !placed.isEmpty && placed.allSatisfy { terminal in
                guard let metadata = terminals[terminal], !metadata.acceptsAnalogue,
                      case .requiredInput = metadata.role else { return false }
                return true
            }
            nets.append(Snapshot.SavedNet(anchor: anchor, name: net.name, state: net.state,
                                         sources: net.pins.compactMap(\.drivenSupplyRail),
                                         strongDrives: net.pins.filter { !$0.isWeakDriver }.map(\.driveState),
                                         onlyKnownInputs: onlyKnownInputs, terminals: placed))
        }
        nets.sort { ($0.anchor.partID, $0.anchor.pinNumber) < ($1.anchor.partID, $1.anchor.pinNumber) }
        return Snapshot(parts: snapshotParts, terminals: terminals, wires: wires, labels: netLabels,
                        powerMode: powerMode, readings: readings, timingIssues: timingIssues, names: names,
                        nets: nets, netByTerminal: netByTerminal,
                        netByAnchor: Dictionary(uniqueKeysWithValues: nets.map { ($0.anchor, $0) }))
    }

    private func electricalRoles(for component: any LogicComponent) -> [Int: CircuitDiagnosticSnapshot.Role] {
        typealias Role = CircuitDiagnosticSnapshot.Role
        var roles: [Int: Role] = [:]
        if let chip = component as? any PoweredChip {
            roles[chip.supplyPins.vdd] = .supply(.fiveVolts)
            for number in [chip.supplyPins.vss] + chip.additionalGroundPins {
                roles[number] = .supply(.ground)
            }
        }

        func gate(_ inputs: [Int], outputs: [Int]) {
            for input in inputs { roles[input] = .requiredInput(gateOutputs: outputs) }
            for output in outputs { roles[output] = .pushPullOutput }
        }
        switch component {
        case let chip as QuadLogicChip:
            for unit in QuadGate.allCases {
                let pins = chip.terminals(for: unit)
                gate([pins.inputA, pins.inputB], outputs: [pins.output])
            }
        case is CD40106:
            for (input, output) in CD40106.gatePins { gate([input], outputs: [output]) }
        case is CD4078B:
            gate(CD4078B.inputNumbers, outputs: [CD4078B.orOutput, CD4078B.norOutput])
        case is CXO_DIP8:
            roles[1] = .optionalInput
            roles[5] = .triStateOutput
        case is NE555:
            roles[3] = .pushPullOutput
            roles[5] = .optionalInput
            roles[7] = .sinkOutput
        case let power as WorkbenchPower:
            roles[1] = .railSource(power.rail == .fiveVolts ? .fiveVolts : .ground)
        case is WorkbenchClock, is WorkbenchSwitch:
            roles[1] = .pushPullOutput
        case is WorkbenchPullUp:
            roles[1] = .bias
        case is Resistor:
            roles = [1: .resistor(peer: 2), 2: .resistor(peer: 1)]
        case is Capacitor:
            roles = [1: .capacitor(peer: 2), 2: .capacitor(peer: 1)]
        case is PinHeader:
            roles = component.pins.mapValues { _ in .passive }
        case let contact as any MomentaryMechanicalContact:
            roles = contact.pins.mapValues { _ in .contact(peer: nil) }
            // An SPDT may select a legitimate alternate source or open throw.
            if let mechanical = contact as? MechanicalSwitch, mechanical.designation == .spdt { break }
            // Encoder A and B each open independently from their shared common.
            var peers: [Int: Set<Int>] = [:]
            for (first, second) in contact.possibleConnections {
                peers[first.number, default: []].insert(second.number)
                peers[second.number, default: []].insert(first.number)
            }
            for (number, others) in peers where others.count == 1 {
                guard let peer = others.first else { continue }
                roles[number] = .contact(peer: peer)
            }
        default:
            break
        }
        return roles
    }
}
