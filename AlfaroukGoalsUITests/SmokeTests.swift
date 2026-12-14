import XCTest

final class SmokeTests:XCTestCase {
    func testMainTabsAndCaptureScreenshots() {
        let app=XCUIApplication();app.launch()
        for index in 0..<5 {
            let tab=app.buttons["tab-\(index)"]
            XCTAssertTrue(tab.waitForExistence(timeout:20))
            tab.tap()
            let attachment=XCTAttachment(screenshot:app.screenshot())
            attachment.name="tab-\(index)";attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
    func testCreateTaskSurvivesRelaunch() {
        let app=XCUIApplication();app.launch()
        XCTAssertTrue(app.buttons["إضافة مهمة"].waitForExistence(timeout:20))
        app.buttons["إضافة مهمة"].tap()
        let title=app.textFields["العنوان"]
        XCTAssertTrue(title.waitForExistence(timeout:10));title.tap()
        let name="UI persistence "+UUID().uuidString
        title.typeText(name)
        app.buttons["حفظ"].tap()
        app.terminate();app.launch()
        XCTAssertTrue(app.buttons["tab-0"].waitForExistence(timeout:20))
        app.swipeUp();app.swipeUp()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout:10))
    }
}
