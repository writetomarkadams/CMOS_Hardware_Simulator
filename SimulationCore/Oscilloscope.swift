import Foundation
import Observation

enum ScopeProbe: Codable, Hashable {
    case pin(WorkbenchTerminal)
    case netPin(WorkbenchTerminal)
    case wire(Int)
    case wirePoint(id: Int, fraction: Double)

    var terminal: WorkbenchTerminal? {
        switch self {
        case .pin(let terminal), .netPin(let terminal): terminal
        case .wire, .wirePoint: nil
        }
    }

    var wireID: Int? {
        switch self {
        case .wire(let id), .wirePoint(let id, _): id
        case .pin, .netPin: nil
        }
    }
}

enum ScopeValue: Equatable {
    case logic(LogicState)
    case voltage(Double)
}

struct ScopeSample: Equatable {
    let time: Double
    let value: ScopeValue
}

struct ScopeHistory {
    private let capacity: Int
    private var samples: [ScopeSample] = []
    private var head = 0
    private var lastEviction: Double?

    init(capacity: Int = 8192) {
        precondition(capacity > 0)
        self.capacity = capacity
    }

    private func sample(at index: Int) -> ScopeSample {
        samples[(head + index) % samples.count]
    }

    var first: ScopeSample? { samples.isEmpty ? nil : sample(at: 0) }

    func lostHistory(before time: Double) -> Bool {
        guard let lastEviction, let first else { return false }
        return lastEviction >= time || first.time > time
    }

    var last: ScopeSample? { samples.isEmpty ? nil : sample(at: samples.count - 1) }

    mutating func append(_ sample: ScopeSample) {
        if let last {
            guard sample.time >= last.time else { return }
            if case .logic = sample.value, sample.value == last.value { return }
            if sample == last { return }
        }
        if samples.count < capacity {
            samples.append(sample)
        } else {
            lastEviction = samples[head].time
            samples[head] = sample
            head = (head + 1) % capacity
        }
    }

    func visible(in window: ClosedRange<Double>) -> [ScopeSample] {
        func partition(after time: Double) -> Int {
            var low = 0
            var high = samples.count
            while low < high {
                let mid = (low + high) / 2
                if sample(at: mid).time <= time { low = mid + 1 } else { high = mid }
            }
            return low
        }
        let start = max(0, partition(after: window.lowerBound.nextDown) - 1)
        // One point past the right edge allows interpolation of sampled voltages.
        let end = min(samples.count, partition(after: window.upperBound) + 1)
        return (start..<end).map { sample(at: $0) }
    }
}

@Observable
final class Oscilloscope {
    enum TriggerEdge: String, CaseIterable { case rising = "Rising", falling = "Falling" }
    enum AcquisitionMode: String, CaseIterable { case auto = "Auto", normal = "Normal", single = "Single" }
    enum TriggerStatus: String { case armed = "Armed", triggered = "Triggered", stopped = "Stopped" }

    struct Trigger: Equatable {
        let time: Double
        let window: ClosedRange<Double>
    }

    struct TriggeredCapture: Equatable {
        let trigger: Trigger
        let traces: [[ScopeSample]]
        let missingPreTriggerChannels: Set<Int>
        let capacityLimitedChannels: Set<Int>
    }

    static let channelCount = 4
    static let preTriggerFraction = 0.25

    private(set) var triggerChannel = 0
    private(set) var triggerEdge = TriggerEdge.rising
    private(set) var triggerVoltage = 2.5
    private(set) var acquisitionMode = AcquisitionMode.auto
    private(set) var completedCapture: TriggeredCapture?
    private var pendingTrigger: Trigger?
    private var autoShowingLive = false
    @ObservationIgnored private var previousTriggerSample: ScopeSample?
    private(set) var running = true
    private(set) var span = 0.1
    private(set) var revision = 0
    private(set) var pulseSeenChannels: Set<Int> = []
    @ObservationIgnored private var pulseLevels: [Int: LogicState] = [:]
    @ObservationIgnored private(set) var time = 0.0
    @ObservationIgnored private let historyCapacity: Int
    @ObservationIgnored private var histories: [ScopeHistory]

    init(historyCapacity: Int = 8192) {
        self.historyCapacity = historyCapacity
        histories = Array(repeating: ScopeHistory(capacity: historyCapacity), count: Self.channelCount)
    }

    var triggerStatus: TriggerStatus {
        if !running { return .stopped }
        return pendingTrigger == nil ? .armed : .triggered
    }

    var displayedCapture: TriggeredCapture? {
        guard pendingTrigger == nil, acquisitionMode != .auto || !autoShowingLive else { return nil }
        return completedCapture
    }

    var displayedTrigger: Trigger? { pendingTrigger ?? displayedCapture?.trigger }

    func setTriggerChannel(_ channel: Int) {
        guard histories.indices.contains(channel), channel != triggerChannel else { return }
        triggerChannel = channel
        resetTriggerConfiguration()
    }

    func setTriggerEdge(_ edge: TriggerEdge) {
        guard edge != triggerEdge else { return }
        triggerEdge = edge
        resetTriggerConfiguration()
    }

