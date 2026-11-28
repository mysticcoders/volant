import SwiftUI
import VolantCore

/// The snippets shared with the Mac. Tapping one opens it to copy or edit; swiping copies or
/// deletes; the + button adds one. Changes reach the Mac through settings sync.
struct SnippetsView: View {
    @EnvironmentObject private var mac: MacSettings
    @Environment(\.volantTheme) private var theme
    @State private var query = ""
    @State private var toast: String?
    @State private var adding = false

    /// The snippets to list. `index` only tells rows apart; every action names the snippet itself.
    private var filtered: [(index: Int, snippet: Snippet)] {
        let all = Array(mac.snippets.enumerated()).map { (index: $0.offset, snippet: $0.element) }
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter { $0.snippet.matches(q, inText: true) }
    }

    var body: some View {
        List {
            ForEach(filtered, id: \.index) { item in
                NavigationLink {
                    SnippetDetailView(snippet: item.snippet)
                } label: {
                    SnippetRow(snippet: item.snippet)
                }
                .listRowBackground(theme.hasPalette ? theme.raisedSurface : nil)
                .swipeActions(edge: .leading) {
                    Button { toast = item.snippet.copy() } label: { Label("Copy", systemImage: "doc.on.doc") }
                        .tint(Tool.snippets.colors[1])
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { mac.delete(item.snippet) } label: { Label("Delete", systemImage: "trash") }
                }
                .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc") { toast = item.snippet.copy() }
                    ShareLink(item: SnippetShare(text: item.snippet.body), preview: SharePreview(item.snippet.name)) { Label("Share", systemImage: "square.and.arrow.up") }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) { mac.delete(item.snippet) }
                }
            }
        }
        .overlay { MacSyncEmptyState(tool: .snippets, isEmpty: mac.snippets.isEmpty, filterEmpty: filtered.isEmpty, query: query) }
        .scrollContentBackground(theme.hasPalette ? .hidden : .automatic)
        .background(theme.hasPalette ? theme.background : nil)
        .navigationTitle("Snippets")
        .searchable(text: $query, prompt: "Search Snippets")
        .refreshable { mac.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New Snippet")
                    .disabled(!mac.canEdit)
            }
        }
        .sheet(isPresented: $adding) { SnippetEditor(original: nil) }
        .toast($toast)
    }
}

extension Snippet {
    /// Whether the name or keyword contains the term, or the text as well with `inText`.
    func matches(_ term: String, inText: Bool = false) -> Bool {
        name.localizedCaseInsensitiveContains(term) || keyword.localizedCaseInsensitiveContains(term)
            || (inText && body.localizedCaseInsensitiveContains(term))
    }

    /// Copies the snippet with its placeholders filled in, and returns the words for the toast.
    /// Placeholders are filled here, when the owner acts, never while a row is drawn: `{clipboard}`
    /// reads the pasteboard, which iOS asks about when no tap caused it.
    @MainActor
    func copy() -> String {
        UIPasteboard.general.string = SnippetText.expand(body)
        return String(localized: "Copied \(name)")
    }
}

/// A snippet's text for the share sheet, with placeholders filled in when sharing starts.
struct SnippetShare: Transferable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { (share: SnippetShare) in SnippetText.expand(share.text) })
    }
}

/// One snippet: its name and keyword, its text with placeholders as written, and Copy and Edit.
/// It follows the snippet through an edit made here, and shows it as removed once the list no
/// longer holds it.
struct SnippetDetailView: View {
    @State var snippet: Snippet
    @EnvironmentObject private var mac: MacSettings
    @Environment(\.volantTheme) private var theme
    @State private var editing = false
    @State private var toast: String?

    var body: some View {
        if mac.snippets.contains(snippet) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        ToolIcon(tool: .snippets, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(snippet.name).font(.title2.weight(.bold))
                            if !snippet.keyword.isEmpty {
                                Text(snippet.keyword).font(.subheadline.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text(snippet.body)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(theme.raisedSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Button {
                        toast = snippet.copy()
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc").frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    if snippet.body.contains("{") {
                        Text("Placeholders such as {date} and {clipboard} are filled in when you copy, as on the Mac.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .background(theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editing = true }.disabled(!mac.canEdit)
                }
            }
            .sheet(isPresented: $editing) { SnippetEditor(original: snippet) { snippet = $0 } }
            .toast($toast)
        } else {
            ContentUnavailableView("Snippet Removed", systemImage: "text.quote")
        }
    }
}

/// Adds or edits a snippet: name, keyword and text, with buttons that insert the Mac's placeholders.
struct SnippetEditor: View {
    /// The snippet being edited, or nil for a new one.
    let original: Snippet?
    /// Called with the snippet as saved.
    var onSave: (Snippet) -> Void = { _ in }
    @EnvironmentObject private var mac: MacSettings
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var keyword = ""
    @State private var text = ""
    @State private var loaded = false

    private var duplicateKeyword: Bool {
        let k = keyword.trimmingCharacters(in: .whitespaces)
        return !k.isEmpty && mac.snippets.contains { $0 != original && $0.keyword == k }
    }

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !text.isEmpty && !duplicateKeyword
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Keyword", text: $keyword)
                        .font(.body.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    if duplicateKeyword {
                        Text("Another snippet already uses this keyword.").foregroundStyle(.red)
                    } else {
                        Text("On the Mac, typing the keyword expands the snippet.")
                    }
                }
                Section("Text") {
                    TextEditor(text: $text).frame(minHeight: 160)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(LauncherEntries.snippetPlaceholders, id: \.self) { token in
                                Button(token) { text += token }
                                    .font(.caption.monospaced())
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                            }
                        }
                    }
                }
            }
            .navigationTitle(original == nil ? "New Snippet" : "Edit Snippet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let saved = Snippet(name: name.trimmingCharacters(in: .whitespaces), keyword: keyword.trimmingCharacters(in: .whitespaces), body: text)
                        mac.save(saved, replacing: original)
                        onSave(saved)
                        dismiss()
                    }
                    .disabled(!valid)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let original {
                    name = original.name
                    keyword = original.keyword
                    text = original.body
                }
            }
        }
    }
}

struct SnippetRow: View {
    let snippet: Snippet

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ToolIcon(tool: .snippets, size: 30)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(snippet.name).font(.headline).foregroundStyle(Color.primary)
                    Spacer()
                    if !snippet.keyword.isEmpty {
                        Text(snippet.keyword)
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.quaternary, in: .capsule)
                    }
                }
                Text(snippet.body).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

/// What a tool shows when the Mac has shared nothing yet, or when a search finds nothing.
struct MacSyncEmptyState: View {
    @EnvironmentObject private var mac: MacSettings
    let tool: Tool
    let isEmpty: Bool
    let filterEmpty: Bool
    let query: String

    var body: some View {
        if isEmpty {
            switch mac.state {
            case .loading:
                ProgressView()
            case .unavailable:
                ContentUnavailableView("iCloud Is Off", systemImage: "icloud.slash",
                                       description: Text("Sign in to iCloud on this iPhone to see \(tool.title.lowercased()) from your Mac."))
            case .empty, .ready:
                ContentUnavailableView {
                    Label { Text("No \(tool.title) Yet") } icon: { ToolIcon(tool: tool, size: 56) }
                } description: {
                    Text("Tap + to add one. To share them with your Mac, turn on Volant › Settings › Data & Configuration › Sync settings and notes with iCloud there.")
                }
            }
        } else if filterEmpty {
            ContentUnavailableView.search(text: query)
        }
    }
}
