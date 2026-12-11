import AppKit
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct ApplicationAppearanceTests {
    @Test func defaultsToSystemAndRestoresStoredChoices() throws {
        let suite = "ChipSim.appearance.test." + UUID().uuidString
        let settings = try #require(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        #expect(ApplicationAppearance.stored(in: settings) == .system)
        for mode in ApplicationAppearance.allCases {
            settings.set(mode.rawValue, forKey: ApplicationAppearance.preferenceKey)
            let reopened = try #require(UserDefaults(suiteName: suite))
            #expect(ApplicationAppearance.stored(in: reopened) == mode)
        }
        settings.set("Unknown", forKey: ApplicationAppearance.preferenceKey)
        #expect(ApplicationAppearance.stored(in: settings) == .system)
    }

    @Test func applicationOverrideReachesExistingAndNewWindows() {
        let app = NSApplication.shared
        let original = app.appearance
        defer { app.appearance = original }
        func window() -> NSWindow {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            return window
        }
        func effective(_ window: NSWindow) -> NSAppearance.Name? {
            window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        }

        ApplicationAppearance.system.apply(to: app)
        let existing = window()
        defer { existing.close() }
        let system = effective(existing)
        ApplicationAppearance.dark.apply(to: app)
        let openedInDark = window()
        defer { openedInDark.close() }
        #expect(app.appearance?.name == .darkAqua)
        #expect(effective(existing) == .darkAqua && effective(openedInDark) == .darkAqua)
        ApplicationAppearance.light.apply(to: app)
        let openedInLight = window()
        defer { openedInLight.close() }
        #expect(app.appearance?.name == .aqua)
        #expect(effective(existing) == .aqua && effective(openedInDark) == .aqua && effective(openedInLight) == .aqua)
        ApplicationAppearance.system.apply(to: app)
        #expect(app.appearance == nil)
        #expect(effective(existing) == system && effective(openedInDark) == system && effective(openedInLight) == system)
    }

    @Test func appearanceChangesPreserveCircuitAndRunningClock() throws {
        let app = NSApplication.shared
        let original = app.appearance
        defer { app.appearance = original }

        let bench = Workbench(timeSource: { 0 })
        bench.addOscillator()
        let out = WorkbenchTerminal(partID: 1, pinNumber: 5)
        let enable = WorkbenchTerminal(partID: 1, pinNumber: 1)
        // Put the probe on a real net and leave a wire gesture active on EN.
        bench.add("Logic LED", component: WorkbenchLED())
        bench.select(out)
        bench.select(WorkbenchTerminal(partID: 2, pinNumber: 1))
        #expect(bench.placeScopeProbe(.pin(out)))
        let archive = try WorkbenchArchive(bench: bench)
        try bench.open(archive)
        let clock = try #require(bench.parts[0].component as? CXO_DIP8)
        let net = try #require(bench.circuitNet(at: out))
        bench.select(enable)
        bench.serviceSimulation(until: 0.60)
        #expect(bench.readings[out] == .high)
        #expect(bench.hasRunningClocks)
        let state = try WorkbenchArchive(bench: bench).encoded()
        let revision = bench.circuitRevision
        let undo = bench.canUndo
        let redo = bench.canRedo
        let wireStart = bench.wireStart
        let history = bench.scope.samples(channel: 0, in: 0...1)
        let capture = bench.scope.completedCapture
        #expect(!history.isEmpty)

        for mode in [ApplicationAppearance.dark, .light, .system] {
            mode.apply(to: app)
            #expect(bench.hasRunningClocks)
            #expect(bench.readings[out] == .high)
            #expect(bench.clockFrequency(for: 1, source: clock) == .init(value: 1, unit: .hertz))
            #expect(!bench.isDirty && bench.circuitRevision == revision)
            #expect(bench.canUndo == undo && bench.canRedo == redo)
            #expect(bench.wireStart == wireStart)
            #expect(bench.circuitNet(at: out) === net)
            #expect(try WorkbenchArchive(bench: bench).encoded() == state)
            #expect(bench.scope.samples(channel: 0, in: 0...1) == history)
            #expect(bench.scope.completedCapture == capture)
        }

        bench.serviceSimulation(until: 1.01)
        #expect(bench.readings[out] == .low)
        bench.serviceSimulation(until: 1.51)
        #expect(bench.readings[out] == .high)
    }
}
