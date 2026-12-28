# Architecture

## Scope and boundaries

`swift-palette` provides two pure-Swift, zero-dependency libraries under Swift 6
strict concurrency (`swiftLanguageModes: [.v6]`):

- **`PaletteCore`** (`Sources/PaletteCore`): Perceptual color spaces (sRGB,
  linear sRGB, Display-P3, CIE XYZ D65, OKLab, OKLCH, CAM16-HCT), W3C CSS Color
  4 Local MINDE binary-search chroma gamut mapping, perceptually uniform color
  interpolation, 50–950 tonal scale generation (OKLCH default and HCT
  constant-contrast mode), and WCAG 2.1 plus APCA W3 0.0.98G-4g contrast
  evaluation with readable foreground selection.
- **`PaletteQuantizer`** (`Sources/PaletteQuantizer`): Deterministic image
  palette extraction from raw unpremultiplied RGBA8888 pixel buffers
  (`RGBABuffer`) via overflow-safe O(1) grid downsampling, Xiaolin Wu 3D moment
  histogram quantization, OKLab weighted squared-error k-means (WSMeans)
  refinement, and six semantic swatches (`vibrant`, `darkVibrant`,
  `lightVibrant`, `muted`, `darkMuted`, `lightMuted`).

### Dependency boundaries

- `PaletteCore` has zero external package dependencies and zero imports of
  `Foundation`, `CoreGraphics`, `UIKit`, `AppKit`, or `Accelerate`. Elementary
  floating-point math (`pow`, `cbrt`, `sin`, `cos`, `atan2`, `hypot`, `exp`) is
  isolated inside a single internal shim importing only the platform C math
  module (`Darwin`, `Glibc`, `Musl`, or `ucrt`).
- `PaletteQuantizer` depends solely on `PaletteCore`, with zero Foundation or
  platform graphics dependencies.

### Non-Goals

- Platform image decoding/encoding (PNG, JPEG, HEIF, WebP), `CGImage`/`UIImage`/
  `NSImage` bridging, `vImage` blur/convolution filters, or Quartz2D drawing.
- ICC profile parsing, CMYK/spot inks, or custom viewing-condition calibration
  beyond the standard D65 / sRGB CAM16 viewing environment.
- Runtime UI theming engines, SwiftUI `Color` extensions, or dynamic system
  appearance observation.

---

## Module 1: `PaletteCore`

### Public API contract

All public types are immutable value types conforming to `Sendable` and
`Hashable` (except the stateless `Contrast` namespace enum).

```swift
public enum PaletteError: Error, Sendable, Hashable {
  case invalidHexFormat(String)
}

public enum ColorGamut: Sendable, Hashable, CaseIterable {
  case srgb
  case displayP3
}

public enum HueInterpolationMethod: Sendable, Hashable, CaseIterable {
  case shorter
  case longer
  case increasing
  case decreasing
}

public enum InterpolationSpace: Sendable, Hashable, CaseIterable {
  case oklab
  case oklch
}

public enum TonalScaleSpace: Sendable, Hashable {
  case oklch(gamut: ColorGamut)
  case hct
}

public enum TonalStep: Int, Sendable, Hashable, Comparable, CaseIterable {
  case s50 = 50
  case s100 = 100
  case s200 = 200
  case s300 = 300
  case s400 = 400
  case s500 = 500
  case s600 = 600
  case s700 = 700
  case s800 = 800
  case s900 = 900
  case s950 = 950
}

public enum ContrastMetric: Sendable, Hashable, CaseIterable {
  case wcag
  case apca
}

public struct SRGBColor: Sendable, Hashable {
  public let red: Double
  public let green: Double
  public let blue: Double
  public let alpha: Double

  public static let black: SRGBColor
  public static let white: SRGBColor
  public static let clear: SRGBColor

  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0)
  public init(red8: UInt8, green8: UInt8, blue8: UInt8, alpha8: UInt8 = 255)
  public init(argb32: UInt32)
  public init(hex: String) throws(PaletteError)

  public var red8: UInt8 { get }
  public var green8: UInt8 { get }
  public var blue8: UInt8 { get }
  public var alpha8: UInt8 { get }
  public var argb32: UInt32 { get }
  public func hexString(includeAlpha: Bool = false) -> String

  public var isInGamut: Bool { get }
  public func isInGamut(tolerance: Double) -> Bool
  public var clamped: SRGBColor { get }
  public func composited(over background: SRGBColor) -> SRGBColor

  public var linearSRGB: LinearSRGBColor { get }
  public var displayP3: DisplayP3Color { get }
  public var xyz: XYZColor { get }
  public var oklab: OKLabColor { get }
  public var oklch: OKLCHColor { get }
  public var hct: HCTColor { get }

  public func gamutMapped(to gamut: ColorGamut = .srgb) -> SRGBColor
  public func interpolated(
    to other: SRGBColor,
    t: Double,
    in space: InterpolationSpace = .oklab,
    hueMethod: HueInterpolationMethod = .shorter,
    gamutMapping: ColorGamut? = .srgb
  ) -> SRGBColor
  public func scale50to950(
    in space: TonalScaleSpace = .oklch(gamut: .srgb)
  ) -> TonalScale
}

public struct LinearSRGBColor: Sendable, Hashable {
  public let red: Double
  public let green: Double
  public let blue: Double
  public let alpha: Double

  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0)

  public var srgb: SRGBColor { get }
  public var xyz: XYZColor { get }
  public var oklab: OKLabColor { get }
  public var oklch: OKLCHColor { get }
}

public struct DisplayP3Color: Sendable, Hashable {
  public let red: Double
  public let green: Double
  public let blue: Double
  public let alpha: Double

  public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0)

  public var isInGamut: Bool { get }
  public func isInGamut(tolerance: Double) -> Bool
  public var clamped: DisplayP3Color { get }

  public var srgb: SRGBColor { get }
  public var xyz: XYZColor { get }
  public var oklab: OKLabColor { get }
  public var oklch: OKLCHColor { get }
}

public struct XYZColor: Sendable, Hashable {
  public let x: Double
  public let y: Double
  public let z: Double
  public let alpha: Double

  public init(x: Double, y: Double, z: Double, alpha: Double = 1.0)

  public var linearSRGB: LinearSRGBColor { get }
  public var srgb: SRGBColor { get }
  public var displayP3: DisplayP3Color { get }
  public var oklab: OKLabColor { get }
  public var oklch: OKLCHColor { get }
}

public struct OKLabColor: Sendable, Hashable {
  public let lightness: Double
  public let a: Double
  public let b: Double
  public let alpha: Double

  public init(lightness: Double, a: Double, b: Double, alpha: Double = 1.0)

  public var xyz: XYZColor { get }
  public var linearSRGB: LinearSRGBColor { get }
  public var srgb: SRGBColor { get }
  public var displayP3: DisplayP3Color { get }
  public var oklch: OKLCHColor { get }

  public func deltaE(to other: OKLabColor) -> Double
  public func interpolated(to other: OKLabColor, t: Double) -> OKLabColor
}

public struct OKLCHColor: Sendable, Hashable {
  public let lightness: Double
  public let chroma: Double
  public let hue: Double
  public let alpha: Double

  public init(lightness: Double, chroma: Double, hue: Double, alpha: Double = 1.0)

  public var oklab: OKLabColor { get }
  public var xyz: XYZColor { get }
  public var srgb: SRGBColor { get }
  public var displayP3: DisplayP3Color { get }

  public func gamutMapped(to gamut: ColorGamut) -> OKLCHColor
  public func interpolated(
    to other: OKLCHColor,
    t: Double,
    hueMethod: HueInterpolationMethod = .shorter
  ) -> OKLCHColor
}

public struct HCTColor: Sendable, Hashable {
  public let hue: Double
  public let chroma: Double
  public let tone: Double
  public let alpha: Double

  public init(hue: Double, chroma: Double, tone: Double, alpha: Double = 1.0)

  public var srgb: SRGBColor { get }
}

public struct TonalScale: Sendable, Hashable {
  public let space: TonalScaleSpace
  public var colors: [SRGBColor] { get }

  public subscript(_ step: TonalStep) -> SRGBColor { get }
}

public enum Contrast {
  public static func relativeLuminance(of color: SRGBColor) -> Double
  public static func wcagRatio(foreground: SRGBColor, background: SRGBColor) -> Double
  public static func apca(text: SRGBColor, background: SRGBColor) -> Double
  public static func bestReadableForeground(
    on background: SRGBColor,
    dark: SRGBColor = .black,
    light: SRGBColor = .white,
    metric: ContrastMetric = .apca
  ) -> SRGBColor
  public static func bestReadableForeground(
    on background: SRGBColor,
    candidates: [SRGBColor],
    metric: ContrastMetric = .apca
  ) -> SRGBColor?
}
```

