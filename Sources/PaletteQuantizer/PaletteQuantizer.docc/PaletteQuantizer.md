# ``PaletteQuantizer``

Extract dominant colors and semantic swatches from unpremultiplied RGBA8888 pixels.

## Overview

Pass a row-major ``RGBABuffer`` to ``ImagePalette/extract(from:options:)``. The quantizer samples
a bounded grid and filters by alpha. When the accepted RGB colors fit within the requested
budget, the palette preserves those colors exactly. Larger sets use a Wu histogram and weighted
OKLab refinement.

```swift
import PaletteQuantizer

let pixels: [UInt8] = [59, 130, 246, 255, 0, 0, 0, 0]
let buffer = try RGBABuffer(width: 2, height: 1, bytes: pixels)
let palette = ImagePalette.extract(from: buffer)
let primary = palette.vibrant ?? palette.dominantColors.first
```

Dominant swatches are opaque canonical 8-bit sRGB colors with populations that sum to the
accepted sample count. Each has a black or white text color selected by APCA contrast. A swatch
can fill one semantic role. A role is absent when no eligible swatch remains.

## Topics

### Inputs

- ``RGBABuffer``
- ``QuantizerOptions``
- ``QuantizerError``

### Results

- ``ImagePalette``
- ``PaletteSwatch``
- ``SwatchRole``
