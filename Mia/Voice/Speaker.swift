import AVFoundation
import Observation

/// Something that can say an answer aloud while it is still being written.
protocol Speaking: AnyObject {
  var isSpeaking: Bool { get }
  func begin(_ language: ConversationLanguage)
  func add(_ piece: String)
  /// The answer is complete. Speaking goes on until it has been said.
  func end()
  func stop()
  /// Waits until nothing is being said.
  func finish() async
}

/// Says answers with the downloaded voice, or with Apple's until there is one.
@Observable
final class Speaker: Speaking {
  // MARK: - Properties

  private(set) var isSpeaking = false
  /// The words of the answer up to the one that is being said.
  private(set) var said = ""
  let player: AudioPlayer

  @ObservationIgnored private let voices: VoiceStore
  @ObservationIgnored private let settings: AppSettings
  @ObservationIgnored private let system = SystemVoice()
  @ObservationIgnored private var loaded: (id: String, voice: PokkaVoice)?
  @ObservationIgnored private var splitter = SentenceSplitter()
  @ObservationIgnored private var sentences: AsyncStream<String>.Continuation?
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var signal = PokkaVoice.StopSignal()
  @ObservationIgnored private var words = SaidWords()
  @ObservationIgnored private var showing: Task<Void, Never>?
  @ObservationIgnored private let start = ContinuousClock.now

  // MARK: - Initialization

  init(voices: VoiceStore, settings: AppSettings, sound: SoundEngine) {
    player = AudioPlayer(sound)
    self.voices = voices
    self.settings = settings
  }

  // MARK: - Interface

  /// The voice by itself is a little slow for the owner.
  nonisolated static let tempo = 1.2

  func begin(_ language: ConversationLanguage) {
    stop()
    let (stream, continuation) = AsyncStream.makeStream(of: String.self)
    let signal = PokkaVoice.StopSignal()
    sentences = continuation
    splitter = SentenceSplitter()
    self.signal = signal
    showWords()
    task = Task { await say(stream, language: language, signal: signal) }
  }

  func add(_ piece: String) {
    for sentence in splitter.add(piece) { sentences?.yield(sentence) }
  }

  func end() {
    if let rest = splitter.finish() { sentences?.yield(rest) }

    sentences?.finish()
    sentences = nil
  }

  func stop() {
    signal.raise()
    sentences?.finish()
    sentences = nil
    task?.cancel()
    task = nil
    player.stop()
    system.stop()
    showing?.cancel()
    showing = nil
    isSpeaking = false
  }

  func finish() async { await task?.value }

  func say(_ text: String, language: ConversationLanguage) {
    begin(language)
    add(text)
    end()
  }

  /// A bell and the text after it, if there is one. Returns when both are over.
  func ring(_ text: String?, language: ConversationLanguage) async {
    await ring(Chime.samples(), text, language)
  }

  /// A pomodoro goes from work to a break or back.
  func signal(_ event: Pomodoro.Event, language: ConversationLanguage) async {
    await ring(Chime.signal(event), Strings.Speech(language).pomodoro(event), language)
  }

  private func ring(_ sound: [Float], _ text: String?, _ language: ConversationLanguage) async {
    begin(language)

    if (try? player.start()) != nil {
      isSpeaking = true
      player.play(sound)
    }

    if let text { add(text) }

    end()
    await finish()
  }

  /// A short soft sound: Mia was called and listens. Returns at once, the user may go on speaking.
  func cue() {
    stop()

    guard (try? player.start()) != nil else { return }

    player.play(Chime.cue())
    task = Task {
      await player.finish()

      if !Task.isCancelled { player.stop() }
    }
  }

  /// Loads the chosen voice ahead of the first answer.
  func prepare() async { _ = await voice() }

  /// Forgets a loaded voice, so its files can be deleted and its memory freed.
  func unload() {
    stop()
    loaded = nil
  }

  // MARK: - Private

  private func say(_ stream: AsyncStream<String>, language: ConversationLanguage, signal: PokkaVoice.StopSignal) async {
    for await sentence in stream {
      guard !signal.isOn else { return }

      isSpeaking = true
      Trace.note("says", sentence)
      words.begin(sentence)

      if let voice = await voice(), !signal.isOn, await say(sentence, language, with: voice, signal) { continue }

      guard !signal.isOn else { return }

      guard (try? player.start()) != nil else {
        isSpeaking = false

        return
      }

      await play(system.speak(sentence, language: language), signal)
    }

    guard !signal.isOn else { return }

    await player.finish()

    if !signal.isOn {
      player.stop()
      showing?.cancel()
      isSpeaking = false
    }
  }

