// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

enum ColorMath {
  static let radiansPerDegree = Double.pi / 180

  static func finite(_ value: Double) -> Double {
    value.isFinite && value != 0 ? value : 0
  }

  static func unit(_ value: Double) -> Double {
    value > 0 ? min(1, value) : 0
  }

  // Callers pass nonnegative weights of at most one, scaled before premultiplying.
  static func blend(a: Double, weightA: Double, b: Double, weightB: Double) -> Double {
    if weightA <= 0 { return b }
    if weightB <= 0 || a == b { return a }

    // The sum of two positive representable weights is positive, even for subnormals.
    let total = weightA + weightB
    if a == 0 { return (weightB / total) * b }
    if b == 0 { return (weightA / total) * a }

    let aDominates = weightA >= weightB
    let anchor = aDominates ? a : b
    let other = aDominates ? b : a
    let fraction = min(weightA, weightB) / total
    if a.sign == b.sign || max(abs(a), abs(b)) <= Double.greatestFiniteMagnitude / 2 {
      // The difference is representable, and fusion keeps subnormal results rounded once.
      return anchor.addingProduct(fraction, other - anchor)
    }

    // These terms have opposite signs, so adding them cannot overflow.
    return (1 - fraction) * anchor + fraction * other
  }

  struct BlendWeight {
    let significand: Double
    let exponent: Int

    init(_ fraction: Double, opacity: Double) {
      if fraction == 0 || opacity == 0 {
        significand = 0
        exponent = 0
      } else {
        // The product of the significands stays in range even when the weight itself underflows.
        let product = fraction.significand * opacity.significand
        significand = product.significand
        exponent = fraction.exponent + opacity.exponent + product.exponent
      }
    }

    func scaled(relativeTo exponent: Int) -> Double {
      Double(sign: .plus, exponent: self.exponent - exponent, significand: significand)
    }
  }

  static func blend(a: Double, weightA: BlendWeight, b: Double, weightB: BlendWeight) -> Double {
    if weightA.significand == 0 { return b }
    if weightB.significand == 0 || a == b { return a }

    let commonExponent = max(weightA.exponent, weightB.exponent) + 1
    let smallestExponent = min(weightA.exponent, weightB.exponent) - commonExponent
    // Both scaled weights are at most one. Leave a bit for division by their sum.
    if smallestExponent > Double.leastNormalMagnitude.exponent {
      return blend(
        a: a, weightA: weightA.scaled(relativeTo: commonExponent),
        b: b, weightB: weightB.scaled(relativeTo: commonExponent))
    }

    let aDominates = weightA.exponent > weightB.exponent
    let dominant = aDominates ? a : b
    let minor = aDominates ? b : a
    if minor == 0 { return dominant }
    let stronger = aDominates ? weightA : weightB
    let weaker = aDominates ? weightB : weightA

    // At this separation the sum of the weights rounds to the stronger weight. Apply
    // the weaker weight's exponent together with the channel exponent before rounding.
    let minorExponent = minor.exponent + weaker.exponent - stronger.exponent
    let resultExponent = max(dominant.exponent, minorExponent)
    let scaledMinor = Double(
      sign: minor.sign, exponent: minorExponent - resultExponent,
      significand: weaker.significand / stronger.significand)
    let scaledDominant =
      dominant == 0
      ? 0
      : Double(
        sign: dominant.sign, exponent: dominant.exponent - resultExponent,
        significand: dominant.significand)
    let sum = scaledDominant.addingProduct(scaledMinor, minor.significand)
    return Double(sign: .plus, exponent: resultExponent, significand: sum)
  }

  static func byte(_ value: Double) -> UInt8 {
    UInt8((unit(value) * 255).rounded())
  }

  static func hue(_ value: Double) -> Double {
    let remainder = finite(value).truncatingRemainder(dividingBy: 360)
    if remainder < 0 {
      // Rounding can turn the sum into 360 when the remainder is near zero.
      let wrapped = 360 + remainder
      return wrapped < 360 ? wrapped : 0
    }
    return remainder == 0 ? 0 : remainder
  }

  static func cube(_ value: Double) -> Double { value * value * value }

  static func decode(_ value: Double) -> Double {
    if abs(value) <= 0.04045 { return value / 12.92 }
    let magnitude = ElementaryMath.power((abs(value) + 0.055) / 1.055, 2.4)
    return value < 0 ? -magnitude : magnitude
  }

