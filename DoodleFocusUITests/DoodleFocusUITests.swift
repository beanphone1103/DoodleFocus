import XCTest

final class DoodleFocusUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    func testHomeLaunchAndFocusEntryPoint() {
        XCTAssertTrue(app.buttons["homeFocusShortcutButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(taskDrawerToggle.waitForExistence(timeout: 5))

        app.buttons["homeFocusShortcutButton"].tap()

        XCTAssertTrue(app.buttons["focusStartButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["focusTaskBindingButton"].exists)
    }

    func testHomeTaskDrawerCanCollapseAndExpand() {
        XCTAssertTrue(taskDrawerToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(taskDrawerToggle.value as? String, "expanded")

        taskDrawerToggle.tap()

        XCTAssertTrue(taskDrawerToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(taskDrawerToggle.value as? String, "collapsed")

        taskDrawerToggle.tap()
        XCTAssertEqual(taskDrawerToggle.value as? String, "expanded")
    }

    func testTaskBindingAndStartFocusFlow() {
        XCTAssertTrue(app.buttons["homeFocusShortcutButton"].waitForExistence(timeout: 5))

        app.buttons["homeFocusShortcutButton"].tap()
        XCTAssertTrue(app.buttons["focusTaskBindingButton"].waitForExistence(timeout: 5))

        app.buttons["focusTaskBindingButton"].tap()
        XCTAssertTrue(app.navigationBars["綁定任務"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["UI 測試任務"].waitForExistence(timeout: 5))

        let taskButton = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "綁定任務 UI 測試任務")).firstMatch
        XCTAssertTrue(taskButton.waitForExistence(timeout: 5))
        taskButton.tap()
        XCTAssertTrue(app.buttons["focusStartButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["focusTaskBindingButton"].label.contains("UI 測試任務"))

        app.buttons["focusStartButton"].tap()
        XCTAssertTrue(app.buttons["focusPauseButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["focusStopButton"].exists)
    }

    func testShopCategorySwitchAndPetEquipFlow() {
        XCTAssertTrue(app.buttons["tab.shop"].waitForExistence(timeout: 5))

        app.buttons["tab.shop"].tap()
        XCTAssertTrue(app.buttons["shopCategory.pet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shopItem.pet_rabbit"].waitForExistence(timeout: 5))

        app.buttons["shopItem.pet_rabbit"].tap()
        XCTAssertTrue(app.buttons["shopItem.pet_rabbit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shopItem.pet_rabbit"].label.contains("使用中"))

        app.buttons["shopCategory.hat"].tap()
        XCTAssertTrue(app.buttons["shopItem.hat_graduation"].waitForExistence(timeout: 5))
    }

    func testShopPremiumPaywallAndRestoreEntryPoint() {
        XCTAssertTrue(app.buttons["tab.shop"].waitForExistence(timeout: 5))

        app.buttons["tab.shop"].tap()

        XCTAssertTrue(app.buttons["premiumPaywallButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["restorePurchasesButton"].exists)
        XCTAssertTrue(app.buttons["privacySupportButton"].exists)

        app.buttons["premiumPaywallButton"].tap()

        let paywallRestoreButton = app.buttons["premiumPaywallRestoreButton"]
        XCTAssertTrue(paywallRestoreButton.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.links["premiumManageSubscriptionsLink"].exists
            || app.buttons["premiumManageSubscriptionsLink"].exists
            || app.staticTexts["管理訂閱"].exists
        )
        if !paywallRestoreButton.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        paywallRestoreButton.tap()
        XCTAssertTrue(app.staticTexts["premiumPaywallStatusMessage"].waitForExistence(timeout: 8))
    }

    func testShopPrivacySupportEntryPoint() {
        XCTAssertTrue(app.buttons["tab.shop"].waitForExistence(timeout: 5))

        app.buttons["tab.shop"].tap()
        XCTAssertTrue(app.buttons["privacySupportButton"].waitForExistence(timeout: 5))

        app.buttons["privacySupportButton"].tap()

        XCTAssertTrue(app.navigationBars["隱私與支援"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["隱私政策"].exists)
        XCTAssertTrue(app.staticTexts["購買與訂閱"].exists)
        XCTAssertTrue(app.staticTexts["支援"].exists)
    }

    private var taskDrawerToggle: XCUIElement {
        app.descendants(matching: .any)["taskDrawerToggleButton"].firstMatch
    }
}
