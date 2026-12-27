import Testing

@testable import Mia

struct OpenRequestTests {
  @Test(arguments: [
    ("Создай задачу на сегодня.", OpenRequest.Kind.task), ("Новая задача", .task), ("Можешь сделать задачу", .task),
    ("Create a new task, please", .task),
    ("Напомни мне завтра в 9 утра", .reminder), ("Напомни завтра в девять", .reminder),
    ("Поставь напоминание", .reminder), ("Set a reminder", .reminder),
    ("Поставь таймер", .timer), ("Start a timer", .timer),
  ])
  func knowsWhatIsMissing(text: String, kind: OpenRequest.Kind) { #expect(OpenRequest.kind(of: text) == kind) }

  /// "Remind me" and "write it down" may be about what was said before.
  @Test(arguments: [
    "Напомни", "Запиши", "Напомни мне", "Поставь на завтра", "Поставь таймер на час", "Поставь таймер на 10",
    "Поставь таймер на десять",
    "Создай задачу полить цветы", "Какая задача на сегодня?", "Сегодня", "", "Set a timer for 5",
  ])
  func leavesTheRestToTheModel(text: String) { #expect(OpenRequest.kind(of: text) == nil) }
}

struct MisheardTests {
  @Test(arguments: [
    ("удалили все задачи на сегодня", "удали все задачи на сегодня"), ("Удалил задачу", "Удали задачу"),
    ("отменили таймер", "отмени таймер"), ("Удалили?", "Удалили?"), ("удалить всё", "удалить всё"),
    ("мы удалили задачи", "мы удалили задачи"), ("", ""),
  ])
  func aCommandStaysACommand(heard: String, meant: String) { #expect(Misheard.corrected(heard) == meant) }
}
