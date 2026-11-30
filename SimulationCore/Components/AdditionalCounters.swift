// These digital models require reset or preset to establish an initial count.
private func counterPins(inputs: [(Int, String)], outputs: [(Int, String)]) -> [Int: Pin] {
    var pins = [
        8: Pin(number: 8, name: "VSS", direction: .power),
        16: Pin(number: 16, name: "VDD", direction: .power)
    ]
    for (number, name) in inputs { pins[number] = Pin(number: number, name: name, direction: .input) }
    for (number, name) in outputs { pins[number] = Pin(number: number, name: name, direction: .output) }
    return pins
}

private func and(_ a: LogicState, _ b: LogicState) -> LogicState {
    if a == .low || b == .low { return .low }
    return a == .high && b == .high ? .high : .undefined
}

// Four ten-bit lanes, indexed by (clock << 1) | inhibit. While unseeded
// only the low lane is used, and the first observation cannot count.
private struct DecodedDecadeState {
    private static let countMask: UInt64 = 0x3ff
    private var rows = Self.countMask
    private var previousClock: SharedClockSampleID?
    private var previousInhibit: SharedClockSampleID?

    private var seeded = false

    mutating func update(clock: Pin, inhibit: Pin, reset: LogicState) {
        let clockMask = Self.levelMask(clock.state)
        let inhibitMask = Self.levelMask(inhibit.state)
        // A definite input has just one realization, even on a new stream.
        // Use the electrical observation identity only for an uncertain bit.
        let clockID = clockMask == 3 ? clock.sampleDirectClockInput().id : nil
        let inhibitID = inhibitMask == 3 ? inhibit.sampleDirectClockInput().id : nil
        let hadHistory = seeded
        let newClock = clockID == nil || previousClock != clockID
        let newInhibit = inhibitID == nil || previousInhibit != inhibitID
        seeded = true
        previousClock = clockID
        previousInhibit = inhibitID

        if clockMask != 3 && inhibitMask != 3 {
            let pair = (clockMask == 2 ? 2 : 0) + (inhibitMask == 2 ? 1 : 0)
            let shift = pair * 10
            if rows >> shift != 0 && rows & ~(Self.countMask << shift) == 0 {
                if reset == .high { rows = 1 << shift }
                if reset != .low { rows |= 1 << shift }
                return
            }
        }

        let shared = clockID != nil && clockID == inhibitID
        var next: UInt64 = 0
        var remaining = rows
        while remaining != 0 {
            let from = remaining.trailingZeroBitCount / 10
            let shift = from * 10
            let counts = (remaining >> shift) & Self.countMask
            remaining &= ~(Self.countMask << shift)
            // A pin with no new observation keeps its realized value.
            let clocks = newClock ? clockMask : 1 << (from >> 1)
            let inhibits = newInhibit ? inhibitMask : 1 << (from & 1)
            for c in 0...1 where clocks & (1 << c) != 0 {
                for i in 0...1 where inhibits & (1 << i) != 0 && (!shared || c == i) {
                    let to = (c << 1) | i
                    // The qualified transitions are LOW/LOW -> HIGH/LOW
                    // and HIGH/HIGH -> HIGH/LOW. A two-bit change holds.
                    let advances = hadHistory && to == 2 && (from == 0 || from == 3)
                    var updated = advances ? ((counts << 1) & Self.countMask) | (counts >> 9) : counts
                    if reset == .high { updated = 1 }
                    if reset != .low { updated |= 1 }
                    next |= updated << (to * 10)
                }
            }
        }
        rows = next
    }

    private static func levelMask(_ level: LogicState) -> Int {
        switch level {
        case .low: 1
        case .high: 2
        case .undefined, .highImpedance: 3
        }
    }

    var possibleCounts: UInt64 {
        (rows | (rows >> 10) | (rows >> 20) | (rows >> 30)) & Self.countMask
    }

    static func output(_ counts: UInt64, _ highAtCount: (Int) -> Bool) -> LogicState {
        var remaining = counts
        var low = false
        var high = false
        while remaining != 0 {
            let count = remaining.trailingZeroBitCount
            if highAtCount(count) { high = true } else { low = true }
            if low && high { return .undefined }
            remaining &= remaining - 1
        }
        return PresettableCounterState.consensus(low: low, high: high)
    }
}

