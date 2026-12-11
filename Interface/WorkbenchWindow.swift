import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let chipSimWorkbench = UTType(exportedAs: "local.CMOS4000Simulator.workbench", conformingTo: .json)
}

@MainActor
final class WorkbenchFileWorkflow {
    enum Decision {
        case save, discard, cancel
    }

    static let shared = WorkbenchFileWorkflow()
    private var isBusy = false
    private(set) var isQuitting = false
    private var pendingExternalOpens: [() -> Void] = []
    private var drainingExternalOpens = false

    // Open events may arrive while a native panel is running its modal event loop.
    func enqueueExternalOpen(_ open: @escaping () -> Void) {
        pendingExternalOpens.append(open)
        scheduleExternalOpen()
    }

    private func scheduleExternalOpen() {
        guard !isBusy, !isQuitting, !drainingExternalOpens, !pendingExternalOpens.isEmpty else { return }
        drainingExternalOpens = true
        Task { @MainActor in
            defer { drainingExternalOpens = false }
            while !isBusy, !isQuitting, !pendingExternalOpens.isEmpty {
                pendingExternalOpens.removeFirst()()
            }
        }
    }

    // AppKit modal panels run a nested event loop. Reject reentrant actions
    // while a choice, file panel, or error alert is open.
    @discardableResult
    func perform(_ action: () -> Bool) -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer {
            isBusy = false
            scheduleExternalOpen()
        }
        return action()
    }

    func permitsLeaving(_ bench: Workbench, decide: () -> Decision, save: () -> Bool) -> Bool {
        guard bench.isDirty else { return true }
        switch decide() {
        case .save: return save() && !bench.isDirty
        case .discard: return true
        case .cancel: return false
        }
    }

    func permitsLeaving(_ bench: Workbench) -> Bool {
        permitsLeaving(bench, decide: {
            let alert = NSAlert()
            let name = bench.documentFilename
            alert.messageText = "Do you want to save the changes to “\(name)”?"
            alert.informativeText = "Your changes will be lost if you don’t save them."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: "Don’t Save").keyEquivalent = "\u{8}"
            switch alert.runModal() {
            case .alertFirstButtonReturn: return .save
            case .alertThirdButtonReturn: return .discard
            default: return .cancel
            }
        }, save: { save(bench) })
    }

    static func directSaveURL(for url: URL?, saveAs: Bool) -> URL? {
        guard !saveAs, let url, url.pathExtension.lowercased() == "chipsim" else { return nil }
        return url
    }

    func save(_ bench: Workbench, saveAs: Bool = false) -> Bool {
        var url = Self.directSaveURL(for: bench.documentURL, saveAs: saveAs)
        if url == nil {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.chipSimWorkbench]
            panel.allowsOtherFileTypes = false
            if bench.documentURL != nil && !saveAs {
                panel.message = "Save a ChipSim copy of this circuit. The original file will be kept."
            }
            panel.nameFieldStringValue = bench.documentURL?.deletingPathExtension().lastPathComponent ?? "Circuit"
            guard panel.runModal() == .OK else { return false }
            url = panel.url
        }
        guard let url else { return false }
        guard url.pathExtension.lowercased() == "chipsim" else {
            let alert = NSAlert()
            alert.messageText = "Use the .chipsim file extension."
            alert.runModal()
            return false
        }
        do {
            try bench.save(to: url)
            return true
        } catch {
            showError(error)
            return false
        }
    }

    func open(_ url: URL, in bench: Workbench, permitsLeaving: () -> Bool) throws -> Bool {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let decoder = JSONDecoder()
        let archive = try decoder.decode(WorkbenchArchive.self, from: Data(contentsOf: url))
        return try bench.open(archive, at: url, permitsReplacing: {
            let wasDirty = bench.isDirty
            guard permitsLeaving() else { return false }
            // Save may have just written this same file. Keep that saved circuit.
            return !(wasDirty && !bench.isDirty && bench.documentURL?.standardizedFileURL == url.standardizedFileURL)
        })
    }

    func showError(_ error: Error) {
        let alert = NSAlert(error: error)
        alert.runModal()
    }

    func requestQuit(checks: [() -> Bool]) -> Bool {
        perform {
            guard checks.allSatisfy({ $0() }) else { return false }
            isQuitting = true
            return true
        }
    }
}

