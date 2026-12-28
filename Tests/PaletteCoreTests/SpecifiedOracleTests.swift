// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore
import Testing

@Test func localMINDEReferenceColors() {
  let vectors: [(Double, Double, Double, UInt32)] = [
    (0.70, 0.30, 30, 0xFFFF_5843),
    (0.60, 0.40, 260, 0xFF06_73FF),
    (0.60, 0.25, 30, 0xFFF1_0000),
  ]
  for (lightness, chroma, hue, expected) in vectors {
    let input = OKLCHColor(lightness: lightness, chroma: chroma, hue: hue)
    #expect(input.gamutMapped(to: .srgb).srgb.argb32 == expected, "input: \(input)")
  }
  let nearBlack = OKLCHColor(lightness: 0.01, chroma: 0.40, hue: 225)
  let nearBlackResult = nearBlack.gamutMapped(to: .srgb).srgb
  #expect(abs(nearBlackResult.red - 0.000_024_091_928) < 1e-10)
  #expect(abs(nearBlackResult.green) < 1e-10)
  #expect(abs(nearBlackResult.blue - 0.000_842_540_996) < 1e-10)
  // Final binary-search trial for this reference case.
  let candidate = OKLCHColor(lightness: 0.01, chroma: 0.024_511_718_75, hue: 225)
  #expect(candidate.oklab.deltaE(to: nearBlackResult.oklab) <= 0.0201)
}

@Test func hctDisconnectedGapReference() {
  for chroma in [10.0, 15.0] {
    let output = HCTColor(hue: 113, chroma: chroma, tone: 98.8).srgb.hct
    #expect(abs(output.chroma - 6.572_036) < 0.0001, "requested chroma: \(chroma)")
    #expect(abs(output.tone - 98.8) < 3e-6)
  }
}

@Test func apcaPublishedGrayVectors() throws {
  let gray = try SRGBColor(hex: "#888")
  #expect(abs(Contrast.apca(text: gray, background: .white) - 63.06) < 0.02)
  #expect(abs(Contrast.apca(text: .white, background: gray) + 68.54) < 0.02)
  #expect(Contrast.apca(text: gray, background: gray) == 0)
}

@Test func hueInterpolationBoundaryMatrix() {
  let first = OKLCHColor(lightness: 0.5, chroma: 0.1, hue: 10)
  let opposite = OKLCHColor(lightness: 0.5, chroma: 0.1, hue: 190)
  for method in HueInterpolationMethod.allCases {
    #expect(
      first.interpolated(to: opposite, t: 0.5, hueMethod: method).hue
        == (method == .decreasing ? 280 : 100))
    #expect(first.interpolated(to: opposite, t: -1, hueMethod: method) == first)
    #expect(first.interpolated(to: opposite, t: 2, hueMethod: method) == opposite)
    #expect(first.interpolated(to: opposite, t: .nan, hueMethod: method) == first)
  }
  let powerless = OKLCHColor(lightness: 0.5, chroma: 0.000_004, hue: 240)
  #expect(powerless.interpolated(to: first, t: 0.5).hue == 10)
  #expect(powerless.interpolated(to: powerless, t: 0.5, hueMethod: .longer).hue == 0)
}

@Test func p3TonalScalesAndNeutralSeed() throws {
  let seed = try SRGBColor(hex: "#FF330080")
  let scale = seed.scale50to950(in: .oklch(gamut: .displayP3))
  #expect(scale.colors.count == 11)
  #expect(scale.colors.allSatisfy { $0.displayP3.isInGamut && $0.alpha == 1 })
  let neutral = SRGBColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.1).scale50to950()
  #expect(neutral.colors.allSatisfy { $0.oklch.chroma == 0 && $0.alpha == 1 })
  for index in 1..<neutral.colors.count {
    #expect(neutral.colors[index - 1].oklab.lightness > neutral.colors[index].oklab.lightness)
  }
}

@Test func displayP3GamutMappingAndRoundTrips() {
  for color in [
    DisplayP3Color(red: 1, green: 0, blue: 0),
    DisplayP3Color(red: 0, green: 1, blue: 0),
    DisplayP3Color(red: 0.9, green: 0.15, blue: 0.6),
  ] {
    let original = color.oklch
    let mapped = original.gamutMapped(to: .displayP3)
    #expect(mapped == original)
    let roundTrip = color.xyz.displayP3
    #expect(abs(roundTrip.red - color.red) < 1e-7)
    #expect(abs(roundTrip.green - color.green) < 1e-7)
    #expect(abs(roundTrip.blue - color.blue) < 1e-7)
  }
  for hue in [0.0, 30, 120, 225, 300] {
    let color = OKLCHColor(lightness: 0.6, chroma: 0.6, hue: hue)
    let mapped = color.gamutMapped(to: .displayP3)
    #expect(mapped.displayP3.isInGamut)
    #expect(mapped.chroma < color.chroma)
  }
}

