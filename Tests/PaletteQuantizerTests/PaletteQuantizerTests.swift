// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore
import PaletteQuantizer
import Testing

@Test func rgbaValidationAndOptionBounds() {
  #expect(throws: QuantizerError.invalidDimensions(width: 0, height: 1)) {
    try RGBABuffer(width: 0, height: 1, bytes: [])
  }
  #expect(throws: QuantizerError.byteCountOverflow(width: .max, height: .max)) {
    try RGBABuffer(width: .max, height: .max, bytes: [])
  }
  #expect(throws: QuantizerError.byteCountOverflow(width: .max, height: 1)) {
    try RGBABuffer(width: .max, height: 1, bytes: [])
  }
  #expect(throws: QuantizerError.invalidByteCount(expected: 4, actual: 3)) {
    try RGBABuffer(width: 1, height: 1, bytes: [0, 0, 0])
  }

  let low = QuantizerOptions(
    maxSampledPixels: .min, maxColors: 0, maxIterations: -5, minimumAlpha: 0)
  #expect(low.maxSampledPixels == 1)
  #expect(low.maxColors == 1)
  #expect(low.maxIterations == 0)
  #expect(low.minimumAlpha == 1)
  let high = QuantizerOptions(maxSampledPixels: .max, maxColors: .max, maxIterations: .max)
  #expect(high == .default)
}

@Test func exactPaletteUsesOpaqueIdentityAndSortsTies() throws {
  let bytes: [UInt8] = [
    255, 0, 0, 128, 0, 0, 255, 128, 0, 255, 0, 127,
    255, 0, 0, 255, 0, 255, 255, 0, 0, 255, 0, 200,
  ]
  let buffer = try RGBABuffer(width: 3, height: 2, bytes: bytes)
  let palette = ImagePalette.extract(from: buffer)
  #expect(palette.sampledPixelCount == 6)
  #expect(palette.acceptedPixelCount == 4)
  #expect(palette.dominantColors.map(\.population) == [2, 1, 1])
  #expect(
    palette.dominantColors.map { $0.color.argb32 } == [0xFFFF_0000, 0xFF00_00FF, 0xFF00_FF00])
  #expect(palette.vibrant == palette[.vibrant])
  #expect(palette.vibrant == palette.dominantColors.first)
  #expect(
    palette.vibrant?.textColor
      == Contrast.bestReadableForeground(on: SRGBColor(argb32: 0xFFFF_0000)))
}

@Test func transparentBufferHasNoSwatches() throws {
  let buffer = try RGBABuffer(width: 1, height: 1, bytes: [10, 20, 30, 0])
  let palette = ImagePalette.extract(from: buffer, options: .init(minimumAlpha: 0))
  #expect(palette.sampledPixelCount == 1)
  #expect(palette.acceptedPixelCount == 0)
  #expect(palette.dominantColors.isEmpty)
  #expect(SwatchRole.allCases.allSatisfy { palette[$0] == nil })
}

@Test func gridCentersForBothExtremeAspectOrientations() throws {
  let width = 997
  let limit = 3
  var bytes = [UInt8](repeating: 0, count: 4 * width)
  for (value, position) in [166, 498, 830].enumerated() {
    bytes[4 * position] = UInt8(value + 1)
    bytes[4 * position + 3] = 255
  }
  for dimensions in [(width, 1), (1, width)] {
    let buffer = try RGBABuffer(width: dimensions.0, height: dimensions.1, bytes: bytes)
    let palette = ImagePalette.extract(from: buffer, options: .init(maxSampledPixels: limit))
    #expect(palette.sampledPixelCount == 3)
    #expect(palette.acceptedPixelCount == 3)
    #expect(palette.dominantColors.map { $0.color.red8 } == [1, 2, 3])
  }
}

@Test func lossyQuantizationDeterminismAndPopulation() throws {
  var bytes: [UInt8] = []
  for index in 0..<64 {
    bytes.append(UInt8(index * 4))
    bytes.append(UInt8((index * 67) % 256))
    bytes.append(UInt8((index * 41) % 256))
    bytes.append(255)
  }
  let buffer = try RGBABuffer(width: 8, height: 8, bytes: bytes)
  for iterations in [0, 1, 10] {
    let options = QuantizerOptions(maxColors: 4, maxIterations: iterations)
    let palette = ImagePalette.extract(from: buffer, options: options)
    #expect(palette == ImagePalette.extract(from: buffer, options: options))
    #expect(palette.dominantColors.count == 4)
    #expect(Set(palette.dominantColors.map { $0.color.argb32 }).count == 4)
    #expect(palette.dominantColors.reduce(0) { $0 + $1.population } == palette.acceptedPixelCount)
    #expect(palette.acceptedPixelCount == 64)
  }
}

