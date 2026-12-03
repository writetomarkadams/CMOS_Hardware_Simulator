import Foundation
import Testing
@testable import CMOS4000Simulator

struct ScopeNavigationTests {
    @Test("Zoom preserves the timestamp under the pointer and Fit restores the full axis")
    func pointerZoomAndFit() {
        let capture = 4.0...12.0
        var navigation = ScopeNavigation()
        let fraction = 0.25
        let before = ScopeTimeAxis(window: capture, width: 800)
        let pointer = before.x(at: fraction)
        navigation.zoom(by: 2, at: before.fraction(at: pointer), in: capture)
        #expect(navigation.visible(in: capture) == 5...9)
        let after = ScopeTimeAxis(window: navigation.visible(in: capture), width: 800)
        #expect(after.time(at: after.fraction(at: pointer)) == 6)
        #expect(before.timePerDivision == 0.8)
        #expect(after.timePerDivision == 0.4)
        navigation.zoom(by: 0.5, at: fraction, in: capture)
        #expect(navigation.visible(in: capture) == capture)
        navigation.zoom(by: 4, at: 0.5, in: capture)
        navigation.fit()
        #expect(navigation.visible(in: capture) == capture)
    }

    @Test("Panning clamps both edges and can bring the trigger back into view")
    func panAndTrigger() throws {
        let capture = 0.0...8.0
        let trigger = 2.0
        var navigation = ScopeNavigation()
        navigation.zoom(by: 4, at: 0.5, in: capture)
        navigation.pan(by: -10, in: capture)
        #expect(navigation.visible(in: capture) == 0...2)
        navigation.pan(by: 10, in: capture)
        #expect(navigation.visible(in: capture) == 6...8)
        #expect(ScopeTimeAxis(window: navigation.visible(in: capture), width: 800).visibleX(for: trigger) == nil)

        navigation.revealTrigger(trigger, in: capture)
        let axis = ScopeTimeAxis(window: navigation.visible(in: capture), width: 800)
        let x = try #require(axis.visibleX(for: trigger))
        #expect(axis.fraction(at: x) == 0.25)
        #expect(axis.time(at: axis.fraction(at: x)) == trigger)

        // A rolling record may advance while the viewport is selected.
        #expect(navigation.visible(in: 9...17) == 9...11)
        #expect(navigation.visible(in: 9...10) == 9...10)
    }

    @Test("Zoom Between Cursors uses absolute times, handles reversed and coincident cursors, and preserves Δt")
    func cursorZoom() {
        let capture = 10.0...18.0
        let full = ScopeTimeAxis(window: capture, width: 800)
        var cursors = ScopeTimeCursors(isVisible: true, a: 0.75, b: 0.25)
        cursors.anchor(on: full)
        let original = cursors.measurement(on: full)
        var navigation = ScopeNavigation()
        navigation.zoomBetween(original.a, original.b, in: capture)
        #expect(navigation.visible(in: capture) == 12...16)
        var zoom = ScopeTimeAxis(window: navigation.visible(in: capture), width: 800)
        #expect(zoom.visibleX(for: original.a) == zoom.x(at: 1))
        #expect(zoom.visibleX(for: original.b) == zoom.x(at: 0))

        navigation.pan(by: 1, in: capture)
        zoom = ScopeTimeAxis(window: navigation.visible(in: capture), width: 800)
        let shifted = cursors.measurement(on: zoom)
        #expect(shifted.a == original.a)
        #expect(shifted.b == original.b)
        #expect(shifted.interval == 4)
        #expect(shifted.reciprocal == 0.25)

        cursors.move(.b, to: shifted.a, on: zoom)
        let coincident = cursors.measurement(on: zoom)
        #expect(coincident.interval == 0)
        #expect(coincident.reciprocal == nil)
        let previous = navigation.visible(in: capture)
        navigation.zoomBetween(coincident.a, coincident.b, in: capture)
        navigation.zoomBetween(8, 12, in: capture)
        #expect(navigation.visible(in: capture) == previous)
    }

    @Test("The renderer clips digital steps at recorded edges and analogue lines to adjacent samples")
    func traceClipping() throws {
        let low = ScopeSample(time: 0, value: .logic(.low))
        let high = ScopeSample(time: 4, value: .logic(.high))
        let digital = try #require(ScopeTraceSegment.clip(low, next: high, through: 8,
                                                          window: 2...5, holdAnalogue: false))
        #expect(digital.start == ScopeSample(time: 2, value: .logic(.low)))
        #expect(digital.end == ScopeSample(time: 4, value: .logic(.low)))
        #expect(digital.digitalEdge == .logic(.high))
        let beforeEdge = try #require(ScopeTraceSegment.clip(low, next: high, through: 8,
                                                             window: 1...3, holdAnalogue: false))
        #expect(beforeEdge.digitalEdge == nil)

        let first = ScopeSample(time: 2, value: .voltage(1))
        let second = ScopeSample(time: 6, value: .voltage(5))
        let voltage = try #require(ScopeTraceSegment.clip(first, next: second, through: 8,
                                                          window: 3...4, holdAnalogue: false))
        #expect(voltage.start == ScopeSample(time: 3, value: .voltage(2)))
        #expect(voltage.end == ScopeSample(time: 4, value: .voltage(3)))
        #expect(voltage.digitalEdge == nil)
        #expect(ScopeTraceSegment.clip(second, next: nil, through: 8, window: 7...8, holdAnalogue: false) == nil)
    }

    @Test("Zooming and panning through a completed Single shot preserve the capture while the clock advances")
    func singleCaptureWhileCircuitRuns() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        bench.add("Clock", component: clock)
        #expect(bench.assignScopeProbe(.pin(.init(partID: 1, pinNumber: 1)), to: 0))
        bench.scope.setSpan(0.01)
        bench.scope.setAcquisitionMode(.single)
        bench.scope.rearm()
        bench.refreshScope()
        bench.runClock(clock, hertz: 100)
        bench.serviceSimulation(until: 0.013)
        let captured = try #require(bench.scope.completedCapture)
        #expect(!bench.scope.running)
        let shotWindow = captured.trigger.window
        let span = bench.scope.span
        var nav = ScopeNavigation()
        nav.zoom(by: 5, at: 0.25, in: shotWindow)
        nav.pan(by: 0.5, in: shotWindow)
        nav.zoom(by: 0.5, at: 0.5, in: shotWindow)

        let phase = clock.phase
        bench.serviceSimulation(until: 0.017)
        #expect(clock.phase != phase)
        #expect(bench.servicedTime == 0.017)
        #expect(bench.scope.completedCapture == captured)
        #expect(bench.scope.span == span)
        nav.fit()
        #expect(nav.visible(in: bench.scope.window) == shotWindow)
        #expect(bench.scope.displayedTrigger?.time == captured.trigger.time)
    }
}
