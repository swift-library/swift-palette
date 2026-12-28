// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// A light-linear sRGB color with finite, extended-range channels.
public struct LinearSRGBColor: Sendable, Hashable {
  /// The linear red channel.
  public let red: Double
  /// The linear green channel.
  public let green: Double
  /// The linear blue channel.
  public let blue: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates a linear color, replacing nonfinite RGB channels with zero and clamping opacity.
  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
    self.red = ColorMath.finite(red)
    self.green = ColorMath.finite(green)
    self.blue = ColorMath.finite(blue)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Encodes the extended sRGB transfer curve.
  public var srgb: SRGBColor {
    SRGBColor(
      red: ColorMath.encode(red), green: ColorMath.encode(green),
      blue: ColorMath.encode(blue), alpha: alpha)
  }

  /// Converts to CIE XYZ relative to D65.
  public var xyz: XYZColor {
    XYZColor(ColorMatrices.srgbToXYZ.applied(to: channels), alpha: alpha)
  }

  /// Converts to Cartesian OKLab.
  public var oklab: OKLabColor { xyz.oklab }
  /// Converts to polar OKLCH.
  public var oklch: OKLCHColor { oklab.oklch }

  var channels: SIMD3<Double> { SIMD3(red, green, blue) }

  init(_ channels: SIMD3<Double>, alpha: Double) {
    self.init(red: channels.x, green: channels.y, blue: channels.z, alpha: alpha)
  }
}

/// An unpremultiplied Display P3 color with finite, extended-range channels.
public struct DisplayP3Color: Sendable, Hashable {
  /// The encoded red channel.
  public let red: Double
  /// The encoded green channel.
  public let green: Double
  /// The encoded blue channel.
  public let blue: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates a Display P3 color, replacing nonfinite RGB channels with zero and clamping opacity.
  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
    self.red = ColorMath.finite(red)
    self.green = ColorMath.finite(green)
    self.blue = ColorMath.finite(blue)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Whether all channels are in Display P3 gamut within a tolerance of 0.000001.
  public var isInGamut: Bool { isInGamut(tolerance: 1e-6) }

  /// Tests all RGB channels against the unit interval expanded by the given tolerance.
  /// A negative or NaN tolerance is treated as zero.
  public func isInGamut(tolerance: Double) -> Bool {
    ColorMath.inCube(channels, tolerance: max(0, tolerance))
  }

  /// This color with each RGB channel clamped to the unit interval.
  public var clamped: DisplayP3Color {
    DisplayP3Color(ColorMath.clamped(channels), alpha: alpha)
  }

  /// Converts to extended sRGB through CIE XYZ.
  public var srgb: SRGBColor { xyz.srgb }

  /// Decodes the transfer curve and converts to CIE XYZ relative to D65.
  public var xyz: XYZColor {
    let linear = SIMD3(ColorMath.decode(red), ColorMath.decode(green), ColorMath.decode(blue))
    return XYZColor(ColorMatrices.p3ToXYZ.applied(to: linear), alpha: alpha)
  }

  /// Converts to Cartesian OKLab.
  public var oklab: OKLabColor { xyz.oklab }
  /// Converts to polar OKLCH.
  public var oklch: OKLCHColor { oklab.oklch }

  var channels: SIMD3<Double> { SIMD3(red, green, blue) }

  init(_ channels: SIMD3<Double>, alpha: Double) {
    self.init(red: channels.x, green: channels.y, blue: channels.z, alpha: alpha)
  }
}

/// A CIE XYZ tristimulus color relative to D65 with reference white Y equal to one.
public struct XYZColor: Sendable, Hashable {
  /// The X tristimulus coordinate.
  public let x: Double
  /// The Y tristimulus coordinate.
  public let y: Double
  /// The Z tristimulus coordinate.
  public let z: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Creates an XYZ color, replacing nonfinite coordinates with zero and clamping opacity.
  public init(x: Double, y: Double, z: Double, alpha: Double = 1.0) {
    self.x = ColorMath.finite(x)
    self.y = ColorMath.finite(y)
    self.z = ColorMath.finite(z)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Converts to extended linear sRGB.
  public var linearSRGB: LinearSRGBColor {
    LinearSRGBColor(ColorMatrices.xyzToSRGB.applied(to: SIMD3(x, y, z)), alpha: alpha)
  }

  /// Converts to encoded extended sRGB.
  public var srgb: SRGBColor { linearSRGB.srgb }

  /// Converts to encoded extended Display P3.
  public var displayP3: DisplayP3Color {
    let linear = ColorMatrices.xyzToP3.applied(to: SIMD3(x, y, z))
    return DisplayP3Color(
      red: ColorMath.encode(linear.x), green: ColorMath.encode(linear.y),
      blue: ColorMath.encode(linear.z), alpha: alpha)
  }

  /// Converts to Cartesian OKLab with signed cone-response cube roots.
  public var oklab: OKLabColor {
    let lms = ColorMatrices.xyzToLMS.applied(to: SIMD3(x, y, z))
    let roots = SIMD3(
      ElementaryMath.cubeRoot(lms.x), ElementaryMath.cubeRoot(lms.y), ElementaryMath.cubeRoot(lms.z)
    )
    return OKLabColor(ColorMatrices.lmsRootToOKLab.applied(to: roots), alpha: alpha)
  }

  /// Converts to polar OKLCH.
  public var oklch: OKLCHColor { oklab.oklch }

  init(_ coordinates: SIMD3<Double>, alpha: Double) {
    self.init(x: coordinates.x, y: coordinates.y, z: coordinates.z, alpha: alpha)
  }
}
