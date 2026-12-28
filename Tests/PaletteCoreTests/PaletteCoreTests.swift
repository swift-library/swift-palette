// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import Testing

@testable import PaletteCore

@Test func hexAndCanonicalChannels() throws {
  let short = try SRGBColor(hex: "#aB39")
  #expect(short.argb32 == 0x99AA_BB33)
  #expect(short.hexString(includeAlpha: true) == "#AABB3399")
  #expect(try SRGBColor(hex: "010203") == SRGBColor(argb32: 0xFF01_0203))
  #expect(try SRGBColor(hex: "F09") == SRGBColor(argb32: 0xFFFF_0099))
  #expect(try SRGBColor(hex: short.hexString(includeAlpha: true)) == short)
  for invalid in [" #fff", "#123456789", "123456789123", "#g00", "Ｆ00"] {
    #expect(throws: PaletteError.invalidHexFormat(invalid)) { try SRGBColor(hex: invalid) }
  }

  let color = SRGBColor(red: -.zero, green: .infinity, blue: .nan, alpha: -.zero)
  #expect(color == .clear)
  #expect(color.red.sign == .plus && color.alpha.sign == .plus)
  #expect(SRGBColor(red: -1, green: 0.5, blue: 2, alpha: .infinity).argb32 == 0xFF00_80FF)
}

@Test func standardPrimaryConversionsAndExtendedRoundTrip() {
  let red = SRGBColor(red: 1, green: 0, blue: 0)
  #expect(abs(red.xyz.x - 0.412_390_799_265_959_3) < 1e-14)
  #expect(abs(red.oklab.lightness - 0.627_955_36) < 1e-7)
  #expect(abs(red.oklab.a - 0.224_863_06) < 1e-7)
  #expect(abs(red.oklab.b - 0.125_846_30) < 1e-7)
  #expect(abs(red.oklch.hue - 29.2339) < 0.0001)
  #expect(red.oklab.deltaE(to: red.oklch.oklab) < 1e-14)

  let p3 = DisplayP3Color(red: 0, green: 1, blue: 0, alpha: 0.4)
  #expect(abs(p3.xyz.y - 0.691_738_521_836_506_2) < 1e-14)
  #expect(!p3.srgb.isInGamut)
  #expect(p3.srgb.displayP3.isInGamut)
  #expect(p3.srgb.displayP3.alpha == 0.4)
  #expect(abs(p3.srgb.displayP3.green - 1) < 1e-12)

  let linear = LinearSRGBColor(red: -10, green: 0.2, blue: 10, alpha: 0.1)
  let encoded = linear.srgb
  #expect(abs(encoded.linearSRGB.red - linear.red) < 1e-12)
  #expect(abs(encoded.linearSRGB.blue - linear.blue) < 1e-12)
  #expect(abs(linear.xyz.linearSRGB.green - linear.green) < 1e-12)
  let overlarge = SRGBColor(red: .greatestFiniteMagnitude, green: 0, blue: 0)
  #expect(overlarge.linearSRGB.red == 0)
}

@Test func localMINDEAndPowerlessHue() {
  let nearNeutral = OKLCHColor(lightness: 0.5, chroma: 0.000_004, hue: 180, alpha: 0.4)
  #expect(nearNeutral == OKLCHColor(lightness: 0.5, chroma: 0, hue: 0, alpha: 0.4))

  let origin = OKLCHColor(lightness: 0.7, chroma: 0.35, hue: 140, alpha: 0.4)
  let mapped = origin.gamutMapped(to: .srgb)
  let wide = origin.gamutMapped(to: .displayP3)
  #expect(mapped.srgb.isInGamut && wide.displayP3.isInGamut)
  #expect(mapped.chroma < wide.chroma)
  #expect(mapped.alpha == origin.alpha && wide.alpha == origin.alpha)
  #expect(origin.srgb.gamutMapped(to: .srgb).isInGamut(tolerance: 0))
  #expect(origin.srgb.gamutMapped(to: .displayP3).displayP3.isInGamut)

  let highlight = OKLCHColor(lightness: 1.1, chroma: 0.3, hue: 90, alpha: 0.5)
  #expect(
    highlight.gamutMapped(to: .displayP3)
      == OKLCHColor(lightness: 1, chroma: 0, hue: 0, alpha: 0.5))
}

