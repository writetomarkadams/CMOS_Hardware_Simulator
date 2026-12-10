struct CircuitFinding: Identifiable, Equatable {
    enum Severity: String { case error, warning, information }
    enum Target: Hashable {
        case pin(WorkbenchTerminal)
        case wire(Int)
        case component(Int)
        case net(WorkbenchTerminal)
    }

    struct ID: Hashable {
        let rule: String
        let target: Target
    }

    let id: ID
    let severity: Severity
    let title: String
    let location: String
    let state: LogicState
    let suggestion: String

    var target: Target { id.target }
}

extension CircuitDiagnosticSnapshot {
    /// An attached resistor is an open DC path when its other end has
    /// nowhere to get drive. Unknown or conditional remote paths defer the check.
    private func resistorHasOpenBiasPath(from terminal: WorkbenchTerminal, peer: Int,
                                         inputNet: WorkbenchTerminal) -> Bool {
        let other = WorkbenchTerminal(partID: terminal.partID, pinNumber: peer)
        guard let anchor = netByTerminal[other] else { return true }
        if anchor == inputNet { return true }
        guard let remote = netByAnchor[anchor], remote.sources.isEmpty,
              remote.strongDrives.allSatisfy({ $0 == .highImpedance }) else { return false }
        return remote.terminals.allSatisfy { endpoint in
            if endpoint == other { return true }
            guard let metadata = terminals[endpoint], !metadata.acceptsAnalogue else { return false }
            switch metadata.role {
            case .requiredInput, .optionalInput, .capacitor, .noConnect:
                return true
            default:
                return false
            }
        }
    }

    /// Prove the circuit has no drive with the contact open from saved
    /// connectivity. An attached capacitor to ground stores charge but
    /// supplies no DC bias. Other paths require more evidence.
    private func lacksBiasWithContactOpen(_ net: SavedNet) -> Bool {
        guard net.sources.isEmpty, net.state == .highImpedance || net.state == .low,
              net.strongDrives.allSatisfy({ $0 == .highImpedance }) else { return false }
        var hasGroundContact = false
        for terminal in net.terminals {
            guard let metadata = terminals[terminal], !metadata.acceptsAnalogue else { return false }
            let peer: Int
            switch metadata.role {
            case .requiredInput:
                continue
            case .resistor(let other):
                guard resistorHasOpenBiasPath(from: terminal, peer: other, inputNet: net.anchor) else { return false }
                continue
            case .contact(let number?):
                hasGroundContact = true
                peer = number
            case .capacitor(let number):
                peer = number
            default:
                return false
            }
            let other = WorkbenchTerminal(partID: terminal.partID, pinNumber: peer)
            guard let anchor = netByTerminal[other], anchor != net.anchor,
                  let ground = netByAnchor[anchor], !ground.sources.isEmpty,
                  ground.sources.allSatisfy({ $0 == .ground }), ground.state == .low
            else { return false }
        }
        return hasGroundContact
    }

