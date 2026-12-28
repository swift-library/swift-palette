// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// An RGB gamut used as the destination of gamut mapping.
public enum ColorGamut: Sendable, Hashable, CaseIterable {
  /// The standard sRGB gamut.
  case srgb
  /// The Display P3 gamut.
  case displayP3
}

/// The perceptual color space used to mix two colors.
public enum InterpolationSpace: Sendable, Hashable, CaseIterable {
  /// Cartesian OKLab.
  case oklab
  /// Polar OKLCH with hue arc selection.
  case oklch
}

extension OKLCHColor {
  /// Maps the color with CSS Color 4 Local MINDE while preserving opacity.
  /// Lightness at or beyond either endpoint yields neutral black or white.
  public func gamutMapped(to gamut: ColorGamut) -> OKLCHColor {
    if lightness >= 1 { return OKLCHColor(lightness: 1, chroma: 0, hue: 0, alpha: alpha) }
    if lightness <= 0 { return OKLCHColor(lightness: 0, chroma: 0, hue: 0, alpha: alpha) }

    let jnd = 0.02
    let epsilon = 0.0001
    let originalLab = oklab
    let original = gamut.encodedChannels(of: originalLab)
    if ColorMath.inCube(original, tolerance: 1e-6) { return self }

    var clipped = gamut.clippedLab(original, alpha: alpha)
    if clipped.deltaE(to: originalLab) < jnd { return clipped.oklch }

    var low = 0.0
    var high = chroma
    var lowInGamut = true
    for _ in 0..<64 {
      guard high - low > epsilon else { break }
      let mid = low + (high - low) / 2
      let current = OKLCHColor(lightness: lightness, chroma: mid, hue: hue, alpha: alpha).oklab
      let channels = gamut.encodedChannels(of: current)

      if lowInGamut && ColorMath.inCube(channels) {
        low = mid
        // This is also the clipped result if the search ends on this iteration.
        clipped = gamut.clippedLab(channels, alpha: alpha)
        continue
      }

      clipped = gamut.clippedLab(channels, alpha: alpha)
      let difference = clipped.deltaE(to: current)
      if difference < jnd {
        if jnd - difference < epsilon { return clipped.oklch }
        lowInGamut = false
        low = mid
      } else {
        high = mid
      }
    }
    return clipped.oklch
  }

  func mappedSRGB(to gamut: ColorGamut) -> SRGBColor {
    let mapped = gamutMapped(to: gamut)
    if mapped.lightness <= 0 { return SRGBColor(SIMD3(repeating: 0), alpha: alpha) }
    if mapped.lightness >= 1 { return SRGBColor(SIMD3(repeating: 1), alpha: alpha) }
    switch gamut {
    case .srgb: return mapped.srgb.clamped
    case .displayP3: return mapped.displayP3.clamped.srgb
    }
  }
}

extension SRGBColor {
  /// Applies CSS Color 4 Local MINDE to the destination gamut while preserving opacity.
  /// Display P3 results are represented as extended-range sRGB.
  public func gamutMapped(to gamut: ColorGamut = .srgb) -> SRGBColor {
    switch gamut {
    case .srgb:
      if isInGamut(tolerance: 0) { return self }
    case .displayP3:
      if displayP3.isInGamut(tolerance: 0) { return self }
    }
    return oklch.mappedSRGB(to: gamut)
  }

  /// Interpolates in OKLab or OKLCH and optionally maps the result to an RGB gamut.
  /// A NaN fraction selects the first endpoint. Other fractions are clamped to the unit interval.
  public func interpolated(
    to other: SRGBColor,
    t: Double,
    in space: InterpolationSpace = .oklab,
    hueMethod: HueInterpolationMethod = .shorter,
    gamutMapping: ColorGamut? = .srgb
  ) -> SRGBColor {
    let t = ColorMath.unit(t)
    if t == 0 { return gamutMapping.map { gamutMapped(to: $0) } ?? self }
    if t == 1 { return gamutMapping.map { other.gamutMapped(to: $0) } ?? other }

    switch space {
    case .oklab:
      let mixed = oklab.interpolated(to: other.oklab, t: t)
      if let gamutMapping { return mixed.oklch.mappedSRGB(to: gamutMapping) }
      return mixed.srgb
    case .oklch:
      let mixed = oklch.interpolated(to: other.oklch, t: t, hueMethod: hueMethod)
      if let gamutMapping { return mixed.mappedSRGB(to: gamutMapping) }
      return mixed.srgb
    }
  }
}

extension ColorGamut {
  fileprivate func encodedChannels(of color: OKLabColor) -> SIMD3<Double> {
    switch self {
    case .srgb: return color.srgb.channels
    case .displayP3: return color.displayP3.channels
    }
  }

  fileprivate func clippedLab(_ channels: SIMD3<Double>, alpha: Double) -> OKLabColor {
    let clipped = ColorMath.clamped(channels)
    switch self {
    case .srgb: return SRGBColor(clipped, alpha: alpha).oklab
    case .displayP3: return DisplayP3Color(clipped, alpha: alpha).oklab
    }
  }
}
