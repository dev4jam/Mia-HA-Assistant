import CoreML
import Foundation

/// GigaAM v4 by SaluteDevices: one model that writes Russian and English, on the phone.
actor GigaModel {
  /// The encoder always gets a picture of this many frames, 30 seconds.
  static let frames = 2_999
  static let samples = (frames - 1) * LogMel.hop + 320
  private static let state = 320
  private static let width = 768
  /// More letters in 40 ms are a loop, not speech.
  private static let tokensPerFrame = 10

  private let encoder: MLModel
  private let decoder: MLModel
  private let joint: MLModel
  private let tokens: [String]
  private let mel = LogMel()

  // MARK: - Initialization

  /// `folder` holds the downloaded files. The first time takes longer: the phone prepares the model for its chip.
  init(folder: URL, units: MLComputeUnits = .cpuAndNeuralEngine) async throws {
    tokens = try JSONDecoder().decode([String].self, from: Data(contentsOf: folder.appending(path: "tokens.json")))
    encoder = try await Self.load("GigaAMv4Encoder", from: folder, units)
    decoder = try await Self.load("GigaAMv4DecoderStep", from: folder, .cpuOnly)
    joint = try await Self.load("GigaAMv4JointStep", from: folder, .cpuOnly)
  }

  // MARK: - Interface

  /// What was said in up to 30 seconds of 16 kHz sound.
  func text(of samples: [Float]) throws -> String {
    let samples = Array(samples.suffix(Self.samples))
    let rows = mel.rows(of: samples)
    let count = rows.count / LogMel.bands

    guard count > 0 else { return "" }

    let features = try MLMultiArray(
      shape: [1, NSNumber(value: LogMel.bands), NSNumber(value: Self.frames)], dataType: .float32)
    features.withUnsafeMutableBufferPointer(ofType: Float.self) { target, _ in
      target.update(repeating: 0)

      for frame in 0..<count {
        for band in 0..<LogMel.bands { target[band * Self.frames + frame] = rows[frame * LogMel.bands + band] }
      }
    }
    let length = try MLMultiArray(shape: [1], dataType: .int32)
    length[0] = NSNumber(value: count)
    let output = try encoder.prediction(
      from: MLDictionaryFeatureProvider(dictionary: ["features": features, "length": length]))

    guard let encoded = output.featureValue(for: "encoded")?.multiArrayValue,
      let steps = output.featureValue(for: "encoded_len")?.multiArrayValue?[0].intValue
    else { throw EarError.failed }

    return Self.text(try decode(MLShapedArray<Float>(converting: encoded), steps).map { tokens[$0] })
  }

  static func text(_ pieces: [String]) -> String {
    pieces.joined().replacing("▁", with: " ").trimmingCharacters(in: .whitespaces)
  }

  // MARK: - Private

  private func decode(_ encoded: MLShapedArray<Float>, _ steps: Int) throws -> [Int] {
    let blank = tokens.count
    let values = encoded.scalars
    let length = encoded.shape[2]
    var written: [Int] = []
    var (guess, hidden, cell) = try next(
      after: blank, MLMultiArray(shape: [1, 1, 320], dataType: .float32).cleared,
      MLMultiArray(shape: [1, 1, 320], dataType: .float32).cleared)
    let sound = try MLMultiArray(shape: [1, NSNumber(value: Self.width)], dataType: .float32)

    for step in 0..<min(steps, length) {
      sound.withUnsafeMutableBufferPointer(ofType: Float.self) { target, _ in
        for index in 0..<Self.width { target[index] = values[index * length + step] }
      }

      for _ in 0..<Self.tokensPerFrame {
        let output = try joint.prediction(
          from: MLDictionaryFeatureProvider(dictionary: ["enc_t": sound, "dec_t": guess]))

        guard let logits = output.featureValue(for: "logits")?.multiArrayValue else { throw EarError.failed }

        let scores = MLShapedArray<Float>(converting: logits).scalars

        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }), best != blank else { break }

        written.append(best)
        (guess, hidden, cell) = try next(after: best, hidden, cell)
      }
    }

    return written
  }

  private func next(
    after token: Int, _ hidden: MLMultiArray, _ cell: MLMultiArray
  ) throws -> (MLMultiArray, MLMultiArray, MLMultiArray) {
    let last = try MLMultiArray(shape: [1, 1], dataType: .int32)
    last[0] = NSNumber(value: token)
    let output = try decoder.prediction(
      from: MLDictionaryFeatureProvider(dictionary: ["token": last, "h_in": hidden, "c_in": cell]))

    guard let guess = output.featureValue(for: "dec_out")?.multiArrayValue,
      let hidden = output.featureValue(for: "h_out")?.multiArrayValue,
      let cell = output.featureValue(for: "c_out")?.multiArrayValue
    else { throw EarError.failed }

    return (guess, hidden, cell)
  }

  /// Compiles once and keeps the result beside the download. Both have the same weights, and as a copy of a file on
  /// the same disk they take their space only once.
  private static func load(_ name: String, from folder: URL, _ units: MLComputeUnits) async throws
    -> MLModel
  {
    let ready = folder.appending(path: "\(name).mlmodelc")

    if !FileManager.default.fileExists(atPath: ready.path(percentEncoded: false)) {
      let compiled = try await MLModel.compileModel(at: folder.appending(path: "\(name).mlpackage"))
      try FileManager.default.moveItem(at: compiled, to: ready)
      let weights = folder.appending(path: "\(name).mlpackage/Data/com.apple.CoreML/weights/weight.bin")
      let copy = weights.appendingPathExtension("copy")
      try FileManager.default.copyItem(at: ready.appending(path: "weights/weight.bin"), to: copy)
      _ = try FileManager.default.replaceItemAt(weights, withItemAt: copy)
    }

    let configuration = MLModelConfiguration()
    configuration.computeUnits = units

    return try await MLModel.load(contentsOf: ready, configuration: configuration)
  }
}

private nonisolated extension MLMultiArray {
  var cleared: MLMultiArray {
    withUnsafeMutableBufferPointer(ofType: Float.self) { values, _ in values.update(repeating: 0) }

    return self
  }
}
