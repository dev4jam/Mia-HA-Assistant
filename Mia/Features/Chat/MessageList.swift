import MiaTheme
import MiaUI
import SwiftUI

struct MessageList: View {
  let messages: [ChatMessage]

  var body: some View {
    ScrollView {
      LazyVStack(spacing: Spacing.lg) {
        ForEach(messages) { MessageRow(message: $0) }
      }
      .padding()
      .readableWidth()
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
          .foregroundStyle(isUser ? Color.onStrong : .textPrimary)
          .padding(.horizontal, Spacing.lg)
          .padding(.vertical, Spacing.md)
          .raised(.low, in: .rect(cornerRadius: 22), fill: isUser ? .strong : .surface)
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
        .foregroundStyle(Color.textSecondary)
        .accessibilityLabel(Strings.Chat.thinking)
    case .stopped:
      Text(Strings.Chat.stopped)
        .font(.footnote)
        .foregroundStyle(Color.textSecondary)
    case .failed(let error):
      VStack(alignment: .leading, spacing: 4) {
        Text(error.message)
          .foregroundStyle(Color.alert)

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