final class CD4017: PoweredChip {
    static let outputPins = [3, 2, 4, 7, 10, 1, 5, 6, 9, 11]
    let supplyPins = (vdd: 16, vss: 8)
    let pins = counterPins(
        inputs: [(14, "CLK"), (13, "CLOCK INHIBIT"), (15, "RESET")],
        outputs: Array(zip(CD4017.outputPins, (0...9).map { "Q\($0)" })) + [(12, "CARRY OUT")]
    )
    private let decodedOutputs: [Pin]
    private let carryOutput: Pin
    private let clockInput: Pin
    private let inhibitInput: Pin
    private let resetInput: Pin
    private var sequence = DecodedDecadeState()

    init() {
        let physicalPins = pins
        decodedOutputs = Self.outputPins.map { physicalPins[$0]! }
        carryOutput = pins[12]!
        clockInput = pins[14]!
        inhibitInput = pins[13]!
        resetInput = pins[15]!
        clockInput.tracksClockProvenance = true
        inhibitInput.tracksClockProvenance = true
    }

    func powerDidFail() { sequence = DecodedDecadeState() }

    func evaluate() {
        sequence.update(clock: clockInput,
                        inhibit: inhibitInput, reset: resetInput.state)
        let counts = sequence.possibleCounts
        for (digit, output) in decodedOutputs.enumerated() {
            let bit: UInt64 = 1 << digit
            output.drive(counts & bit == 0 ? .low : counts == bit ? .high : .undefined)
        }
        let lowDecade: UInt64 = 0b11111
        carryOutput.drive(counts & lowDecade == 0 ? .low : counts & ~lowDecade == 0 ? .high : .undefined)
    }
}

final class CD4026: PoweredChip {
    static let segmentPins = [10, 12, 13, 9, 11, 6, 7]
    private static let digits = ["abcdef", "bc", "abdeg", "abcdg", "bcfg",
                                 "acdfg", "acdefg", "abc", "abcdefg", "abcdfg"]
    let supplyPins = (vdd: 16, vss: 8)
    let pins = counterPins(
        inputs: [(1, "CLK"), (2, "CLOCK INHIBIT"), (3, "DISPLAY ENABLE"), (15, "RESET")],
        outputs: Array(zip(CD4026.segmentPins, "abcdefg".map(String.init))) +
            [(4, "DISPLAY ENABLE OUT"), (5, "CARRY OUT"), (14, "UNGATED c")]
    )
    private var sequence = DecodedDecadeState()

    init() {
        pins[1]!.tracksClockProvenance = true
        pins[2]!.tracksClockProvenance = true
    }

    func powerDidFail() { sequence = DecodedDecadeState() }

    func evaluate() {
        sequence.update(clock: pins[1]!, inhibit: pins[2]!, reset: pins[15]!.state)
        let counts = sequence.possibleCounts
        let enable = pins[3]!.state
        pins[4]!.drive(enable == .highImpedance ? .undefined : enable)
        for (number, segment) in zip(Self.segmentPins, "abcdefg") {
            let decoded = DecodedDecadeState.output(counts) { Self.digits[$0].contains(segment) }
            pins[number]!.drive(and(enable, decoded))
        }
        pins[14]!.drive(DecodedDecadeState.output(counts) { Self.digits[$0].contains("c") })
        pins[5]!.drive(DecodedDecadeState.output(counts) { $0 < 5 })
    }
}

final class CD4516: PoweredChip {
    static let outputPins = PresettableCounterState.outputPins
    static let presetPins = PresettableCounterState.presetPins
    let supplyPins = (vdd: 16, vss: 8)
    let pins = counterPins(
        inputs: [(1, "PE"), (5, "CARRY IN"), (9, "RESET"), (10, "UP/DOWN"), (15, "CLK")] +
            Array(zip(CD4516.presetPins, (0...3).map { "P\($0)" })),
        outputs: Array(zip(CD4516.outputPins, (0...3).map { "Q\($0)" })) + [(7, "CARRY OUT")]
    )
    private var counter = PresettableCounterState(maximum: 15)

    init() {
        pins[15]!.tracksClockProvenance = true
    }

    func powerDidFail() {
        counter.powerDidFail()
    }

    func evaluate() {
        counter.evaluate(pins)
    }
}

