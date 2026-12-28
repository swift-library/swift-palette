// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore

enum WuQuantizer {
  private struct Box {
    var lower: SIMD3<Int>
    var upper: SIMD3<Int>
  }

  private struct Moment {
    let weight: Int64
    let red: Int64
    let green: Int64
    let blue: Int64
    let squares: Int64

    var squaredChannelSums: Int64 {
      red * red + green * green + blue * blue
    }

    var variance: QuantizerFraction {
      QuantizerFraction(
        numerator: Int128(weight * squares - squaredChannelSums), denominator: Int128(weight))
    }

    func splitEnergy(with other: Moment) -> QuantizerFraction {
      // Both child weights together are at most 16,384. The numerator fits in Int64,
      // while cross-multiplication by another pair's weight product can exceed Int64.
      QuantizerFraction(
        numerator: Int128(squaredChannelSums * other.weight + other.squaredChannelSums * weight),
        denominator: Int128(weight * other.weight))
    }

    var centroid: OKLabColor {
      let scale = Double(weight) * 255
      return SRGBColor(
        red: Double(red) / scale, green: Double(green) / scale,
        blue: Double(blue) / scale
      ).oklab
    }

    static func - (lhs: Moment, rhs: Moment) -> Moment {
      Moment(
        weight: lhs.weight - rhs.weight, red: lhs.red - rhs.red, green: lhs.green - rhs.green,
        blue: lhs.blue - rhs.blue, squares: lhs.squares - rhs.squares)
    }
  }

  private struct Histogram {
    private static let side = 33
    private static let size = side * side * side

    private var weights = [Int64](repeating: 0, count: size)
    private var reds = [Int64](repeating: 0, count: size)
    private var greens = [Int64](repeating: 0, count: size)
    private var blues = [Int64](repeating: 0, count: size)
    private var squares = [Int64](repeating: 0, count: size)

    init(_ colors: [ColorPopulation]) {
      for entry in colors {
        let red = Int((entry.argb >> 16) & 255)
        let green = Int((entry.argb >> 8) & 255)
        let blue = Int(entry.argb & 255)
        let index = Self.index((red >> 3) + 1, (green >> 3) + 1, (blue >> 3) + 1)
        let population = Int64(entry.population)
        weights[index] += population
        reds[index] += Int64(red) * population
        greens[index] += Int64(green) * population
        blues[index] += Int64(blue) * population

        let r = Int64(red)
        let g = Int64(green)
        let b = Int64(blue)
        squares[index] += population * (r * r + g * g + b * b)
      }

      // One prefix pass per axis. The leading zero plane on each axis stays empty.
      for stride in [Self.side * Self.side, Self.side, 1] {
        for r in 1..<Self.side {
          for g in 1..<Self.side {
            for b in 1..<Self.side {
              let index = Self.index(r, g, b)
              let previous = index - stride
              weights[index] += weights[previous]
              reds[index] += reds[previous]
              greens[index] += greens[previous]
              blues[index] += blues[previous]
              squares[index] += squares[previous]
            }
          }
        }
      }
    }

    private static func index(_ r: Int, _ g: Int, _ b: Int) -> Int {
      (r * side + g) * side + b
    }

    func volume(of box: Box) -> Moment {
      let lo = box.lower
      let hi = box.upper
      let hhh = Self.index(hi.x, hi.y, hi.z)
      let hhl = Self.index(hi.x, hi.y, lo.z)
      let hlh = Self.index(hi.x, lo.y, hi.z)
      let hll = Self.index(hi.x, lo.y, lo.z)
      let lhh = Self.index(lo.x, hi.y, hi.z)
      let lhl = Self.index(lo.x, hi.y, lo.z)
      let llh = Self.index(lo.x, lo.y, hi.z)
      let lll = Self.index(lo.x, lo.y, lo.z)

      func sum(_ table: [Int64]) -> Int64 {
        let upper = (table[hhh] - table[hhl]) - (table[hlh] - table[hll])
        let lower = (table[lhh] - table[lhl]) - (table[llh] - table[lll])
        return upper - lower
      }
      return Moment(
        weight: sum(weights), red: sum(reds), green: sum(greens), blue: sum(blues),
        squares: sum(squares))
    }

    func split(_ box: Box) -> (lower: Box, upper: Box)? {
      let total = volume(of: box)
      var bestValue: QuantizerFraction?
      var winner: (Box, Box)?
      for axis in 0..<3 {
        guard box.lower[axis] < box.upper[axis] else { continue }
        for cut in (box.lower[axis] + 1)...box.upper[axis] {
          var lower = box
          lower.upper[axis] = cut
          let first = volume(of: lower)
          let second = total - first
          guard first.weight > 0 && second.weight > 0 else { continue }
          let value = first.splitEnergy(with: second)
          if bestValue.map({ value > $0 }) ?? true {
            bestValue = value
            var upper = box
            upper.lower[axis] = cut
            winner = (lower, upper)
          }
        }
      }
      return winner
    }
  }

  static func centroids(from colors: [ColorPopulation], limit: Int) -> [OKLabColor] {
    let histogram = Histogram(colors)
    let whole = Box(lower: SIMD3(repeating: 0), upper: SIMD3(repeating: 32))
    var boxes = [whole]
    var variances = [histogram.volume(of: whole).variance]

    while boxes.count < limit {
      var bestIndex: Int?
      var bestVariance = QuantizerFraction.zero
      for index in boxes.indices {
        if variances[index] > bestVariance {
          bestIndex = index
          bestVariance = variances[index]
        }
      }
      guard let bestIndex else { break }
      if let split = histogram.split(boxes[bestIndex]) {
        boxes[bestIndex] = split.lower
        variances[bestIndex] = histogram.volume(of: split.lower).variance
        boxes.append(split.upper)
        variances.append(histogram.volume(of: split.upper).variance)
      } else {
        variances[bestIndex] = .zero
      }
    }
    return boxes.map { histogram.volume(of: $0).centroid }
  }
}
