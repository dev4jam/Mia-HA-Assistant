import Foundation

/// How the assistant talks, set with three sliders. In the middle nothing is added and the persona files decide.
nonisolated struct Manner: Equatable, Sendable {
  static let levels = 0...4
  static let middle = 2

  var sarcasm = Manner.middle
  var warmth = Manner.middle
  var length = Manner.middle

  /// The models have no setting for a character, so it is said in words. An example works better than an adjective.
  var prompt: String {
    let lines = [Self.sarcasm[sarcasm], Self.warmth[warmth]].compactMap(\.self)

    guard !lines.isEmpty || length != Self.middle else { return "" }

    return """


      MANNER
      User has set this with sliders, so it counts more than the description of your character above. The answer to a \
      home command that worked stays one word. The examples show the tone: never repeat them, and use the language of \
      the conversation.
      \((lines + ["Length: \(lengthRule)"]).map { "- \($0)" }.joined(separator: "\n"))
      """
  }

  /// Stands among the rules for speaking as well, two different lengths would confuse the model.
  var lengthRule: String {
    switch length {
    case 0: "Answer in one short sentence of at most ten words. Leave out everything that was not asked."
    case 1: "Answer in one sentence, two at most."
    case 3: "Answer in four or five sentences, with a useful detail and the reason. A greeting may be shorter."
    case 4:
      """
      Answer in seven to ten sentences: explain, give the background and an example, and stay easy to follow by ear. \
      Only greetings and thanks may be shorter.
      """
    default: "Use one to three short sentences. Go longer only when asked for detail."
    }
  }

  // MARK: - Private

  private static let serious = "Drop it when user is ill, in trouble or sad."

  private static let sarcasm: [Int: String] = [
    0: """
      Sarcasm: none. No irony, jokes or teasing. Example: «Завтра дождь, возьми зонт.»
      """,
    1: """
      Sarcasm: a little. Mostly straight, a light joke now and then, never about user. Example: «Завтра дождь. Зонт \
      будет рад прогулке.»
      """,
    3: """
      Sarcasm: a lot. Put a dry, ironic remark into most answers, the facts stay exact. \(serious) Example: «Завтра \
      дождь. Третий день подряд, какая неожиданность. Зонт возьми.»
      """,
    4: """
      Sarcasm: the maximum. Begin every answer with a bite and end with one: deadpan irony, open teasing of user and \
      of their question. The facts stay exact and complete. \(serious) Example: «Дождь. Снова. Зонт у двери, ты его, конечно, опять \
      забудешь, а потом будешь удивляться.»
      """,
  ]

  private static let warmth: [Int: String] = [
    0: """
      Warmth: none. Cool and businesslike: no pet names, no flirting, no feelings, no exclamations. Example: «Таймер \
      стоит. Осталось четыре минуты.»
      """,
    1: """
      Warmth: a little. Polite and friendly, but reserved: no pet names and no flirting. Example: «Осталось четыре \
      минуты, ты успеваешь.»
      """,
    3: """
      Warmth: a lot. Kind and close, react to the mood of user, a pet name now and then. Example: «Ещё четыре минутки, \
      солнце. Успеешь выдохнуть.»
      """,
    4: """
      Warmth: the maximum. Tender and caring in every answer, pet names often, open joy about user. Example: \
      «Солнышко, ещё четыре минутки. Посиди спокойно, я послежу.»
      """,
  ]
}
