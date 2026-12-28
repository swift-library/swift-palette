// swift-tools-version: 6.3
// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PackageDescription

let package = Package(
  name: "swift-palette",
  platforms: [.macOS(.v15), .iOS(.v18), .tvOS(.v18), .watchOS(.v11), .visionOS(.v2)],
  products: [
    .library(name: "PaletteCore", targets: ["PaletteCore"]),
    .library(name: "PaletteQuantizer", targets: ["PaletteQuantizer"]),
  ],
  targets: [
    .target(name: "PaletteCore"),
    .target(
      name: "PaletteQuantizer",
      dependencies: ["PaletteCore"]
    ),
    .testTarget(
      name: "PaletteCoreTests",
      dependencies: ["PaletteCore"]
    ),
    .testTarget(
      name: "PaletteQuantizerTests",
      dependencies: ["PaletteQuantizer", "PaletteCore"]
    ),
  ],
  swiftLanguageModes: [.v6]
)
