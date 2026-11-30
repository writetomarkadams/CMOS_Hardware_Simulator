/// Net lookups shared by the RC timing recognisers.
struct NetTopology {
    private let byPin: [ObjectIdentifier: Net]

    init(nets: [Net]) {
        var map: [ObjectIdentifier: Net] = [:]
        for net in nets { for pin in net.pins { map[ObjectIdentifier(pin)] = net } }
        byPin = map
    }

    func net(_ pin: Pin) -> Net? { byPin[ObjectIdentifier(pin)] }

    func same(_ a: Pin, _ b: Pin) -> Bool {
        guard let first = net(a), let second = net(b) else { return false }
        return first === second
    }

    /// True when the pin's net is held at the rail by an actual supply driver.
    func rail(_ pin: Pin, _ rail: SupplyRail) -> Bool {
        guard let node = net(pin) else { return false }
        let desired: LogicState = rail == .fiveVolts ? .high : .low
        return node.state == desired && node.pins.contains { $0.drivenSupplyRail == rail && $0.driveState == desired }
    }

    /// The resistor terminal away from `pin`, or nil if neither terminal is on that net.
    func opposite(_ resistor: Resistor, _ pin: Pin) -> Pin? {
        if same(resistor.pins[1]!, pin) { return resistor.pins[2]! }
        if same(resistor.pins[2]!, pin) { return resistor.pins[1]! }
        return nil
    }

    /// True when every pin on the net is one of `allowed`.
    func only(_ node: Net?, _ allowed: [Pin]) -> Bool {
        guard let node else { return false }
        return node.pins.allSatisfy { pin in allowed.contains { $0 === pin } }
    }
}

/// An ideal RC solver the engine steps between logic settles. Each system recognises only the
/// networks it supports and rejects everything else with a warning.
protocol TimingSystem: AnyObject {
    var hasNetworks: Bool { get }
    /// Recognise networks. Must run each settle, in registration order.
    func configure(components: [any LogicComponent], nets: [Net], automaticPower: Bool)
    /// Publish solved voltages to the components that read them.
    func prepareInputs()
    /// Seconds until the next logic-relevant threshold crossing, or infinity.
    var nextEventDelay: Double { get }
    func integrate(_ seconds: Double)
    /// Voltage a scope probe should show for this net, if the system owns it.
    func voltage(on net: Net) -> Double?
}

/// A component that reports unsupported RC wiring around its pins.
protocol TimingDiagnosing {
    var timingIssue: String? { get }
}
