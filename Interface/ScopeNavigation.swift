import AppKit
import SwiftUI

struct ScopeNavigation {
    private(set) var viewport: ClosedRange<Double>?

    func visible(in capture: ClosedRange<Double>) -> ClosedRange<Double> {
        guard let viewport else { return capture }
        if capture.contains(viewport.lowerBound), capture.contains(viewport.upperBound) { return viewport }
        return clamped(start: viewport.lowerBound, duration: viewport.upperBound - viewport.lowerBound, to: capture)
    }

    mutating func fit() { viewport = nil }

    mutating func zoom(by factor: Double, at fraction: Double, in capture: ClosedRange<Double>) {
        guard factor.isFinite, factor > 0, fraction.isFinite else { return }
        let current = visible(in: capture)
        let duration = current.upperBound - current.lowerBound
        let fullDuration = capture.upperBound - capture.lowerBound
        let resolution = max(1e-9, max(abs(capture.lowerBound), abs(capture.upperBound)).ulp * 4)
        let newDuration = min(fullDuration, max(min(fullDuration, resolution), duration / factor))
        guard newDuration != duration else { return }
        if newDuration == fullDuration { fit(); return }
        let anchor = min(1, max(0, fraction))
        viewport = clamped(start: current.lowerBound + (duration - newDuration) * anchor,
                           duration: newDuration, to: capture)
    }

    mutating func pan(by fraction: Double, in capture: ClosedRange<Double>) {
        guard fraction.isFinite else { return }
        let current = visible(in: capture)
        guard current != capture else { return }
        let duration = current.upperBound - current.lowerBound
        viewport = clamped(start: current.lowerBound + duration * fraction, duration: duration, to: capture)
    }

    mutating func revealTrigger(_ time: Double, in capture: ClosedRange<Double>) {
        guard capture.contains(time) else { return }
        let current = visible(in: capture)
        guard current != capture else { return }
        let duration = current.upperBound - current.lowerBound
        viewport = clamped(start: time - duration * Oscilloscope.preTriggerFraction, duration: duration, to: capture)
    }

    mutating func zoomBetween(_ a: Double, _ b: Double, in capture: ClosedRange<Double>) {
        guard capture.contains(a), capture.contains(b), a != b else { return }
        viewport = min(a, b)...max(a, b)
    }

    private func clamped(start: Double, duration: Double, to capture: ClosedRange<Double>) -> ClosedRange<Double> {
        guard duration < capture.upperBound - capture.lowerBound else { return capture }
        if start <= capture.lowerBound {
            return capture.lowerBound...min(capture.upperBound, capture.lowerBound + duration)
        }
        if start >= capture.upperBound - duration {
            return max(capture.lowerBound, capture.upperBound - duration)...capture.upperBound
        }
        return start...min(capture.upperBound, start + duration)
    }
}

struct ScopePlotInput: NSViewRepresentable {
    let zoom: (Double, CGFloat) -> Void
    let pan: (CGFloat) -> Void

    func makeNSView(context: Context) -> InputView { InputView() }

    func updateNSView(_ view: InputView, context: Context) {
        view.zoom = zoom
        view.pan = pan
    }

    static func dismantleNSView(_ view: InputView, coordinator: ()) { view.stopMonitoring() }

    final class InputView: NSView {
        var zoom: ((Double, CGFloat) -> Void)?
        var pan: ((CGFloat) -> Void)?
        private var monitor: Any?
        private var pinchX: CGFloat?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            pinchX = nil
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let window, event.window === window, window.attachedSheet == nil else { return event }
            let point = convert(event.locationInWindow, from: nil)
            if event.type == .magnify, pinchX != nil || bounds.contains(point) {
                if event.phase == .ended || event.phase == .cancelled {
                    pinchX = nil
                } else {
                    if event.phase == .began || pinchX == nil { pinchX = point.x }
                    zoom?(1 + event.magnification, pinchX ?? point.x)
                    if event.phase.isEmpty { pinchX = nil }
                }
                return nil
            }
            guard event.type == .scrollWheel, bounds.contains(point) else { return event }
            let x = event.scrollingDeltaX
            let y = event.scrollingDeltaY
            if abs(x) > abs(y) || event.modifierFlags.contains(.shift) {
                let delta = abs(x) > abs(y) ? x : y
                pan?(delta * (event.hasPreciseScrollingDeltas ? 1 : 12))
            } else if event.momentumPhase.isEmpty {
                let steps = Double(y) / (event.hasPreciseScrollingDeltas ? 90 : 8)
                zoom?(exp(min(1, max(-1, steps))), point.x)
            }
            return nil
        }
    }
}

struct ScopeTraceSegment {
    let start: ScopeSample
    let end: ScopeSample
    let digitalEdge: ScopeValue?

    static func clip(_ sample: ScopeSample, next: ScopeSample?, through: Double,
                     window: ClosedRange<Double>, holdAnalogue: Bool) -> Self? {
        var end = next?.time ?? through
        if case .voltage(let before) = sample.value {
            if let next, case .voltage(let after) = next.value {
                let left = max(window.lowerBound, sample.time)
                let right = min(window.upperBound, end)
                guard left <= right else { return nil }
                if end == sample.time {
                    return Self(start: sample, end: next, digitalEdge: nil)
                }
                func value(at time: Double) -> ScopeValue {
                    .voltage(before + (after - before) * ((time - sample.time) / (end - sample.time)))
                }
                return Self(start: ScopeSample(time: left, value: value(at: left)),
                            end: ScopeSample(time: right, value: value(at: right)), digitalEdge: nil)
            }
            if !holdAnalogue { end = sample.time }
        }

        let left = max(window.lowerBound, sample.time)
        let right = min(window.upperBound, end)
        guard left <= right else { return nil }
        let edge: ScopeValue?
        if let next, window.contains(next.time),
           case .logic(let before) = sample.value, before == .low || before == .high,
           case .logic(let after) = next.value, after == .low || after == .high {
            edge = next.value
        } else {
            edge = nil
        }
        return Self(start: ScopeSample(time: left, value: sample.value),
                    end: ScopeSample(time: right, value: sample.value), digitalEdge: edge)
    }
}
