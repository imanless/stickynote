import Foundation

/// A line of a note's text that is a checklist item. The checkbox itself isn't in the text.
public struct ChecklistItem: Codable, Equatable, Sendable {
    /// Where the line starts, in UTF-16 code units like `StyleRun`'s.
    public var location: Int
    public var isChecked: Bool

    public init(location: Int, isChecked: Bool = false) {
        self.location = location
        self.isChecked = isChecked
    }

    /// Drops items that aren't at the start of a line, keeps the last of several, and sorts by location.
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