    func findings() -> [CircuitFinding] {
        var findings: [CircuitFinding] = []

        func pin(_ part: Part, _ number: Int) -> WorkbenchTerminal {
            WorkbenchTerminal(partID: part.id, pinNumber: number)
        }

        func report(_ rule: String, _ terminal: WorkbenchTerminal, _ title: String, _ suggestion: String,
                    severity: CircuitFinding.Severity = .warning) {
            findings.append(CircuitFinding(id: .init(rule: rule, target: .pin(terminal)),
                                           severity: severity, title: title, location: name(of: terminal),
                                           state: readings[terminal, default: .highImpedance], suggestion: suggestion))
        }

        for net in nets where net.sources.contains(.fiveVolts) && net.sources.contains(.ground) {
            findings.append(CircuitFinding(id: .init(rule: "rail-short", target: .net(net.anchor)),
                                           severity: .error, title: "+5 V and GND share a net",
                                           location: net.name, state: net.state,
                                           suggestion: "Separate the physical +5 V and GND rail connections."))
        }

        // Preserve the established contention scope: non-alias wires and definite
        // opposing strong drives on one saved net resolved to X.
        var checkedNets: Set<WorkbenchTerminal> = []
        for wire in wires.sorted(by: { ($0.sourceRoute == .pinAttachment ? 1 : 0, $0.id) < ($1.sourceRoute == .pinAttachment ? 1 : 0, $1.id) })
            where wire.sourceRoute != .alias {
            guard let anchor = netByTerminal[wire.first], checkedNets.insert(anchor).inserted,
                  let net = netByAnchor[anchor], net.state == .undefined,
                  net.strongDrives.contains(.high), net.strongDrives.contains(.low) else { continue }
            let suggestion = "Separate the HIGH and LOW drivers, or arrange for only one driver to be active at a time."
            if wire.sourceRoute == .pinAttachment,
               let terminal = [wire.first, wire.second].first(where: { !$0.isJunction }) {
                report("contention", terminal, "Opposing outputs share a net", suggestion, severity: .error)
            } else {
                findings.append(CircuitFinding(id: .init(rule: "contention", target: .wire(wire.id)),
                                               severity: .error, title: "Opposing outputs share a net",
                                               location: "\(name(of: wire.first)) ↔ \(name(of: wire.second))",
                                               state: net.state, suggestion: suggestion))
            }
        }

        var reportedUndrivenNets: Set<WorkbenchTerminal> = []
        for part in parts {
            for terminal in part.terminals {
                guard let metadata = terminals[terminal] else { continue }
                if case .supply(let expected) = metadata.role, part.requiresExternalPower {
                    let level: LogicState = expected == .fiveVolts ? .high : .low
                    if metadata.supplyRail != expected || metadata.state != level {
                        let source = expected == .fiveVolts ? "+5 V" : "GND"
                        report("supply", terminal, "Supply pin needs \(source)",
                               "Connect this pin to a \(source) rail and remove any conflicting connection.", severity: .error)
                    }
                }

                guard case .requiredInput(let outputs) = metadata.role, !metadata.acceptsAnalogue else { continue }
                if let anchor = netByTerminal[terminal], let net = netByAnchor[anchor] {
                    if lacksBiasWithContactOpen(net) {
                        guard reportedUndrivenNets.insert(anchor).inserted else { continue }
                        report("contact-missing-bias", terminal, "Input lacks bias when contact opens",
                               "Provide a defined drive or bias on \(net.name) so the input has a defined level when the ground contact opens.")
                    } else if metadata.state == .highImpedance, net.state == .highImpedance, net.onlyKnownInputs,
                              reportedUndrivenNets.insert(anchor).inserted {
                        findings.append(CircuitFinding(id: .init(rule: "undriven-input-net", target: .net(anchor)),
                                                       severity: .warning, title: "Input net has no driver or bias",
                                                       location: net.name, state: net.state,
                                                       suggestion: "Provide a defined signal or bias for \(name(of: terminal))."))
                    }
                } else if metadata.state == .highImpedance {
                    if outputs.allSatisfy({ netByTerminal[pin(part, $0)] == nil }) {
                        report("unused-gate-input", terminal, "Unused gate input is floating",
                               "Tie this CMOS input to a defined level. The unused output can remain open.")
                    } else {
                        report("floating-input", terminal, "Required logic input is floating",
                               "Connect this input to a defined signal or bias.")
                    }
                }
            }
        }

        let counters = parts.filter(\.isCD4026)
        for part in parts {
            if let issue = timingIssues[part.id] {
                report("timer", pin(part, 7), "NE555 timing network issue", issue)
            }
            if part.isCD4026 {
                let controls: [(Int, LogicState, String, String)] = [
                    (2, .high, "Clock is inhibited", "Drive Clock Inhibit (pin 2) LOW to allow counting."),
                    (3, .low, "Segment outputs are disabled", "Drive Display Enable (pin 3) HIGH to show the count."),
                    (15, .high, "Counter is held in reset", "Set Reset (pin 15) LOW to let the counter run.")
                ]
                for (number, asserted, title, suggestion) in controls {
                    let terminal = pin(part, number)
                    let state = readings[terminal, default: .highImpedance]
                    if state == .highImpedance || state == .undefined {
                        report("control", terminal, state == .highImpedance ? "Control input is floating" : "Control input is undefined",
                               suggestion)
                    } else if state == asserted {
                        report("control", terminal, title, suggestion)
                    }
                }
                let clock = pin(part, 1)
                let state = readings[clock, default: .highImpedance]
                if state == .highImpedance || state == .undefined {
                    report("clock", clock, "Clock input needs a defined signal",
                           "Connect a Clock Source output to CLK (pin 1) and run the clock.")
                }
            }
            guard let display = part.display else { continue }
            let commonLevel: LogicState = display.commonAnode ? .high : .low
            for number in display.commonNumbers where readings[pin(part, number)] != commonLevel {
                let source = display.commonAnode ? "+5 V" : "GND"
                report("common", pin(part, number), "Display common needs \(source)",
                       "Connect the display common to \(source).")
            }
            guard !display.commonAnode else { continue }
            let segments = display.segmentNumbers.prefix(7).map { pin(part, $0) }
            let displayNets = segments.map { netByTerminal[$0] }
            let matches = counters.map { counter in
                let outputs = CD4026.segmentPins.map { pin(counter, $0) }
                let matchingNets = zip(displayNets, outputs).compactMap { net, output -> WorkbenchTerminal? in
                    guard let net, net == netByTerminal[output] else { return nil }
                    return net
                }
                return (outputs: outputs, count: Set(matchingNets).count)
            }.sorted { $0.count > $1.count }
            // Require a majority of matching segments before inferring the display's intended driver.
            guard let best = matches.first, best.count >= 4, matches.dropFirst().first?.count != best.count else { continue }
            for (terminal, output) in zip(segments, best.outputs) {
                let expected = netByTerminal[output]
                if expected == nil || netByTerminal[terminal] != expected {
                    report("segment", terminal, "Segment is on a different net",
                           "If this digit should show the counter, remove any other driver from this segment and connect it to \(name(of: output)).")
                }
            }
        }
        return findings
    }

}

extension Workbench {
    func checkCircuit() -> [CircuitFinding] { circuitDiagnosticSnapshot().findings() }

    func currentState(for finding: CircuitFinding) -> LogicState? {
        switch finding.target {
        case .component:
            return nil
        case .net(let terminal):
            return circuitNet(at: terminal)?.state
        case .pin(let terminal):
            return readings[terminal]
        case .wire(let id):
            guard let wire = wires.first(where: { $0.id == id }) else { return nil }
            return readings[wire.first] ?? readings[wire.second] ?? circuitNet(at: wire.first)?.state
        }
    }
}
