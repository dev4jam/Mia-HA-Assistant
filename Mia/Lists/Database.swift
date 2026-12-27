import Foundation
import SwiftData

/// Tasks, timers and reminders. Only on this device: no iCloud, no server.
enum Database {
  static let models: [any PersistentModel.Type] = [Todo.self, AlertRecord.self]

  /// When the file cannot be opened the lists still work, but they are gone with the next start.
  static func open(isStored: Bool = true) -> ModelContainer {
    let schema = Schema(models)
    let stored = ModelConfiguration(schema: schema, cloudKitDatabase: .none)

    if isStored, let container = try? ModelContainer(for: schema, configurations: stored) { return container }

    let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)

    do {
      return try ModelContainer(for: schema, configurations: memory)
    } catch {
      fatalError("The models of the database do not fit together: \(error)")
    }
  }
}
