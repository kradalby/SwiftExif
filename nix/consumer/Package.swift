// swift-tools-version:6.3

import PackageDescription

// Uses the installed SwiftExif, not a package dependency.
let package = Package(
  name: "consumer",
  targets: [
    .executableTarget(
      name: "consumer",
      linkerSettings: [.linkedLibrary("SwiftExif")]
    )
  ]
)
