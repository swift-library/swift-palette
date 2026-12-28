// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// The arc to follow when interpolating between chromatic hues.
public enum HueInterpolationMethod: Sendable, Hashable, CaseIterable {
  /// Follows the shorter arc.
  case shorter
  /// Follows the longer arc, sweeping forward a full turn for equal hues.
  case longer
  /// Follows the arc of increasing hue.
  case increasing
  /// Follows the arc of decreasing hue.
  case decreasing

  func interpolated(from start: Double, to end: Double, t: Double) -> Double {
    if start == end && self != .longer { return start }
    let difference = end - start
    var first = start
    var second = end
    switch self {
    case .shorter:
      if difference > 180 { first += 360 }
      if difference < -180 { second += 360 }
    case .longer:
      if 0 < difference && difference < 180 { first += 360 }
      if -180 < difference && difference <= 0 { second += 360 }
    case .increasing:
      if second < first { second += 360 }
    case .decreasing:
      if first < second { first += 360 }
    }
    return first * (1 - t) + second * t
  }
}

/// A color in the polar OKLCH color space.
public struct OKLCHColor: Sendable, Hashable {
  /// The perceptual lightness coordinate.
  public let lightness: Double
  /// The chroma, or zero when it is at or below 0.000004.
  public let chroma: Double
  /// The hue in degrees from zero up to 360, or zero when chroma is powerless.
  public let hue: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates an OKLCH color, replacing nonfinite coordinates with zero and clamping opacity.
  /// Chroma at or below 0.000004 sets both chroma and hue to zero.
  public init(lightness: Double, chroma: Double, hue: Double, alpha: Double = 1.0) {
    let chroma = ColorMath.finite(chroma)
    self.lightness = ColorMath.finite(lightness)
    self.chroma = chroma > 0.000_004 ? chroma : 0
    self.hue = self.chroma > 0 ? ColorMath.hue(hue) : 0
    self.alpha = ColorMath.unit(alpha)
  }

  /// Converts the polar coordinates to Cartesian OKLab.
  public var oklab: OKLabColor {
    let angle = hue * ColorMath.radiansPerDegree
    return OKLabColor(
      lightness: lightness, a: chroma * ElementaryMath.cosine(angle),
      b: chroma * ElementaryMath.sine(angle), alpha: alpha)
  }

  /// Converts to CIE XYZ relative to D65.
  public var xyz: XYZColor { oklab.xyz }
  /// Converts to encoded extended sRGB.
  public var srgb: SRGBColor { xyz.srgb }
  /// Converts to encoded extended Display P3.
  public var displayP3: DisplayP3Color { xyz.displayP3 }

  /// Interpolates premultiplied lightness and chroma, using straight values at zero opacity.
  /// Hue follows the selected arc and borrows the chromatic endpoint's hue when one is powerless.
  /// A NaN fraction selects this color. Other fractions are clamped to the unit interval.
  public func interpolated(
    to other: OKLCHColor, t: Double, hueMethod: HueInterpolationMethod = .shorter
  ) -> OKLCHColor {
    let t = ColorMath.unit(t)
    if t == 0 { return self }
    if t == 1 { return other }
    let weights = InterpolationWeights(t: t, startAlpha: alpha, endAlpha: other.alpha)
    let mixedHue: Double
    if chroma == 0 {
      mixedHue = other.hue
    } else if other.chroma == 0 {
      mixedHue = hue
    } else {
      mixedHue = hueMethod.interpolated(from: hue, to: other.hue, t: t)
    }
    return OKLCHColor(
      lightness: weights.blend(lightness, other.lightness),
      chroma: weights.blend(chroma, other.chroma), hue: mixedHue,
      alpha: weights.alpha)
  }
}
