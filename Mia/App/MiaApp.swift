import SwiftUI

@main
struct MiaApp: App {
  @State private var model = MiaApp.makeModel()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(model)
    }
  }

  /// Debug builds accept `-sample signin|chat|settings|assistant|soul|voices` for screenshots without an account.
  private static func makeModel() -> AppModel {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "signin": return .sample(isSignedIn: false)
      case "chat", "settings", "assistant", "soul", "voices": return .sample()
      default: break
      }
    #endif

    return AppModel()
  }
}
