import SwiftUI

struct ChatView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var role = ModelRole.fast

  var body: some View {
    NavigationStack {
      MessageList(messages: model.conversation.messages)
        .overlay {
          if model.conversation.messages.isEmpty {
            ContentUnavailableView(
              Strings.Chat.empty, systemImage: "waveform", description: Text(Strings.Chat.emptyMessage))
          }
        }
        .safeAreaInset(edge: .bottom) { Composer(role: $role) }
        .navigationTitle(Strings.Chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button(Strings.Chat.clear, systemImage: "square.and.pencil") { model.conversation.clear() }
              .disabled(model.conversation.isAnswering || model.conversation.messages.isEmpty)
          }

          ToolbarItem(placement: .confirmationAction) {
            Button(Strings.Settings.done, systemImage: "checkmark") { dismiss() }
          }
        }
        .onDisappear { model.conversation.stop() }
    }
  }
}

#if DEBUG
  #Preview("Conversation") {
    ChatView().environment(AppModel.sample())
  }

  #Preview("Empty") {
    ChatView().environment(AppModel.sample(messages: []))
  }
#endif
