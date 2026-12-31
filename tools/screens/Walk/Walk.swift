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
        // "assistant+4" is a long page after four swipes.
        let name = sample.split(separator: "+").map(String.init)
        app.launchArguments = ["-sample", name[0]] + (env["ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch()
        XCUIDevice.shared.orientation = parts[1] == "landscape" ? .landscapeLeft : .portrait
        usleep(2_200_000)
        if name.count == 2 {
          for _ in 0..<(Int(name[1]) ?? 0) { app.swipeUp() }
          sleep(1)
        }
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

  /// What is left of the app on the home screen and on the locked screen.
  @MainActor func testOutside() throws {
    let env = ProcessInfo.processInfo.environment
    let app = XCUIApplication(bundleIdentifier: env["BUNDLE"]!)
    XCUIDevice.shared.orientation = .portrait
    let sample = env["SAMPLES"]?.contains("pomodoro") == true ? "pomodoro" : "timers"
    app.launchArguments = ["-sample", sample] + (env["ARGS"] ?? "").split(separator: " ").map(String.init)
    app.launch()
    sleep(4)
    XCUIDevice.shared.press(.home)
    sleep(3)
    let save = { (name: String) in
      try XCUIScreen.main.screenshot().pngRepresentation.write(
        to: URL(filePath: "\(env["OUT"]!)/\(env["TAG"]!)-\(name).png"))
    }
    try save("home")
    XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
    sleep(2)
    XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
    sleep(2)
    try save("locked")
    // A locked simulator starts no more tests.
    XCUIApplication(bundleIdentifier: "com.apple.springboard").swipeUp()
    app.activate()
  }

  /// A swipe to the left shows two actions under the right thumb: one changes the state of the task, the other deletes it at once.
  @MainActor func testSwipesOnTasks() throws {
    let env = ProcessInfo.processInfo.environment
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication(bundleIdentifier: env["BUNDLE"]!)
    app.launchArguments = ["-sample", "tasks"]
    app.launch()

    let row = { (text: String) in app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch }
    let swipe = { (text: String, distance: CGFloat) in
      let start = row(text).coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -distance, dy: 0)))
      sleep(1)
    }
    let shoot = { (name: String) in
      try XCUIScreen.main.screenshot().pngRepresentation.write(
        to: URL(filePath: "\(env["OUT"]!)/\(env["TAG"]!)-\(name).png"))
    }
    XCTAssertTrue(row("Забрать посылку").waitForExistence(timeout: 5))

    swipe("Забрать посылку", 150)
    try shoot("open")
    app.scrollViews.buttons["Done"].firstMatch.tap()
    sleep(1)
    try shoot("ticked")

    swipe("Купить молоко", 150)
    app.buttons["Delete"].firstMatch.tap()
    sleep(1)
    XCTAssertFalse(row("Купить молоко").exists)
    try shoot("deleted")

    app.swipeUp()
    swipe("Забрать посылку", 150)
    try shoot("done")
    app.buttons["Today"].firstMatch.tap()
    sleep(1)
    try shoot("reopened")

    // The whole way across only changes the state.
    swipe("Забрать посылку", 330)
    XCTAssertTrue(row("Забрать посылку").exists)
    try shoot("across")

    app.terminate()
    app.launchArguments += ["-AppleLanguages", "(ru)", "-theme", "system"]
    app.launch()
    XCTAssertTrue(row("Забрать посылку").waitForExistence(timeout: 5))
    swipe("Забрать посылку", 150)
    try shoot("russian")
  }

  /// A tap and a drag on a slider choose a step, and a swipe that starts on it still scrolls the page.
  @MainActor func testSliders() throws {
    // The screenshots before may have left the phone on its side.
    XCUIDevice.shared.orientation = .portrait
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