### Normalization, domain & error-budget invariants

Every color initializer enforces finite, canonical values at construction:

- Non-finite inputs (`NaN`, `+inf`, `-inf`) for channel coordinates are sanitized
  to `0.0`. `alpha` is sanitized (`NaN` -> `0.0`) and clamped to `[0.0, 1.0]`.
- Negative zeros (`-0.0`) are normalized to `+0.0` so `Hashable` and `Equatable`
  never diverge on signed zeros.
- `SRGBColor`, `LinearSRGBColor`, `DisplayP3Color`, and `XYZColor` preserve
  finite extended-range channel values outside `[0, 1]` so wide-gamut conversions
  do not clip prematurely. Any intermediate overflow during nonlinear transfer
  or matrix operations is caught via `isFinite` sanitization at construction,
  guaranteeing zero `NaN` or `±Inf` outputs for all finite inputs.
- **Non-finite distance saturation**: `OKLabColor.deltaE(to:)` uses overflow-safe
  coordinate differences and Euclidean norm scaling, saturating at
  `Double.greatestFiniteMagnitude` when the mathematical distance exceeds
  `Double.greatestFiniteMagnitude` (never returning `inf` or `NaN`).
- **Numerically stable weighted blending**: `OKLabColor.interpolated`,
  `OKLCHColor.interpolated`, and `SRGBColor.composited(over:)` preserve exact
  equal-endpoint identities (including at `±Double.greatestFiniteMagnitude`),
  avoid intermediate overflow for opposite-sign extremes, and preserve
  representable subnormal opacities.
- **Gamut membership tolerance**: `isInGamut` uses a default tolerance of `1e-6`
  (`-1e-6 <= c <= 1.0 + 1e-6` for all three channels) so canonical endpoints such
  as `OKLab(1, 0, 0) -> sRGB` (`~1.000000115`) pass gamut membership cleanly.
  Callers requiring strict `[0, 1]` bounds may call `isInGamut(tolerance: 0.0)`.
- **OKLCH powerless-hue threshold (W3C CSS Color 4 CRD 2026-12-17)**:
  `OKLCHColor` clamps `chroma = max(0.0, finiteChroma)` and normalizes `hue`
  into `[0.0, 360.0)` via Euclidean modulo (`((h % 360) + 360) % 360`, mapping
  `360.0 -> 0.0`). Whenever `chroma <= 0.000004` (`4e-6`), BOTH `chroma` and
  `hue` are canonicalized to `0.0` so achromatic colors are uniquely
  represented.
- **HCT canonicalization**: `HCTColor` normalizes `hue` into `[0.0, 360.0)`,
  clamps `chroma = max(0.0, finiteChroma)`, clamps `tone` to `[0.0, 100.0]`, and
  sets `hue = 0.0` only when `chroma == 0.0` or `tone == 0.0`.
- **Hex parsing (`SRGBColor(hex:)`)**: accepts optional leading `#` followed by
  3 (`RGB`), 4 (`RGBA`), 6 (`RRGGBB`), or 8 (`RRGGBBAA`) ASCII hexadecimal
  digits (case-insensitive). Leading/trailing whitespace or invalid length or
  characters throw `PaletteError.invalidHexFormat`.
- **8-bit quantization**: `red8`/`green8`/`blue8`/`alpha8` clamp to `[0, 1]`,
  multiply by `255.0`, and round half-away-from-zero
  (`UInt8((clamped * 255.0).rounded())`).

#### Explicit numerical error budgets (on bounded input domain)

