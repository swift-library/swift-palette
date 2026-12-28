// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

struct ColorPopulation {
  let argb: UInt32
  let population: Int
}

struct PixelSampling {
  let sampledCount: Int
  let acceptedCount: Int
  let colors: [ColorPopulation]

  init(buffer: RGBABuffer, options: QuantizerOptions) {
    let (sampleWidth, sampleHeight) = Self.grid(
      width: buffer.width, height: buffer.height, limit: options.maxSampledPixels)
    sampledCount = sampleWidth * sampleHeight

    let horizontal = GridAxis(dimension: buffer.width, count: sampleWidth)
    let vertical = GridAxis(dimension: buffer.height, count: sampleHeight)
    var populations: [UInt32: Int] = [:]
    var accepted = 0

    for row in 0..<sampleHeight {
      let rowStart = vertical.center(at: row) * buffer.width
      for column in 0..<sampleWidth {
        let offset = 4 * (rowStart + horizontal.center(at: column))
        if buffer.bytes[offset + 3] < options.minimumAlpha { continue }
        accepted += 1
        let red = UInt32(buffer.bytes[offset])
        let green = UInt32(buffer.bytes[offset + 1])
        let blue = UInt32(buffer.bytes[offset + 2])
        let argb = 0xFF00_0000 | (red << 16) | (green << 8) | blue
        populations[argb, default: 0] += 1
      }
    }
    acceptedCount = accepted
    colors = populations.map { ColorPopulation(argb: $0.key, population: $0.value) }
      .sorted { $0.argb < $1.argb }
  }

  private static func grid(width: Int, height: Int, limit: Int) -> (Int, Int) {
    let count = width * height
    if count <= limit { return (width, height) }
    let scale = (Double(limit) / Double(count)).squareRoot()
    let sampleWidth = max(1, min(width, Int(Double(width) * scale)))
    let sampleHeight = max(1, min(height, Int(Double(height) * scale)))
    if sampleWidth == 1 { return (1, min(height, limit)) }
    if sampleHeight == 1 { return (min(width, limit), 1) }
    if sampleWidth * sampleHeight > limit { return (max(1, limit / sampleHeight), sampleHeight) }
    return (sampleWidth, sampleHeight)
  }

  private struct GridAxis {
    let denominator: Int
    let quotient: Int
    let remainder: Int

    init(dimension: Int, count: Int) {
      denominator = 2 * count
      quotient = dimension / denominator
      remainder = dimension % denominator
    }

    func center(at index: Int) -> Int {
      let factor = 2 * index + 1
      // Only the remainder is multiplied before dividing. Each product fits in Int.
      return factor * quotient + (factor * remainder) / denominator
    }
  }
}
