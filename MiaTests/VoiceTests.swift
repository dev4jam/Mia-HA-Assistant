import CryptoKit
import Foundation
import Testing

@testable import Mia

struct SpokenTextTests {
  @Test(arguments: [
    ("**Готово**, гараж `закрыт`.", "Готово, гараж закрыт."),
    ("- Первое\n- Второе", "Первое Второе"),
    ("# Title\nText", "Title Text"),
    ("Смотри [тут](https://a.b/c).", "Смотри тут."),
    ("Это https://example.com/a?b=c вот", "Это вот"),
    ("Ура 🎉 да ❤️", "Ура да"),
    ("5 - 3 = 2", "5 - 3 = 2"),
    ("", ""),
  ])
  func removesWhatIsNotSpoken(text: String, result: String) {
    #expect(SpokenText.clean(text) == result)
  }

  @Test func knowsWords() {
    #expect(SpokenText.hasWords("7"))
    #expect(!SpokenText.hasWords("... !"))
  }
}

struct SentenceSplitterTests {
  private func split(_ text: String, by size: Int) -> [String] {
    var splitter = SentenceSplitter()
    var result: [String] = []
    var rest = Substring(text)

    while !rest.isEmpty {
      result += splitter.add(String(rest.prefix(size)))
      rest = rest.dropFirst(size)
    }

    return result + [splitter.finish()].compactMap(\.self)
  }

  @Test(arguments: [1, 3, 1_000])
  func cutsTheSameWayForAnyPieces(size: Int) {
    let text = "Гараж уже закрыт. Температура сейчас 21.5 градуса! Включить свет на кухне?"

    #expect(
      split(text, by: size) == [
        "Гараж уже закрыт.", "Температура сейчас 21.5 градуса!", "Включить свет на кухне?",
      ])
  }

  @Test func joinsShortSentences() {
    #expect(split("Ага. Сделала. Свет на кухне включён.", by: 1) == ["Ага. Сделала. Свет на кухне включён."])
  }

  @Test func keepsAbbreviationsTogether() {
    #expect(split("Купи хлеб, молоко и т. д. по списку.", by: 2) == ["Купи хлеб, молоко и т. д. по списку."])
  }

  @Test func newLinesEndSentences() {
    #expect(split("Первая длинная строка\nВторая длинная строка", by: 5).count == 2)
  }

  @Test func saysNothingForEmptyText() {
    #expect(split("", by: 1).isEmpty)
    #expect(split(" \n ... ", by: 1).isEmpty)
  }

  @Test func waitsForTheNextLetterAfterAMark() {
    var splitter = SentenceSplitter()

    #expect(splitter.add("Температура сейчас 21.").isEmpty)
    #expect(splitter.add("5 градуса.").isEmpty)
    #expect(splitter.finish() == "Температура сейчас 21.5 градуса.")
    #expect(splitter.finish() == nil)
  }
}

struct AudioLevelTests {
  @Test func measuresLoudness() {
    #expect(AudioLevel.of([Float]()) == 0)
    #expect(AudioLevel.of([0, 0]) == 0)
    #expect(abs(AudioLevel.of([0.1, -0.1]) - 0.5) < 0.001)
    #expect(AudioLevel.of([1, 1]) == 1)
  }
}

struct VoicePackTests {
  @Test func theWriterIsPinned() {
    let pack = VoicePack.writer
    #expect(pack.files.allSatisfy { $0.sha256.count == 64 && $0.size > 0 && pack.url(of: $0)?.scheme == "https" })
    #expect(Set(pack.files.map(\.path)).count == pack.files.count)
    #expect(pack.files.contains { $0.path == "tokens.json" })
    #expect(!VoicePack.all.contains(pack))
  }

  @Test func everyPackIsComplete() {
    for pack in VoicePack.all {
      #expect(pack.files.contains { $0.path == "model.safetensors" })
      #expect(pack.files.contains { $0.path == "voices/presets/ru-f.safetensors" })
      #expect(pack.files.allSatisfy { $0.sha256.count == 64 && $0.size > 0 && pack.url(of: $0)?.scheme == "https" })
      #expect(Set(pack.files.map(\.path)).count == pack.files.count)
    }

    #expect(Set(VoicePack.all.map(\.id)).count == VoicePack.all.count)
  }
}

struct VoiceStoreTests {
  private static let model = Data((0..<100).map { UInt8($0) })
  private static let config = Data("{}".utf8)

  private static let pack = VoicePack(
    id: "test", base: "https://voices.test/v1",
    files: [
      .init(path: "config.json", size: config.count, sha256: hash(config)),
      .init(path: "deep/model.bin", size: model.count, sha256: hash(model)),
    ])

