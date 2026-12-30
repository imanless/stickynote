import Foundation
import StickyNoteCore
import Testing

struct StyleRunTests {
    @Test func overlappingAndTouchingRunsOfOneStyleAreMerged() {
        let runs = [
            StyleRun(style: .bold, location: 0, length: 4),
            StyleRun(style: .bold, location: 2, length: 4),  // overlaps
            StyleRun(style: .bold, location: 6, length: 2),  // touches
        ]
        #expect(StyleRun.normalized(runs, textLength: 20) == [StyleRun(style: .bold, location: 0, length: 8)])
    }

    @Test func runsOfDifferentStylesStaySeparate() {
        let runs = [
            StyleRun(style: .italic, location: 0, length: 5),
            StyleRun(style: .bold, location: 0, length: 5),
        ]
        #expect(
            StyleRun.normalized(runs, textLength: 5) == [
                StyleRun(style: .bold, location: 0, length: 5),
                StyleRun(style: .italic, location: 0, length: 5),
            ]
        )
    }

    @Test func separatedRunsAreNotMerged() {
        let runs = [
            StyleRun(style: .underline, location: 6, length: 2),
            StyleRun(style: .underline, location: 0, length: 2),
        ]
        #expect(
            StyleRun.normalized(runs, textLength: 10) == [
                StyleRun(style: .underline, location: 0, length: 2),
                StyleRun(style: .underline, location: 6, length: 2),
            ]
        )
    }

    @Test func runsAreClampedToTheText() {
        let runs = [
            StyleRun(style: .bold, location: 3, length: 100),
            StyleRun(style: .italic, location: -5, length: 2),
        ]
        #expect(
            StyleRun.normalized(runs, textLength: 5) == [
                StyleRun(style: .bold, location: 3, length: 2),
                StyleRun(style: .italic, location: 0, length: 2),
            ]
        )
    }

    @Test func emptyAndOutOfRangeRunsAreDropped() {
        let runs = [
            StyleRun(style: .bold, location: 2, length: 0),
            StyleRun(style: .italic, location: 10, length: 3),
            StyleRun(style: .underline, location: 1, length: -4),
        ]
        #expect(StyleRun.normalized(runs, textLength: 5).isEmpty)
    }
}

struct NoteDecodingTests {
    private func decodeNote(
        styles stylesJSON: String? = nil,
        font fontJSON: String? = nil,
        fontRuns fontRunsJSON: String? = nil,
        checklist checklistJSON: String? = nil,
        notesCopy notesCopyJSON: String? = nil
    ) throws -> Note {
        let stylesField = stylesJSON.map { #""styles": \#($0),"# } ?? ""
        let fontField = fontJSON.map { #""font": \#($0),"# } ?? ""
        let fontRunsField = fontRunsJSON.map { #""fontRuns": \#($0),"# } ?? ""
        let checklistField = checklistJSON.map { #""checklist": \#($0),"# } ?? ""
        let notesCopyField = notesCopyJSON.map { #""notesCopy": \#($0),"# } ?? ""
        let json = """
            {
              "id": "11111111-1111-1111-1111-111111111111",
              "text": "Hello world",
              \(stylesField)
              \(fontField)
              \(fontRunsField)
              \(checklistField)
              \(notesCopyField)
              "color": "yellow",
              "frame": {"x": 0, "y": 0, "width": 200, "height": 200},
              "isPinned": false,
              "createdAt": "2026-10-16T08:00:00Z",
              "modifiedAt": "2026-10-16T08:00:00Z"
            }
            """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Note.self, from: Data(json.utf8))
    }

    @Test func noteSavedBeforeFormattingExistedHasNoStyles() throws {
        let note = try decodeNote(styles: nil)
        #expect(note.text == "Hello world")
        #expect(note.styles.isEmpty)
    }

    @Test func unknownStylesAreSkippedAndKnownOnesKept() throws {
        let note = try decodeNote(
            styles: """
                [
                  {"style": "bold", "location": 0, "length": 5},
                  {"style": "sparkles", "location": 6, "length": 5}
                ]
                """
        )
        #expect(note.styles == [StyleRun(style: .bold, location: 0, length: 5)])
    }

    @Test func noteSavedBeforePerNoteFontsUsesTheDefault() throws {
        #expect(try decodeNote().font == FontOverride())
    }

    @Test func noteFontIsRead() throws {
        let note = try decodeNote(font: #"{"family": "Menlo", "size": 18}"#)
        #expect(note.font == FontOverride(family: "Menlo", size: 18))
    }

    @Test func noteSavedBeforeFontsForPartsOfTheTextHasNone() throws {
        #expect(try decodeNote().fontRuns.isEmpty)
    }

    @Test func unreadableFontRunsAreSkippedAndReadableOnesKept() throws {
        let note = try decodeNote(
            fontRuns: """
                [
                  {"font": {"family": "Menlo"}, "location": 0, "length": 5},
                  {"font": {"size": "huge"}, "location": 6, "length": 5}
                ]
                """
        )
        #expect(note.fontRuns == [FontRun(font: FontOverride(family: "Menlo"), location: 0, length: 5)])
    }

    @Test func noteSavedBeforeChecklistsHasNone() throws {
        #expect(try decodeNote().checklist.isEmpty)
    }

    @Test func unreadableChecklistItemsAreSkippedAndReadableOnesKept() throws {
        let note = try decodeNote(checklist: #"[{"location": 0, "isChecked": true}, {"location": "first"}]"#)
        #expect(note.checklist == [ChecklistItem(location: 0, isChecked: true)])
    }

    @Test func missingOrUnreadableNotesCopyIsIgnored() throws {
        #expect(try decodeNote().notesCopy == nil)
        #expect(try decodeNote(notesCopy: #"{"id": 5}"#).notesCopy == nil)
    }

    @Test func unreadableFontFallsBackToTheDefaultAndKeepsTheNote() throws {
        let note = try decodeNote(font: #"{"size": "huge"}"#)
        #expect(note.text == "Hello world")
        #expect(note.font == FontOverride())
    }
}
