// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore
import Testing

@testable import PaletteQuantizer

private func exhaustiveClusters(_ colors: [ColorPopulation], seeds: [OKLabColor], iterations: Int)
  -> [UInt32: Int]
{
  let points = colors.map { SRGBColor(argb32: $0.argb).oklab }
  func squared(_ a: OKLabColor, _ b: OKLabColor) -> Double {
    let x = a.lightness - b.lightness
    let y = a.a - b.a
    let z = a.b - b.b
    return x * x + y * y + z * z
  }
  func nearest(_ point: OKLabColor, _ centroids: [OKLabColor]) -> Int {
    var best = 0
    for index in centroids.indices.dropFirst() {
      if squared(point, centroids[index]) < squared(point, centroids[best]) { best = index }
    }
    return best
  }
  var assignments = points.map { nearest($0, seeds) }
  for _ in 0..<iterations {
    var groups = [[Int]](repeating: [], count: seeds.count)
    for index in points.indices { groups[assignments[index]].append(index) }
    var means = [OKLabColor?](repeating: nil, count: seeds.count)
    for index in groups.indices where !groups[index].isEmpty {
      var l = 0.0
      var a = 0.0
      var b = 0.0
      var weight = 0
      for point in groups[index] {
        let n = colors[point].population
        l += points[point].lightness * Double(n)
        a += points[point].a * Double(n)
        b += points[point].b * Double(n)
        weight += n
      }
      means[index] = OKLabColor(
        lightness: l / Double(weight), a: a / Double(weight), b: b / Double(weight))
    }
    var changed = false
    for point in points.indices {
      var best = assignments[point]
      for candidate in means.indices {
        guard let mean = means[candidate], let current = means[best] else { continue }
        let newDistance = squared(points[point], mean)
        let oldDistance = squared(points[point], current)
        if newDistance < oldDistance || (newDistance == oldDistance && candidate < best) {
          best = candidate
        }
      }
      if best != assignments[point] { changed = true }
      assignments[point] = best
    }
    if !changed { break }
  }
  var result: [UInt32: Int] = [:]
  for cluster in seeds.indices {
    let members = points.indices.filter { assignments[$0] == cluster }
    guard !members.isEmpty else { continue }
    let population = members.reduce(0) { $0 + colors[$1].population }
    let argb: UInt32
    if members.count == 1 {
      argb = colors[members[0]].argb
    } else {
      var l = 0.0
      var a = 0.0
      var b = 0.0
      for index in members {
        let weight = Double(colors[index].population)
        l += points[index].lightness * weight
        a += points[index].a * weight
        b += points[index].b * weight
      }
      let lab = OKLabColor(
        lightness: l / Double(population), a: a / Double(population), b: b / Double(population))
      argb = lab.srgb.gamutMapped(to: .srgb).argb32
    }
    result[argb, default: 0] += population
  }
  return result
}

@Test func exhaustiveAssignmentsMatchPaletteExtraction() throws {
  for pattern in 0..<3 {
    var bytes: [UInt8] = []
    var counts: [UInt32: Int] = [:]
    for i in 0..<512 {
      let color: SRGBColor
      switch pattern {
      case 0:
        color = SRGBColor(
          red8: UInt8(i % 256), green8: UInt8((i * 73) % 256), blue8: UInt8((i / 2 * 29) % 256))
      case 1:
        color = SRGBColor(
          red8: UInt8((i % 7) * 4 + (i % 5 == 0 ? 180 : 10)), green8: UInt8((i % 11) * 3),
          blue8: UInt8((i % 13) * 4))
      default:
        color = SRGBColor(
          red8: UInt8((i % 8) * 36), green8: UInt8(((i / 8) % 8) * 36),
          blue8: UInt8(((i / 64) % 8) * 36))
      }
      bytes.append(contentsOf: [color.red8, color.green8, color.blue8, 255])
      counts[color.argb32, default: 0] += 1
    }
    let entries = counts.keys.sorted().map { ColorPopulation(argb: $0, population: counts[$0]!) }
    let seeds = WuQuantizer.centroids(from: entries, limit: 12)
    let buffer = try RGBABuffer(width: 512, height: 1, bytes: bytes)
    for iterations in [0, 1, 5, 10] {
      let expected = exhaustiveClusters(entries, seeds: seeds, iterations: iterations)
      let actual = ImagePalette.extract(
        from: buffer, options: .init(maxColors: 12, maxIterations: iterations))
      #expect(
        Dictionary(
          uniqueKeysWithValues: actual.dominantColors.map { ($0.color.argb32, $0.population) })
          == expected, "pattern: \(pattern), iterations: \(iterations)")
    }
  }
}

