import Foundation

/// The note in Apple's Notes app that a sticky note was last saved to.
public struct NotesCopy: Codable, Equatable, Sendable {
    /// Notes' own ID for the note. It only holds on this Mac.
    public var id: String
    /// When the note was last changed in Notes, as of that save.
    public var modifiedAt: Date

    public init(id: String, modifiedAt: Date) {
        self.id = id
        self.modifiedAt = modifiedAt
    }
}
