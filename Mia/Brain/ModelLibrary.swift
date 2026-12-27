import Foundation
import Observation

/// The models available to the signed-in account.
@Observable
final class ModelLibrary {
  private(set) var models: [Model]
  private(set) var error: BrainError?
  private(set) var isLoading = false

  @ObservationIgnored private let client: ResponsesClient

  init(client: ResponsesClient, models: [Model] = []) {
    self.client = client
    self.models = models
  }

  func load() async {
    guard !isLoading else { return }

    isLoading = true
    defer { isLoading = false }

    do {
      models = try await client.models()
      error = models.isEmpty ? .noModel : nil
    } catch is CancellationError {
      return
    } catch {
      self.error = error as? BrainError ?? .network
    }
  }

  /// The list belongs to one account, so it goes away with it.
  func clear() {
    models = []
    error = nil
  }
}