Accuracy guarantees separate linear matrix residuals from nonlinear round-trip
paths over explicit input domains:

| Path | Input domain | Error budget | Notes |
| --- | --- | --- | --- |
| Linear matrices (`LinearSRGB ↔ XYZ ↔ DisplayP3`) | `[-10, 10]^3` | `< 1e-12` | Double-precision matrix inverses (`M * M^-1 = I` to `< 1e-15`) |
| IEC 61966-2-1 transfer (`sRGB ↔ LinearSRGB`, `DisplayP3 ↔ LinearP3`) | `[-10, 10]^3` | `< 1e-7` | Spec piecewise breakpoint mismatch at `0.04045` is `~2.96e-8` |
| `XYZ ↔ OKLab` (nonlinear cube-root) | `SRGB`/`DisplayP3` image in `XYZ` | `< 1e-11` (`< 2e-6` near cone zero crossings) | Signed `cbrt` derivative singularity occurs when `l, m, s ≈ 0` |
| Full `sRGB ↔ OKLab` and `DisplayP3 ↔ OKLab` | `[0, 1]^3` | `< 1e-5` Cartesian `(L, a, b)` | Composition of transfer + linear + cube-root |
| Full `sRGB ↔ OKLCH` | `[0, 1]^3` | `< 1e-5` Cartesian OKLab `(L, a, b)` and `L, C`; `< 0.05°` hue for well-conditioned chromatic colors (`C >= 0.01`) | Powerless colors (`C <= 0.000004`) canonicalize `C = 0, H = 0`; for `0.000004 < C < 0.01`, Cartesian error remains `< 1e-5` while angular error follows `atan2` conditioning `O(eps_ab / C)` |
| Full `sRGB ↔ HCT` | `SRGBColor` in `[0, 1]^3`; `HCTColor` with `H ∈ [0, 360), C >= 0, T ∈ [0, 100]` | `< 1e-5` per sRGB channel; linear-plane tone residual `< 1e-9`; encoded-sRGB round-trip tone error `< 3e-6` | Encoded-sRGB tone error reflects the `~2.96e-8` transfer breakpoint near `T ≈ 2.83` (max `~2.11e-6`) |
| Local MINDE gamut mapping | `L ∈ [0, 1], C ∈ [0, 1], H ∈ [0, 360)` | `JND = 0.02` decision threshold; exact endpoints at `L <= 0` / `L >= 1` | Pinned to W3C CSS Color 4 CRD (17 Dec 2026, §14.2.2) Local MINDE; interval termination may yield final `ΔEOK` marginally above `0.02` |

### Mathematical specifications

#### 1. Extended sRGB / Display-P3 transfer function (IEC 61966-2-1 / CSS Color 4)

Both sRGB and Display-P3 share the IEC 61966-2-1 transfer curve extended
odd-symmetrically to negative values:

- **To linear**:
  - `|c| <= 0.04045`: `c / 12.92`
  - `|c| > 0.04045`: `sign(c) * ((|c| + 0.055) / 1.055) ^ 2.4`
- **From linear**:
  - `|c| <= 0.0031308`: `12.92 * c`
  - `|c| > 0.0031308`: `sign(c) * (1.055 * |c|^(1/2.4) - 0.055)`

#### 2. CIE XYZ (D65) conversion matrices (W3C CSS Color 4 exact chromaticities)

Derived in double precision from D65 `(x = 0.3127, y = 0.3290)` (`W_D65 =
[0.9504559270516716, 1.0, 1.0890577507598784]`):

- **Linear sRGB → XYZ (D65)**:
  - `[ 0.4123907992659593,  0.3575843393838780,  0.1804807884018343 ]`
  - `[ 0.21263900587151024, 0.7151686787677560,  0.07219231536073371 ]`
  - `[ 0.01933081871559182, 0.11919477979462598, 0.9505321522496607 ]`
- **XYZ (D65) → Linear sRGB** (exact matrix inverse):
  - `[  3.2409699419045226,  -1.5373831775700940, -0.49861076029300344 ]`
  - `[ -0.9692436362808796,   1.8759675015077204,  0.04155505740717560 ]`
  - `[  0.05563007969699363, -0.2039769588889765,  1.0569715142428784  ]`
- **Linear Display-P3 → XYZ (D65)**:
  - `[ 0.4865709486482160,  0.2656676931690930,  0.1982172852343625 ]`
  - `[ 0.2289745640697487,  0.6917385218365062,  0.0792869140937450 ]`
  - `[ 0.0,                 0.045113381858902624, 1.0439443689009760 ]`
- **XYZ (D65) → Linear Display-P3** (exact matrix inverse):
  - `[  2.4934969119414263, -0.9313836179191242, -0.4027107844507170 ]`
  - `[ -0.8294889695615749,  1.7626640603183465,  0.023624685841943577 ]`
  - `[  0.03584583024378446, -0.0761723892680418,  0.9568845240076871 ]`

#### 3. OKLab and OKLCH (W3C CSS Color 4 + Ottosson alignment)

- **XYZ (D65) → LMS**:
  `M_XYZ_to_LMS = M_Ottosson_sRGB_to_LMS * M_XYZ_to_LinearSRGB`:
  - `[ 0.8190224432164319,  0.3619062562801221, -0.12887378261216414 ]`
  - `[ 0.03298366719802707, 0.9292868468965546,  0.03614466816999841 ]`
  - `[ 0.048177199566046255, 0.26423952494422764, 0.6335478258136936 ]`
- **Signed cube root**: `l' = cbrt(l)`, `m' = cbrt(m)`, `s' = cbrt(s)` (uses C
  `cbrt`, preserving sign for negative out-of-gamut cone values without `NaN`).
- **LMS' → OKLab**:
  - `[ 0.2104542553,  0.7936177850, -0.0040720468 ]`
  - `[ 1.9779984951, -2.4285922050,  0.4505937099 ]`
  - `[ 0.0259040371,  0.7827717662, -0.8086757660 ]`
- **Inverse OKLab → LMS' → LMS → XYZ (D65)**: uses exact matrix inverses of the
  above (`l = l'^3`, etc.).
