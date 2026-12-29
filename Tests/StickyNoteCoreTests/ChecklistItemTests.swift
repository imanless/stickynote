import StickyNoteCore
import Testing

struct ChecklistItemTests {
    @Test func itemsAreSortedByLocation() {
        let items = [ChecklistItem(location: 5, isChecked: true), ChecklistItem(location: 0)]
        #expect(ChecklistItem.normalized(items, text: "milk\neggs") == items.reversed())
    }

    @Test func itemsNotAtTheStartOfALineAreDropped() {
        let items = [-1, 2, 4, 9, 100].map { ChecklistItem(location: $0) }
        #expect(ChecklistItem.normalized(items, text: "milk\neggs").isEmpty)
    }

    @Test(arguments: [("", 0), ("milk\n", 5)])
    func emptyLastLineCanBeAnItem(text: String, location: Int) {
        let items = [ChecklistItem(location: location)]
        #expect(ChecklistItem.normalized(items, text: text) == items)
    }

    @Test func lastOfSeveralItemsForALineIsKept() {
        let items = [ChecklistItem(location: 0), ChecklistItem(location: 0, isChecked: true)]
        #expect(ChecklistItem.normalized(items, text: "milk") == [ChecklistItem(location: 0, isChecked: true)])
    }

    @Test func windowsLineBreakIsNotSplit() {
        let items = [ChecklistItem(location: 5), ChecklistItem(location: 6)]
        #expect(ChecklistItem.normalized(items, text: "milk\r\neggs") == [ChecklistItem(location: 6)])
    }
}
