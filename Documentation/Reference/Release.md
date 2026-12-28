# Release reference

[VERSION](../../VERSION) declares `0.1.0` for the `PaletteCore` and
`PaletteQuantizer` library products.
[Release configuration](../../.github/release.json) selects the version declaration
and [changelog](../../CHANGELOG.md). The
[organization versioning policy](https://github.com/swift-library/.github/blob/master/VERSIONING.md)
defines release tags and compatibility rules.

## Compatibility

The compatibility surface covers the `PaletteCore` and `PaletteQuantizer`
library products, their public APIs, color-space conversion accuracy, gamut
mapping, tonal scale generation, contrast metrics, quantization budgets, and
semantic swatch extraction behavior.
[Package.swift](../../Package.swift) requires Swift 6.3 and declares macOS 15,
iOS 18, tvOS 18, watchOS 11, and visionOS 2 as deployment minimums alongside Linux.

The [validation matrix](../../.github/swift-package.json) specifies macOS
validation with Xcode 26.6 (build and tests), iOS simulator tests, tvOS, watchOS,
and visionOS build validation, and Linux build and test validation on
`swift:6.3.3-noble`.

## Validation entry points

Run `swift build -Xswiftc -warnings-as-errors`, `swift test`,
`swift build -c release -Xswiftc -warnings-as-errors`,
`swift format lint --strict`, `xcrun docc convert --warnings-as-errors`,
and `actionlint`. See [local validation](../../CONTRIBUTING.md#local-validation)
for the full commands.

- [CI](../../.github/workflows/ci.yml) runs shared package validation.
- [Release](../../.github/workflows/release.yml) runs full package validation on a release tag, then calls the shared publication workflow.
- [Source policy](../../.github/workflows/source-policy.yml) runs shared source-policy validation.
