import SwiftUI

struct MessageList: View {
  let messages: [ChatMessage]

  var body: some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        ForEach(messages) { MessageRow(message: $0) }
      }
      .padding()
    }
    .defaultScrollAnchor(.bottom)
    .scrollDismissesKeyboard(.interactively)
  }
}

struct MessageRow: View {
  let message: ChatMessage

  private var isUser: Bool { message.role == .user }

  var body: some View {
    VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
      if !message.text.isEmpty {
        Text(message.text)
          .textSelection(.enabled)
          .padding(.horizontal, 14)
          .padding(.vertical, 10)
          .background(isUser ? AnyShapeStyle(.tint.quaternary) : AnyShapeStyle(.fill.tertiary))
          .clipShape(.rect(cornerRadius: 18))
      }

      MessageStatus(status: message.status)
    }
    .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
  }
}

struct MessageStatus: View {
  let status: ChatMessage.Status

  var body: some View {
    switch status {
    case .waiting:
      Image(systemName: "ellipsis")
        .symbolEffect(.variableColor.iterative)
        .foregroundStyle(.secondary)
        .accessibilityLabel(Strings.Chat.thinking)
    case .stopped:
      Text(Strings.Chat.stopped)
        .font(.footnote)
        .foregroundStyle(.secondary)
    case .failed(let error):
      VStack(alignment: .leading, spacing: 4) {
        Text(error.message)
          .foregroundStyle(.red)

        if error == .usageLimit { UsageLink() }
      }
      .font(.footnote)
    case .writing, .done:
      EmptyView()
    }
  }
}

#if DEBUG
  #Preview {
    MessageList(
      messages: AppModel.sampleMessages + [ChatMessage(role: .assistant, status: .failed(.usageLimit))])
  }
#endif
