// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

struct HCTSolver {
  private struct BoundarySample {
    let point: SIMD3<Double>
    let chroma: Double
    let hueError: Double
    let distance: Double
  }

  private struct Edge {
    let start: SIMD3<Double>
    let end: SIMD3<Double>

    func point(at fraction: Double) -> SIMD3<Double> { start + fraction * (end - start) }
  }

  private static let luminance = Contrast.luminanceWeights
  private let y: Double
  private let hue: Double
  private let chroma: Double
  private let newtonTarget: SIMD2<Double>?
  private let direction: SIMD2<Double>

  init(hue: Double, chroma: Double, y: Double) {
    self.y = y
    self.hue = hue
    self.chroma = chroma
    let radians = hue * ColorMath.radiansPerDegree
    direction = SIMD2(ElementaryMath.cosine(radians), ElementaryMath.sine(radians))
    // Targets this large are outside the cube's CAM16 chroma range. The boundary
    // score can rank them without forming an overflowing squared target norm.
    newtonTarget = chroma <= 1e12 ? chroma * direction : nil
  }

  func solve() -> SIMD3<Double> {
    let polygon = Self.polygon(at: y)
    let achromatic = CAM16.standard.achromaticDirection * y
    let achromaticInGamut = ColorMath.inCube(achromatic)
    if chroma == 0 && achromaticInGamut { return achromatic }

    let seed = achromaticInGamut ? achromatic : Self.centroid(of: polygon)
    if let root = newton(from: seed, iterations: 24) { return root }

    return boundarySolution(polygon: polygon, achromatic: achromaticInGamut ? achromatic : nil)
  }

  private static func centroid(of polygon: [SIMD3<Double>]) -> SIMD3<Double> {
    polygon.reduce(SIMD3(repeating: 0), +) / Double(polygon.count)
  }

  private static func polygon(at y: Double) -> [SIMD3<Double>] {
    // Intersect near white in complement coordinates to retain the narrow polygon near (1, 1, 1).
    let reflected = y > 0.5
    let level = reflected ? 1 - y : y
    var vertices: [SIMD3<Double>] = []
    for axis in 0..<3 {
      let firstFixed = (axis + 1) % 3
      let secondFixed = (axis + 2) % 3
      for first in 0...1 {
        for second in 0...1 {
          var point = SIMD3<Double>(repeating: 0)
          point[firstFixed] = Double(first)
          point[secondFixed] = Double(second)
          let lowY = ColorMath.dot(luminance, point)
          let highY = lowY + luminance[axis]
          guard lowY <= level && level <= highY else { continue }
          point[axis] = level == highY ? 1 : ColorMath.unit((level - lowY) / luminance[axis])
          if !vertices.contains(point) { vertices.append(point) }
        }
      }
    }
    if reflected { vertices = vertices.map { 1 - $0 } }

    let center = centroid(of: vertices)
    return vertices.sorted {
      ElementaryMath.angle(y: $0.y - center.y, x: $0.x - center.x)
        < ElementaryMath.angle(y: $1.y - center.y, x: $1.x - center.x)
    }
  }

  private func point(red: Double, green: Double) -> SIMD3<Double> {
    let weights = Self.luminance
    let blue = (y - (weights.x * red + weights.y * green)) / weights.z
    return SIMD3(red, green, blue)
  }

  private func squaredLength(_ vector: SIMD2<Double>) -> Double {
    vector.x * vector.x + vector.y * vector.y
  }

  private func converged(_ point: SIMD3<Double>, distance: Double) -> Bool {
    distance < 1e-12 && ColorMath.inCube(point, tolerance: 1e-12)
  }

  private func newton(from seed: SIMD3<Double>, iterations: Int) -> SIMD3<Double>? {
    guard let target = newtonTarget else { return nil }
    var position = point(red: seed.x, green: seed.y)
    let epsilon = max(1e-12, min(1e-7, 1e-4 * min(y, 1 - y)))
    for _ in 0..<iterations {
      guard let appearance = CAM16.standard.appearance(of: position) else { return nil }
      let uv = appearance.uv
      let base = uv - target
      let distance = squaredLength(base)
      if converged(position, distance: distance) { return position }

      let redPoint = point(red: position.x + epsilon, green: position.y)
      let greenPoint = point(red: position.x, green: position.y + epsilon)
      guard let redSample = CAM16.standard.appearance(of: redPoint),
        let greenSample = CAM16.standard.appearance(of: greenPoint)
      else { return nil }
      let red = (redSample.uv - uv) / epsilon
      let green = (greenSample.uv - uv) / epsilon
      let determinant = red.x * green.y - red.y * green.x
      let redNumerator = green.y * base.x - green.x * base.y
      let greenNumerator = red.x * base.y - red.y * base.x
      // Check the quotient before dividing, leaving headroom to reconstruct blue on the plane.
      let stepLimit = Double.greatestFiniteMagnitude / 64
      let minimumDivisor = max(abs(redNumerator), abs(greenNumerator)) / stepLimit
      guard determinant != 0, abs(determinant) >= minimumDivisor else { return nil }
      let deltaR = redNumerator / determinant
      let deltaG = greenNumerator / determinant

      var step = 1.0
      var improved = false
      // The undamped step counts as one of the eight evaluations.
      for _ in 0..<8 {
        let trial = point(red: position.x - step * deltaR, green: position.y - step * deltaG)
        if let appearance = CAM16.standard.appearance(of: trial) {
          let trialDistance = squaredLength(appearance.uv - target)
          if converged(trial, distance: trialDistance) { return trial }
          if trialDistance < distance {
            position = trial
            improved = true
            break
          }
        }
        step *= 0.5
      }
      if !improved { return nil }
    }
    return nil
  }

