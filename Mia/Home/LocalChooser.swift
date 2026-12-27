import Foundation
import FoundationModels

/// Asks Apple's model on this phone which of a few devices is meant. Nothing goes over the network.
///
/// It is asked for all lines that fit, and only a single one counts. Asked for the one that is meant, it guessed: 9 of 16
/// wrong on an iPhone 16 Pro Max. Asked this way none was wrong, the rest it left open.
nonisolated enum LocalChooser {
  @Generable
  struct Fitting {
    @Guide(description: "The numbers of all lines that fit the request. Empty when none fits")
    var numbers: [Int]
  }

  /// More lines make the small model guess.
  private static let limit = 20

  static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

  /// `nil` when the model is not there or not sure.
  static func choose(_ words: String, from devices: [AppleDevice]) async -> AppleDevice? {
    guard isAvailable, (2...limit).contains(devices.count) else { return nil }

    let session = LanguageModelSession(
      instructions: """
        You get a request about a smart home and a numbered list of devices. Find every line the request could mean. A \
        request that names no particular device fits all lines of its kind.
        """)
    let list = devices.enumerated().map { index, device in
      "\(index + 1). \(device.names.joined(separator: " / ")), \(device.kind.rawValue), room: \(device.room ?? "none")"
    }
    let prompt = "Devices:\n\(list.joined(separator: "\n"))\n\nRequest: \(words)"
    let options = GenerationOptions(sampling: .greedy, maximumResponseTokens: 80)
    let answer = try? await session.respond(to: prompt, generating: Fitting.self, options: options)

    return answer.flatMap { single($0.content.numbers, of: devices) }
  }

  static func single(_ numbers: [Int], of devices: [AppleDevice]) -> AppleDevice? {
    guard numbers.count == 1, let index = numbers.first.map({ $0 - 1 }), devices.indices.contains(index) else {
      return nil
    }

    return devices[index]
  }
}
