// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import Testing

@testable import PaletteCore

@Test func deterministicColorRoundTripBudgets() {
  var state: UInt64 = 0xD1B5_4A32_D192_ED03
  var samples: [SRGBColor] = []
  for red in [0.0, 1.0] {
    for green in [0.0, 1.0] {
      for blue in [0.0, 1.0] {
        samples.append(SRGBColor(red: red, green: green, blue: blue))
      }
    }
  }
  for i in 0...255 {
    let x = Double(i) / 255
    samples.append(SRGBColor(red: x, green: x, blue: x))
    for a in [0.0, 1.0] {
      for b in [0.0, 1.0] {
        samples.append(SRGBColor(red: x, green: a, blue: b))
        samples.append(SRGBColor(red: a, green: x, blue: b))
        samples.append(SRGBColor(red: a, green: b, blue: x))
      }
    }
  }
  for _ in 0..<4096 {
    var channels: [Double] = []
    for _ in 0..<3 {
      state = state &* 6_364_136_223_846_793_005 &+ 1
      channels.append(Double(state >> 11) / 9_007_199_254_740_992)
    }
    samples.append(SRGBColor(red: channels[0], green: channels[1], blue: channels[2]))
  }
  for color in samples {
    let linear = color.linearSRGB
    let matrix = linear.xyz.linearSRGB
    #expect(abs(matrix.red - linear.red) < 1e-12)
    #expect(abs(matrix.green - linear.green) < 1e-12)
    #expect(abs(matrix.blue - linear.blue) < 1e-12)
    let roundTrips = [linear.srgb, color.oklab.srgb, color.oklch.srgb, color.hct.srgb]
    let polar = color.oklch
    let polarRoundTrip = polar.srgb.oklch
    let polarLab = polar.oklab
    let roundLab = polarRoundTrip.oklab
    #expect(abs(polar.lightness - polarRoundTrip.lightness) < 1e-5)
    #expect(abs(polar.chroma - polarRoundTrip.chroma) < 1e-5)
    #expect(polarLab.deltaE(to: roundLab) < 1e-5)
    #expect(abs(color.hct.tone - color.hct.srgb.hct.tone) < 3e-6)
    for xyz in [
      color.xyz, DisplayP3Color(red: color.red, green: color.green, blue: color.blue).xyz,
    ] {
      let roundXYZ = xyz.oklab.xyz
      #expect(abs(xyz.x - roundXYZ.x) < 1e-11)
      #expect(abs(xyz.y - roundXYZ.y) < 1e-11)
      #expect(abs(xyz.z - roundXYZ.z) < 1e-11)
      let lab = xyz.oklab
      let roundLab = lab.xyz.oklab
      #expect(lab.deltaE(to: roundLab) < 1e-5)
    }
    let p3 = DisplayP3Color(red: color.red, green: color.green, blue: color.blue)
    #expect(p3.oklab.deltaE(to: p3.oklab.displayP3.oklab) < 1e-5)
    #expect(color.oklab.deltaE(to: color.oklab.srgb.oklab) < 1e-5)
    if polar.chroma >= 0.01 {
      let diff = abs(polar.hue - polarRoundTrip.hue)
      #expect(min(diff, 360 - diff) < 0.05)
    }
    for (index, roundTrip) in roundTrips.enumerated() {
      let error = max(
        abs(roundTrip.red - color.red), abs(roundTrip.green - color.green),
        abs(roundTrip.blue - color.blue))
      if index == 0 { #expect(error < 1e-7) }
      #expect(roundTrip.red.isFinite && roundTrip.green.isFinite && roundTrip.blue.isFinite)
      #expect(abs(roundTrip.red - color.red) < 1e-5, "input: \(color), output: \(roundTrip)")
      #expect(abs(roundTrip.green - color.green) < 1e-5, "input: \(color), output: \(roundTrip)")
      #expect(abs(roundTrip.blue - color.blue) < 1e-5, "input: \(color), output: \(roundTrip)")
    }
  }
}

@Test func nonFiniteAndSignedZeroCanonicalization() {
  for value in [Double.nan, .infinity, -.infinity] {
    let color = SRGBColor(red: value, green: value, blue: value, alpha: .nan)
    #expect(color == .clear)
    let linear = LinearSRGBColor(red: value, green: value, blue: value)
    #expect(linear.red == 0 && linear.green == 0 && linear.blue == 0)
    let p3 = DisplayP3Color(red: value, green: value, blue: value)
    #expect(p3.red == 0 && p3.green == 0 && p3.blue == 0)
    let xyz = XYZColor(x: value, y: value, z: value)
    #expect(xyz.x == 0 && xyz.y == 0 && xyz.z == 0)
    let lab = OKLabColor(lightness: value, a: value, b: value)
    #expect(lab.lightness == 0 && lab.a == 0 && lab.b == 0)
  }
  let negative = SRGBColor(red: -0.0, green: -0.0, blue: -0.0, alpha: -0.0)
  #expect(negative == .clear)
  #expect(Set([negative, .clear]).count == 1)
  let max = Double.greatestFiniteMagnitude
  for value in [max, -max, Double.leastNonzeroMagnitude] {
    let color = SRGBColor(red: value, green: value, blue: value)
    let converted = color.xyz.oklab.srgb
    #expect(converted.red.isFinite && converted.green.isFinite && converted.blue.isFinite)
  }
}

@Test func extendedLinearMatricesAndTransferBudgets() {
  var state: UInt64 = 0x7A9B_8C6D_5E4F_3210
  for _ in 0..<2048 {
    var values: [Double] = []
    for _ in 0..<3 {
      state = state &* 6_364_136_223_846_793_005 &+ 1
      values.append(Double(state >> 11) / 9_007_199_254_740_992 * 20 - 10)
    }
    let channels = SIMD3(values[0], values[1], values[2])
    let xyz = ColorMatrices.srgbToXYZ.applied(to: channels)
    let linear = ColorMatrices.xyzToSRGB.applied(to: xyz)
    let p3 = ColorMatrices.xyzToP3.applied(to: xyz)
    let p3XYZ = ColorMatrices.p3ToXYZ.applied(to: p3)
    let directP3 = ColorMatrices.xyzToP3.applied(to: ColorMatrices.p3ToXYZ.applied(to: channels))
    for i in 0..<3 {
      #expect(abs(linear[i] - channels[i]) < 1e-12)
      #expect(abs(p3XYZ[i] - xyz[i]) < 1e-12)
      #expect(abs(directP3[i] - channels[i]) < 1e-12)
      #expect(abs(ColorMath.encode(ColorMath.decode(channels[i])) - channels[i]) < 1e-7)
      #expect(abs(ColorMath.decode(ColorMath.encode(channels[i])) - channels[i]) < 1e-7)
    }
    let encoded = DisplayP3Color(red: values[0], green: values[1], blue: values[2])
    let p3Round = encoded.xyz.displayP3
    #expect(abs(encoded.red - p3Round.red) < 1e-7)
    #expect(abs(encoded.green - p3Round.green) < 1e-7)
    #expect(abs(encoded.blue - p3Round.blue) < 1e-7)
  }
  let singular = OKLabColor(lightness: 0.1, a: -0.252_310_029_019_914_06, b: 0)
  let reconstructed = singular.xyz.oklab
  #expect(singular.deltaE(to: reconstructed) < 2e-6)
}

@Test func hctLinearPlaneToneBudget() {
  for hue in stride(from: 0.0, to: 360, by: 30) {
    for tone in [0.0001, 2.828, 10, 30, 50, 75, 90, 98.8, 99.99] {
      let y =
        tone > 8
        ? ((tone + 16) / 116) * ((tone + 16) / 116) * ((tone + 16) / 116) : tone / (24389.0 / 27)
      let rgb = HCTSolver(hue: hue, chroma: 70, y: y).solve()
      let actualY = 0.2126 * rgb.x + 0.7152 * rgb.y + 0.0722 * rgb.z
      let actualTone =
        actualY > 216.0 / 24389
        ? 116 * ElementaryMath.cubeRoot(actualY) - 16 : (24389.0 / 27) * actualY
      #expect(abs(actualTone - tone) < 1e-9)
    }
  }
}
