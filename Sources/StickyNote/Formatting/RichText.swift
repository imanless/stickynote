import AppKit
import StickyNoteCore

/// Draws a note's text in the note's font, and converts between attributed strings and a
/// note's text plus `StyleRun`s, `FontRun`s and `ChecklistItem`s.
///
/// Only the styles in `TextStyle` and fonts chosen in the app are kept. Other formatting, such as
/// the fonts and colors of text pasted from other apps, is replaced by the note's own look, so a
/// note looks the same after relaunching.
struct RichText: Sendable {
    /// Bold and italic are recorded with these markers rather than read back from the font,
    /// because not every font has a bold or italic face to show them with.
    static let boldKey = NSAttributedString.Key("io.github.imanless.StickyNote.bold")
    static let italicKey = NSAttributedString.Key("io.github.imanless.StickyNote.italic")
    /// A font or size chosen for part of the text is recorded with these markers, so it can be
    /// told apart from the note's font, which the text keeps following for anything not chosen.
    static let fontFamilyKey = NSAttributedString.Key("io.github.imanless.StickyNote.fontFamily")
    static let fontSizeKey = NSAttributedString.Key("io.github.imanless.StickyNote.fontSize")

    /// Lean of synthesized italics, for fonts without an italic face.
    private static let syntheticObliqueness = 0.2
    /// Stroke width of synthesized bold (percent of the font size), for fonts without a bold face.
    private static let syntheticBoldStrokeWidth = -3.0
    /// Checked-off items are dimmed, as in Apple's Notes app.
    private static let checkedTextColor = NSColor.secondaryLabelColor

    /// The formatting of one stretch of text.
    struct Format: Equatable {
        var styles: Set<TextStyle> = []
        var font = FontOverride()
    }

    /// The note's font, for text without a font of its own.
    let font: FontSettings

    var baseAttributes: [NSAttributedString.Key: Any] {
        attributes(for: Format())
    }