final class CD4029: PoweredChip {
    static let outputPins = PresettableCounterState.outputPins // Q1 through Q4, least significant first.
    static let jamPins = PresettableCounterState.presetPins
    let supplyPins = (vdd: 16, vss: 8)
    let pins = counterPins(
        inputs: [(1, "PE"), (5, "CARRY IN"), (9, "BINARY/DECADE"), (10, "UP/DOWN"), (15, "CLK")] +
            Array(zip(CD4029.jamPins, (1...4).map { "JAM \($0)" })),
        outputs: Array(zip(CD4029.outputPins, (1...4).map { "Q\($0)" })) + [(7, "CARRY OUT")]
    )
    private static let allCounts = 0..<16
    private var history = CorrelatedClockHistory(initialStates: CD4029.allCounts)
    private var lastClock: LogicState?
    private var lastDriveObservations: [ObjectIdentifier: ClockDriveObservation] = [:]
    private var ordinal: UInt64 = 0
    private var lastInputs: Inputs?
    private var carry: LogicState = .undefined

    private struct Inputs: Equatable {
        let presetEnable: LogicState
        let carryIn: LogicState
        let binaryMode: LogicState
        let direction: LogicState
        let jam: [LogicState]
    }

    init() {
        pins[15]!.tracksClockProvenance = true
    }

    func powerDidFail() {
        history.invalidateClock(resetTo: Self.allCounts)
        lastClock = nil
        lastDriveObservations = [:]
        lastInputs = nil
    }

    func evaluate() {
        let clock = pins[15]!
        let presetEnable = pins[1]!.state
        let inputs = Inputs(
            presetEnable: presetEnable,
            carryIn: pins[5]!.state,
            binaryMode: pins[9]!.state,
            direction: pins[10]!.state,
            jam: presetEnable == .low ? [] : Self.jamPins.map { pins[$0]!.state }
        )
        let controlsChanged = lastInputs != inputs
        // The engine resolves inputs before evaluation, so common-clock
        // counters sample settled pre-edge CI regardless of registration order.
        if lastClock != clock.state || lastDriveObservations != clock.clockDriveObservations {
            ordinal += 1
            let sample = ResolvedClockSample(id: ClockSampleID(ordinal: ordinal), level: clock.state)
            update(inputs, sample: sample, controlsChanged: controlsChanged)
            lastClock = clock.state
            lastDriveObservations = clock.clockDriveObservations
        } else if controlsChanged {
            update(inputs, sample: nil, controlsChanged: true)
        }
        lastInputs = inputs

        if let count = history.unanimousState {
            for (bit, number) in Self.outputPins.enumerated() {
                pins[number]!.drive(count & (1 << bit) == 0 ? .low : .high)
            }
        } else {
            let candidates = history.possibleStates
            for (bit, number) in Self.outputPins.enumerated() {
                let mask = 1 << bit
                let hasLow = candidates.contains { $0 & mask == 0 }
                let hasHigh = candidates.contains { $0 & mask != 0 }
                pins[number]!.drive(PresettableCounterState.consensus(low: hasLow, high: hasHigh))
            }
        }
        pins[7]!.drive(carry)
    }

    private func update(_ inputs: Inputs, sample: ResolvedClockSample?, controlsChanged: Bool) {
        var sawRise = false
        var carryLow = false
        var carryHigh = false
        func recordCarry(_ value: Int, modulus: Int, up: Bool, inhibited: Bool) {
            let terminal = up ? modulus - 1 : 0
            carryLow = carryLow || (!inhibited && (value >= modulus || value == terminal))
            carryHigh = carryHigh || inhibited || value != terminal
        }

        let definiteJam = inputs.jam.allSatisfy { $0 == .low || $0 == .high }
        if definiteJam && [inputs.presetEnable, inputs.carryIn, inputs.binaryMode, inputs.direction]
            .allSatisfy({ $0 == .low || $0 == .high }) {
            let modulus = inputs.binaryMode == .high ? 16 : 10
            let up = inputs.direction == .high
            let inhibited = inputs.carryIn == .high
            var jam = 0
            for (bit, level) in inputs.jam.enumerated() where level == .high { jam |= 1 << bit }

            func advance(_ count: Int, _ event: ClockSampleTransition) -> CountSuccessors {
                let rising = event == .rising
                sawRise = sawRise || rising
                let successors: CountSuccessors
                if inputs.presetEnable == .high {
                    successors = .one(jam)
                } else if rising && !inhibited {
                    successors = Self.advance(count, modulus: modulus, up: up)
                } else {
                    successors = .one(count)
                }
                for value in successors { recordCarry(value, modulus: modulus, up: up, inhibited: inhibited) }
                return successors
            }
            apply(sample, transition: advance)
        } else {
            let preset: Set<Int> = inputs.jam.isEmpty ? [] : Set(Self.allCounts.filter { value in
                inputs.jam.enumerated().allSatisfy { bit, state in
                    let level: LogicState = value & (1 << bit) == 0 ? .low : .high
                    return state == level || state == .undefined || state == .highImpedance
                }
            })
            let modes = PresettableCounterState.possibilities(inputs.binaryMode)
            let directions = PresettableCounterState.possibilities(inputs.direction)
            let inhibits = PresettableCounterState.possibilities(inputs.carryIn)

            func advance(_ count: Int, _ event: ClockSampleTransition) -> Set<Int> {
                let rising = event == .rising
                sawRise = sawRise || rising
                var successors: Set<Int> = []
                for binary in modes {
                    let modulus = binary ? 16 : 10
                    for up in directions {
                        for inhibited in inhibits {
                            var branch = preset
                            if inputs.presetEnable != .high {
                                if rising && !inhibited {
                                    branch.formUnion(Self.advance(count, modulus: modulus, up: up))
                                } else {
                                    branch.insert(count)
                                }
                            }
                            for value in branch {
                                recordCarry(value, modulus: modulus, up: up, inhibited: inhibited)
                            }
                            successors.formUnion(branch)
                        }
                    }
                }
                return successors
            }
            apply(sample, transition: advance)
        }

        // Keep carry computed from the same mode, direction and CI branches
        // that produced these counts. A control change recomputes it.
        if sawRise || controlsChanged {
            carry = PresettableCounterState.consensus(low: carryLow, high: carryHigh)
        }
    }

