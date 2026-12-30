import Foundation
import StickyNoteCore

/// Adds and changes notes in Apple's Notes app with Apple events, the way AppleScript does.
/// The first time, macOS asks the user to let StickyNote control Notes. Without that, all fails.
struct NotesScripting: Sendable {
    enum ChangedNoteChoice {
        case replace, addNew, cancel
    }

    /// Who gets the events. Tests answer them in place of Notes.
    var target: @Sendable () -> NSAppleEventDescriptor = {
        NSAppleEventDescriptor(bundleIdentifier: AppleNotes.bundleIdentifier)
    }

    /// Saves `html` to `copy` and shows it in Notes. Makes a new note if there is no copy yet, or if
    /// it can't be changed because it was deleted or locked. Returns `nil` if the user cancels.
    ///
    /// Saving replaces the whole note, so `askAboutChanges` is called if it was changed in Notes.
    func save(
        _ html: String,
        to copy: NotesCopy?,
        askAboutChanges: @MainActor () async -> ChangedNoteChoice
    ) async throws -> NotesCopy? {
        if let copy, let modifiedAt = try? modificationDate(ofNote: copy.id) {
            let choice = modifiedAt == copy.modifiedAt ? .replace : await askAboutChanges()
            if choice == .cancel {
                return nil
            }
            if choice == .replace, (try? setBody(ofNote: copy.id, to: html)) != nil {
                return savedCopy(id: copy.id)
            }
        }
        return savedCopy(id: try makeNote(html: html))
    }

    private func savedCopy(id: String) -> NotesCopy {
        _ = try? show(id)
        // Without a date, the next save asks first.
        return NotesCopy(id: id, modifiedAt: (try? modificationDate(ofNote: id)) ?? .distantPast)
    }

    // MARK: - Events
    // The comments show the same thing as AppleScript.

    /// `make new note with properties {body:html}`
    private func makeNote(html: String) throws -> String {
        let properties = NSAppleEventDescriptor.record()
        properties.setDescriptor(NSAppleEventDescriptor(string: html), forKeyword: code("body"))
        let note = try send(
            code("core"),
            code("crel"),
            [code("kocl"): NSAppleEventDescriptor(typeCode: code("note")), code("prdt"): properties]
        )
        guard let id = note?.forKeyword(code("seld"))?.stringValue else {
            throw CocoaError(.coderInvalidValue)
        }
        return id
    }

    /// `get modification date of note id id`
    private func modificationDate(ofNote id: String) throws -> Date {
        let date = try send(code("core"), code("getd"), [keyDirectObject: property("asmo", ofNote: id)])
        guard let date = date?.dateValue else {
            throw CocoaError(.coderInvalidValue)
        }
        return date
    }

    /// `set body of note id id to html`
    private func setBody(ofNote id: String, to html: String) throws {
        _ = try send(
            code("core"),
            code("setd"),
            [keyDirectObject: property("body", ofNote: id), code("data"): NSAppleEventDescriptor(string: html)]
        )
    }

    /// `show note id id`
    private func show(_ id: String) throws {
        _ = try send(code("note"), code("show"), [keyDirectObject: note(id)])
    }

    private func note(_ id: String) -> NSAppleEventDescriptor {
        object(code("note"), form: code("ID  "), key: NSAppleEventDescriptor(string: id), in: .null())
    }

    private func property(_ property: String, ofNote id: String) -> NSAppleEventDescriptor {
        object(
            code("prop"),
            form: code("prop"),
            key: NSAppleEventDescriptor(typeCode: code(property)),
            in: note(id)
        )
    }

    private func object(
        _ type: OSType,
        form: OSType,
        key: NSAppleEventDescriptor,
        in container: NSAppleEventDescriptor
    ) -> NSAppleEventDescriptor {
        let object = NSAppleEventDescriptor.record()
        object.setDescriptor(NSAppleEventDescriptor(typeCode: type), forKeyword: code("want"))
        object.setDescriptor(NSAppleEventDescriptor(enumCode: form), forKeyword: code("form"))
        object.setDescriptor(key, forKeyword: code("seld"))
        object.setDescriptor(container, forKeyword: code("from"))
        return object.coerce(toDescriptorType: code("obj ")) ?? object
    }

    /// Sends an event and waits for its result. Blocks, so this isn't for the main thread.
    private func send(
        _ eventClass: AEEventClass,
        _ eventID: AEEventID,
        _ parameters: [AEKeyword: NSAppleEventDescriptor]
    ) throws -> NSAppleEventDescriptor? {
        let event = NSAppleEventDescriptor(
            eventClass: eventClass,
            eventID: eventID,
            targetDescriptor: target(),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        for (keyword, value) in parameters {
            event.setParam(value, forKeyword: keyword)
        }
        let reply = try event.sendEvent(options: .waitForReply, timeout: NSAppleEventTimeOutDefault)
        if let error = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, error != 0 {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(error))
        }
        return reply.paramDescriptor(forKeyword: keyDirectObject)
    }

    /// The number behind a four-letter code from the scripting dictionary.
    private func code(_ letters: String) -> FourCharCode {
        letters.utf8.reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}