  /// Returns `false` when this voice could not say it.
  private func say(
    _ sentence: String, _ language: ConversationLanguage, with voice: PokkaVoice, _ signal: PokkaVoice.StopSignal
  ) async -> Bool {
    do { try player.start() } catch { return false }

    let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
    let generation = Task {
      defer { continuation.finish() }

      return try await voice.speak(sentence, language: language, stop: signal) { continuation.yield($0) }
    }

    await play(audio, signal)

    return (try? await generation.value) != nil
  }

  /// Plays one sentence a little faster than the voice speaks by itself.
  private func play(_ audio: AsyncStream<[Float]>, _ signal: PokkaVoice.StopSignal) async {
    var tempo = Tempo(rate: Self.tempo)

    for await samples in audio where !signal.isOn { play(tempo.add(samples)) }

    guard !signal.isOn else { return }

    play(tempo.finish())
    words.complete()
  }

  private func play(_ samples: [Float]) {
    guard !samples.isEmpty else { return }

    player.play(samples)
    words.add(sound: Double(samples.count) / PokkaVoice.sampleRate, at: now)
  }

  private var now: Double { start.duration(to: .now) / .seconds(1) }

  /// Lets the words appear as they are said, until the answer is over.
  private func showWords() {
    words = SaidWords()
    said = ""
    showing?.cancel()
    showing = Task { [weak self] in
      while !Task.isCancelled {
        self?.showNext()
        try? await Task.sleep(for: .milliseconds(60))
      }
    }
  }

  private func showNext() {
    let text = words.text(at: now)

    if text != said { said = text }
  }

  #if DEBUG
    /// Shows an answer without a sound, for screenshots.
    func pretend(_ text: String) {
      stop()
      showWords()
      isSpeaking = true
      let sentences = splitter.add(text) + [splitter.finish()].compactMap(\.self)

      for sentence in sentences {
        words.begin(sentence)
        words.add(sound: Double(sentence.count) / 14, at: now)
        words.complete()
      }
    }
  #endif

  private func voice() async -> PokkaVoice? {
    guard let id = settings.voice, let directory = voices.directory(of: id) else {
      loaded = nil

      return nil
    }

    if let loaded, loaded.id == id { return loaded.voice }

    loaded = nil
    let voice = PokkaVoice()

    do { try await voice.open(directory) } catch {
      Trace.note("voice", "not loaded: \(error)")

      return nil
    }

    loaded = (id, voice)

    return voice
  }
}

/// Apple's built-in voice. It needs no download.
final class SystemVoice {
  private let synthesizer = AVSpeechSynthesizer()
  private var current: AsyncStream<[Float]>.Continuation?

  /// The sound of a phrase as 24 kHz samples. It is not played here: only what goes through the engine of the app is as
  /// loud as a call.
  func speak(_ text: String, language: ConversationLanguage) -> AsyncStream<[Float]> {
    stop()
    let (stream, continuation) = AsyncStream.makeStream(of: [Float].self)
    current = continuation
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(language: language.locale.identifier(.bcp47))
    synthesizer.write(utterance, toBufferCallback: Self.receiver(continuation))

    return stream
  }

  func stop() {
    synthesizer.stopSpeaking(at: .immediate)
    current?.finish()
    current = nil
  }

  // MARK: - Private

  /// Called on a thread of the synthesizer. An empty piece marks the end.
  private nonisolated static func receiver(
    _ continuation: AsyncStream<[Float]>.Continuation
  ) -> @Sendable (AVAudioBuffer) -> Void {
    let output = AVAudioFormat(standardFormatWithSampleRate: PokkaVoice.sampleRate, channels: 1)
    nonisolated(unsafe) var converter: SoundConverter?

    return { buffer in
      guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0, let output else {
        continuation.finish()

        return
      }

      if converter == nil { converter = SoundConverter(from: buffer.format, to: output) }

      guard let piece = converter?.convert(buffer), let data = piece.floatChannelData else { return }

      continuation.yield(Array(UnsafeBufferPointer(start: data[0], count: Int(piece.frameLength))))
    }
  }
}