  private static func hash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }

  /// Serves ranges of the two files the way a real server does.
  private nonisolated static func serve(_ request: StubProtocol.Request) -> StubProtocol.Reply {
    let file = request.url.hasSuffix("config.json") ? Data("{}".utf8) : Data((0..<100).map { UInt8($0) })
    let bounds = (request.range ?? "").split(whereSeparator: { "=-".contains($0) }).compactMap { Int($0) }

    guard bounds.count == 2 else { return .init(data: file) }

    return .init(status: 206, data: file.subdata(in: bounds[0]..<bounds[1] + 1))
  }

  private func store(_ server: StubProtocol.Server, in folder: URL) -> VoiceStore {
    VoiceStore(
      folder: folder, downloader: VoiceDownloader(session: StubProtocol.session(for: server), pieceSize: 40),
      packs: [Self.pack])
  }

  @Test func downloadsInPiecesAndSurvivesARestart() async throws {
    let folder = emptyFolder()
    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let store = store(server, in: folder)
    #expect(store.state(of: Self.pack) == .missing)
    #expect(store.directory(of: "test") == nil)

    store.download(Self.pack, usesMobileData: false)
    await store.finish(Self.pack)

    #expect(store.state(of: Self.pack) == .ready)
    #expect(server.requests.map(\.range) == ["bytes=0-1", "bytes=0-39", "bytes=40-79", "bytes=80-99"])
    #expect(server.requests.allSatisfy { !$0.usesMobileData })
    let directory = try #require(store.directory(of: "test"))
    #expect(try Data(contentsOf: directory.appending(path: "deep/model.bin")) == Self.model)
    #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    #expect(self.store(server, in: folder).state(of: Self.pack) == .ready)
  }

  @Test func continuesWhereItStopped() async {
    let folder = emptyFolder()
    let broken = StubProtocol.Server { request, _ in
      request.range == "bytes=80-99" ? .init(error: URLError(.networkConnectionLost)) : Self.serve(request)
    }
    let first = store(broken, in: folder)
    first.download(Self.pack, usesMobileData: true)
    await first.finish(Self.pack)
    #expect(first.state(of: Self.pack) == .failed(.network))

    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let second = store(server, in: folder)
    #expect(second.state(of: Self.pack) == .paused(bytes: 82))
    second.download(Self.pack, usesMobileData: true)
    await second.finish(Self.pack)

    #expect(second.state(of: Self.pack) == .ready)
    #expect(server.requests.map(\.range) == ["bytes=80-99"])
  }

  @Test func refusesADamagedFile() async {
    let folder = emptyFolder()
    let server = StubProtocol.Server { request, _ in
      var reply = Self.serve(request)

      if request.url.hasSuffix("model.bin") { reply.data = Data(repeating: 7, count: reply.data?.count ?? 0) }

      return reply
    }
    let store = store(server, in: folder)
    store.download(Self.pack, usesMobileData: true)
    await store.finish(Self.pack)

    #expect(store.state(of: Self.pack) == .failed(.damaged))
    // The wrong bytes are gone, the good file stays.
    #expect(self.store(server, in: folder).state(of: Self.pack) == .paused(bytes: 2))
  }

  @Test func refusesTooManyBytes() async {
    let server = StubProtocol.Server { _, _ in .init(status: 206, data: Data(repeating: 1, count: 500)) }
    let store = store(server, in: emptyFolder())
    store.download(Self.pack, usesMobileData: true)
    await store.finish(Self.pack)

    #expect(store.state(of: Self.pack) == .failed(.damaged))
  }

  @Test func acceptsAServerWithoutRanges() async {
    let server = StubProtocol.Server { request, _ in
      Self.serve(.init(url: request.url, authorization: nil, body: "", range: nil))
    }
    let store = store(server, in: emptyFolder())
    store.download(Self.pack, usesMobileData: true)
    await store.finish(Self.pack)

    #expect(store.state(of: Self.pack) == .ready)
  }

  @Test func deleteRemovesEverything() async {
    let folder = emptyFolder()
    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let store = store(server, in: folder)
    store.download(Self.pack, usesMobileData: true)
    await store.finish(Self.pack)
    await store.delete(Self.pack)

    #expect(store.state(of: Self.pack) == .missing)
    #expect((try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) == [])
  }

  @Test func pauseKeepsTheFinishedPieces() async {
    let folder = emptyFolder()
    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let store = store(server, in: folder)
    store.download(Self.pack, usesMobileData: true)
    store.pause(Self.pack)
    await store.finish(Self.pack)

    #expect(store.state(of: Self.pack) != .failed(.network))
    store.download(Self.pack, usesMobileData: true)
    await store.finish(Self.pack)
    #expect(store.state(of: Self.pack) == .ready)
  }
}
