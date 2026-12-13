// Single-source color palette tokens for Moonrockz, Minimal, Warm Editorial,
// and Cobalt across Light and Dark appearances. Decorative accent tokens stay
// vivid while foreground text tokens (`--mc-*-fg`, `--rui-primary-foreground`)
// meet WCAG AA (>= 4.5:1) against their surfaces.

///|
/// A selectable color scheme for the UI.
#derive(Eq, Debug)
pub(all) enum ColorScheme {
  Moonrockz
  Minimal
  WarmEditorial
  Cobalt
}

///|
pub extend ColorScheme with Eq::{equal, not_equal}

///|
pub extend ColorScheme with @debug.Debug::{to_repr}

///|
/// The browser storage key for the selected color scheme.
pub let color_scheme_key : String = "mission-control-color-scheme"

///|
/// Returns every supported color scheme in display order.
pub fn ColorScheme::all() -> ReadOnlyArray[ColorScheme] {
  [Moonrockz, Minimal, WarmEditorial, Cobalt]
}

///|
/// Parses a color scheme from browser storage text. Unknown text defaults to
/// `Moonrockz`.
pub fn ColorScheme::of_stored(text : String) -> ColorScheme {
  match text {
    "minimal" => Minimal
    "warm-editorial" => WarmEditorial
    "cobalt" => Cobalt
    _ => Moonrockz
  }
}

///|
/// Returns the canonical text written to browser storage and `data-scheme`.
pub fn ColorScheme::stored(self : ColorScheme) -> String {
  match self {
    Moonrockz => "moonrockz"
    Minimal => "minimal"
    WarmEditorial => "warm-editorial"
    Cobalt => "cobalt"
  }
}

///|
/// Returns the display label of a color scheme.
pub fn ColorScheme::label(self : ColorScheme) -> String {
  match self {
    Moonrockz => "Moonrockz"
    Minimal => "Minimal"
    WarmEditorial => "Warm Editorial"
    Cobalt => "Cobalt"
  }
}

///|
/// Light or dark preference, or follow the operating system.
#derive(Eq, Debug)
pub(all) enum Appearance {
  System
  Light
  Dark
}

///|
pub extend Appearance with Eq::{equal, not_equal}

///|
pub extend Appearance with @debug.Debug::{to_repr}

///|
/// The browser storage key for the selected appearance override.
pub let appearance_key : String = "mission-control-appearance"

///|
/// Returns every appearance option in cycle order.
pub fn Appearance::all() -> ReadOnlyArray[Appearance] {
  [System, Light, Dark]
}

///|
/// Parses an appearance preference from browser storage text. Unknown text
/// defaults to `System`.
pub fn Appearance::of_stored(text : String) -> Appearance {
  match text {
    "light" => Light
    "dark" => Dark
    _ => System
  }
}

///|
/// Returns the canonical text written to browser storage and `data-appearance`.
pub fn Appearance::stored(self : Appearance) -> String {
  match self {
    System => "system"
    Light => "light"
    Dark => "dark"
  }
}

///|
/// Returns the display label of an appearance mode.
pub fn Appearance::label(self : Appearance) -> String {
  match self {
    System => "System"
    Light => "Light"
    Dark => "Dark"
  }
}

///|
/// Cycles appearance in order: `System -> Light -> Dark -> System`.
pub fn Appearance::next(self : Appearance) -> Appearance {
  match self {
    System => Light
    Light => Dark
    Dark => System
  }
}

///|
/// Raised when an sRGB channel value falls outside `0..=255`.
#derive(Eq, Debug)
pub suberror RgbError {
  ChannelOutOfRange(channel~ : String, value~ : Int32)
}

///|
pub extend RgbError with Eq::{equal, not_equal}

///|
pub extend RgbError with @debug.Debug::{to_repr}

///|
/// An sRGB color with validated 8-bit channels (`0..=255`).
#derive(Eq, Debug)
pub struct Rgb {
  priv r : Int32
  priv g : Int32
  priv b : Int32
}

///|
pub extend Rgb with Eq::{equal, not_equal}

///|
pub extend Rgb with @debug.Debug::{to_repr}

