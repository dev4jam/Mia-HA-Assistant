import ActivityKit
import Foundation
import Observation
import UIKit

/// What of Mia is seen outside the app while she listens: a Live Activity with her state, notifications with answers.
final class Presence {
  /// Everything that matters outside, compared as a whole, so that nothing is sent twice.
  struct Picture: Equatable {
    var isOn = false
    var content = TalkActivity.ContentState(state: "", symbol: "", isLive: false, text: "")
    var answer: Answer?
    /// Why Mia does not hear.
    var problem: String?
  }

  struct Answer: Equatable {
    let id: UUID
    let question: String
    let text: String
  }

  // MARK: - Properties

  private let notifier: Notifier
  private var activity: Activity<TalkActivity>?
  private var watching: Task<Void, Never>?
  private var refreshing: Task<Void, Never>?
  private var worrying: Task<Void, Never>?
  private var last = Picture()

  /// Without news for this long the lock screen says that Mia sleeps: the app may have been closed.
  private static let lifetime: TimeInterval = 900
  /// Most problems with the sound are over after the next try.
  private static let patience = Duration.seconds(20)

  // MARK: - Initialization

  init(_ notifier: Notifier) { self.notifier = notifier }

  // MARK: - Interface

  func start(_ picture: @escaping @MainActor () -> Picture) {
    // Left over from an app that was closed by force.
    for old in Activity<TalkActivity>.activities { Self.end(old) }

    watching = Task { [weak self] in
      for await picture in Observations(picture) { self?.show(picture) }
    }
    refreshing = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(Self.lifetime / 2))
        self?.refresh()
      }
    }
  }

  /// The app is in front again. The system ends an activity after eight hours, a new one can only be started here.
  func appear() {
    notifier.clearConversation()

    if last.isOn { open(last.content) }
  }

  // MARK: - Private

  private func show(_ picture: Picture) {
    let old = last
    last = picture

    if picture.isOn {
      if activity == nil { open(picture.content) } else if picture.content != old.content { refresh() }
    } else if let activity {
      Self.end(activity)
      self.activity = nil
    }

    if let answer = picture.answer, answer != old.answer { notifier.show(answer: answer.text, to: answer.question) }

    guard picture.problem != old.problem else { return }

    worrying?.cancel()
    worrying = picture.problem.map { problem in
      Task { [notifier] in
        if (try? await Task.sleep(for: Self.patience)) != nil { notifier.show(problem: problem) }
      }
    }
  }

  private func open(_ content: TalkActivity.ContentState) {
    if let activity, activity.activityState == .active || activity.activityState == .stale { return refresh() }

    guard ActivityAuthorizationInfo().areActivitiesEnabled, UIApplication.shared.applicationState != .background
    else { return }

    activity = try? Activity.request(
      attributes: TalkActivity(asleep: Strings.Activity.asleep), content: Self.content(content))
  }

  private func refresh() {
    guard let activity, last.isOn else { return }

    let content = Self.content(last.content)
    // The activity may be used from any thread, it is only not marked as such.
    nonisolated(unsafe) let safe = activity
    Task { await safe.update(content) }
  }

  private static func content(_ state: TalkActivity.ContentState) -> ActivityContent<TalkActivity.ContentState> {
    ActivityContent(state: state, staleDate: .now.addingTimeInterval(lifetime))
  }

  private static func end(_ activity: Activity<TalkActivity>) {
    nonisolated(unsafe) let safe = activity
    Task { await safe.end(nil, dismissalPolicy: .immediate) }
  }
}

extension AppModel {
  /// What is worth knowing while another app is open.
  var picture: Presence.Picture {
    let texts = Strings.Speech(settings.language)
    let problem = sound.isInterrupted ? nil : talk.problem
    var picture = Presence.Picture()
    picture.isOn = talk.phase != .off
    picture.problem = problem.map(texts.problem)

    if let answer = conversation.messages.last, answer.role == .assistant, answer.status == .done, !answer.text.isEmpty,
      let question = conversation.messages.dropLast().last
    {
      picture.answer = .init(id: answer.id, question: question.text, text: answer.text)
    }

    let timer = countdown(texts)
    picture.content = .init(
      state: problem == nil ? mood.text(texts) : texts.off, symbol: problem == nil ? mood.symbol : "mic.slash",
      isLive: mood == .listening,
      text: mood == .ringing ? texts.due(alerts.due) : picture.problem ?? picture.answer?.text ?? texts.hint,
      timer: timer)

    return picture
  }

  /// What ends next: a timer or the running part of a pomodoro.
  private func countdown(_ texts: Strings.Speech) -> TalkActivity.Countdown? {
    let timer = alerts.alerts.first(where: \.isTimer).map {
      TalkActivity.Countdown(text: $0.text, start: $0.start, end: $0.date)
    }

    guard let current = pomodoro.current, current.pause == nil else { return timer }

    let end = current.end(of: pomodoro.index)
    let part = TalkActivity.Countdown(
      text: texts.pomodoroLabel(current, pomodoro.index),
      start: end.addingTimeInterval(-Pomodoro.parts[pomodoro.index].length), end: end)

    return timer.map { $0.end <= end ? $0 : part } ?? part
  }
}

extension TalkMood {
  func text(_ texts: Strings.Speech) -> String {
    switch self {
    case .off: texts.off
    case .waiting: texts.ready
    case .listening: texts.listening
    case .thinking: texts.thinking
    case .speaking: texts.speaking
    case .ringing: texts.ringing
    }
  }

  var symbol: String {
    switch self {
    case .off: "mic.slash"
    case .waiting: "ear"
    case .listening: "waveform"
    case .thinking: "ellipsis"
    case .speaking: "speaker.wave.2"
    case .ringing: "bell"
    }
  }
}
