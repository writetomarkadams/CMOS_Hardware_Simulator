import AppKit
import SwiftUI
import Testing
@testable import CMOS4000Simulator

struct ScopeTriggerTests {
    @Test("Definite digital edges select the source and establish a 25/75 capture on all four channels",
          arguments: [Oscilloscope.TriggerEdge.rising, .falling])
    func digital(edge: Oscilloscope.TriggerEdge) throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.setTriggerChannel(2)
        scope.setTriggerEdge(edge)
        scope.setAcquisitionMode(.normal)
        let before: LogicState = edge == .rising ? .low : .high
        let after: LogicState = edge == .rising ? .high : .low

        func take(_ time: Double, _ triggerLevel: LogicState) {
            scope.capture(at: time) { channel in
                channel == 2 ? .logic(triggerLevel) : .voltage(time * Double(channel + 1))
            }
        }
        take(0, before)
        take(1, before)
        #expect(scope.triggerStatus == .armed)
        #expect(scope.displayedSamples(channel: 0).isEmpty)
        take(2, after)
        #expect(scope.triggerStatus == .triggered)
        #expect(scope.displayedTrigger?.time == 2)
        #expect(scope.window == 1...5)
        #expect(scope.displayedThrough == 2)
        for time in 3...5 { take(Double(time), after) }
        let capture = try #require(scope.completedCapture)
        #expect(capture.trigger.window == 1...5)
        #expect(capture.missingPreTriggerChannels.isEmpty)
        #expect(capture.capacityLimitedChannels.isEmpty)
        #expect(scope.triggerStatus == .armed)
        #expect(scope.displayedThrough == 5)
        #expect(capture.traces[2] == [.init(time: 0, value: .logic(before)), .init(time: 2, value: .logic(after))])
        for channel in [0, 1, 3] {
            #expect(capture.traces[channel].map(\.time) == [0, 1, 2, 3, 4, 5])
            #expect(capture.traces[channel].last?.value == .voltage(5 * Double(channel + 1)))
        }
        take(100, after)
        #expect(scope.completedCapture == capture)
        #expect(scope.displayedSamples(channel: 1) == capture.traces[1])
    }

    @Test("Analogue trigger time is interpolated between recorded samples in either direction",
          arguments: [Oscilloscope.TriggerEdge.rising, .falling])
    func analogue(edge: Oscilloscope.TriggerEdge) throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.setTriggerVoltage(3)
        scope.setTriggerEdge(edge)
        scope.setAcquisitionMode(.single)
        let before = edge == .rising ? 1.0 : 5.0
        let after = edge == .rising ? 5.0 : 1.0
        scope.capture(at: 1) { $0 == 0 ? .voltage(before) : nil }
        scope.capture(at: 3) { $0 == 0 ? .voltage(after) : nil }
        #expect(scope.displayedTrigger?.time == 2)
        #expect(scope.window == 1...5)
        #expect(scope.completedCapture == nil)
        scope.capture(at: 5) { $0 == 0 ? .voltage(after) : nil }
        let capture = try #require(scope.completedCapture)
        #expect(capture.traces[0].map(\.time) == [1, 3, 5])
        #expect(capture.traces[0].map(\.value) == [.voltage(before), .voltage(after), .voltage(after)])
        let otherChannelsEmpty = capture.traces.dropFirst().allSatisfy { $0.isEmpty }
        #expect(otherChannelsEmpty)
        #expect(scope.triggerStatus == .stopped)
        #expect(!scope.running)
    }

    @Test("X, Z, missing samples and signal type changes break trigger continuity",
          arguments: [Oscilloscope.TriggerEdge.rising, .falling])
    func noFalseTrigger(edge: Oscilloscope.TriggerEdge) {
        let scope = Oscilloscope()
        scope.setTriggerEdge(edge)
        let before: ScopeValue = .logic(edge == .rising ? .low : .high)
        let after: ScopeValue = .logic(edge == .rising ? .high : .low)
        let values: [ScopeValue?] = [before, .logic(.undefined), after, before, .logic(.highImpedance),
                                     after, before, nil, after, before, .voltage(5), after]
        for (index, value) in values.enumerated() {
            scope.capture(at: Double(index)) { $0 == 0 ? value : nil }
            #expect(scope.displayedTrigger == nil)
            #expect(scope.completedCapture == nil)
        }
        scope.capture(at: 20) { $0 == 0 ? before : nil }
        scope.capture(at: 21) { $0 == 0 ? after : nil }
        #expect(scope.displayedTrigger?.time == 21)
    }

    @Test("Single rearm retains the old record until the next shot completes")
    func rearm() throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.setAcquisitionMode(.single)
        func sample(_ time: Double, _ reading: ScopeValue) {
            scope.capture(at: time) { $0 == 0 ? reading : nil }
        }

        sample(0, .logic(.low))
        sample(1, .logic(.high))
        sample(4, .logic(.high))
        let first = try #require(scope.completedCapture)
        sample(5, .logic(.low))
        #expect(scope.time == 4)
        scope.rearm()
        #expect(scope.triggerStatus == .armed)
        #expect(scope.displayedCapture == first)
        sample(6, .logic(.high))
        #expect(scope.displayedCapture == first)
        sample(7, .logic(.low))
        sample(8, .logic(.high))
        #expect(scope.displayedTrigger?.time == 8)
        #expect(scope.completedCapture == first)
        sample(11, .logic(.high))
        #expect(scope.completedCapture?.trigger.time == 8)
        #expect(scope.triggerStatus == .stopped)
        scope.clear()
        #expect(scope.completedCapture == nil)
        #expect(scope.displayedSamples(channel: 0).isEmpty)
    }

    @Test("Normal automatically rearms while retaining each completed capture")
    func repeatedNormal() throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.setAcquisitionMode(.normal)
        for (time, level) in [(0.0, LogicState.low), (1, .high), (2, .low), (3, .high), (4, .high)] {
            scope.capture(at: time) { $0 == 0 ? .logic(level) : nil }
        }
        let first = try #require(scope.completedCapture)
        #expect(first.trigger.time == 1)
        scope.capture(at: 5) { _ in .logic(.low) }
        scope.capture(at: 6) { _ in .logic(.high) }
        #expect(scope.triggerStatus == .triggered)
        #expect(scope.completedCapture == first)
        scope.capture(at: 9) { _ in .logic(.high) }
        #expect(scope.completedCapture?.trigger.time == 6)
        #expect(scope.triggerStatus == .armed)
    }

    @Test("Auto holds a completed shot and falls back to the live window after silence")
    func autoFallback() throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.capture(at: 0) { _ in .logic(.low) }
        #expect(scope.window == -4...0)
        scope.capture(at: 1) { _ in .logic(.high) }
        scope.capture(at: 4) { _ in .logic(.high) }
        let captured = try #require(scope.completedCapture)
        #expect(scope.window == 0...4)
        scope.capture(at: 9) { _ in .logic(.high) }
        #expect(scope.window == 5...9)
        #expect(scope.displayedTrigger == nil)
        #expect(scope.completedCapture == captured)
    }

    @Test("Freeze preserves the in-progress capture window and stops collection")
    func freezePending() {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.capture(at: 0) { _ in .logic(.low) }
        scope.capture(at: 1) { _ in .logic(.high) }
        let before = scope.displayedSamples(channel: 0)
        scope.setRunning(false)
        scope.capture(at: 10) { _ in .logic(.low) }
        #expect(scope.window == 0...4)
        #expect(scope.displayedThrough == 1)
        #expect(scope.displayedSamples(channel: 0) == before)
        #expect(scope.triggerStatus == .stopped)
    }

    @Test("An acquisition reports missing history and buffer wrap per channel without padding")
    func boundedCapture() throws {
        let scope = Oscilloscope(historyCapacity: 4)
        scope.setSpan(8)
        scope.setAcquisitionMode(.normal)
        for time in 4...11 {
            scope.capture(at: Double(time)) { channel in
                switch channel {
                case 0: .logic(time == 4 ? .low : .high)
                case 1: .voltage(Double(time))
                case 2: time >= 8 ? .logic(.high) : nil
                default: nil
                }
            }
        }
        let capture = try #require(scope.completedCapture)
        #expect(capture.trigger.window == 3...11)
        #expect(capture.missingPreTriggerChannels == [0, 1, 2])
        #expect(capture.capacityLimitedChannels == [1])
        #expect(capture.traces[0].map(\.time) == [4, 5])
        #expect(capture.traces[1].map(\.time) == [8, 9, 10, 11])
        #expect(capture.traces[2].map(\.time) == [8])
        #expect(capture.traces[3].isEmpty)
        for time in 12...20 {
            scope.capture(at: Double(time)) { $0 == 1 ? .voltage(Double(time)) : .logic(.high) }
        }
        #expect(scope.completedCapture == capture)
    }

    @Test("Idle acquisition advances the simulation frontier independently of display refresh")
    func idleAcquisition() {
        var now = 0.0
        let bench = Workbench(timeSource: { now })
        bench.add("Input", component: WorkbenchSwitch())
        #expect(bench.assignScopeProbe(.pin(.init(partID: 1, pinNumber: 1)), to: 0))
        now = 5
        bench.refreshScope()
        #expect(bench.scope.time == 0)
        bench.serviceIdleScope()
        #expect(bench.servicedTime == 5)
        #expect(bench.scope.time == 5)
    }

    @Test("A single shot captures one complete encoder detent while subsequent rotation still runs")
    func encoderDetent() throws {
        let bench = Workbench(timeSource: { 0 })
        let encoder = RotaryEncoder()
        bench.add("Encoder", component: encoder)
        bench.add("GND", component: WorkbenchPower(.ground))
        let supply = WorkbenchPower(.fiveVolts)
        bench.add("+5V", component: supply)
        func connect(_ id: Int, _ pin: Int, _ otherID: Int, _ otherPin: Int) {
            bench.select(.init(partID: id, pinNumber: pin))
            bench.select(.init(partID: otherID, pinNumber: otherPin))
        }
        connect(1, RotaryEncoder.Terminal.common.rawValue, 2, 1)
        connect(1, RotaryEncoder.Terminal.switch2.rawValue, 2, 1)
        let terminals: [RotaryEncoder.Terminal] = [.a, .b, .switch1]
        for (channel, terminal) in terminals.enumerated() {
            bench.add("Pull-up", component: Resistor())
            let resistorID = bench.parts.last!.id
            connect(3, 1, resistorID, 1)
            connect(resistorID, 2, 1, terminal.rawValue)
            #expect(bench.assignScopeProbe(.netPin(.init(partID: 1, pinNumber: terminal.rawValue)), to: channel))
        }
        #expect(bench.assignScopeProbe(.pin(.init(partID: 3, pinNumber: 1)), to: 3))
        bench.scope.setSpan(0.024)
        bench.scope.setTriggerEdge(.falling)
        bench.scope.setAcquisitionMode(.single)
        bench.scope.rearm()
        bench.refreshScope()
        bench.serviceSimulation(until: 0.010)
        bench.rotateEncoder(encoder, by: 1)
        bench.serviceSimulation(until: 0.036)

        let capture = try #require(bench.scope.completedCapture)
        #expect(abs(capture.trigger.time - 0.015) < 1e-10)
        #expect(abs(capture.trigger.window.lowerBound - 0.009) < 1e-10)
        #expect(abs(capture.trigger.window.upperBound - 0.033) < 1e-10)
        #expect(capture.missingPreTriggerChannels.isEmpty)
        #expect(capture.traces.allSatisfy { !$0.isEmpty })
        #expect(capture.traces[0].map(\.value) == [.logic(.high), .logic(.low), .logic(.high)])
        #expect(capture.traces[1].map(\.value) == [.logic(.high), .logic(.low), .logic(.high)])
        let transitionTimes = [0, 1].flatMap { capture.traces[$0].dropFirst().map(\.time) }.sorted()
        #expect(transitionTimes.count == 4)
        for (i, time) in transitionTimes.enumerated() {
            #expect(abs(time - (0.015 + 0.005 * Double(i))) < 1e-10)
        }
        #expect(!bench.scope.running)
        #expect(encoder.shaftStep == 4)
        bench.rotateEncoder(encoder, by: 2)
        bench.serviceSimulation(until: 0.09)
        #expect(encoder.shaftStep == 12)
        #expect(bench.scope.completedCapture == capture)
    }

    @Test("The native scope window and its docked view share the held capture")
    @MainActor func dockAndUndock() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.scope.setAcquisitionMode(.single)
        bench.scope.setSpan(4)
        bench.scope.capture(at: 0) { _ in .logic(.low) }
        bench.scope.capture(at: 1) { _ in .logic(.high) }
        bench.scope.capture(at: 4) { _ in .logic(.high) }
        let capture = try #require(bench.scope.completedCapture)
        let controller = WorkbenchScopeWindow()
        controller.navigation.zoom(by: 2, at: 0.25, in: capture.trigger.window)
        let firstViewport = controller.navigation.visible(in: capture.trigger.window)
        defer { controller.dispose() }
        var docked = false
        controller.show(bench: bench) {
            controller.close()
            docked = true
        }
        let host = try #require(NSApp.windows.compactMap { $0.contentView as? NSHostingView<OscilloscopeView> }
            .first { $0.rootView.bench === bench })
        #expect(host.rootView.bench.scope.completedCapture == capture)
        #expect(host.rootView.navigation.visible(in: capture.trigger.window) == firstViewport)
        host.rootView.changePlacement()
        #expect(docked)

        let dockedView = OscilloscopeView(bench: bench, voltageRange: .constant(5),
                                          cursors: .constant(ScopeTimeCursors()),
                                          navigation: Binding(get: { controller.navigation },
                                                              set: { controller.navigation = $0 }),
                                          placementLabel: "Undock",
                                          changePlacement: { controller.show(bench: bench) {} })
        #expect(dockedView.bench.scope.completedCapture == capture)
        #expect(dockedView.navigation.visible(in: capture.trigger.window) == firstViewport)
        var panned = dockedView.navigation
        panned.pan(by: 1, in: capture.trigger.window)
        dockedView.navigation = panned
        dockedView.changePlacement()
        #expect(host.rootView.navigation.visible(in: capture.trigger.window) == panned.visible(in: capture.trigger.window))
        #expect(host.rootView.bench.scope.completedCapture == capture)
    }
}
