import AppKit
import SwiftUI
import Testing
@testable import CMOS4000Simulator

@MainActor
struct CircuitCheckPresentationTests {
    private func pin(_ part: Int, _ number: Int = 1) -> WorkbenchTerminal {
        .init(partID: part, pinNumber: number)
    }

    private func wire(_ bench: Workbench, _ first: WorkbenchTerminal, _ second: WorkbenchTerminal) {
        bench.select(first)
        bench.select(second)
    }

    private func finding(_ severity: CircuitFinding.Severity, _ target: CircuitFinding.Target,
                         rule: String = "fixture", location: String = "CD40106 U1 · A1 (1)") -> CircuitFinding {
        .init(id: .init(rule: rule, target: target), severity: severity, title: "Example finding",
              location: location, state: .highImpedance, suggestion: "Connect a defined source.")
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func countsOrderingAndSeverityRows(scheme: ColorScheme) throws {
        let warning = finding(.warning, .pin(pin(1)))
        let errorB = finding(.error, .net(pin(2)))
        let errorA = finding(.error, .net(pin(1)))
        let information = finding(.information, .component(3))
        let report = CircuitCheckPresentation([information, errorB, warning, errorA])
        #expect(report.findings == [errorA, errorB, warning, information])
        #expect(report.counts == [.error: 2, .warning: 1, .information: 1])
        #expect(report.emptyMessage == nil)
        #expect(CircuitCheckPresentation().emptyMessage == "No circuit issues detected.")
        #expect(Set(CircuitFinding.Severity.allCases.map(\.icon)).count == 3)

        for diagnostic in report.findings {
            let row = CircuitFindingRow(finding: diagnostic, location: diagnostic.location,
                                        netNames: ["TEST_NET"], state: diagnostic.state, selected: true)
            let renderer = ImageRenderer(content: row.frame(width: 254)
                .environment(\.colorScheme, scheme))
            let image = try #require(renderer.nsImage)
            #expect(image.size.width == 254 && image.size.height > 45)
        }
    }

    @Test(arguments: [ComponentAppearance.schematic, .physicalDIP])
    func targetsAndViewportRespectBothAppearances(appearance: ComponentAppearance) throws {
        let bench = Workbench(timeSource: { 0 })
        bench.setComponentAppearance(appearance)
        bench.add("Schmitt", component: CD40106())
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.placeNewPart(1, at: CGPoint(x: 160, y: 210))
        bench.placeNewPart(2, at: CGPoint(x: 380, y: 420))
        wire(bench, pin(1), pin(2))
        let pins = bench.parts.reduce(into: [WorkbenchTerminal: CGPoint]()) { positions, part in
            let turns = bench.rotations[part.id, default: 0]
            let layout = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
            for number in layout.pins.keys {
                positions[pin(part.id, number)] = layout.location(of: number,
                    at: bench.positions[part.id] ?? .zero, turns: turns, imported: false)
            }
        }
        let bounds = [1: CGRect(x: 145, y: 185, width: 30, height: 50)]
        let connectedWire = try #require(bench.wires.first)
        let cases: [(CircuitFinding.Target, Set<Int>)] = [
            (.component(1), [connectedWire.id]), (.pin(pin(1)), [connectedWire.id]),
            (.wire(connectedWire.id), [connectedWire.id]), (.net(pin(1)), [connectedWire.id]),
            (.pin(pin(1, 3)), [])
        ]
        var viewport = WorkbenchViewport()
        viewport.zoom(to: 2, around: .zero)
        for (target, expectedWires) in cases {
            let point = try #require(target.location(pins: pins, junctions: bench.junctions,
                                                      partBounds: bounds, wires: bench.wires))
            viewport.center(on: point, in: CGSize(width: 400, height: 300))
            #expect(viewport.scale == 2)
            #expect(viewport.screenPoint(at: point) == CGPoint(x: 200, y: 150))
            let issue = finding(.warning, target)
            bench.selectCircuitFinding(issue.id)
            #expect(bench.selectedCircuitFinding == issue.id)
            #expect((bench.diagnosticNetHighlight?.wireIDs ?? []) == expectedWires)
        }
        bench.selectCircuitFinding(finding(.error, .wire(999)).id)
        #expect(bench.selectedCircuitFinding == nil && bench.diagnosticNetHighlight == nil)
    }

    @Test func labelOnlySelectionRefreshAndManualHighlightOwnership() throws {
        let bench = Workbench(timeSource: { 0 })
        bench.add("Schmitt", component: CD40106())
        bench.add("Ground", component: WorkbenchPower(.ground))
        bench.add("Manual A", component: WorkbenchClock())
        bench.add("Manual B", component: WorkbenchLED())
        wire(bench, pin(3), pin(4))
        let manualWire = try #require(bench.wires.first?.id)
        bench.highlightNet(containingWire: manualWire)
        #expect(bench.placeNetLabel("JOIN", at: .terminal(pin(1))))
        #expect(bench.placeNetLabel("JOIN", at: .terminal(pin(1, 3))))
        let first = bench.refreshCircuitFindings()
        let issue = try #require(first.first { $0.id.rule == "undriven-input-net" })
        bench.selectCircuitFinding(issue.id)
        #expect(bench.diagnosticNetNames(for: issue.target) == ["JOIN"])
        #expect(bench.diagnosticNetHighlight?.terminals == [pin(1), pin(1, 3)])
        #expect(bench.diagnosticNetHighlight?.wireIDs == [])
        #expect(bench.netHighlight?.wireIDs == [manualWire])
        bench.selectCircuitFinding(nil)
        #expect(bench.netHighlight?.terminals == [pin(3), pin(4)])

        bench.selectCircuitFinding(issue.id)
        #expect(bench.placeNetLabel("JOIN", at: .terminal(pin(2))))
        let corrected = bench.refreshCircuitFindings()
        #expect(CircuitCheckPresentation(corrected).counts[.warning, default: 0] <
                CircuitCheckPresentation(first).counts[.warning, default: 0])
        #expect(bench.selectedCircuitFinding == nil && bench.diagnosticNetHighlight == nil)
        #expect(bench.netHighlight?.wireIDs == [manualWire])
        let groundLabel = try #require(bench.netLabels.first { $0.terminal == pin(2) })
        bench.removeNetLabel(groundLabel.id)
        #expect(bench.refreshCircuitFindings().contains { $0.id == issue.id })

        bench.selectCircuitFinding(issue.id)
        bench.clearNetHighlight()
        #expect(bench.netHighlight?.terminals == [pin(1), pin(1, 3)])
        bench.highlightNet(containing: pin(1, 3))
        bench.selectCircuitFinding(nil)
        #expect(bench.manualNetHighlight?.terminals == [pin(1), pin(1, 3)])
        bench.removePart(1)
        #expect(bench.netHighlight == nil)
    }

    @Test func existingStructuralFindingCanBeSelectedWithoutChangingWorkbenchOrScope() throws {
        let bench = Workbench(timeSource: { 0 })
        let clock = WorkbenchClock()
        bench.add("Clock", component: clock)
        bench.add("Counter", component: CD4026())
        wire(bench, pin(1), pin(2))
        #expect(bench.assignScopeProbe(.netPin(pin(1)), to: 0))
        bench.runClock(clock, hertz: 1)
        bench.serviceSimulation(until: 0.75)
        let archive = try WorkbenchArchive(bench: bench).encoded()
        let revision = bench.circuitRevision
        let undo = bench.canUndo
        let redo = bench.canRedo
        let frontier = bench.servicedTime
        let readings = bench.readings
        let scope = bench.scope
        let trace = scope.displayedSamples(channel: 0)
        let scopeRevision = scope.revision
        let scopeTime = scope.time
        let capture = scope.completedCapture
        let running = scope.running
        let issue = try #require(bench.refreshCircuitFindings().first { $0.id.rule == "control" })
        bench.selectCircuitFinding(issue.id)
        #expect(bench.selectedCircuitFinding?.target == issue.target)
        #expect(bench.diagnosticNetHighlight == nil)
        bench.selectCircuitFinding(nil)
        #expect(try WorkbenchArchive(bench: bench).encoded() == archive)
        #expect(bench.circuitRevision == revision && bench.canUndo == undo && bench.canRedo == redo)
        #expect(bench.servicedTime == frontier && bench.readings == readings)
        #expect(scope.revision == scopeRevision && scope.time == scopeTime && scope.running == running)
        #expect(scope.displayedSamples(channel: 0) == trace && scope.completedCapture == capture)
    }
}
