import SwiftUI

@main
struct MiaApp: App {
  @State private var model = MiaApp.makeModel()

  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if UserDefaults.standard.string(forKey: "sample") == "dials" {
          DialSamples()
        } else if UserDefaults.standard.string(forKey: "sample") == "icon" {
          IconSample()
        } else if ["wake", "speech"].contains(UserDefaults.standard.string(forKey: "lab") ?? "") {
          WakeTestView()
        } else {
          root
        }
      #else
        root
      #endif
    }
  }

  private var root: some View { RootView().modifier(DaylightTheme()).environment(model) }

  private static func makeModel() -> AppModel {
    #if DEBUG
      if UserDefaults.standard.string(forKey: "sample") == nil { TraceFile.begin() }
    #endif

    let model = chooseModel()
    model.launch()

    return model
  }

  /// Debug builds accept `-sample permissions|refused|signin|setup|talk|hearing|offline|chat|settings|assistant|soul|voices|home|apple|weather|claude|tasks|reminders|timers|pomodoro|dials|icon` for screenshots without an account, `-theme system` to follow the device.
  private static func chooseModel() -> AppModel {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "signin": return .sample(isSignedIn: false)
      case nil: break
      default: return .sample()
      }
    #endif

    let model = AppModel()
    #if DEBUG
      if UserDefaults.standard.string(forKey: "lab") == nil { model.conversation.journal = DialogJournal() }
    #endif

    return model
  }
}
