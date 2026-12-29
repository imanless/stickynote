import Foundation

/// A line of a note's text that is a checklist item.
///
/// `location` is where the line starts, in UTF-16 code units like `StyleRun`'s. The checkbox isn't
/// part of the text, so an empty item on the last line is located at the end of the text.
public struct ChecklistItem: Codable, Equatable, Sendable {
    public var location: Int
    public var isChecked: Bool

    public init(location: Int, isChecked: Bool = false) {
        self.location = location
        self.isChecked = isChecked
    }

    /// Cleans up items so they are safe to apply to `text`: drops items that aren't at the start
    /// of a line, and keeps the last one when a line has several. Sorted by location, so saved
    /// files are stable.
    public static func normalized(_ items: [ChecklistItem], text: String) -> [ChecklistItem] {
        let text = text as NSString
        var isCheckedByLocation: [Int: Bool] = [:]
        for item in items where (0...text.length).contains(item.location) {
            let line = text.paragraphRange(for: NSRange(location: item.location, length: 0))
            if line.location == item.location {
                isCheckedByLocation[item.location] = item.isChecked
            }
        }
        return isCheckedByLocation.sorted { $0.key < $1.key }
            .map { ChecklistItem(location: $0.key, isChecked: $0.value) }
    }
}