- **OKLab ↔ OKLCH**:
  - `C = hypot(a, b)`.
  - If `C <= 0.000004` (`4e-6`), both `C = 0.0` and `H = 0.0` (powerless color
    canonicalized per W3C CSS Color 4 CRD 2026-12-17).
  - Otherwise `H = atan2(b, a) * (180 / pi)` normalized to `[0, 360)`.
  - Inverse: `a = C * cos(H * pi / 180)`, `b = C * sin(H * pi / 180)`.

#### 4. CAM16-HCT (Clean-room mathematical CAM16 & exact constant-luminance solver)

- **Viewing conditions (standard sRGB / D65)**:
  - White point `W = [95.047, 100.0, 108.883]` (XYZ scaled to `Y_w = 100`).
  - `adaptingLuminance = (200.0 / pi) * yFromLstar(50.0) / 100.0`.
  - `backgroundLstar = 50.0`, `surround = 2.0` (`c = 0.69`, `nc = 1.0`, `f = 1.0`),
    `discountingIlluminant = false` (`D ≈ 0.8450896328492113`).
- **CIE 1976 `L*` (`tone`)**:
  - `Y` computed from clamped linear sRGB using the standard D65
    `[95.047, 100.0, 108.883]` sRGB-to-XYZ matrix:
    `[[41.233895, 35.762064, 18.051042], [21.26, 71.52, 7.22], [1.932141, 11.916382, 95.034478]]`.
  - `lstarFromY(y)`: `e = 216/24389`, `kappa = 24389/27`, `yn = y / 100`;
    if `yn <= e` return `yn * kappa`, else `116 * cbrt(yn) - 16`.
  - `yFromLstar(t)`: if `t <= 8.0` return `(t / kappa) * 100`, else
    `((t + 16) / 116)^3 * 100`.
- **Forward `SRGBColor → HCTColor` (Exact mathematical CAM16)**:
  - Clamps sRGB to `[0, 1]`, converts to linear sRGB and XYZ `[0, 100]`, runs
    standard CAM16 CAT16 matrix, chromatic adaptation (`rgbD`), hyperbolic
    response compression, opponent dimensions `(a, b)`, hue `h`, eccentricity
    `e_t`, achromatic response `A`, lightness `J`, and chroma `C`.
  - Because `D ≈ 0.8451 < 1.0` (partial chromatic adaptation), D65 white
    `(1, 1, 1)` mathematically has `h ≈ 209.492°, C ≈ 2.8690, T = 100.0`, and
    equal-RGB grays have small nonzero CAM16 chroma. Forward conversion preserves
    this exact CAM16 mathematics without artificial neutral-gray distortion.
  - Pure black `(0, 0, 0)` has `X = Y = Z = 0`, yielding `a = 0, b = 0, J = 0,
    C = 0, h = 0, T = 0` with zero `NaN` (guarding `J <= 0` and `hypot(a, b) == 0`).
- **Inverse `HCTColor → SRGBColor` (Exact interior root + bounded constrained boundary approximation)**:
  - **Primary constraint**: `tone` (`Y = yFromLstar(tone) / 100.0`) is ALWAYS
    preserved on the linear plane to `< 1e-9` (encoded-sRGB round-trip `< 3e-6`).
  - **Exact endpoints only** (no premature black/white cutoff):
    - `tone <= 0.0` -> `SRGBColor(red: 0, green: 0, blue: 0, alpha: alpha)`.
    - `tone >= 100.0` -> `SRGBColor(red: 1, green: 1, blue: 1, alpha: alpha)`.
  - For any `0.0 < tone < 100.0`:
    1. Construct the exact 2D convex polygon `P(Y) = { (R, G, B) ∈ [0, 1]^3 :
       0.2126*R + 0.7152*G + 0.0722*B = Y }` by intersecting the luminance plane
       with the 12 edges of `[0, 1]^3` (3 to 6 distinct vertices ordered CCW in
       the `(R, G)` plane around their centroid).
    2. Compute the closed-form CAM16 achromatic point on the plane:
       `d_achrom = inv(diag(rgbD) * M_CAT16 * M_sRGB_to_XYZ100) * [1, 1, 1]`
       normalized to unit luminance (`[1.031526..., 0.992154..., 0.984890...]`),
       giving `P_achrom(Y) = Y * d_achrom` (exact `C = 0`). If `C* <= 0` and
       `P_achrom(Y) ∈ P(Y)`, return `P_achrom(Y)` directly.
    3. Define the smooth Cartesian CAM16 chroma-hue map
       `U(p) = (C(p) * cos(h(p)), C(p) * sin(h(p)))` and target
       `U* = (C* * cos(h*), C* * sin(h*))`.
    4. **Primary interior Newton solve** (solves all feasible interior colors
       directly without relying on boundary crossing detection):
       - Initialize at `p_0 = P_achrom(Y)` if `P_achrom(Y) ∈ P(Y)`, else the
         centroid of `P(Y)`.
       - Run bounded damped 2D Newton-Raphson solving `U(R, G) = U*` on the
         exact constant-`Y` plane using a **forward-difference** Jacobian
         (`1` base + `2` perturbed = `3` CAM16 evals/iter, adaptive step
         `eps = max(1e-12, min(1e-7, 1e-4 * min(Y, 1 - Y)))`), max `24`
         iterations, max `8` backtracking halvings per iteration (`<= 24 × 11 =
         264` CAM16 evals).
       - Accept `p_root` **if and only if** `||U(p_root) - U*||^2 < 1e-12` AND
         `p_root ∈ [-1e-12, 1 + 1e-12]^3`; clamp to `[0, 1]^3` and return.
    5. **Bounded boundary approximation** (for out-of-gamut, infeasible, or
       non-converged targets — explicitly a deterministic bounded approximation,
       not claiming exhaustive detection of sub-grid double crossings or
       tangencies):
       - Subdivide each of the `m` (`3 <= m <= 6`) edges of `P(Y)` into `16`
         uniform segments (`17` points/edge, `<= 102` evals), recording signed
         circular hue error `deltaH(t) = wrap180(h(t) - h*)` and Cartesian
         squared residual `d2(t) = ||U(t) - U*||^2`.
       - Collect detected hue crossings on sign-changing sub-segments with
         `|deltaH_i - deltaH_{i+1}| < 180°` and exact sample hits
         `|deltaH_i| < 1e-10`, **capped at the first `12` detected crossing
         sub-segments** in deterministic edge/parameter order; bisect each
         capped sub-segment for `40` iterations (`<= 12 × 40 = 480` evals).
       - Deduplicate detected crossings (`ΔC <= 1e-7`), sort by ascending `C`,
         and prepend `(0.0, P_achrom(Y))` when `P_achrom(Y) ∈ P(Y)` to form
         `ptsAlong`.
       - If `ptsAlong` is non-empty:
         - Check at most the **first** adjacent pair `(c_i, p_i), (c_{i+1}, p_{i+1})`
           with `c_i < C* < c_{i+1}` (strict interior) via one bounded retry of
           damped 2D Newton (`16` iterations, max `8` halvings = `<= 176` evals)
           seeded at `lerp(p_i, p_{i+1}, (C* - c_i) / (c_{i+1} - c_i))`; if it
           converges inside `[-1e-12, 1 + 1e-12]^3` with `||U - U*||^2 < 1e-12`,
           clamp and return it (recovering disconnected feasible islands such as
           `T = 98.8, h = 113°, C = 21`).
         - Otherwise, return the detected point in `ptsAlong` with the highest
           chroma `<= C*` (or `ptsAlong[0]` if `C*` is below all detected
           points), preserving `tone` and target `hue`.
       - If `ptsAlong` is empty (infeasible hue at `T > ~98.806` or undetected
         sub-grid tangency): preserve `tone` strictly and minimize
         `||U(p) - U*||^2` over `∂P(Y)` by bracketing the minimum sample
         `[i-1, i+1]` on each edge and running `32` iterations of golden-section
         search per edge (`<= 6 × 34 = 204` evals), returning the global minimum
         (ties broken by edge index).
    6. **Proven worst-case evaluation budget**:
       - Crossing branch: `264 (primary Newton) + 102 (edge scan) + 480 (capped
         12 × 40 bisections) + 176 (single retry Newton) = 1,022` CAM16 evals.
       - No-crossing fallback branch: `264 + 102 + 204 = 570` CAM16 evals.
       - Overall hard upper bound: **`<= 1,022` CAM16 evaluations** per call.
    7. Clamp linear `(R, G, B)` to `[0, 1]^3` and encode to sRGB with preserved
       `alpha`.