    func attributes(for format: Format) -> [NSAttributedString.Key: Any] {
        let isBold = format.styles.contains(.bold)
        let isItalic = format.styles.contains(.italic)

        let regularFont = format.font.applied(to: font).nsFont
        var traits = regularFont.fontDescriptor.symbolicTraits
        if isBold { traits.insert(.bold) }
        if isItalic { traits.insert(.italic) }
        let styledFont =
            NSFont(descriptor: regularFont.fontDescriptor.withSymbolicTraits(traits), size: regularFont.pointSize)
            ?? regularFont

        var attributes: [NSAttributedString.Key: Any] = [
            .font: styledFont,
            .foregroundColor: NSColor.textColor,
            Self.boldKey: isBold,
            Self.italicKey: isItalic,
        ]
        let actualTraits = styledFont.fontDescriptor.symbolicTraits
        if isBold && !actualTraits.contains(.bold) {
            attributes[.strokeWidth] = Self.syntheticBoldStrokeWidth
        }
        if isItalic && !actualTraits.contains(.italic) {
            attributes[.obliqueness] = Self.syntheticObliqueness
        }
        if format.styles.contains(.underline) {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if format.styles.contains(.strikethrough) {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        attributes[Self.fontFamilyKey] = format.font.family
        attributes[Self.fontSizeKey] = format.font.size
        return attributes
    }

    static func format(in attributes: [NSAttributedString.Key: Any]) -> Format {
        Format(
            styles: styles(in: attributes),
            font: FontOverride(family: attributes[fontFamilyKey] as? String, size: attributes[fontSizeKey] as? Double)
        )
    }

    static func styles(in attributes: [NSAttributedString.Key: Any]) -> Set<TextStyle> {
        // Text pasted from other apps has no markers, so fall back to its font's traits.
        let fontTraits = (attributes[.font] as? NSFont)?.fontDescriptor.symbolicTraits ?? []
        var styles = Set<TextStyle>()
        if attributes[boldKey] as? Bool ?? fontTraits.contains(.bold) {
            styles.insert(.bold)
        }
        if attributes[italicKey] as? Bool ?? fontTraits.contains(.italic) {
            styles.insert(.italic)
        }
        if (attributes[.underlineStyle] as? Int ?? 0) != 0 {
            styles.insert(.underline)
        }
        if (attributes[.strikethroughStyle] as? Int ?? 0) != 0 {
            styles.insert(.strikethrough)
        }
        return styles
    }

    func attributedString(
        text: String,
        styles: [StyleRun],
        fontRuns: [FontRun] = [],
        checklist: [ChecklistItem] = []
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text, attributes: baseAttributes)
        for run in FontRun.normalized(fontRuns, textLength: result.length) {
            update(result, in: NSRange(location: run.location, length: run.length)) { $0.font = run.font }
        }
        for run in StyleRun.normalized(styles, textLength: result.length) {
            update(result, in: NSRange(location: run.location, length: run.length)) { $0.styles.insert(run.style) }
        }
        // Last item first, so that the locations of the others stay right.
        for item in ChecklistItem.normalized(checklist, text: text).reversed() {
            result.insert(checkbox(isChecked: item.isChecked), at: item.location)
        }
        return result
    }

    /// Takes the checkboxes out of `string`, leaving the note's own text and the lines they were on.
    static func separatingChecklist(
        from string: NSAttributedString
    ) -> (text: NSAttributedString, checklist: [ChecklistItem]) {
        let text = NSMutableAttributedString(attributedString: string)
        var checklist: [ChecklistItem] = []
        for location in checkboxLocations(in: string) {
            guard let checkbox = string.checkbox(at: location) else { continue }
            // Each checkbox before this one has already been taken out.
            let lineStart = location - checklist.count
            text.deleteCharacters(in: NSRange(location: lineStart, length: 1))
            checklist.append(ChecklistItem(location: lineStart, isChecked: checkbox.isChecked))
        }
        return (text, checklist)
    }

    /// Writes the checkboxes in `string` as text, for apps that can't show them.
    static func spellingOutCheckboxes(in string: NSAttributedString) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: string)
        for location in checkboxLocations(in: string).reversed() {
            guard let checkbox = string.checkbox(at: location) else { continue }
            var attributes = string.attributes(at: location, effectiveRange: nil)
            attributes[.attachment] = nil
            result.replaceCharacters(
                in: NSRange(location: location, length: 1),
                with: NSAttributedString(string: checkbox.isChecked ? "- [x] " : "- [ ] ", attributes: attributes)
            )
        }
        // The indent only fits the checkboxes.
        result.removeAttribute(.paragraphStyle, range: NSRange(location: 0, length: result.length))
        return result
    }

    static func checkboxLocations(in string: NSAttributedString) -> [Int] {
        var locations: [Int] = []
        string.enumerateAttribute(.attachment, in: NSRange(location: 0, length: string.length)) { value, range, _ in
            if value is Checkbox, string.checkbox(at: range.location) != nil {
                locations.append(range.location)
            }
        }
        return locations
    }

    /// A checkbox to put at the start of a line. Text typed after it gets `format`.
    func checkbox(isChecked: Bool, format: Format = Format()) -> NSAttributedString {
        let result = NSMutableAttributedString(attachment: NSTextAttachment())
        result.setAttributes(
            checkboxAttributes(isChecked: isChecked, format: format),
            range: NSRange(location: 0, length: result.length)
        )
        return result
    }

    private func checkboxAttributes(isChecked: Bool, format: Format) -> [NSAttributedString.Key: Any] {
        let format = Self.checkboxFormat(nextTo: format)
        var attributes = attributes(for: format)
        attributes[.attachment] = Checkbox(isChecked: isChecked, font: format.font.applied(to: font).nsFont)
        return attributes
    }

    /// The format of a checkbox in front of text with `format`. Lines aren't drawn through it.
    private static func checkboxFormat(nextTo format: Format) -> Format {
        var format = format
        format.styles.subtract([.underline, .strikethrough])
        return format
    }

    /// Makes lines that start with a checkbox look like checklist items, and other lines like plain
    /// text. Call it once an edit is complete: changing attributes during an edit makes the text
    /// view lose track of the insertion point.
    func formatLines(_ string: NSMutableAttributedString) {
        // Skips notes without a checklist, unless text still looks like the item it was part of.
        var hasItemLook = false
        string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, _, stop in
            hasItemLook =
                attributes[.attachment] is Checkbox || attributes[.paragraphStyle] != nil
                || attributes[.foregroundColor] as? NSColor == Self.checkedTextColor
            stop.pointee = ObjCBool(hasItemLook)
        }
        guard hasItemLook else { return }

        string.beginEditing()
        defer { string.endEditing() }
        (string.string as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byParagraphs, .substringNotRequired]
        ) { _, content, line, _ in
            guard let checkbox = string.checkbox(at: line.location) else {
                string.setAttribute(.paragraphStyle, to: nil, in: line)
                string.setAttribute(.foregroundColor, to: NSColor.textColor, in: line)
                return
            }

            // The checkbox is sized to match the text after it.
            if content.length > 1 {
                let textFormat = Self.format(in: string.attributes(at: line.location + 1, effectiveRange: nil))
                let format = Self.checkboxFormat(nextTo: textFormat)
                if format != Self.format(in: string.attributes(at: line.location, effectiveRange: nil)) {
                    string.setAttributes(
                        checkboxAttributes(isChecked: checkbox.isChecked, format: format),
                        range: NSRange(location: line.location, length: 1)
                    )
                }
            }

            let paragraphStyle = NSMutableParagraphStyle()
            // Lines up wrapped text with the first line.
            paragraphStyle.headIndent = string.checkbox(at: line.location)?.bounds.width ?? 0
            string.setAttribute(.paragraphStyle, to: paragraphStyle, in: line)
            let color = checkbox.isChecked ? Self.checkedTextColor : NSColor.textColor
            string.setAttribute(.foregroundColor, to: color, in: line)
        }
    }

    static func styleRuns(of string: NSAttributedString) -> [StyleRun] {
        var runs: [StyleRun] = []
        string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, range, _ in
            for style in styles(in: attributes) {
                runs.append(StyleRun(style: style, location: range.location, length: range.length))
            }
        }
        return StyleRun.normalized(runs, textLength: string.length)
    }

    static func fontRuns(of string: NSAttributedString) -> [FontRun] {
        var runs: [FontRun] = []
        string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, range, _ in
            runs.append(FontRun(font: format(in: attributes).font, location: range.location, length: range.length))
        }
        return FontRun.normalized(runs, textLength: string.length)
    }

    /// Redraws `range` in the note's look, keeping only the supported styles and chosen fonts.
    func normalize(_ string: NSMutableAttributedString, in range: NSRange) {
        update(string, in: range) { _ in }
    }

    /// Redraws each differently formatted part of `range` with its format changed by `change`.
    func update(_ string: NSMutableAttributedString, in range: NSRange, _ change: (inout Format) -> Void) {
        string.enumerateAttributes(in: range) { attributes, subrange, _ in
            var format = Self.format(in: attributes)
            change(&format)
            if let checkbox = string.checkbox(at: subrange.location) {
                let attributes = checkboxAttributes(isChecked: checkbox.isChecked, format: format)
                string.setAttributes(attributes, range: subrange)
            } else {
                string.setAttributes(self.attributes(for: format), range: subrange)
            }
        }
    }
}

extension NSMutableAttributedString {
    /// Sets an attribute, or, for `nil`, removes it, unless all of `range` is that way already: a
    /// text view lays out its text again after any change, even one without an effect.
    fileprivate func setAttribute(_ name: NSAttributedString.Key, to value: NSObject?, in range: NSRange) {
        var effectiveRange = NSRange()
        let current =
            attribute(name, at: range.location, longestEffectiveRange: &effectiveRange, in: range) as? NSObject
        guard current != value || effectiveRange != range else { return }
        if let value {
            addAttribute(name, value: value, range: range)
        } else {
            removeAttribute(name, range: range)
        }
    }
}
