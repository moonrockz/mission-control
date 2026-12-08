// Pure document reading-time estimation, speech-script extraction, voice
// curation, and reader controls shared by Review and Knowledge Base views.
// Zero `extern "js"`.

///|
/// LocalStorage key for the per-section reading time toggle.
pub let section_reading_time_key : String = "mission-control-section-reading-time"

///|
/// LocalStorage key for the voice narration master preference.
pub let voice_narration_key : String = "mission-control-voice-narration"

///|
/// LocalStorage key for the preferred speech playback rate.
pub let speech_rate_key : String = "mission-control-speech-rate"

///|
/// LocalStorage key for the preferred browser speech voice URI.
pub let voice_choice_key : String = "mission-control-voice-choice"

///|
/// DOM element ID for the document reader's primary Listen / Stop toggle button
/// so stopping from the playback bar restores keyboard focus predictably.
pub let reader_listen_button_id : String = "mc-reader-listen-btn"

///|
/// DOM element ID for the Settings → Reading & Narration "Test Voice" button
/// so stopping a voice preview restores keyboard focus predictably.
pub let settings_test_voice_button_id : String = "mc-settings-test-voice-btn"

///|
/// Raised when a browser speech voice URI breaks its format rules.
#derive(Eq, Debug)
pub suberror VoiceUriError {
  Empty
  ContainsControlChar(String)
}

///|
pub extend VoiceUriError with Eq::{equal, not_equal}

///|
pub extend VoiceUriError with @debug.Debug::{to_repr}

///|
/// Validated non-empty browser speech voice URI without control characters.
#derive(Eq, Debug)
pub struct VoiceUri {
  priv text : String
}

///|
pub extend VoiceUri with Eq::{equal, not_equal}

///|
pub extend VoiceUri with @debug.Debug::{to_repr}

///|
fn has_uri_control_char(text : String) -> Bool {
  text.iter().any(c => c < ' ' || c == '\u{7f}')
}

///|
/// Parses a trimmed voice URI, rejecting empty text or control characters.
pub fn VoiceUri::VoiceUri(text : String) -> VoiceUri raise VoiceUriError {
  let trimmed = text.trim().to_owned()
  guard !trimmed.is_empty() else { raise Empty }
  guard !has_uri_control_char(trimmed) else {
    raise ContainsControlChar(trimmed)
  }
  { text: trimmed, }
}

///|
/// Returns the validated voice URI string.
pub fn VoiceUri::as_str(self : VoiceUri) -> String {
  self.text
}

///|
/// Normalized BCP-47 language tag (for example `"en-US"` or `"en"`), or empty
/// when unknown/unrecognized.
#derive(Eq, Debug)
pub struct LanguageTag {
  priv text : String
}

///|
pub extend LanguageTag with Eq::{equal, not_equal}

///|
pub extend LanguageTag with @debug.Debug::{to_repr}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ascii_alnum(ch : Char) -> Bool {
  is_ascii_alpha(ch) || is_ascii_digit(ch)
}

///|
fn is_privateuse_subtags(parts : Array[String], start : Int32) -> Bool {
  guard start < parts.length() else { return false }
  let lead = parts[start]
  guard lead.length() == 1 && (lead == "x" || lead == "X") else { return false }
  guard start + 1 < parts.length() else { return false }
  for i = start + 1; i < parts.length(); i = i + 1 {
    let seg = parts[i]
    guard seg.length() >= 1 &&
      seg.length() <= 8 &&
      seg.iter().all(is_ascii_alnum) else {
      return false
    }
  }
  true
}

///|
/// RFC 5646 §2.1 grandfathered tags (matched case-insensitively).
fn is_grandfathered_bcp47_tag(lower : String) -> Bool {
  match lower {
    "en-gb-oed"
    | "i-ami"
    | "i-bnn"
    | "i-default"
    | "i-enochian"
    | "i-hak"
    | "i-klingon"
    | "i-lux"
    | "i-mingo"
    | "i-navajo"
    | "i-pwn"
    | "i-tao"
    | "i-tay"
    | "i-tsu"
    | "sgn-be-fr"
    | "sgn-be-nl"
    | "sgn-ch-de"
    | "art-lojban"
    | "cel-gaulish"
    | "no-bok"
    | "no-nyn"
    | "zh-guoyu"
    | "zh-hakka"
    | "zh-min"
    | "zh-min-nan"
    | "zh-xiang" => true
    _ => false
  }
}

///|
/// Validation error returned by `LanguageTag::LanguageTag`.
#derive(Eq, Debug)
pub(all) suberror LanguageTagError {
  EmptyTag
  InvalidSyntax(String)
  DuplicateVariant(String)
  DuplicateExtensionSingleton(String)
}

///|
pub extend LanguageTagError with Eq::{equal, not_equal}

///|
pub extend LanguageTagError with @debug.Debug::{to_repr}

///|
/// Validates RFC 5646 §2.1 / §2.2.9 language-tag syntax (including
/// grandfathered tags, privateuse tags, and O(1) duplicate variant/singleton
/// rejection) without an artificial overall tag-length cap. Does not perform
/// IANA Language Subtag Registry membership lookup.
pub fn LanguageTag::LanguageTag(
  raw : String,
) -> LanguageTag raise LanguageTagError {
  let clean = raw.trim().to_owned().replace_all(old="_", new="-")
  if clean.is_empty() {
    raise EmptyTag
  }
  if is_grandfathered_bcp47_tag(clean.to_lower()) {
    return { text: clean, }
  }
  let parts : Array[String] = clean.split("-").map(p => p.to_owned()).collect()
  let n = parts.length()
  if n == 0 {
    raise EmptyTag
  }
  // RFC 5646 §2.1 privateuse tag: x-subtag(-subtag)*
  if parts[0].length() == 1 && (parts[0] == "x" || parts[0] == "X") {
    if is_privateuse_subtags(parts, 0) {
      return { text: clean, }
    } else {
      raise InvalidSyntax(clean)
    }
  }
  // RFC 5646 §2.1 langtag: language ["-" script] ["-" region] *("-" variant) *("-" extension) ["-" privateuse]
  let primary = parts[0]
  if !(primary.length() >= 2 &&
    primary.length() <= 8 &&
    primary.iter().all(is_ascii_alpha)) {
    raise InvalidSyntax(clean)
  }
  let mut idx = 1
  // Optional extlang (up to 3 subtags of 3ALPHA, only after 2*3ALPHA primary)
  if primary.length() <= 3 {
    let mut ext_count = 0
    while idx < n &&
          ext_count < 3 &&
          parts[idx].length() == 3 &&
          parts[idx].iter().all(is_ascii_alpha) {
      idx = idx + 1
      ext_count = ext_count + 1
    }
  }
  // Optional script: 4ALPHA
  if idx < n &&
    parts[idx].length() == 4 &&
    parts[idx].iter().all(is_ascii_alpha) {
    idx = idx + 1
  }
  // Optional region: 2ALPHA / 3DIGIT
  if idx < n &&
    (
      (parts[idx].length() == 2 && parts[idx].iter().all(is_ascii_alpha)) ||
      (parts[idx].length() == 3 && parts[idx].iter().all(is_ascii_digit))
    ) {
    idx = idx + 1
  }
  // Zero or more unique variants (RFC 5646 §2.2.9): 5*8alphanum / (DIGIT 3alphanum)
  let seen_variants : Map[String, Unit] = Map([])
  while idx < n {
    let seg = parts[idx]
    let chars = seg.to_array()
    let is_var = (
        seg.length() >= 5 && seg.length() <= 8 && seg.iter().all(is_ascii_alnum)
      ) ||
      (
        chars.length() == 4 &&
        is_ascii_digit(chars[0]) &&
        seg.iter().all(is_ascii_alnum)
      )
    if is_var {
      let lower_var = seg.to_lower()
      if seen_variants.contains(lower_var) {
        raise DuplicateVariant(seg)
      }
      seen_variants[lower_var] = ()
      idx = idx + 1
    } else {
      break
    }
  }
  // Zero or more extensions: singleton (!x/!X) 1*("-" 2*8alphanum)
  let seen_singletons : Map[String, Unit] = Map([])
  while idx < n {
    let seg = parts[idx]
    let lower = seg.to_lower()
    if seg.length() == 1 && is_ascii_alnum(seg.to_array()[0]) && lower != "x" {
      if seen_singletons.contains(lower) {
        raise DuplicateExtensionSingleton(seg)
      }
      seen_singletons[lower] = ()
      idx = idx + 1
      let mut ext_parts = 0
      while idx < n {
        let sub = parts[idx]
        if sub.length() >= 2 &&
          sub.length() <= 8 &&
          sub.iter().all(is_ascii_alnum) {
          idx = idx + 1
          ext_parts = ext_parts + 1
        } else {
          break
        }
      }
      if ext_parts < 1 {
        raise InvalidSyntax(clean)
      }
    } else {
      break
    }
  }
  // Optional trailing privateuse
  if idx < n && !is_privateuse_subtags(parts, idx) {
    raise InvalidSyntax(clean)
  }
  { text: clean, }
}

///|
/// Unknown/unspecified language tag.
pub fn LanguageTag::unknown() -> LanguageTag {
  { text: "", }
}

///|
/// Parses a raw language tag string, replacing `_` with `-` and validating
/// BCP-47 subtag syntax. Unrecognized values become `LanguageTag::unknown()`.
pub fn LanguageTag::of_raw(raw : String) -> LanguageTag {
  LanguageTag(raw) catch {
    _ => LanguageTag::unknown()
  }
}

///|
/// Default English language tag (`"en"`).
pub fn LanguageTag::default() -> LanguageTag {
  { text: "en", }
}

///|
/// Returns the normalized language tag string.
pub fn LanguageTag::as_str(self : LanguageTag) -> String {
  self.text
}

///|
/// Returns `true` when the language tag is unknown/empty.
pub fn LanguageTag::is_empty(self : LanguageTag) -> Bool {
  self.text.is_empty()
}

