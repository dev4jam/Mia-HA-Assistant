import Foundation

/// A day, a time or a length in the words of user: «завтра в девять утра», "in two hours", «полтора часа».
///
/// The small model of the phone finds the words, but it is not good at dates. So they are read here, and only when every
/// single word is understood and can mean one time. Everything else is for a big model.
nonisolated struct SpokenTime: Equatable, Sendable {
  enum Part: Equatable, Sendable { case morning, afternoon, evening, night }

  struct Moment: Equatable, Sendable {
    let date: Date
    /// User has named the day only.
    var isTimeChosenHere = false
    /// The time has passed today, so it is tomorrow.
    var isMovedToTomorrow = false
  }

  // MARK: - Properties

  /// Days from today.
  private(set) var day: Int?
  private(set) var hour: Int?
  private(set) var minute = 0
  private(set) var part: Part?
  /// Counted from now, in seconds.
  private(set) var after: Double?
  /// The words that made it up, with their preposition and with numbers as words.
  private(set) var words: [String] = []

  var isEmpty: Bool { day == nil && hour == nil && part == nil && after == nil }

  /// Only a day, as a task needs it.
  var isDayOnly: Bool { hour == nil && part == nil && after == nil }

  // MARK: - Initialization

  /// `nil` when a word is left that is not understood. No words at all are fine.
  init?(_ text: [String], now: Date, calendar: Calendar = .current) {
    let today = calendar.component(.weekday, from: now)
    var index = 0
    var start: Int?

    while index < text.count {
      let from = start ?? index

      guard let next = read(text, at: index, preposition: start.map { text[$0] }, today: today) else {
        guard SpokenWords.fillers.contains(text[index]) else { return nil }

        // Only the last one belongs to what follows.
        start = Self.prepositions.contains(text[index]) ? index : start
        index += 1

        continue
      }

      words += SpokenWords.spelled(Array(text[from..<next])).map(Self.written)
      start = nil
      index = next
    }

    guard after == nil || (day == nil && hour == nil && part == nil), hour != nil || part == nil,
      hour == nil || resolved != nil
    else { return nil }
  }

  // MARK: - Interface

  /// `nil` when it is over or could mean two times.
  func moment(now: Date, calendar: Calendar = .current) -> Moment? {
    if let after {
      let date = now.addingTimeInterval(after)
      // Reminders are kept to the minute.
      let rounded = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 60).rounded(.up) * 60)

      return Moment(date: rounded)
    }

    guard let day = calendar.date(byAdding: .day, value: day ?? 0, to: calendar.startOfDay(for: now)), !isEmpty else {
      return nil
    }

    guard let hour = resolved else {
      guard let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { return nil }

      if morning > now { return Moment(date: morning, isTimeChosenHere: true) }

      let next = calendar.nextDate(after: now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime)

      return next.flatMap {
        calendar.isDate($0, inSameDayAs: now) ? Moment(date: $0, isTimeChosenHere: true) : nil
      }
    }

    guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return nil }

    if date > now { return Moment(date: date) }

    // «В девять» in the afternoon may be tonight or tomorrow.
    guard self.day == nil, part != nil || hour >= 13 else { return nil }

    return calendar.date(byAdding: .day, value: 1, to: date).map { Moment(date: $0, isMovedToTomorrow: true) }
  }

  /// A length and nothing else: «десять минут», "an hour".
  static func length(_ text: [String]) -> (seconds: Double, words: [String])? {
    var index = 0

    while index < text.count, SpokenWords.fillers.contains(text[index]), length(text, at: index) == nil { index += 1 }

    guard let found = length(text, at: index), found.days == 0,
      text[found.next...].allSatisfy(SpokenWords.fillers.contains)
    else { return nil }

    return (found.seconds, SpokenWords.spelled(Array(text[index..<found.next])))
  }

  /// Belongs to a time and hardly to the name of a thing.
  static func isTimeWord(_ word: String) -> Bool {
    units[word] != nil || days[word] != nil || weekdays[word] != nil || parts[word] != nil
      || SpokenWords.number([word], at: 0) != nil || ["полчаса", "полтора", "полторы", "half"].contains(word)
  }

  // MARK: - Private

  private static let prepositions: Set = ["в", "во", "на", "к", "через", "по", "at", "on", "in", "for", "by"]
  private static let days = ["сегодня": 0, "завтра": 1, "послезавтра": 2, "today": 0, "tomorrow": 1]
  private static let weekdays = [
    "воскресенье": 1, "понедельник": 2, "вторник": 3, "среду": 4, "среда": 4, "четверг": 5, "пятницу": 6,
    "пятница": 6, "субботу": 7, "суббота": 7, "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5,
    "friday": 6, "saturday": 7,
  ]
  private static let parts: [String: Part] = [
    "утра": .morning, "утром": .morning, "дня": .afternoon, "днем": .afternoon, "вечера": .evening,
    "вечером": .evening, "ночи": .night, "am": .morning, "pm": .afternoon, "morning": .morning,
    "afternoon": .afternoon, "evening": .evening,
  ]
  private static let units: [String: Double] = [
    "секунд": 1, "секунду": 1, "секунды": 1, "минут": 60, "минуту": 60, "минуты": 60, "минутку": 60, "час": 3_600,
    "часа": 3_600, "часов": 3_600, "часик": 3_600, "second": 1, "seconds": 1, "minute": 60, "minutes": 60,
    "hour": 3_600, "hours": 3_600,
    "день": 86_400, "дня": 86_400, "дней": 86_400, "неделю": 604_800, "недели": 604_800, "day": 86_400,
    "days": 86_400, "week": 604_800, "weeks": 604_800,
  ]
  private static let hourWords: Set = ["час", "часа", "часов", "oclock"]

  private static func written(_ word: String) -> String {
    ["am", "pm"].contains(word)
      ? word.uppercased() : word.hasSuffix("day") && weekdays[word] != nil ? word.capitalized : word
  }

  /// Reads one thing and returns where the next begins.
  private mutating func read(_ text: [String], at index: Int, preposition: String?, today: Int) -> Int? {
    let word = text[index]

    if ["через", "in"].contains(word), let length = Self.length(text, at: index + 1) {
      guard after == nil, day == nil else { return nil }

      if length.days > 0 { day = length.days } else { after = length.seconds }

      // The preposition is a part of it.
      return length.next
    }

    if text[index...].starts(with: ["day", "after", "tomorrow"]) { return set(day: 2) ? index + 3 : nil }

    if let distance = Self.days[word] { return set(day: distance) ? index + 1 : nil }

    if let weekday = Self.weekdays[word] {
      let distance = (weekday - today + 7) % 7

      // "On Monday" said on a Monday may be both.
      return distance > 0 && set(day: distance) ? index + 1 : nil
    }

    if ["полдень", "noon"].contains(word), hour == nil {
      hour = 12

      return index + 1
    }

    if let found = Self.parts[word] { return set(found) ? index + 1 : nil }

    return clock(text, at: index, preposition: preposition)
  }

  private mutating func clock(_ text: [String], at index: Int, preposition: String?) -> Int? {
    guard hour == nil else { return nil }

    // «В час дня».
    if text[index] == "час", preposition == "в" {
      hour = 1

      return index + 1
    }

    guard let found = SpokenWords.number(text, at: index), (0...23).contains(found.value) else { return nil }

    var next = found.next
    var isClear = preposition != nil

    if next < text.count, Self.hourWords.contains(text[next]) {
      next += 1
      isClear = true
    } else if next + 1 < text.count, text[next] == "o", text[next + 1] == "clock" {
      next += 2
      isClear = true
    }

    if let minutes = SpokenWords.number(text, at: next, isAfterHour: true), minutes.value < 60 {
      minute = minutes.value
      next = minutes.next

      if next < text.count, Self.units[text[next]] == 60 { next += 1 }
    }

    if next < text.count, Self.parts[text[next]] != nil { isClear = true }

    // "9 p.m."
    if next + 1 < text.count, ["a", "p"].contains(text[next]), text[next + 1] == "m" {
      guard set(text[next] == "a" ? .morning : .afternoon) else { return nil }

      isClear = true
      next += 2
    }

    // «На два часа» is a length as well.
    guard isClear, !(preposition == "for") else { return nil }

    hour = found.value

    return next
  }

  private mutating func set(day value: Int) -> Bool {
    guard day == nil, after == nil else { return false }

    day = value

    return true
  }

  private mutating func set(_ value: Part) -> Bool {
    guard part == nil || part == value else { return false }

    part = value

    return true
  }

  /// `nil` when the hour is unknown or could be in the morning and in the evening.
  private var resolved: Int? {
    guard let hour else { return nil }

    return switch part {
    case .morning: (1...11).contains(hour) ? hour : nil
    case .afternoon: hour == 12 ? 12 : (1...11).contains(hour) ? hour + 12 : nil
    case .evening: (4...11).contains(hour) ? hour + 12 : hour >= 16 ? hour : nil
    case .night: (1...4).contains(hour) ? hour : nil
    case nil: hour >= 8 ? hour : nil
    }
  }

  /// «Два часа», «час двадцать минут», «полчаса», "half an hour".
  private static func length(_ text: [String], at start: Int) -> (seconds: Double, days: Int, next: Int)? {
    var seconds = 0.0
    var index = start
    var smallest = Double.infinity

    while index < text.count {
      var amount = 1.0
      var next = index

      if text[index] == "полчаса" {
        seconds += 1_800
        index += 1
        smallest = 1

        continue
      }

      if ["полтора", "полторы"].contains(text[index]) {
        amount = 1.5
        next += 1
      } else if text[index...].starts(with: ["half", "an"]) || text[index...].starts(with: ["half", "a"]) {
        amount = 0.5
        next += 2
      } else if ["a", "an"].contains(text[index]) {
        next += 1
      } else if let number = SpokenWords.number(text, at: index) {
        amount = Double(number.value)
        next = number.next
      }

      // «Час двадцать».
      if smallest == 3_600, next > index, next == text.count, (1..<60).contains(amount) {
        seconds += amount * 60
        index = next

        break
      }

      // Every unit once, the big ones first.
      guard next < text.count, let unit = units[text[next]], unit < smallest, amount > 0 else { break }

      seconds += amount * unit
      smallest = unit
      index = next + 1
    }

    guard index > start else { return nil }

    let days = seconds / 86_400

    // Hours together with days are rare and easily wrong.
    guard days < 1 || days == days.rounded() else { return nil }

    return (seconds, days < 1 ? 0 : Int(days), index)
  }
}

