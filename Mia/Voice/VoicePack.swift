import Foundation

/// One downloadable voice model. Sizes and hashes are pinned, so a changed or broken file is refused.
nonisolated struct VoicePack: Equatable, Identifiable, Sendable {
  struct File: Equatable, Sendable {
    let path: String
    let size: Int
    let sha256: String
  }

  let id: String
  let base: String
  let files: [File]

  var size: Int { files.reduce(0) { $0 + $1.size } }

  func url(of file: File) -> URL? { URL(string: "\(base)/\(file.path)") }
}

nonisolated extension VoicePack {
  static let all = [full, mini]

  /// Pokka 1.0 by bgub, Apache-2.0.
  private static let source =
    "https://huggingface.co/bgub/pokka/resolve/b446ce463298e0b45565b8885c6ab5d74b5e141e"

  static let full = VoicePack(
    id: "full", base: "\(source)/pokka-q8",
    files: [
      File(
        path: "config.json", size: 1_683,
        sha256: "fdae4ba6ff648fcf19ab3fa12643a368f14ce7aa0cdfb2a7eecb14850301c23f"),
      File(
        path: "voices/voices.json", size: 25_971,
        sha256: "615dabde306764eafbd84afba8a6a74f51e4f7ad661e0b83fb7453d7155beb7d"),
    ] + shared + [
      File(
        path: "model.safetensors", size: 486_576_568,
        sha256: "ab8ede4792d1efb9ac0d91825737ed9ae44c7ffdb93ef98463a57afc1f11b514")
    ])

  static let mini = VoicePack(
    id: "mini", base: "\(source)/pokka-mini-q8",
    files: [
      File(
        path: "config.json", size: 1_687,
        sha256: "922dfef2404444a5af40c72bc019363ff2ef17d15fca06c633aff15bd985d3f5"),
      File(
        path: "voices/voices.json", size: 19_620,
        sha256: "59790571d77d2a0755769f8ffa9c86dd56fbc0e2f5da89b153944ced31081058"),
    ] + shared + [
      File(
        path: "model.safetensors", size: 151_480_484,
        sha256: "a3f068aac433298ef35342c3772db2a533eccaa56708a12475f5cb92eabb4b38")
    ])

  private static let shared = [
    File(
      path: "tokenizer-v5.json", size: 961_201,
      sha256: "631b948cc618319785a833f1d210b2d4c4278e7a2690cc0d559578e771036b46"),
    File(
      path: "assets/en_us.json.gz", size: 1_347_651,
      sha256: "321b89f9cb51f374bee52c06d29a12af8bace6319266568d37c61185163f99b0"),
    File(
      path: "assets/en_pos.bin.gz", size: 1_289_314,
      sha256: "27a7d8252ec54e0d1606bc749c2bb6ca30bd135a6b5ca90b1f0f3fdc8dd636e0"),
    File(
      path: "assets/ru_stress.json.gz", size: 2_319_790,
      sha256: "c90d5eb5144d828b1ba92b423ead39d18c765eef3060e3345f5afb5688539901"),
    File(
      path: "voices/presets/ru-f.safetensors", size: 8_624,
      sha256: "2f5ef3e780ac2237c9b8bbee7a078979db67bf267f956a0d16363f615a2fd3c6"),
  ]
}
