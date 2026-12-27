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

  /// A tap and a drag on a slider choose a step, and a swipe that starts on it still scrolls the page.
  @MainActor func testSliders() throws {
    let app = XCUIApplication(bundleIdentifier: ProcessInfo.processInfo.environment["BUNDLE"]!)
    app.launchArguments = ["-sample", "assistant"]
    app.launch()
    let slider = app.descendants(matching: .any)["Sarcasm"].firstMatch
    XCTAssertTrue(slider.waitForExistence(timeout: 5))

    if !slider.isHittable { app.swipeUp() }

    XCTAssertEqual(slider.value as? String, "Normal")
    slider.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.8)).tap()
    XCTAssertEqual(slider.value as? String, "Maximum")
    slider.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.8)).press(
      forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.8)))
    XCTAssertEqual(slider.value as? String, "A little")

    let shot = XCUIScreen.main.screenshot().pngRepresentation
    let folder = ProcessInfo.processInfo.environment["OUT"]!, tag = ProcessInfo.processInfo.environment["TAG"]!
    try shot.write(to: URL(filePath: "\(folder)/\(tag)-sliders.png"))
    let place = slider.frame.midY
    slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).press(
      forDuration: 0.05, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -3)))
    XCTAssertLessThan(slider.frame.midY - place, -20)
    XCTAssertEqual(slider.value as? String, "A little")
  }
}
