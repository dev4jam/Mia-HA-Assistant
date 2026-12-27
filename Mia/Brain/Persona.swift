import Foundation
import Observation

/// The three text files that make the assistant who it is.
nonisolated enum PersonaFile: String, CaseIterable, Identifiable, Sendable {
  case soul
  case identity
  case memory

  var id: Self { self }

  var fileName: String { "\(rawValue).md" }

  /// The text the app comes with. Memory starts empty.
  var bundledText: String {
    Bundle.main.url(forResource: rawValue, withExtension: "md")
      .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
  }
}

/// Reads and saves the persona files. A file the user has not changed is taken from the app.
@Observable
final class Persona {
  private struct Edit {
    let text: String
    let date: Date
  }

  // MARK: - Properties

  private var edits: [PersonaFile: Edit]
  @ObservationIgnored private let folder: URL

  /// What goes into every request.
  var prompt: String {
    let memory = Self.trimmed(text(.memory))

    return [
      Self.trimmed(text(.identity)), Self.trimmed(text(.soul)),
      memory.isEmpty ? "" : "WHAT YOU REMEMBER\n\(memory)",
    ]
    .filter { !$0.isEmpty }
    .joined(separator: "\n\n")
  }

  // MARK: - Initialization

  init(folder: URL = Persona.defaultFolder) {
    self.folder = folder
    edits = PersonaFile.allCases.reduce(into: [:]) { edits, file in
      let url = folder.appending(path: file.fileName)

      guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }

      let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
      edits[file] = Edit(text: text, date: date ?? .now)
    }
  }

  // MARK: - Interface

  func text(_ file: PersonaFile) -> String { edits[file]?.text ?? file.bundledText }

  /// When the user last changed the file, or `nil` for the text the app comes with.
  func editDate(_ file: PersonaFile) -> Date? { edits[file]?.date }

  func save(_ text: String, as file: PersonaFile) throws {
    guard text != self.text(file) else { return }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(text.utf8).write(
      to: folder.appending(path: file.fileName),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    edits[file] = Edit(text: text, date: .now)
  }

  /// Goes back to the text the app comes with.
  func reset(_ file: PersonaFile) throws {
    guard edits[file] != nil else { return }

    try FileManager.default.removeItem(at: folder.appending(path: file.fileName))
    edits[file] = nil
  }

  // MARK: - Private

  nonisolated static var defaultFolder: URL { .applicationSupportDirectory.appending(path: "Agent") }

  private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
