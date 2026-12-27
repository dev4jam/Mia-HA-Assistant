import Foundation
import Observation

nonisolated enum TaskError: Error, Equatable {
  case notSet
  case badAddress
  /// Refused, or without the right to write.
  case badToken
  case notFound
  /// The file has no heading for today.
  case noToday
  case unreachable
  case notSaved
  case server(Int)
}

/// The to-do list of the user: a Markdown file in a GitHub repository. Every change is a commit, so nothing is lost and
/// other programs that use the file see it.
@Observable
final class TaskList {
  enum State: Equatable {
    case notSet
    case connecting
    case ready(open: Int)
    case failed(TaskError)
  }

  // MARK: - Properties

  private(set) var state = State.notSet
  private(set) var categories: [String] = []

  var repository: String { defaults.string(forKey: "tasksRepository") ?? "" }
  var path: String { defaults.string(forKey: "tasksPath") ?? "" }
  var isSet: Bool { !repository.isEmpty }

  @ObservationIgnored private let store: SecretStore
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let session: URLSession

  private static let tokenName = "tasksToken"
  private static let attempts = 3

  // MARK: - Initialization

  init(store: SecretStore, defaults: UserDefaults, session: URLSession) {
    self.store = store
    self.defaults = defaults
    self.session = session
  }

  // MARK: - Interface

  /// Reads the file and keeps the address and the token only when that works.
  func connect(repository: String, path: String, token: String) async {
    guard let file = GitHubFile(repository: repository, path: path, token: token, session: session) else {
      state = .failed(.badAddress)

      return
    }

    state = .connecting

    do {
      let tasks = TaskFile(try await file.read().text)

      guard tasks.isUsable else { throw TaskError.noToday }

      do { try store.save(Data(file.token.utf8), as: Self.tokenName) } catch { throw TaskError.notSaved }

      defaults.set(file.repository, forKey: "tasksRepository")
      defaults.set(file.path, forKey: "tasksPath")
      show(tasks)
    } catch {
      state = .failed(error as? TaskError ?? .unreachable)
    }
  }

  func refresh() async {
    guard isSet, state != .connecting else { return }

    do { _ = try await read() } catch { state = .failed(error as? TaskError ?? .unreachable) }
  }

  func disconnect() {
    try? store.save(Data(), as: Self.tokenName)
    defaults.removeObject(forKey: "tasksRepository")
    defaults.removeObject(forKey: "tasksPath")
    categories = []
    state = .notSet
  }

  func read() async throws -> TaskFile {
    let tasks = TaskFile(try await file().read().text)
    show(tasks)

    return tasks
  }

  /// Reads, changes and writes. When somebody else has written meanwhile, it starts again with the new file.
  /// Returns `nil` and writes nothing when `edit` returns `nil`.
  func change(_ message: String, _ edit: (inout TaskFile) -> String?) async throws -> String? {
    let file = try file()

    for attempt in 1...Self.attempts {
      let (text, version) = try await file.read()
      var tasks = TaskFile(text)

      guard let result = edit(&tasks) else { return nil }

      if try await file.write(tasks.text, over: version, message: message) {
        show(tasks)

        return result
      }

      if attempt < Self.attempts { try await Task.sleep(for: .milliseconds(300 * attempt)) }
    }

    throw TaskError.unreachable
  }

  // MARK: - Private

  private func file() throws -> GitHubFile {
    let token = (try? store.load(Self.tokenName)).map { String(decoding: $0, as: UTF8.self) } ?? ""

    guard isSet, let file = GitHubFile(repository: repository, path: path, token: token, session: session) else {
      throw TaskError.notSet
    }

    return file
  }

  private func show(_ tasks: TaskFile) {
    categories = tasks.categories
    state = .ready(open: tasks.open(.today).count)
  }
}
