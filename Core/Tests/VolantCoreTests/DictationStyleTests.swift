import Foundation
import XCTest

@testable import VolantCore

/// Dictation styles rearrange a transcript without changing its words: sentence splitting, the
/// message period, note bullets, and email greetings, paragraphs and sign-offs.
final class DictationStyleTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let french = Locale(identifier: "fr_FR")

    func testSentencesSplitAfterEndsFollowedBySpace() {
        XCTAssertEqual(DictationStyle.sentences(in: "One. Two! Three? Four"), ["One.", "Two!", "Three?", "Four"])
        XCTAssertEqual(DictationStyle.sentences(in: "It costs 3.50 today. Ok."), ["It costs 3.50 today.", "Ok."])
        XCTAssertEqual(DictationStyle.sentences(in: "He said \"go.\" Then left."), ["He said \"go.\"", "Then left."])
        XCTAssertEqual(DictationStyle.sentences(in: "Wait... what?"), ["Wait...", "what?"])
        XCTAssertEqual(DictationStyle.sentences(in: "  "), [])
    }

    func testPlainOnlyTrims() {
        XCTAssertEqual(DictationStyle.plain.format("  Hi there. Bye.  ", locale: english), "Hi there. Bye.")
        XCTAssertEqual(DictationStyle.plain.format("   ", locale: english), "")
    }

    func testMessageReadsLikeACasualText() {
        XCTAssertEqual(DictationStyle.message.format("Hey Sarah. Are you coming to the game tonight? I think NASA is streaming the launch.", locale: english),
                       "hey Sarah, are you coming to the game tonight, i think NASA is streaming the launch")
        XCTAssertEqual(DictationStyle.message.format("On my way. Be there soon.", locale: english), "on my way, be there soon")
        XCTAssertEqual(DictationStyle.message.format("Are you coming?", locale: english), "are you coming")
    }

    func testMessageKeepsExclamationsAndEllipsesWithoutAddingCommas() {
        XCTAssertEqual(DictationStyle.message.format("That's great! See you soon.", locale: english), "that's great! see you soon")
        XCTAssertEqual(DictationStyle.message.format("Well... I guess so.", locale: english), "well... i guess so")
        XCTAssertEqual(DictationStyle.message.format("Well...", locale: english), "well...")
    }

    func testMessageLowercasesIInContractionsButNotInsideWords() {
        XCTAssertEqual(DictationStyle.message.format("Yes I'm late and I’ll call. In Iowa.", locale: english),
                       "yes i'm late and i’ll call, in Iowa")
    }

    func testMessageKeepsNamesAcronymsAndInnerCapitalsAtASentenceStart() {
        XCTAssertEqual(DictationStyle.message.format("Sarah said hi. Tell Sarah thanks.", locale: english), "Sarah said hi, tell Sarah thanks")
        XCTAssertEqual(DictationStyle.message.format("NASA launched. McDonald's is open. iPhone works.", locale: english),
                       "NASA launched, McDonald's is open, iPhone works")
    }

    func testMessageLeavesIAloneOutsideEnglish() {
        XCTAssertEqual(DictationStyle.message.format("Bonjour. Tu viens? I ragazzi.", locale: french), "bonjour, tu viens, i ragazzi")
        XCTAssertEqual(DictationStyle.message.format("Je pense que I est une lettre.", locale: french), "je pense que I est une lettre")
    }

    func testNotesBulletEachSentence() {
        XCTAssertEqual(DictationStyle.notes.format("Buy milk. Call the bank? Ship it!", locale: english),
                       "- Buy milk\n- Call the bank?\n- Ship it!")
        XCTAssertEqual(DictationStyle.notes.format("Just one", locale: english), "- Just one")
    }

    func testEmailPutsGreetingParagraphsAndSignOffOnTheirOwnLines() {
        let spoken = "Hi Sam, I looked at the draft. It reads well. The numbers match. One question on the budget. Can we talk Friday? Thanks, Andrew."
        XCTAssertEqual(DictationStyle.email.format(spoken, locale: english), """
            Hi Sam,

            I looked at the draft. It reads well. The numbers match.

            One question on the budget. Can we talk Friday?

            Thanks,
            Andrew
            """)
    }

    func testEmailKeepsASignOffWithoutANameAsItsOwnParagraph() {
        XCTAssertEqual(DictationStyle.email.format("Hello. the file is attached. Thanks so much!", locale: english),
                       "Hello,\n\nThe file is attached.\n\nThanks so much!")
    }

    func testEmailWithoutGreetingOrSignOffIsParagraphsOnly() {
        XCTAssertEqual(DictationStyle.email.format("The meeting moved. It is at three now.", locale: english),
                       "The meeting moved. It is at three now.")
    }

    func testEmailRecognizesGreetingsOnlyInEnglish() {
        XCTAssertEqual(DictationStyle.email.format("Hi Sam, the file is here. Thanks, Léa.", locale: french),
                       "Hi Sam, the file is here. Thanks, Léa.")
    }

    func testTextWithLinesKeepsThem() {
        let list = "Groceries:\n1. Eggs\n2. Milk."
        XCTAssertEqual(DictationStyle.notes.format(list, locale: english), list)
        XCTAssertEqual(DictationStyle.email.format(list, locale: english), list)
        XCTAssertEqual(DictationStyle.message.format(list, locale: english), "Groceries:\n1. Eggs\n2. Milk")
    }

    func testAWordThatOnlyStartsLikeAGreetingIsNotOne() {
        XCTAssertEqual(DictationStyle.email.format("Hither and yon we went.", locale: english), "Hither and yon we went.")
        XCTAssertEqual(DictationStyle.email.format("We went. Bestow it on them.", locale: english), "We went. Bestow it on them.")
    }
}