#### 5. CSS Color 4 Local MINDE binary-search gamut mapping

Pinned to **W3C CSS Color Module Level 4 Candidate Recommendation Draft (17
December 2026, §14.2.2, Local MINDE binary search in OKLCH)** with `JND = 0.02`
and `epsilon = 0.0001`:

1. If `L >= 1.0`: return `OKLCHColor(lightness: 1.0, chroma: 0.0, hue: 0.0, alpha: alpha)`.
2. If `L <= 0.0`: return `OKLCHColor(lightness: 0.0, chroma: 0.0, hue: 0.0, alpha: alpha)`.
3. Convert `origin` to target gamut RGB (`SRGBColor` for `.srgb`, `DisplayP3Color`
   for `.displayP3`). If already in gamut (`isInGamut(tolerance: 1e-6)`):
   return `origin` (with destination endpoints clamped to `[0, 1]` when
   converting to `SRGBColor`/`DisplayP3Color`).
4. Compute `clipped0 = clip(origin, to: gamut)`. If
   `deltaEOK(clipped0.oklab, origin.oklab) < JND`: return `clipped0.oklch`
   (preserving `alpha`).
5. Initialize `low = 0.0`, `high = origin.chroma`, `lowInGamut = true`,
   `current = origin`.
6. Loop up to 64 iterations while `(high - low) > epsilon`:
   - `mid = (low + high) / 2.0`
   - `current = OKLCHColor(lightness: origin.lightness, chroma: mid, hue: origin.hue, alpha: origin.alpha)`
   - If `lowInGamut && inGamut(current, gamut, tolerance: 0.0)`:
     - `low = mid`
     - continue
   - `clipped = clip(current, to: gamut)`
   - `e = deltaEOK(clipped.oklab, current.oklab)`
   - If `e < JND`:
     - If `JND - e < epsilon`: return `clipped.oklch` (preserving `alpha`)
     - Else: `lowInGamut = false`; `low = mid`
   - Else:
     - `high = mid`
7. On loop termination, return `clip(current, to: gamut).oklch` (preserving
   `alpha`).

#### 6. Perceptually uniform interpolation

- Parameter `t` is sanitized (`NaN -> 0.0`) and clamped to `[0.0, 1.0]`.
  `t == 0.0` returns `self`; `t == 1.0` returns `other` (with optional
  `gamutMapping` applied in `SRGBColor.interpolated` when requested).
- Alpha interpolates linearly: `a_out = a0 * (1 - t) + a1 * t`.
- In `.oklab`: channels are alpha-premultiplied (`(L, a, b) * alpha`) before
  linear interpolation and unpremultiplied when `a_out > 0`; when `a_out == 0`,
  `(L, a, b)` interpolate straight without division by zero.
- In `.oklch`: `L` and `C` use alpha-premultiplied interpolation (straight when
  `a_out == 0`). Hue interpolation follows W3C CSS Color 4 CRD (2026-12-17)
  §13.6 (`.shorter`, `.longer`, `.increasing`, `.decreasing`) using
  inclusive powerless-hue threshold `C <= 0.000004`:
  - If one endpoint is powerless and the other is chromatic, carry forward the
    chromatic endpoint's hue.
  - If both endpoints are powerless, output hue is `0.0`.
  - Exact 180° ties in `.shorter` / `.longer` follow the exact CSS Color 4
    inequalities (`h2 - h1 > 180` / `h2 - h1 < -180` for `.shorter`;
    `0 < h2 - h1 < 180` / `-180 < h2 - h1 <= 0` for `.longer`, so equal hues
    under `.longer` sweep `+360°`).

#### 7. 50–950 Tonal Scale (`scale50to950`)

- Seed alpha is normalized to `1.0` so every stop in `TonalScale` is opaque and
  contrast invariants hold unconditionally.
