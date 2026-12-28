// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// The metric used to score candidate foreground colors.
public enum ContrastMetric: Sendable, Hashable, CaseIterable {
  /// WCAG 2.1 contrast ratio.
  case wcag
  /// Magnitude of the signed APCA lightness contrast.
  case apca
}

/// WCAG 2.1 luminance and contrast ratio and APCA W3 lightness contrast.
public enum Contrast {
  static let luminanceWeights = SIMD3(0.2126, 0.7152, 0.0722)

  /// Computes WCAG 2.1 relative luminance from clamped sRGB, ignoring opacity.
  public static func relativeLuminance(of color: SRGBColor) -> Double {
    ColorMath.dot(luminanceWeights, color.clamped.linearSRGB.channels)
  }

  /// Computes a WCAG 2.1 ratio from 1 to 21 after compositing the foreground
  /// over the background treated as opaque. Both colors are first clamped to sRGB.
  public static func wcagRatio(foreground: SRGBColor, background: SRGBColor) -> Double {
    let (text, surface) = opaquePair(foreground, background)
    let first = relativeLuminance(of: text)
    let second = relativeLuminance(of: surface)
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)
  }

  /// Computes signed APCA W3 0.0.98G-4g lightness contrast after compositing clamped
  /// text over the clamped, opaque background. Dark text on a light surface yields a positive score.
  public static func apca(text: SRGBColor, background: SRGBColor) -> Double {
    let (text, surface) = opaquePair(text, background)
    let textY = apcaLuminance(text)
    let backgroundY = apcaLuminance(surface)
    guard abs(backgroundY - textY) >= 0.0005 else { return 0 }
    let power = ElementaryMath.power

    if backgroundY > textY {
      let contrast = (power(backgroundY, 0.56) - power(textY, 0.57)) * 1.14
      return contrast < 0.1 ? 0 : (contrast - 0.027) * 100
    }
    let contrast = (power(backgroundY, 0.65) - power(textY, 0.62)) * 1.14
    return contrast > -0.1 ? 0 : (contrast + 0.027) * 100
  }

  /// Returns the foreground with greater contrast against the opaque background.
  /// The dark candidate wins ties.
  public static func bestReadableForeground(
    on background: SRGBColor,
    dark: SRGBColor = .black,
    light: SRGBColor = .white,
    metric: ContrastMetric = .apca
  ) -> SRGBColor {
    score(light, background, metric) > score(dark, background, metric) ? light : dark
  }

  /// Returns the highest-contrast candidate, with ties resolved in input order.
  /// Returns nil for an empty list.
  public static func bestReadableForeground(
    on background: SRGBColor,
    candidates: [SRGBColor],
    metric: ContrastMetric = .apca
  ) -> SRGBColor? {
    guard var best = candidates.first else { return nil }
    var bestScore = score(best, background, metric)
    for candidate in candidates.dropFirst() {
      let candidateScore = score(candidate, background, metric)
      if candidateScore > bestScore {
        best = candidate
        bestScore = candidateScore
      }
    }
    return best
  }

  private static func score(_ text: SRGBColor, _ background: SRGBColor, _ metric: ContrastMetric)
    -> Double
  {
    switch metric {
    case .wcag: return wcagRatio(foreground: text, background: background)
    case .apca: return abs(apca(text: text, background: background))
    }
  }

  private static func opaquePair(_ foreground: SRGBColor, _ background: SRGBColor)
    -> (SRGBColor, SRGBColor)
  {
    let surface = SRGBColor(ColorMath.clamped(background.channels), alpha: 1)
    return (foreground.clamped.composited(over: surface), surface)
  }

  private static func apcaLuminance(_ color: SRGBColor) -> Double {
    let power = ElementaryMath.power
    let y =
      0.212_672_9 * power(color.red, 2.4) + 0.715_152_2 * power(color.green, 2.4)
      + 0.072_175_0 * power(color.blue, 2.4)
    return y > 0.022 ? y : y + power(0.022 - y, 1.414)
  }
}