@Test func interpolationArcsAndPremultiplication() {
  let first = OKLCHColor(lightness: 0.4, chroma: 0.1, hue: 350)
  let second = OKLCHColor(lightness: 0.6, chroma: 0.1, hue: 10)
  #expect(first.interpolated(to: second, t: 0.5).hue == 0)
  #expect(first.interpolated(to: second, t: 0.5, hueMethod: .longer).hue == 180)
  #expect(first.interpolated(to: second, t: 0.5, hueMethod: .increasing).hue == 0)
  #expect(first.interpolated(to: second, t: 0.5, hueMethod: .decreasing).hue == 180)
  #expect(first.interpolated(to: first, t: 0.5, hueMethod: .longer).hue == 170)
  let opposite = OKLCHColor(lightness: 0.6, chroma: 0.1, hue: 170)
  #expect(first.interpolated(to: opposite, t: 0.5, hueMethod: .longer).hue == 260)

  let powerless = OKLCHColor(lightness: 0.1, chroma: 0, hue: 90, alpha: 0)
  let transparent = OKLabColor(lightness: 0.4, a: 0.2, b: -0.1, alpha: 0)
  #expect(
    powerless.interpolated(to: second, t: 0.5, hueMethod: .longer)
      == OKLCHColor(lightness: 0.6, chroma: 0.1, hue: 10, alpha: 0.5))
  #expect(
    transparent.interpolated(to: .init(lightness: 0.6, a: 0, b: 0.1, alpha: 0), t: 0.5)
      == OKLabColor(lightness: 0.5, a: 0.1, b: 0, alpha: 0))
  #expect(first.interpolated(to: second, t: .nan) == first)
  #expect(SRGBColor.clear.interpolated(to: .white, t: .infinity) == .white)
}

@Test func cam16ReferenceAndConstantToneBoundary() {
  let white = SRGBColor.white.hct
  #expect(white.tone == 100)
  #expect(abs(white.hue - 209.492) < 0.001)
  #expect(abs(white.chroma - 2.8690) < 0.001)
  #expect(SRGBColor.black.hct == HCTColor(hue: 0, chroma: 0, tone: 0))
  let red = SRGBColor(red: 1, green: 0, blue: 0).hct
  #expect(abs(red.hue - 27.4082) < 0.0001)
  #expect(abs(red.chroma - 113.3579) < 0.0001)
  #expect(abs(red.tone - 53.2329) < 0.0001)

  let island = HCTColor(hue: 113, chroma: 21, tone: 98.8).srgb.hct
  #expect(abs(island.hue - 113) < 1e-4)
  #expect(abs(island.chroma - 21) < 1e-4)
  for target in [
    HCTColor(hue: 300, chroma: 100, tone: 99.5, alpha: 0.3),
    HCTColor(hue: 15, chroma: .greatestFiniteMagnitude, tone: 99.9),
    HCTColor(hue: 282, chroma: 90, tone: 0.0001),
  ] {
    let output = target.srgb
    #expect(output.isInGamut(tolerance: 0))
    #expect(output.alpha == target.alpha)
    #expect(abs(output.hct.tone - target.tone) < 3e-6)
  }
  let neutral = HCTColor(hue: 90, chroma: 0, tone: 50).srgb.hct
  #expect(neutral.chroma < 1e-10)
  #expect(abs(neutral.tone - 50) < 1e-9)
}

