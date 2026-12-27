import MiaTheme
import MiaUI
import SwiftUI

/// Shown once, after the first sign-in, as OpenAI's guidelines ask.
struct PlanNoticeView: View {
  let onConfirm: () -> Void

  var body: some View {
    VStack(spacing: Spacing.xl) {
      Text(Strings.Plan.title)
        .titleStyle()

      Text(Strings.Plan.message)
        .foregroundStyle(Color.textSecondary)

      Button(Strings.Plan.confirm, action: onConfirm)
        .buttonStyle(SoftButtonStyle(isStrong: true))

      UsageLink()
    }
    .multilineTextAlignment(.center)
    .padding(Spacing.xxl)
    .presentationBackground(Color.surface)
    .presentationDetents([.medium])
    .interactiveDismissDisabled()
  }
}

struct UsageLink: View {
  var body: some View {
    if let url = Links.usage {
      Link(Strings.Plan.manage, destination: url)
    }
  }
}

#Preview {
  PlanNoticeView {}
}
