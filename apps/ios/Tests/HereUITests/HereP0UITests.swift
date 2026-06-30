import XCTest

@MainActor
final class HereP0UITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testMapHomeWithAllowedLocationAndNearbyFilters() {
        launch(arguments: ["-HereMockLocationAllowed"])
        XCTAssertTrue(app.staticTexts["map.status.allowed"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["附近的人正在这里"].exists)
        app.buttons["10km"].tap()
        app.buttons["500 米"].tap()
        XCTAssertTrue(app.buttons["500m"].waitForExistence(timeout: 2))
    }

    func testLocationDeniedFallbackDoesNotBlankScreen() {
        launch(arguments: ["-HereMockLocationDenied"])
        XCTAssertTrue(app.staticTexts["map.status.denied"].waitForExistence(timeout: 6))
    }

    func testPlaceDetailSectionsAndTimeline() {
        launch(arguments: ["-HereMockLocationAllowed"], environment: ["HERE_QA_PLACE_QUERY": "广州市第十三中学"])
        XCTAssertTrue(app.navigationBars["地点内容"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["1 段地点记忆"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["照片"].exists)
        XCTAssertTrue(app.buttons["视频"].exists)
        XCTAssertTrue(app.buttons["我的记忆"].exists)
        XCTAssertTrue(app.buttons["本周"].exists)
    }

    func testPlaceDetailEmptyState() {
        launch(arguments: ["-HereMockLocationAllowed"], environment: ["HERE_QA_PLACE_QUERY": "广州市第十三中学", "HERE_QA_EMPTY_PLACE": "1"])
        XCTAssertTrue(app.navigationBars["地点内容"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["当前地点暂无公开内容"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["成为第一个把这段地点记忆留在 Here 的人。"].exists)
    }

    func testPublishCategoryPrivacyAndDraftExitConfirmation() {
        launch(arguments: ["-HereMockLocationAllowed"])
        app.tabBars.buttons["发布"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "先在地图上选地点")).firstMatch.waitForExistence(timeout: 4))
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "先在地图上选地点")).firstMatch.tap()
        XCTAssertTrue(app.textFields["这一刻发生了什么？"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["publish.contentType.label"].exists)
        XCTAssertTrue(app.staticTexts["publish.visibility.label"].exists)
        app.textFields["这一刻发生了什么？"].tap()
        app.textFields["这一刻发生了什么？"].typeText("测试草稿")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        app.buttons["回到地图"].tap()
        XCTAssertTrue(app.staticTexts["发布内容还没有保存"].waitForExistence(timeout: 2))
    }

    func testPostOwnerPrivacyAndDeleteConfirmationExist() {
        launch(arguments: ["-HereMockLocationAllowed"], environment: ["HERE_START_TAB": "feed", "HERE_QA_OVERLAY": "postDetail"])
        XCTAssertTrue(app.buttons["post.owner.menu"].waitForExistence(timeout: 8))
        app.buttons["post.owner.menu"].tap()
        XCTAssertTrue(app.buttons["改为仅自己可见"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["删除内容"].exists)
        app.buttons["删除内容"].tap()
        XCTAssertTrue(app.staticTexts["确认删除这条地点记忆？"].waitForExistence(timeout: 2))
    }

    func testNetworkFailureStateIsVisible() {
        launch(arguments: ["-HereMockNetworkFailure", "-HereMockLocationAllowed"], environment: ["HERE_START_TAB": "feed"], useMockAPI: false)
        XCTAssertTrue(app.staticTexts["暂时连不上 Here"].waitForExistence(timeout: 8))
    }

    private func launch(arguments: [String], environment: [String: String] = [:], useMockAPI: Bool = true) {
        app = XCUIApplication()
        app.launchArguments = ["-HereUITestAuthenticated"] + arguments + (useMockAPI ? ["-HereMockAPI"] : [])
        app.launchEnvironment = environment
        app.launch()
    }
}
