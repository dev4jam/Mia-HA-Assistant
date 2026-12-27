import SwiftUI

@main
struct MiaApp: App {
  @State private var model = MiaApp.makeModel()

  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if UserDefaults.standard.string(forKey: "sample") == "dials" { DialSamples() } else { root }
      #else
        root
      #endif
    }
  }

  private var root: some View { RootView().modifier(DaylightTheme()).environment(model) }

  /// Debug builds accept `-sample permissions|refused|signin|setup|talk|chat|settings|assistant|soul|voices|home|weather|tasks|timers|dials` for screenshots without an account, `-theme system` to follow the device.
  private static func makeModel() -> AppModel {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "signin": return .sample(isSignedIn: false)
      case nil: break
      default: return .sample()
      }
    #endif

    return AppModel()
  }
}