    private func apply<Successors: Sequence>(
        _ sample: ResolvedClockSample?,
        transition: (Int, ClockSampleTransition) -> Successors
    ) where Successors.Element == Int {
        if let sample {
            history.consume(sample, applying: transition)
        } else {
            history.updateStates { transition($0, .hold) }
        }
    }

    private enum CountSuccessors: Sequence {
        case one(Int)
        case all

        func makeIterator() -> Range<Int>.Iterator {
            switch self {
            case .one(let count): (count..<(count + 1)).makeIterator()
            case .all: CD4029.allCounts.makeIterator()
            }
        }
    }

    private static func advance(_ count: Int, modulus: Int, up: Bool) -> CountSuccessors {
        // Preserve the full four-bit result for an enabled invalid decade
        // transition, confined to the clock branch in which it happens.
        guard count < modulus else { return .all }
        let step = up ? 1 : modulus - 1
        return .one((count + step) % modulus)
    }
}

enum DualCounterKind: String, CaseIterable {
    case bcd = "CD4518"
    case binary = "CD4520"
    var modulus: Int { self == .bcd ? 10 : 16 }
}

// Four 16-bit lanes, indexed by (clock << 1) | enable. The BCD
// domain uses only the first ten bits in each lane.
private struct DualCounterSequence {
    let domain: UInt64
    let terminal: Int
    private var rows: UInt64
    private var previousClock: SharedClockSampleID?
    private var previousEnable: SharedClockSampleID?
    private var seeded = false

    init(modulus: Int) {
        domain = (1 << modulus) - 1
        terminal = modulus - 1
        rows = domain
    }

    mutating func invalidate() {
        rows = domain
        previousClock = nil
        previousEnable = nil
        seeded = false
    }

    mutating func update(clock: Pin, enable: Pin, reset: LogicState) {
        let clockMask = Self.levelMask(clock.state)
        let enableMask = Self.levelMask(enable.state)
        // A definite resolved level has only one realization.
        let clockID = clockMask == 3 ? clock.sampleDirectClockInput().id : nil
        let enableID = enableMask == 3 ? enable.sampleDirectClockInput().id : nil
        let hadHistory = seeded
        let newClock = clockID == nil || previousClock != clockID
        let newEnable = enableID == nil || previousEnable != enableID
        previousClock = clockID
        previousEnable = enableID
        seeded = true

        if clockMask != 3 && enableMask != 3 {
            let pair = (clockMask == 2 ? 2 : 0) + (enableMask == 2 ? 1 : 0)
            let shift = pair * 16
            if rows & ~(domain << shift) == 0 {
                if reset == .high { rows = 1 << shift }
                if reset != .low { rows |= 1 << shift }
                return
            }
        }

        let tied = clockID != nil && clockID == enableID
        var next: UInt64 = 0
        var remaining = rows
        while remaining != 0 {
            let from = remaining.trailingZeroBitCount / 16
            let shift = from * 16
            let counts = (remaining >> shift) & domain
            remaining &= ~(domain << shift)
            let clocks = newClock ? clockMask : 1 << (from >> 1)
            let enables = newEnable ? enableMask : 1 << (from & 1)
            for c in 0...1 where clocks & (1 << c) != 0 {
                for e in 0...1 where enables & (1 << e) != 0 && (!tied || c == e) {
                    let to = (c << 1) | e
                    // From LOW/HIGH, only one realized input may change.
                    let advances = hadHistory && from == 1 && (to == 3 || to == 0)
                    var updated = advances ? ((counts << 1) & domain) | (counts >> terminal) : counts
                    if reset == .high { updated = 1 }
                    if reset != .low { updated |= 1 }
                    next |= updated << (to * 16)
                }
            }
        }
        rows = next
    }

