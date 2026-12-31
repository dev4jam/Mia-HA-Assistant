import AVFoundation
import Speech

nonisolated enum EarError: Error, Equatable {
  /// The user has not allowed the microphone.
  case noMicrophone
  /// The microphone gives no sound, for example during a call.
  case noSound
  case languageNotSupported
  /// The speech files of this language could not be downloaded.
  case noSpeechFiles
  case failed
}

/// What was heard since the last final piece.
nonisolated struct Heard: Equatable, Sendable {
  let text: String
  let isFinal: Bool
  /// Other ways to read the same sound. The trigger is short and unusual, so it is often only here.
  var others: [String] = []
  /// Where it begins, in seconds of sound since the start.
  var start = 0.0
}

/// Speech to text on the phone. One object is one continuous session.
nonisolated final class Recognizer: Recognizing {
  let format: AVAudioFormat
  private let transcriber: DictationTranscriber
  private let analyzer: SpeechAnalyzer
  private let input: AsyncStream<AnalyzerInput>.Continuation

  /// Downloads the speech files when they are missing. `hints` are words to expect.
  init(
    language: ConversationLanguage, hints: [String], isTrained: Bool = true
  ) async throws {
    guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: language.locale) else {
      throw EarError.languageNotSupported
    }

    var content: Set<DictationTranscriber.ContentHint> = [.farField]

    if isTrained, let training = await TriggerTraining.shared.configuration(for: language) {
      content.insert(.customizedLanguage(modelConfiguration: training))
    }

    let transcriber = DictationTranscriber(
      locale: locale, contentHints: content, transcriptionOptions: [.punctuation],
      reportingOptions: [.volatileResults, .frequentFinalization, .alternativeTranscriptions], attributeOptions: [])
    self.transcriber = transcriber

    do {
      if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
        try await request.downloadAndInstall()
      }
    } catch {
      throw EarError.noSpeechFiles
    }

    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
      throw EarError.failed
    }

    self.format = format
    let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
    input = continuation
    analyzer = SpeechAnalyzer(modules: [transcriber])
    let context = AnalysisContext()
    context.contextualStrings = [.general: hints]
    try await analyzer.setContext(context)
    try await analyzer.start(inputSequence: stream)
  }

  var results: any AsyncSequence<Heard, any Error> {
    transcriber.results.map { result in
      Heard(
        text: String(result.text.characters), isFinal: result.isFinal,
        others: result.alternatives.map { String($0.characters) }, start: result.range.start.seconds)
    }
  }

  func add(_ buffer: sending AVAudioPCMBuffer) { input.yield(AnalyzerInput(buffer: buffer)) }

  /// No more sound. The results end after the last word.
  func finish() async {
    input.finish()
    try? await analyzer.finalizeAndFinishThroughEndOfInput()
  }

  func cancel() async {
    input.finish()
    await analyzer.cancelAndFinishNow()
  }
}

/// Changes sound to the format the recognizer wants, piece by piece.
nonisolated final class SoundConverter {
  private let converter: AVAudioConverter
  private let output: AVAudioFormat

  init?(from input: AVAudioFormat, to output: AVAudioFormat) {
    guard let converter = AVAudioConverter(from: input, to: output) else { return nil }

    converter.primeMethod = .none
    self.converter = converter
    self.output = output
  }

  func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    let ratio = output.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32

    guard let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity) else { return nil }

    nonisolated(unsafe) var next: AVAudioPCMBuffer? = buffer
    var error: NSError?
    converter.convert(to: result, error: &error) { _, status in
      guard let piece = next else {
        status.pointee = .noDataNow

        return nil
      }

      next = nil
      status.pointee = .haveData

      return piece
    }

    return error == nil && result.frameLength > 0 ? result : nil
  }

  static func buffer(_ samples: [Float], rate: Double) -> AVAudioPCMBuffer? {
    guard !samples.isEmpty, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
      let channel = buffer.floatChannelData?[0]
    else { return nil }

    channel.update(from: samples, count: samples.count)
    buffer.frameLength = buffer.frameCapacity

    return buffer
  }
}
