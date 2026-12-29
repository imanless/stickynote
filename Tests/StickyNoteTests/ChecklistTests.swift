import AppKit
import StickyNoteCore
import Testing

@testable import StickyNote

/// An open note, written as a drawing: "○" and "✓" are checkboxes, and "|" is the insertion point,
/// or, used twice, the start and end of the selection.
@MainActor
private struct OpenNote {
    let model: NoteModel
    let controller: NoteWindowController
    let textView: NoteTextView

    init(_ drawing: String) throws {
        var text = ""
        var checklist: [ChecklistItem] = []
        var selection: [Int] = []
        for character in drawing {
            switch character {
            case "○", "✓": checklist.append(ChecklistItem(location: text.utf16.count, isChecked: character == "✓"))
            case "|": selection.append(text.utf16.count + checklist.count)
            default: text.append(character)
            }
        }

        let frame = NoteFrame(x: 0, y: 0, width: 260, height: 240)
        model = NoteModel(note: Note(text: text, checklist: checklist, frame: frame))
        // Only read from, so nothing is saved.
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: "StickyNoteTests-\(UUID())")))
        controller = NoteWindowController(model: model, settings: settings)
        textView = try #require(controller.window?.firstResponder as? NoteTextView)
        controller.window?.contentView?.layoutSubtreeIfNeeded()  // Gives the text a place to be clicked.
        let start = selection.first ?? 0
        textView.setSelectedRange(NSRange(location: start, length: (selection.last ?? start) - start))
    }

    var drawing: String {
        let drawing = NSMutableString(string: textView.string)
        let string = textView.attributedString()
        for location in RichText.checkboxLocations(in: string) {
            let symbol = string.checkbox(at: location)?.isChecked == true ? "✓" : "○"
            drawing.replaceCharacters(in: NSRange(location: location, length: 1), with: symbol)
        }
        let selection = textView.selectedRange()
        if selection.length > 0 {
            drawing.insert("|", at: selection.upperBound)
        }
        drawing.insert("|", at: selection.location)
        return drawing as String
    }

    func press(_ command: Selector) {
        textView.doCommand(by: command)
    }

    func type(_ text: String) {
        textView.insertText(text, replacementRange: textView.selectedRange())
    }

    /// A mouse event in the middle of the character at `location`.
    func mouseEvent(_ type: NSEvent.EventType, at location: Int) throws -> NSEvent {
        let window = try #require(controller.window)
        let rect = textView.firstRect(forCharacterRange: NSRange(location: location, length: 1), actualRange: nil)
        return try #require(
            NSEvent.mouseEvent(
                with: type,
                location: window.convertPoint(fromScreen: NSPoint(x: rect.midX, y: rect.midY)),
                modifierFlags: [],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            )
        )
    }

    /// Clicks the middle of the character at `location`.
    func click(at location: Int) throws {
        let event = try mouseEvent(.leftMouseDown, at: location)
        // Required, because a click that misses would wait for the mouse button to be released.
        try #require(textView.acceptsFirstMouse(for: event))
        textView.mouseDown(with: event)
    }

    /// Ends the current undo step, as happens after each key press or click in the app.
    func endUndoStep() {
        RunLoop.main.run(until: Date())
    }
}

@MainActor
struct ChecklistTests {
    private typealias Commands = NSStandardKeyBindingResponding

    @Test func selectedLinesBecomeItemsAndPlainTextAgain() throws {
        let note = try OpenNote("Shop\nmi|lk\neg|gs")
        #expect(note.textView.checklistState == .off)

        note.controller.toggleChecklist(nil)
        #expect(note.drawing == "Shop\n○mi|lk\n○eg|gs")
        #expect(note.textView.checklistState == .on)
        #expect(note.model.note.text == "Shop\nmilk\neggs")
        #expect(note.model.note.checklist == [ChecklistItem(location: 5), ChecklistItem(location: 10)])

        note.controller.toggleChecklist(nil)
        #expect(note.drawing == "Shop\nmi|lk\neg|gs")
        #expect(note.model.note.checklist.isEmpty)
    }

