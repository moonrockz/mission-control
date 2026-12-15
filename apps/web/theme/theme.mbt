// Semantic colors shared by controls, documents and the Settings previews.

///|
/// A selectable color scheme for the UI.
#derive(Eq, Debug)
pub(all) enum ColorScheme {
  Moonrockz
  Minimal
  Halloween
  Cobalt
  Emerald
  Monokai
  GitHub
  VSCode
  ClaudeCode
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
  [
    Moonrockz,
    Minimal,
    Halloween,
    Cobalt,
    Emerald,
    Monokai,
    GitHub,
    VSCode,
    ClaudeCode,
  ]
}

///|
/// Parses a color scheme from browser storage text. Unknown text defaults to
/// `Moonrockz`.
pub fn ColorScheme::of_stored(text : String) -> ColorScheme {
  match text {
    "minimal" => Minimal
    "halloween" => Halloween
    "cobalt" => Cobalt
    "emerald" => Emerald
    "monokai" => Monokai
    "github" => GitHub
    "vs-code" => VSCode
    "claude-code" | "warm-editorial" => ClaudeCode
    _ => Moonrockz
  }
}

///|
/// Returns the canonical text written to browser storage and `data-scheme`.
pub fn ColorScheme::stored(self : ColorScheme) -> String {
  match self {
    Moonrockz => "moonrockz"
    Minimal => "minimal"
    Halloween => "halloween"
    Cobalt => "cobalt"
    Emerald => "emerald"
    Monokai => "monokai"
    GitHub => "github"
    VSCode => "vs-code"
    ClaudeCode => "claude-code"
  }
}

