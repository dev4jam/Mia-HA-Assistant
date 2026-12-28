import Foundation
import Testing

@testable import Mia

/// Monday, 28.12.2026, 14:20.
private let calendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "Australia/Hobart") ?? .gmt

  return calendar
}()
private let now =
  calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 14, minute: 20)) ?? .distantPast

struct SpokenTimeTests {
  private static func words(_ text: String) -> [String] {
    text.lowercased().replacing("ё", with: "е").split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  private func stamp(_ date: Date) -> String {
    let parts = calendar.dateComponents([.day, .month, .hour, .minute], from: date)

    return String(format: "%02d.%02d %02d:%02d", parts.day ?? 0, parts.month ?? 0, parts.hour ?? 0, parts.minute ?? 0)
  }

  @Test(arguments: [
    ("завтра в девять утра", "29.12 09:00"), ("завтра в 9", "29.12 09:00"), ("в 18:30", "28.12 18:30"),
    ("сегодня в восемь вечера", "28.12 20:00"), ("завтра утром в девять тридцать", "29.12 09:30"),
    ("в пятницу в два часа дня", "01.01 14:00"), ("послезавтра в полдень", "30.12 12:00"),
    ("через два часа", "28.12 16:20"), ("через полчаса", "28.12 14:50"), ("через час двадцать минут", "28.12 15:40"),
    ("через полтора часа", "28.12 15:50"), ("завтра в час дня", "29.12 13:00"), ("завтра в 2 часа ночи", "29.12 02:00"),
    ("в девять ноль пять утра", "29.12 09:05"), ("в двадцать один час", "28.12 21:00"),
    ("через три дня", "31.12 09:00"), ("завтра", "29.12 09:00"), ("сегодня", "28.12 15:00"),
    ("в среду", "30.12 09:00"), ("через неделю", "04.01 09:00"),
    ("tomorrow at nine", "29.12 09:00"), ("on Friday at 6 p.m.", "01.01 18:00"), ("in half an hour", "28.12 14:50"),
    ("in two hours", "28.12 16:20"), ("tomorrow morning at 8:15", "29.12 08:15"),
    ("the day after tomorrow at noon", "30.12 12:00"), ("at 5 pm", "28.12 17:00"), ("at ten am", "29.12 10:00"),
    ("in an hour", "28.12 15:20"), ("at 4 o'clock pm", "28.12 16:00"),
  ])
  func readsATime(text: String, expected: String) throws {
    let time = try #require(SpokenTime(Self.words(text), now: now, calendar: calendar))
    #expect(time.moment(now: now, calendar: calendar).map { stamp($0.date) } == expected)
  }

  @Test(arguments: [
    // Morning or evening, this week or the next.
    "в шесть", "в девять", "on Friday at six", "в понедельник", "сегодня в девять утра", "at three",
    // Not a time, or more than one.
    "каждый понедельник", "завтра и послезавтра", "в следующую пятницу", "5 января", "завтра вечером", "после обеда",
    "в половине седьмого", "через пару часов", "через", "на два часа", "завтра через час", "в 25 часов",
    "half past six",
    "every day at nine", "", "на",
  ])
  func leavesTheRest(text: String) {
    #expect(SpokenTime(Self.words(text), now: now, calendar: calendar)?.moment(now: now, calendar: calendar) == nil)
  }

  @Test(arguments: [
    ("на десять минут", 600.0, "десять минут"), ("5 минут", 300, "пять минут"),
    ("на полтора часа", 5_400, "полтора часа"),
    ("на 1 минуту", 60, "одну минуту"), ("на 22 минуты", 1_320, "двадцать две минуты"), ("на час", 3_600, "час"),
    ("полчаса", 1_800, "полчаса"), ("for ten minutes", 600, "ten minutes"),
    ("for 1 hour 30 minutes", 5_400, "one hour thirty minutes"), ("half an hour", 1_800, "half an hour"),
    ("на двадцать пять секунд", 25, "двадцать пять секунд"), ("на час двадцать", 4_800, "час двадцать"),
  ])
  func readsALength(text: String, seconds: Double, words: String) {
    let length = SpokenTime.length(Self.words(text))
    #expect(length?.seconds == seconds && length?.words.joined(separator: " ") == words)
  }

  @Test(arguments: ["", "десять", "на пару минут", "десять минут или больше", "минут десять пять", "через три дня"])
  func noLength(text: String) { #expect(SpokenTime.length(Self.words(text)) == nil) }
}

struct LocalRequestTests {
  private static let lists = LocalRequest.Lists(
    tasks: ["Купить молоко", "Полить цветы", "Полить грядки"],
    reminders: [(1, "Позвонить в банк"), (3, "Вынести мусор")], timers: [(2, 420)])
  private static let devices = """
    Tower Fan, вентилятор. | fan | Living Room
    Kitchen Light, свет на кухне. | light
    Garden Light, свет в саду. | light
    Lamp, лампа. | light
    Garage Opener, гараж. | cover
    Window Blinds, шторы. | cover
    """

  private func result(
    _ text: String, _ steps: [LocalStep], _ lists: LocalRequest.Lists = lists,
    _ language: ConversationLanguage = .russian
  ) -> LocalRequest.Result? {
    LocalRequest(text, steps: steps, lists: lists, language: language, now: now, calendar: calendar).result {
      action, target in
      HomeCommand(action, target, devices: Self.devices).map {
        ToolCall(id: "", group: nil, name: "\($0.action)", arguments: $0.name)
      }
    }
  }

  /// What the calls would do, without the way it is said.
  private func calls(
    _ text: String, _ steps: [LocalStep], _ lists: LocalRequest.Lists = lists,
    _ language: ConversationLanguage = .russian
  ) -> [String]? {
    guard case .calls(let calls) = result(text, steps, lists, language) else { return nil }

    return calls.map { call in
      guard case .object(let input)? = JSONValue(json: call.arguments) else { return "\(call.name) \(call.arguments)" }

      let values = input.sorted { $0.key < $1.key }.compactMap { key, value -> String? in
        switch value {
        case .string(let text): text.isEmpty ? nil : "\(key)=\(text)"
        case .number(let number): "\(key)=\(Int(number))"
        case .array(let list):
          list.isEmpty ? nil : "\(key)=" + list.map { $0.string ?? "\(Int($0.number ?? 0))" }.joined(separator: "+")
        default: nil
        }
      }

      return call.name + " " + values.joined(separator: ", ")
    }
  }

  // MARK: - Home

  @Test func severalDevices() {
    #expect(
      calls("Закрой шторы и включи лампу", [.init(kind: .close, what: "шторы"), .init(kind: .on, what: "лампу")])
        == ["close Window Blinds", "on Lamp"])
    #expect(
      calls("Turn off the fan and the lamp", [.init(kind: .off, what: "the fan"), .init(kind: .off, what: "the lamp")])
        == ["off Tower Fan", "off Lamp"])
    #expect(
      calls("Мне жарко, включи вентилятор", [.init(kind: .on, what: "вентилятор", when: "жарко")]) == nil
        && calls("Мне жарко, включи вентилятор", [.init(kind: .on, what: "вентилятор")]) == ["on Tower Fan"])
    // The model puts the place into the wrong field.
    #expect(calls("Включи свет на кухне", [.init(kind: .on, what: "свет", when: "на кухне")]) == ["on Kitchen Light"])
  }

  /// All of these came from the model on the phone.
  @Test func theModelIsNotTrusted() {
    let off = LocalStep(kind: .off, what: "вентилятор")
    // It did not notice these words.
    #expect(calls("Не выключай вентилятор", [off]) == nil)
    #expect(calls("Выключи вентилятор через десять минут", [off]) == nil)
    #expect(calls("Выключи вентилятор, если станет холодно", [off]) == nil)
    #expect(calls("Выключи всё кроме вентилятора", [off]) == nil)
    #expect(calls("Я выключил вентилятор сам", [off]) == nil)
    // It took "off" from the step before.
    #expect(
      calls("Закрой шторы и включи лампу", [.init(kind: .close, what: "шторы"), .init(kind: .off, what: "лампу")])
        == nil)
    // Something else was wanted as well.
    #expect(calls("Выключи вентилятор и закрой шторы", [off]) == nil)
    #expect(calls("Выключи вентилятор", [off, .init(kind: .lookup)]) == nil)
    // No such device, or a word that was never said.
    #expect(calls("Включи его обратно", [.init(kind: .on, what: "его")]) == nil)
    #expect(calls("Выключи лампу", [off]) == nil)
    #expect(calls("Свет не на кухне включи", [.init(kind: .on, what: "свет на кухне")]) == nil)
  }

  // MARK: - Tasks

  @Test func addsTasks() {
    #expect(
      calls("Создай задачу на сегодня купить молоко", [.init(kind: .addTask, what: "купить молоко", when: "сегодня")])
        == ["add_task confirmation=Записала на сегодня., day=2026-12-28, text=Купить молоко"])
    #expect(
      calls(
        "Запиши на завтра забрать посылку на почте и купить хлеб",
        [
          .init(kind: .addTask, what: "забрать посылку на почте", when: "завтра"),
          .init(kind: .addTask, what: "купить хлеб", when: "завтра"),
        ]) == [
          "add_task confirmation=Записала на завтра., day=2026-12-29, text=Забрать посылку на почте",
          "add_task confirmation=Записала на завтра., day=2026-12-29, text=Купить хлеб",
        ])
    // The model changed the verb, the words of user count.
    #expect(
      calls("Добавь задачу позвонить врачу", [.init(kind: .addTask, what: "звонить врачу")])
        == ["add_task confirmation=Записала., text=Позвонить врачу"])
    // A day in the middle.
    #expect(
      calls("Запиши купить в пятницу молоко", [.init(kind: .addTask, what: "купить молоко", when: "в пятницу")])
        == ["add_task confirmation=Записала на пятницу., day=2027-01-01, text=Купить молоко"])
    #expect(
      calls(
        "Add buy milk to my list for tomorrow", [.init(kind: .addTask, what: "buy milk", when: "tomorrow")], Self.lists,
        .english) == ["add_task confirmation=Added for tomorrow., day=2026-12-29, text=Buy milk"])
  }

  @Test func leavesUnclearTasks() {
    let milk = LocalStep(kind: .addTask, what: "купить молоко")
    #expect(calls("Не добавляй задачу купить молоко", [milk]) == nil)
    #expect(calls("Добавь задачу купить молоко, а нет, хлеб", [milk]) == nil)
    #expect(calls("Добавь задачу купить молоко завтра в девять", [milk]) == nil)
    #expect(calls("Добавь молоко в список покупок", [.init(kind: .addTask, what: "молоко")]) == nil)
    // Nobody has asked to write it down.
    #expect(calls("Надо бы купить молоко", [milk]) == nil)
    // Made up by the model.
    #expect(calls("Создай задачу", [milk]) == nil && calls("Создай задачу", [.init(kind: .addTask)]) == nil)
    #expect(
      calls("Напоминай каждый понедельник вынести мусор", [.init(kind: .addTask, what: "вынести мусор")]) == nil)
  }

  @Test func ticksOffAndDeletes() {
    #expect(
      calls("Я купил молоко, отметь", [.init(kind: .finishTask, what: "купить молоко")])
        == ["complete_tasks confirmation=Отметила., tasks=Купить молоко"])
    #expect(
      calls("Задача полить цветы готова", [.init(kind: .finishTask, what: "полить цветы")])
        == ["complete_tasks confirmation=Отметила., tasks=Полить цветы"])
    #expect(
      calls("Удали задачу купить молоко", [.init(kind: .deleteTask, what: "купить молоко")])
        == ["delete_tasks confirmation=Удалила., tasks=Купить молоко"])
    #expect(
      calls("Удали все задачи на сегодня", [.init(kind: .deleteTask, what: "все задачи", when: "на сегодня")])
        == ["delete_tasks all_of=today, confirmation=Удалила."])
    #expect(
      calls("Удали все задачи", [.init(kind: .deleteTask, what: "все задачи")])
        == ["delete_tasks all_of=everything, confirmation=Удалила."])
    // Two fit, none fits, another day, no word of tasks, an exception.
    #expect(calls("Удали задачу полить", [.init(kind: .deleteTask, what: "полить")]) == nil)
    #expect(calls("Удали задачу купить хлеб", [.init(kind: .deleteTask, what: "купить хлеб")]) == nil)
    #expect(calls("Удали все задачи на пятницу", [.init(kind: .deleteTask, what: "все задачи")]) == nil)
    #expect(calls("Удали всё", [.init(kind: .deleteTask, what: "всё")]) == nil)
    #expect(calls("Удали все задачи кроме молока", [.init(kind: .deleteTask, what: "все задачи")]) == nil)
    #expect(calls("Я купил молоко", [.init(kind: .finishTask, what: "купить молоко")]) == nil)
  }

  @Test func movesATask() {
    #expect(
      calls("Перенеси полить цветы на завтра", [.init(kind: .moveTask, what: "полить цветы", when: "на завтра")])
        == ["change_task confirmation=Перенесла на завтра., day=2026-12-29, task=Полить цветы"])
    #expect(calls("Перенеси полить цветы", [.init(kind: .moveTask, what: "полить цветы")]) == nil)
    #expect(calls("Перенеси полить на завтра", [.init(kind: .moveTask, what: "полить")]) == nil)
  }

  @Test func readsTasks() {
    let read = [LocalStep(kind: .readTasks)]
    #expect(result("Какие у меня задачи на сегодня?", read) == .readTasks(day: 0))
    #expect(result("Что у меня в списке на завтра", read) == .readTasks(day: 1))
    #expect(result("What do I have to do today?", read, Self.lists, .english) == .readTasks(day: 0))
    #expect(result("Покажи все задачи", read) == .readTasks(day: nil))
    #expect(result("Какие задачи на сегодня самые важные?", read) == nil)
    #expect(result("Какие задачи на пятницу?", read) == nil)
    #expect(result("Что у меня сегодня?", read) == nil)
  }

  // MARK: - Timers and reminders

  @Test func timers() {
    // The model puts the length into either field.
    #expect(
      calls("Поставь таймер на десять минут", [.init(kind: .setTimer, what: "десять минут")])
        == ["set_timer confirmation=Поставила на десять минут., label=десять минут, seconds=600"])
    #expect(
      calls("Поставь таймер на полтора часа для пирога", [.init(kind: .setTimer, what: "пирог", when: "полтора часа")])
        == ["set_timer confirmation=Поставила на полтора часа., label=пирог, seconds=5400"])
    // It answered in Russian, the words of user count.
    #expect(
      calls("Set a timer for 5 minutes", [.init(kind: .setTimer, what: "пять минут")], Self.lists, .english)
        == ["set_timer confirmation=The timer is set for five minutes., label=five minutes, seconds=300"])
    #expect(calls("Поставь таймер", [.init(kind: .setTimer)]) == nil)
    #expect(calls("Поставь два таймера на пять минут", [.init(kind: .setTimer, when: "пять минут")]) == nil)
    #expect(calls("Как поставить таймер на айфоне", [.init(kind: .setTimer)]) == nil)

    #expect(
      calls("Отмени таймер", [.init(kind: .cancelTimer, what: "таймер")])
        == ["cancel_timer_or_reminder confirmation=Отменила., numbers=2"])
    #expect(result("Отмени таймер", [.init(kind: .cancelTimer)], .init()) == .noTimers)
    #expect(result("Отмени таймер", [.init(kind: .cancelTimer)], .init(timers: [(1, 5), (2, 9)])) == nil)
    #expect(result("Сколько осталось на таймере?", [.init(kind: .readTimers)]) == .readTimer(left: 420))
  }

  @Test func reminders() {
    #expect(
      calls(
        "Напомни мне завтра в 9 утра позвонить в банк",
        [.init(kind: .setReminder, what: "звонить в банк", when: "завтра в 9 утра")])
        == ["set_reminder confirmation=Напомню завтра в девять утра., text=Позвонить в банк, time=2026-12-29T09:00"])
    #expect(
      calls("Напомни через два часа выключить духовку", [.init(kind: .setReminder, what: "выключить духовку")])
        == ["set_reminder confirmation=Напомню через два часа., text=Выключить духовку, time=2026-12-28T16:20"])
    // The hour is chosen here, so it is said.
    #expect(
      calls("Напомни завтра про поезд", [.init(kind: .setReminder, what: "поезд")])
        == ["set_reminder confirmation=Напомню завтра в девять часов., text=Поезд, time=2026-12-29T09:00"])
    // Over today.
    #expect(
      calls("Напомни в девять утра про поезд", [.init(kind: .setReminder, what: "поезд")])
        == ["set_reminder confirmation=Напомню завтра в девять утра., text=Поезд, time=2026-12-29T09:00"])
    #expect(
      calls(
        "Remind me on Friday at 6 pm to pay the bill", [.init(kind: .setReminder, what: "pay the bill")], Self.lists,
        .english)
        == [
          "set_reminder confirmation=I will remind you on Friday at six PM., text=Pay the bill, time=2027-01-01T18:00"
        ])
    // The model translated it and changed the day.
    #expect(
      calls(
        "Remind me on Friday at six pm to pay the bill",
        [.init(kind: .setReminder, what: "оплатить счет", when: "воскресенье в шесть")], Self.lists, .english) == nil)
    #expect(calls("Напомни купить хлеб", [.init(kind: .setReminder, what: "купить хлеб")]) == nil)
    #expect(calls("Напомни в шесть купить хлеб", [.init(kind: .setReminder, what: "купить хлеб")]) == nil)

    #expect(
      calls("Отмени напоминание про банк", [.init(kind: .cancelReminder, what: "банк")])
        == ["cancel_timer_or_reminder confirmation=Отменила., numbers=1"])
    #expect(calls("Отмени напоминание про врача", [.init(kind: .cancelReminder, what: "врача")]) == nil)
    #expect(
      calls("Отмени все напоминания", [.init(kind: .cancelReminder, what: "все напоминания")])
        == ["cancel_timer_or_reminder confirmation=Отменила., numbers=1+3"])
  }

  /// It takes one list for another.
  @Test func correctsTheKind() {
    #expect(
      calls("Останови таймер", [.init(kind: .off, what: "таймер")])
        == ["cancel_timer_or_reminder confirmation=Отменила., numbers=2"])
    #expect(
      calls("Удали напоминание позвонить в банк", [.init(kind: .deleteTask, what: "позвонить в банк")])
        == ["cancel_timer_or_reminder confirmation=Отменила., numbers=1"])
    #expect(
      calls("Отложи полить цветы на послезавтра", [.init(kind: .addTask, what: "полить цветы", when: "послезавтра")])
        == ["change_task confirmation=Перенесла на послезавтра., day=2026-12-30, task=Полить цветы"])
    #expect(
      calls(
        "Turn the fan off and open the blinds",
        [.init(kind: .off, what: "the fan"), .init(kind: .open, what: "the blinds")])
        == ["off Tower Fan", "open Window Blinds"])
  }

  @Test(arguments: [
    ("Почему небо голубое?", false), ("Какая погода", false), ("", false), ("Что приготовить на ужин", false),
    ("Не выключай свет", false), ("Выключи свет", true), ("Turn the fan off", true), ("Напомни купить хлеб", true),
    ("Какие у меня задачи", true),
  ])
  func onlyCommandsAreTakenApart(text: String, isCommand: Bool) {
    #expect(LocalRequest.mayBeDone(text) == isCommand)
  }

  @Test func nothingToDo() {
    #expect(result("", []) == nil && result("Привет", [.init(kind: .talk)]) == nil)
    #expect(result("Какие у меня напоминания", [.init(kind: .readReminders)]) == nil)
  }

  // MARK: - Words

  @Test func saysWhatThePhoneKnows() {
    let speech = Strings.Speech(.russian)
    #expect(speech.timeLeft(420) == "Осталось семь минут.")
    #expect(speech.timeLeft(7_260) == "Осталось два часа одна минута.")
    #expect(speech.timeLeft(20) == "Осталось двадцать секунд.")
    #expect(speech.atHour(15) == "в пятнадцать часов" && Strings.Speech(.english).atHour(15) == "at three PM")
    #expect(
      speech.tasks([(.today, ["Купить молоко", "Полить цветы"]), (.tomorrow, [])])
        == "На сегодня: Купить молоко и Полить цветы.")
    #expect(speech.tasks([(.today, [])]) == "Ничего не запланировано.")
  }

  @Test func fillersDoNotRepeatSoon() {
    let fillers = Fillers()
    let speech = Strings.Speech(.russian)
    #expect(Set(speech.thinkingFillers + speech.lookupFillers).count == 20)

    for isLookup in [true, false] {
      let said = (0..<60).map { _ in fillers.next(isLookup: isLookup, .russian) }
      #expect(said.allSatisfy((isLookup ? speech.lookupFillers : speech.thinkingFillers).contains))
      #expect(said.indices.dropFirst(5).allSatisfy { !said[($0 - 5)..<$0].contains(said[$0]) })
    }
  }

  @Test(arguments: [
    ("Включи свет", ConversationLanguage.russian), ("Turn on the light", .english), ("Включи YouTube", .russian),
    ("Включи Living Room Lamp", .english), ("Мия, включи пожалуйста Living Room", .russian),
    ("What does the word «привет» mean", .english),
  ])
  func mostWordsDecideTheLanguage(text: String, language: ConversationLanguage) {
    #expect(ConversationLanguage.of(text) == language)
  }

  @Test func oneWordDoesNotTell() {
    #expect(ConversationLanguage.of("Okay") == nil && ConversationLanguage.of("15") == nil)
  }
}
