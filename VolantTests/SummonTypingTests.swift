import AppKit
import XCTest
@testable import Volant

/// Which keys count as typing while the summon shortcut's modifiers are still down.
final class SummonTypingTests: XCTestCase {
    private func press(_ text: String, code: UInt16, _ flags: NSEvent.ModifierFlags, at time: TimeInterval, repeats: Bool = false) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: time, windowNumber: 0, context: nil,
                                       characters: text, charactersIgnoringModifiers: text, isARepeat: repeats, keyCode: code))
    }

    func testALetterWithTheShortcutStillHeldIsTyped() throws {
        let typing = try XCTUnwrap(SummonTyping(held: .command, at: 10))
        let plain = try XCTUnwrap(typing.typed(press("s", code: 1, .command, at: 10.1)))
        XCTAssertEqual(plain.characters, "s")
        XCTAssertEqual(plain.keyCode, 1)
        XCTAssertTrue(plain.modifierFlags.intersection(SummonTyping.tracked).isEmpty)
    }

    func testOtherKeysKeepTheirMeaning() throws {
        let typing = try XCTUnwrap(SummonTyping(held: .command, at: 10))
        XCTAssertNil(typing.typed(try press("v", code: 9, .command, at: 10.1)), "⌘V pastes")
        XCTAssertNil(typing.typed(try press(",", code: 43, .command, at: 10.1)), "⌘, opens Settings")
        XCTAssertNil(typing.typed(try press("k", code: 40, .command, at: 10.6)), "⌘K after a moment opens Actions")
        XCTAssertNil(typing.typed(try press("s", code: 1, [.command, .shift], at: 10.1)), "another modifier makes another shortcut")
        XCTAssertNil(typing.typed(try press("s", code: 1, [], at: 10.1)), "a plain key needs no help")
        XCTAssertNil(typing.typed(try press("s", code: 1, .command, at: 10.1, repeats: true)))
    }

    func testReleasingAnyModifierEndsIt() throws {
        XCTAssertNil(SummonTyping(held: [], at: 10))
        XCTAssertNil(SummonTyping(held: .shift, at: 10), "Shift alone already types")
        let typing = try XCTUnwrap(SummonTyping(held: [.option, .shift], at: 10))
        XCTAssertTrue(typing.stillHeld([.option, .shift]))
        XCTAssertFalse(typing.stillHeld(.option))
    }
}