@Test func cam16RoundTripsCubeAndNearBlack() {
  let values = [0.0, 0.0001, 0.04045, 0.15, 0.5, 0.9, 1.0]
  for red in values {
    for green in values {
      for blue in values {
        let color = SRGBColor(red: red, green: green, blue: blue, alpha: 0.25)
        let actual = color.hct.srgb
        #expect(abs(color.red - actual.red) < 1e-5, "RGB: \(color), round trip: \(actual)")
        #expect(abs(color.green - actual.green) < 1e-5, "RGB: \(color), round trip: \(actual)")
        #expect(abs(color.blue - actual.blue) < 1e-5, "RGB: \(color), round trip: \(actual)")
        #expect(actual.alpha == 0.25)
      }
    }
  }
}

@Test func sourceOverAndStandardContrast() {
  let source = SRGBColor(red: 1, green: 0, blue: 0, alpha: 0.5)
  let background = SRGBColor(red: 0, green: 0, blue: 1, alpha: 0.5)
  #expect(
    source.composited(over: background)
      == SRGBColor(red: 2.0 / 3, green: 0, blue: 1.0 / 3, alpha: 0.75))
  #expect(SRGBColor.clear.composited(over: .clear) == .clear)
  #expect(Contrast.relativeLuminance(of: source) == 0.2126)
  #expect(Contrast.wcagRatio(foreground: .black, background: .white) == 21)
  #expect(Contrast.wcagRatio(foreground: .clear, background: background) == 1)
  #expect(abs(Contrast.apca(text: .black, background: .white) - 106.0407) < 0.001)
  #expect(abs(Contrast.apca(text: .white, background: .black) + 107.8847) < 0.001)
  #expect(Contrast.bestReadableForeground(on: .black) == .white)
  let transparentRed = SRGBColor(red: 1, green: 0, blue: 0, alpha: 0)
  #expect(
    Contrast.bestReadableForeground(on: .white, candidates: [transparentRed, .clear])
      == transparentRed)
  #expect(Contrast.bestReadableForeground(on: .white, candidates: []) == nil)
}