@Test func unsplittableWuBoxStillAssignsAtZeroIterations() throws {
  let buffer = try RGBABuffer(
    width: 4, height: 1,
    bytes: [16, 24, 32, 255, 17, 24, 32, 255, 18, 24, 32, 255, 19, 24, 32, 255])
  let palette = ImagePalette.extract(from: buffer, options: .init(maxColors: 3, maxIterations: 0))
  #expect(palette.dominantColors.count == 1)
  #expect(palette.dominantColors.first?.population == 4)
  #expect(palette.dominantColors.first?.color.green8 == 24)
  #expect(palette.dominantColors.first?.color.blue8 == 32)
}

@Test func allSemanticRolesUseDistinctCanonicalSwatches() throws {
  let colors: [UInt32] = [
    0xFFFF_0000, 0xFF85_0000, 0xFFFF_8585, 0xFFA6_5959, 0xFF56_2E2E, 0xFFD1_A9A9,
  ]
  let bytes: [UInt8] = colors.flatMap { packed in
    let color = SRGBColor(argb32: packed)
    return [color.red8, color.green8, color.blue8, color.alpha8]
  }
  let buffer = try RGBABuffer(width: colors.count, height: 1, bytes: bytes)
  let palette = ImagePalette.extract(from: buffer)
  #expect(SwatchRole.allCases.compactMap { palette[$0]?.color.argb32 } == colors)
  #expect(
    palette.dominantColors.allSatisfy { swatch in
      swatch.textColor == Contrast.bestReadableForeground(on: swatch.color)
    })
}

@Test func wuTiedSplitUsesTheEarlierCut() throws {
  let palette = try quantizeOpaqueReds([2, 10, 10, 18], maxColors: 2)
  #expect(palette.dominantColors.map { $0.color.red8 } == [13, 2])
  #expect(palette.dominantColors.map(\.population) == [3, 1])
}

@Test func wuTiedVarianceSplitsTheLowerIndexedBox() throws {
  let palette = try quantizeOpaqueReds([0, 8, 8, 180, 188, 188], maxColors: 3)
  #expect(palette.dominantColors.map { $0.color.red8 } == [185, 8, 0])
  #expect(palette.dominantColors.map(\.population) == [3, 2, 1])
}

@Test func semanticSaturationIncludesTheExactEligibilityBoundary() throws {
  let buffer = try RGBABuffer(width: 1, height: 1, bytes: [162, 78, 78, 255])
  let palette = ImagePalette.extract(from: buffer)
  #expect(palette.vibrant?.color.argb32 == 0xFFA2_4E4E)
  #expect(palette.muted == nil)
}

@Test func semanticScoreTiesPreferHigherPopulationThenLowerARGB() throws {
  let tied = try RGBABuffer(width: 2, height: 1, bytes: [233, 0, 0, 255, 255, 22, 22, 255])
  #expect(ImagePalette.extract(from: tied).vibrant?.color.argb32 == 0xFFE9_0000)

  let lighter: [UInt8] = [255, 30, 30, 255]
  let midpoint: [UInt8] = [255, 0, 0, 255]
  let bytes =
    Array(repeating: lighter, count: 102).flatMap { $0 }
    + Array(repeating: midpoint, count: 89).flatMap { $0 }
  let unequal = try RGBABuffer(width: 191, height: 1, bytes: bytes)
  let winner = ImagePalette.extract(from: unequal).vibrant
  #expect(winner?.color.argb32 == 0xFFFF_1E1E)
  #expect(winner?.population == 102)
}

private func quantizeOpaqueReds(_ reds: [UInt8], maxColors: Int) throws -> ImagePalette {
  let buffer = try RGBABuffer(
    width: reds.count, height: 1, bytes: reds.flatMap { [$0, 0, 0, 255] })
  return ImagePalette.extract(from: buffer, options: .init(maxColors: maxColors, maxIterations: 0))
}
