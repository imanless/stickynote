import AppKit
import StickyNoteCore

/// A note's text view. Text copied from a note is also put on the pasteboard in the note's own
/// format, so pasting it into a note keeps its checkboxes, chosen fonts, and synthesized bold and
/// italics, which the rich text formats other apps read can't carry.
///
/// The checkbox of a checklist item is a character at the start of its line. The overrides here
/// make it feel like part of the line's formatting instead: the insertion point stays to the right
/// of it, and it isn't left behind in the middle of a line.
final class NoteTextView: NSTextView {
    static let noteTextType = NSPasteboard.PasteboardType("io.github.imanless.StickyNote.text")

    /// Commands that move by one character. At the start of a checklist item, moving back goes to
    /// the line above.
    private static let characterMoves: Set<Selector> = [
        #selector(moveLeft(_:)), #selector(moveLeftAndModifySelection(_:)),
        #selector(moveRight(_:)), #selector(moveRightAndModifySelection(_:)),
        #selector(moveBackward(_:)), #selector(moveBackwardAndModifySelection(_:)),
    ]

    private struct Clipping: Codable {
        var text: String
        var styles: [StyleRun]
        var fontRuns: [FontRun]
        var checklist: [ChecklistItem]
    }

    /// Draws the note's text, including pasted text.
    var formatting = RichText(font: .standard)
    private var isMovingByCharacter = false

