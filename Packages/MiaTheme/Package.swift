// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "MiaTheme",
  platforms: [.iOS(.v26)],
  products: [.library(name: "MiaTheme", targets: ["MiaTheme"])],
  targets: [
    .target(name: "MiaTheme"),
    .testTarget(name: "MiaThemeTests", dependencies: ["MiaTheme"]),
  ])
