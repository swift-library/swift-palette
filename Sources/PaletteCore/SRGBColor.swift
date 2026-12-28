// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// An error encountered when constructing a color.
public enum PaletteError: Error, Sendable, Hashable {
  /// The original string did not contain a supported ASCII hexadecimal color.
  case invalidHexFormat(String)
}

/// An unpremultiplied sRGB color with finite, extended-range channels.
public struct SRGBColor: Sendable, Hashable {
  /// The encoded red channel.
  public let red: Double
  /// The encoded green channel.
  public let green: Double
  /// The encoded blue channel.
  public let blue: Double
  /// The opacity in the closed interval from zero to one.
  public let alpha: Double

  /// Opaque black.
  public static let black = SRGBColor(red: 0, green: 0, blue: 0)
  /// Opaque white.
  public static let white = SRGBColor(red: 1, green: 1, blue: 1)
  /// Transparent black.
  public static let clear = SRGBColor(red: 0, green: 0, blue: 0, alpha: 0)

  /// Creates an sRGB color, replacing nonfinite RGB channels with zero and clamping opacity.
  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
    self.red = ColorMath.finite(red)
    self.green = ColorMath.finite(green)
    self.blue = ColorMath.finite(blue)
    self.alpha = ColorMath.unit(alpha)
  }

  /// Creates a color from 8-bit channels scaled to the unit interval.
  public init(red8: UInt8, green8: UInt8, blue8: UInt8, alpha8: UInt8 = 255) {
    self.init(
      red: Double(red8) / 255, green: Double(green8) / 255,
      blue: Double(blue8) / 255, alpha: Double(alpha8) / 255)
  }

  /// Unpacks alpha, red, green, and blue from the most to least significant byte.
  public init(argb32: UInt32) {
    self.init(
      red8: UInt8(truncatingIfNeeded: argb32 >> 16),
      green8: UInt8(truncatingIfNeeded: argb32 >> 8),
      blue8: UInt8(truncatingIfNeeded: argb32),
      alpha8: UInt8(truncatingIfNeeded: argb32 >> 24))
  }

  /// Parses RGB, RGBA, RRGGBB, or RRGGBBAA with an optional leading number sign.
  /// Throws an invalid-hex-format error for invalid lengths or nonhexadecimal input.
  public init(hex: String) throws(PaletteError) {
    let digits = Array(hex.utf8.prefix(10)).dropFirst(hex.utf8.first == 35 ? 1 : 0)
    let short = digits.count == 3 || digits.count == 4
    guard short || digits.count == 6 || digits.count == 8 else { throw .invalidHexFormat(hex) }

    var packed: UInt32 = 0
    for digit in digits {
      let value: UInt32
      switch digit {
      case 48...57: value = UInt32(digit - 48)
      case 65...70: value = UInt32(digit - 65 + 10)
      case 97...102: value = UInt32(digit - 97 + 10)
      default: throw .invalidHexFormat(hex)
      }
      packed = short ? (packed << 8) | (value * 17) : (packed << 4) | value
    }
    if digits.count == 3 || digits.count == 6 {
      self.init(argb32: 0xFF00_0000 | packed)
    } else {
      self.init(argb32: (packed << 24) | (packed >> 8))
    }
  }

  /// Red clamped to the unit interval and rounded to the nearest byte, rounding halves up.
  public var red8: UInt8 { ColorMath.byte(red) }
  /// Green clamped to the unit interval and rounded to the nearest byte, rounding halves up.
  public var green8: UInt8 { ColorMath.byte(green) }
  /// Blue clamped to the unit interval and rounded to the nearest byte, rounding halves up.
  public var blue8: UInt8 { ColorMath.byte(blue) }
  /// Opacity rounded to the nearest byte, rounding halves up.
  public var alpha8: UInt8 { ColorMath.byte(alpha) }
  /// The quantized channels packed as alpha, red, green, and blue.
  public var argb32: UInt32 {
    (UInt32(alpha8) << 24) | (UInt32(red8) << 16) | (UInt32(green8) << 8) | UInt32(blue8)
  }

  /// Formats the quantized channels as uppercase hexadecimal with a leading number sign.
  /// Pass true to append the alpha byte.
  public func hexString(includeAlpha: Bool = false) -> String {
    let alphabet = Array("0123456789ABCDEF".utf8)
    var bytes: [UInt8] = [35]
    for channel in includeAlpha ? [red8, green8, blue8, alpha8] : [red8, green8, blue8] {
      bytes.append(alphabet[Int(channel >> 4)])
      bytes.append(alphabet[Int(channel & 15)])
    }
    return String(decoding: bytes, as: UTF8.self)
  }

  /// Whether all channels are in the sRGB gamut within a tolerance of 0.000001.
  public var isInGamut: Bool { isInGamut(tolerance: 1e-6) }

  /// Tests all RGB channels against the unit interval expanded by the given tolerance.
  /// A negative or NaN tolerance is treated as zero.
  public func isInGamut(tolerance: Double) -> Bool {
    ColorMath.inCube(channels, tolerance: max(0, tolerance))
  }

  /// This color with each RGB channel clamped to the unit interval.
  public var clamped: SRGBColor { SRGBColor(ColorMath.clamped(channels), alpha: alpha) }

  /// Composites this color over the background using unpremultiplied source-over.
  /// Returns transparent black when the resulting opacity is zero.
  public func composited(over background: SRGBColor) -> SRGBColor {
    if alpha == 0 { return background.alpha == 0 ? .clear : background }
    if background.alpha == 0 || alpha == 1 { return self }

    let remaining = 1 - alpha
    let opacity = alpha.addingProduct(background.alpha, remaining)
    let scale = max(alpha, background.alpha)
    let sourceWeight = alpha / scale
    let backgroundWeight = (background.alpha / scale) * remaining
    func channel(_ source: Double, _ backdrop: Double) -> Double {
      ColorMath.blend(a: source, weightA: sourceWeight, b: backdrop, weightB: backgroundWeight)
    }
    return SRGBColor(
      red: channel(red, background.red), green: channel(green, background.green),
      blue: channel(blue, background.blue), alpha: opacity)
  }

  /// Decodes the extended sRGB transfer curve.
  public var linearSRGB: LinearSRGBColor {
    LinearSRGBColor(
      red: ColorMath.decode(red), green: ColorMath.decode(green),
      blue: ColorMath.decode(blue), alpha: alpha)
  }

  /// Converts to extended Display P3 through CIE XYZ.
  public var displayP3: DisplayP3Color { xyz.displayP3 }
  /// Converts to CIE XYZ relative to D65.
  public var xyz: XYZColor { linearSRGB.xyz }
  /// Converts to Cartesian OKLab.
  public var oklab: OKLabColor { xyz.oklab }
  /// Converts to polar OKLCH, canonicalizing powerless chroma and hue to zero.
  public var oklch: OKLCHColor { oklab.oklch }
  /// Clamps RGB to the sRGB gamut and measures CAM16 hue, chroma, and CIE L* tone.
  public var hct: HCTColor { CAM16.standard.hct(from: self) }

  var channels: SIMD3<Double> { SIMD3(red, green, blue) }

  init(_ channels: SIMD3<Double>, alpha: Double) {
    self.init(red: channels.x, green: channels.y, blue: channels.z, alpha: alpha)
  }
}