@Test func emptySeedClustersAreCompacted() {
  let entries = [
    ColorPopulation(argb: 0xFFFF_0000, population: 2),
    ColorPopulation(argb: 0xFF00_00FF, population: 3),
  ]
  let seed = SRGBColor(argb32: 0xFFFF_0000).oklab
  for iterations in [0, 1, 5, 10] {
    let result = WSMeans.quantize(entries, seeds: [seed, seed, seed], maxIterations: iterations)
    #expect(result.count == 1)
    #expect(result.first?.population == 5)
  }
}

@Test func canonicalCentroidMerging() {
  let first = SRGBColor(argb32: 4_286_414_206)
  let second = SRGBColor(argb32: 4_286_808_961)
  let center = SRGBColor(red8: 128, green8: 128, blue8: 128)
  let a = first.oklab
  let b = second.oklab
  let seed = OKLabColor(
    lightness: (a.lightness + b.lightness) / 2, a: (a.a + b.a) / 2, b: (a.b + b.b) / 2)
  #expect(a.deltaE(to: seed) < a.deltaE(to: center.oklab))
  #expect(b.deltaE(to: seed) < b.deltaE(to: center.oklab))
  #expect(seed.srgb.gamutMapped(to: .srgb).argb32 == center.argb32)
  let entries = [first, second, center].map { ColorPopulation(argb: $0.argb32, population: 1) }
  let result = WSMeans.quantize(entries, seeds: [seed, center.oklab], maxIterations: 0)
  #expect(result.count == 1)
  #expect(result.first?.argb == center.argb32)
  #expect(result.first?.population == 3)
}

@Test func weightedBlackAndWhiteCentroid() throws {
  var bytes = [UInt8]()
  for _ in 0..<9 { bytes.append(contentsOf: [0, 0, 0, 255]) }
  bytes.append(contentsOf: [255, 255, 255, 255])
  let buffer = try RGBABuffer(width: 10, height: 1, bytes: bytes)
  for iterations in [0, 10] {
    let palette = ImagePalette.extract(
      from: buffer, options: .init(maxColors: 1, maxIterations: iterations))
    #expect(palette.dominantColors.count == 1)
    #expect(palette.dominantColors.first?.color.argb32 == 0xFF03_0303)
    #expect(palette.dominantColors.first?.population == 10)
  }
}

@Test func weightedDifferentialAcrossSyntheticPatterns() throws {
  let populations = [1, 2, 5, 13, 37, 95]
  for pattern in 0..<3 {
    var bytes: [UInt8] = []
    var counts: [UInt32: Int] = [:]
    for i in 0..<48 {
      let color: SRGBColor
      switch pattern {
      case 0:
        color = SRGBColor(
          red8: UInt8(i * 5), green8: UInt8((i * 43) % 256), blue8: UInt8((i * 89) % 256))
      case 1:
        color = SRGBColor(
          red8: UInt8((i % 6) * 7 + (i % 2) * 170), green8: UInt8((i * 11) % 130),
          blue8: UInt8((i * 17) % 120))
      default:
        color = SRGBColor(
          red8: UInt8((i % 4) * 85), green8: UInt8(((i / 4) % 4) * 85), blue8: UInt8((i / 16) * 127)
        )
      }
      let population = populations[(i * 5 + pattern) % populations.count]
      counts[color.argb32, default: 0] += population
      for _ in 0..<population {
        bytes.append(contentsOf: [color.red8, color.green8, color.blue8, 255])
      }
    }
    let buffer = try RGBABuffer(width: bytes.count / 4, height: 1, bytes: bytes)
    let entries = counts.keys.sorted().map { ColorPopulation(argb: $0, population: counts[$0]!) }
    #expect(entries.count < buffer.width * buffer.height)
    #expect(Set(entries.map(\.population)).count >= 6)
    let seeds = WuQuantizer.centroids(from: entries, limit: 8)
    for iterations in [0, 1, 5, 10] {
      let expected = exhaustiveClusters(entries, seeds: seeds, iterations: iterations)
      let result = ImagePalette.extract(
        from: buffer, options: .init(maxColors: 8, maxIterations: iterations))
      let actual = Dictionary(
        uniqueKeysWithValues: result.dominantColors.map { ($0.color.argb32, $0.population) })
      #expect(actual == expected, "pattern: \(pattern), iterations: \(iterations)")
      #expect(result.acceptedPixelCount == buffer.width * buffer.height)
    }
  }
}