///|
/// Returns the lowercase primary language subtag (for example `"en-US"` -> `"en"`).
pub fn LanguageTag::primary(self : LanguageTag) -> String {
  let lower = self.text.to_lower()
  if lower.is_empty() {
    return ""
  }
  let buf = StringBuilder()
  for ch in lower {
    if ch == '-' {
      break
    }
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
/// Returns `true` when two language tags match case-insensitively.
pub fn LanguageTag::matches_exact(
  self : LanguageTag,
  other : LanguageTag,
) -> Bool {
  !self.text.is_empty() && self.text.to_lower() == other.text.to_lower()
}

///|
/// Validated non-empty document identity key for speech scripts and active
/// narration lookup.
#derive(Eq, Debug)
pub struct DocumentKey {
  priv text : String
}

///|
pub extend DocumentKey with Eq::{equal, not_equal}

///|
pub extend DocumentKey with @debug.Debug::{to_repr}

///|
/// Builds a non-empty `DocumentKey` from raw text, falling back to `"document"`.
pub fn DocumentKey::of_raw(raw : String) -> DocumentKey {
  let trimmed = raw.trim().to_owned()
  { text: if trimmed.is_empty() { "document" } else { trimmed }, }
}

///|
/// Returns the document key string.
pub fn DocumentKey::as_str(self : DocumentKey) -> String {
  self.text
}

///|
/// Typed non-fatal speech synthesis failure carrying a diagnostic code.
#derive(Eq, Debug)
pub(all) enum SpeechFailure {
  Unsupported
  InitFailed
  NotAllowed
  SynthesisUnavailable
  VoiceUnavailable
  AudioHardware
  AudioBusy
  StartTimeout
  CompletionTimeout
  StartException
  BrowserError(String)
}

///|
pub extend SpeechFailure with Eq::{equal, not_equal}

///|
pub extend SpeechFailure with @debug.Debug::{to_repr}

///|
/// Parses a raw browser or adapter error code into a typed `SpeechFailure`.
pub fn SpeechFailure::of_code(raw : String) -> SpeechFailure {
  let clean = raw.trim().to_owned().to_lower()
  match clean {
    "unsupported" => Unsupported
    "init-failed" => InitFailed
    "not-allowed" => NotAllowed
    "synthesis-unavailable" => SynthesisUnavailable
    "voice-unavailable" => VoiceUnavailable
    "audio-hardware" => AudioHardware
    "audio-busy" => AudioBusy
    "timeout" => StartTimeout
    "completion-timeout" => CompletionTimeout
    "start-failed" => StartException
    "" => BrowserError("unknown")
    other => BrowserError(other)
  }
}

///|
/// Returns the machine-readable diagnostic code of this speech failure.
pub fn SpeechFailure::code(self : SpeechFailure) -> String {
  match self {
    Unsupported => "unsupported"
    InitFailed => "init-failed"
    NotAllowed => "not-allowed"
    SynthesisUnavailable => "synthesis-unavailable"
    VoiceUnavailable => "voice-unavailable"
    AudioHardware => "audio-hardware"
    AudioBusy => "audio-busy"
    StartTimeout => "timeout"
    CompletionTimeout => "completion-timeout"
    StartException => "start-failed"
    BrowserError(code) => if code.is_empty() { "unknown" } else { code }
  }
}

///|
/// Returns the user-facing status notice for this failure, always naming its
/// diagnostic code.
pub fn SpeechFailure::message(self : SpeechFailure) -> String {
  let code = self.code()
  match self {
    Unsupported => "Voice narration is not supported in this browser (\{code})."
    InitFailed =>
      "Voice narration could not be initialized in this browser (\{code})."
    NotAllowed =>
      "Browser blocked audio playback. Click Listen again to allow speech (\{code})."
    SynthesisUnavailable | VoiceUnavailable =>
      "No speech synthesis voice is available on this system (\{code})."
    AudioHardware | AudioBusy =>
      "System audio output is unavailable or busy (\{code})."
    StartTimeout => "Voice narration did not start in this browser (\{code})."
    CompletionTimeout =>
      "Voice narration stalled before finishing in this browser (\{code})."
    StartException =>
      "Voice narration could not start in this browser (\{code})."
    BrowserError(_) =>
      "Voice narration stopped due to a browser speech error (\{code})."
  }
}

///|
/// Non-negative zero-based index of a Markdown section in a document.
#derive(Eq, Debug)
pub struct SectionIndex {
  priv value : Int32
}

///|
pub extend SectionIndex with Eq::{equal, not_equal}

///|
pub extend SectionIndex with @debug.Debug::{to_repr}

///|
/// Zero section index (`0`).
pub fn SectionIndex::zero() -> SectionIndex {
  { value: 0, }
}

///|
/// Builds a `SectionIndex`, clamping negative integers to zero.
pub fn SectionIndex::of_non_negative(value : Int32) -> SectionIndex {
  { value: if value < 0 { 0 } else { value }, }
}

///|
/// Returns the integer value of this section index.
pub fn SectionIndex::as_int(self : SectionIndex) -> Int32 {
  self.value
}

///|
/// Direction for stepping between spoken document sections.
#derive(Eq, Debug)
pub(all) enum SectionStep {
  Previous
  Next
}

///|
pub extend SectionStep with Eq::{equal, not_equal}

///|
pub extend SectionStep with @debug.Debug::{to_repr}

///|
/// Whether section cards and headings display per-section reading time badges.
#derive(Eq, Debug)
pub(all) enum SectionReadingTime {
  Hidden
  Shown
}

///|
pub extend SectionReadingTime with Eq::{equal, not_equal}

///|
pub extend SectionReadingTime with @debug.Debug::{to_repr}

///|
/// Default visibility for per-section reading time badges (`Hidden`).
pub fn SectionReadingTime::default() -> SectionReadingTime {
  Hidden
}

///|
/// Parses a stored browser preference value into `SectionReadingTime`.
pub fn SectionReadingTime::of_stored(text : String) -> SectionReadingTime {
  match text {
    "shown" => Shown
    _ => Hidden
  }
}

///|
/// Serializes `SectionReadingTime` for `localStorage`.
pub fn SectionReadingTime::stored(self : SectionReadingTime) -> String {
  match self {
    Hidden => "hidden"
    Shown => "shown"
  }
}

///|
/// Returns the opposite visibility state.
pub fn SectionReadingTime::other(
  self : SectionReadingTime,
) -> SectionReadingTime {
  match self {
    Hidden => Shown
    Shown => Hidden
  }
}

///|
/// Returns `true` when per-section reading times are shown.
pub fn SectionReadingTime::is_shown(self : SectionReadingTime) -> Bool {
  self is Shown
}

///|
/// Human-readable label for settings buttons.
pub fn SectionReadingTime::label(self : SectionReadingTime) -> String {
  match self {
    Hidden => "Off"
    Shown => "On"
  }
}

///|
/// Master preference controlling whether voice narration controls are enabled.
#derive(Eq, Debug)
pub(all) enum VoiceNarration {
  Enabled
  Disabled
}

///|
pub extend VoiceNarration with Eq::{equal, not_equal}

///|
pub extend VoiceNarration with @debug.Debug::{to_repr}

///|
/// Default preference for voice narration (`Enabled`).
pub fn VoiceNarration::default() -> VoiceNarration {
  Enabled
}

///|
/// Parses a stored browser preference value into `VoiceNarration`.
pub fn VoiceNarration::of_stored(text : String) -> VoiceNarration {
  match text {
    "disabled" => Disabled
    _ => Enabled
  }
}

///|
/// Serializes `VoiceNarration` for `localStorage`.
pub fn VoiceNarration::stored(self : VoiceNarration) -> String {
  match self {
    Enabled => "enabled"
    Disabled => "disabled"
  }
}

///|
/// Returns the opposite voice narration preference.
pub fn VoiceNarration::other(self : VoiceNarration) -> VoiceNarration {
  match self {
    Enabled => Disabled
    Disabled => Enabled
  }
}

///|
/// Returns `true` when voice narration is enabled.
pub fn VoiceNarration::is_enabled(self : VoiceNarration) -> Bool {
  self is Enabled
}

///|
/// Human-readable label for settings buttons.
pub fn VoiceNarration::label(self : VoiceNarration) -> String {
  match self {
    Enabled => "Enabled"
    Disabled => "Off"
  }
}

///|
/// Closed set of playback speeds supported by voice narration.
#derive(Eq, Debug)
pub(all) enum SpeechRate {
  Rate075
  Rate100
  Rate125
  Rate150
  Rate175
  Rate200
}

///|
pub extend SpeechRate with Eq::{equal, not_equal}

///|
pub extend SpeechRate with @debug.Debug::{to_repr}

///|
/// Default playback speed (`1x`).
pub fn SpeechRate::default() -> SpeechRate {
  Rate100
}

///|
/// All supported playback speeds in ascending order.
pub fn SpeechRate::all() -> ReadOnlyArray[SpeechRate] {
  [Rate075, Rate100, Rate125, Rate150, Rate175, Rate200]
}

///|
/// Parses a stored browser preference value into `SpeechRate`.
pub fn SpeechRate::of_stored(text : String) -> SpeechRate {
  match text {
    "0.75" => Rate075
    "1.25" => Rate125
    "1.5" => Rate150
    "1.75" => Rate175
    "2" => Rate200
    _ => Rate100
  }
}

///|
/// Serializes `SpeechRate` for `localStorage`.
pub fn SpeechRate::stored(self : SpeechRate) -> String {
  match self {
    Rate075 => "0.75"
    Rate100 => "1"
    Rate125 => "1.25"
    Rate150 => "1.5"
    Rate175 => "1.75"
    Rate200 => "2"
  }
}

///|
/// Numeric playback multiplier passed to `SpeechSynthesisUtterance.rate`.
pub fn SpeechRate::factor(self : SpeechRate) -> Double {
  match self {
    Rate075 => 0.75
    Rate100 => 1.0
    Rate125 => 1.25
    Rate150 => 1.5
    Rate175 => 1.75
    Rate200 => 2.0
  }
}

///|
/// Compact label for buttons and player controls.
pub fn SpeechRate::label(self : SpeechRate) -> String {
  match self {
    Rate075 => "0.75x"
    Rate100 => "1x"
    Rate125 => "1.25x"
    Rate150 => "1.5x"
    Rate175 => "1.75x"
    Rate200 => "2x"
  }
}

///|
/// Cycles to the next playback speed.
pub fn SpeechRate::next(self : SpeechRate) -> SpeechRate {
  match self {
    Rate075 => Rate100
    Rate100 => Rate125
    Rate125 => Rate150
    Rate150 => Rate175
    Rate175 => Rate200
    Rate200 => Rate075
  }
}

///|
/// Browser voice selection preference.
#derive(Eq, Debug)
pub(all) enum VoiceChoice {
  SystemDefault
  NamedVoice(VoiceUri)
}

///|
pub extend VoiceChoice with Eq::{equal, not_equal}

///|
pub extend VoiceChoice with @debug.Debug::{to_repr}

///|
/// Default browser voice preference (`SystemDefault`).
pub fn VoiceChoice::default() -> VoiceChoice {
  SystemDefault
}

///|
/// Parses a stored browser preference value into `VoiceChoice`.
/// Invalid or empty stored strings fall back to `SystemDefault`.
pub fn VoiceChoice::of_stored(text : String) -> VoiceChoice {
  let uri = VoiceUri(text) catch { _ => return SystemDefault }
  NamedVoice(uri)
}

///|
/// Serializes `VoiceChoice` for `localStorage`.
pub fn VoiceChoice::stored(self : VoiceChoice) -> String {
  match self {
    SystemDefault => ""
    NamedVoice(uri) => uri.as_str()
  }
}

///|
/// One browser speech synthesis voice reported by `speechSynthesis.getVoices()`.
#derive(Eq, Debug)
pub struct SpeechVoiceInfo {
  priv uri : VoiceUri
  priv name : String
  priv lang : LanguageTag
  priv is_default : Bool
}

///|
pub extend SpeechVoiceInfo with Eq::{equal, not_equal}

///|
pub extend SpeechVoiceInfo with @debug.Debug::{to_repr}

///|
/// Parses raw browser voice fields into a validated `SpeechVoiceInfo`, or
/// `None` if the URI or display name is invalid.
pub fn SpeechVoiceInfo::of_raw(
  uri~ : String,
  name~ : String,
  lang~ : String,
  is_default~ : Bool,
) -> SpeechVoiceInfo? {
  let parsed_uri = VoiceUri(uri) catch { _ => return None }
  let trimmed_name = name.trim().to_owned()
  guard !trimmed_name.is_empty() else { return None }
  Some({
    uri: parsed_uri,
    name: trimmed_name,
    lang: LanguageTag::of_raw(lang),
    is_default,
  })
}

///|
/// Returns the validated voice URI.
pub fn SpeechVoiceInfo::uri(self : SpeechVoiceInfo) -> VoiceUri {
  self.uri
}

///|
/// Returns the display name of the voice.
pub fn SpeechVoiceInfo::name(self : SpeechVoiceInfo) -> String {
  self.name
}

///|
/// Returns the normalized language tag of the voice.
pub fn SpeechVoiceInfo::lang(self : SpeechVoiceInfo) -> LanguageTag {
  self.lang
}

///|
/// Returns `true` when the browser marks this voice as the default voice.
pub fn SpeechVoiceInfo::is_default(self : SpeechVoiceInfo) -> Bool {
  self.is_default
}

///|
/// Returns `true` when the voice name denotes an `espeak-ng` variant (`+suffix`).
pub fn SpeechVoiceInfo::is_variant(self : SpeechVoiceInfo) -> Bool {
  self.name.contains("+")
}

///|
/// Deduplicates, filters, and ranks a browser speech voice list so large OS
/// catalogs (such as Linux `espeak-ng`) stay fast while always keeping the
/// default voice, the saved voice, and all base (non-variant) voices.
pub fn curate_speech_voices(
  raw : ReadOnlyArray[SpeechVoiceInfo],
  browser_lang~ : LanguageTag,
  saved~ : VoiceChoice,
  max_pref_variants~ : Int32 = 40,
) -> ReadOnlyArray[SpeechVoiceInfo] {
  let index_by_uri : Map[String, Int32] = Map([])
  let unique : Array[SpeechVoiceInfo] = []
  for v in raw {
    let key = v.uri.as_str()
    match index_by_uri.get(key) {
      Some(idx) =>
        if v.is_default && !unique[idx].is_default {
          unique[idx] = { ..unique[idx], is_default: true, }
        }
      None => {
        index_by_uri[key] = unique.length()
        unique.push(v)
      }
    }
  }
  let saved_uri : VoiceUri? = match saved {
    NamedVoice(u) => Some(u)
    SystemDefault => None
  }
  let pref_primary = browser_lang.primary()
  let curated : Array[SpeechVoiceInfo] = if unique.length() > 250 {
    let out : Array[SpeechVoiceInfo] = []
    let mut pref_variants = 0
    for v in unique {
      let is_saved = saved_uri == Some(v.uri)
      let same_primary = !pref_primary.is_empty() &&
        v.lang.primary() == pref_primary
      if v.is_default || is_saved || !v.is_variant() {
        out.push(v)
      } else if same_primary && pref_variants < max_pref_variants {
        pref_variants = pref_variants + 1
        out.push(v)
      }
    }
    out
  } else {
    unique
  }
  let rank = (v : SpeechVoiceInfo) => {
    let is_saved = saved_uri == Some(v.uri)
    let exact = v.lang.matches_exact(browser_lang)
    let same_primary = !pref_primary.is_empty() &&
      v.lang.primary() == pref_primary
    let is_var = v.is_variant()
    if v.is_default {
      0
    } else if is_saved {
      1
    } else if exact && !is_var {
      2
    } else if same_primary && !is_var {
      3
    } else if exact && is_var {
      4
    } else if same_primary && is_var {
      5
    } else if !is_var {
      6
    } else {
      7
    }
  }
  curated.sort_by((a, b) => {
    let dr = rank(a).compare(rank(b))
    if dr != 0 {
      dr
    } else {
      a.name.to_lower().lexical_compare(b.name.to_lower())
    }
  })
  ReadOnlyArray::from_array(curated)
}

///|
/// Language scope filter for the Settings voice picker.
#derive(Eq, Debug)
pub(all) enum VoiceLangFilter {
  /// Show voices matching the browser's primary language first.
  PreferredLanguage
  /// Show voices across all languages.
  AllLanguages
}

///|
pub extend VoiceLangFilter with Eq::{equal, not_equal}

///|
pub extend VoiceLangFilter with @debug.Debug::{to_repr}

///|
/// Filters and caps `voices` for fast rendering in Settings, returning
/// `(visible_voices, total_matching_count)`. Always retains a matching selected voice.
pub fn filter_speech_voices(
  voices : ReadOnlyArray[SpeechVoiceInfo],
  browser_lang~ : LanguageTag,
  lang_filter~ : VoiceLangFilter,
  query~ : String,
  selected~ : VoiceChoice,
  limit~ : Int32 = 60,
) -> (ReadOnlyArray[SpeechVoiceInfo], Int32) {
  let pref = browser_lang.primary()
  let q = query.trim().to_owned().to_lower()
  let has_pref_match = !pref.is_empty() &&
    voices.iter().any(v => v.lang.primary() == pref)
  let apply_pref = lang_filter is PreferredLanguage &&
    q.is_empty() &&
    has_pref_match
  let selected_uri : VoiceUri? = match selected {
    NamedVoice(uri) => Some(uri)
    SystemDefault => None
  }
  let matched : Array[SpeechVoiceInfo] = []
  for v in voices {
    let is_selected = selected_uri == Some(v.uri)
    if apply_pref && !is_selected && v.lang.primary() != pref {
      continue
    }
    if !q.is_empty() {
      let ok = v.name.to_lower().contains(q) ||
        v.lang.as_str().to_lower().contains(q) ||
        v.uri.as_str().to_lower().contains(q)
      if !ok {
        continue
      }
    }
    matched.push(v)
  }
  let total = matched.length()
  let cap = if limit < 1 { 1 } else { limit }
  if total <= cap {
    (ReadOnlyArray::from_array(matched), total)
  } else {
    let visible : Array[SpeechVoiceInfo] = []
    for i = 0; i < cap; i = i + 1 {
      visible.push(matched[i])
    }
    if selected_uri is Some(uri) && !visible.iter().any(v => v.uri == uri) {
      match matched.iter().find_first(v => v.uri == uri) {
        Some(sel) => visible[visible.length() - 1] = sel
        None => ()
      }
    }
    (ReadOnlyArray::from_array(visible), total)
  }
}

///|
/// Non-negative reading duration stored in exact tenths of a second so section
/// sums never accumulate premature per-section rounding drift.
#derive(Eq, Debug)
pub struct ReadingDuration {
  priv tenths : Int32
}

///|
pub extend ReadingDuration with Eq::{equal, not_equal}

///|
pub extend ReadingDuration with @debug.Debug::{to_repr}

///|
/// Saturates a non-negative `Int64` into `[0, Int32::max_value()]`.
fn clamp_non_negative_i32(v : Int64) -> Int32 {
  if v <= 0L {
    0
  } else if v > 2147483647L {
    2147483647
  } else {
    v.to_int()
  }
}

///|
/// Zero reading duration.
pub fn ReadingDuration::zero() -> ReadingDuration {
  { tenths: 0, }
}

///|
/// Constructs a `ReadingDuration` from tenths of a second, clamping negative
/// values to zero.
pub fn ReadingDuration::of_tenths(tenths : Int32) -> ReadingDuration {
  { tenths: if tenths < 0 { 0 } else { tenths }, }
}

///|
/// Constructs a `ReadingDuration` from whole seconds, clamping negative values
/// to zero and saturating on overflow.
pub fn ReadingDuration::of_seconds(secs : Int32) -> ReadingDuration {
  if secs <= 0 {
    { tenths: 0, }
  } else {
    { tenths: clamp_non_negative_i32(secs.to_int64() * 10L), }
  }
}

///|
/// Returns the exact duration in tenths of a second.
pub fn ReadingDuration::tenths(self : ReadingDuration) -> Int32 {
  self.tenths
}

///|
/// Returns the duration rounded to whole seconds (at least 1s for any non-zero
/// duration).
pub fn ReadingDuration::seconds(self : ReadingDuration) -> Int32 {
  if self.tenths <= 0 {
    0
  } else {
    let rounded = clamp_non_negative_i32((self.tenths.to_int64() + 5L) / 10L)
    if rounded < 1 {
      1
    } else {
      rounded
    }
  }
}

///|
/// Adds two reading durations with overflow saturation.
pub fn ReadingDuration::add(
  self : ReadingDuration,
  other : ReadingDuration,
) -> ReadingDuration {
  {
    tenths: clamp_non_negative_i32(
      self.tenths.to_int64() + other.tenths.to_int64(),
    ),
  }
}

///|
/// Returns the rounded whole minutes (`0` for durations `< 60` s,
/// otherwise `(tenths + 300) / 600`).
pub fn ReadingDuration::rounded_minutes(self : ReadingDuration) -> Int32 {
  if self.tenths < 600 {
    0
  } else {
    clamp_non_negative_i32((self.tenths.to_int64() + 300L) / 600L)
  }
}

///|
/// Compact badge label for a section (`"< 1 min"`, `"2 min"`, or `""` when zero).
pub fn ReadingDuration::section_label(self : ReadingDuration) -> String {
  if self.tenths <= 0 {
    ""
  } else if self.tenths < 600 {
    "< 1 min"
  } else {
    "\{self.rounded_minutes()} min"
  }
}

///|
/// Document header label (`"< 1 min read"`, `"4 min read"`).
pub fn ReadingDuration::document_label(self : ReadingDuration) -> String {
  if self.tenths < 600 {
    "< 1 min read"
  } else {
    "\{self.rounded_minutes()} min read"
  }
}

///|
/// Monotonic browser speech playback session identifier used to discard stale
/// asynchronous `onend`/`onerror` callbacks.
#derive(Eq, Debug)
pub struct SpeechSessionId {
  priv value : Int32
}

///|
pub extend SpeechSessionId with Eq::{equal, not_equal}

///|
pub extend SpeechSessionId with @debug.Debug::{to_repr}

///|
/// Initial session identifier (`1`).
pub fn SpeechSessionId::initial() -> SpeechSessionId {
  { value: 1, }
}

///|
/// Advances to the next session identifier.
pub fn SpeechSessionId::next(self : SpeechSessionId) -> SpeechSessionId {
  { value: self.value + 1, }
}

///|
/// Returns the underlying positive session number.
pub fn SpeechSessionId::as_int(self : SpeechSessionId) -> Int32 {
  self.value
}

///|
/// Non-negative index into a `SpeechScript`'s chunk list.
#derive(Eq, Debug)
pub struct ChunkIndex {
  priv value : Int32
}

///|
pub extend ChunkIndex with Eq::{equal, not_equal}

///|
pub extend ChunkIndex with @debug.Debug::{to_repr}

///|
/// First chunk index (`0`).
pub fn ChunkIndex::zero() -> ChunkIndex {
  { value: 0, }
}

///|
/// Parses a non-negative integer into a `ChunkIndex`, returning `None` when
/// negative.
pub fn ChunkIndex::of_int(raw : Int32) -> ChunkIndex? {
  if raw >= 0 {
    Some({ value: raw, })
  } else {
    None
  }
}

///|
/// Checked advancement to the next chunk index, returning `None` on `Int32`
/// overflow so a `ChunkIndex` can never become negative.
pub fn ChunkIndex::next(self : ChunkIndex) -> ChunkIndex? {
  if self.value < 2147483647 {
    Some({ value: self.value + 1, })
  } else {
    None
  }
}

///|
/// Returns the underlying zero-based chunk index.
pub fn ChunkIndex::as_int(self : ChunkIndex) -> Int32 {
  self.value
}

///|
/// Reading-time breakdown for one Markdown section.
#derive(Eq, Debug)
pub struct SectionEstimate {
  priv index : SectionIndex
  priv title : String
  priv title_line : Int32?
  priv has_heading : Bool
  priv words : Int32
  priv code_words : Int32
  priv diagrams : Int32
  priv duration : ReadingDuration
}

///|
pub extend SectionEstimate with Eq::{equal, not_equal}

///|
pub extend SectionEstimate with @debug.Debug::{to_repr}

///|
/// Zero-based index of this section in the document.
pub fn SectionEstimate::index(self : SectionEstimate) -> SectionIndex {
  self.index
}

///|
/// Heading title of this section.
pub fn SectionEstimate::title(self : SectionEstimate) -> String {
  self.title
}

///|
/// Zero-based line index of the `##` heading line inside the parsed body, or
/// `None` for an implicit overview section.
pub fn SectionEstimate::title_line(self : SectionEstimate) -> Int32? {
  self.title_line
}

///|
/// Returns `true` when this section opened with a `##` heading line.
pub fn SectionEstimate::has_heading(self : SectionEstimate) -> Bool {
  self.has_heading
}

///|
/// Prose word count in this section.
pub fn SectionEstimate::words(self : SectionEstimate) -> Int32 {
  self.words
}

///|
/// Fenced code word count in this section.
pub fn SectionEstimate::code_words(self : SectionEstimate) -> Int32 {
  self.code_words
}

///|
/// Number of fenced diagrams in this section.
pub fn SectionEstimate::diagrams(self : SectionEstimate) -> Int32 {
  self.diagrams
}

///|
/// Estimated reading duration of this section.
pub fn SectionEstimate::duration(self : SectionEstimate) -> ReadingDuration {
  self.duration
}

///|
/// Reading-time breakdown for a complete Markdown document.
#derive(Eq, Debug)
pub struct DocumentEstimate {
  priv words : Int32
  priv code_words : Int32
  priv diagrams : Int32
  priv duration : ReadingDuration
  priv sections : ReadOnlyArray[SectionEstimate]
}

///|
pub extend DocumentEstimate with Eq::{equal, not_equal}

///|
pub extend DocumentEstimate with @debug.Debug::{to_repr}

///|
/// Total prose word count in the document.
pub fn DocumentEstimate::words(self : DocumentEstimate) -> Int32 {
  self.words
}

///|
/// Total fenced code word count in the document.
pub fn DocumentEstimate::code_words(self : DocumentEstimate) -> Int32 {
  self.code_words
}

///|
/// Total fenced diagram count in the document.
pub fn DocumentEstimate::diagrams(self : DocumentEstimate) -> Int32 {
  self.diagrams
}

///|
/// Total estimated reading duration of the document (exact sum of sections).
pub fn DocumentEstimate::duration(self : DocumentEstimate) -> ReadingDuration {
  self.duration
}

///|
/// Per-section reading estimates in document order.
pub fn DocumentEstimate::sections(
  self : DocumentEstimate,
) -> ReadOnlyArray[SectionEstimate] {
  self.sections
}

///|
/// Returns the combined duration of all OpenSpec requirements sections in this
/// document so Structured requirement headers agree with the document total.
pub fn DocumentEstimate::requirements_duration(
  self : DocumentEstimate,
) -> ReadingDuration {
  let mut total = ReadingDuration::zero()
  for sec in self.sections {
    if is_requirements_section_heading(sec.title) {
      total = total.add(sec.duration)
    }
  }
  total
}

///|
/// Returns the section indices of all OpenSpec requirements sections in order.
pub fn DocumentEstimate::requirements_sections(
  self : DocumentEstimate,
) -> ReadOnlyArray[SectionIndex] {
  let out : Array[SectionIndex] = []
  for sec in self.sections {
    if is_requirements_section_heading(sec.title) {
      out.push(sec.index)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Detailed tooltip summary of the document word, code, and diagram counts.
pub fn DocumentEstimate::detail_tooltip(self : DocumentEstimate) -> String {
  let parts : Array[String] = []
  let word_label = if self.words == 1 {
    "1 word"
  } else {
    "\{self.words} words"
  }
  parts.push(word_label)
  if self.code_words > 0 {
    let cw = if self.code_words == 1 {
      "1 code word"
    } else {
      "\{self.code_words} code words"
    }
    parts.push(cw)
  }
  if self.diagrams > 0 {
    let dl = if self.diagrams == 1 {
      "1 diagram"
    } else {
      "\{self.diagrams} diagrams"
    }
    parts.push(dl)
  }
  parts.join(" · ")
}

///|
/// Counts whitespace-delimited words containing at least one letter or digit
/// across ASCII and Unicode whitespace (`White_Space` / `Z*`) and Unicode word
/// categories.
fn count_words(text : String) -> Int32 {
  let mut count = 0
  let mut in_word = false
  let mut has_word_char = false
  for ch in text {
    if is_unicode_whitespace(ch) {
      if in_word && has_word_char {
        count = count + 1
      }
      in_word = false
      has_word_char = false
    } else {
      in_word = true
      if is_unicode_word_char(ch) {
        has_word_char = true
      }
    }
  }
  if in_word && has_word_char {
    count = count + 1
  }
  count
}

///|
/// Strips HTML comments (`<!-- ... -->`) and inline HTML tags (`<em>`,
/// `<span ...>`, `<br>`, etc.) in strictly linear O(N) time while preserving
/// non-tag `<` comparisons.
fn strip_inline_html(text : String) -> String {
  let chars = text.to_array()
  let n = chars.length()
  if n == 0 {
    return ""
  }
  let (next_gt, next_dq, next_sq) = precompute_html_tables(chars)
  let next_ce : Array[Int32] = Array::make(n, -1)
  let mut last_ce = -1
  for k = n - 1; k >= 0; k = k - 1 {
    if k + 2 < n &&
      chars[k] == '-' &&
      chars[k + 1] == '-' &&
      chars[k + 2] == '>' {
      last_ce = k
    }
    next_ce[k] = last_ce
  }
  let buf = StringBuilder()
  let mut tag_fail_until = -1
  let mut i = 0
  while i < n {
    if i + 3 < n &&
      chars[i] == '<' &&
      chars[i + 1] == '!' &&
      chars[i + 2] == '-' &&
      chars[i + 3] == '-' {
      let ce = if i + 4 < n { next_ce[i + 4] } else { -1 }
      if ce >= 0 {
        i = ce + 3
        buf.write_char(' ')
        continue
      } else {
        break
      }
    }
    if chars[i] == '<' && i > tag_fail_until {
      match scan_html_tag(chars, i, n, next_gt, next_dq, next_sq) {
        Ok((gt, is_break)) => {
          if is_break {
            buf.write_char(' ')
          }
          i = gt + 1
          continue
        }
        Err(until) => if until > tag_fail_until { tag_fail_until = until }
      }
    }
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
/// Returns `true` when `ch` is a word character for CommonMark intraword
/// underscore suppression (backed by full Unicode `P*`/`S*`/`Z*`/`Cc`/`Cf`
/// category tables in `unicode_categories.mbt`).
fn is_underscore_word_char(ch : Char) -> Bool {
  is_unicode_word_char(ch)
}

///|
/// Strips unprotected `[label](url)` links and `![alt](url)` images (supporting
/// arbitrarily nested links/images, balanced brackets in labels, and balanced
/// parentheses inside URLs), `__bold__`, `~~strike~~`, `**bold**`, `*italic*`,
/// and Unicode word-bounded `_italic_` delimiters across a flattened character
/// sequence while preserving protected (`InlineCode`) characters and intraword
/// underscores verbatim, in strictly linear O(N) time.
fn strip_residual_markdown_markers_protected(
  chars : Array[Char],
  protected_flags : Array[Bool],
) -> String {
  let n = chars.length()
  if n == 0 {
    return ""
  }
  let drop_links : Array[Bool] = Array::make(n, false)
  // 1. Precompute balanced unprotected bracket and paren tables in O(N), then
  // drop optional `!`, `[`, and `](url)` wrappers in one forward sweep using a
  // difference array for destinations so arbitrarily nested labels like
  // `![![...[x](a)...](a)](a)` resolve in strictly linear O(N) time.
  let bracket_close : Array[Int32] = Array::make(n, -1)
  let bstack : Array[Int32] = []
  let paren_close : Array[Int32] = Array::make(n, -1)
  let pstack : Array[Int32] = []
  for k = 0; k < n; k = k + 1 {
    if !protected_flags[k] {
      let ch = chars[k]
      if ch == '[' {
        bstack.push(k)
      } else if ch == ']' {
        if bstack.pop() is Some(open_idx) {
          bracket_close[open_idx] = k
        }
      } else if ch == '(' {
        pstack.push(k)
      } else if ch == ')' {
        if pstack.pop() is Some(open_idx) {
          paren_close[open_idx] = k
        }
      }
    }
  }
  let dest_diff : Array[Int32] = Array::make(n + 1, 0)
  let mut active_dest_depth = 0
  for i = 0; i < n; i = i + 1 {
    active_dest_depth = active_dest_depth + dest_diff[i]
    if active_dest_depth > 0 {
      drop_links[i] = true
      continue
    }
    if !protected_flags[i] && chars[i] == '[' && i + 1 < n {
      let is_image = i > 0 &&
        !protected_flags[i - 1] &&
        !drop_links[i - 1] &&
        chars[i - 1] == '!'
      let close_b = bracket_close[i]
      if (close_b > i + 1 || (is_image && close_b == i + 1)) &&
        close_b + 1 < n &&
        !protected_flags[close_b + 1] &&
        chars[close_b + 1] == '(' {
        let close_p = paren_close[close_b + 1]
        if close_p > close_b + 1 {
          if is_image {
            drop_links[i - 1] = true
          }
          drop_links[i] = true
          dest_diff[close_b] = dest_diff[close_b] + 1
          dest_diff[close_p + 1] = dest_diff[close_p + 1] - 1
        }
      }
    }
  }
  // Compact kept characters after link/image stripping so delimiter adjacency
  // checks see true neighboring characters without ghost URL punctuation.
  let c2 : Array[Char] = []
  let p2 : Array[Bool] = []
  for k = 0; k < n; k = k + 1 {
    if !drop_links[k] {
      c2.push(chars[k])
      p2.push(protected_flags[k])
    }
  }
  let m = c2.length()
  if m == 0 {
    return ""
  }
  let drop : Array[Bool] = Array::make(m, false)
  // 2. Pair unprotected `__`, `~~`, `**`, `*`, and CommonMark word-bounded `_`
  // delimiters in one O(N) pass while keeping `InlineCode`, spaced math
  // (`2 * 3 * 4`), and intraword underscores (`snake_case_id`) intact.
  let mut open_du : Int32? = None
  let mut open_dt : Int32? = None
  let mut open_ds : Int32? = None
  let mut open_s : Int32? = None
  let mut open_u : Int32? = None
  let mut j = 0
  while j < m {
    if p2[j] {
      j = j + 1
      continue
    }
    if j + 1 < m && !p2[j + 1] {
      if c2[j] == '_' && c2[j + 1] == '_' {
        match open_du {
          Some(start) if j > start + 2 => {
            drop[start] = true
            drop[start + 1] = true
            drop[j] = true
            drop[j + 1] = true
            open_du = None
          }
          _ => open_du = Some(j)
        }
        j = j + 2
        continue
      }
      if c2[j] == '~' && c2[j + 1] == '~' {
        match open_dt {
          Some(start) if j > start + 2 => {
            drop[start] = true
            drop[start + 1] = true
            drop[j] = true
            drop[j + 1] = true
            open_dt = None
          }
          _ => open_dt = Some(j)
        }
        j = j + 2
        continue
      }
      if c2[j] == '*' && c2[j + 1] == '*' {
        match open_ds {
          Some(start) if j > start + 2 => {
            drop[start] = true
            drop[start + 1] = true
            drop[j] = true
            drop[j + 1] = true
            open_ds = None
          }
          _ => open_ds = Some(j)
        }
        j = j + 2
        continue
      }
    }
    if c2[j] == '*' {
      match open_s {
        Some(start) if j > start + 1 && !is_ascii_ws(c2[j - 1]) => {
          drop[start] = true
          drop[j] = true
          open_s = None
        }
        _ => if j + 1 < m && !is_ascii_ws(c2[j + 1]) { open_s = Some(j) }
      }
    } else if c2[j] == '_' {
      let prev_is_word = j > 0 && is_underscore_word_char(c2[j - 1])
      let next_is_word = j + 1 < m && is_underscore_word_char(c2[j + 1])
      match open_u {
        Some(start) if j > start + 1 && !is_ascii_ws(c2[j - 1]) && !next_is_word => {
          drop[start] = true
          drop[j] = true
          open_u = None
        }
        _ =>
          if !prev_is_word && j + 1 < m && !is_ascii_ws(c2[j + 1]) {
            open_u = Some(j)
          }
      }
    }
    j = j + 1
  }
  let out = StringBuilder()
  for k = 0; k < m; k = k + 1 {
    if !drop[k] {
      out.write_char(c2[k])
    }
  }
  out.to_string()
}

///|
/// Collapses consecutive ASCII whitespace into single spaces and trims ends.
fn collapse_ascii_spaces(raw : String) -> String {
  let spaced = raw.trim().to_owned()
  let collapsed = StringBuilder()
  let mut prev_space = false
  for ch in spaced {
    let is_sp = ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
    if is_sp {
      if !prev_space {
        collapsed.write_char(' ')
        prev_space = true
      }
    } else {
      collapsed.write_char(ch)
      prev_space = false
    }
  }
  collapsed.to_string().trim().to_owned()
}

///|
/// Appends characters from `text` into `(chars, protected_flags)` with a shared
/// protection flag (`true` for `InlineCode` contents, `false` for prose).
fn push_spoken_chars(
  text : String,
  is_protected : Bool,
  chars : Array[Char],
  protected_flags : Array[Bool],
) -> Unit {
  for ch in text {
    chars.push(ch)
    protected_flags.push(is_protected)
  }
}

///|
/// Scans a raw nested Markdown span (from `Strong`, `Em`, `Link.label`, or
/// `InternalLink.label`) in one non-recursive O(N) pass, marking matched inline
/// code spans as protected and stripping inline HTML tags/comments while
/// delegating nested link/image and emphasis delimiter cleanup to the single
/// top-level `strip_residual_markdown_markers_protected` pass.
fn push_raw_spoken_fragment(
  raw : String,
  chars : Array[Char],
  protected_flags : Array[Bool],
) -> Unit {
  let src = raw.to_array()
  let n = src.length()
  if n == 0 {
    return
  }
  let next_tick_run = precompute_next_backtick_run(src)
  let (next_gt, next_dq, next_sq) = precompute_html_tables(src)
  let next_ce : Array[Int32] = Array::make(n, -1)
  let mut last_ce = -1
  for k = n - 1; k >= 0; k = k - 1 {
    if k + 2 < n && src[k] == '-' && src[k + 1] == '-' && src[k + 2] == '>' {
      last_ce = k
    }
    next_ce[k] = last_ce
  }
  let mut tag_fail_until = -1
  let mut i = 0
  while i < n {
    let ch = src[i]
    if ch == '`' {
      let mut ticks = 0
      while i + ticks < n && src[i + ticks] == '`' {
        ticks = ticks + 1
      }
      match next_tick_run.get(i) {
        Some(close) if close > i + ticks => {
          let code_buf = StringBuilder()
          for k = i + ticks; k < close; k = k + 1 {
            code_buf.write_char(src[k])
          }
          let raw_code = code_buf.to_string()
          let code = if raw_code.length() >= 2 &&
            raw_code.has_prefix(" ") &&
            raw_code.has_suffix(" ") &&
            !raw_code.trim().is_empty() {
            raw_code[1:raw_code.length() - 1].to_owned()
          } else {
            raw_code
          }
          push_spoken_chars(code, true, chars, protected_flags)
          i = close + ticks
          continue
        }
        _ => {
          for _k = 0; _k < ticks; _k = _k + 1 {
            chars.push('`')
            protected_flags.push(false)
          }
          i = i + ticks
          continue
        }
      }
    }
    if i + 3 < n &&
      ch == '<' &&
      src[i + 1] == '!' &&
      src[i + 2] == '-' &&
      src[i + 3] == '-' {
      let ce = if i + 4 < n { next_ce[i + 4] } else { -1 }
      if ce >= 0 {
        chars.push(' ')
        protected_flags.push(false)
        i = ce + 3
        continue
      } else {
        break
      }
    }
    if ch == '<' && i > tag_fail_until {
      match scan_html_tag(src, i, n, next_gt, next_dq, next_sq) {
        Ok((gt, is_break)) => {
          if is_break {
            chars.push(' ')
            protected_flags.push(false)
          }
          i = gt + 1
          continue
        }
        Err(until) => if until > tag_fail_until { tag_fail_until = until }
      }
    }
    chars.push(ch)
    protected_flags.push(false)
    i = i + 1
  }
}

///|
/// Flattens parsed Markdown inline nodes into characters with per-character
/// protection flags in strictly linear O(N) time without reparsing nested
/// labels, so `InlineCode` content stays verbatim while nested images, links,
/// and delimiters strip cleanly in one pass.
fn collect_spoken_chars(
  inlines : Array[MdInline],
  chars : Array[Char],
  protected_flags : Array[Bool],
) -> Unit {
  for tok in inlines {
    match tok {
      Plain(t) =>
        push_spoken_chars(strip_inline_html(t), false, chars, protected_flags)
      InlineCode(t) => push_spoken_chars(t, true, chars, protected_flags)
      HtmlTag(break_space~, ..) =>
        if break_space {
          chars.push(' ')
          protected_flags.push(false)
        }
      Strong(t) | Em(t) => push_raw_spoken_fragment(t, chars, protected_flags)
      Link(label~, ..) | InternalLink(label~, ..) => {
        // Strip the leading `!` of Markdown image syntax `![alt](url)` when
        // immediately preceding a tokenized link outside inline code.
        let len = chars.length()
        if len > 0 && !protected_flags[len - 1] && chars[len - 1] == '!' {
          ignore(chars.pop())
          ignore(protected_flags.pop())
        }
        push_raw_spoken_fragment(label, chars, protected_flags)
      }
    }
  }
}

///|
/// Collapses consecutive spaces and strips inline HTML and Markdown markers
/// (nested emphasis, `__bold__`, `~~strike~~`, links with nested parentheses)
/// while preserving `InlineCode` tokens verbatim.
fn clean_spoken_markdown_text(raw : String) -> String {
  let inlines = parse_md_inlines(raw)
  plain_text_of_inlines(inlines)
}

///|
/// Extracts plain readable text from parsed Markdown inline nodes, preserving
/// `InlineCode` token content verbatim so code spans such as `` `<!--` `` or
/// `` `__init__` `` cannot strip or be stripped by surrounding markers, and
/// dropping tokenized `HtmlTag` nodes.
fn plain_text_of_inlines(inlines : Array[MdInline]) -> String {
  let chars : Array[Char] = []
  let protected_flags : Array[Bool] = []
  collect_spoken_chars(inlines, chars, protected_flags)
  collapse_ascii_spaces(
    strip_residual_markdown_markers_protected(chars, protected_flags),
  )
}

///|
/// Computes reading duration from prose word, code word, and diagram counts in
/// exact tenths of a second:
/// Prose: 200 WPM (0.3s/word), Code: 100 WPM (0.6s/word), Diagram: 15s each.
fn duration_of_counts(
  words : Int32,
  code_words : Int32,
  diagrams : Int32,
) -> ReadingDuration {
  if words <= 0 && code_words <= 0 && diagrams <= 0 {
    return ReadingDuration::zero()
  }
  let tenths = clamp_non_negative_i32(
    words.to_int64() * 3L +
    code_words.to_int64() * 6L +
    diagrams.to_int64() * 150L,
  )
  ReadingDuration::of_tenths(tenths)
}

///|
/// Computes prose word, code word, and diagram counts for one `MdBlock`.
fn count_block_metrics(block : MdBlock) -> (Int32, Int32, Int32) {
  match block {
    Heading(text~, ..) => (count_words(clean_spoken_markdown_text(text)), 0, 0)
    Paragraph(inlines) | Blockquote(inlines) =>
      (count_words(plain_text_of_inlines(inlines)), 0, 0)
    BulletList(items, ..) | OrderedList(items) => {
      let mut w = 0
      for item in items {
        w = w + count_words(plain_text_of_inlines(item))
      }
      (w, 0, 0)
    }
    CodeBlock(lang~, code~) =>
      match @diagrams.DiagramFenceKind::of_fence(lang) {
        Some(_) => (0, 0, 1)
        None => (0, count_words(code), 0)
      }
    Table(headers~, rows~) => {
      let mut w = 0
      for cell in headers {
        w = w + count_words(plain_text_of_inlines(cell))
      }
      for row in rows {
        for cell in row {
          w = w + count_words(plain_text_of_inlines(cell))
        }
      }
      (w, 0, 0)
    }
    ThematicBreak => (0, 0, 0)
  }
}

///|
/// Estimates reading time for one parsed `MdSection`.
pub fn estimate_md_section(sec : MdSection) -> SectionEstimate {
  let mut words = if sec.title_line is Some(_) {
    count_words(clean_spoken_markdown_text(sec.title))
  } else {
    0
  }
  let mut code_words = 0
  let mut diagrams = 0
  for spanned in sec.blocks {
    let (w, cw, d) = count_block_metrics(spanned.block)
    words = words + w
    code_words = code_words + cw
    diagrams = diagrams + d
  }
  let duration = duration_of_counts(words, code_words, diagrams)
  {
    index: sec.index,
    title: sec.title,
    title_line: sec.title_line,
    has_heading: sec.title_line is Some(_),
    words,
    code_words,
    diagrams,
    duration,
  }
}

///|
/// Estimates total and per-section reading time from already-parsed sections.
fn estimate_sections(sections : ReadOnlyArray[MdSection]) -> DocumentEstimate {
  let estimates : Array[SectionEstimate] = []
  let mut total_words = 0
  let mut total_code = 0
  let mut total_diagrams = 0
  let mut total_duration = ReadingDuration::zero()
  for sec in sections {
    let est = estimate_md_section(sec)
    estimates.push(est)
    total_words = total_words + est.words
    total_code = total_code + est.code_words
    total_diagrams = total_diagrams + est.diagrams
    total_duration = total_duration.add(est.duration)
  }
  {
    words: total_words,
    code_words: total_code,
    diagrams: total_diagrams,
    duration: total_duration,
    sections: ReadOnlyArray::from_array(estimates),
  }
}

///|
/// Estimates total and per-section reading time for Markdown source lines.
pub fn estimate_markdown(
  lines : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> DocumentEstimate {
  estimate_sections(split_md_sections(lines, has_frontmatter~))
}

///|
/// One speakable text unit inside a `SpeechScript`.
#derive(Eq, Debug)
pub struct SpeechChunk {
  priv section_index : SectionIndex
  priv section_title : String
  priv text : String
}

///|
pub extend SpeechChunk with Eq::{equal, not_equal}

///|
pub extend SpeechChunk with @debug.Debug::{to_repr}

///|
/// Zero-based section index containing this chunk.
pub fn SpeechChunk::section_index(self : SpeechChunk) -> SectionIndex {
  self.section_index
}

///|
/// Plain heading title of the section containing this chunk.
pub fn SpeechChunk::section_title(self : SpeechChunk) -> String {
  self.section_title
}

///|
/// Speakable plain text of this chunk.
pub fn SpeechChunk::text(self : SpeechChunk) -> String {
  self.text
}

///|
/// One navigable section entry inside a `SpeechScript`.
#derive(Eq, Debug)
pub struct SpeechSection {
  priv index : SectionIndex
  priv title : String
  priv first_chunk : Int32
  priv chunk_count : Int32
}

///|
pub extend SpeechSection with Eq::{equal, not_equal}

///|
pub extend SpeechSection with @debug.Debug::{to_repr}

///|
/// Zero-based section index.
pub fn SpeechSection::index(self : SpeechSection) -> SectionIndex {
  self.index
}

///|
/// Plain section heading title.
pub fn SpeechSection::title(self : SpeechSection) -> String {
  self.title
}

///|
/// Index of the first chunk of this section inside `SpeechScript::chunks()`.
pub fn SpeechSection::first_chunk(self : SpeechSection) -> Int32 {
  self.first_chunk
}

///|
/// Number of spoken chunks belonging to this section.
pub fn SpeechSection::chunk_count(self : SpeechSection) -> Int32 {
  self.chunk_count
}

///|
/// Pure ordered narration script extracted from a Markdown document.
/// Constructed only by `build_speech_script` or `analyze_markdown`, guaranteeing
/// every `SpeechSection` span stays inside `chunks` and every chunk stays within
/// 240 UTF-16 code units.
#derive(Eq, Debug)
pub struct SpeechScript {
  priv doc_key : DocumentKey
  priv doc_title : String
  priv sections : ReadOnlyArray[SpeechSection]
  priv chunks : ReadOnlyArray[SpeechChunk]
}

///|
pub extend SpeechScript with Eq::{equal, not_equal}

///|
pub extend SpeechScript with @debug.Debug::{to_repr}

///|
/// Validated document key identifying the narrated document.
pub fn SpeechScript::doc_key(self : SpeechScript) -> DocumentKey {
  self.doc_key
}

///|
/// Display title of the narrated document.
pub fn SpeechScript::doc_title(self : SpeechScript) -> String {
  self.doc_title
}

///|
/// Navigable sections of this script in document order.
pub fn SpeechScript::sections(
  self : SpeechScript,
) -> ReadOnlyArray[SpeechSection] {
  self.sections
}

///|
/// Returns the section indices that contain at least one speakable chunk.
pub fn SpeechScript::speakable_sections(
  self : SpeechScript,
) -> ReadOnlyArray[SectionIndex] {
  let out : Array[SectionIndex] = []
  for sec in self.sections {
    if sec.chunk_count > 0 {
      out.push(sec.index)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Speakable chunks of this script in document order.
pub fn SpeechScript::chunks(self : SpeechScript) -> ReadOnlyArray[SpeechChunk] {
  self.chunks
}

///|
/// Returns the chunk at `index`, or `None` when out of bounds.
pub fn SpeechScript::chunk(self : SpeechScript, index : Int32) -> SpeechChunk? {
  self.chunks.get(index)
}

///|
/// Returns `true` when this script has no speakable chunks.
pub fn SpeechScript::is_empty(self : SpeechScript) -> Bool {
  self.chunks.is_empty()
}

///|
/// Returns the chunk index where `section_index` begins, or `None` when the
/// section is absent or has no speakable chunks.
pub fn SpeechScript::first_chunk_of_section(
  self : SpeechScript,
  section_index : SectionIndex,
) -> Int32? {
  for sec in self.sections {
    if sec.index == section_index && sec.chunk_count > 0 {
      return Some(sec.first_chunk)
    }
  }
  None
}

///|
fn char_utf16_len(ch : Char) -> Int32 {
  if ch.to_int() > 0xFFFF {
    2
  } else {
    1
  }
}

///|
/// Splits long spoken text into chunks of at most 240 UTF-16 code units without
/// splitting surrogate pairs, so browser speech synthesis engines do not stall
/// on long utterances.
fn split_spoken_sentences(text : String) -> Array[String] {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return []
  }
  if trimmed.length() <= 240 {
    return [trimmed]
  }
  let out : Array[String] = []
  let chars = trimmed.to_array()
  let n = chars.length()
  let mut start = 0
  let mut i = 0
  let mut cur_utf16 = 0
  while i < n {
    let ch = chars[i]
    let step_u16 = char_utf16_len(ch)
    // If adding this char would exceed 240 UTF-16 code units, flush before `i`.
    if cur_utf16 > 0 && cur_utf16 + step_u16 > 240 {
      let mut split_at = i
      let mut back = i - 1
      let mut back_u16 = cur_utf16
      while back > start && back_u16 > 40 && chars[back] != ' ' {
        back_u16 = back_u16 - char_utf16_len(chars[back])
        back = back - 1
      }
      if back > start && chars[back] == ' ' {
        split_at = back
      }
      let buf = StringBuilder()
      for k = start; k < split_at; k = k + 1 {
        buf.write_char(chars[k])
      }
      let piece = buf.to_string().trim().to_owned()
      if !piece.is_empty() {
        out.push(piece)
      }
      start = split_at
      while start < n && chars[start] == ' ' {
        start = start + 1
      }
      i = start
      cur_utf16 = 0
      continue
    }
    cur_utf16 = cur_utf16 + step_u16
    let at_end = i + 1 == n
    let is_boundary = (ch == '.' || ch == '!' || ch == '?') &&
      (at_end || chars[i + 1] == ' ')
    if (is_boundary && cur_utf16 >= 40) || cur_utf16 == 240 {
      let mut split_at = i + 1
      if !is_boundary && !at_end {
        let mut back = i
        let mut back_u16 = cur_utf16
        while back > start && back_u16 > 40 && chars[back] != ' ' {
          back_u16 = back_u16 - char_utf16_len(chars[back])
          back = back - 1
        }
        if back > start && chars[back] == ' ' {
          split_at = back
        }
      }
      let buf = StringBuilder()
      for k = start; k < split_at; k = k + 1 {
        buf.write_char(chars[k])
      }
      let piece = buf.to_string().trim().to_owned()
      if !piece.is_empty() {
        out.push(piece)
      }
      start = split_at
      while start < n && chars[start] == ' ' {
        start = start + 1
      }
      i = start
      cur_utf16 = 0
      continue
    }
    i = i + 1
  }
  if start < n {
    let buf = StringBuilder()
    for k = start; k < n; k = k + 1 {
      buf.write_char(chars[k])
    }
    let piece = buf.to_string().trim().to_owned()
    if !piece.is_empty() {
      out.push(piece)
    }
  }
  out
}

///|
/// Appends bounded (`<= 240` UTF-16 code units) non-empty chunks to `out`.
fn push_bounded_chunks(
  out : Array[SpeechChunk],
  section_index : SectionIndex,
  section_title : String,
  text : String,
) -> Unit {
  for piece in split_spoken_sentences(text) {
    out.push({ section_index, section_title, text: piece, })
  }
}

///|
/// Converts a Markdown checkbox prefix (`[x] ` or `[ ] `) into spoken text.
fn clean_spoken_list_item(text : String) -> String {
  match text.strip_prefix("[x] ") {
    Some(rest) => "Completed: \{rest.trim().to_owned()}"
    None =>
      match text.strip_prefix("[X] ") {
        Some(rest) => "Completed: \{rest.trim().to_owned()}"
        None =>
          match text.strip_prefix("[ ] ") {
            Some(rest) => "Open: \{rest.trim().to_owned()}"
            None => text
          }
      }
  }
}

///|
/// Extracts raw spoken utterances from one `MdBlock` (bounded uniformly by
/// `push_bounded_chunks`).
fn spoken_texts_of_block(block : MdBlock) -> Array[String] {
  match block {
    Heading(text~, ..) => [clean_spoken_markdown_text(text)]
    Paragraph(inlines) => [plain_text_of_inlines(inlines)]
    Blockquote(inlines) => {
      let clean = plain_text_of_inlines(inlines)
      if clean.is_empty() {
        []
      } else {
        ["Quote: \{clean}"]
      }
    }
    BulletList(items, ..) | OrderedList(items) => {
      let out : Array[String] = []
      for item in items {
        let clean = clean_spoken_list_item(plain_text_of_inlines(item))
        if !clean.is_empty() {
          out.push(clean)
        }
      }
      out
    }
    CodeBlock(lang~, ..) =>
      match @diagrams.DiagramFenceKind::of_fence(lang) {
        Some(kind) => ["\{kind.label()} diagram."]
        None => {
          let tok = fence_lang_token(lang)
          if tok.is_empty() || tok.length() > 40 {
            ["Code block skipped."]
          } else {
            ["\{tok} code block skipped."]
          }
        }
      }
    Table(headers~, rows~) => {
      let header_texts = headers.map(h => plain_text_of_inlines(h))
      let out : Array[String] = []
      let max_rows = 12
      let limit = if rows.length() < max_rows {
        rows.length()
      } else {
        max_rows
      }
      for r = 0; r < limit; r = r + 1 {
        let row = rows[r]
        let cells : Array[String] = []
        for c = 0; c < row.length(); c = c + 1 {
          let val = plain_text_of_inlines(row[c])
          if val.is_empty() {
            continue
          }
          match header_texts.get(c) {
            Some(h) if !h.is_empty() => cells.push("\{h}: \{val}")
            _ => cells.push(val)
          }
        }
        if !cells.is_empty() {
          out.push(cells.join(", ") + ".")
        }
      }
      if rows.length() > max_rows {
        let remaining = rows.length() - max_rows
        out.push("Table continues with \{remaining} more rows.")
      }
      out
    }
    ThematicBreak => []
  }
}

///|
/// Builds a `SpeechScript` from already-parsed sections.
fn build_speech_script_from_sections(
  doc_key~ : DocumentKey,
  doc_title~ : String,
  md_sections : ReadOnlyArray[MdSection],
) -> SpeechScript {
  let speech_sections : Array[SpeechSection] = []
  let chunks : Array[SpeechChunk] = []
  for sec in md_sections {
    let first_chunk = chunks.length()
    let section_title = clean_spoken_markdown_text(sec.title)
    if !section_title.is_empty() &&
      (sec.title_line is Some(_) || sec.index.as_int() > 0) {
      push_bounded_chunks(chunks, sec.index, section_title, section_title)
    }
    for spanned in sec.blocks {
      for text in spoken_texts_of_block(spanned.block) {
        push_bounded_chunks(chunks, sec.index, section_title, text)
      }
    }
    let chunk_count = chunks.length() - first_chunk
    speech_sections.push({
      index: sec.index,
      title: section_title,
      first_chunk,
      chunk_count,
    })
  }
  {
    doc_key,
    doc_title,
    sections: ReadOnlyArray::from_array(speech_sections),
    chunks: ReadOnlyArray::from_array(chunks),
  }
}

///|
/// Builds a pure `SpeechScript` from Markdown source lines.
pub fn build_speech_script(
  doc_key~ : String,
  doc_title~ : String,
  lines~ : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> SpeechScript {
  let md_sections = split_md_sections(lines, has_frontmatter~)
  build_speech_script_from_sections(
    doc_key=DocumentKey::of_raw(doc_key),
    doc_title~,
    md_sections,
  )
}

///|
/// Single-pass reading analysis combining parsed blocks, parsed sections,
/// reading-time estimate, and narration script so views do not re-parse.
#derive(Eq, Debug)
pub struct DocumentReading {
  priv blocks : ReadOnlyArray[SpannedBlock]
  priv sections : ReadOnlyArray[MdSection]
  priv estimate : DocumentEstimate
  priv script : SpeechScript
}

///|
pub extend DocumentReading with Eq::{equal, not_equal}

///|
pub extend DocumentReading with @debug.Debug::{to_repr}

///|
/// Parses Markdown lines once into blocks, sections, reading estimate, and
/// speech script.
pub fn analyze_markdown(
  doc_key~ : String,
  doc_title~ : String,
  lines~ : ReadOnlyArray[String],
  has_frontmatter~ : Bool = true,
) -> DocumentReading {
  let raw_blocks = parse_md_blocks(lines, has_frontmatter~)
  let sections = split_blocks_into_sections(raw_blocks)
  let estimate = estimate_sections(sections)
  let script = build_speech_script_from_sections(
    doc_key=DocumentKey::of_raw(doc_key),
    doc_title~,
    sections,
  )
  { blocks: ReadOnlyArray::from_array(raw_blocks), sections, estimate, script, }
}

///|
/// Returns the parsed Markdown sections of this document.
pub fn DocumentReading::sections(
  self : DocumentReading,
) -> ReadOnlyArray[MdSection] {
  self.sections
}

///|
/// Returns the document and per-section reading-time estimate.
pub fn DocumentReading::estimate(self : DocumentReading) -> DocumentEstimate {
  self.estimate
}

///|
/// Returns the pure narration script for this document.
pub fn DocumentReading::script(self : DocumentReading) -> SpeechScript {
  self.script
}

///|
/// Availability of browser speech synthesis reported by the browser adapter.
#derive(Eq, Debug)
pub(all) enum SpeechAvailability {
  /// Browser support has not been checked yet.
  Unknown
  /// Speech synthesis is available with the listed voices.
  Available(ReadOnlyArray[SpeechVoiceInfo])
  /// Speech synthesis is unavailable or reported an unrecoverable host limit.
  Unavailable(SpeechFailure)
}

///|
pub extend SpeechAvailability with Eq::{equal, not_equal}

///|
pub extend SpeechAvailability with @debug.Debug::{to_repr}

///|
/// Active narration state for the document reader player bar.
#derive(Eq, Debug)
pub(all) enum NarrationViewStatus {
  /// Narration is idle for this document.
  Idle
  /// Narration is speaking this document.
  Speaking(
    section_index~ : SectionIndex,
    section_title~ : String,
    section_pos~ : Int32,
    section_total~ : Int32,
  )
  /// Narration is paused on this document.
  Paused(
    section_index~ : SectionIndex,
    section_title~ : String,
    section_pos~ : Int32,
    section_total~ : Int32,
  )
}

///|
pub extend NarrationViewStatus with Eq::{equal, not_equal}

///|
pub extend NarrationViewStatus with @debug.Debug::{to_repr}

///|
/// Section-level narration controls passed into section cards and headings.
pub(all) enum SectionNarration {
  /// Voice narration controls are hidden or unavailable for this view.
  Hidden
  /// Voice narration is ready for the listed speakable sections.
  Ready(
    active_section~ : SectionIndex?,
    speakable_sections~ : ReadOnlyArray[SectionIndex],
    on_read_section~ : (SectionIndex) -> @cmd.Cmd,
  )
}

///|
/// Builds an O(1) lookup set of speakable section indices once per render pass
/// so multi-section views never scan `speakable_sections` linearly per heading.
pub fn SectionNarration::speakable_set(
  self : SectionNarration,
) -> Map[Int32, Unit] {
  let set : Map[Int32, Unit] = Map([])
  match self {
    Ready(speakable_sections~, ..) =>
      for sidx in speakable_sections {
        set[sidx.as_int()] = ()
      }
    Hidden => ()
  }
  set
}

///|
/// Renders the compact document reading-time, section-time toggle, and Listen
/// controls placed in the Review and Knowledge Base document headers.
pub fn reading_controls_bar(
  estimate : DocumentEstimate,
  show_section_times~ : SectionReadingTime,
  on_toggle_section_times~ : @cmd.Cmd,
  voice_narration~ : VoiceNarration,
  speech_availability~ : SpeechAvailability,
  narration_status~ : NarrationViewStatus,
  narration_error~ : SpeechFailure?,
  rate~ : SpeechRate,
  has_speakable_content~ : Bool,
  on_start~ : @cmd.Cmd,
  on_pause~ : @cmd.Cmd,
  on_resume~ : @cmd.Cmd,
  on_stop~ : @cmd.Cmd,
  on_prev_section~ : @cmd.Cmd,
  on_next_section~ : @cmd.Cmd,
  on_cycle_rate~ : @cmd.Cmd,
) -> @html.Html {
  let section_times_on = show_section_times.is_shown()
  let has_sections = estimate.sections.length() > 0
  let unavailable_reason : String? = if voice_narration.is_enabled() {
    match speech_availability {
      Unavailable(failure) => Some(failure.message())
      Unknown | Available(_) => None
    }
  } else {
    None
  }
  let listen_control : @html.Html = if !voice_narration.is_enabled() {
    @html.nothing
  } else {
    match speech_availability {
      Unavailable(failure) => {
        let reason = failure.message()
        @html.button(
          type_="button",
          class="mc-read-btn unavailable",
          title=reason,
          attrs=@html.Attrs::build()
            .disabled(true)
            .aria_label("Listen unavailable: \{reason}"),
          [
            @assets.decorative_icon(VolumeX, size=Xs),
            @html.span("Listen unavailable"),
          ],
        )
      }
      Unknown | Available(_) =>
        match narration_status {
          Speaking(..) | Paused(..) =>
            @html.button(
              id=reader_listen_button_id,
              type_="button",
              class="mc-read-btn active",
              title="Stop reading aloud",
              attrs=@html.Attrs::build().aria_label("Stop reading aloud"),
              on_click=on_stop,
              [@assets.decorative_icon(Square, size=Xs), @html.span("Stop")],
            )
          Idle =>
            @html.button(
              id=reader_listen_button_id,
              type_="button",
              class="mc-read-btn",
              title=if has_speakable_content {
                "Read document aloud"
              } else {
                "This document has no readable text"
              },
              attrs=enabled_attrs(has_speakable_content).aria_label(
                "Read document aloud",
              ),
              on_click=if has_speakable_content { on_start } else { @cmd.none },
              [@assets.decorative_icon(Volume2, size=Xs), @html.span("Listen")],
            )
        }
    }
  }
  let player_bar : @html.Html = if !voice_narration.is_enabled() {
    @html.nothing
  } else {
    match narration_status {
      Idle => @html.nothing
      Speaking(section_title~, section_pos~, section_total~, ..)
      | Paused(section_title~, section_pos~, section_total~, ..) => {
        let is_paused = narration_status is Paused(..)
        let has_prev = section_pos > 1
        let has_next = section_pos < section_total
        let section_caption = if section_title.is_empty() {
          "Section \{section_pos} of \{section_total}"
        } else {
          "Section \{section_pos}/\{section_total} · \{section_title}"
        }
        @html.div(
          class="mc-narration-bar",
          attrs=@html.Attrs::build()
            .role("region")
            .aria_label("Voice narration controls"),
          [
            @html.div(class="mc-narration-actions", [
              @html.button(
                type_="button",
                class="mc-narration-btn primary",
                title=if is_paused { "Resume reading" } else { "Pause reading" },
                attrs=@html.Attrs::build().aria_label(
                  if is_paused {
                    "Resume reading"
                  } else {
                    "Pause reading"
                  },
                ),
                on_click=if is_paused { on_resume } else { on_pause },
                [
                  @assets.decorative_icon(
                    if is_paused {
                      Play
                    } else {
                      Pause
                    },
                    size=Xs,
                  ),
                  @html.span(if is_paused { "Resume" } else { "Pause" }),
                ],
              ),
              @html.button(
                type_="button",
                class="mc-narration-btn",
                title="Stop reading",
                attrs=@html.Attrs::build().aria_label("Stop reading"),
                on_click=on_stop,
                [@assets.decorative_icon(Square, size=Xs)],
              ),
              @html.button(
                type_="button",
                class="mc-narration-btn",
                title="Previous section",
                attrs=enabled_attrs(has_prev).aria_label("Previous section"),
                on_click=if has_prev { on_prev_section } else { @cmd.none },
                [@assets.decorative_icon(ChevronLeft, size=Xs)],
              ),
              @html.button(
                type_="button",
                class="mc-narration-btn",
                title="Next section",
                attrs=enabled_attrs(has_next).aria_label("Next section"),
                on_click=if has_next { on_next_section } else { @cmd.none },
                [@assets.decorative_icon(ChevronRight, size=Xs)],
              ),
              @html.button(
                type_="button",
                class="mc-narration-btn speed",
                title="Playback speed (click to cycle)",
                attrs=@html.Attrs::build().aria_label(
                  "Playback speed \{rate.label()}",
                ),
                on_click=on_cycle_rate,
                rate.label(),
              ),
            ]),
            @html.div(class="mc-narration-status", [
              @html.span(
                class=if is_paused {
                  "mc-narration-dot paused"
                } else {
                  "mc-narration-dot speaking"
                },
                attrs=@html.Attrs::build().aria_hidden("true"),
                @html.nothing,
              ),
              @html.span(class="mc-cut", section_caption),
            ]),
          ],
        )
      }
    }
  }
  let status_notice_text : String? = if voice_narration.is_enabled() {
    match narration_error {
      Some(err) => Some(err.message())
      None => unavailable_reason
    }
  } else {
    None
  }
  let error_notice : @html.Html = match status_notice_text {
    Some(err) =>
      @html.div(
        class="mc-narration-notice",
        attrs=@html.Attrs::build().role("status"),
        [@assets.decorative_icon(Warning, size=Xs), @html.span(err)],
      )
    None => @html.nothing
  }
  @html.div(class="mc-reading-strip-wrap", [
    @html.div(class="mc-reading-strip", [
      @html.span(
        class="mc-reading-time-pill",
        title=estimate.detail_tooltip(),
        [
          @assets.decorative_icon(Clock, size=Xs),
          @html.span(estimate.duration.document_label()),
        ],
      ),
      if has_sections {
        @html.button(
          type_="button",
          class=if section_times_on {
            "mc-read-btn active"
          } else {
            "mc-read-btn"
          },
          title=if section_times_on {
            "Hide per-section reading times"
          } else {
            "Show per-section reading times"
          },
          attrs=@html.Attrs::build().aria_pressed(section_times_on.to_string()),
          on_click=on_toggle_section_times,
          "Section times",
        )
      } else {
        @html.nothing
      },
      listen_control,
    ]),
    player_bar,
    error_notice,
  ])
}
