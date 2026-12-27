import MiaTheme
import MiaUI
import SwiftUI

struct Composer: View {
  @Environment(AppModel.self) private var model
  @Binding var role: ModelRole
  @State private var draft = ""

  private var canSend: Bool {
    !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.library.models.isEmpty
  }

  var body: some View {
    VStack(spacing: Spacing.md) {
      if let error = model.library.error {
        Button(error.message) {
          Task { await model.library.load() }
        }
        .font(.footnote)
      }

      SoftSegments(Strings.Chat.model, selection: $role, options: ModelRole.allCases.map { ($0, $0.title) })

      HStack(alignment: .bottom, spacing: Spacing.md) {
        TextField(Strings.Chat.field, text: $draft, axis: .vertical)
          .lineLimit(1...5)
          .softField()

        if model.conversation.isAnswering {
          Button(Strings.Chat.stop, systemImage: "stop.fill") { model.conversation.stop() }
            .buttonStyle(SoftIconButtonStyle(size: 46))
        } else {
          Button(Strings.Chat.send, systemImage: "arrow.up", action: send)
            .buttonStyle(SoftIconButtonStyle(isStrong: true, size: 46))
            .disabled(!canSend)
        }
      }

      HStack {
        Text(Strings.Plan.inUse)
          .foregroundStyle(Color.textSecondary)

        UsageLink()
      }
      .font(.caption)
    }
    .padding(.horizontal, Spacing.xl)
    .padding(.vertical, Spacing.md)
    .readableWidth()
    .background(Color.surface)
  }

  // MARK: - Private

  private func send() {
    model.conversation.send(draft, to: role, models: model.library.models)
    draft = ""
  }
}

#if DEBUG
  #Preview {
    @Previewable @State var role = ModelRole.fast
    Composer(role: $role).environment(AppModel.sample(messages: []))
  }
#endif
