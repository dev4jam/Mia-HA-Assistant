import MiaTheme
import MiaUI
import SwiftUI

/// Writes a task or a reminder anew or changes it.
struct ItemEditor: View {
  enum Timing {
    /// A day, or none.
    case day
    /// A day and a time in the future.
    case moment
  }

  @Environment(\.dismiss) private var dismiss
  @State private var text: String
  @State private var date: Date
  @State private var hasDate: Bool
  @State private var rule: Repeat.Rule?
  @FocusState private var isTyping: Bool
  let title: String
  let prompt: String
  let timing: Timing
  let onSave: (String, Date?, Repeat.Rule?) -> Void
  let onDelete: (() -> Void)?

  private var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }

  /// `text` and `date` are where editing starts.
  init(
    _ title: String, prompt: String, timing: Timing, text: String = "", date: Date?, rule: Repeat.Rule? = nil,
    onSave: @escaping (String, Date?, Repeat.Rule?) -> Void, onDelete: (() -> Void)? = nil
  ) {
    self.title = title
    self.prompt = prompt
    self.timing = timing
    self.onSave = onSave
    self.onDelete = onDelete
    _text = State(initialValue: text)
    _date = State(initialValue: date ?? .now)
    _rule = State(initialValue: rule)
    _hasDate = State(initialValue: date != nil)
  }

  var body: some View {
    NavigationStack {
      SoftPage(title) {
        TextField(prompt, text: $text, axis: .vertical)
          .lineLimit(1...5)
          .softField()
          .focused($isTyping)

        SoftSection {
          switch timing {
          case .day:
            Toggle(Strings.Tasks.hasDay, isOn: $hasDate)

            if hasDate { DatePicker(Strings.Tasks.day, selection: $date, displayedComponents: .date) }
          case .moment:
            DatePicker(Strings.Reminders.time, selection: $date, in: .now...)

            SoftMenu(Strings.Repeats.title, selection: $rule, options: Self.rules)
          }
        }

        if let onDelete {
          Button(Strings.Lists.delete, role: .destructive) {
            onDelete()
            dismiss()
          }
          .buttonStyle(SoftButtonStyle())
        }
      }
      .animation(.smooth, value: hasDate)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(Strings.Settings.cancel, systemImage: "xmark") { dismiss() }
        }

        ToolbarItem(placement: .topBarTrailing) {
          Button(Strings.Lists.save, systemImage: "checkmark") {
            onSave(text, hasDate ? date : nil, rule)
            dismiss()
          }
          .disabled(isEmpty)
        }
      }
    }
    .onAppear { isTyping = text.isEmpty }
  }

  private static var rules: [(value: Repeat.Rule?, title: String)] {
    [(nil, Strings.Repeats.never)] + Repeat.Rule.allCases.map { ($0, $0.title) }
  }
}

extension Repeat.Rule {
  var title: String {
    switch self {
    case .daily: Strings.Repeats.daily
    case .weekdays: Strings.Repeats.weekdays
    case .weekly: Strings.Repeats.weekly
    case .biweekly: Strings.Repeats.biweekly
    case .monthly: Strings.Repeats.monthly
    case .monthEnd: Strings.Repeats.monthEnd
    case .yearly: Strings.Repeats.yearly
    }
  }
}

/// A round box to tick, and the text beside it that opens the editor.
struct ListRow: View {
  let text: String
  var detail: String?
  var isDone = false
  let markTitle: String
  /// `nil`: nothing to tick yet.
  let onMark: (() -> Void)?
  let onOpen: () -> Void

  var body: some View {
    HStack(spacing: Spacing.md) {
      if let onMark {
        Button(action: onMark) {
          Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(isDone ? Color.textSecondary : .textPrimary)
            .frame(width: 32, height: 40)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(markTitle)
      }

      Button(action: onOpen) {
        VStack(alignment: .leading, spacing: 2) {
          Text(text)
            .strikethrough(isDone)
            .foregroundStyle(isDone ? Color.textSecondary : .textPrimary)
            .multilineTextAlignment(.leading)

          if let detail {
            Text(detail)
              .captionStyle()
          }
        }
      }
    }
  }
}