@MainActor
final class WorkbenchAppDelegate: NSObject, NSApplicationDelegate {
    private var pendingFiles: [URL] = []
    private var openWorkbench: (() -> Void)?
    private var openingWindow = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        ApplicationAppearance.stored().apply(to: NSApplication.shared)
    }

    func application(_ app: NSApplication, openFiles filenames: [String]) {
        receive(filenames.map { URL(fileURLWithPath: $0) })
        app.reply(toOpenOrPrint: .success)
    }

    func application(_ app: NSApplication, open urls: [URL]) {
        receive(urls.filter(\.isFileURL))
    }

    private func receive(_ urls: [URL]) {
        pendingFiles.append(contentsOf: urls)
        routePendingFiles()
    }

    func workbenchReady(openWindow: @escaping () -> Void) {
        openWorkbench = openWindow
        openingWindow = false
        routePendingFiles()
    }

    private func routePendingFiles() {
        guard !pendingFiles.isEmpty else { return }
        let app = NSApplication.shared
        let windows = [app.keyWindow, app.mainWindow].compactMap { $0 } + app.orderedWindows + app.windows
        if let target = windows.compactMap({ $0.delegate as? WorkbenchWindowDelegate }).first(where: { $0.openArchive != nil }) {
            let files = pendingFiles
            pendingFiles.removeAll()
            let workflow = WorkbenchFileWorkflow.shared
            for file in files {
                workflow.enqueueExternalOpen { [weak self, weak target] in
                    guard let target, let window = target.window, let open = target.openArchive else {
                        self?.receive([file])
                        return
                    }
                    window.deminiaturize(nil)
                    window.makeKeyAndOrderFront(nil)
                    workflow.perform { open(file) }
                }
            }
        } else if !openingWindow, let openWorkbench {
            openingWindow = true
            openWorkbench()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let windows = sender.orderedWindows + sender.windows
        var seen = Set<ObjectIdentifier>()
        let checks: [() -> Bool] = windows.compactMap { window in
            guard seen.insert(ObjectIdentifier(window)).inserted,
                  let delegate = window.delegate as? WorkbenchWindowDelegate else { return nil }
            return {
                if delegate.bench?.isDirty == true { window.makeKeyAndOrderFront(nil) }
                return delegate.permitsLeaving()
            }
        }
        return WorkbenchFileWorkflow.shared.requestQuit(checks: checks) ? .terminateNow : .terminateCancel
    }
}

@MainActor
final class WorkbenchWindowDelegate: NSObject, NSWindowDelegate {
    weak var bench: Workbench?
    var openArchive: ((URL) -> Bool)?
    weak var window: NSWindow?
    private weak var previousDelegate: (any NSWindowDelegate)?

    func attach(to window: NSWindow?) {
        if self.window?.delegate === self { self.window?.delegate = previousDelegate }
        self.window = window
        previousDelegate = window?.delegate
        window?.delegate = self
    }

    func permitsLeaving() -> Bool {
        guard let bench else { return true }
        return WorkbenchFileWorkflow.shared.permitsLeaving(bench)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        let workflow = WorkbenchFileWorkflow.shared
        if workflow.isQuitting { return true }
        return workflow.perform {
            guard previousDelegate?.windowShouldClose?(sender) != false else { return false }
            return permitsLeaving()
        }
    }

    // SwiftUI still receives the window delegate callbacks it installed.
    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || previousDelegate?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        if previousDelegate?.responds(to: selector) == true { return previousDelegate }
        return super.forwardingTarget(for: selector)
    }
}

struct WorkbenchWindowBridge: NSViewRepresentable {
    @Environment(\.openWindow) private var openWindow
    let appDelegate: WorkbenchAppDelegate
    let open: (URL) -> Bool

    init(bench: Workbench, isDirty: Bool, appDelegate: WorkbenchAppDelegate, open: @escaping (URL) -> Bool) {
        self.bench = bench
        self.isDirty = isDirty
        self.appDelegate = appDelegate
        self.open = open
    }
    let bench: Workbench
    let isDirty: Bool

    func makeNSView(context: Context) -> WindowObserver {
        let view = WindowObserver()
        view.delegate.bench = bench
        view.delegate.openArchive = open
        let openWindow = openWindow
        view.windowReady = { [weak appDelegate] in
            appDelegate?.workbenchReady { openWindow(id: "workbench") }
        }
        return view
    }

    func updateNSView(_ view: WindowObserver, context: Context) {
        view.delegate.openArchive = open
        view.isDirty = isDirty
        view.window?.isDocumentEdited = isDirty
    }

    static func dismantleNSView(_ view: WindowObserver, coordinator: ()) {
        view.delegate.attach(to: nil)
    }

    final class WindowObserver: NSView {
        let delegate = WorkbenchWindowDelegate()
        var isDirty = false
        var windowReady: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            delegate.attach(to: window)
            window?.isDocumentEdited = isDirty
            if window != nil { windowReady?() }
        }
    }
}
