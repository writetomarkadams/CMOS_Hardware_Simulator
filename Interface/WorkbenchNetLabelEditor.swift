import SwiftUI

// MARK: - Carbon Unit Spanner Prevention System

// Introduced following several incidents involving
// misplaced net labels and unexpected time travel.
//
// Protects against carbon-based wiring errors.
// Silicon-based errors remain a separate investigation.

struct NetLabelNameSuggestions {
    let names: [String]

    init(_ existingNames: [String]) {
        names = Set(existingNames).sorted {
            let order = $0.localizedStandardCompare($1)
            return order == .orderedSame ? $0 < $1 : order == .orderedAscending
        }
    }

    func matching(_ input: String) -> [String] {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return names }
        return names.filter { $0.range(of: query, options: .caseInsensitive) != nil }
    }

    func isExisting(_ name: String) -> Bool {
        names.contains(name)
    }

    func nameToSubmit(_ input: String, selected: String?) -> String? {
        if let selected, matching(input).contains(selected) { return selected }
        return WorkbenchNetLabel.normalizedName(input)
    }
}

struct NetLabelPlacement {
    let name: String
    var moving: UUID? = nil

    func place(at target: Workbench.WireTarget, in bench: Workbench) -> Bool {
        bench.placeNetLabel(name, at: target, moving: moving)
    }
}

struct WorkbenchNetLabelEditor: View {
    let isRenaming: Bool
    let suggestions: NetLabelNameSuggestions
    let apply: (String) -> Void
    @Binding var name: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var highlighted: String?

    var body: some View {
        let matches = suggestions.matching(name)
        let submission = suggestions.nameToSubmit(name, selected: highlighted)
        VStack(alignment: .leading, spacing: 10) {
            Text(isRenaming ? "Rename Net Label" : "Add Net Label").font(.headline)
            TextField("Net name", text: $name)
                .focused($nameFocused)
                .onSubmit { submit(submission) }
                .onKeyPress(.upArrow) {
                    moveHighlight(in: matches, by: -1)
                }
                .onKeyPress(.downArrow) {
                    moveHighlight(in: matches, by: 1)
                }
            if let submission {
                Text(suggestions.isExisting(submission) ? "Existing net name" : "New net name")
                    .foregroundStyle(.secondary)
            }
            if !matches.isEmpty {
                Text("Existing names").font(.caption.weight(.semibold))
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(matches, id: \.self) { candidate in
                                Button {
                                    name = candidate
                                    highlighted = nil
                                    nameFocused = true
                                } label: {
                                    Text(verbatim: candidate)
                                        .font(.body.monospaced())
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 7)
                                        .frame(height: 24)
                                        .background(highlighted == candidate ? Color.accentColor.opacity(0.2) : .clear)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(highlighted == candidate ? .isSelected : [])
                                .id(candidate)
                            }
                        }
                    }
                    .frame(height: CGFloat(min(matches.count, 6)) * 24)
                    .onChange(of: highlighted) { _, candidate in
                        if let candidate { scroll.scrollTo(candidate) }
                    }
                }
            }
            Text("Matching names connect electrically. Names are case-sensitive.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isRenaming ? "Rename" : "Place") { submit(submission) }
                    .disabled(submission == nil)
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear { nameFocused = true }
        .onChange(of: name) { _, _ in highlighted = nil }
    }

    private func moveHighlight(in matches: [String], by step: Int) -> KeyPress.Result {
        guard !matches.isEmpty else { return .ignored }
        let current = highlighted.flatMap { matches.firstIndex(of: $0) }
        let next = current.map { min(matches.count - 1, max(0, $0 + step)) }
            ?? (step > 0 ? 0 : matches.count - 1)
        highlighted = matches[next]
        return .handled
    }

    private func submit(_ name: String?) {
        guard let name else { return }
        apply(name)
        dismiss()
    }
}