  static func encode(_ value: Double) -> Double {
    if abs(value) <= 0.003_130_8 { return 12.92 * value }
    let magnitude = 1.055 * ElementaryMath.power(abs(value), 1 / 2.4) - 0.055
    return value < 0 ? -magnitude : magnitude
  }

  static func inCube(_ channels: SIMD3<Double>, tolerance: Double = 0) -> Bool {
    let lower = -tolerance
    let upper = 1 + tolerance
    return lower <= channels.x && channels.x <= upper
      && lower <= channels.y && channels.y <= upper
      && lower <= channels.z && channels.z <= upper
  }

  static func clamped(_ channels: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(unit(channels.x), unit(channels.y), unit(channels.z))
  }

  static func dot(_ lhs: SIMD3<Double>, _ rhs: SIMD3<Double>) -> Double {
    lhs.x * rhs.x + lhs.y * rhs.y + lhs.z * rhs.z
  }
}

struct Matrix3 {
  let first: SIMD3<Double>
  let second: SIMD3<Double>
  let third: SIMD3<Double>

  init(_ first: SIMD3<Double>, _ second: SIMD3<Double>, _ third: SIMD3<Double>) {
    self.first = first
    self.second = second
    self.third = third
  }

  func applied(to point: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(ColorMath.dot(first, point), ColorMath.dot(second, point), ColorMath.dot(third, point))
  }

  var inverse: Matrix3 {
    func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
      SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
    let x = cross(second, third)
    let y = cross(third, first)
    let z = cross(first, second)
    let determinant = ColorMath.dot(first, x)
    return Matrix3(
      SIMD3(x.x, y.x, z.x) / determinant,
      SIMD3(x.y, y.y, z.y) / determinant,
      SIMD3(x.z, y.z, z.z) / determinant
    )
  }
}

enum ColorMatrices {
  static let srgbToXYZ = Matrix3(
    SIMD3(0.412_390_799_265_959_3, 0.357_584_339_383_878_0, 0.180_480_788_401_834_3),
    SIMD3(0.212_639_005_871_510_24, 0.715_168_678_767_756_0, 0.072_192_315_360_733_71),
    SIMD3(0.019_330_818_715_591_82, 0.119_194_779_794_625_98, 0.950_532_152_249_660_7)
  )
  static let xyzToSRGB = Matrix3(
    SIMD3(3.240_969_941_904_522_6, -1.537_383_177_570_094_0, -0.498_610_760_293_003_44),
    SIMD3(-0.969_243_636_280_879_6, 1.875_967_501_507_720_4, 0.041_555_057_407_175_60),
    SIMD3(0.055_630_079_696_993_63, -0.203_976_958_888_976_5, 1.056_971_514_242_878_4)
  )
  static let p3ToXYZ = Matrix3(
    SIMD3(0.486_570_948_648_216_0, 0.265_667_693_169_093_0, 0.198_217_285_234_362_5),
    SIMD3(0.228_974_564_069_748_7, 0.691_738_521_836_506_2, 0.079_286_914_093_745_0),
    SIMD3(0, 0.045_113_381_858_902_624, 1.043_944_368_900_976_0)
  )
  static let xyzToP3 = Matrix3(
    SIMD3(2.493_496_911_941_426_3, -0.931_383_617_919_124_2, -0.402_710_784_450_717_0),
    SIMD3(-0.829_488_969_561_574_9, 1.762_664_060_318_346_5, 0.023_624_685_841_943_577),
    SIMD3(0.035_845_830_243_784_46, -0.076_172_389_268_041_8, 0.956_884_524_007_687_1)
  )
  static let xyzToLMS = Matrix3(
    SIMD3(0.819_022_443_216_431_9, 0.361_906_256_280_122_1, -0.128_873_782_612_164_14),
    SIMD3(0.032_983_667_198_027_07, 0.929_286_846_896_554_6, 0.036_144_668_169_998_41),
    SIMD3(0.048_177_199_566_046_255, 0.264_239_524_944_227_64, 0.633_547_825_813_693_6)
  )
  static let lmsRootToOKLab = Matrix3(
    SIMD3(0.210_454_255_3, 0.793_617_785_0, -0.004_072_046_8),
    SIMD3(1.977_998_495_1, -2.428_592_205_0, 0.450_593_709_9),
    SIMD3(0.025_904_037_1, 0.782_771_766_2, -0.808_675_766_0)
  )
  static let lmsToXYZ = xyzToLMS.inverse
  static let okLabToLMSRoot = lmsRootToOKLab.inverse
}