  private func sample(_ edge: Edge, at fraction: Double) -> BoundarySample {
    let point = edge.point(at: fraction)
    let appearance = CAM16.standard.appearance(of: point) ?? .achromatic
    let uv = appearance.uv
    let error = appearance.hue - hue
    let wrapped = ColorMath.hue(error + 180) - 180
    let distance: Double
    if let target = newtonTarget {
      distance = squaredLength(uv - target)
    } else {
      // Subtract the constant target norm squared and scale by chroma to retain
      // the ordering when the squared residual would lose precision or overflow.
      distance = squaredLength(uv) / chroma - 2 * (uv.x * direction.x + uv.y * direction.y)
    }
    return BoundarySample(
      point: point, chroma: appearance.chroma, hueError: wrapped, distance: distance)
  }

  private func boundarySolution(polygon: [SIMD3<Double>], achromatic: SIMD3<Double>?)
    -> SIMD3<Double>
  {
    let edges = polygon.indices.map {
      Edge(start: polygon[$0], end: polygon[($0 + 1) % polygon.count])
    }
    let divisions = 16
    let samples = edges.map { edge in
      (0...divisions).map { sample(edge, at: Double($0) / Double(divisions)) }
    }
    var crossings: [BoundarySample] = []
    for (edge, values) in zip(edges, samples) {
      for index in values.indices {
        if crossings.count == 12 { break }
        let current = values[index]
        if abs(current.hueError) < 1e-10 {
          crossings.append(current)
        } else if index < divisions {
          let next = values[index + 1]
          if abs(next.hueError) >= 1e-10,
            (current.hueError < 0) != (next.hueError < 0),
            abs(current.hueError - next.hueError) < 180
          {
            crossings.append(
              bisect(
                edge, from: Double(index) / Double(divisions),
                to: Double(index + 1) / Double(divisions), initial: current))
          }
        }
      }
    }

    var alongHue: [(chroma: Double, point: SIMD3<Double>)] = []
    var previousCrossing: BoundarySample?
    for crossing in crossings.sorted(by: { $0.chroma < $1.chroma }) {
      if let previousCrossing, crossing.chroma - previousCrossing.chroma <= 1e-7 { continue }
      alongHue.append((crossing.chroma, crossing.point))
      previousCrossing = crossing
    }
    if let achromatic { alongHue.insert((0, achromatic), at: 0) }

    if let first = alongHue.first {
      for (lower, upper) in zip(alongHue, alongHue.dropFirst()) {
        if lower.chroma < chroma && chroma < upper.chroma {
          let fraction = (chroma - lower.chroma) / (upper.chroma - lower.chroma)
          let seed = Edge(start: lower.point, end: upper.point).point(at: fraction)
          if let root = newton(from: seed, iterations: 16) { return root }
          break
        }
      }
      return alongHue.last(where: { $0.chroma <= chroma })?.point ?? first.point
    }

    var best: BoundarySample?
    for (edge, values) in zip(edges, samples) {
      var index = 0
      for candidate in values.indices.dropFirst() {
        if values[candidate].distance < values[index].distance { index = candidate }
      }
      let low = Double(max(0, index - 1)) / Double(divisions)
      let high = Double(min(divisions, index + 1)) / Double(divisions)
      let candidate = goldenMinimum(edge, from: low, to: high, best: values[index])
      if best.map({ candidate.distance < $0.distance }) ?? true { best = candidate }
    }
    // A luminance in the unit interval always intersects the cube.
    return best!.point
  }

  private func bisect(_ edge: Edge, from start: Double, to end: Double, initial: BoundarySample)
    -> BoundarySample
  {
    var low = start
    var high = end
    let negativeSide = initial.hueError < 0
    var midpoint = initial
    for _ in 0..<40 {
      let mid = (low + high) / 2
      midpoint = sample(edge, at: mid)
      if midpoint.hueError == 0 { return midpoint }
      if (midpoint.hueError < 0) == negativeSide {
        low = mid
      } else {
        high = mid
      }
    }
    return midpoint
  }

  private func goldenMinimum(_ edge: Edge, from start: Double, to end: Double, best: BoundarySample)
    -> BoundarySample
  {
    let ratio = (5.0.squareRoot() - 1) / 2
    var low = start
    var high = end
    var left = high - ratio * (high - low)
    var right = low + ratio * (high - low)
    var leftSample = sample(edge, at: left)
    var rightSample = sample(edge, at: right)
    var best = best
    for _ in 0..<32 {
      if leftSample.distance <= rightSample.distance {
        high = right
        right = left
        rightSample = leftSample
        left = high - ratio * (high - low)
        leftSample = sample(edge, at: left)
      } else {
        low = left
        left = right
        leftSample = rightSample
        right = low + ratio * (high - low)
        rightSample = sample(edge, at: right)
      }
    }
    if leftSample.distance < best.distance { best = leftSample }
    if rightSample.distance < best.distance { best = rightSample }
    return best
  }
}
