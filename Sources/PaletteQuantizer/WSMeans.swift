// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

import PaletteCore

enum WSMeans {
  private struct Point {
    let entry: ColorPopulation
    let lab: SIMD3<Double>

    init(_ entry: ColorPopulation) {
      self.entry = entry
      let color = SRGBColor(argb32: entry.argb).oklab
      lab = SIMD3(color.lightness, color.a, color.b)
    }
  }

  private struct Cluster {
    var sum = SIMD3<Double>(repeating: 0)
    var population = 0
    var uniqueCount = 0
    var firstColor: UInt32 = 0

    var mean: SIMD3<Double> { sum / Double(population) }

    mutating func add(_ point: Point) {
      if uniqueCount == 0 { firstColor = point.entry.argb }
      uniqueCount += 1
      population += point.entry.population
      sum += point.lab * Double(point.entry.population)
    }

    var canonicalColor: UInt32 {
      if uniqueCount == 1 { return firstColor }
      let lab = mean
      return OKLabColor(lightness: lab.x, a: lab.y, b: lab.z).srgb
        .gamutMapped(to: .srgb).argb32
    }
  }

  static func quantize(
    _ colors: [ColorPopulation], seeds: [OKLabColor], maxIterations: Int
  ) -> [ColorPopulation] {
    let points = colors.map(Point.init)
    let initialCentroids = seeds.map { SIMD3($0.lightness, $0.a, $0.b) }
    var assignments: [Int] = []
    assignments.reserveCapacity(points.count)
    var clusters = [Cluster](repeating: Cluster(), count: seeds.count)

    for point in points {
      var best = 0
      var distance = distanceSquared(point.lab, initialCentroids[0])
      for candidate in initialCentroids.indices.dropFirst() {
        let candidateDistance = distanceSquared(point.lab, initialCentroids[candidate])
        if candidateDistance < distance {
          best = candidate
          distance = candidateDistance
        }
      }
      assignments.append(best)
      clusters[best].add(point)
    }
    compact(&clusters, assignments: &assignments)

    for _ in 0..<maxIterations {
      let centroids = clusters.map(\.mean)
      let count = centroids.count
      let distances = pairwiseDistances(centroids)
      var next = [Cluster](repeating: Cluster(), count: count)
      var changed = false

      for index in points.indices {
        let point = points[index]
        let previous = assignments[index]
        var best = previous
        var distance = distanceSquared(point.lab, centroids[previous])
        for candidate in centroids.indices {
          if candidate == previous || distances[best * count + candidate] > 4 * distance {
            continue
          }
          let candidateDistance = distanceSquared(point.lab, centroids[candidate])
          if candidateDistance < distance || (candidateDistance == distance && candidate < best) {
            best = candidate
            distance = candidateDistance
          }
        }
        changed = changed || best != previous
        assignments[index] = best
        next[best].add(point)
      }
      compact(&next, assignments: &assignments)
      clusters = next
      if !changed { break }
    }

    var populations: [UInt32: Int] = [:]
    for cluster in clusters {
      populations[cluster.canonicalColor, default: 0] += cluster.population
    }
    return populations.map { ColorPopulation(argb: $0.key, population: $0.value) }
  }

  private static func compact(_ clusters: inout [Cluster], assignments: inout [Int]) {
    var newIndices = [Int](repeating: 0, count: clusters.count)
    var active: [Cluster] = []
    for index in clusters.indices {
      if clusters[index].population > 0 {
        newIndices[index] = active.count
        active.append(clusters[index])
      }
    }
    for index in assignments.indices {
      assignments[index] = newIndices[assignments[index]]
    }
    clusters = active
  }

  private static func pairwiseDistances(_ centroids: [SIMD3<Double>]) -> [Double] {
    let count = centroids.count
    var distances = [Double](repeating: 0, count: count * count)
    for i in centroids.indices {
      for j in 0..<i {
        let distance = distanceSquared(centroids[i], centroids[j])
        distances[i * count + j] = distance
        distances[j * count + i] = distance
      }
    }
    return distances
  }

  private static func distanceSquared(_ first: SIMD3<Double>, _ second: SIMD3<Double>) -> Double {
    let delta = first - second
    return delta.x * delta.x + delta.y * delta.y + delta.z * delta.z
  }
}
