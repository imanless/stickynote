import Foundation
import StickyNoteCore
import Testing

@testable import StickyNote

/// Stands in for the Notes app: answers its events inside the test process.
private final class PretendNotes: NSObject, @unchecked Sendable {
    struct SavedNote {
        var html: String
        var modifiedAt: Date
        var isLocked = false
    }

    var notes: [String: SavedNote] = [:]
    var shownIDs: [String] = []
    var isControlAllowed = true
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override init() {
        super.init()
        for (eventClass, eventID) in [("core", "crel"), ("core", "getd"), ("core", "setd"), ("note", "show")] {
            NSAppleEventManager.shared().setEventHandler(
                self,
                andSelector: #selector(answer(_:reply:)),
                forEventClass: code(eventClass),
                andEventID: code(eventID)
            )
        }
    }

    func edit(_ id: String, html: String) {
        clock += 60
        notes[id]?.html = html
        notes[id]?.modifiedAt = clock
    }

    @objc private func answer(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        do {
            if let result = try result(of: event) {
                reply.setParam(result, forKeyword: keyDirectObject)
            }
        } catch {
            reply.setParam(NSAppleEventDescriptor(int32: Int32((error as NSError).code)), forKeyword: keyErrorNumber)
        }
    }

    private func result(of event: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor? {
        guard isControlAllowed else { throw failure(errAEEventNotPermitted) }
        let object = event.paramDescriptor(forKeyword: keyDirectObject)
        // A property is in its note, for example "body of note id 1".
        let note =
            object?.forKeyword(code("from"))?.forKeyword(code("seld")) == nil
            ? object : object?.forKeyword(code("from"))
        let id = note?.forKeyword(code("seld"))?.stringValue ?? ""

        switch event.eventID {
        case code("crel"):
            #expect(event.paramDescriptor(forKeyword: code("kocl"))?.typeCodeValue == code("note"))
            let id = "note-\(notes.count + 1)"
            let html = event.paramDescriptor(forKeyword: code("prdt"))?.forKeyword(code("body"))?.stringValue
            notes[id] = SavedNote(html: try #require(html), modifiedAt: clock)
            let note = NSAppleEventDescriptor.record()
            note.setDescriptor(NSAppleEventDescriptor(string: id), forKeyword: code("seld"))
            return note
        case code("getd"):
            #expect(object?.forKeyword(code("seld"))?.typeCodeValue == code("asmo"))
            guard let note = notes[id] else { throw failure(errAENoSuchObject) }
            return NSAppleEventDescriptor(date: note.modifiedAt)
        case code("setd"):
            #expect(object?.forKeyword(code("seld"))?.typeCodeValue == code("body"))
            guard notes[id]?.isLocked == false else { throw failure(errAEEventFailed) }
            edit(id, html: try #require(event.paramDescriptor(forKeyword: code("data"))?.stringValue))
            return nil
        default:
            shownIDs.append(id)
            return object
        }
    }

    private func failure(_ code: Int) -> NSError {
        NSError(domain: NSOSStatusErrorDomain, code: code)
    }

    private func code(_ letters: String) -> FourCharCode {
        letters.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}

/// Serialized, because the whole process shares one set of event handlers.
@Suite(.serialized)
struct NotesScriptingTests {
    private let notes = PretendNotes()
    private let scripting = NotesScripting(target: { .currentProcess() })

    private func save(
        _ html: String,
        to copy: NotesCopy?,
        answering choice: NotesScripting.ChangedNoteChoice? = nil
    ) async throws -> NotesCopy? {
        try await scripting.save(html, to: copy) {
            if choice == nil {
                Issue.record("Asked about changes")
            }
            return choice ?? .cancel
        }
    }

    @Test func firstSaveAddsANoteAndShowsIt() async throws {
        let copy = try #require(try await save("milk", to: nil))

        #expect(notes.notes.mapValues(\.html) == [copy.id: "milk"])
        #expect(notes.notes[copy.id]?.modifiedAt == copy.modifiedAt)
        #expect(notes.shownIDs == [copy.id])
    }

    @Test func savingAgainUpdatesTheSameNoteWithoutAsking() async throws {
        var copy = try #require(try await save("milk", to: nil))
        for html in ["milk, bread", "bread", "eggs"] {
            copy = try #require(try await save(html, to: copy))
            #expect(notes.notes.mapValues(\.html) == [copy.id: html])
        }
    }

    @Test func notesWithTheSameTextAreToldApart() async throws {
        let first = try #require(try await save("milk", to: nil))
        let second = try #require(try await save("milk", to: nil))
        try #require(first.id != second.id)

        _ = try await save("milk, bread", to: second)

        #expect(notes.notes.mapValues(\.html) == [first.id: "milk", second.id: "milk, bread"])
    }

    @Test func changedNoteIsReplacedOnlyIfTheUserSaysSo() async throws {
        let copy = try #require(try await save("milk", to: nil))
        notes.edit(copy.id, html: "milk, from the phone")

        #expect(try await save("eggs", to: copy, answering: .cancel) == nil)
        #expect(notes.notes.mapValues(\.html) == [copy.id: "milk, from the phone"])

        let added = try #require(try await save("eggs", to: copy, answering: .addNew))
        try #require(added.id != copy.id)
        #expect(notes.notes.mapValues(\.html) == [copy.id: "milk, from the phone", added.id: "eggs"])

        let replaced = try #require(try await save("bread", to: copy, answering: .replace))
        #expect(replaced.id == copy.id)
        #expect(notes.notes.mapValues(\.html) == [copy.id: "bread", added.id: "eggs"])
        // Now it's the version from here, so the next save doesn't ask.
        _ = try await save("ham", to: replaced)
    }

    @Test func deletedOrLockedNoteIsReplacedByANewOne() async throws {
        let deleted = try #require(try await save("milk", to: nil))
        notes.notes = ["other": .init(html: "something else", modifiedAt: .now)]
        let locked = try #require(try await save("milk", to: deleted))
        try #require(locked.id != deleted.id)

        notes.notes[locked.id]?.isLocked = true
        let new = try #require(try await save("eggs", to: locked))
        try #require(new.id != locked.id)
        #expect(notes.notes.mapValues(\.html) == ["other": "something else", locked.id: "milk", new.id: "eggs"])
    }

    @Test func withoutPermissionSavingFails() async throws {
        notes.isControlAllowed = false
        await #expect(throws: NSError(domain: NSOSStatusErrorDomain, code: errAEEventNotPermitted)) {
            try await save("milk", to: NotesCopy(id: "note-1", modifiedAt: .now))
        }
        #expect(notes.notes.isEmpty)
    }
}
