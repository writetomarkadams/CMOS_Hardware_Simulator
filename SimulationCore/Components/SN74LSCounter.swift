/// TI SN74LS90N / SN74LS92N / SN74LS93N (PDIP-14), SDLS940A, pp. 1–4, 8–10.
final class SN74LSCounter: PoweredChip {
    let kind: CounterChip
    let supplyPins = (vdd: 5, vss: 10)
    let pins: [Int: Pin]

    private let clockA: Pin
    private let clockB: Pin
    private let resetPins: (Pin, Pin)
    private let presetPins: (Pin, Pin)?
    private let outputs: [(pin: Pin, highAt: UInt64)]
    private let domain: UInt64
    private let wrapShift: Int

    // Four 16-bit clock lanes, indexed by (CKA << 1) | CKB.
    // Within a lane each bit is one (B sequence index, A bit) pair.
    private var rows: UInt64
    private var previousA: SharedClockSampleID?
    private var previousB: SharedClockSampleID?
    private var seeded = false

    init(_ kind: CounterChip) {
        self.kind = kind
        let resetNumbers: (Int, Int)
        let outputsB: [Int]
        let sequenceB: [Int]
        switch kind {
        case .ls90:
            resetNumbers = (2, 3)
            outputsB = [9, 8, 11]
            sequenceB = [0, 1, 2, 3, 4]
        case .ls92:
            resetNumbers = (6, 7)
            outputsB = [11, 9, 8]
            sequenceB = [0, 1, 2, 4, 5, 6]
        case .ls93:
            resetNumbers = (2, 3)
            outputsB = [9, 8, 11]
            sequenceB = Array(0..<8)
        default:
            preconditionFailure("An SN74LS counter designation is required")
        }

        domain = (1 << (2 * sequenceB.count)) - 1
        wrapShift = 2 * sequenceB.count - 2
        rows = domain

        let inputs = [(1, "CKB"), (14, "CKA"), (resetNumbers.0, "R0(1)"), (resetNumbers.1, "R0(2)")]
            + (kind == .ls90 ? [(6, "R9(1)"), (7, "R9(2)")] : [])
        let outputs = [(12, "QA")] + Array(zip(outputsB, ["QB", "QC", "QD"]))
        var pins = [
            5: Pin(number: 5, name: "VCC", direction: .power),
            10: Pin(number: 10, name: "GND", direction: .power)
        ]
        for (number, name) in inputs { pins[number] = Pin(number: number, name: name, direction: .input) }
        for (number, name) in outputs { pins[number] = Pin(number: number, name: name, direction: .output) }
        for number in 1...14 where pins[number] == nil {
            pins[number] = Pin(number: number, name: "NC", direction: .noConnect)
        }
        self.pins = pins
        clockA = pins[14]!
        clockB = pins[1]!
        clockA.tracksClockProvenance = true
        clockB.tracksClockProvenance = true
        resetPins = (pins[resetNumbers.0]!, pins[resetNumbers.1]!)
        presetPins = kind == .ls90 ? (pins[6]!, pins[7]!) : nil
        self.outputs = outputs.enumerated().map { index, output in
            var highAt: UInt64 = 0
            for (bIndex, value) in sequenceB.enumerated() {
                for a in 0...1 where ((value << 1) | a) & (1 << index) != 0 {
                    highAt |= 1 << (2 * bIndex + a)
                }
            }
            return (pins[output.0]!, highAt)
        }
    }

    func powerDidFail() {
        rows = domain
        previousA = nil
        previousB = nil
        seeded = false
    }

    func evaluate() {
        update(reset: Self.asserted(resetPins), preset: presetPins.map(Self.asserted) ?? .low)
        let counts = (rows | (rows >> 16) | (rows >> 32) | (rows >> 48)) & domain
        for (pin, highAt) in outputs {
            pin.drive(counts & highAt == 0 ? .low : counts & ~highAt == 0 ? .high : .undefined)
        }
    }

    private func update(reset: LogicState, preset: LogicState) {
        let aMask = Self.levelMask(clockA.state)
        let bMask = Self.levelMask(clockB.state)
        let aID = aMask == 3 ? clockA.sampleDirectClockInput().id : nil
        let bID = bMask == 3 ? clockB.sampleDirectClockInput().id : nil
        let freshA = aID == nil || aID != previousA
        let freshB = bID == nil || bID != previousB
        let hadHistory = seeded
        seeded = true
        previousA = aID
        previousB = bID

        // A definite preset excludes both reset and counting. Every control
        // branch still consumes the current clocks, preventing replay.
        var forced: UInt64 = preset == .low ? 0 : 1 << 9
        if preset != .high && reset != .low { forced |= 1 }
        let canCount = preset != .high && reset != .high
        if aMask != 3 && bMask != 3 {
            let lane = (aMask == 2 ? 2 : 0) + (bMask == 2 ? 1 : 0)
            let shift = lane * 16
            if rows & ~(domain << shift) == 0 {
                rows = (canCount ? rows : 0) | (forced << shift)
                return
            }
        }

        let tied = aID != nil && aID == bID
        var next: UInt64 = 0
        var remaining = rows
        while remaining != 0 {
            let from = remaining.trailingZeroBitCount / 16
            let shift = from * 16
            let counts = (remaining >> shift) & domain
            remaining &= ~(domain << shift)
            let levelsA = freshA ? aMask : 1 << (from >> 1)
            let levelsB = freshB ? bMask : 1 << (from & 1)
            for a in 0...1 where levelsA & (1 << a) != 0 {
                for b in 0...1 where levelsB & (1 << b) != 0 && (!tied || a == b) {
                    var updated = canCount ? counts : 0
                    if canCount && hadHistory {
                        // Independent simultaneous falling edges advance both
                        // sections. A swaps adjacent bits, B rotates pairs.
                        if from & 2 != 0 && a == 0 {
                            updated = ((updated & 0x5555) << 1) | ((updated & 0xAAAA) >> 1)
                        }
                        if from & 1 != 0 && b == 0 {
                            updated = ((updated << 2) & domain) | (updated >> wrapShift)
                        }
                    }
                    next |= (updated | forced) << (((a << 1) | b) * 16)
                }
            }
        }
        rows = next
    }

    private static func levelMask(_ symbol: LogicState) -> Int {
        switch symbol {
        case .low: 1
        case .high: 2
        case .undefined, .highImpedance: 3
        }
    }

    private static func asserted(_ pins: (Pin, Pin)) -> LogicState {
        // Net.receiveDC applies the existing SN74LS input thresholds.
        let (a, b) = (pins.0.state, pins.1.state)
        if a == .low || b == .low { return .low }
        return a == .high && b == .high ? .high : .undefined
    }
}
