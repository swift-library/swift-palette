// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// The color space and gamut used to construct a tonal scale.
public enum TonalScaleSpace: Sendable, Hashable {
  /// Uses fixed OKLCH lightness levels and maps each stop to the selected gamut.
  case oklch(gamut: ColorGamut)
  /// Uses fixed CIE L* tones and solves each stop in the sRGB gamut.
  case hct
}

/// A tonal scale stop ordered from the lightest stop to the darkest.
public enum TonalStep: Int, Sendable, Hashable, Comparable, CaseIterable {
  /// The lightest stop.
  case s50 = 50
  /// Stop 100.
  case s100 = 100
  /// Stop 200.
  case s200 = 200
  /// Stop 300.
  case s300 = 300
  /// Stop 400.
  case s400 = 400
  /// Stop 500.
  case s500 = 500
  /// Stop 600.
  case s600 = 600
  /// Stop 700.
  case s700 = 700
  /// Stop 800.
  case s800 = 800
  /// Stop 900.
  case s900 = 900
  /// The darkest stop.
  case s950 = 950

  /// Compares the numeric stop values.
  public static func < (lhs: TonalStep, rhs: TonalStep) -> Bool { lhs.rawValue < rhs.rawValue }

  fileprivate var lightness: Double {
    switch self {
    case .s50: return 0.97
    case .s100: return 0.93
    case .s200: return 0.86
    case .s300: return 0.77
    case .s400: return 0.67
    case .s500: return 0.57
    case .s600: return 0.48
    case .s700: return 0.40
    case .s800: return 0.32
    case .s900: return 0.25
    case .s950: return 0.17
    }
  }

  fileprivate var tone: Double {
    switch self {
    case .s50: return 98
    case .s100: return 95
    case .s200: return 90
    case .s300: return 80
    case .s400: return 70
    case .s500: return 60
    case .s600: return 50
    case .s700: return 40
    case .s800: return 30
    case .s900: return 20
    case .s950: return 10
    }
  }
}

/// An opaque, eleven-stop tonal scale generated from a seed color.
public struct TonalScale: Sendable, Hashable {
  private let stops: [SRGBColor]

  /// The color space and gamut used to generate the stops.
  public let space: TonalScaleSpace
  /// The opaque stops in ascending step order, from lightest to darkest.
  public var colors: [SRGBColor] { stops }

  /// Returns the opaque color at the specified step.
  public subscript(_ step: TonalStep) -> SRGBColor {
    stops[TonalStep.allCases.firstIndex(of: step)!]
  }

  fileprivate init(space: TonalScaleSpace, colors: [SRGBColor]) {
    self.space = space
    self.stops = colors
  }
}

extension SRGBColor {
  /// Generates an opaque tonal scale from this color, disregarding the seed's opacity.
  /// Display P3 stops are represented as extended-range sRGB.
  public func scale50to950(in space: TonalScaleSpace = .oklch(gamut: .srgb)) -> TonalScale {
    let colors: [SRGBColor]
    switch space {
    case .oklch(let gamut):
      let seed = oklch
      colors = TonalStep.allCases.map { step in
        OKLCHColor(lightness: step.lightness, chroma: seed.chroma, hue: seed.hue)
          .mappedSRGB(to: gamut)
      }
    case .hct:
      let seed = hct
      colors = TonalStep.allCases.map { step in
        HCTColor(hue: seed.hue, chroma: seed.chroma, tone: step.tone).srgb
      }
    }
    return TonalScale(space: space, colors: colors)
  }
}
