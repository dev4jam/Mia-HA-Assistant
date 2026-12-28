// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "MiaUI",
  platforms: [.iOS(.v26)],
  products: [.library(name: "MiaUI", targets: ["MiaUI"])],
  dependencies: [.package(path: "../MiaTheme")],
  targets: [
    .target(name: "MiaUI", dependencies: ["MiaTheme"], swiftSettings: [.defaultIsolation(MainActor.self)]),
    .testTarget(name: "MiaUITests", dependencies: ["MiaUI"]),
  ])
