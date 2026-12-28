import MiaTheme
import MiaUI
import SwiftUI

/// The to-do list by day.
struct TodosView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var opened: Todo?
  @State private var isAdding = false

  private var sections: [TodoSection] { TodoSection.allCases.filter { !model.todos.todos(in: $0).isEmpty } }

  var body: some View {
    NavigationStack {
      // "Tomorrow" becomes "today" at midnight.
      TimelineView(.everyMinute) { _ in
        SoftPage(Strings.Tasks.title) {
          ForEach(sections) { section in
            SoftSection(section.title) {
              ForEach(model.todos.todos(in: section), id: \.id) { todo in row(todo, in: section) }
            }
          }
        }
        .swipeableRows()
        .overlay {
          if sections.isEmpty {
            ContentUnavailableView(
              Strings.Tasks.empty, systemImage: "checklist", description: Text(Strings.Tasks.emptyMessage))
          }
        }
      }
      .animation(.smooth, value: model.todos.todos.map { [$0.id.hashValue, $0.done.hashValue] })
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(Strings.Tasks.new, systemImage: "plus") { isAdding = true }
        }

        ToolbarItem(placement: .topBarTrailing) {
          Button(Strings.Settings.done, systemImage: "checkmark") { dismiss() }
        }
      }
    }
    .sheet(isPresented: $isAdding) {
      ItemEditor(Strings.Tasks.new, prompt: Strings.Tasks.text, timing: .day, date: .now) { text, day, _ in
        model.todos.add(text, on: day)
      }
    }
    .sheet(item: $opened) { todo in
      ItemEditor(Strings.Tasks.edit, prompt: Strings.Tasks.text, timing: .day, text: todo.text, date: todo.day) {
        text, day, _ in
        model.todos.change(todo, text: text, day: day)
      } onDelete: {
        model.todos.delete(todo)
      }
    }
  }

  /// "Yesterday", "24 December 2026".
  private static let day = {
    let formatter = DateFormatter()
    formatter.dateStyle = .long
    formatter.timeStyle = .none
    formatter.doesRelativeDateFormatting = true

    return formatter
  }()

  private func row(_ todo: Todo, in section: TodoSection) -> some View {
    let isDone = todo.done != nil

    return ListRow(
      text: todo.text,
      detail: section == .later
        ? todo.day?.formatted(.dateTime.weekday(.wide).day().month(.wide)) : todo.done.map(Self.day.string),
      isDone: isDone, markTitle: isDone ? Strings.Tasks.markOpen : Strings.Tasks.markDone
    ) {
      model.todos.setDone(todo, !isDone)
    } onOpen: {
      opened = todo
    }
    // A long swipe only changes the state: nothing is deleted by accident.
    .swipeActions(edge: .trailing) {
      Group {
        Button(
          isDone ? Strings.Tasks.today : Strings.Tasks.done, systemImage: isDone ? "arrow.uturn.backward" : "checkmark"
        ) {
          model.todos.setDone(todo, !isDone)
        }
        .tint(Color.live)

        Button(Strings.Lists.delete, systemImage: "trash", role: .destructive) { model.todos.delete(todo) }
          .tint(Color.alert)
      }
      .foregroundStyle(Color.onStrong)
    }
  }
}

extension View {
  /// Swipe actions outside a `List` need iOS 27. Before, a task is deleted on its own page.
  @ViewBuilder fileprivate func swipeableRows() -> some View {
    if #available(iOS 27, *) { swipeActionsContainer() } else { self }
  }
}

extension TodoSection {
  var title: String {
    switch self {
    case .today: Strings.Tasks.today
    case .tomorrow: Strings.Tasks.tomorrow
    case .later: Strings.Tasks.later
    case .done: Strings.Tasks.done
    }
  }
}

#if DEBUG
  #Preview {
    TodosView().environment(AppModel.sample())
  }
#endif
