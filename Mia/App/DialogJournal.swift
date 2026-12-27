#if DEBUG
  import Foundation

  /// The latest dialogs in `Documents/dialog.json`, to see why an answer went wrong. Only in debug builds, stays on the
  /// phone until somebody copies it over the cable.
  struct DialogJournal {
    struct Entry: Codable {
      let date: Date
      /// As the model got it.
      let asked: String
      let answer: String
      let status: String
      let tools: [String]
    }

    static let limit = 100

    var file = URL.documentsDirectory.appending(path: "dialog.json")

    var entries: [Entry] {
      (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func add(asked: String, answer: ChatMessage?, input: [InputItem]) {
      let tools = input.compactMap { item -> String? in
        switch item {
        case .call(let call): "\(call.name) \(call.arguments)"
        case .output(_, let text): "= \(text.prefix(300))"
        default: nil
        }
      }
      let entry = Entry(
        date: .now, asked: asked, answer: answer?.text ?? "", status: answer.map { "\($0.status)" } ?? "", tools: tools)
      let data = try? JSONEncoder().encode(Array((entries + [entry]).suffix(Self.limit)))
      try? data?.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
  }
#endif
