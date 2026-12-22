//
//  ShoquizUITests.swift
//  ShoquizUITests
//
//  Created by kat on 11/22/26.
//

import XCTest

final class ShoquizUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchShowsLibrary() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["All Quizzes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Quiz Maker"].exists || app.tabBars.buttons["Quiz Maker"].exists)
    }

    @MainActor
    func testQuizMakerCanAddQuestion() {
        let app = XCUIApplication()
        app.launch()

        let makerTab = app.descendants(matching: .button)["Quiz Maker"].firstMatch
        XCTAssertTrue(makerTab.waitForExistence(timeout: 10))
        makerTab.tap()

        let addQuestion = app.buttons["Add Question"]
        XCTAssertTrue(addQuestion.waitForExistence(timeout: 10))
        addQuestion.tap()

        XCTAssertTrue(app.staticTexts["1"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testPlannerCanOpenNewExamForm() {
        let app = XCUIApplication()
        app.launch()

        let plannerTab = app.descendants(matching: .button)["Planner"].firstMatch
        XCTAssertTrue(plannerTab.waitForExistence(timeout: 10))
        plannerTab.tap()

        let addExam = app.buttons["Add Exam"]
        XCTAssertTrue(addExam.waitForExistence(timeout: 10))
        addExam.tap()

        XCTAssertTrue(app.navigationBars["New Exam"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["Exam title"].exists)
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
