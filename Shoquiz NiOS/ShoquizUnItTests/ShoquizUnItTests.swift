//
//  ShoquizUnItTests.swift
//  ShoquizUnItTests
//
//  Created by kat on 11/22/26.
//

import Testing
@testable import Shoquiz

struct ShoquizUnItTests {
    @Test func parsesQuestionAnswerCSV() throws {
        let parsed = try #require(WBParser.parseText("Capital?,Paris\nLargest planet?,Jupiter", fallbackTitle: "Imported"))
        #expect(parsed.0 == "Imported")
        #expect(parsed.1.count == 2)
        #expect(parsed.1[0].prompt == "Capital?")
        #expect(parsed.1[0].answers == ["Paris"])
    }

    @Test func parsesQuotedCSVFields() throws {
        let parsed = try #require(WBParser.parseText("Question,Answer\n\"Who said \"\"hello\"\"?\",\"A, B\"", fallbackTitle: "Quotes"))
        #expect(parsed.1.first?.prompt == "Who said \"hello\"?")
        #expect(parsed.1.first?.answers == ["A, B"])
    }

    @Test func parsesMultipleChoiceAndCorrectAnswer() throws {
        let parsed = try #require(WBParser.parseText("Question,Answer 1,Answer 2,Answer 3,Correct\n2+2?,3,4,5,2", fallbackTitle: "Math"))
        #expect(parsed.1.first?.type == "2choice")
        #expect(parsed.1.first?.answers == ["4"])
        #expect(parsed.1.first?.wrong == ["3", "5"])
    }

    @Test func rejectsEmptyOrMalformedInput() {
        #expect(WBParser.parseText("", fallbackTitle: "Empty") == nil)
        #expect(WBParser.parseJSON(["title": "Missing questions"], fallbackTitle: "Fallback") == nil)
    }

    @Test func sortsJSONQuestionsDeterministically() throws {
        let object: [String: Any] = ["title": "Basics", "questions": [
            "z": ["prompts": "Second", "answers": ["2"]],
            "a": ["prompts": "First", "answers": ["1"]]
        ]]
        let parsed = try #require(WBParser.parseJSON(object, fallbackTitle: "Fallback"))
        #expect(parsed.0 == "Basics")
        #expect(parsed.1.map(\.prompt) == ["First", "Second"])
    }
}
