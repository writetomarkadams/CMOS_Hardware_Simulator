import AppKit
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ScopeCaptureExportTests {
    private let source = ScopeSignalIdentity(probe: .pin(.init(partID: 5, pinNumber: 6)),
                                             endpoint: "CD40106 U5 · Output (6)", netLabels: ["POR"])
    private let voltage = ScopeSignalIdentity(probe: .wire(8), endpoint: "Wire 8 · Timing capacitor",
                                              netLabels: ["POR_RC"])
    private let date = Date(timeIntervalSince1970: 1_797_000_000)

    @Test func heldFrameKeepsOriginalTriggerAndProbeMetadataAfterRearmAndSettingsChanges() throws {
        let scope = Oscilloscope()
        scope.setSpan(4)
        scope.setAcquisitionMode(.single)
        scope.capture(at: 0, identities: [0: source, 1: voltage]) {
            $0 == 0 ? .logic(.low) : $0 == 1 ? .voltage(0.5) : nil
        }
        scope.capture(at: 1, identities: [0: source, 1: voltage]) {
            $0 == 0 ? .logic(.high) : $0 == 1 ? .voltage(2.1) : nil
        }
        scope.capture(at: 4, identities: [0: source, 1: voltage]) {
            $0 == 0 ? .logic(.high) : $0 == 1 ? .voltage(4.1) : nil
        }
        var zoom = ScopeNavigation()
        zoom.zoom(by: 2, at: 0.5, in: scope.window)
        zoom.pan(by: 0.25, in: scope.window)
        var cursors = ScopeTimeCursors(isVisible: true)
        let visible = zoom.visible(in: scope.window)
        let axis = ScopeTimeAxis(window: visible, width: 100)
        cursors.move(.a, to: 2, on: axis)
        cursors.move(.b, to: 3, on: axis)

        scope.setTriggerChannel(1)
        scope.setTriggerEdge(.falling)
        scope.setTriggerVoltage(1.1)
        scope.rearm()
        let frame = ScopeDisplayFrame(scope: scope, circuitFilename: "Reference.chipsim",
                                      navigation: zoom, cursors: cursors, voltageRange: 5)
        let snapshot = ScopeCaptureExport(frame: frame, date: date)
        #expect(frame.visibleWindow == visible && frame.horizontalZoom == 2)
        #expect(frame.cursors?.interval == 1 && frame.cursors?.reciprocal == 1)
        #expect(frame.trigger?.time == 1)
        #expect(frame.triggerSettings == .init(mode: .single, channel: 0, edge: .rising, voltage: nil))
        #expect(frame.provenance[0] == .identified(source))
        #expect(frame.provenance[1] == .identified(voltage))
        #expect(frame.status.contains("Held capture"))
        let held = scope.displayedCapture
        let revision = scope.revision
        try snapshot.save(to: nil)
        #expect(scope.revision == revision && scope.displayedCapture == held && scope.running)
        scope.reset(channel: 0)
        #expect(scope.displayedCapture == nil)
        #expect(snapshot.frame.provenance[0] == .identified(source))
        #expect(snapshot.frame.traces[0].count == 2)
    }

    @Test func probeRemapInRetainedLiveHistoryIsNeverMislabelled() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        bench.add("Clock", component: clock)
        let terminal = WorkbenchTerminal(partID: try #require(bench.parts.last?.id), pinNumber: 1)
        #expect(bench.placeNetLabel("OLD", at: .terminal(terminal)))
        #expect(bench.assignScopeProbe(.netPin(terminal), to: 0))
        let first = ScopeDisplayFrame(scope: bench.scope, circuitFilename: bench.documentFilename,
                                      navigation: .init(), cursors: .init(), voltageRange: 5)
        guard case .identified(let identity) = first.provenance[0] else {
            Issue.record("Missing approach-time signal identity")
            return
        }
        #expect(identity.netLabels == ["OLD"])
        #expect(identity.endpoint.contains("Clock") && identity.endpoint.contains("(1)"))
        let id = try #require(bench.netLabels.first?.id)
        #expect(bench.renameNetLabel(id, to: "NEW"))
        let second = ScopeDisplayFrame(scope: bench.scope, circuitFilename: bench.documentFilename,
                                       navigation: .init(), cursors: .init(), voltageRange: 5)
        #expect(second.provenance[0] == .mixed)
        #expect(first.provenance[0] == .identified(identity))
        bench.scope.clear()
        bench.refreshScope()
        guard case .identified(let renamed) = bench.scope.displayedProvenance(channel: 0) else {
            Issue.record("Missing identity after explicit clear")
            return
        }
        #expect(renamed.netLabels == ["NEW"])
    }

    @Test func pngAndClipboardDecodeWithSharedChannelsAndLeaveClockRunning() throws {
        var now = 0.0
        let bench = Workbench(timeSource: { now })
        let clock = WorkbenchClock()
        bench.add("Clock", component: clock)
        bench.runClock(clock, hertz: 1)
        let scope = Oscilloscope()
        scope.setSpan(4)
        for (i, logic) in [LogicState.low, .high, .undefined, .highImpedance, .low].enumerated() {
            scope.capture(at: Double(i), identities: [0: source, 1: voltage]) {
                $0 == 0 ? .logic(logic) : $0 == 1 ? .voltage(Double(i)) : nil
            }
        }
        let frame = ScopeDisplayFrame(scope: scope, circuitFilename: String(repeating: "Long circuit name ", count: 14) + ".chipsim",
                                      navigation: .init(), cursors: .init(isVisible: true), voltageRange: 5)
        let snapshot = ScopeCaptureExport(frame: frame, date: date)
        let revision = scope.revision
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        try snapshot.save(to: nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        let url = folder.appendingPathComponent(snapshot.suggestedFilename)
        try snapshot.save(to: url)
        let png = try Data(contentsOf: url)
        let image = try #require(NSBitmapImageRep(data: png))
        #expect(image.pixelsWide == 2_400 && image.pixelsHigh > 800)
        print("WB.5 export fixture dimensions: \(image.pixelsWide) × \(image.pixelsHigh) pixels")

        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        try snapshot.copy(to: board)
        let copied = try #require(board.data(forType: .png))
        let clipboardImage = try #require(NSImage(pasteboard: board))
        #expect(copied == png)
        #expect(Int(clipboardImage.size.width) == image.pixelsWide)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
        #expect(frame.traces[0].map(\.value) == [.logic(.low), .logic(.high), .logic(.undefined), .logic(.highImpedance), .logic(.low)])
        #expect(frame.traces[1].map(\.value) == (0...4).map { .voltage(Double($0)) })

        var yellow = 0
        var cyan = 0
        for y in stride(from: 0, to: image.pixelsHigh, by: 2) {
            for x in stride(from: 400, to: 2_300, by: 2) {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                if color.redComponent > 0.66 && color.greenComponent > 0.65 && color.blueComponent < 0.5 { yellow += 1 }
                if color.redComponent < 0.5 && color.greenComponent > 0.60 && color.blueComponent > 0.65 { cyan += 1 }
            }
        }
        #expect(yellow > 20 && cyan > 20)
        #expect(scope.revision == revision && scope.running && bench.hasRunningClocks)
        now = 0.51
        bench.serviceClocks()
        #expect(clock.pins[1]?.driveState == .high)
    }

    @Test func analogueTriggerRetainsThresholdAndSlope() {
        let scope = Oscilloscope()
        scope.setTriggerEdge(.falling)
        scope.setTriggerVoltage(2)
        scope.capture(at: 0, identities: [0: voltage]) { $0 == 0 ? .voltage(3) : nil }
        scope.capture(at: 0.04, identities: [0: voltage]) { $0 == 0 ? .voltage(1) : nil }
        let frame = ScopeDisplayFrame(scope: scope, circuitFilename: "Untitled", navigation: .init(),
                                      cursors: .init(), voltageRange: 5)
        #expect(frame.trigger?.time == 0.02)
        #expect(frame.triggerSettings == .init(mode: .auto, channel: 0, edge: .falling, voltage: 2))
        #expect(frame.cursors == nil)
    }
}