@Test func tonalScaleOpaqueStopsAndHCTContrast() throws {
  let seed = try SRGBColor(hex: "#6750A480")
  let standard = seed.scale50to950()
  #expect(standard.space == .oklch(gamut: .srgb))
  #expect(standard.colors.count == 11)
  #expect(standard.colors.allSatisfy { $0.alpha == 1 && $0.isInGamut(tolerance: 0) })
  #expect(standard[.s600] == standard.colors[6])
  #expect(Contrast.bestReadableForeground(on: standard[.s600]) == .white)
  #expect(TonalStep.s50 < .s950)

  let hct = seed.scale50to950(in: .hct)
  let tones = [98.0, 95, 90, 80, 70, 60, 50, 40, 30, 20, 10]
  for (index, stop) in hct.colors.enumerated() {
    #expect(stop.alpha == 1 && stop.isInGamut(tolerance: 0))
    #expect(abs(stop.hct.tone - tones[index]) < 3e-6)
    for earlier in 0..<index {
      let difference = tones[earlier] - tones[index]
      let ratio = Contrast.wcagRatio(foreground: stop, background: hct.colors[earlier])
      if difference >= 40 { #expect(ratio >= 3) }
      if difference >= 50 { #expect(ratio >= 4.5) }
      if difference >= 60 { #expect(ratio >= 7) }
    }
  }
}

@Test func deltaESaturatesAndPreservesSubnormalDistances() {
  let maximum = Double.greatestFiniteMagnitude
  let positive = OKLabColor(lightness: maximum, a: 0, b: 0)
  let negative = OKLabColor(lightness: -maximum, a: 0, b: 0)
  #expect(positive.deltaE(to: negative) == maximum)
  #expect(negative.deltaE(to: positive) == maximum)
  #expect(positive.deltaE(to: positive) == 0)

  let origin = OKLabColor(lightness: 0, a: 0, b: 0)
  let diagonal = OKLabColor(lightness: maximum, a: maximum, b: 0)
  let subnormal = OKLabColor(lightness: .leastNonzeroMagnitude, a: 0, b: 0)
  #expect(diagonal.deltaE(to: origin) == maximum)
  #expect(subnormal.deltaE(to: origin) == .leastNonzeroMagnitude)
}

@Test func deltaESaturatesAtTheRoundedOverflowBoundary() {
  let color = OKLabColor(lightness: 1.796_007_932_999_086e308, a: 7.782_102_373_685_04e306, b: 0)
  let origin = OKLabColor(lightness: 0, a: 0, b: 0)
  #expect(color.deltaE(to: origin) == .greatestFiniteMagnitude)
}

@Test func interpolationPreservesExtremeCoordinatesAndSubnormalOpacity() {
  let maximum = Double.greatestFiniteMagnitude
  let lab = OKLabColor(lightness: maximum, a: 0, b: 0, alpha: 0.1)
  let lch = OKLCHColor(lightness: maximum, chroma: maximum, hue: 0, alpha: 0.1)
  #expect(lab.interpolated(to: lab, t: 0.24) == lab)
  #expect(lch.interpolated(to: lch, t: 0.24) == lch)

  let neighboring = OKLabColor(lightness: maximum.nextDown, a: 0, b: 0, alpha: 0.1)
  let opposite = OKLabColor(lightness: -maximum, a: 0, b: 0, alpha: 0.1)
  #expect(lab.interpolated(to: neighboring, t: 0.5).lightness == maximum.nextDown)
  #expect(lab.interpolated(to: opposite, t: 0.5).lightness == 0)

  let dark = OKLabColor(lightness: 0.125, a: 0, b: 0, alpha: .leastNonzeroMagnitude)
  let light = OKLabColor(lightness: 0.625, a: 0, b: 0, alpha: .leastNonzeroMagnitude)
  let mixed = dark.interpolated(to: light, t: 0.5)
  #expect(mixed.lightness == 0.375)
  #expect(mixed.alpha == .leastNonzeroMagnitude)
}

@Test func interpolationPreservesContributionsAtUnequalExtremeOpacities() {
  let maximum = Double.greatestFiniteMagnitude
  let minimum = Double.leastNonzeroMagnitude
  let expected = 0x1.fffffffffffffp-51
  let lab = OKLabColor(lightness: maximum, a: -maximum, b: 0, alpha: minimum)
  let opaqueLab = OKLabColor(lightness: 0, a: 0, b: 0)
  for result in [lab.interpolated(to: opaqueLab, t: 0.5), opaqueLab.interpolated(to: lab, t: 0.5)] {
    #expect(result.lightness == expected)
    #expect(result.a == -expected)
    #expect(result.alpha == 0.5)
  }

  let lch = OKLCHColor(lightness: maximum, chroma: 0.125, hue: 3, alpha: minimum)
  let opaqueLCH = OKLCHColor(lightness: 0, chroma: 0.125, hue: 3)
  for result in [lch.interpolated(to: opaqueLCH, t: 0.5), opaqueLCH.interpolated(to: lch, t: 0.5)] {
    #expect(result.lightness == expected)
    #expect(result.chroma == 0.125)
    #expect(result.alpha == 0.5)
  }
}

@Test func interpolationPreservesContributionsFromTinyTimeAndOpacity() {
  let tiny = 0x1p-1000
  let maximum = Double.greatestFiniteMagnitude
  let value = OKLabColor(lightness: maximum, a: 0, b: 0, alpha: tiny)
  let opaque = OKLabColor(lightness: 0, a: 0, b: 0)
  let result = opaque.interpolated(to: value, t: tiny)
  #expect(result.lightness == 0x1.fffffffffffffp-977)
  #expect(result.alpha == 1)
}

@Test func interpolationUsesStraightCoordinatesWhenOutputOpacityRoundsToZero() {
  let first = OKLabColor(lightness: 0.25, a: 0, b: 0, alpha: 0)
  let second = OKLabColor(lightness: 0.75, a: 0, b: 0, alpha: .leastNonzeroMagnitude)
  let lab = first.interpolated(to: second, t: 0.5)
  #expect(lab.alpha == 0)
  #expect(lab.lightness == 0.5)

  let polarFirst = OKLCHColor(lightness: 0.25, chroma: 0.125, hue: 3, alpha: 0)
  let polarSecond = OKLCHColor(
    lightness: 0.75, chroma: 0.375, hue: 3, alpha: .leastNonzeroMagnitude)
  let lch = polarFirst.interpolated(to: polarSecond, t: 0.5)
  #expect(lch.alpha == 0)
  #expect(lch.lightness == 0.5)
  #expect(lch.chroma == 0.25)
}

@Test func equalChromaticHueIsExactExceptForTheLongerArc() {
  let color = OKLCHColor(lightness: 0.5, chroma: 0.1, hue: 3)
  let fixedHueMethods: [HueInterpolationMethod] = [.shorter, .increasing, .decreasing]
  for method in fixedHueMethods {
    #expect(color.interpolated(to: color, t: 0.01, hueMethod: method).hue == 3)
  }
  #expect(color.interpolated(to: color, t: 0.25, hueMethod: .longer).hue == 93)
}

@Test func sourceOverPreservesExtremeChannelsAndSubnormalOpacity() {
  let maximum = Double.greatestFiniteMagnitude
  let extremeSource = SRGBColor(red: maximum, green: 0, blue: 0, alpha: 0.005)
  let extremeBackdrop = SRGBColor(red: maximum, green: 0, blue: 0, alpha: 0.015)
  #expect(extremeSource.composited(over: extremeBackdrop).red == maximum)

  let almostClear = SRGBColor(red: 0.5, green: 0.25, blue: 0.9, alpha: .leastNonzeroMagnitude)
  #expect(almostClear.composited(over: .clear) == almostClear)
  #expect(SRGBColor.clear.composited(over: almostClear) == almostClear)
  let other = SRGBColor(red: 0.25, green: 0.5, blue: 0.1, alpha: .leastNonzeroMagnitude)
  #expect(
    almostClear.composited(over: other)
      == SRGBColor(red: 0.375, green: 0.375, blue: 0.5, alpha: 2 * .leastNonzeroMagnitude))
  let hidden = SRGBColor(red: 1, green: 1, blue: 1, alpha: 0)
  #expect(hidden.composited(over: hidden) == .clear)
}

@Test func cam16RejectsInvalidTrialsAndHCTPreservesToneForExtremeTargets() {
  let negativeResponse: CAM16.Appearance? = CAM16.standard.appearance(of: SIMD3(repeating: -1))
  let negativeDenominator: CAM16.Appearance? = CAM16.standard.appearance(of: SIMD3(-1, 0.5, -0.4))
  let black: CAM16.Appearance? = CAM16.standard.appearance(of: .zero)
  #expect(negativeResponse == nil)
  #expect(negativeDenominator == nil)
  #expect(black?.hue == 0)
  #expect(black?.chroma == 0)

  for target in [
    HCTColor(hue: 210, chroma: 150, tone: 10),
    HCTColor(hue: 15, chroma: .greatestFiniteMagnitude, tone: 99.9),
  ] {
    let output = target.srgb
    #expect(output.isInGamut(tolerance: 0))
    #expect(abs(output.hct.tone - target.tone) < 3e-6)
  }
}

@Test func cam16AndHCTAcceptSubnormalInputs() {
  let s = Double.leastNonzeroMagnitude
  let forward = SRGBColor(red: 13 * s, green: 0, blue: 0).hct
  #expect(forward == HCTColor(hue: 0, chroma: 0, tone: 0))

  let inverse = HCTColor(hue: 0, chroma: 1, tone: 903 * s).srgb
  #expect(inverse.isInGamut(tolerance: 0))
  #expect(inverse.alpha == 1)
  #expect(max(inverse.red, inverse.green, inverse.blue) > 0)

  let valid = CAM16.standard.appearance(of: SIMD3(s, 0, 0))
  #expect(valid?.hue == 0)
  #expect(valid?.chroma == 0)
  #expect(CAM16.standard.appearance(of: SIMD3(-s, 0, 0)) == nil)
}
