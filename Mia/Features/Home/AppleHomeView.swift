import MiaTheme
import MiaUI
import SwiftUI

struct AppleHomeSection: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SoftSection(footer: Strings.Apple.footer) {
      switch model.appleHome.state {
      case .off, .waiting: Text(Strings.Apple.waiting).foregroundStyle(Color.textSecondary)
      case .ready(let count): Label(Strings.Apple.devices(String(count)), systemImage: "checkmark.circle.fill")
      case .refused: Text(Strings.Apple.refused).foregroundStyle(Color.alert)
      }
    }

    Text(LocalChooser.isAvailable ? Strings.Apple.smart : Strings.Apple.plain)
      .captionStyle()
  }
}