- **`.oklch(gamut:)` (default `.oklch(gamut: .srgb)`)**:
  - Exact pre-mapping OKLab lightness targets:
    `50: 0.97, 100: 0.93, 200: 0.86, 300: 0.77, 400: 0.67, 500: 0.57, 600: 0.48, 700: 0.40, 800: 0.32, 900: 0.25, 950: 0.17`.
  - Exact chroma function: preserve `seedOKLCH.chroma` (which is `0.0` for
    achromatic seeds) and `seedOKLCH.hue` at each target lightness `L_target`,
    then apply W3C Local MINDE `gamutMapped(to: gamut)`.
  - Storage: for `.srgb`, each stop is converted to `SRGBColor` clamped to
    `[0, 1]^3`; for `.displayP3`, each stop is stored as lossless extended-range
    `SRGBColor` whose `stop.displayP3.isInGamut` holds within the documented
    `1e-6` gamut tolerance (callers requiring strict `[0, 1]^3` P3 channels read
    `scale[step].displayP3.clamped`).
- **`.hct` (Material 3 constant-contrast mode)**:
  - Exact CIE `L*` tone targets:
    `50: 98, 100: 95, 200: 90, 300: 80, 400: 70, 500: 60, 600: 50, 700: 40, 800: 30, 900: 20, 950: 10`.
  - Computes `seedHCT = opaqueSeed.hct`, then solves each target tone via
    `HCTColor(hue: seedHCT.hue, chroma: seedHCT.chroma, tone: targetTone, alpha: 1.0).srgb`.
  - Guarantees opaque in-gamut `[0, 1]^3` sRGB output and hue-independent WCAG
    contrast bounds across all stop pairs: `|ΔT| >= 40 -> >= 3.0:1`,
    `|ΔT| >= 50 -> >= 4.5:1`, `|ΔT| >= 60 -> >= 7.0:1`.

#### 8. Alpha compositing, WCAG 2.1 and APCA W3 0.0.98G-4g contrast

- **Complete Porter–Duff Source-Over (`SRGBColor.composited(over:)`)**:
  - Follows W3C Compositing and Blending Level 1 for unpremultiplied colors:
    - `alphaOut = a_s + a_b * (1.0 - a_s)`
    - If `alphaOut <= 0.0`: return `SRGBColor.clear`.
    - Otherwise, for each channel `C ∈ {R, G, B}`:
      `C_out = (C_s * a_s + C_b * a_b * (1.0 - a_s)) / alphaOut`.
- **Opaque-backdrop policy for contrast evaluation**:
  - `Contrast.relativeLuminance(of color: SRGBColor) -> Double` clamps RGB to
    `[0, 1]`, ignores `alpha`, and computes WCAG 2.1 luminance
    `Y = 0.2126 * lin(R) + 0.7152 * lin(G) + 0.0722 * lin(B)` using the
    `0.04045` transfer threshold.
  - `wcagRatio(foreground:background:)`, `apca(text:background:)`, and
    `bestReadableForeground(...)` first clamp `foreground` and `background` RGB
    channels to `[0, 1]`, treat `background` as an opaque surface
    (`alpha = 1.0`), and composite the clamped `foreground` over that opaque
    background via `composited(over:)` before computing luminance. (Callers
    with translucent backgrounds over a known backdrop should composite
    `background.composited(over: backdrop)` prior to contrast evaluation.)
- **WCAG 2.1 ratio**: `(max(Y1, Y2) + 0.05) / (min(Y1, Y2) + 0.05)` in `[1.0, 21.0]`.
- **APCA W3 0.0.98G-4g formula** (clean-room implementation of published W3
  `0.0.98G-4g` equations):
  - `Y(c) = 0.2126729 * R^2.4 + 0.7151522 * G^2.4 + 0.0721750 * B^2.4`.
  - Soft black clamp: `blkThrs = 0.022`, `blkClmp = 1.414`;
    `Y = (Y > blkThrs) ? Y : Y + (blkThrs - Y)^blkClmp`.
  - `deltaYmin = 0.0005`: if `|Ybg - Ytxt| < deltaYmin`, return `0.0`.
  - Normal polarity (`Ybg > Ytxt`, dark text on light background):
    `SAPC = (Ybg^0.56 - Ytxt^0.57) * 1.14`;
    `out = (SAPC < 0.1) ? 0.0 : SAPC - 0.027`.
  - Reverse polarity (`Ybg < Ytxt`, light text on dark background):
    `SAPC = (Ybg^0.65 - Ytxt^0.62) * 1.14`;
    `out = (SAPC > -0.1) ? 0.0 : SAPC + 0.027`.
  - Returns `out * 100.0` (signed $L^c$: positive for dark-on-light, negative for
    light-on-dark).
- **`bestReadableForeground`**:
  - Evaluates each candidate with `wcagRatio(foreground:background:)` (`.wcag`)
    or `abs(apca(text:background:))` (`.apca`); highest score wins, with earlier
    candidates winning ties deterministically.

---

## Module 2: `PaletteQuantizer`

### Public API contract

```swift
public enum QuantizerError: Error, Sendable, Hashable {
  case invalidDimensions(width: Int, height: Int)
  case byteCountOverflow(width: Int, height: Int)
  case invalidByteCount(expected: Int, actual: Int)
}

public struct RGBABuffer: Sendable, Equatable {
  public let width: Int
  public let height: Int
  public let bytes: [UInt8]

  public init(width: Int, height: Int, bytes: [UInt8]) throws(QuantizerError)
}

public struct QuantizerOptions: Sendable, Hashable {
  public let maxSampledPixels: Int
  public let maxColors: Int
  public let maxIterations: Int
  public let minimumAlpha: UInt8

  public init(
    maxSampledPixels: Int = 16_384,
    maxColors: Int = 256,
    maxIterations: Int = 10,
    minimumAlpha: UInt8 = 128
  )

  public static let `default`: QuantizerOptions
}

public enum SwatchRole: String, Sendable, Hashable, CaseIterable {
  case vibrant
  case darkVibrant
  case lightVibrant
  case muted
  case darkMuted
  case lightMuted
}

public struct PaletteSwatch: Sendable, Hashable {
  public let color: SRGBColor
  public let population: Int
  public let textColor: SRGBColor
}

public struct ImagePalette: Sendable, Hashable {
  public let dominantColors: [PaletteSwatch]
  public let sampledPixelCount: Int
  public let acceptedPixelCount: Int

  public let vibrant: PaletteSwatch?
  public let darkVibrant: PaletteSwatch?
  public let lightVibrant: PaletteSwatch?
  public let muted: PaletteSwatch?
  public let darkMuted: PaletteSwatch?
  public let lightMuted: PaletteSwatch?

  public subscript(_ role: SwatchRole) -> PaletteSwatch? { get }

  public static func extract(
    from buffer: RGBABuffer,
    options: QuantizerOptions = .default
  ) -> ImagePalette
}
```

