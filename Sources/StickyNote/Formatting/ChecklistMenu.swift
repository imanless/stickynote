import AppKit

/// The checklist commands, with the names and shortcuts they have in Apple's Notes app.
///
/// With no `target`, they act on the frontmost note.
@MainActor
enum ChecklistMenu {
    static func checklistItem(target: AnyObject? = nil) -> NSMenuItem {
        item("Checklist", action: #selector(NoteWindowController.toggleChecklist(_:)), key: "l", target: target)
    }

    /// Its title changes to "Mark as Unchecked" when the selected items are checked.
    static func checkedItem(target: AnyObject? = nil) -> NSMenuItem {
        item("Mark as Checked", action: #selector(NoteWindowController.toggleChecked(_:)), key: "u", target: target)
    }

    private static func item(_ title: String, action: Selector, key: String, target: AnyObject?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = target
        return item
    }
}
