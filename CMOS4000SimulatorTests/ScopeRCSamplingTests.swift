import Foundation
import Testing
@testable import CMOS4000Simulator

struct ScopeRCSamplingTests {
    @Test(arguments: [true, false])
    func recordsExponentialObservationsWithoutChangingTriggerOrDigitalHistory(charging: Bool) {
        let initial = charging ? 0.0 : 5.0
        let target = charging ? 5.0 : 0.0
        let trajectory = GroundedRCSystem.Trajectory(initial: initial, target: target, timeConstant: 0.01)
        let scope = Oscilloscope()
        scope.setAcquisitionMode(.single)
        scope.setTriggerEdge(charging ? .rising : .falling)
        scope.capture(at: 0) { channel in
            channel == 0 ? .voltage(initial) : channel == 1 ? .logic(.high) : nil
        }
        let end = 0.016
        let settled = trajectory.voltage(after: end)
        scope.recordRCInterval(channel: 0, from: 0, to: end, trajectory: trajectory,
                               settledValue: .voltage(settled), identity: nil)
        #expect(scope.triggerStatus == .armed)
        #expect(scope.time == 0)
        scope.capture(at: end) { channel in
            channel == 0 ? .voltage(settled) : channel == 1 ? .logic(.low) : nil
        }
        let samples = scope.samples(channel: 0, in: 0...end)
        #expect(samples.count > 32)
        for sample in samples {
            let expected = target + (initial - target) * exp(-sample.time / 0.01)
            #expect(sample.value == .voltage(expected))
        }
        #expect(scope.displayedTrigger?.time == end * ((2.5 - initial) / (settled - initial)))
        #expect(scope.samples(channel: 1, in: 0...end) == [
            .init(time: 0, value: .logic(.high)), .init(time: end, value: .logic(.low))
        ])
    }

    @Test func keepsLeftLimitBeforeUnknownAndBoundsWorkAndHistory() {
        let scope = Oscilloscope(historyCapacity: 64)
        let trajectory = GroundedRCSystem.Trajectory(initial: 0, target: 5, timeConstant: 0.001)
        scope.capture(at: 0) { $0 == 0 ? .voltage(0) : nil }
        scope.recordRCInterval(channel: 0, from: 0, to: 100, trajectory: trajectory,
                               settledValue: .logic(.undefined), identity: nil)
        scope.capture(at: 100) { $0 == 0 ? .logic(.undefined) : nil }
        let samples = scope.samples(channel: 0, in: 0...100)
        #expect(samples.count == 64)
        #expect(Array(samples.suffix(2)) == [
            .init(time: 100, value: .voltage(5)), .init(time: 100, value: .logic(.undefined))
        ])
        scope.capture(at: 101) { $0 == 0 ? .logic(.highImpedance) : nil }
        #expect(scope.samples(channel: 0, in: 100...101).last?.value == .logic(.highImpedance))
    }
}
