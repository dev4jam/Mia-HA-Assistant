import SwiftUI

struct ChatView: View {
  @Environment(AppModel.self) private var model
  @State private var role = ModelRole.fast
  @State private var isShowingSettings = ChatView.opensSettings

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

          ToolbarItem(placement: .topBarTrailing) {
            Button(Strings.Chat.settings, systemImage: "gearshape") { isShowingSettings = true }
          }
        }
        .sheet(isPresented: $isShowingSettings) { SettingsView() }
    }
  }

  private static var opensSettings: Bool {
    #if DEBUG
      ["settings", "assistant", "soul", "voices"].contains(UserDefaults.standard.string(forKey: "sample"))
    #else
      false
    #endif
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
