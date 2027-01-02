import AppKit
import Carbon.HIToolbox

/// Typing that starts before the summon shortcut is fully released. Press ⌘Space and then `s` quickly
/// and the `s` arrives as ⌘S, which the launcher would drop. For a moment after a summon, a letter or
/// digit pressed with the shortcut's modifiers still held since then is typed instead.
struct SummonTyping {
    /// Long enough for fingers still leaving the shortcut, short enough that holding ⌘ for ⌘K still works.
    static let window: TimeInterval = 0.5
    static let tracked: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    private let modifiers: NSEvent.ModifierFlags
    private let started: TimeInterval

    /// Nil when no modifier is held, since then every key already arrives as typed.
    init?(held: NSEvent.ModifierFlags, at time: TimeInterval) {
        modifiers = held.intersection(Self.tracked)
        started = time
        guard !modifiers.isDisjoint(with: [.command, .control, .option]) else { return nil }
    }

    /// Whether the shortcut's modifiers are all still down. Once one comes up, pressing it again is a
    /// shortcut of its own.
    func stillHeld(_ flags: NSEvent.ModifierFlags) -> Bool { flags.isSuperset(of: modifiers) }

    /// The plain key press this event was meant as, or nil to handle the event as it is. ⌘V always
    /// pastes, because pasting into the launcher straight after summoning it is a habit of its own.
    func typed(_ event: NSEvent) -> NSEvent? {
        guard event.type == .keyDown, !event.isARepeat, event.timestamp - started <= Self.window,
              event.modifierFlags.intersection(Self.tracked) == modifiers,
              !(modifiers.contains(.command) && Int(event.keyCode) == kVK_ANSI_V),
              let text = event.characters(byApplyingModifiers: []), text.count == 1, text.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return NSEvent.keyEvent(with: .keyDown, location: event.locationInWindow, modifierFlags: [], timestamp: event.timestamp, windowNumber: event.windowNumber,
                                context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: event.keyCode)
    }
}
