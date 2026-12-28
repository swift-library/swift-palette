// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore

enum SemanticSwatches {
  // Profile limits and targets are stored in hundredths.
  private static let percent: Int128 = 100

  private struct Profile {
    let role: SwatchRole
    let saturation: ClosedRange<Int128>
    let lightness: ClosedRange<Int128>
    let targetSaturation: Int128
    let targetLightness: Int128

    init(
      _ role: SwatchRole, saturation: ClosedRange<Int128>, lightness: ClosedRange<Int128>,
      targetSaturation: Int128, targetLightness: Int128
    ) {
      self.role = role
      self.saturation = saturation
      self.lightness = lightness
      self.targetSaturation = targetSaturation
      self.targetLightness = targetLightness
    }
  }

  private static let profiles = [
    Profile(
      .vibrant, saturation: 35...100, lightness: 30...70,
      targetSaturation: 100, targetLightness: 50),
    Profile(
      .darkVibrant, saturation: 35...100, lightness: 0...45,
      targetSaturation: 100, targetLightness: 26),
    Profile(
      .lightVibrant, saturation: 35...100, lightness: 55...100,
      targetSaturation: 100, targetLightness: 74),
    Profile(
      .muted, saturation: 0...40, lightness: 30...70,
      targetSaturation: 30, targetLightness: 50),
    Profile(
      .darkMuted, saturation: 0...40, lightness: 0...45,
      targetSaturation: 30, targetLightness: 26),
    Profile(
      .lightMuted, saturation: 0...40, lightness: 55...100,
      targetSaturation: 30, targetLightness: 74),
  ]

  static func select(from swatches: [PaletteSwatch]) -> [SwatchRole: PaletteSwatch] {
    guard let first = swatches.first else { return [:] }
    let maxPopulation = Int128(first.population)
    let coordinates = swatches.map { hsl(of: $0.color) }
    var claimed: Set<UInt32> = []
    var result: [SwatchRole: PaletteSwatch] = [:]

    for profile in profiles {
      var best: PaletteSwatch?
      var bestScore = QuantizerFraction.zero
      // Dominant order already breaks ties by higher population and then lower packed RGB.
      for (swatch, hsl) in zip(swatches, coordinates) {
        guard !claimed.contains(swatch.color.argb32),
          contains(profile.saturation, hsl.saturation), contains(profile.lightness, hsl.lightness)
        else { continue }
        let score = score(
          saturation: hsl.saturation, lightness: hsl.lightness, profile: profile,
          population: Int128(swatch.population), maxPopulation: maxPopulation)
        if score > bestScore {
          best = swatch
          bestScore = score
        }
      }
      if let best {
        result[profile.role] = best
        claimed.insert(best.color.argb32)
      }
    }
    return result
  }

  private static func hsl(of color: SRGBColor)
    -> (saturation: QuantizerFraction, lightness: QuantizerFraction)
  {
    let maximum = Int128(max(color.red8, color.green8, color.blue8))
    let minimum = Int128(min(color.red8, color.green8, color.blue8))
    let delta = maximum - minimum
    let sum = maximum + minimum
    let lightness = QuantizerFraction(numerator: sum, denominator: 510)
    let saturation =
      delta == 0 ? .zero : QuantizerFraction(numerator: delta, denominator: min(sum, 510 - sum))
    return (saturation, lightness)
  }

  private static func contains(_ limits: ClosedRange<Int128>, _ coordinate: QuantizerFraction)
    -> Bool
  {
    let scaled = percent * coordinate.numerator
    return limits.lowerBound * coordinate.denominator <= scaled
      && scaled <= limits.upperBound * coordinate.denominator
  }

  private static func score(
    saturation: QuantizerFraction, lightness: QuantizerFraction, profile: Profile,
    population: Int128, maxPopulation: Int128
  ) -> QuantizerFraction {
    let saturationDenominator = saturation.denominator
    let lightnessDenominator = lightness.denominator
    let saturationCloseness =
      percent * saturationDenominator
      - abs(percent * saturation.numerator - profile.targetSaturation * saturationDenominator)
    let lightnessCloseness =
      percent * lightnessDenominator
      - abs(percent * lightness.numerator - profile.targetLightness * lightnessDenominator)

    // Both targets share a factor of 100. The common denominator is at most
    // 100 × 255 × 510 × 16,384, so even comparing two scores fits in Int128.
    let common = percent * saturationDenominator * lightnessDenominator
    let numerator =
      24 * saturationCloseness * lightnessDenominator * maxPopulation
      + 52 * lightnessCloseness * saturationDenominator * maxPopulation
      + 24 * population * common
    return QuantizerFraction(numerator: numerator, denominator: common * maxPopulation)
  }
}
