import XCTest

final class PartyUITests: XCTestCase {
    var app: XCUIApplication!
    let device = ProcessInfo.processInfo.environment["SHOT_NAME"] ?? "x"

    func shot(_ s: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/shots/\(device)-ui-\(s).png"))
    }
    func open(_ section: String, _ extra: [String] = []) {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-testSection", section] + extra
        app.launch()
    }

    func testButtonsAndBalloon() {
        open("home")
        let launch = app.buttons["Launch fireworks"], drop = app.buttons["Practice the ball drop"]
        XCTAssertTrue(launch.waitForExistence(timeout: 60))
        XCTAssertTrue(launch.isHittable); XCTAssertTrue(drop.isHittable)
        XCTAssertFalse(launch.frame.intersects(drop.frame))
        launch.tap(); Thread.sleep(forTimeInterval: 1); shot("fireworks")
        let wide = app.windows.firstMatch.frame.width
        if wide < 500 {                              // phone: the first balloon, bottom left of the banner
            let at = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 14 + (wide - 28) * 0.11, dy: launch.frame.maxY + 150 - 88))
            at.tap(); shot("popped")
        }
        drop.tap(); Thread.sleep(forTimeInterval: 1.5)
        XCTAssertFalse(drop.isEnabled); shot("practice")
        XCTAssertTrue(app.staticTexts["From all of us at Jaguars Academy Elite"].waitForExistence(timeout: 30)); shot("finale")
        app.swipeUp(); shot("scrolled")
    }
    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        open("home"); Thread.sleep(forTimeInterval: 8); shot("landscape")
        XCUIDevice.shared.orientation = .portrait
    }
    func testSwitchOff() {
        open("home", ["-newYearParty2027", "NO"]); Thread.sleep(forTimeInterval: 8)
        XCTAssertFalse(app.buttons["Launch fireworks"].exists); shot("switch-off")
    }
}
