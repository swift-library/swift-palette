// SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
// Copyright (c) 2026 Xudong Xu and the swift-library project authors

// The quantization budgets bound both factors in each comparison.
struct QuantizerFraction {
  let numerator: Int128
  let denominator: Int128

  static let zero = QuantizerFraction(numerator: 0, denominator: 1)

  static func > (lhs: QuantizerFraction, rhs: QuantizerFraction) -> Bool {
    lhs.numerator * rhs.denominator > rhs.numerator * lhs.denominator
  }
}
