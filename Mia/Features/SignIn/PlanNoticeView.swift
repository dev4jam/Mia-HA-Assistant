import SwiftUI

/// Shown once, after the first sign-in, as OpenAI's guidelines ask.
struct PlanNoticeView: View {
  let onConfirm: () -> Void

  var body: some View {
    VStack(spacing: 16) {
      Text(Strings.Plan.title)
        .font(.title2)
        .bold()

      Text(Strings.Plan.message)
        .foregroundStyle(.secondary)

      Button(action: onConfirm) {
        Text(Strings.Plan.confirm)
          .bold()
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)

      UsageLink()
    }
    .multilineTextAlignment(.center)
    .padding()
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