    @Test func partlyConvertedSelectionBecomesAllItemsAndKeepsChecks() throws {
        let note = try OpenNote("✓mi|lk\neggs|")
        #expect(note.textView.checklistState == .mixed)
        note.controller.toggleChecklist(nil)
        #expect(note.drawing == "✓mi|lk\n○eggs|")
    }

    @Test func checklistCanBeStartedInAnEmptyNote() throws {
        let note = try OpenNote("|")
        note.controller.toggleChecklist(nil)
        #expect(note.drawing == "○|")
        note.type("milk")
        #expect(note.drawing == "○milk|")
        #expect(note.model.note.text == "milk")
        #expect(note.model.note.checklist == [ChecklistItem(location: 0)])
    }

    @Test(arguments: [
        ("✓milk|", "✓milk\n○|"),
        ("○mi|lk", "○mi\n○|lk"),
        ("✓mi|lk", "✓mi\n○|lk"),
        ("○milk\n○|", "○milk\n|"),  // Return in an empty item ends the checklist.
        ("○milk\n○|\neggs", "○milk\n|\neggs"),
        ("✓|milk", "○\n✓|milk"),
        ("milk|", "milk\n|"),
        ("○mi|lk\n○eg|gs", "○mi\n○|gs"),
        ("✓|milk\n○eg|gs", "✓\n○|gs"),
    ])
    func returnKey(before: String, after: String) throws {
        let note = try OpenNote(before)
        note.press(#selector(Commands.insertNewline(_:)))
        #expect(note.drawing == after)
    }

    @Test(arguments: [
        // At the start of an item, only its checkbox is deleted.
        ("○milk\n○|eggs", #selector(Commands.deleteBackward(_:)), "○milk\n|eggs"),
        ("○milk\n○|eggs", #selector(Commands.deleteWordBackward(_:)), "○milk\n|eggs"),
        ("○milk\n○|eggs", #selector(Commands.deleteToBeginningOfLine(_:)), "○milk\n|eggs"),
        ("○|", #selector(Commands.deleteBackward(_:)), "|"),
        // The checkbox stays when the text before the insertion point is deleted.
        ("○milk and| eggs", #selector(Commands.deleteToBeginningOfLine(_:)), "○| eggs"),
        // Joining two lines keeps the checkbox of the first...
        ("○milk|\n✓eggs", #selector(Commands.deleteForward(_:)), "○milk|eggs"),
        ("milk|\n✓eggs", #selector(Commands.deleteForward(_:)), "milk|eggs"),
        ("○mi|lk\n✓eg|gs", #selector(Commands.deleteBackward(_:)), "○mi|gs"),
        // ...unless all of its text is deleted.
        ("✓|milk\n|○eggs", #selector(Commands.deleteBackward(_:)), "○|eggs"),
    ])
    func deleting(before: String, command: Selector, after: String) throws {
        let note = try OpenNote(before)
        note.press(command)
        #expect(note.drawing == after)
    }

    @Test(arguments: [
        ("○milk\n○|eggs", #selector(Commands.moveLeft(_:)), "○milk|\n○eggs"),
        ("○milk|\n○eggs", #selector(Commands.moveRight(_:)), "○milk\n○|eggs"),
        ("○|milk", #selector(Commands.moveLeft(_:)), "○|milk"),
        ("○milk\n○eg|gs", #selector(Commands.moveToLeftEndOfLine(_:)), "○milk\n○|eggs"),
        ("○milk\n○|eggs", #selector(Commands.moveToLeftEndOfLine(_:)), "○milk\n○|eggs"),
        ("○milk\n○|eggs", #selector(Commands.moveLeftAndModifySelection(_:)), "○milk|\n○|eggs"),
        ("○milk\n○eg|gs", #selector(Commands.moveToLeftEndOfLineAndModifySelection(_:)), "○milk\n○|eg|gs"),
        ("○mi|lk", #selector(NSResponder.selectAll(_:)), "○|milk|"),
    ])
    func insertionPointStaysAfterTheCheckbox(before: String, command: Selector, after: String) throws {
        let note = try OpenNote(before)
        note.press(command)
        #expect(note.drawing == after)
    }

    @Test func clickingACheckboxChecksItOff() throws {
        let note = try OpenNote("○milk\n○eg|gs")

        try note.click(at: 0)
        #expect(note.drawing == "✓milk\n○eg|gs")
        #expect(note.model.note.checklist.map(\.isChecked) == [true, false])

        try note.click(at: 0)
        #expect(note.drawing == "○milk\n○eg|gs")
    }

    @Test func pointerIsAHandOnlyOverCheckboxes() throws {
        let note = try OpenNote("○tea\n✓eggs")
        for (location, pointer) in [(0, NSCursor.pointingHand), (2, .iBeam), (5, .pointingHand), (6, .iBeam)] {
            note.textView.mouseMoved(with: try note.mouseEvent(.mouseMoved, at: location))
            #expect(NSCursor.current == pointer)
        }
    }

    @Test func checkedItemsAreDimmed() throws {
        let note = try OpenNote("○milk\n○eggs|")
        func color(at location: Int) -> NSColor? {
            note.textView.textStorage?.attribute(.foregroundColor, at: location, effectiveRange: nil) as? NSColor
        }

        note.controller.toggleChecked(nil)
        #expect(color(at: 1) == .textColor)
        #expect(color(at: 7) == .secondaryLabelColor)
        note.type(" (12)")
        #expect(color(at: 14) == .secondaryLabelColor)

        note.controller.toggleChecked(nil)
        #expect(color(at: 7) == .textColor)
    }

    @Test func textJoinedToAPlainLineIsNoLongerDimmed() throws {
        let note = try OpenNote("mi|lk\n✓eg|gs")
        note.press(#selector(Commands.deleteBackward(_:)))
        #expect(note.drawing == "mi|gs")

        let string = note.textView.attributedString()
        var range = NSRange()
        #expect(string.attribute(.foregroundColor, at: 0, effectiveRange: &range) as? NSColor == .textColor)
        #expect(range.length == string.length)
        #expect(string.attribute(.paragraphStyle, at: 2, effectiveRange: nil) == nil)
    }

    @Test func menuItemsShowTheStateOfTheSelectedLines() throws {
        let note = try OpenNote("Shop|\n✓milk")
        let checklist = ChecklistMenu.checklistItem(target: note.controller)
        let checked = ChecklistMenu.checkedItem(target: note.controller)

        _ = note.controller.validateMenuItem(checklist)
        #expect(checklist.state == .off)
        #expect(!note.controller.validateMenuItem(checked))

        note.textView.setSelectedRange(NSRange(location: 7, length: 0))
        _ = note.controller.validateMenuItem(checklist)
        #expect(checklist.state == .on)
        #expect(note.controller.validateMenuItem(checked))
        #expect(checked.title == "Mark as Unchecked")
    }

    @Test func everyChangeCanBeUndoneAndRedone() throws {
        let note = try OpenNote("milk|")
        let undoManager = try #require(note.textView.undoManager)
        // What is on screen, and what is saved.
        func state() -> [String] {
            [note.drawing.filter { $0 != "|" }, note.model.note.text, "\(note.model.note.checklist)"]
        }
        var states = [state()]
        func step(_ change: () throws -> Void) rethrows {
            try change()
            note.endUndoStep()
            states.append(state())
        }

        step { note.controller.toggleChecklist(nil) }
        step { note.press(#selector(Commands.insertNewline(_:))) }
        step { note.type("eggs") }
        try step { try note.click(at: 0) }
        step { note.press(#selector(Commands.insertNewline(_:))) }
        step { note.press(#selector(Commands.insertNewline(_:))) }
        #expect(note.drawing == "✓milk\n○eggs\n|")

        for earlier in states.dropLast().reversed() {
            undoManager.undo()
            #expect(state() == earlier)
        }
        for later in states.dropFirst() {
            undoManager.redo()
            #expect(state() == later)
        }
    }

    @Test func joiningLinesIsUndoneInOneStep() throws {
        let note = try OpenNote("○milk|x\n✓eggs")
        // Forward deletes in a row share an undo step, up to the one that joins the lines.
        note.press(#selector(Commands.deleteForward(_:)))
        note.endUndoStep()
        note.press(#selector(Commands.deleteForward(_:)))
        note.endUndoStep()
        #expect(note.drawing == "○milk|eggs")

        note.textView.undoManager?.undo()
        #expect(note.drawing.filter { $0 != "|" } == "○milk\n✓eggs")
    }

    @Test func textPutBackWithYankLeavesNoTraceOfItsCheckbox() throws {
        let note = try OpenNote("○|milk\n○eggs|")
        note.press(#selector(Commands.deleteToBeginningOfParagraph(_:)))
        note.press(#selector(Commands.yank(_:)))
        #expect(!note.model.note.text.contains("\u{FFFC}"))
        #expect(RichText.checkboxLocations(in: note.textView.attributedString()).count == 1)
    }

    @Test func formattingSkipsCheckboxes() throws {
        let note = try OpenNote("○|milk\n○eggs|")
        note.textView.toggle(.underline, using: note.textView.formatting)
        #expect(note.textView.selectionHas(.underline))
        #expect(note.model.note.styles == [StyleRun(style: .underline, location: 0, length: 9)])
        #expect(note.textView.textStorage?.attribute(.underlineStyle, at: 6, effectiveRange: nil) == nil)

        note.textView.toggle(.underline, using: note.textView.formatting)
        #expect(note.model.note.styles.isEmpty)
    }

    @Test func checkboxMatchesTheSizeOfItsText() throws {
        let note = try OpenNote("○|milk|")
        let before = try #require(note.textView.textStorage?.checkbox(at: 0)).bounds.height

        note.textView.changeFont(using: note.textView.formatting, actionName: "Text Size") { $0.size = 28 }
        #expect(try #require(note.textView.textStorage?.checkbox(at: 0)).bounds.height > before * 1.5)

        note.model.font.size = 48  // The text keeps its own size.
        #expect(note.drawing == "○|milk|")
        #expect(note.textView.textStorage?.checkbox(at: 0)?.font.pointSize == 28)
    }

    // MARK: - Copying and pasting

    private func withPasteboard(_ body: (NSPasteboard) throws -> Void) rethrows {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("StickyNoteTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        try body(pasteboard)
    }

    @Test func copiedChecklistStaysAChecklistInAnotherNote() throws {
        try withPasteboard { pasteboard in
            let source = try OpenNote("○|milk\n✓eggs|")
            #expect(source.textView.writeSelection(to: pasteboard, types: source.textView.writablePasteboardTypes))

            let destination = try OpenNote("Shop\n|")
            #expect(destination.textView.readSelection(from: pasteboard))
            #expect(destination.drawing == "Shop\n○milk\n✓eggs|")

            let inAnItem = try OpenNote("○|")
            #expect(inAnItem.textView.readSelection(from: pasteboard))
            #expect(inAnItem.drawing == "○milk\n✓eggs|")

            let inText = try OpenNote("Buy |")
            #expect(inText.textView.readSelection(from: pasteboard))
            #expect(inText.drawing == "Buy milk\n✓eggs|")
        }
    }

    @Test func otherAppsGetCheckboxesAsText() throws {
        try withPasteboard { pasteboard in
            let note = try OpenNote("|Shop\n○milk\n✓eggs|")
            #expect(note.textView.writeSelection(to: pasteboard, types: note.textView.writablePasteboardTypes))

            #expect(pasteboard.string(forType: .string) == "Shop\n- [ ] milk\n- [x] eggs")
            let rtf = try #require(pasteboard.data(forType: .rtf))
            #expect(NSAttributedString(rtf: rtf, documentAttributes: nil)?.string == "Shop\n- [ ] milk\n- [x] eggs")
        }
    }

    @Test func linesPastedIntoAChecklistBecomeItems() throws {
        try withPasteboard { pasteboard in
            pasteboard.declareTypes([.string], owner: nil)
            pasteboard.setString("milk\neggs\nbread", forType: .string)

            let checklist = try OpenNote("○|")
            #expect(checklist.textView.readSelection(from: pasteboard, type: .string))
            #expect(checklist.drawing == "○milk\n○eggs\n○bread|")

            let text = try OpenNote("|")
            #expect(text.textView.readSelection(from: pasteboard, type: .string))
            #expect(text.drawing == "milk\neggs\nbread|")
        }
    }
}
