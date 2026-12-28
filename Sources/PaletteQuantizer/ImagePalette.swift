// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore

/// The semantic roles assigned to swatches in priority order.
public enum SwatchRole: String, Sendable, Hashable, CaseIterable {
  /// A saturated swatch of midrange lightness.
  case vibrant
  /// A saturated dark swatch.
  case darkVibrant
  /// A saturated light swatch.
  case lightVibrant
  /// A low-saturation swatch of midrange lightness.
  case muted
  /// A low-saturation dark swatch.
  case darkMuted
  /// A low-saturation light swatch.
  case lightMuted
}

/// An opaque palette color with its accepted pixel population and recommended text color.
public struct PaletteSwatch: Sendable, Hashable {
  /// The canonical 8-bit opaque sRGB swatch.
  public let color: SRGBColor
  /// The number of sampled pixels assigned to the swatch.
  public let population: Int
  /// The black or white foreground with the greater absolute APCA contrast.
  public let textColor: SRGBColor

  init(_ entry: ColorPopulation) {
    color = SRGBColor(argb32: entry.argb)
    population = entry.population
    textColor = Contrast.bestReadableForeground(
      on: color, dark: .black, light: .white, metric: .apca)
  }
}

/// The dominant colors and semantic swatches extracted from an RGBA buffer.
public struct ImagePalette: Sendable, Hashable {
  /// The swatches in descending population order, with ties sorted by ascending packed color.
  public let dominantColors: [PaletteSwatch]
  /// The number of pixels inspected by the sampling grid.
  public let sampledPixelCount: Int
  /// The number of sampled pixels that met the alpha threshold.
  public let acceptedPixelCount: Int

  /// The selected vibrant swatch, if an eligible color was available.
  public let vibrant: PaletteSwatch?
  /// The selected dark vibrant swatch, if an eligible color was available.
  public let darkVibrant: PaletteSwatch?
  /// The selected light vibrant swatch, if an eligible color was available.
  public let lightVibrant: PaletteSwatch?
  /// The selected muted swatch, if an eligible color was available.
  public let muted: PaletteSwatch?
  /// The selected dark muted swatch, if an eligible color was available.
  public let darkMuted: PaletteSwatch?
  /// The selected light muted swatch, if an eligible color was available.
  public let lightMuted: PaletteSwatch?

  /// Returns the swatch assigned to the semantic role, or nil if no swatch qualified.
  public subscript(_ role: SwatchRole) -> PaletteSwatch? {
    switch role {
    case .vibrant: return vibrant
    case .darkVibrant: return darkVibrant
    case .lightVibrant: return lightVibrant
    case .muted: return muted
    case .darkMuted: return darkMuted
    case .lightMuted: return lightMuted
    }
  }

  /// Extracts a deterministic palette using the requested sample, color, and refinement limits.
  /// A buffer with no accepted samples yields an empty palette.
  public static func extract(
    from buffer: RGBABuffer, options: QuantizerOptions = .default
  ) -> ImagePalette {
    let samples = PixelSampling(buffer: buffer, options: options)
    let colors: [ColorPopulation]
    if samples.colors.count <= options.maxColors {
      colors = samples.colors
    } else {
      let seeds = WuQuantizer.centroids(from: samples.colors, limit: options.maxColors)
      colors = WSMeans.quantize(samples.colors, seeds: seeds, maxIterations: options.maxIterations)
    }

    let swatches = colors.sorted {
      $0.population != $1.population ? $0.population > $1.population : $0.argb < $1.argb
    }.map(PaletteSwatch.init)
    let semantics = SemanticSwatches.select(from: swatches)
    return ImagePalette(
      dominantColors: swatches, sampledPixelCount: samples.sampledCount,
      acceptedPixelCount: samples.acceptedCount, vibrant: semantics[.vibrant],
      darkVibrant: semantics[.darkVibrant], lightVibrant: semantics[.lightVibrant],
      muted: semantics[.muted], darkMuted: semantics[.darkMuted], lightMuted: semantics[.lightMuted]
    )
  }
}
