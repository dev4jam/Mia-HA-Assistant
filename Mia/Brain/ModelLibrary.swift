import Foundation
import Observation

/// The models of the signed-in ChatGPT account, then those of Claude when it is connected.
@Observable
final class ModelLibrary {
  var models: [Model] { own + claude.models }
  private var own: [Model]
  private(set) var error: BrainError?
  private(set) var isLoading = false

  @ObservationIgnored private let client: ResponsesClient
  @ObservationIgnored private let claude: ClaudeAccount

  init(client: ResponsesClient, claude: ClaudeAccount, models: [Model] = []) {
    self.client = client
    self.claude = claude
    own = models
  }

  func load() async {
    guard !isLoading else { return }

    isLoading = true
    defer { isLoading = false }

    await claude.refresh()

    do {
      own = try await client.models()
      error = own.isEmpty ? .noModel : nil
    } catch is CancellationError {
      return
    } catch {
      self.error = error as? BrainError ?? .network
    }
  }

  /// The list belongs to one account, so it goes away with it.
  func clear() {
    own = []
    error = nil
  }
}
