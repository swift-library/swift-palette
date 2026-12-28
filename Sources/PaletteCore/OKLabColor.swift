// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// A color in the Cartesian OKLab color space.
public struct OKLabColor: Sendable, Hashable {
  /// The perceptual lightness coordinate.
  public let lightness: Double
  /// The green-to-red opponent coordinate.
  public let a: Double
  /// The blue-to-yellow opponent coordinate.
  public let b: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates an OKLab color, replacing nonfinite coordinates with zero and clamping opacity.
  public init(lightness: Double, a: Double, b: Double, alpha: Double = 1.0) {
    self.lightness = ColorMath.finite(lightness)
    self.a = ColorMath.finite(a)
    self.b = ColorMath.finite(b)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Converts to CIE XYZ relative to D65.
  public var xyz: XYZColor {
    let roots = ColorMatrices.okLabToLMSRoot.applied(to: coordinates)
    let lms = SIMD3(ColorMath.cube(roots.x), ColorMath.cube(roots.y), ColorMath.cube(roots.z))
    return XYZColor(ColorMatrices.lmsToXYZ.applied(to: lms), alpha: alpha)
  }

  /// Converts to extended linear sRGB.
  public var linearSRGB: LinearSRGBColor { xyz.linearSRGB }
  /// Converts to encoded extended sRGB.
  public var srgb: SRGBColor { xyz.srgb }
  /// Converts to encoded extended Display P3.
  public var displayP3: DisplayP3Color { xyz.displayP3 }

  /// Converts to polar OKLCH, canonicalizing powerless chroma and hue to zero.
  public var oklch: OKLCHColor {
    OKLCHColor(
      lightness: lightness, chroma: ElementaryMath.hypotenuse(a, b),
      hue: ElementaryMath.angle(y: b, x: a) / ColorMath.radiansPerDegree, alpha: alpha)
  }

  /// Returns the Euclidean distance between the OKLab coordinates, ignoring opacity.
  /// Distances above the finite range saturate at `Double.greatestFiniteMagnitude`.
  public func deltaE(to other: OKLabColor) -> Double {
    let maximum = Double.greatestFiniteMagnitude
    func difference(_ first: Double, _ second: Double) -> Double {
      if first.sign == second.sign || max(abs(first), abs(second)) <= maximum / 2 {
        return abs(first - second)
      }
      let half = abs(0.5 * first - 0.5 * second)
      return half > maximum / 2 ? maximum : 2 * half
    }

    let dl = difference(lightness, other.lightness)
    let da = difference(a, other.a)
    let db = difference(b, other.b)
    let scale = max(dl, da, db)
    guard scale > 0 else { return 0 }
    let unitLength = ElementaryMath.hypotenuse(
      dl / scale, ElementaryMath.hypotenuse(da / scale, db / scale))
    guard scale < maximum / unitLength else { return maximum }
    return scale * unitLength
  }

  /// Interpolates alpha-premultiplied coordinates, using straight coordinates at zero opacity.
  /// A NaN fraction selects this color. Other fractions are clamped to the unit interval.
  public func interpolated(to other: OKLabColor, t: Double) -> OKLabColor {
    let t = ColorMath.unit(t)
    if t == 0 { return self }
    if t == 1 { return other }
    let weights = InterpolationWeights(t: t, startAlpha: alpha, endAlpha: other.alpha)
    return OKLabColor(
      lightness: weights.blend(lightness, other.lightness),
      a: weights.blend(a, other.a), b: weights.blend(b, other.b), alpha: weights.alpha)
  }

  var coordinates: SIMD3<Double> { SIMD3(lightness, a, b) }

  init(_ coordinates: SIMD3<Double>, alpha: Double) {
    self.init(lightness: coordinates.x, a: coordinates.y, b: coordinates.z, alpha: alpha)
  }
}

struct InterpolationWeights {
  private let start: ColorMath.BlendWeight
  private let end: ColorMath.BlendWeight
  let alpha: Double

  init(t: Double, startAlpha: Double, endAlpha: Double) {
    alpha = ColorMath.blend(a: startAlpha, weightA: 1 - t, b: endAlpha, weightB: t)
    start = ColorMath.BlendWeight(1 - t, opacity: alpha == 0 ? 1 : startAlpha)
    end = ColorMath.BlendWeight(t, opacity: alpha == 0 ? 1 : endAlpha)
  }

  func blend(_ first: Double, _ second: Double) -> Double {
    ColorMath.blend(a: first, weightA: start, b: second, weightB: end)
  }
}
