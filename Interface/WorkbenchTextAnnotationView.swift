import AppKit
import SwiftUI

/// Uses the same measured lines for rendering, hit testing and Fit Circuit.
struct WorkbenchTextLayout {
    private static let inset: CGFloat = 3

    let lines: [String]
    let font: NSFont
    let lineHeight: CGFloat
    let size: CGSize

    init(_ content: WorkbenchTextAnnotation.Content) {
        lines = content.text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
        let base = NSFont.systemFont(ofSize: CGFloat(content.fontSize),
                                     weight: content.style == .bold ? .bold : .regular)
        let resolvedFont = content.style == .italic ? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask) : base
        font = resolvedFont
        lineHeight = ceil(resolvedFont.ascender - resolvedFont.descender + resolvedFont.leading)
        let width = lines.map { ($0 as NSString).size(withAttributes: [.font: resolvedFont]).width }.max() ?? 0
        size = CGSize(width: ceil(width) + 2 * Self.inset, height: CGFloat(lines.count) * lineHeight + 2 * Self.inset)
    }

    func lineOrigin(_ index: Int) -> CGPoint {
        CGPoint(x: Self.inset, y: Self.inset + CGFloat(index) * lineHeight)
    }
}

struct WorkbenchTextAnnotationView: View {
    let annotation: WorkbenchTextAnnotation
    let origin: CGPoint
    let zoom: CGFloat
    let canvasSpace: String
    let isSelected: Bool
    let select: () -> Void
    let edit: () -> Void
    let move: (CGPoint) -> Void
    let duplicate: () -> Void
    let delete: () -> Void

    @GestureState private var translation = CGSize.zero

    var body: some View {
        let layout = WorkbenchTextLayout(annotation.content)
        Canvas { context, _ in
            for (index, line) in layout.lines.enumerated() {
                context.draw(Text(verbatim: line).font(Font(layout.font)).foregroundStyle(ink),
                             at: layout.lineOrigin(index), anchor: .topLeading)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1 / zoom, dash: [4, 3]))
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { edit() }.exclusively(before: TapGesture().onEnded { select() }))
        .simultaneousGesture(
            DragGesture(minimumDistance: 4 / zoom, coordinateSpace: .named(canvasSpace))
                .updating($translation) { value, state, _ in state = value.translation }
                .onEnded { value in
                    select()
                    move(CGPoint(x: annotation.position.x + value.translation.width,
                                 y: annotation.position.y + value.translation.height))
                }
        )
        .contextMenu {
            Button("Edit Text…", action: edit)
            Button("Duplicate Text", action: duplicate)
            Button("Delete Text", role: .destructive, action: delete)
        }
        .accessibilityLabel(annotation.content.text)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: Text("Edit Text"), edit)
        .position(x: annotation.position.x - origin.x + layout.size.width / 2 + translation.width,
                  y: annotation.position.y - origin.y + layout.size.height / 2 + translation.height)
    }

    private var ink: Color {
        switch annotation.content.colour {
        case .automatic: .primary
        case .blue: .blue
        case .red: .red
        case .green: .green
        case .orange: .orange
        case .purple: .purple
        }
    }
}

struct WorkbenchTextEditor: View {
    let title: String
    let apply: (WorkbenchTextAnnotation.Content) -> Void
    @Binding var content: WorkbenchTextAnnotation.Content
    @Environment(\.dismiss) private var dismiss
    @FocusState private var textFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            TextEditor(text: $content.text)
                .font(.body)
                .frame(minHeight: 120)
                .border(Color.secondary.opacity(0.35))
                .accessibilityLabel("Annotation text")
                .focused($textFocused)
            HStack {
                Stepper("Size \(content.fontSize) pt", value: $content.fontSize,
                        in: WorkbenchTextAnnotation.Content.fontSizes)
                Picker("Style", selection: $content.style) {
                    ForEach(WorkbenchTextAnnotation.Style.allCases, id: \.self) {
                        Text($0.rawValue.capitalized).tag($0)
                    }
                }
                Picker("Colour", selection: $content.colour) {
                    ForEach(WorkbenchTextAnnotation.Colour.allCases, id: \.self) {
                        Text($0.rawValue.capitalized).tag($0)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(title == "Add Text" ? "Place Text" : "Apply") {
                    apply(content)
                    dismiss()
                }
                .disabled(!content.isValid)
            }
        }
        .padding(18)
        .frame(width: 470)
        .onAppear { textFocused = true }
    }
}
