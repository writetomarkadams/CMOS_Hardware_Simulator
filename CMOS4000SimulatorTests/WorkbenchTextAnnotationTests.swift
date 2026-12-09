import CoreGraphics
import Foundation
import Testing
@testable import CMOS4000Simulator

@MainActor
struct WorkbenchTextAnnotationTests {
    private let original = WorkbenchTextAnnotation.Content(text: "Timebase\n32.768 kHz", fontSize: 21,
                                                          style: .bold, colour: .blue)
    private let location = CGPoint(x: -120.25, y: 218.5)

    @Test func editingLifecycleAndUndoRedoKeepAnnotationIdentity() throws {
        let bench = Workbench(timeSource: { 0 })
        let id = try #require(bench.addTextAnnotation(original, at: location))
        #expect(bench.hasCircuit && bench.isDirty)
        var edited = original
        edited.text = "Clock inputs"
        edited.style = .italic
        edited.colour = .orange
        bench.editTextAnnotation(id, content: edited)
        let destination = CGPoint(x: 230.25, y: -42.75)
        bench.moveTextAnnotation(id, to: destination)
        let copy = try #require(bench.duplicateTextAnnotation(id))
        #expect(copy != id)
        #expect(bench.textAnnotations.last?.position == CGPoint(x: 250.25, y: -22.75))
        #expect(bench.textAnnotations.last?.content == edited)
        bench.deleteTextAnnotation(id)
        #expect(bench.textAnnotations.map(\.id) == [copy])
        bench.undo()
        #expect(bench.textAnnotations.map(\.id) == [id, copy])
        bench.undo()
        #expect(bench.textAnnotations.map(\.id) == [id])
        bench.undo()
        #expect(bench.textAnnotations.first?.position == location)
        bench.undo()
        #expect(bench.textAnnotations.first?.content == original)
        bench.undo()
        #expect(!bench.hasCircuit && !bench.isDirty)
        for _ in 0..<5 { bench.redo() }
        #expect(bench.textAnnotations.map(\.id) == [copy])
        #expect(bench.textAnnotations.first?.content == edited)
    }

    @Test func invalidAndUnchangedEditsDoNotCreateHistory() throws {
        let bench = Workbench(timeSource: { 0 })
        #expect(bench.addTextAnnotation(.init(text: " \n "), at: location) == nil)
        #expect(bench.addTextAnnotation(.init(text: "Note", fontSize: 100), at: location) == nil)
        #expect(bench.addTextAnnotation(original, at: CGPoint(x: CGFloat.infinity, y: 0)) == nil)
        #expect(!bench.canUndo && !bench.isDirty)
        let id = try #require(bench.addTextAnnotation(original, at: location))
        let revision = bench.circuitRevision
        bench.editTextAnnotation(id, content: original)
        bench.moveTextAnnotation(id, to: location)
        bench.deleteTextAnnotation(UUID())
        #expect(bench.circuitRevision == revision)
    }

    @Test func saveSaveAsAndReopenPreserveTextAndFormatting() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = folder.appendingPathComponent("first.chipsim")
        let second = folder.appendingPathComponent("second.chipsim")
        let bench = Workbench(timeSource: { 0 })
        let id = try #require(bench.addTextAnnotation(original, at: location))
        try bench.save(to: first)
        #expect(!bench.isDirty)
        let firstData = try Data(contentsOf: first)
        let moved = CGPoint(x: 24.5, y: 73.25)
        bench.moveTextAnnotation(id, to: moved)
        #expect(bench.isDirty)
        bench.undo()
        #expect(!bench.isDirty)
        bench.redo()
        try bench.save(to: second)
        #expect(bench.documentURL == second && !bench.isDirty)
        #expect(try Data(contentsOf: first) == firstData)

