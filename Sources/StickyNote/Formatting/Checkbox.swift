import AppKit

/// The checkbox in front of a checklist item, drawn with Apple's symbols that match the ones in
/// the Notes app.
///
/// In a note's text view it is a character of its own, so the text system lays it out and undoes
/// changes to it like any other. A checkbox never changes: checking an item replaces it, so that
/// undoing can bring the old one back. Saved notes have `ChecklistItem`s instead.
final class Checkbox: NSTextAttachment {
    let isChecked: Bool
    /// The font of the item's text, which the checkbox is sized to match.
    let font: NSFont

    init(isChecked: Bool, font: NSFont) {
        self.isChecked = isChecked
        self.font = font
        super.init(data: nil, ofType: nil)

        let symbol = Self.symbol(isChecked: isChecked, pointSize: font.pointSize)
        // The same space on both sides, so that it also fits text that runs from right to left.
        let margin = (font.pointSize * 0.2).rounded()
        let size = NSSize(width: symbol.size.width + 2 * margin, height: symbol.size.height)
        image = NSImage(size: size, flipped: false) { _ in
            symbol.draw(in: NSRect(origin: NSPoint(x: margin, y: 0), size: symbol.size))
            return true
        }
        image?.accessibilityDescription = isChecked ? "Checked" : "Not checked"
        // Centered on the capital letters next to it.
        bounds = NSRect(origin: NSPoint(x: 0, y: (font.capHeight - size.height) / 2), size: size)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private static func symbol(isChecked: Bool, pointSize: CGFloat) -> NSImage {
        let colors: [NSColor] = isChecked ? [.white, .controlAccentColor] : [.secondaryLabelColor]
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: colors))
        let symbol = NSImage(
            systemSymbolName: isChecked ? "checkmark.circle.fill" : "circle",
            accessibilityDescription: nil
        )
        return symbol?.withSymbolConfiguration(configuration) ?? NSImage()
    }
}

extension NSAttributedString {
    /// The characters, without the copy of all of them that `string` makes for a text view's text.
    private var text: NSString {
        (self as? NSMutableAttributedString)?.mutableString ?? string as NSString
    }

    /// The checkbox at `index`, if that is what's there.
    func checkbox(at index: Int) -> Checkbox? {
        guard index < length, let checkbox = attribute(.attachment, at: index, effectiveRange: nil) as? Checkbox,
            // Text typed right after a checkbox can briefly share its attributes.
            Int(text.character(at: index)) == NSTextAttachment.character
        else { return nil }
        return checkbox
    }
}