@Test func hctToneAndContrastAcrossHues() {
  let breakpoint = SRGBColor(red: 0.040_449_987_68, green: 0.040_449_987_68, blue: 0.040_449_987_68)
  #expect(abs(breakpoint.hct.srgb.hct.tone - breakpoint.hct.tone) < 3e-6)
  #expect(abs(breakpoint.hct.tone - 2.828) < 0.01)
  for target in [
    HCTColor(hue: 0, chroma: 100, tone: 99.99), HCTColor(hue: 282, chroma: 90, tone: 0.0001),
  ] {
    #expect(target.srgb.isInGamut(tolerance: 0))
    #expect(abs(target.srgb.hct.tone - target.tone) < 3e-6)
  }
  let tones = [98.0, 95, 90, 80, 70, 60, 50, 40, 30, 20, 10]
  for hue in stride(from: 0.0, to: 360, by: 30) {
    let seed = HCTColor(hue: hue, chroma: 50, tone: 50).srgb
    let colors = seed.scale50to950(in: .hct).colors
    for i in colors.indices {
      for j in 0..<i {
        let difference = tones[j] - tones[i]
        let ratio = Contrast.wcagRatio(foreground: colors[i], background: colors[j])
        if difference >= 40 { #expect(ratio >= 3) }
        if difference >= 50 { #expect(ratio >= 4.5) }
        if difference >= 60 { #expect(ratio >= 7) }
      }
    }
  }
}

@Test func hexGrammarAndContrastPolicy() throws {
  for (input, expected) in [
    ("abc", "#AABBCCFF"), ("abcd", "#AABBCCDD"), ("aAbBcC", "#AABBCCFF"), ("aAbBcCdD", "#AABBCCDD"),
  ] {
    for prefix in ["", "#"] {
      #expect(try SRGBColor(hex: prefix + input).hexString(includeAlpha: true) == expected)
    }
  }
  for input in ["", "#", "12345", "1234567", "##fff", "fff ", "0x1234", "-fff"] {
    #expect(throws: PaletteError.invalidHexFormat(input)) { try SRGBColor(hex: input) }
  }
  let red = SRGBColor(red: 1, green: 0, blue: 0, alpha: 0.5)
  #expect(red.composited(over: .clear) == red)
  let backdrop = SRGBColor(red: 0, green: 0, blue: 1, alpha: 0.1)
  let opaque = SRGBColor(red: 0, green: 0, blue: 1)
  #expect(
    Contrast.wcagRatio(foreground: red, background: backdrop)
      == Contrast.wcagRatio(foreground: red, background: opaque))
  for metric in ContrastMetric.allCases {
    #expect(Contrast.bestReadableForeground(on: .white, candidates: [], metric: metric) == nil)
    #expect(
      Contrast.bestReadableForeground(on: .white, candidates: [.clear, .clear], metric: metric)
        == .clear)
  }
}

@Test func hueArcsAndPremultipliedValues() {
  let cases: [(Double, Double, [Double])] = [
    (10, 70, [40, 220, 40, 220]),
    (70, 10, [40, 220, 220, 40]),
    (350, 10, [0, 180, 0, 180]),
    (10, 350, [0, 180, 180, 0]),
    (190, 10, [100, 100, 280, 100]),
  ]
  let methods: [HueInterpolationMethod] = [.shorter, .longer, .increasing, .decreasing]
  for (from, to, expected) in cases {
    let a = OKLCHColor(lightness: 0.4, chroma: 0.1, hue: from)
    let b = OKLCHColor(lightness: 0.6, chroma: 0.2, hue: to)
    for (index, method) in methods.enumerated() {
      #expect(a.interpolated(to: b, t: 0.5, hueMethod: method).hue == expected[index])
    }
  }
  let a = OKLCHColor(lightness: 0.2, chroma: 0.1, hue: 30, alpha: 0.25)
  let b = OKLCHColor(lightness: 0.8, chroma: 0.3, hue: 30, alpha: 0.75)
  let mixed = a.interpolated(to: b, t: 0.5)
  #expect(abs(mixed.lightness - 0.65) < 1e-14)
  #expect(abs(mixed.chroma - 0.25) < 1e-14)
  #expect(mixed.alpha == 0.5)
}

@Test func displayP3LocalMINDEReferenceVectors() {
  let vectors: [(Double, Double, Double, Double, Double, Double)] = [
    (0.70, 0.40, 30, 1, 0.285223, 0.192905),
    (0.60, 0.45, 260, 0.164613, 0.432236, 1),
    (0.75, 0.40, 145, 0, 0.855126, 0),
  ]
  for (l, c, h, r, g, b) in vectors {
    let input = OKLCHColor(lightness: l, chroma: c, hue: h)
    let actual = input.gamutMapped(to: .displayP3).displayP3.clamped
    let clipped = input.displayP3.clamped
    #expect(abs(actual.red - r) < 1e-4)
    #expect(abs(actual.green - g) < 1e-4)
    #expect(abs(actual.blue - b) < 1e-4)
    #expect(
      max(
        abs(actual.red - clipped.red), abs(actual.green - clipped.green),
        abs(actual.blue - clipped.blue)) > 0.01)
  }
}
