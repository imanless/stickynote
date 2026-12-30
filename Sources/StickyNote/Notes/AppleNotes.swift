import AppKit
import StickyNoteCore

/// Saves notes to Apple's Notes app.
@MainActor
enum AppleNotes {
    nonisolated static let bundleIdentifier = "com.apple.Notes"

    /// Notes' app icon, or `nil` if Notes isn't available.
    static let icon = makeService()?.image

    /// The share extension Notes provides to every app. It shows Notes' own panel for saving text
    /// and needs no permission, but can't save checklists or change a note.
    static func makeService() -> NSSharingService? {
        NSSharingService(named: NSSharingService.Name("com.apple.Notes.SharingExtension"))
    }

    static func actionTitle(for copy: NotesCopy?) -> String {
        copy == nil ? "Add to Notes" : "Update in Notes"
    }

    /// Saves `string` to `copy`, or to a new note, and brings it to the front in Notes.
    /// See `NotesScripting.save` for the details.
    static func save(
        _ string: NSAttributedString,
        to copy: NotesCopy?,
        askAboutChanges: @MainActor () async -> NotesScripting.ChangedNoteChoice
    ) async throws -> NotesCopy? {
        let html = html(for: string)
        // Notes only gets events while it's running.
        try await openNotes(activating: false)
        let copy = try await NotesScripting().save(html, to: copy, askAboutChanges: askAboutChanges)
        if copy != nil {
            try? await openNotes(activating: true)
        }
        return copy
    }

    private static func openNotes(activating: Bool) async throws {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = activating
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    // MARK: - HTML

    private static let tags: KeyValuePairs<TextStyle, String> = [
        .bold: "b", .italic: "i", .underline: "u", .strikethrough: "s",
    ]

    /// Notes makes a checklist from lists of the type "check", and checks off struck through items.
    static func html(for string: NSAttributedString) -> String {
        var lines = ""
        (string.string as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byParagraphs, .substringNotRequired]
        ) { _, line, _, _ in
            if let checkbox = string.checkbox(at: line.location) {
                let afterCheckbox = NSRange(location: line.location + 1, length: line.length - 1)
                let text = string.attributedSubstring(from: afterCheckbox)
                let style = checkbox.isChecked ? " style=\"text-decoration: line-through\"" : ""
                // Notes would take a word between two tabs for the item's bullet, and remove it.
                let indent = text.string.hasPrefix("\t") ? " " : ""
                let item = "<li\(style)>\(indent)\(html(for: text, isItem: true))</li>"
                // Each item gets its own list. In a shared one, Notes only checks off the first of
                // several checked items.
                lines += "<ul style=\"list-style-type: check\">\(item)</ul>"
            } else {
                let text = string.attributedSubstring(from: line)
                lines += "<div>\(line.length == 0 ? "<br>" : html(for: text, isItem: false))</div>"
            }
        }
        return "<div style=\"white-space: pre-wrap\">\(lines)</div>"
    }

    private static func html(for text: NSAttributedString, isItem: Bool) -> String {
        var html = ""
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            var part = text.attributedSubstring(from: range).string
                .replacing("&", with: "&amp;")
                .replacing("<", with: "&lt;")
                .replacing(">", with: "&gt;")
            var styles = RichText.styles(in: attributes)
            if isItem {
                styles.remove(.strikethrough)  // Would check off the item.
            }
            for (style, tag) in tags where styles.contains(style) {
                part = "<\(tag)>\(part)</\(tag)>"
            }
            html += part
        }
        return html
    }
}