    // MARK: - Copying and pasting

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [Self.noteTextType] + super.writablePasteboardTypes
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [Self.noteTextType] + super.readablePasteboardTypes
    }

    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        guard writeForOtherApps(to: pboard, types: types.filter { $0 != Self.noteTextType }) else { return false }
        // Only a single selected range; a pasteboard without this type falls back to rich text.
        if types.contains(Self.noteTextType), selectedRanges.count == 1 {
            let (text, checklist) = RichText.separatingChecklist(from: selectedText)
            let clipping = Clipping(
                text: text.string,
                styles: RichText.styleRuns(of: text),
                fontRuns: RichText.fontRuns(of: text),
                checklist: checklist
            )
            if let data = try? JSONEncoder().encode(clipping) {
                pboard.addTypes([Self.noteTextType], owner: nil)
                pboard.setData(data, forType: Self.noteTextType)
            }
        }
        return true
    }

    /// Writes the selection the way text views do, but with checkboxes written as text, because
    /// other apps can't show them.
    private func writeForOtherApps(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        let selection = selectedText
        guard !RichText.checkboxLocations(in: selection).isEmpty else {
            return super.writeSelection(to: pboard, types: types)
        }
        let text = RichText.spellingOutCheckboxes(in: selection)
        pboard.declareTypes([.rtf, .string], owner: nil)
        pboard.setData(text.rtf(from: NSRange(location: 0, length: text.length)), forType: .rtf)
        return pboard.setString(text.string, forType: .string)
    }

    /// The selected text, with a line break between ranges that were selected separately.
    private var selectedText: NSAttributedString {
        let result = NSMutableAttributedString()
        for var range in selectedRanges.map(\.rangeValue) {
            guard let textStorage else { break }
            // A selection starts after a line's checkbox. Copying the whole line, or more, includes it.
            let lineBreak = textStorage.mutableString.rangeOfCharacter(from: .newlines, range: range)
            if lineBreak.length > 0, range.location > 0, hasCheckbox(at: range.location - 1) {
                range = NSRange(location: range.location - 1, length: range.length + 1)
            }
            if result.length > 0 {
                result.append(NSAttributedString(string: "\n"))
            }
            result.append(textStorage.attributedSubstring(from: range))
        }
        return result
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        let start = rangeForUserTextChange.location
        let isInChecklist = start != NSNotFound && hasCheckbox(at: lineStart(at: start))
        guard type == Self.noteTextType ? readNoteText(from: pboard) : super.readSelection(from: pboard, type: type)
        else { return false }

        // Lines pasted into a checklist become items too, unless they bring checkboxes of their own.
        if isInChecklist {
            let pasted = NSRange(location: start, length: max(selectedRange().location - start, 0))
            let newLines = lineStarts(in: pasted).dropFirst()
            if !newLines.contains(where: hasCheckbox) {
                insertCheckboxes(at: Array(newLines))
            }
        }
        return true
    }

    private func readNoteText(from pboard: NSPasteboard) -> Bool {
        guard let data = pboard.data(forType: Self.noteTextType),
            let clipping = try? JSONDecoder().decode(Clipping.self, from: data)
        else {
            return pboard.availableType(from: super.readablePasteboardTypes).map {
                super.readSelection(from: pboard, type: $0)
            } ?? false
        }

        let string = formatting.attributedString(
            text: clipping.text,
            styles: clipping.styles,
            fontRuns: clipping.fontRuns,
            checklist: clipping.checklist
        )
        let range = rangeForUserTextChange
        guard range.location != NSNotFound, let textStorage,
            shouldChangeText(in: range, replacementString: string.string)
        else { return false }
        textStorage.replaceCharacters(in: range, with: string)
        // Before `didChangeText`, which may still remove a checkbox pasted into the middle of a line.
        setSelectedRange(NSRange(location: range.location + string.length, length: 0))
        didChangeText()
        return true
    }

    // MARK: - Selecting

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        let adjusted = ranges.map { rangeAfterCheckbox($0.rangeValue) }
        // Only a lone range may be empty.
        let selected = adjusted.filter { $0.length > 0 }
        super.setSelectedRanges(
            (selected.isEmpty ? Array(adjusted.prefix(1)) : selected).map { NSValue(range: $0) },
            affinity: affinity,
            stillSelecting: stillSelectingFlag
        )
    }

    /// Moves the start of `range` to the right of the checkbox it's in front of, if any.
    private func rangeAfterCheckbox(_ range: NSRange) -> NSRange {
        guard hasCheckbox(at: range.location) else { return range }
        if isMovingByCharacter, range.location > 0, selectedRange().location == range.location + 1 {
            let previous = (string as NSString).rangeOfComposedCharacterSequence(at: range.location - 1)
            return NSRange(location: previous.location, length: range.length > 0 ? range.length + previous.length : 0)
        }
        return NSRange(location: range.location + 1, length: max(range.length - 1, 0))
    }

    override func doCommand(by selector: Selector) {
        isMovingByCharacter = Self.characterMoves.contains(selector)
        defer { isMovingByCharacter = false }
        super.doCommand(by: selector)
    }

    // MARK: - Editing

    /// Return starts a new checklist item, or, in an empty item, ends the checklist.
    override func insertNewline(_ sender: Any?) {
        let selection = selectedRange()
        let line = lineStart(at: selection.location)
        guard let checkbox = textStorage?.checkbox(at: line) else { return super.insertNewline(sender) }
        if selection.length == 0, isEmptyItem(at: line) {
            return removeCheckboxes(at: [line])
        }

        breakUndoCoalescing()  // So that undoing takes back the line and its checkbox together.
        super.insertNewline(sender)
        let newLine = lineStart(at: selectedRange().location)
        // At the start of an item, all of its text moved to the new line, so its check does too.
        let movesItem = selection == NSRange(location: line + 1, length: 0)
        if !hasCheckbox(at: newLine) {
            insertCheckboxes(at: [newLine], isChecked: movesItem && checkbox.isChecked)
        }
        if movesItem, checkbox.isChecked {
            setChecked(false, at: [line])
        }
    }

    /// At the start of a checklist item, deletes only the checkbox, like the Delete key does.
    override func deleteWordBackward(_ sender: Any?) {
        isAtStartOfItem ? deleteBackward(sender) : super.deleteWordBackward(sender)
    }

    /// Deletes the text of a checklist item before its checkbox.
    override func deleteToBeginningOfLine(_ sender: Any?) {
        let selection = selectedRange()
        guard selection.length == 0, !isAtStartOfItem, hasCheckbox(at: lineStart(at: selection.location)) else {
            return super.deleteToBeginningOfLine(sender)
        }
        moveToBeginningOfLineAndModifySelection(sender)
        deleteBackward(sender)
    }

    private var isAtStartOfItem: Bool {
        let selection = selectedRange()
        return selection.length == 0 && selection.location > 0 && hasCheckbox(at: selection.location - 1)
    }

    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        // An edit that leaves a stray checkbox gets an undo step of its own, which then also covers
        // removing the checkbox. Added to the step before, it would be undone separately.
        let joinsItem = affectedRanges.contains { hasCheckbox(at: $0.rangeValue.upperBound) }
        let bringsCheckbox = replacementStrings?.contains { $0.contains("\u{FFFC}") } ?? false
        if joinsItem || bringsCheckbox {
            breakUndoCoalescing()
        }
        return super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
    }

    override func didChangeText() {
        removeStrayCheckboxes()
        // Text being composed with an input method is left alone until it is committed.
        if let textStorage, !hasMarkedText() {
            formatting.formatLines(textStorage)
        }
        super.didChangeText()
    }

    // MARK: - Clicking checkboxes

    override func mouseDown(with event: NSEvent) {
        guard let location = checkboxLocation(for: event), let checkbox = textStorage?.checkbox(at: location) else {
            return super.mouseDown(with: event)
        }
        setChecked(!checkbox.isChecked, at: [location])
    }

    /// Notes float over other apps, so checking off an item takes one click even while another app
    /// is in use.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        event.flatMap(checkboxLocation(for:)) != nil || super.acceptsFirstMouse(for: event)
    }

    /// Shows a hand over a checkbox, because it can be clicked. Returns whether it did.
    private func showHandOverCheckbox(for event: NSEvent) -> Bool {
        if checkboxLocation(for: event) != nil {
            NSCursor.pointingHand.set()
            return true
        }
        // When text scrolls under a pointer that isn't moving, a text view would leave the hand.
        if NSCursor.current == .pointingHand {
            NSCursor.iBeam.set()
        }
        return false
    }

    override func cursorUpdate(with event: NSEvent) {
        if !showHandOverCheckbox(for: event) {
            super.cursorUpdate(with: event)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        if !showHandOverCheckbox(for: event) {
            super.mouseMoved(with: event)
        }
    }
}
