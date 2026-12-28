// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

struct CAM16 {
  struct Appearance {
    let hue: Double
    let chroma: Double

    static let achromatic = Appearance(hue: 0, chroma: 0)

    var uv: SIMD2<Double> {
      let angle = hue * ColorMath.radiansPerDegree
      return chroma * SIMD2(ElementaryMath.cosine(angle), ElementaryMath.sine(angle))
    }
  }

  static let standard = CAM16()
  private static let cat16 = Matrix3(
    SIMD3(0.401_288, 0.650_173, -0.051_461),
    SIMD3(-0.250_268, 1.204_414, 0.045_854),
    SIMD3(-0.002_079, 0.048_952, 0.953_127)
  )
  private static let srgbToXYZ100 = Matrix3(
    SIMD3(41.233_895, 35.762_064, 18.051_042),
    SIMD3(21.26, 71.52, 7.22),
    SIMD3(1.932_141, 11.916_382, 95.034_478)
  )
  private static let kappa = 24_389.0 / 27

  let achromaticDirection: SIMD3<Double>
  private let adaptation: SIMD3<Double>
  private let luminanceAdaptation: Double
  private let brightnessInduction: Double
  private let lightnessExponent: Double
  private let chromaInduction: Double
  private let whiteResponse: Double

  private init() {
    let backgroundY = Self.y(fromTone: 50)
    let adaptingLuminance = (200 / Double.pi) * backgroundY
    let coneWhite = Self.cat16.applied(to: SIMD3(95.047, 100, 108.883))
    let discount = 1 - ElementaryMath.exponential((-adaptingLuminance - 42) / 92) / 3.6
    adaptation = (100 * discount) / coneWhite + (1 - discount)

    let k = 1 / (5 * adaptingLuminance + 1)
    let k4 = k * k * k * k
    luminanceAdaptation =
      0.2 * k4 * (5 * adaptingLuminance)
      + 0.1 * (1 - k4) * (1 - k4) * ElementaryMath.cubeRoot(5 * adaptingLuminance)
    brightnessInduction = 0.725 / ElementaryMath.power(backgroundY, 0.2)
    lightnessExponent = 0.69 * (1.48 + backgroundY.squareRoot())
    chromaInduction = ElementaryMath.power(
      1.64 - ElementaryMath.power(0.29, backgroundY), 0.73)

    let white = Self.compress(coneWhite * adaptation, luminanceAdaptation: luminanceAdaptation)
    whiteResponse = (2 * white.x + white.y + 0.05 * white.z) * brightnessInduction

    let unadapted = Self.cat16.inverse.applied(to: SIMD3(repeating: 1) / adaptation)
    let achromatic = Self.srgbToXYZ100.inverse.applied(to: unadapted)
    achromaticDirection = achromatic / ColorMath.dot(Contrast.luminanceWeights, achromatic)
  }

  func hct(from color: SRGBColor) -> HCTColor {
    let linear = color.clamped.linearSRGB.channels
    let appearance = appearance(of: linear) ?? .achromatic
    let y = ColorMath.dot(Contrast.luminanceWeights, linear)
    return HCTColor(
      hue: appearance.hue, chroma: appearance.chroma, tone: Self.tone(fromY: y), alpha: color.alpha)
  }

  func appearance(of linear: SIMD3<Double>) -> Appearance? {
    // This leaves headroom for both matrices and the adaptation applied to Newton trials.
    let limit = Double.greatestFiniteMagnitude / 1_024
    guard linear.x.isFinite, linear.y.isFinite, linear.z.isFinite,
      abs(linear.x) <= limit, abs(linear.y) <= limit, abs(linear.z) <= limit
    else { return nil }
    if linear == .zero { return .achromatic }

    let xyz = Self.srgbToXYZ100.applied(to: linear)
    let cone = Self.cat16.applied(to: xyz) * adaptation
    let compressed = Self.compress(cone, luminanceAdaptation: luminanceAdaptation)

    let response = (2 * compressed.x + compressed.y + 0.05 * compressed.z) * brightnessInduction
    let denominator = compressed.x + compressed.y + 1.05 * compressed.z + 0.305
    guard response.isFinite, denominator.isFinite, response >= 0, denominator > 0 else {
      return nil
    }
    if response == 0 {
      // Compression can round a valid nonnegative subnormal input to zero.
      return linear.x >= 0 && linear.y >= 0 && linear.z >= 0 ? .achromatic : nil
    }

    // The common response offset of 0.1 cancels in the opponent and achromatic equations.
    let a = (compressed.x - compressed.y) + (compressed.z - compressed.y) / 11
    let b = ((compressed.x - compressed.z) + (compressed.y - compressed.z)) / 9
    let opponent = ElementaryMath.hypotenuse(a, b)
    let j = ElementaryMath.power(response / whiteResponse, lightnessExponent)
    guard j.isFinite else { return nil }
    guard j > 0, opponent > 0 else { return .achromatic }

    let angle = ElementaryMath.angle(y: b, x: a)
    let eccentricity = (ElementaryMath.cosine(angle + 2) + 3.8) / 4
    let t = (50_000.0 / 13) * brightnessInduction * eccentricity * opponent / denominator
    guard t.isFinite, t >= 0 else { return nil }
    let chroma = ElementaryMath.power(t, 0.9) * chromaInduction * j.squareRoot()
    guard chroma.isFinite else { return nil }
    return Appearance(hue: ColorMath.hue(angle / ColorMath.radiansPerDegree), chroma: chroma)
  }

  private static func compress(_ cone: SIMD3<Double>, luminanceAdaptation: Double) -> SIMD3<Double>
  {
    func response(_ value: Double) -> Double {
      let magnitude = ElementaryMath.power(luminanceAdaptation * abs(value) / 100, 0.42)
      let compressed = 400 * magnitude / (27.13 + magnitude)
      return value < 0 ? -compressed : compressed
    }
    return SIMD3(response(cone.x), response(cone.y), response(cone.z))
  }

  // XYZ for CAM16 is scaled to 100. Tone and the solver use the unit-scale luminance plane.
  static func y(fromTone tone: Double) -> Double {
    tone <= 8 ? tone / kappa : ColorMath.cube((tone + 16) / 116)
  }

  private static func tone(fromY y: Double) -> Double {
    y <= 216.0 / 24_389 ? y * kappa : 116 * ElementaryMath.cubeRoot(y) - 16
  }
}
