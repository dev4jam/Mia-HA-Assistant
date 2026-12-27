import Foundation
import SwiftData

/// A timer or a reminder as it is kept in the database.
@Model
final class AlertRecord {
  @Attribute(.unique) var id: UUID
  var number: Int
  /// Only a timer has one.
  var length: Double?
  var text: String
  var date: Date
  /// Only a reminder that comes back has these three.
  var rule: String?
  var anchor: Date?
  var series: UUID?

  init(_ alert: Alert) {
    id = alert.id
    number = alert.number
    length = if case .timer(let length) = alert.kind { length } else { nil }
    text = alert.text
    date = alert.date
    update(alert)
  }

  func update(_ alert: Alert) {
    text = alert.text
    date = alert.date
    number = alert.number
    rule = alert.repeats?.rule.rawValue
    anchor = alert.repeats?.anchor
    series = alert.repeats?.series
  }

  var alert: Alert {
    var alert = Alert(id: id, number: number, kind: length.map(Alert.Kind.timer) ?? .reminder, text: text, date: date)

    if let rule = rule.flatMap(Repeat.Rule.init), let anchor, let series {
      alert.repeats = Repeat(rule: rule, anchor: anchor, series: series)
    }

    return alert
  }
}

/// Keeps what the store has right now.
final class AlertBook {
  /// A context does not keep its container alive.
  private let container: ModelContainer
  private var context: ModelContext { container.mainContext }

  init(_ container: ModelContainer) { self.container = container }

  func load() -> [Alert] { records().map(\.alert) }

  func save(_ alerts: [Alert]) {
    var old = Dictionary(uniqueKeysWithValues: records().map { ($0.id, $0) })

    for alert in alerts {
      if let record = old.removeValue(forKey: alert.id) {
        record.update(alert)
      } else {
        context.insert(AlertRecord(alert))
      }
    }

    for record in old.values { context.delete(record) }

    try? context.save()
  }

  private func records() -> [AlertRecord] { (try? context.fetch(FetchDescriptor<AlertRecord>())) ?? [] }
}