/// Numbers and small words as the recognition writes them.
nonisolated enum SpokenWords {
  /// They carry nothing by themselves.
  static let fillers: Set = [
    "а", "и", "ну", "так", "вот", "мне", "меня", "мой", "мои", "моих", "моей", "еще", "же", "ка", "пожалуйста", "мия",
    "можешь", "давай", "в", "во", "на", "к", "ко", "с", "со", "по", "для", "про", "о", "об", "у", "через", "теперь",
    "сейчас", "там", "a", "an", "the", "and", "my", "me", "i", "for", "on", "at", "in", "by", "to", "of", "please",
    "mia", "can", "you", "could", "now", "about", "hey", "from",
  ]
  private static let units: [String: Int] = [
    "ноль": 0, "один": 1, "одну": 1, "одна": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5, "шесть": 6,
    "семь": 7, "восемь": 8, "девять": 9, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
    "eight": 8, "nine": 9,
  ]
  private static let teens: [String: Int] = [
    "десять": 10, "одиннадцать": 11, "двенадцать": 12, "тринадцать": 13, "четырнадцать": 14, "пятнадцать": 15,
    "шестнадцать": 16, "семнадцать": 17, "восемнадцать": 18, "девятнадцать": 19, "ten": 10, "eleven": 11,
    "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
    "nineteen": 19,
  ]
  private static let tens: [String: Int] = [
    "двадцать": 20, "тридцать": 30, "сорок": 40, "пятьдесят": 50, "twenty": 20, "thirty": 30, "forty": 40,
    "fifty": 50,
  ]

  /// Up to 59, or whatever is written in digits. After an hour «двадцать пять» is one number too, and so is «05».
  static func number(_ text: [String], at index: Int, isAfterHour: Bool = false) -> (value: Int, next: Int)? {
    guard text.indices.contains(index) else { return nil }

    let word = text[index]

    if let value = Int(word) { return (value, index + 1) }

    if let ten = tens[word] {
      guard index + 1 < text.count, let unit = units[text[index + 1]], unit > 0 else { return (ten, index + 1) }

      return (ten + unit, index + 2)
    }

    // «Девять ноль пять».
    if isAfterHour, units[word] == 0, let next = number(text, at: index + 1) { return next }

    return (teens[word] ?? units[word]).map { ($0, index + 1) }
  }

  /// «5 минут» is «пять минут», and «1 минуту» is «одну минуту»: the voice reads words better than digits.
  static func spelled(_ words: [String]) -> [String] {
    words.enumerated().map { index, word in
      guard let value = Int(word) else { return word }

      let next = index + 1 < words.count ? words[index + 1] : ""
      let isRussian = words.contains { $0.contains { ("а"..."я").contains($0) } }

      return spelled(
        value, isRussian: isRussian, isFeminine: ["минут", "секунд", "недел"].contains(where: next.hasPrefix),
        isSubject: next.hasSuffix("а"))
    }
  }

  static func spelled(_ value: Int, isRussian: Bool, isFeminine: Bool, isSubject: Bool = false) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .spellOut
    formatter.locale = Locale(identifier: isRussian ? "ru_RU" : "en_US")
    let text = formatter.string(from: NSNumber(value: value)) ?? "\(value)"

    guard isRussian, isFeminine else { return text }

    if text.hasSuffix("один") { return text.dropLast(4) + (isSubject ? "одна" : "одну") }

    return text.hasSuffix("два") ? text.dropLast(3) + "две" : text
  }
}
