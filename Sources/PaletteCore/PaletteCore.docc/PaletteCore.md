# ``PaletteCore``

Convert colors, map them into display gamuts, generate tonal scales, and measure foreground contrast.

## Overview

Start with ``SRGBColor`` for hexadecimal or 8-bit RGB values. Conversions through ``XYZColor``
preserve extended-range channels by default. Use Local MINDE gamut mapping to prepare a color for
an sRGB or Display P3 display. An sRGB value can represent a Display P3 color with channels
outside the unit interval. Read its ``DisplayP3Color`` representation for display.

```swift
import PaletteCore

let seed = try SRGBColor(hex: "#6750A4")
let scale = seed.scale50to950()
let accent = scale[.s600]
let text = Contrast.bestReadableForeground(on: accent)
let lightnessContrast = Contrast.apca(text: text, background: accent)
```

All stops in a ``TonalScale`` are opaque. Use the OKLCH scale to specify the destination gamut or
the HCT scale to target fixed CIE L* tones. ``Contrast`` evaluates text over an opaque surface.
To evaluate a translucent surface over a known backdrop, composite the surface over the backdrop
before measuring contrast.

## Topics

### Color spaces

- ``SRGBColor``
- ``LinearSRGBColor``
- ``DisplayP3Color``
- ``XYZColor``
- ``OKLabColor``
- ``OKLCHColor``
- ``HCTColor``
- ``PaletteError``

### Gamut mapping and interpolation

- ``ColorGamut``
- ``InterpolationSpace``
- ``HueInterpolationMethod``

### Tonal scales

- ``TonalScale``
- ``TonalScaleSpace``
- ``TonalStep``

### Contrast

- ``Contrast``
- ``ContrastMetric``
