// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore
import PaletteQuantizer
import Testing

@Test func syntheticBlocksPreserveCountsAndOrdering() throws {
  let colors: [(UInt8, UInt8, UInt8, Int)] = [
    (255, 0, 0, 9), (0, 255, 0, 7), (0, 0, 255, 5),
    (255, 255, 0, 3), (0, 255, 255, 2), (255, 0, 255, 1),
  ]
  var bytes: [UInt8] = []
  for (r, g, b, count) in colors {
    for _ in 0..<count { bytes.append(contentsOf: [r, g, b, 255]) }
  }
  let buffer = try RGBABuffer(width: 27, height: 1, bytes: bytes)
  let palette = ImagePalette.extract(from: buffer)
  #expect(palette.dominantColors.map(\.population) == colors.map(\.3))
  #expect(
    palette.dominantColors.map(\.color.argb32)
      == colors.map {
        SRGBColor(red8: $0.0, green8: $0.1, blue8: $0.2).argb32
      })
}

@Test func largeAndExtremeAspectSamplingConservesPixels() throws {
  for (width, height, expected) in [(3840, 2160, 4080), (100_000, 1, 4096), (1, 100_000, 4096)] {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for index in stride(from: 0, to: bytes.count, by: 4) {
      bytes[index] = 17
      bytes[index + 1] = 73
      bytes[index + 2] = 199
    }
    let buffer = try RGBABuffer(width: width, height: height, bytes: bytes)
    let options = QuantizerOptions(maxSampledPixels: 4096)
    let palette = ImagePalette.extract(from: buffer, options: options)
    #expect(palette.sampledPixelCount == expected)
    #expect(palette.acceptedPixelCount == expected)
    #expect(palette.sampledPixelCount <= options.maxSampledPixels)
    #expect(palette.acceptedPixelCount == palette.sampledPixelCount)
    #expect(palette.dominantColors.map(\.population) == [palette.acceptedPixelCount])
    #expect(palette.dominantColors.first?.color == SRGBColor(red8: 17, green8: 73, blue8: 199))
  }
}

@Test func richGradientConservesPopulationAndIsDeterministic() throws {
  var bytes: [UInt8] = []
  for i in 0..<1024 {
    bytes.append(contentsOf: [UInt8(i % 256), UInt8((i / 4) % 256), UInt8((i * 37) % 256), 255])
  }
  let buffer = try RGBABuffer(width: 32, height: 32, bytes: bytes)
  for iterations in [0, 1, 10] {
    let options = QuantizerOptions(maxColors: 16, maxIterations: iterations)
    let result = ImagePalette.extract(from: buffer, options: options)
    #expect(result == ImagePalette.extract(from: buffer, options: options))
    #expect(result.acceptedPixelCount == 1024)
    #expect(result.dominantColors.reduce(0) { $0 + $1.population } == 1024)
    #expect(Set(result.dominantColors.map(\.color.argb32)).count == result.dominantColors.count)
  }
}

@Test func additionalBufferBoundariesAndGray() throws {
  for (width, height) in [(-1, 1), (1, 0), (1, -1)] {
    #expect(throws: QuantizerError.invalidDimensions(width: width, height: height)) {
      try RGBABuffer(width: width, height: height, bytes: [])
    }
  }
  #expect(throws: QuantizerError.byteCountOverflow(width: .max, height: 2)) {
    try RGBABuffer(width: .max, height: 2, bytes: [])
  }
  let buffer = try RGBABuffer(
    width: 4, height: 1,
    bytes: [
      255, 0, 0, 0, 128, 128, 128, 1, 128, 128, 128, 255, 128, 128, 128, 255,
    ])
  let palette = ImagePalette.extract(from: buffer, options: .init(minimumAlpha: 0))
  #expect(palette.sampledPixelCount == 4)
  #expect(palette.acceptedPixelCount == 3)
  #expect(palette.dominantColors.first?.population == 3)
  #expect(palette.dominantColors.first?.color.argb32 == 0xFF80_8080)
}

@Test func concurrentPaletteExtractionIsDeterministic() async throws {
  var bytes: [UInt8] = []
  for i in 0..<128 {
    bytes.append(contentsOf: [UInt8(i * 2), UInt8((i * 17) % 256), UInt8((i * 53) % 256), 255])
  }
  let buffer = try RGBABuffer(width: 128, height: 1, bytes: bytes)
  let options = QuantizerOptions(maxColors: 8)
  let expected = ImagePalette.extract(from: buffer, options: options)
  await withTaskGroup(of: Bool.self) { group in
    for _ in 0..<32 {
      group.addTask {
        let color = SRGBColor(red: 0.3, green: 0.5, blue: 0.7)
        return color.hct.srgb.isInGamut
          && ImagePalette.extract(from: buffer, options: options) == expected
      }
    }
    for await matches in group { #expect(matches) }
  }
}