        let fresh = Workbench(timeSource: { 0 })
        try fresh.open(JSONDecoder().decode(WorkbenchArchive.self, from: Data(contentsOf: second)), at: second)
        #expect(fresh.textAnnotations == bench.textAnnotations)
        #expect(fresh.hasCircuit && !fresh.isDirty)
        fresh.clear()
        #expect(fresh.textAnnotations.isEmpty)
        fresh.undo()
        #expect(fresh.textAnnotations.first?.id == id)
    }

    @Test(arguments: [1, 2, 3])
    func olderArchivesWithoutTextOpenNormally(version: Int) throws {
        let data = Data("""
        {"version":\(version),"parts":[],"wires":[],"junctions":{}}
        """.utf8)
        let bench = Workbench(timeSource: { 0 })
        bench.addTextAnnotation(original, at: location)
        try bench.open(JSONDecoder().decode(WorkbenchArchive.self, from: data))
        #expect(bench.textAnnotations.isEmpty && !bench.isDirty)
        let encoded = try WorkbenchArchive(bench: bench).encoded()
        let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["textAnnotations"] == nil)
        bench.undo()
        #expect(bench.textAnnotations.first?.content == original)
    }

    @Test func duplicateAnnotationIDsDoNotReplaceOpenDocument() throws {
        let bench = Workbench(timeSource: { 0 })
        let id = try #require(bench.addTextAnnotation(original, at: location))
        let archive = try WorkbenchArchive(bench: bench).encoded()
        var object = try #require(JSONSerialization.jsonObject(with: archive) as? [String: Any])
        let entries = try #require(object["textAnnotations"] as? [[String: Any]])
        object["textAnnotations"] = entries + entries
        let invalid = try JSONDecoder().decode(WorkbenchArchive.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(throws: (any Error).self) { try bench.open(invalid) }
        #expect(bench.textAnnotations.map(\.id) == [id])
    }

    @Test func textHistoryLeavesRunningClockAndNetIdentityIntact() throws {
        var now = 0.0
        let bench = Workbench(timeSource: { now })
        let clock = WorkbenchClock()
        let led = WorkbenchLED()
        bench.add("Clock", component: clock)
        let source = WorkbenchTerminal(partID: try #require(bench.parts.last?.id), pinNumber: 1)
        bench.add("LED", component: led)
        let sink = WorkbenchTerminal(partID: try #require(bench.parts.last?.id), pinNumber: 1)
        bench.select(source)
        bench.select(sink)
        let net = try #require(bench.circuitNet(at: source))
        let wireID = try #require(bench.wires.first?.id)
        bench.runClock(clock, hertz: 1)
        now = 0.25
        bench.serviceClocks()

        let id = try #require(bench.addTextAnnotation(original, at: location))
        bench.moveTextAnnotation(id, to: .zero)
        bench.undo()
        bench.redo()
        bench.deleteTextAnnotation(id)
        bench.undo()
        #expect(bench.circuitNet(at: source) === net && bench.circuitNet(at: sink) === net)
        #expect(bench.wires.map(\.id) == [wireID])
        #expect(bench.hasRunningClocks && bench.readings[sink] == .low)

        now = 0.51
        bench.serviceClocks()
        #expect(bench.readings[sink] == .high)
        now = 1.01
        bench.serviceClocks()
        #expect(bench.readings[sink] == .low)
    }

    @Test func measuredMultilineTextCanBeFitAndPannedInWorldCoordinates() {
        let layout = WorkbenchTextLayout(original)
        #expect(layout.lines == ["Timebase", "32.768 kHz"])
        #expect(layout.size.height >= 2 * layout.lineHeight)
        let bounds = CGRect(origin: location, size: layout.size)
        var camera = WorkbenchViewport()
        let didFit = camera.fit(bounds, in: CGSize(width: 800, height: 600))
        #expect(didFit)
        let first = camera.screenPoint(at: bounds.origin)
        let last = camera.screenPoint(at: CGPoint(x: bounds.maxX, y: bounds.maxY))
        #expect(first.x > 0 && first.y > 0 && last.x < 800 && last.y < 600)
        camera.pan(x: 30, y: -10)
        let moved = camera.screenPoint(at: bounds.origin)
        #expect(abs(moved.x - first.x - 30) < 0.0001 && abs(moved.y - first.y + 10) < 0.0001)
    }
}
