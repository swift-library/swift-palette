<div align="center">

<h1 align="center">swift-palette</h1>

<p align="center">
  Perceptual color spaces (OKLab/OKLCH, CAM16-HCT), CSS Color 4 gamut mapping, WCAG/APCA contrast, 50–950 tonal scales, and RGBA image palette quantization in pure Swift.
</p>

<p align="center">
  <a href="https://github.com/swift-library/swift-palette/actions/workflows/ci.yml"><img src="https://github.com/swift-library/swift-palette/actions/workflows/ci.yml/badge.svg?branch=master" alt="CI"></a>
  <img src="https://img.shields.io/badge/Swift-6.3%2B-F05138?style=flat" alt="Swift 6.3+">
  <img src="https://img.shields.io/badge/platforms-iOS%2018%2B%20%7C%20macOS%2015%2B%20%7C%20tvOS%2018%2B%20%7C%20watchOS%2011%2B%20%7C%20visionOS%202%2B%20%7C%20Linux-lightgrey?style=flat" alt="Platforms: iOS 18+ | macOS 15+ | tvOS 18+ | watchOS 11+ | visionOS 2+ | Linux">
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/license-Apache--2.0-blue?style=flat" alt="License: Apache-2.0 WITH Swift-exception"></a>
</p>

<p align="center">
  <a href="#overview">Overview</a> ·
  <a href="#quick-look">Quick look</a> ·
  <a href="#install">Install</a> ·
  <a href="#usage">Usage</a> ·
  <a href="#requirements">Requirements</a> ·
  <a href="#documentation">Documentation</a> ·
  <a href="#contributing">Contributing</a> ·
  <a href="#license">License</a>
</p>

</div>

## Overview

`swift-palette` provides two zero-dependency Swift 6 libraries:

- **`PaletteCore`**: Bidirectional conversions across sRGB, linear sRGB, Display-P3, CIE XYZ (D65), OKLab, OKLCH, and CAM16-HCT; W3C CSS Color 4 Local MINDE binary-search chroma gamut mapping for sRGB and Display-P3; perceptually uniform interpolation; 50–950 tonal scales in OKLCH (default) or HCT; and WCAG 2.1 plus APCA W3 0.0.98G-4g contrast evaluation with readable foreground selection.
- **`PaletteQuantizer`**: Deterministic dominant-color extraction from raw RGBA8888 pixel buffers (`RGBABuffer`) using bounded O(1) grid downsampling, Xiaolin Wu 3D moment histogram quantization, OKLab WSMeans refinement, and six semantic swatches (`vibrant`, `darkVibrant`, `lightVibrant`, `muted`, `darkMuted`, `lightMuted`).

Both modules are strictly `Sendable`, value-typed, and free of Foundation, CoreGraphics, UIKit, and AppKit dependencies. See the [architecture guide](Documentation/Architecture/README.md) for mathematical definitions, error budgets, invariants, and resource limits.

## Quick look

```swift
import PaletteCore
import PaletteQuantizer

let brand = try SRGBColor(hex: "#3B82F6")
let scale = brand.scale50to950()
let accent = scale[.s600]
let text = Contrast.bestReadableForeground(on: accent)
let lc = Contrast.apca(text: text, background: accent)
```

## Install

Add the package and the products you need to `Package.swift`:

```swift
dependencies: [
  .package(
    url: "https://github.com/swift-library/swift-palette.git",
    branch: "master"
  ),
],
targets: [
  .target(
    name: "YourTarget",
    dependencies: [
      .product(name: "PaletteCore", package: "swift-palette"),
      .product(name: "PaletteQuantizer", package: "swift-palette"),
    ]
  ),
]
```

> [!NOTE]
> `swift-palette` currently tracks `master` ahead of its first tagged release.

## Usage

### Convert color spaces and generate tonal scales

```swift
import PaletteCore

let seed = try SRGBColor(hex: "#6750A4")
let oklch = seed.oklch
let hct = seed.hct

let oklchScale = seed.scale50to950()               // Default: .oklch(gamut: .srgb)
let hctScale = seed.scale50to950(in: .hct)         // Constant-contrast CAM16-HCT tonal scale
let mapped = oklch.gamutMapped(to: .displayP3)
```

### Extract dominant colors and semantic swatches

```swift
import PaletteCore
import PaletteQuantizer

let buffer = try RGBABuffer(width: 16, height: 16, bytes: rgbaBytes)
let palette = ImagePalette.extract(from: buffer)

let primary = palette.vibrant?.color ?? palette.dominantColors.first?.color
```

## Requirements

- Swift 6.3 or later (`swiftLanguageModes: [.v6]`)
- iOS 18+, macOS 15+, tvOS 18+, watchOS 11+, visionOS 2+, and Linux

CI builds and tests on macOS, iOS, and Linux, and validates builds on tvOS, watchOS, and visionOS, as declared in [`.github/swift-package.json`](.github/swift-package.json). See the [release reference](Documentation/Reference/Release.md) for compatibility and maintenance rules.

## Documentation

- [Documentation index](Documentation/README.md)
- [Architecture](Documentation/Architecture/README.md): public API, color-space math, gamut mapping, contrast formulas, and quantization budgets.
- [PaletteCore module](Sources/PaletteCore/PaletteCore.docc/PaletteCore.md): color spaces, tonal scales, and contrast API reference.
- [PaletteQuantizer module](Sources/PaletteQuantizer/PaletteQuantizer.docc/PaletteQuantizer.md): RGBA quantization and semantic swatch API reference.
- [Release](Documentation/Reference/Release.md): release facts and mechanics; version rules are in VERSIONING.
- [Changelog](CHANGELOG.md)

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) and run its [local validation commands](CONTRIBUTING.md#local-validation) before submitting changes. Report vulnerabilities through the [private reporting route](https://github.com/swift-library/.github/blob/master/SECURITY.md). This project follows the [code of conduct](https://github.com/swift-library/.github/blob/master/CODE_OF_CONDUCT.md).

## License

`swift-palette` is available under the [Apache License 2.0 with the Swift Runtime Library Exception](LICENSE.txt). See [NOTICE](NOTICE) for attribution.
