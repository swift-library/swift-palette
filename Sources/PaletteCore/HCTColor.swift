// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// A color defined by CAM16 hue and chroma and CIE L* tone.
public struct HCTColor: Sendable, Hashable {
  /// Hue in degrees from zero up to 360, or zero for black or zero chroma.
  public let hue: Double
  /// Nonnegative CAM16 chroma.
  public let chroma: Double
  /// CIE L* tone in the closed interval from zero to 100.
  public let tone: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates an HCT color, replacing nonfinite coordinates with zero and clamping opacity.
  /// Chroma is floored at zero, tone is clamped to 0 through 100, and hue is wrapped.
  /// Hue is zero when chroma or tone is zero.
  public init(hue: Double, chroma: Double, tone: Double, alpha: Double = 1.0) {
    self.chroma = max(0, ColorMath.finite(chroma))
    self.tone = min(100, max(0, ColorMath.finite(tone)))
    self.hue = self.chroma == 0 || self.tone == 0 ? 0 : ColorMath.hue(hue)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Solves for an in-gamut sRGB color at this tone, preserving opacity.
  /// Infeasible hue or chroma targets are approximated on the constant-tone boundary.
  public var srgb: SRGBColor {
    if tone == 0 { return SRGBColor(red: 0, green: 0, blue: 0, alpha: alpha) }
    if tone == 100 { return SRGBColor(red: 1, green: 1, blue: 1, alpha: alpha) }
    let channels = HCTSolver(hue: hue, chroma: chroma, y: CAM16.y(fromTone: tone)).solve()
    return LinearSRGBColor(ColorMath.clamped(channels), alpha: alpha).srgb
  }
}
