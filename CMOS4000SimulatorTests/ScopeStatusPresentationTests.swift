import AppKit
import SwiftUI
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ScopeStatusPresentationTests {
    @Test func repeatedTriggersDoNotChangeAcquisitionBadge() {
        let scope = Oscilloscope()
        scope.setAcquisitionMode(.normal)
        scope.setSpan(4)
        func status() -> ScopeStatusPresentation {
            .init(scope: scope, triggerConnected: true)
        }

        #expect(status().display == .waiting)
        for (start, expectedDisplay) in [(0.0, ScopeStatusPresentation.Display.waiting), (5.0, .held)] {
            scope.capture(at: start) { $0 == 0 ? .logic(.low) : nil }
            #expect(scope.triggerStatus == .armed)
            #expect(status().display == expectedDisplay)
            #expect(status().acquisitionTitle == "Acquiring")

            scope.capture(at: start + 1) { $0 == 0 ? .logic(.high) : nil }
            #expect(scope.triggerStatus == .triggered)
            #expect(status().display == .postTrigger)
            #expect(status().triggerDetail == "Collecting post-trigger samples")
            #expect(status().acquisitionTitle == "Acquiring")

            scope.capture(at: start + 4) { $0 == 0 ? .logic(.high) : nil }
            #expect(scope.triggerStatus == .armed)
            #expect(status().display == .held)
            #expect(status().acquisitionTitle == "Acquiring")
        }
    }

    @Test func heldWarningsAndFrozenStatusReportSeparateFacts() {
        let scope = Oscilloscope(historyCapacity: 1)
        scope.setAcquisitionMode(.single)
        scope.setSpan(4)
        scope.capture(at: 0) { $0 == 0 ? .logic(.low) : nil }
        scope.capture(at: 1) { $0 == 0 ? .logic(.high) : nil }
        scope.capture(at: 4) { $0 == 0 ? .logic(.low) : nil }
        let stopped = ScopeStatusPresentation(scope: scope, triggerConnected: true)
        #expect(stopped.acquisitionTitle == "Stopped")
        #expect(stopped.display == .held)
        #expect(stopped.bufferLimit == [0])
        #expect(stopped.partialPreTrigger == [0])
        let frozen = ScopeDisplayFrame(scope: scope, circuitFilename: "Untitled", navigation: .init(),
                                       cursors: .init(), voltageRange: 5)
        #expect(frozen.status.components(separatedBy: "Stopped").count == 2)
        #expect(frozen.status.contains("Held capture"))
        scope.rearm()
        let armed = ScopeStatusPresentation(scope: scope, triggerConnected: false)
        #expect(armed.acquisitionTitle == "Acquiring")
        #expect(armed.display == .held)
        #expect(armed.triggerDetail == "Trigger source unconnected")
    }

    @Test(arguments: [true, false])
    func heldScopeRendersInBothPlacementLayouts(docked: Bool) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.scope.setAcquisitionMode(.single)
        bench.scope.setSpan(4)
        bench.scope.capture(at: 0) { $0 == 0 ? .logic(.low) : nil }
        bench.scope.capture(at: 1) { $0 == 0 ? .logic(.high) : nil }
        bench.scope.capture(at: 4) { $0 == 0 ? .logic(.high) : nil }
        let content = OscilloscopeView(bench: bench, voltageRange: .constant(5),
                                      cursors: .constant(.init()), navigation: .constant(.init()),
                                      placementLabel: docked ? "Undock" : "Dock in Workbench",
                                      changePlacement: {})
        let height = docked ? 310 : 430
        let renderer = ImageRenderer(content: content.frame(width: 880, height: CGFloat(height)))
        let bitmap = try #require(renderer.cgImage)
        #expect(bitmap.width == 880 && bitmap.height == height)
        #expect(ScopeStatusPresentation(scope: bench.scope, triggerConnected: true).display == .held)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func heldBadgeRendersWithForegroundContrastAndStableSize(scheme: ColorScheme) throws {
        for title in ["Capture held", "Post-trigger"] {
            let renderer = ImageRenderer(content: ScopeStatusBadge(title: title, width: 88)
                .background(scheme == .dark ? Color.black : Color.white)
                .environment(\.colorScheme, scheme))
            renderer.scale = 2
            let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            #expect(image.pixelsWide == 176 && image.pixelsHigh == 42)
            var contrastingPixels = 0
            for y in 10..<32 {
                for x in 12..<164 {
                    guard let rgb = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    if scheme == .dark ? rgb.redComponent > 0.7 : rgb.redComponent < 0.3 {
                        contrastingPixels += 1
                    }
                }
            }
            #expect(contrastingPixels > 40)
        }
    }
}