### Resource budgets & overflow protection

- **`RGBABuffer.init`**:
  - Rejects `width <= 0 || height <= 0` with `QuantizerError.invalidDimensions`.
  - Computes `pixelCount = width.multipliedReportingOverflow(by: height)` and
    `expectedBytes = pixelCount.multipliedReportingOverflow(by: 4)`; any overflow
    throws `QuantizerError.byteCountOverflow`.
  - Rejects `bytes.count != expectedBytes` with `QuantizerError.invalidByteCount`.
- **`QuantizerOptions` immutable hard ceilings** (single normalization point in `init`):
  - `maxSampledPixels`: clamped to `1...16_384` (default `16_384`).
  - `maxColors`: clamped to `1...256` (default `256`).
  - `maxIterations`: clamped to `0...10` (default `10`).
  - `minimumAlpha`: clamped to `1...255` (default `128`), unconditionally
    excluding fully transparent (`alpha == 0`) hidden-RGB pixels.
- **O(1) overflow-free deterministic grid downsampling**:
  - Let `totalPixels = width * height` (proven overflow-free by `RGBABuffer`).
  - When `totalPixels <= maxSampledPixels`, `sampleW = width`, `sampleH = height`.
  - When `totalPixels > maxSampledPixels`:
    - `scale = sqrt(Double(maxSampledPixels) / Double(totalPixels))`
    - `sampleW = max(1, min(width, Int(Double(width) * scale)))`
    - `sampleH = max(1, min(height, Int(Double(height) * scale)))`
    - Direct O(1) clamping with zero decrement loop:
      - If `sampleW == 1`: `sampleH = min(height, maxSampledPixels)`
      - Else if `sampleH == 1`: `sampleW = min(width, maxSampledPixels)`
      - Else if `sampleW * sampleH > maxSampledPixels`: `sampleW = max(1, maxSampledPixels / sampleH)`
    - Guarantees `1 <= sampleW <= width`, `1 <= sampleH <= height`, and
      `sampleW * sampleH <= maxSampledPixels` in O(1) even for extreme aspect
      ratios (e.g. `16_777_216 × 1`).
  - **Overflow-free center coordinates**:
    - For `s ∈ 0..<sampleDim`, `denom = 2 * sampleDim` (`<= 32_768`),
      `q = dim / denom`, `r = dim % denom`, `k = 2 * s + 1` (`< 32_768`):
      `coord = k * q + (k * r) / denom`.
    - Because `k * r < 32_768^2 = 2^30`, this is mathematically identical to
      `floor(((2 * s + 1) * dim) / (2 * sampleDim))` and cannot overflow signed
      32-bit or 64-bit `Int` for any valid `dim <= Int.max`.
  - Zero intermediate full-image buffer allocation; O(`maxSampledPixels`) memory.
    Worst-case point-to-centroid distance comparisons are strictly bounded by
    `16_384 × 256 × (1 + 10) = 46_137_344` (1 unconditional initial assignment
    pass + up to 10 refinement passes), plus up to `256 × 256 / 2 × 10 =
    327_680` pairwise centroid distances.

### Deterministic quantization pipeline

1. **Canonical pixel identity & exactness fast path**:
   - Samples `sampledPixelCount = sampleW * sampleH` pixels in row-major order.
   - Accepts pixels with `alpha >= options.minimumAlpha` (counting
     `acceptedPixelCount`). If `acceptedPixelCount == 0`, returns an empty
     `ImagePalette` (`dominantColors = []`, all 6 semantic roles `nil`).
   - Canonical identity is opaque 24-bit sRGB `argb32 = 0xFF00_0000 | (r << 16) |
     (g << 8) | b`. Aggregates unique `(argb32 -> population)` sorted by
     ascending `argb32`.
   - If `uniqueColors.count <= options.maxColors`, skips lossy quantization and
     emits exact swatches sorted by descending `population`, then ascending
     `argb32`.
2. **Stage A: Xiaolin Wu 3D Moment Histogram Quantizer (Total Ordering)**:
   - 5-bit per channel quantization (`bin(c) = (c >> 3) + 1 ∈ 1...32`), flat
     contiguous `33 × 33 × 33 = 35_937` tables using `Int64` for `weights`,
     `momentsR`, `momentsG`, `momentsB`, and exact integer sum-of-squares
     `momentsSq` (so variance and split energy numerators and denominators are
     exact integers with zero floating-point drift on 32-bit and 64-bit
     platforms).
   - Optimal split search tests axes in fixed order `(red, green, blue)` and
     cuts `i` in ascending order `min+1 ... max`, comparing exact rational split
     energies via widened `Int128` integer cross-products with strict `>` so
     mathematically tied cuts never drift from floating-point rounding and break
     deterministically by earlier axis then smaller cut.
   - **Deterministic child placement**: when splitting `boxes[bestIndex]` into
     lower child (`min ... cut`) and upper child (`cut ... max`), the lower
     child retains index `bestIndex` and the upper child is placed at `boxCount`.
   - Next box selection scans active boxes `0..<boxCount`, comparing exact
     rational box variances via widened `Int128` cross-products with strict `>`
     (lowest box index wins exact ties). A box with no valid non-empty split
     (e.g., all pixels inside a single 5-bit cell) is marked unsplittable
     (`variance = 0`); if no splittable box remains, Wu terminates cleanly with
     the current `boxCount` boxes.
   - Each non-empty Wu box produces an initial OKLab centroid from its exact RGB
     mean `(sumR / w, sumG / w, sumB / w)`.
