import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// Opens the shelf for the keyboard, or closes it. ⌃⇧3 by default.
    static let toggleShelf = Self("toggleShelf", initial: .init(.three, modifiers: [.control, .shift]))
}

@MainActor
enum ShelfShortcut {
    private static let movedKey = "toggleShelfMovedOffVisualIntelligence"

    /// macOS uses ⇧⌘6 for Visual Intelligence, so a shelf shortcut still set
    /// to it is moved to the default, once. A shortcut the person sets to
    /// ⇧⌘6 after that is left alone.
    static func moveOffVisualIntelligence() {
        guard !UserDefaults.standard.bool(forKey: movedKey) else { return }
        UserDefaults.standard.set(true, forKey: movedKey)
        if KeyboardShortcuts.getShortcut(for: .toggleShelf) == .init(.six, modifiers: [.command, .shift]) {
            KeyboardShortcuts.reset(.toggleShelf)
        }
    }
}
