import XCTest

/// Takes a screenshot of every sample in every pose of the device. OUT, BUNDLE, SAMPLES and POSES come from outside.
final class Walk: XCTestCase {
  @MainActor func testWalk() throws {
    let env = ProcessInfo.processInfo.environment
    let out = URL(fileURLWithPath: env["OUT"]!)
    let app = XCUIApplication(bundleIdentifier: env["BUNDLE"]!)
    var log = ""

    for pose in env["POSES"]!.split(separator: ",").map(String.init) {
      let parts = pose.split(separator: "-").map(String.init)
      if let hinge = XCUIDevice.shared.hinge {
        hinge.angle = parts[0] == "closed" ? 0 : parts[0] == "half" ? .pi * 0.6 : .pi
        sleep(2)
      }

      for sample in env["SAMPLES"]!.split(separator: ",").map(String.init) {
        app.terminate()
        app.launchArguments = ["-sample", sample] + (env["ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch()
        XCUIDevice.shared.orientation = parts[1] == "landscape" ? .landscapeLeft : .portrait
        usleep(2_200_000)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(
          to: out.appendingPathComponent("\(env["TAG"]!)-\(pose)-\(sample).png"))
        let window = app.windows.firstMatch.frame
        log += "## \(env["TAG"]!) \(pose) \(sample) \(Int(window.width))x\(Int(window.height))\n"

        for button in app.buttons.allElementsBoundByIndex where !window.insetBy(dx: -1, dy: -1).contains(button.frame) {
          log += "outside: \(button.label.prefix(30)) \(button.frame)\n"
        }
      }
    }
    try log.write(to: out.appendingPathComponent("\(env["TAG"]!).txt"), atomically: true, encoding: .utf8)
  }

  /// The buttons beside the safe area of the outer screen can be pressed, and folding keeps the open page.
  @MainActor func testButtonsOnTheOuterScreen() throws {
    guard let hinge = XCUIDevice.shared.hinge else { return }

    let app = XCUIApplication(bundleIdentifier: ProcessInfo.processInfo.environment["BUNDLE"]!)
    hinge.angle = 0
    XCUIDevice.shared.orientation = .portrait
    app.launchArguments = ["-sample", "timers"]
    app.launch()
    app.buttons["Settings"].tap()
    XCTAssertTrue(app.staticTexts["Conversation language"].firstMatch.waitForExistence(timeout: 5))
    hinge.angle = .pi
    sleep(2)
    XCTAssertTrue(app.staticTexts["Conversation language"].firstMatch.exists)
  }
}