///|
/// Returns the display label of a color scheme.
pub fn ColorScheme::label(self : ColorScheme) -> String {
  match self {
    Moonrockz => "Moonrockz"
    Minimal => "Minimal"
    Halloween => "Halloween"
    Cobalt => "Cobalt"
    Emerald => "Emerald"
    Monokai => "Monokai"
    GitHub => "GitHub"
    VSCode => "VS Code"
    ClaudeCode => "Claude Code"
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
pub fn SchemeTokens::of(
  scheme : ColorScheme,
  dark~ : Bool,
  high~ : Bool = false,
) -> SchemeTokens {
  let p = Palette::of(scheme, dark, high)
  let tint = if high { 0.04 } else { 0.09 }
  let ink = (color : Rgb) => {
    let mut result = color
    for _ in 0..<10 {
      if result.contrast_ratio(p.accent) >= 5.6 &&
        result.contrast_ratio(p.card) >= 5.6 {
        break
      }
      result = p.foreground.blend_over(0.15, result)
    }
    result
  }
  let good = if dark { swatch(0x36d399) } else { swatch(0x0f8a5f) }
  let wait = if dark { swatch(0xf6b83b) } else { swatch(0xb87400) }
  let destructive = if dark { swatch(0xff6b81) } else { swatch(0xb91c3a) }
  {
    background: p.background,
    foreground: p.foreground,
    card: p.card,
    popover: p.card,
    sidebar: p.card,
    muted: p.background,
    muted_foreground: p.muted_foreground,
    accent: p.accent,
    primary: p.primary,
    primary_foreground: p.primary_foreground,
    brand: p.primary,
    brand_fg: ink(p.primary),
    brand_surface_alpha: tint,
    brand_border_alpha: if high {
      1.0
    } else {
      0.35
    },
    cobalt: if scheme is Monokai {
      p.cool
    } else {
      ink(if dark { swatch(0x73aaff) } else { swatch(0x2962cc) })
    },
    cobalt_surface_alpha: tint,
    good,
    good_fg: ink(good),
    good_surface_alpha: tint,
    wait,
    wait_fg: ink(wait),
    wait_surface_alpha: tint,
    destructive,
    bad_fg: ink(destructive),
    destructive_surface_alpha: tint,
    code_bg: p.background,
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
// Keep decorative palette dots exact. Syntax carries meaning on the code surface.
fn Palette::code_ink(self : Palette, color : Rgb) -> Rgb {
  let mut ink = color
  for _ in 0..<10 {
    if ink.contrast_ratio(self.background) >= 4.5 {
      return ink
    }
    ink = self.foreground.blend_over(0.15, ink)
  }
  self.foreground
}

///|
// Resolve System in CSS so media changes never overwrite an explicit choice.
fn scheme_colors(scheme : ColorScheme, high : Bool) -> String {
  let l = SchemeTokens::of(scheme, dark=false, high~)
  let d = SchemeTokens::of(scheme, dark=true, high~)
  let a = Palette::of(scheme, false, high)
  let b = Palette::of(scheme, true, high)
  let border_css = if high {
    "color-mix(in srgb,var(--rui-foreground) 58%,var(--rui-card))"
  } else {
    "color-mix(in srgb,var(--rui-foreground) 16%,var(--rui-card))"
  }
  [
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
    "--mc-cool:\{light_dark_rgb(a.cool,b.cool)}",
    "--mc-warm:\{light_dark_rgb(a.warm,b.warm)}",
    "--mc-violet:\{light_dark_rgb(a.violet,b.violet)}",
    "--mc-lime:\{light_dark_rgb(a.lime,b.lime)}",
    "--mc-hot:\{light_dark_rgb(a.hot,b.hot)}",
    "--vscode-token-keyword:\{light_dark_rgb(a.code_ink(a.keyword),b.code_ink(b.keyword))}",
    "--vscode-token-string:\{light_dark_rgb(a.code_ink(a.gold),b.code_ink(b.gold))}",
    "--vscode-token-number:\{light_dark_rgb(a.code_ink(a.violet),b.code_ink(b.violet))}",
    "--vscode-token-comment:var(--rui-muted-foreground)",
    "--vscode-token-function:\{light_dark_rgb(a.code_ink(a.lime),b.code_ink(b.lime))}",
    "--vscode-token-variable:\{light_dark_rgb(a.code_ink(a.warm),b.code_ink(b.warm))}",
    "--vscode-token-type:\{light_dark_rgb(a.code_ink(a.cool),b.code_ink(b.cool))}",
    "--vscode-token-string-escape:var(--mc-brand-fg)",
    "--vscode-token-invalid:var(--mc-bad-fg)",
    "--vscode-token-regexp:var(--mc-brand-fg)",
    "--vscode-token-punctuation:var(--rui-foreground)",
    "--vscode-editor-foreground:var(--rui-foreground)",
    "--vscode-editor-background:var(--mc-code-bg)",
    "--vscode-editorLineNumber-foreground:var(--rui-muted-foreground)",
    "--rui-card-foreground:var(--rui-foreground)",
    "--rui-popover-foreground:var(--rui-foreground)",
    "--rui-sidebar-foreground:var(--rui-foreground)",
    "--rui-sidebar-border:var(--rui-border)",
    "--rui-secondary-foreground:var(--rui-foreground)",
    "--rui-accent-foreground:var(--rui-foreground)",
    "--rui-ghost-hover-bg:var(--rui-accent)",
    "--rui-outline-hover-bg:var(--rui-accent)",
    "--mc-diagram-filter:\{if high { "contrast(1.25)" } else { "none" }}",
    "--mc-focus-width:\{if high { "3px" } else { "2px" }}",
  ].join(";")
}

///|
fn scheme_styles(scheme : ColorScheme) -> String {
  let key = scheme.stored()
  let root = ".mc-shell-root[data-scheme=\"\{key}\"]"
  let tile = ".mc-swatch[data-palette=\"\{key}\"]"
  let high = scheme_colors(scheme, true)
  let rule = (mode : String) => {
    let attr = "[data-contrast=\"\{mode}\"]"
    "\{root}\{attr},.mc-shell-root\{attr} \{tile}{\{high}}"
  }
  "\{root},\{tile}{\{scheme_colors(scheme,false)}}" +
  rule("high") +
  "@media(prefers-contrast:more){" +
  rule("system") +
  "}"
}