    func setTriggerVoltage(_ voltage: Double) {
        guard voltage.isFinite, voltage != triggerVoltage else { return }
        triggerVoltage = voltage
        resetTriggerConfiguration()
    }

    func setAcquisitionMode(_ mode: AcquisitionMode) {
        guard acquisitionMode != mode else { return }
        acquisitionMode = mode
        resetTriggerConfiguration()
    }

    private func resetTriggerConfiguration() {
        pendingTrigger = nil
        previousTriggerSample = nil
        revision &+= 1
    }

    func rearm() {
        clearHistory(discardCapture: false)
        running = true
    }

    func setSpan(_ seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        span = seconds
    }

    func setRunning(_ enabled: Bool) {
        if enabled { clearHistory() }
        running = enabled
    }

    func clear() {
        pulseSeenChannels.removeAll()
        clearHistory()
    }

    private func clearHistory(discardCapture: Bool = true) {
        histories = Array(repeating: ScopeHistory(capacity: historyCapacity), count: Self.channelCount)
        if discardCapture { completedCapture = nil }
        resetTriggerConfiguration()
    }

    func reset(channel: Int) {
        pulseSeenChannels.remove(channel)
        pulseLevels.removeValue(forKey: channel)
        histories[channel] = ScopeHistory(capacity: historyCapacity)
        // A different probe can change the identity of any lane in a pending capture.
        resetTriggerConfiguration()
        completedCapture = nil
    }

    func primePulse(channel: Int, level: LogicState) {
        pulseLevels[channel] = level
    }

    func observePulse(channel: Int, level: LogicState) {
        let previous = pulseLevels.updateValue(level, forKey: channel)
        if running, previous == .low, level == .high, !pulseSeenChannels.contains(channel) {
            pulseSeenChannels.insert(channel)
        }
    }

    func capture(at timestamp: Double, value: (Int) -> ScopeValue?) {
        guard running, timestamp.isFinite, timestamp >= time else { return }
        var currentTriggerSample: ScopeSample?
        for channel in histories.indices {
            guard let reading = value(channel) else { continue }
            if case .voltage(let volts) = reading, !volts.isFinite { continue }
            let sample = ScopeSample(time: timestamp, value: reading)
            histories[channel].append(sample)
            if channel == triggerChannel { currentTriggerSample = sample }
        }
        time = timestamp
        if acquisitionMode == .auto, !autoShowingLive, let held = completedCapture?.trigger.window,
           timestamp - held.upperBound >= held.upperBound - held.lowerBound {
            autoShowingLive = true
        }
        if pendingTrigger == nil, let previousTriggerSample, let currentTriggerSample,
           let crossing = triggerTime(from: previousTriggerSample, to: currentTriggerSample) {
            let start = crossing - span * Self.preTriggerFraction
            let end = crossing + span * (1 - Self.preTriggerFraction)
            if start.isFinite, end.isFinite {
                pendingTrigger = Trigger(time: crossing, window: start...end)
                revision &+= 1
            }
        }
        previousTriggerSample = currentTriggerSample
        if let pendingTrigger, timestamp >= pendingTrigger.window.upperBound { complete(pendingTrigger) }
    }

    private func triggerTime(from previous: ScopeSample, to sample: ScopeSample) -> Double? {
        switch (previous.value, sample.value) {
        case (.logic(.low), .logic(.high)) where triggerEdge == .rising,
             (.logic(.high), .logic(.low)) where triggerEdge == .falling:
            return sample.time
        case (.voltage(let before), .voltage(let after)):
            let crosses = triggerEdge == .rising ? before < triggerVoltage && after >= triggerVoltage
                                                : before > triggerVoltage && after <= triggerVoltage
            guard crosses else { return nil }
            let fraction = (triggerVoltage - before) / (after - before)
            return previous.time + fraction * (sample.time - previous.time)
        default:
            return nil
        }
    }

    private func complete(_ trigger: Trigger) {
        let start = trigger.window.lowerBound
        let missing = histories.indices.filter { index in
            guard let first = histories[index].first else { return false }
            return first.time > start
        }
        let limited = histories.indices.filter { histories[$0].lostHistory(before: start) }
        completedCapture = TriggeredCapture(trigger: trigger, traces: histories.map { $0.visible(in: trigger.window) },
                                            missingPreTriggerChannels: Set(missing),
                                            capacityLimitedChannels: Set(limited))
        pendingTrigger = nil
        autoShowingLive = false
        if acquisitionMode == .single { running = false }
        revision &+= 1
    }

    var window: ClosedRange<Double> { displayedTrigger?.window ?? (time - span)...time }

    var displayedThrough: Double { min(time, window.upperBound) }

    func samples(channel: Int, in window: ClosedRange<Double>) -> [ScopeSample] {
        histories[channel].visible(in: window)
    }

    func displayedSamples(channel: Int) -> [ScopeSample] {
        if let displayedCapture { return displayedCapture.traces[channel] }
        guard pendingTrigger != nil || acquisitionMode == .auto else { return [] }
        return samples(channel: channel, in: window)
    }
}
