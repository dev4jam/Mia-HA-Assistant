import SwiftUI

struct Composer: View {
  @Environment(AppModel.self) private var model
  @Binding var role: ModelRole
  @State private var draft = ""

  private var canSend: Bool {
    !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.library.models.isEmpty
  }

  var body: some View {
    VStack(spacing: 10) {
      if let error = model.library.error {
        Button(error.message) {
          Task { await model.library.load() }
        }
        .font(.footnote)
      }

      Picker(Strings.Chat.model, selection: $role) {
        ForEach(ModelRole.allCases) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented)

      HStack(alignment: .bottom) {
        TextField(Strings.Chat.field, text: $draft, axis: .vertical)
          .lineLimit(1...5)
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .background(.fill.tertiary, in: .rect(cornerRadius: 22))

        if model.conversation.isAnswering {
          Button(Strings.Chat.stop, systemImage: "stop.fill") { model.conversation.stop() }
            .buttonStyle(.bordered)
        } else {
          Button(Strings.Chat.send, systemImage: "arrow.up", action: send)
            .buttonStyle(.borderedProminent)
            .disabled(!canSend)
        }
      }
      .labelStyle(.iconOnly)
      .buttonBorderShape(.circle)
      .controlSize(.large)

      HStack {
        Text(Strings.Plan.inUse)
          .foregroundStyle(.secondary)

        UsageLink()
      }
      .font(.caption)
    }
    .padding(.horizontal)
    .padding(.vertical, 10)
    .background(.bar)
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