3. **Stage B: WSMeans in OKLab (Total Ordering & `maxIterations == 0`)**:
   - **Initial assignment** (runs unconditionally, including when
     `options.maxIterations == 0`): each unique sampled color `p` is assigned to
     the Wu centroid index `j ∈ 0..<k` minimizing `ΔE_OK^2(p, c_j)` using strict
     `<` (lowest index wins ties). Empty clusters are then compacted away in
     ascending original cluster index order (`0..<k`) before refinement or
     output.
   - **Refinement loop** (skipped when `options.maxIterations == 0`): runs up to
     `options.maxIterations` passes:
     - Recompute each active cluster's centroid as its population-weighted OKLab
       mean.
     - Compute pairwise centroid squared distances `D2[i][j]`.
     - For each unique color `p` currently in cluster `prev`, initialize
       `bestCluster = prev`, `bestDist2 = dist2(p, centroid[prev])`, then scan
       `j` in ascending `0..<k`:
       - Skip `j` via triangle inequality anchored to the **current best
         centroid**: `if D2[bestCluster][j] > 4.0 * bestDist2 { continue }`
         (strict `>`, guaranteed sound because `d(p, c_j) >= d(c_best, c_j) -
         d(p, c_best) > d(p, c_best)`, while preserving lower-index tie winners).
       - Update `bestCluster = j` iff `d2 < bestDist2 || (d2 == bestDist2 &&
         j < bestCluster)`.
     - Compact away any cluster that became empty during this pass in ascending
       index order.
     - Stop early when zero points changed cluster assignment.
   - **Canonical centroid conversion, merging & conservation**:
     - For each non-empty cluster: if it contains exactly 1 unique `argb32`,
       preserve that exact `SRGBColor(argb32:)`; otherwise convert the
       population-weighted OKLab mean via `gamutMapped(to: .srgb)` and quantize
       to canonical 8-bit `SRGBColor(red8:green8:blue8:)`.
     - Merge any distinct clusters that quantize to the same canonical `argb32`
       by summing their `population` values.
     - **Population conservation invariant**: unconditionally
       `dominantColors.reduce(0) { $0 + $1.population } == acceptedPixelCount`.
     - Sort `dominantColors` deterministically by descending `population`, then
       ascending `color.argb32`.
4. **Stage C: Six Semantic Swatches**:
   - Each `PaletteSwatch` computes `textColor = Contrast.bestReadableForeground(on: color, dark: .black, light: .white, metric: .apca)`.
   - Evaluates `dominantColors` against six target profiles in canonical priority
     order (`vibrant`, `darkVibrant`, `lightVibrant`, `muted`, `darkMuted`,
     `lightMuted`) using exact rational HSL saturation `S ∈ [0, 1]` and
     lightness `L ∈ [0, 1]` derived directly from canonical 8-bit integer
     channel extrema `max8 = max(r8, g8, b8)`, `min8 = min(r8, g8, b8)`,
     `delta = max8 - min8`, `sum = max8 + min8` (`L = sum / 510`, `S = 0` when
     `delta == 0`, else `S = delta / min(sum, 510 - sum)`). Eligibility bounds
     and candidate score comparisons use exact integer/rational cross-products
     so exact boundaries (e.g., `#A24E4E` with `S = 84/240 = 0.35`) and exact
     score ties (e.g., `#E90000` vs `#FF1616`) are evaluated without IEEE-754
     rounding drift:
     - `vibrant`: `S ∈ [0.35, 1.0]` (target `1.0`), `L ∈ [0.30, 0.70]` (target `0.50`)
     - `darkVibrant`: `S ∈ [0.35, 1.0]` (target `1.0`), `L ∈ [0.00, 0.45]` (target `0.26`)
     - `lightVibrant`: `S ∈ [0.35, 1.0]` (target `1.0`), `L ∈ [0.55, 1.00]` (target `0.74`)
     - `muted`: `S ∈ [0.00, 0.40]` (target `0.30`), `L ∈ [0.30, 0.70]` (target `0.50`)
     - `darkMuted`: `S ∈ [0.00, 0.40]` (target `0.30`), `L ∈ [0.00, 0.45]` (target `0.26`)
     - `lightMuted`: `S ∈ [0.00, 0.40]` (target `0.30`), `L ∈ [0.55, 1.00]` (target `0.74`)
   - Score for an unclaimed swatch within `[minS, maxS]` and `[minL, maxL]`:
     `score = 0.24 * (1 - |S - targetS|) + 0.52 * (1 - |L - targetL|) + 0.24 * (population / maxPopulation)`.
   - Exclusive assignment reserves claimed swatches by unique canonical
     `color.argb32`. Ties break deterministically by higher `population`, then
     lower `color.argb32`.

---

## Verification strategy

1. **Specified oracle tests**: W3C CSS Color 4 sRGB / Display-P3 / XYZ / OKLab /
   OKLCH test vectors, W3C Local MINDE fixtures for both `.srgb` and `.displayP3`,
   CAM16-HCT reference vectors (including D65 white partial adaptation, near-black
   blue, infeasible high-tone hues `T > 98.806`, and opaque HCT tonal contrast
   guarantees `>= 3.0`, `>= 4.5`, `>= 7.0`), WCAG 2.1 official ratios, and APCA
   W3 0.0.98G-4g polarity vectors; round-trip checks against each documented
   error budget.
2. **Derived oracle tests**: Synthetic multi-region RGBA images (solid colors,
   6-swatch color blocks with overlapping saturation/lightness intervals,
   gradients, alpha masks, extreme aspect ratios, 4K downsampled buffers)
   verifying dominant color accuracy, population conservation, determinism,
   `maxIterations == 0`, duplicate centroid merging, and all six semantic roles.
3. **Property & adversarial tests**: Full RGB cube corners/edges/gray diagonal,
   non-finite inputs (`NaN`, `±Inf`), signed zeros, transparent-only images,
   monochrome/single-pixel images, overflow dimensions (`Int.max × Int.max`),
   and invalid hex strings — asserting zero `NaN`, zero division by zero, and
   typed error reporting.
