import AppKit
import StickyNoteCore
import Testing

@testable import StickyNote

@MainActor
struct AppleNotesTests {
    private func html(
        _ text: String,
        styles: [StyleRun] = [],
        checklist: [ChecklistItem] = []
    ) -> String {
        AppleNotes.html(
            for: RichText(font: .standard).attributedString(text: text, styles: styles, checklist: checklist)
        )
    }

    @Test func checklistItemsBecomeListsWithACheckMark() {
        let html = html(
            "Shop\nmilk\nbread\neggs",
            checklist: [
                ChecklistItem(location: 5, isChecked: false),
                ChecklistItem(location: 10, isChecked: true),
                ChecklistItem(location: 16, isChecked: true),
            ]
        )
        #expect(
            html == """
                <div style="white-space: pre-wrap"><div>Shop</div>\
                <ul style="list-style-type: check"><li>milk</li></ul>\
                <ul style="list-style-type: check"><li style="text-decoration: line-through">bread</li></ul>\
                <ul style="list-style-type: check"><li style="text-decoration: line-through">eggs</li></ul></div>
                """
        )
    }

    @Test func stylesBecomeTags() {
        let html = html(
            "one two",
            styles: [
                StyleRun(style: .bold, location: 0, length: 3),
                StyleRun(style: .italic, location: 0, length: 3),
                StyleRun(style: .strikethrough, location: 4, length: 3),
            ]
        )
        #expect(html.contains("<div><i><b>one</b></i> <s>two</s></div>"))
    }

    /// Notes would take the item for a checked one.
    @Test func strikethroughIsLeftOutOfItems() {
        let html = html(
            "milk",
            styles: [StyleRun(style: .strikethrough, location: 0, length: 4)],
            checklist: [ChecklistItem(location: 0, isChecked: false)]
        )
        #expect(html.contains("<li>milk</li>"))
    }

    /// Notes would take the word for a bullet and remove it.
    @Test func wordBetweenTabsIsKeptInItems() {
        let html = html("\tmilk\t2", checklist: [ChecklistItem(location: 0, isChecked: false)])
        #expect(html.contains("<li> \tmilk\t2</li>"))
    }

    @Test func textIsNotTakenForHTMLAndKeepsItsEmptyLines() {
        #expect(html("<b> & co\n\nend").contains("<div>&lt;b&gt; &amp; co</div><div><br></div><div>end</div>"))
    }
}
