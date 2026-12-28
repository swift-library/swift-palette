# Changelog

## Unreleased

- **Breaking**: Replace the legacy `ImageUtils` platform graphics APIs
  (`vImage`, Quartz2D, and UIKit/AppKit extensions) with two pure-Swift 6.3+
  library products (`PaletteCore` and `PaletteQuantizer`) requiring macOS 15+,
  iOS 18+, tvOS 18+, watchOS 11+, visionOS 2+, or Linux. Callers upgrading from
  `ImageUtils` should migrate color-extraction usage to `PaletteQuantizer`
  (`RGBABuffer` + `ImagePalette.extract(from:options:)`) and perceptual color
  utilities to `PaletteCore`.
- Add `PaletteCore` for sRGB, linear sRGB, Display-P3, CIE XYZ (D65), OKLab,
  OKLCH, and CAM16-HCT conversions, W3C CSS Color 4 Local MINDE gamut mapping,
  perceptual interpolation, 50–950 tonal scales (OKLCH default and HCT mode),
  and WCAG 2.1 plus APCA W3 0.0.98G-4g contrast evaluation with zero Foundation
  dependency.
- Add `PaletteQuantizer` for deterministic RGBA8888 palette extraction with
  bounded O(1) grid downsampling, Xiaolin Wu 3D moment histogram quantization,
  OKLab WSMeans refinement, and six semantic swatches.
- Resolve exact Wu quantizer ties and semantic swatch thresholds and ties
  using integer arithmetic.
- Preserve finite extreme channels and subnormal opacity in interpolation and
  source-over compositing, saturate overflowing OKLab distances, and reject
  invalid CAM16 trial points during HCT conversion.
