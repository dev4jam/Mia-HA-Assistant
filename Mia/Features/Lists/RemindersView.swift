import MiaTheme
import MiaUI
import SwiftUI

/// What Mia will say by herself, and what she has said and nobody has ticked off.
struct RemindersView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var opened: Alert?
  @State private var isAdding = false

  /// The next full hour.
  private var suggestion: Date {
    Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? .now
  }

  var body: some View {
    NavigationStack {
      SoftPage(Strings.Reminders.title) {
        if !model.alerts.past.isEmpty {
          SoftSection(Strings.Reminders.past) {
            ForEach(model.alerts.past) { alert in row(alert, onMark: { model.alerts.remove(alert.id) }) }
          }
        }

        if !model.alerts.reminders.isEmpty {
          SoftSection(Strings.Reminders.coming) {
            ForEach(model.alerts.reminders) { row($0, onMark: nil) }
          }
        }
      }
      .overlay {
        if model.alerts.past.isEmpty, model.alerts.reminders.isEmpty {
          ContentUnavailableView(
            Strings.Reminders.empty, systemImage: "bell", description: Text(Strings.Reminders.emptyMessage))
        }
      }
      .animation(.smooth, value: (model.alerts.past + model.alerts.reminders).map(\.id))
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(Strings.Reminders.new, systemImage: "plus") { isAdding = true }
        }

        ToolbarItem(placement: .topBarTrailing) {
          Button(Strings.Settings.done, systemImage: "checkmark") { dismiss() }
        }
      }
    }
    .sheet(isPresented: $isAdding) {
      ItemEditor(Strings.Reminders.new, prompt: Strings.Reminders.text, timing: .moment, date: suggestion) {
        text, date, rule in
        Task { await model.alerts.addReminder(text, at: date ?? suggestion, every: rule) }
      }
    }
    .sheet(item: $opened) { alert in
      ItemEditor(
        Strings.Reminders.one, prompt: Strings.Reminders.text, timing: .moment, text: alert.text,
        date: alert.date > .now ? alert.date : suggestion, rule: alert.repeats?.rule
      ) { text, date, rule in
        Task { await model.alerts.change(alert.id, text: text, date: date ?? alert.date, every: rule) }
      } onDelete: {
        model.alerts.remove(alert.id)
      }
    }
  }

  private func row(_ alert: Alert, onMark: (() -> Void)?) -> some View {
    ListRow(
      text: alert.text,
      detail: [Self.time.string(from: alert.date), alert.repeats?.rule.title].compactMap(\.self).joined(
        separator: " · "),
      markTitle: Strings.Reminders.tick, onMark: onMark
    ) {
      opened = model.alerts.editable(alert)
    }
  }

  /// "Tomorrow at 18:00".
  private static let time = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .short
    formatter.doesRelativeDateFormatting = true

    return formatter
  }()
}

#if DEBUG
  #Preview {
    RemindersView().environment(AppModel.sample())
  }
#endif
