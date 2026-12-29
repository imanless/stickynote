import AppKit
import StickyNoteCore

/// Checklist items are lines that start with a `Checkbox`. Lines are identified by where they start.
extension NoteTextView {
    // MARK: - Commands

    /// Whether the selected lines are checklist items; mixed when only some of them are.
    var checklistState: NSControl.StateValue {
        let lines = selectedLines
        let items = lines.filter(hasCheckbox)
        guard !items.isEmpty else { return .off }
        return items.count == lines.count ? .on : .mixed
    }

    /// Whether all selected checklist items are checked, or `nil` if there are none.
    var areSelectedItemsChecked: Bool? {
        let checkboxes = selectedLines.compactMap { textStorage?.checkbox(at: $0) }
        return checkboxes.isEmpty ? nil : checkboxes.allSatisfy(\.isChecked)
    }

    /// Makes the selected lines checklist items, or plain text if all of them already are items.
    /// Can be undone.
    func toggleChecklist() {
        let lines = selectedLines
        let plainLines = lines.filter { !hasCheckbox(at: $0) }
        if plainLines.isEmpty {
            removeCheckboxes(at: lines)
        } else {
            insertCheckboxes(at: plainLines)
        }
        undoManager?.setActionName("Checklist")
    }

    /// Checks off the selected items, or unchecks them if all of them are checked. Can be undone.
    func toggleChecked() {
        guard let areChecked = areSelectedItemsChecked else { return }
        setChecked(!areChecked, at: selectedLines.filter(hasCheckbox))
    }

    func setChecked(_ isChecked: Bool, at lines: [Int]) {
        let ranges = lines.map { NSRange(location: $0, length: 1) }
        guard !ranges.isEmpty, let textStorage,
            shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: nil)
        else { return }

        textStorage.beginEditing()
        for range in ranges {
            guard let checkbox = textStorage.checkbox(at: range.location) else { continue }
            let replacement = Checkbox(isChecked: isChecked, font: checkbox.font)
            textStorage.addAttribute(.attachment, value: replacement, range: range)
        }
        textStorage.endEditing()
        didChangeText()
        undoManager?.setActionName(isChecked ? "Mark as Checked" : "Mark as Unchecked")
    }

    // MARK: - Adding and removing checkboxes

    func insertCheckboxes(at lines: [Int], isChecked: Bool = false) {
        let checkbox = formatting.checkbox(isChecked: isChecked, format: RichText.format(in: typingAttributes))
        replace(lines.map { NSRange(location: $0, length: 0) }, with: checkbox)
    }

    func removeCheckboxes(at locations: [Int]) {
        replace(locations.map { NSRange(location: $0, length: 1) }, with: NSAttributedString())
    }

    /// Removes checkboxes that ended up in the middle of a line, for example because the line was
    /// joined to the one above. Of several at the start of a line, the last one is kept, because it
    /// came with the text that follows.
    ///
    /// Also removes what is left of a checkbox in text that lost its attributes, such as a line
    /// deleted with ⌃K and put back with ⌃Y.
    func removeStrayCheckboxes() {
        // Undoing and redoing restore text that was already cleaned up.
        guard undoManager?.isUndoing != true, undoManager?.isRedoing != true else { return }
        var strays: [Int] = []
        var remaining = NSRange(location: 0, length: text.length)
        while case let found = text.range(of: "\u{FFFC}", options: .literal, range: remaining), found.length > 0 {
            let location = found.location
            if !hasCheckbox(at: location) || hasCheckbox(at: location + 1)
                || (lineStart(at: location)..<location).contains(where: { !hasCheckbox(at: $0) })
            {
                strays.append(location)
            }
            remaining = NSRange(found.upperBound..<text.length)
        }
        removeCheckboxes(at: strays)
    }

    /// Replaces each of `ranges` in one undoable step, keeping the same text selected.
    private func replace(_ ranges: [NSRange], with replacement: NSAttributedString) {
        guard !ranges.isEmpty, let textStorage,
            shouldChangeText(
                inRanges: ranges.map { NSValue(range: $0) },
                replacementStrings: ranges.map { _ in replacement.string }
            )
        else { return }

        let typingFormat = RichText.format(in: typingAttributes)
        let selection = selectedRange()
        func shifted(_ location: Int) -> Int {
            ranges.filter { $0.upperBound <= location }
                .reduce(location) { $0 + replacement.length - $1.length }
        }
        let start = shifted(selection.lowerBound)
        let end = shifted(selection.upperBound)

        textStorage.beginEditing()
        for range in ranges.reversed() {
            textStorage.replaceCharacters(in: range, with: replacement)
        }
        textStorage.endEditing()
        setSelectedRange(NSRange(location: start, length: end - start))
        typingAttributes = formatting.attributes(for: typingFormat)
        didChangeText()
    }

    // MARK: - Finding lines and checkboxes

    /// The view's text, without the copy of all of it that `string` makes.
    private var text: NSString {
        textStorage?.mutableString ?? ""
    }

    func hasCheckbox(at location: Int) -> Bool {
        textStorage?.checkbox(at: location) != nil
    }

    func isEmptyItem(at line: Int) -> Bool {
        var contentsEnd = 0
        text.getParagraphStart(
            nil,
            end: nil,
            contentsEnd: &contentsEnd,
            for: NSRange(location: line, length: 0)
        )
        return contentsEnd <= line + (hasCheckbox(at: line) ? 1 : 0)
    }

    func lineStart(at location: Int) -> Int {
        text.paragraphRange(for: NSRange(location: location, length: 0)).location
    }

    func lineStarts(in range: NSRange) -> [Int] {
        let end = text.paragraphRange(for: range).upperBound
        var starts = [lineStart(at: range.location)]
        while let last = starts.last {
            let next = text.paragraphRange(for: NSRange(location: last, length: 0)).upperBound
            guard next > last, next < end else { break }
            starts.append(next)
        }
        return starts
    }

    private var selectedLines: [Int] {
        Set(selectedRanges.flatMap { lineStarts(in: $0.rangeValue) }).sorted()
    }

    /// The checkbox under the mouse, if any.
    func checkboxLocation(for event: NSEvent) -> Int? {
        guard let window else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        let line = lineStart(at: characterIndexForInsertion(at: point))
        guard hasCheckbox(at: line) else { return nil }
        let screenRect = firstRect(forCharacterRange: NSRange(location: line, length: 1), actualRange: nil)
        let rect = convert(window.convertFromScreen(screenRect), from: nil)
        return rect.contains(point) ? line : nil
    }
}