///|
/// Constructs a validated sRGB color, rejecting channels outside `0..=255`.
pub fn Rgb::Rgb(r : Int32, g : Int32, b : Int32) -> Rgb raise RgbError {
  guard r >= 0 && r <= 255 else {
    raise ChannelOutOfRange(channel="r", value=r)
  }
  guard g >= 0 && g <= 255 else {
    raise ChannelOutOfRange(channel="g", value=g)
  }
  guard b >= 0 && b <= 255 else {
    raise ChannelOutOfRange(channel="b", value=b)
  }
  { r, g, b, }
}

///|
/// Internal literal helper for compile-time palette entries (`0..=255`).
fn rgb_lit(r : Int32, g : Int32, b : Int32) -> Rgb {
  { r, g, b, }
}

///|
/// Returns the red channel (`0..=255`).
pub fn Rgb::r(self : Rgb) -> Int32 {
  self.r
}

///|
/// Returns the green channel (`0..=255`).
pub fn Rgb::g(self : Rgb) -> Int32 {
  self.g
}

///|
/// Returns the blue channel (`0..=255`).
pub fn Rgb::b(self : Rgb) -> Int32 {
  self.b
}

///|
fn hex_byte(v : Int32) -> String {
  let digits = "0123456789abcdef"
  let hi = ((v >> 4) & 0xf).to_int()
  let lo = (v & 0xf).to_int()
  let buf = StringBuilder()
  buf.write_char(digits.get_char(hi).unwrap_or('0'))
  buf.write_char(digits.get_char(lo).unwrap_or('0'))
  buf.to_string()
}

///|
/// Formats the color as lowercase `#rrggbb`.
pub fn Rgb::hex(self : Rgb) -> String {
  "#\{hex_byte(self.r)}\{hex_byte(self.g)}\{hex_byte(self.b)}"
}

///|
/// Formats the color as `rgba(r,g,b,alpha)` with `alpha` clamped to `0.0..=1.0`.
pub fn Rgb::rgba(self : Rgb, alpha : Double) -> String {
  let clamped = if alpha < 0.0 {
    0.0
  } else if alpha > 1.0 {
    1.0
  } else {
    alpha
  }
  "rgba(\{self.r},\{self.g},\{self.b},\{clamped})"
}

