import AppKit

/// The checklist commands, named as in Apple's Notes app. With no `target`, they act on the frontmost note.
@MainActor
enum ChecklistMenu {
    static func checklistItem(target: AnyObject? = nil) -> NSMenuItem {
        item("Checklist", action: #selector(NoteWindowController.toggleChecklist(_:)), key: "l", target: target)
    }

    /// Becomes "Mark as Unchecked" when the selected items are checked.
    static func checkedItem() -> NSMenuItem {
        item("Mark as Checked", action: #selector(NoteWindowController.toggleChecked(_:)), key: "u")
    }

    private static func item(_ title: String, action: Selector, key: String, target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = target
        return item
    }
}