    private static func levelMask(_ level: LogicState) -> Int {
        switch level {
        case .low: 1
        case .high: 2
        case .undefined, .highImpedance: 3
        }
    }

    var possibleCounts: UInt64 {
        (rows | (rows >> 16) | (rows >> 32) | (rows >> 48)) & domain
    }
}

private struct DualCounterHalf {
    private static let highMasks: [UInt64] = [0xAAAA, 0xCCCC, 0xF0F0, 0xFF00]
    let clock: Pin
    let enable: Pin
    let reset: Pin
    let outputs: [Pin]
    var sequence: DualCounterSequence

    init(pins: [Int: Pin], offset: Int, modulus: Int) {
        clock = pins[1 + offset]!
        enable = pins[2 + offset]!
        reset = pins[7 + offset]!
        outputs = (3...6).map { pins[$0 + offset]! }
        sequence = DualCounterSequence(modulus: modulus)
        clock.tracksClockProvenance = true
        enable.tracksClockProvenance = true
    }

    mutating func evaluate() {
        sequence.update(clock: clock, enable: enable, reset: reset.state)
        let counts = sequence.possibleCounts
        for (index, output) in outputs.enumerated() {
            let mask = Self.highMasks[index]
            output.drive(counts & mask == 0 ? .low : counts & ~mask == 0 ? .high : .undefined)
        }
    }
}

final class DualCounter: PoweredChip {
    let kind: DualCounterKind
    let supplyPins = (vdd: 16, vss: 8)
    let pins: [Int: Pin]
    private var a: DualCounterHalf
    private var b: DualCounterHalf

    init(_ kind: DualCounterKind) {
        self.kind = kind
        let pins = counterPins(
            inputs: [(1, "CLK A"), (2, "ENABLE A"), (7, "RESET A"),
                     (9, "CLK B"), (10, "ENABLE B"), (15, "RESET B")],
            outputs: (0..<2).flatMap { unit in
                (0..<4).map { (3 + unit * 8 + $0, "Q\($0 + 1)") }
            }
        )
        self.pins = pins
        a = DualCounterHalf(pins: pins, offset: 0, modulus: kind.modulus)
        b = DualCounterHalf(pins: pins, offset: 8, modulus: kind.modulus)
    }

    func powerDidFail() {
        a.sequence.invalidate()
        b.sequence.invalidate()
    }

    func evaluate() {
        a.evaluate()
        b.evaluate()
    }
}

enum CounterChip: String, CaseIterable, Codable {
    case cd4017 = "CD4017"
    case cd4026 = "CD4026"
    case cd4029 = "CD4029"
    case cd4516 = "CD4516"
    case ls90 = "SN74LS90"
    case ls92 = "SN74LS92"
    case ls93 = "SN74LS93"

    var isTTL: Bool {
        switch self {
        case .ls90, .ls92, .ls93: true
        default: false
        }
    }

    var detail: String {
        switch self {
        case .cd4017: "Decade Counter · Ten Decoded Outputs"
        case .cd4026: "Decade Counter · Seven-Segment Driver"
        case .cd4029: "Presettable Binary/Decade Up/Down Counter"
        case .cd4516: "Presettable Binary Up/Down Counter"
        case .ls90: "Decade Counter · Divide by 2 and 5"
        case .ls92: "Divide-by-12 Counter · Divide by 2 and 6"
        case .ls93: "Binary Counter · Divide by 2 and 8"
        }
    }

    func makeComponent() -> any PoweredChip {
        switch self {
        case .cd4017: CD4017()
        case .cd4026: CD4026()
        case .cd4029: CD4029()
        case .cd4516: CD4516()
        case .ls90, .ls92, .ls93: SN74LSCounter(self)
        }
    }

    static func kind(of component: any LogicComponent) -> Self? {
        switch component {
        case is CD4017: .cd4017
        case is CD4026: .cd4026
        case is CD4029: .cd4029
        case is CD4516: .cd4516
        case let chip as SN74LSCounter: chip.kind
        default: nil
        }
    }
}