///|
fn clamp_byte(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
/// Alpha-blends `self` over `bg` using `alpha` clamped to `0.0..=1.0`.
pub fn Rgb::blend_over(self : Rgb, alpha : Double, bg : Rgb) -> Rgb {
  let a = if alpha < 0.0 { 0.0 } else if alpha > 1.0 { 1.0 } else { alpha }
  let mix = (fg_ch : Int32, bg_ch : Int32) => {
    let v = fg_ch.to_double() * a + bg_ch.to_double() * (1.0 - a)
    clamp_byte(v.round().to_int())
  }
  rgb_lit(mix(self.r, bg.r), mix(self.g, bg.g), mix(self.b, bg.b))
}

///|
fn srgb_channel_luminance(channel : Int32) -> Double {
  let c = channel.to_double() / 255.0
  if c <= 0.03928 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
/// Returns the WCAG 2.1 relative luminance (`0.0..=1.0`) of an sRGB color.
pub fn Rgb::relative_luminance(self : Rgb) -> Double {
  0.2126 * srgb_channel_luminance(self.r) +
  0.7152 * srgb_channel_luminance(self.g) +
  0.0722 * srgb_channel_luminance(self.b)
}

///|
/// Returns the WCAG 2.1 contrast ratio (`1.0..=21.0`) between two sRGB colors.
pub fn Rgb::contrast_ratio(self : Rgb, other : Rgb) -> Double {
  let l1 = self.relative_luminance()
  let l2 = other.relative_luminance()
  let lighter = if l1 >= l2 { l1 } else { l2 }
  let darker = if l1 >= l2 { l2 } else { l1 }
  (lighter + 0.05) / (darker + 0.05)
}

///|
fn light_dark_rgb(light : Rgb, dark : Rgb) -> String {
  "light-dark(\{light.hex()},\{dark.hex()})"
}

///|
fn light_dark_rgba(
  light : Rgb,
  light_alpha : Double,
  dark : Rgb,
  dark_alpha : Double,
) -> String {
  "light-dark(\{light.rgba(light_alpha)},\{dark.rgba(dark_alpha)})"
}

///|
/// Complete semantic color tokens for one `(ColorScheme, dark)` appearance.
pub struct SchemeTokens {
  priv background : Rgb
  priv foreground : Rgb
  priv card : Rgb
  priv popover : Rgb
  priv sidebar : Rgb
  priv muted : Rgb
  priv muted_foreground : Rgb
  priv accent : Rgb
  priv primary : Rgb
  priv primary_foreground : Rgb
  priv brand : Rgb
  priv brand_fg : Rgb
  priv brand_surface_alpha : Double
  priv brand_border_alpha : Double
  priv cobalt : Rgb
  priv cobalt_surface_alpha : Double
  priv good : Rgb
  priv good_fg : Rgb
  priv good_surface_alpha : Double
  priv wait : Rgb
  priv wait_fg : Rgb
  priv wait_surface_alpha : Double
  priv destructive : Rgb
  priv bad_fg : Rgb
  priv destructive_surface_alpha : Double
  priv code_bg : Rgb
}

///|
/// Returns the semantic color token set for `scheme` in light or dark mode.
pub fn SchemeTokens::of(scheme : ColorScheme, dark~ : Bool) -> SchemeTokens {
  let cobalt = if dark { rgb_lit(91, 155, 255) } else { rgb_lit(41, 98, 204) }
  let cobalt_surface_alpha = if dark { 0.13 } else { 0.09 }
  let good = if dark { rgb_lit(54, 211, 153) } else { rgb_lit(15, 138, 95) }
  let good_fg = if dark { rgb_lit(90, 226, 174) } else { rgb_lit(11, 99, 60) }
  let good_surface_alpha = if dark { 0.13 } else { 0.1 }
  let wait = if dark { rgb_lit(246, 184, 59) } else { rgb_lit(184, 116, 0) }
  let wait_fg = if dark { rgb_lit(248, 198, 92) } else { rgb_lit(124, 71, 0) }
  let wait_surface_alpha = if dark { 0.13 } else { 0.1 }
  let destructive = if dark {
    rgb_lit(255, 107, 129)
  } else {
    rgb_lit(185, 28, 58)
  }
  let bad_fg = if dark { rgb_lit(255, 133, 152) } else { rgb_lit(168, 23, 51) }
  let destructive_surface_alpha = if dark { 0.14 } else { 0.09 }
  match (scheme, dark) {
    (Moonrockz, false) =>
      {
        background: rgb_lit(248, 250, 255),
        foreground: rgb_lit(12, 23, 46),
        card: rgb_lit(255, 255, 255),
        popover: rgb_lit(255, 255, 255),
        sidebar: rgb_lit(241, 245, 252),
        muted: rgb_lit(238, 243, 251),
        muted_foreground: rgb_lit(74, 92, 125),
        accent: rgb_lit(231, 238, 249),
        primary: rgb_lit(196, 30, 111),
        primary_foreground: rgb_lit(255, 255, 255),
        brand: rgb_lit(217, 59, 136),
        brand_fg: rgb_lit(166, 20, 91),
        brand_surface_alpha: 0.1,
        brand_border_alpha: 0.32,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(238, 243, 251),
      }
    (Moonrockz, true) =>
      {
        background: rgb_lit(8, 17, 36),
        foreground: rgb_lit(238, 243, 255),
        card: rgb_lit(13, 24, 48),
        popover: rgb_lit(19, 33, 64),
        sidebar: rgb_lit(11, 21, 43),
        muted: rgb_lit(18, 32, 61),
        muted_foreground: rgb_lit(147, 165, 203),
        accent: rgb_lit(25, 42, 79),
        primary: rgb_lit(242, 92, 162),
        primary_foreground: rgb_lit(20, 6, 17),
        brand: rgb_lit(242, 92, 162),
        brand_fg: rgb_lit(255, 134, 190),
        brand_surface_alpha: 0.14,
        brand_border_alpha: 0.42,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(5, 12, 27),
      }
    (Minimal, false) =>
      {
        background: rgb_lit(250, 250, 250),
        foreground: rgb_lit(24, 24, 27),
        card: rgb_lit(255, 255, 255),
        popover: rgb_lit(255, 255, 255),
        sidebar: rgb_lit(244, 244, 245),
        muted: rgb_lit(244, 244, 245),
        muted_foreground: rgb_lit(82, 82, 91),
        accent: rgb_lit(236, 236, 239),
        primary: rgb_lit(24, 24, 27),
        primary_foreground: rgb_lit(255, 255, 255),
        brand: rgb_lit(24, 24, 27),
        brand_fg: rgb_lit(24, 24, 27),
        brand_surface_alpha: 0.08,
        brand_border_alpha: 0.22,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(244, 244, 245),
      }
    (Minimal, true) =>
      {
        background: rgb_lit(16, 16, 18),
        foreground: rgb_lit(244, 244, 245),
        card: rgb_lit(22, 22, 25),
        popover: rgb_lit(30, 30, 34),
        sidebar: rgb_lit(20, 20, 23),
        muted: rgb_lit(30, 30, 34),
        muted_foreground: rgb_lit(161, 161, 170),
        accent: rgb_lit(37, 37, 43),
        primary: rgb_lit(228, 228, 231),
        primary_foreground: rgb_lit(9, 9, 11),
        brand: rgb_lit(228, 228, 231),
        brand_fg: rgb_lit(244, 244, 245),
        brand_surface_alpha: 0.1,
        brand_border_alpha: 0.24,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(11, 11, 13),
      }
    (WarmEditorial, false) =>
      {
        background: rgb_lit(245, 242, 234),
        foreground: rgb_lit(34, 29, 23),
        card: rgb_lit(250, 248, 243),
        popover: rgb_lit(250, 248, 243),
        sidebar: rgb_lit(239, 234, 224),
        muted: rgb_lit(239, 234, 224),
        muted_foreground: rgb_lit(92, 83, 72),
        accent: rgb_lit(231, 225, 212),
        primary: rgb_lit(168, 68, 35),
        primary_foreground: rgb_lit(255, 255, 255),
        brand: rgb_lit(198, 97, 63),
        brand_fg: rgb_lit(148, 55, 24),
        brand_surface_alpha: 0.11,
        brand_border_alpha: 0.34,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(238, 233, 223),
      }
    (WarmEditorial, true) =>
      {
        background: rgb_lit(29, 27, 24),
        foreground: rgb_lit(244, 239, 230),
        card: rgb_lit(36, 34, 30),
        popover: rgb_lit(44, 41, 36),
        sidebar: rgb_lit(26, 24, 21),
        muted: rgb_lit(44, 41, 36),
        muted_foreground: rgb_lit(178, 168, 152),
        accent: rgb_lit(52, 48, 42),
        primary: rgb_lit(217, 119, 87),
        primary_foreground: rgb_lit(28, 14, 7),
        brand: rgb_lit(217, 119, 87),
        brand_fg: rgb_lit(240, 152, 122),
        brand_surface_alpha: 0.16,
        brand_border_alpha: 0.42,
        cobalt,
        cobalt_surface_alpha,
        good,
        good_fg,
        good_surface_alpha,
        wait,
        wait_fg,
        wait_surface_alpha,
        destructive,
        bad_fg,
        destructive_surface_alpha,
        code_bg: rgb_lit(21, 19, 17),
      }
    (Cobalt, false) =>
      {
        background: rgb_lit(252, 252, 252),
        foreground: rgb_lit(39, 39, 42),
        card: rgb_lit(255, 255, 255),
        popover: rgb_lit(255, 255, 255),
        sidebar: rgb_lit(250, 250, 250),
        muted: rgb_lit(250, 250, 250),
        muted_foreground: rgb_lit(109, 109, 119),
        accent: rgb_lit(244, 244, 245),
        primary: rgb_lit(27, 78, 216),
        primary_foreground: rgb_lit(255, 255, 255),
        brand: rgb_lit(27, 78, 216),
        brand_fg: rgb_lit(24, 66, 184),
        brand_surface_alpha: 0.09,
        brand_border_alpha: 0.28,
        cobalt: rgb_lit(27, 78, 216),
        cobalt_surface_alpha: 0.09,
        good: rgb_lit(16, 185, 129),
        good_fg: rgb_lit(6, 112, 74),
        good_surface_alpha: 0.1,
        wait: rgb_lit(254, 154, 0),
        wait_fg: rgb_lit(138, 75, 0),
        wait_surface_alpha: 0.1,
        destructive: rgb_lit(251, 44, 54),
        bad_fg: rgb_lit(178, 22, 34),
        destructive_surface_alpha: 0.09,
        code_bg: rgb_lit(244, 244, 245),
      }
    (Cobalt, true) =>
      {
        background: rgb_lit(0, 0, 0),
        foreground: rgb_lit(245, 245, 245),
        card: rgb_lit(17, 17, 17),
        popover: rgb_lit(22, 22, 24),
        sidebar: rgb_lit(10, 10, 11),
        muted: rgb_lit(20, 20, 20),
        muted_foreground: rgb_lit(142, 142, 147),
        accent: rgb_lit(26, 26, 29),
        primary: rgb_lit(52, 107, 241),
        primary_foreground: rgb_lit(255, 255, 255),
        brand: rgb_lit(52, 107, 241),
        brand_fg: rgb_lit(122, 167, 255),
        brand_surface_alpha: 0.15,
        brand_border_alpha: 0.38,
        cobalt: rgb_lit(52, 107, 241),
        cobalt_surface_alpha: 0.15,
        good: rgb_lit(16, 185, 129),
        good_fg: rgb_lit(74, 222, 168),
        good_surface_alpha: 0.14,
        wait: rgb_lit(254, 154, 0),
        wait_fg: rgb_lit(255, 186, 73),
        wait_surface_alpha: 0.14,
        destructive: rgb_lit(251, 65, 74),
        bad_fg: rgb_lit(255, 122, 129),
        destructive_surface_alpha: 0.16,
        code_bg: rgb_lit(10, 10, 11),
      }
  }
}

///|
/// Returns the background color token.
pub fn SchemeTokens::background(self : SchemeTokens) -> Rgb {
  self.background
}

///|
/// Returns the primary text foreground color token.
pub fn SchemeTokens::foreground(self : SchemeTokens) -> Rgb {
  self.foreground
}

///|
/// Returns the card surface color token.
pub fn SchemeTokens::card(self : SchemeTokens) -> Rgb {
  self.card
}

///|
/// Returns the muted foreground text color token.
pub fn SchemeTokens::muted_foreground(self : SchemeTokens) -> Rgb {
  self.muted_foreground
}

///|
/// Returns the primary action fill color token.
pub fn SchemeTokens::primary(self : SchemeTokens) -> Rgb {
  self.primary
}

///|
/// Returns the primary action text color token.
pub fn SchemeTokens::primary_foreground(self : SchemeTokens) -> Rgb {
  self.primary_foreground
}

///|
/// Returns the vivid brand accent color token.
pub fn SchemeTokens::brand(self : SchemeTokens) -> Rgb {
  self.brand
}

///|
/// Returns the WCAG-compliant brand foreground text token.
pub fn SchemeTokens::brand_fg(self : SchemeTokens) -> Rgb {
  self.brand_fg
}

///|
/// Returns the brand badge surface tint opacity.
pub fn SchemeTokens::brand_surface_alpha(self : SchemeTokens) -> Double {
  self.brand_surface_alpha
}

///|
/// Returns the success accent color token.
pub fn SchemeTokens::good(self : SchemeTokens) -> Rgb {
  self.good
}

///|
/// Returns the WCAG-compliant success foreground text token.
pub fn SchemeTokens::good_fg(self : SchemeTokens) -> Rgb {
  self.good_fg
}

///|
/// Returns the success badge surface tint opacity.
pub fn SchemeTokens::good_surface_alpha(self : SchemeTokens) -> Double {
  self.good_surface_alpha
}

///|
/// Returns the warning accent color token.
pub fn SchemeTokens::wait(self : SchemeTokens) -> Rgb {
  self.wait
}

///|
/// Returns the WCAG-compliant warning foreground text token.
pub fn SchemeTokens::wait_fg(self : SchemeTokens) -> Rgb {
  self.wait_fg
}

///|
/// Returns the warning badge surface tint opacity.
pub fn SchemeTokens::wait_surface_alpha(self : SchemeTokens) -> Double {
  self.wait_surface_alpha
}

///|
/// Returns the destructive accent color token.
pub fn SchemeTokens::destructive(self : SchemeTokens) -> Rgb {
  self.destructive
}

///|
/// Returns the WCAG-compliant destructive foreground text token.
pub fn SchemeTokens::bad_fg(self : SchemeTokens) -> Rgb {
  self.bad_fg
}

///|
/// Returns the destructive badge surface tint opacity.
pub fn SchemeTokens::destructive_surface_alpha(self : SchemeTokens) -> Double {
  self.destructive_surface_alpha
}

///|
/// Returns the minimum WCAG 2.1 contrast ratio across all required foreground
/// and surface pairings in this token set (primary buttons, body/muted text,
/// and brand/good/wait/bad badges over both canvas and card surfaces).
pub fn SchemeTokens::min_required_contrast(self : SchemeTokens) -> Double {
  let mut min_ratio = self.primary_foreground.contrast_ratio(self.primary)
  let record = (r : Double) => if r < min_ratio { min_ratio = r }
  // Today uses accent for detail and the brand tint for the selected row.
  record(self.foreground.contrast_ratio(self.muted))
  record(self.muted_foreground.contrast_ratio(self.muted))
  record(self.foreground.contrast_ratio(self.accent))
  record(self.muted_foreground.contrast_ratio(self.accent))
  record(self.good_fg.contrast_ratio(self.accent))
  record(self.bad_fg.contrast_ratio(self.accent))
  record(self.wait_fg.contrast_ratio(self.accent))
  record(self.brand_fg.contrast_ratio(self.accent))
  record(
    self.brand_fg.contrast_ratio(
      self.brand.blend_over(self.brand_surface_alpha, self.accent),
    ),
  )
  record(
    self.wait_fg.contrast_ratio(
      self.wait.blend_over(self.wait_surface_alpha, self.accent),
    ),
  )
  for surface in [self.background, self.card] {
    record(self.foreground.contrast_ratio(surface))
    record(self.muted_foreground.contrast_ratio(surface))
    let brand_bg = self.brand.blend_over(self.brand_surface_alpha, surface)
    record(self.brand_fg.contrast_ratio(brand_bg))
    record(self.foreground.contrast_ratio(brand_bg))
    record(self.good_fg.contrast_ratio(brand_bg))
    record(self.bad_fg.contrast_ratio(brand_bg))
    record(self.wait_fg.contrast_ratio(brand_bg))
    let good_bg = self.good.blend_over(self.good_surface_alpha, surface)
    record(self.good_fg.contrast_ratio(good_bg))
    let wait_bg = self.wait.blend_over(self.wait_surface_alpha, surface)
    record(self.wait_fg.contrast_ratio(wait_bg))
    let bad_bg = self.destructive.blend_over(
      self.destructive_surface_alpha,
      surface,
    )
    record(self.bad_fg.contrast_ratio(bad_bg))
  }
  min_ratio
}

///|
/// Builds the inline CSS custom property declarations for the root theme element.
pub fn build_theme_tokens() -> String {
  let l = SchemeTokens::of(Moonrockz, dark=false)
  let d = SchemeTokens::of(Moonrockz, dark=true)
  [
    "color-scheme:light dark",
    "--rui-radius:0.5rem",
    "--rui-background:\{light_dark_rgb(l.background, d.background)}",
    "--rui-foreground:\{light_dark_rgb(l.foreground, d.foreground)}",
    "--rui-card:\{light_dark_rgb(l.card, d.card)}",
    "--rui-card-foreground:var(--rui-foreground)",
    "--rui-popover:\{light_dark_rgb(l.popover, d.popover)}",
    "--rui-popover-foreground:var(--rui-foreground)",
    "--rui-primary:\{light_dark_rgb(l.primary, d.primary)}",
    "--rui-primary-foreground:\{light_dark_rgb(l.primary_foreground, d.primary_foreground)}",
    "--rui-secondary:light-dark(#f1f5fc,#132140)",
    "--rui-secondary-foreground:var(--rui-foreground)",
    "--rui-muted:\{light_dark_rgb(l.muted, d.muted)}",
    "--rui-muted-foreground:\{light_dark_rgb(l.muted_foreground, d.muted_foreground)}",
    "--rui-accent:\{light_dark_rgb(l.accent, d.accent)}",
    "--rui-accent-foreground:var(--rui-foreground)",
    "--rui-destructive:\{light_dark_rgb(l.destructive, d.destructive)}",
    "--rui-destructive-border:var(--rui-destructive)",
    "--rui-destructive-subtle:\{light_dark_rgba(l.destructive, l.destructive_surface_alpha, d.destructive, d.destructive_surface_alpha)}",
    "--rui-destructive-surface:var(--rui-destructive-subtle)",
    "--rui-destructive-ring:light-dark(rgba(185,28,58,0.22),rgba(255,107,129,0.3))",
    "--rui-border:light-dark(rgba(15,31,61,0.12),rgba(143,163,201,0.18))",
    "--rui-input:light-dark(rgba(15,31,61,0.24),rgba(143,163,201,0.32))",
    "--rui-input-background:light-dark(#ffffff,#091327)",
    "--rui-outline-background:transparent",
    "--rui-outline-border:light-dark(rgba(15,31,61,0.18),rgba(143,163,201,0.28))",
    "--rui-outline-hover-bg:var(--rui-accent)",
    "--rui-ghost-hover-bg:var(--rui-accent)",
    "--rui-ring:\{light_dark_rgb(l.brand, d.brand)}",
    "--rui-sidebar:\{light_dark_rgb(l.sidebar, d.sidebar)}",
    "--rui-sidebar-foreground:var(--rui-foreground)",
    "--rui-sidebar-primary:var(--rui-primary)",
    "--rui-sidebar-primary-foreground:var(--rui-primary-foreground)",
    "--rui-sidebar-accent:light-dark(#e7eef9,#172748)",
    "--rui-sidebar-accent-foreground:var(--rui-foreground)",
    "--rui-sidebar-border:var(--rui-border)",
    "--rui-sidebar-ring:var(--rui-ring)",
    "--rui-sidebar-width:17rem",
    "--rui-sidebar-width-mobile:20rem",
    "--rui-font-sans:system-ui,-apple-system,\"Segoe UI\",Roboto,\"Noto Sans\",sans-serif",
    "--mc-mono:ui-monospace,\"Cascadia Code\",\"SF Mono\",Menlo,Consolas,monospace",
    "--mc-brand:\{light_dark_rgb(l.brand, d.brand)}",
    "--mc-brand-fg:\{light_dark_rgb(l.brand_fg, d.brand_fg)}",
    "--mc-brand-surface:\{light_dark_rgba(l.brand, l.brand_surface_alpha, d.brand, d.brand_surface_alpha)}",
    "--mc-brand-border:\{light_dark_rgba(l.brand, l.brand_border_alpha, d.brand, d.brand_border_alpha)}",
    "--mc-cobalt:\{light_dark_rgb(l.cobalt, d.cobalt)}",
    "--mc-cobalt-surface:\{light_dark_rgba(l.cobalt, l.cobalt_surface_alpha, d.cobalt, d.cobalt_surface_alpha)}",
    "--mc-good:\{light_dark_rgb(l.good, d.good)}",
    "--mc-good-fg:\{light_dark_rgb(l.good_fg, d.good_fg)}",
    "--mc-good-surface:\{light_dark_rgba(l.good, l.good_surface_alpha, d.good, d.good_surface_alpha)}",
    "--mc-wait:\{light_dark_rgb(l.wait, d.wait)}",
    "--mc-wait-fg:\{light_dark_rgb(l.wait_fg, d.wait_fg)}",
    "--mc-wait-surface:\{light_dark_rgba(l.wait, l.wait_surface_alpha, d.wait, d.wait_surface_alpha)}",
    "--mc-bad-fg:\{light_dark_rgb(l.bad_fg, d.bad_fg)}",
    "--mc-code-bg:\{light_dark_rgb(l.code_bg, d.code_bg)}",
    "--vscode-editor-foreground:var(--rui-foreground)",
    "--vscode-editor-background:var(--mc-code-bg)",
    "--vscode-editorLineNumber-foreground:var(--rui-muted-foreground)",
    "--vscode-token-keyword:light-dark(#af00db,#c586c0)",
    "--vscode-token-variable:light-dark(#001080,#9cdcfe)",
    "--vscode-token-string:light-dark(#a31515,#ce9178)",
    "--vscode-token-number:light-dark(#098658,#b5cea8)",
    "--vscode-token-comment:light-dark(#008000,#6a9955)",
    "--vscode-token-punctuation:light-dark(#3b4252,#d4d4d4)",
    "--vscode-token-type:light-dark(#267f99,#4ec9b0)",
    "--vscode-token-function:light-dark(#795e26,#dcdcaa)",
    "--vscode-token-string-escape:light-dark(#ee0000,#d7ba7d)",
    "--vscode-token-regexp:light-dark(#811f3f,#d16969)",
    "--vscode-token-invalid:light-dark(#cd3131,#f44747)",
  ].join(";")
}

///|
/// Builds the CSS override block for a non-default `ColorScheme`.
pub fn build_scheme_override_css(
  scheme : ColorScheme,
  border_css : String,
) -> String {
  let l = SchemeTokens::of(scheme, dark=false)
  let d = SchemeTokens::of(scheme, dark=true)
  let body = [
    "--rui-background:\{light_dark_rgb(l.background, d.background)}",
    "--rui-foreground:\{light_dark_rgb(l.foreground, d.foreground)}",
    "--rui-card:\{light_dark_rgb(l.card, d.card)}",
    "--rui-popover:\{light_dark_rgb(l.popover, d.popover)}",
    "--rui-sidebar:\{light_dark_rgb(l.sidebar, d.sidebar)}",
    "--rui-secondary:var(--rui-muted)",
    "--rui-sidebar-accent:var(--rui-accent)",
    "--rui-muted:\{light_dark_rgb(l.muted, d.muted)}",
    "--rui-muted-foreground:\{light_dark_rgb(l.muted_foreground, d.muted_foreground)}",
    "--rui-accent:\{light_dark_rgb(l.accent, d.accent)}",
    "--rui-border:\{border_css}",
    "--rui-input:var(--rui-border)",
    "--rui-input-background:var(--rui-card)",
    "--rui-outline-border:var(--rui-border)",
    "--rui-primary:\{light_dark_rgb(l.primary, d.primary)}",
    "--rui-primary-foreground:\{light_dark_rgb(l.primary_foreground, d.primary_foreground)}",
    "--rui-destructive:\{light_dark_rgb(l.destructive, d.destructive)}",
    "--rui-destructive-subtle:\{light_dark_rgba(l.destructive, l.destructive_surface_alpha, d.destructive, d.destructive_surface_alpha)}",
    "--rui-ring:var(--rui-primary)",
    "--mc-brand:\{light_dark_rgb(l.brand, d.brand)}",
    "--mc-brand-fg:\{light_dark_rgb(l.brand_fg, d.brand_fg)}",
    "--mc-brand-surface:\{light_dark_rgba(l.brand, l.brand_surface_alpha, d.brand, d.brand_surface_alpha)}",
    "--mc-brand-border:\{light_dark_rgba(l.brand, l.brand_border_alpha, d.brand, d.brand_border_alpha)}",
    "--mc-cobalt:\{light_dark_rgb(l.cobalt, d.cobalt)}",
    "--mc-cobalt-surface:\{light_dark_rgba(l.cobalt, l.cobalt_surface_alpha, d.cobalt, d.cobalt_surface_alpha)}",
    "--mc-good:\{light_dark_rgb(l.good, d.good)}",
    "--mc-good-fg:\{light_dark_rgb(l.good_fg, d.good_fg)}",
    "--mc-good-surface:\{light_dark_rgba(l.good, l.good_surface_alpha, d.good, d.good_surface_alpha)}",
    "--mc-wait:\{light_dark_rgb(l.wait, d.wait)}",
    "--mc-wait-fg:\{light_dark_rgb(l.wait_fg, d.wait_fg)}",
    "--mc-wait-surface:\{light_dark_rgba(l.wait, l.wait_surface_alpha, d.wait, d.wait_surface_alpha)}",
    "--mc-bad-fg:\{light_dark_rgb(l.bad_fg, d.bad_fg)}",
    "--mc-code-bg:\{light_dark_rgb(l.code_bg, d.code_bg)}",
  ].join(";")
  ".mc-shell-root[data-scheme=\"\{scheme.stored()}\"] { \{body}; }"
}
