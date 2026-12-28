// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

/// Errors that can occur when validating an RGBA buffer.
public enum QuantizerError: Error, Sendable, Hashable {
  /// One or both image dimensions are nonpositive.
  case invalidDimensions(width: Int, height: Int)
  /// The given dimensions require a byte count greater than the largest representable integer.
  case byteCountOverflow(width: Int, height: Int)
  /// The byte count differs from the number required by the image dimensions.
  case invalidByteCount(expected: Int, actual: Int)
}

/// A tightly packed, row-major buffer of unpremultiplied RGBA8888 pixels.
public struct RGBABuffer: Sendable, Equatable {
  /// The positive image width in pixels.
  public let width: Int
  /// The positive image height in pixels.
  public let height: Int
  /// The red, green, blue, and alpha bytes for each pixel, in that order.
  public let bytes: [UInt8]

  /// Creates a buffer after validating positive dimensions and an exact byte count.
  /// Throws a typed error for invalid dimensions, arithmetic overflow, or a byte count mismatch.
  public init(width: Int, height: Int, bytes: [UInt8]) throws(QuantizerError) {
    guard width > 0 && height > 0 else { throw .invalidDimensions(width: width, height: height) }
    let (pixels, pixelOverflow) = width.multipliedReportingOverflow(by: height)
    let (expected, byteOverflow) = pixels.multipliedReportingOverflow(by: 4)
    guard !pixelOverflow && !byteOverflow else {
      throw .byteCountOverflow(width: width, height: height)
    }
    guard bytes.count == expected else {
      throw .invalidByteCount(expected: expected, actual: bytes.count)
    }
    self.width = width
    self.height = height
    self.bytes = bytes
  }
}

/// Immutable limits for palette extraction.
public struct QuantizerOptions: Sendable, Hashable {
  /// The maximum number of sampled pixels, in 1 through 16,384.
  public let maxSampledPixels: Int
  /// The maximum number of dominant colors, in 1 through 256.
  public let maxColors: Int
  /// The maximum number of refinement passes after initial assignment, in 0 through 10.
  public let maxIterations: Int
  /// The inclusive alpha threshold, in 1 through 255.
  public let minimumAlpha: UInt8

  /// Creates extraction options, clamping each limit to its supported range.
  public init(
    maxSampledPixels: Int = 16_384, maxColors: Int = 256,
    maxIterations: Int = 10, minimumAlpha: UInt8 = 128
  ) {
    self.maxSampledPixels = min(16_384, max(1, maxSampledPixels))
    self.maxColors = min(256, max(1, maxColors))
    self.maxIterations = min(10, max(0, maxIterations))
    self.minimumAlpha = max(1, minimumAlpha)
  }

  /// The default extraction limits and alpha threshold of 128.
  public static let `default` = QuantizerOptions()
}
