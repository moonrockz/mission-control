///|
/// Hard maximum UTF-8 pattern length in bytes (`256`).
pub let max_pattern_bytes : Int32 = 256

///|
/// Hard maximum glob brace or regex group nesting depth (`16`).
pub let max_nesting_depth : Int32 = 16

///|
/// Hard maximum compiled NFA instruction/state count (`2048`).
pub let max_nfa_instructions : Int32 = 2048

///|
/// Raised when compiling a glob or RE2 regular expression fails syntax or
/// resource limit checks.
#derive(Eq, Debug)
pub(all) suberror PatternError {
  /// The pattern syntax is invalid.
  SyntaxError(message~ : String)
  /// The pattern UTF-8 byte length exceeds `PatternLimits::max_bytes`.
  PatternTooLong(max_bytes~ : Int32, actual_bytes~ : Int32)
  /// Group or brace nesting exceeds `PatternLimits::max_depth`.
  NestingTooDeep(max_depth~ : Int32)
  /// Compiled NFA program size exceeds `PatternLimits::max_instructions`.
  ProgramTooLarge(max_instructions~ : Int32)
  /// A limit configuration value was non-positive or exceeded the hard maximum.
  InvalidLimit(field~ : String, value~ : Int32)
}

///|
pub impl Show for PatternError with fn output(self, logger) {
  match self {
    SyntaxError(message~) => logger.write_string(message)
    PatternTooLong(max_bytes~, actual_bytes~) =>
      logger.write_string(
        "pattern length \{actual_bytes} bytes exceeds limit of \{max_bytes} bytes",
      )
    NestingTooDeep(max_depth~) =>
      logger.write_string("pattern nesting depth exceeds limit of \{max_depth}")
    ProgramTooLarge(max_instructions~) =>
      logger.write_string(
        "compiled NFA program exceeds limit of \{max_instructions} instructions",
      )
    InvalidLimit(field~, value~) =>
      logger.write_string(
        "pattern limit `\{field}` must be positive and within the hard maximum, got \{value}",
      )
  }
}

///|
/// Hard pure-core compilation limits for glob and RE2 NFA patterns.
#derive(Eq, Debug)
pub struct PatternLimits {
  priv max_bytes : Int32
  priv max_depth : Int32
  priv max_instructions : Int32
}

///|
/// Constructs validated `PatternLimits`, allowing tighter bounds in
/// `1..=hard_max` and rejecting non-positive values or values exceeding
/// `max_pattern_bytes` (`256`), `max_nesting_depth` (`16`), or
/// `max_nfa_instructions` (`2048`).
pub fn PatternLimits::PatternLimits(
  max_bytes~ : Int32,
  max_depth~ : Int32,
  max_instructions~ : Int32,
) -> PatternLimits raise PatternError {
  if max_bytes <= 0 || max_bytes > max_pattern_bytes {
    raise InvalidLimit(field="max_bytes", value=max_bytes)
  }
  if max_depth <= 0 || max_depth > max_nesting_depth {
    raise InvalidLimit(field="max_depth", value=max_depth)
  }
  if max_instructions <= 0 || max_instructions > max_nfa_instructions {
    raise InvalidLimit(field="max_instructions", value=max_instructions)
  }
  { max_bytes, max_depth, max_instructions, }
}

///|
/// Returns the default hard compilation limits: `256` bytes, nesting depth
/// `16`, and `2048` NFA instructions/states.
pub fn PatternLimits::default() -> PatternLimits {
  {
    max_bytes: max_pattern_bytes,
    max_depth: max_nesting_depth,
    max_instructions: max_nfa_instructions,
  }
}

///|
/// Maximum UTF-8 pattern length in bytes.
pub fn PatternLimits::max_bytes(self : PatternLimits) -> Int32 {
  self.max_bytes
}

///|
/// Maximum glob brace or regex group nesting depth.
pub fn PatternLimits::max_depth(self : PatternLimits) -> Int32 {
  self.max_depth
}

///|
/// Maximum compiled NFA instructions/states.
pub fn PatternLimits::max_instructions(self : PatternLimits) -> Int32 {
  self.max_instructions
}

///|
fn utf8_byte_length(text : String) -> Int32 {
  let mut bytes = 0
  for ch in text {
    let cp = ch.to_int()
    if cp <= 0x7F {
      bytes += 1
    } else if cp <= 0x7FF {
      bytes += 2
    } else if cp <= 0xFFFF {
      bytes += 3
    } else {
      bytes += 4
    }
  }
  bytes
}

///|
fn check_pattern_length(
  pattern : String,
  limits : PatternLimits,
) -> Unit raise PatternError {
  let actual_bytes = utf8_byte_length(pattern)
  if actual_bytes > limits.max_bytes {
    raise PatternTooLong(max_bytes=limits.max_bytes, actual_bytes~)
  }
}

///|
fn is_ascii_digit(c : Int32) -> Bool {
  c >= 0x30 && c <= 0x39
}

///|
fn hex_nibble(c : Int32) -> Int32 {
  if c >= 0x30 && c <= 0x39 {
    c - 0x30
  } else if c >= 0x61 && c <= 0x66 {
    c - 0x61 + 10
  } else if c >= 0x41 && c <= 0x46 {
    c - 0x41 + 10
  } else {
    -1
  }
}
