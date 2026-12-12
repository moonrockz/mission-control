///|
/// Character class represented as inclusive Unicode codepoint ranges.
#derive(Eq, Debug)
priv struct CharClass {
  ranges : ReadOnlyArray[(Int32, Int32)]
  negated : Bool
  ignore_case : Bool
}

///|
fn ascii_swap_case(cp : Int32) -> Int32? {
  if cp >= 0x41 && cp <= 0x5A {
    Some(cp + 32)
  } else if cp >= 0x61 && cp <= 0x7A {
    Some(cp - 32)
  } else {
    None
  }
}

///|
fn CharClass::matches_raw(self : CharClass, cp : Int32) -> Bool {
  for r in self.ranges {
    if cp >= r.0 && cp <= r.1 {
      return true
    }
  }
  if self.ignore_case {
    if ascii_swap_case(cp) is Some(other) {
      for r in self.ranges {
        if other >= r.0 && other <= r.1 {
          return true
        }
      }
    }
  }
  false
}

///|
fn CharClass::matches(self : CharClass, cp : Int32) -> Bool {
  let hit = self.matches_raw(cp)
  if self.negated {
    !hit
  } else {
    hit
  }
}

///|
/// Zero-width assertion kinds in RE2.
#derive(Eq, Debug)
priv enum ReAssert {
  StartText // \A
  EndText // \z
  StartLine // ^ (or \A when not multiline)
  EndLine // $ (or \z when not multiline)
  WordBoundary // \b
  NonWordBoundary // \B
}

///|
/// Internal RE2 regex AST.
priv enum ReAst {
  Empty
  Lit(Int32, Bool) // codepoint, ignore_case
  Any(Bool) // dotall
  Class(CharClass)
  Assert(ReAssert)
  Seq(Array[ReAst])
  Alt(Array[ReAst])
  Repeat(ReAst, Int32, Int32?, Bool) // child, min, max, greedy
  Capture(Int32, ReAst) // 1-based group index
}

///|
/// Compiled PikeVM / Thompson NFA instruction.
#derive(Eq, Debug)
priv enum ReInst {
  Char(Int32, Bool)
  Any(Bool)
  Class(CharClass)
  Assert(ReAssert)
  Jmp(Int32)
  Split(Int32, Int32)
  Save(Int32)
  Match
}

///|
/// Compiled immutable linear-time RE2 NFA program.
#derive(Eq, Debug)
priv struct ReProgram {
  insts : ReadOnlyArray[ReInst]
  num_groups : Int32
  group_names : ReadOnlyArray[(String, Int32)]
}

///|
/// Immutable compiled linear-time RE2 regular expression.
#derive(Eq, Debug)
pub struct RegexPattern {
  priv source : String
  priv program : ReProgram
}

///|
/// Returns the original RE2 pattern text.
pub fn RegexPattern::source(self : RegexPattern) -> String {
  self.source
}

///|
/// Returns the number of compiled NFA instructions in this pattern.
pub fn RegexPattern::instruction_count(self : RegexPattern) -> Int32 {
  self.program.insts.length()
}

///|
priv struct ReFlags {
  ignore_case : Bool
  multiline : Bool
  dotall : Bool
  ungreedy : Bool
}

///|
priv struct ReParser {
  chars : Array[Int32]
  mut pos : Int32
  mut next_group : Int32
  mut depth : Int32
  max_depth : Int32
  group_names : Array[(String, Int32)]
  reject_bare_rbracket : Bool
}

///|
fn string_to_codepoints_and_offsets(s : String) -> (Array[Int32], Array[Int32]) {
  let cps : Array[Int32] = []
  let offs : Array[Int32] = []
  let mut idx = 0
  for ch in s {
    let cp = ch.to_int()
    cps.push(cp)
    offs.push(idx)
    idx += if cp > 0xFFFF { 2 } else { 1 }
  }
  offs.push(s.length())
  (cps, offs)
}

///|
fn is_word_cp(cp : Int32) -> Bool {
  (cp >= 0x30 && cp <= 0x39) ||
  (cp >= 0x41 && cp <= 0x5A) ||
  (cp >= 0x61 && cp <= 0x7A) ||
  cp == 0x5F
}

///|
fn class_digit() -> Array[(Int32, Int32)] {
  [(0x30, 0x39)]
}

///|
fn class_word() -> Array[(Int32, Int32)] {
  [(0x30, 0x39), (0x41, 0x5A), (0x5F, 0x5F), (0x61, 0x7A)]
}

///|
fn class_space() -> Array[(Int32, Int32)] {
  [(0x09, 0x0A), (0x0C, 0x0D), (0x20, 0x20)]
}

///|
fn append_negated_ranges(
  out : Array[(Int32, Int32)],
  excluded : Array[(Int32, Int32)],
) -> Unit {
  // Excluded must be sorted and non-overlapping.
  let mut cur = 0
  for r in excluded {
    if cur < r.0 {
      out.push((cur, r.0 - 1))
    }
    cur = r.1 + 1
  }
  if cur <= 0x10FFFF {
    out.push((cur, 0x10FFFF))
  }
}

///|
fn posix_class_ranges(name : String) -> Array[(Int32, Int32)]? {
  match name {
    "alnum" => Some([(0x30, 0x39), (0x41, 0x5A), (0x61, 0x7A)])
    "alpha" => Some([(0x41, 0x5A), (0x61, 0x7A)])
    "ascii" => Some([(0x00, 0x7F)])
    "blank" => Some([(0x09, 0x09), (0x20, 0x20)])
    "cntrl" => Some([(0x00, 0x1F), (0x7F, 0x7F)])
    "digit" => Some([(0x30, 0x39)])
    "graph" => Some([(0x21, 0x7E)])
    "lower" => Some([(0x61, 0x7A)])
    "print" => Some([(0x20, 0x7E)])
    "punct" => Some([(0x21, 0x2F), (0x3A, 0x40), (0x5B, 0x60), (0x7B, 0x7E)])
    "space" => Some([(0x09, 0x0D), (0x20, 0x20)])
    "upper" => Some([(0x41, 0x5A)])
    "word" => Some([(0x30, 0x39), (0x41, 0x5A), (0x5F, 0x5F), (0x61, 0x7A)])
    "xdigit" => Some([(0x30, 0x39), (0x41, 0x46), (0x61, 0x66)])
    _ => None
  }
}

///|
fn unicode_class_ranges(name : String) -> Array[(Int32, Int32)]? {
  match name {
    "ASCII" => Some([(0x00, 0x7F)])
    "L" | "Letter" =>
      Some([
        (0x41, 0x5A),
        (0x61, 0x7A),
        (0xC0, 0xD6),
        (0xD8, 0xF6),
        (0xF8, 0x2FF),
        (0x370, 0x1FFF),
        (0x3040, 0x9FFF),
      ])
    "Lu" => Some([(0x41, 0x5A), (0xC0, 0xD6), (0xD8, 0xDE)])
    "Ll" => Some([(0x61, 0x7A), (0xDF, 0xF6), (0xF8, 0xFF)])
    "N" | "Nd" | "Digit" => Some([(0x30, 0x39)])
    "Z" | "Zs" => Some([(0x20, 0x20), (0xA0, 0xA0)])
    "P" =>
      Some([
        (0x21, 0x23),
        (0x25, 0x2A),
        (0x2C, 0x2F),
        (0x3A, 0x3B),
        (0x3F, 0x40),
        (0x5B, 0x5D),
        (0x5F, 0x5F),
        (0x7B, 0x7B),
        (0x7D, 0x7D),
      ])
    "S" =>
      Some([
        (0x24, 0x24),
        (0x2B, 0x2B),
        (0x3C, 0x3E),
        (0x5E, 0x5E),
        (0x60, 0x60),
        (0x7C, 0x7C),
        (0x7E, 0x7E),
      ])
    _ => None
  }
}

///|
fn ReParser::peek(self : ReParser) -> Int32? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn ReParser::next(self : ReParser) -> Int32? {
  if self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    self.pos += 1
    Some(c)
  } else {
    None
  }
}

///|
fn ReParser::enter_group(self : ReParser) -> Unit raise PatternError {
  self.depth += 1
  if self.depth > self.max_depth {
    raise NestingTooDeep(max_depth=self.max_depth)
  }
}

///|
fn ReParser::leave_group(self : ReParser) -> Unit {
  self.depth -= 1
}

///|
fn ReParser::parse_hex_digits(
  self : ReParser,
  count : Int32,
) -> Int32 raise PatternError {
  let mut val = 0
  for _ in 0..<count {
    guard self.next() is Some(c) else {
      raise SyntaxError(message="incomplete hex escape")
    }
    let d = hex_nibble(c)
    if d < 0 {
      raise SyntaxError(message="invalid hex digit in escape")
    }
    val = (val << 4) | d
  }
  val
}

///|
fn ReParser::parse_class_escape(
  self : ReParser,
  out : Array[(Int32, Int32)],
) -> Int32? raise PatternError {
  guard self.next() is Some(c) else {
    raise SyntaxError(message="trailing backslash in character class")
  }
  match c {
    0x64 => {
      for r in class_digit() {
        out.push(r)
      }
      None
    }
    0x44 => {
      append_negated_ranges(out, class_digit())
      None
    }
    0x77 => {
      for r in class_word() {
        out.push(r)
      }
      None
    }
    0x57 => {
      append_negated_ranges(out, class_word())
      None
    }
    0x73 => {
      for r in class_space() {
        out.push(r)
      }
      None
    }
    0x53 => {
      append_negated_ranges(out, class_space())
      None
    }
    0x6E => Some(0x0A)
    0x72 => Some(0x0D)
    0x74 => Some(0x09)
    0x66 => Some(0x0C)
    0x76 => Some(0x0B)
    0x61 => Some(0x07)
    0x78 =>
      if self.peek() == Some(0x7B) {
        let _ = self.next()
        let mut val = 0
        let mut count = 0
        while self.peek() is Some(hc) && hc != 0x7D {
          let d = hex_nibble(hc)
          if d < 0 {
            raise SyntaxError(message="invalid hex escape")
          }
          val = (val << 4) | d
          count += 1
          let _ = self.next()
        }
        if count == 0 || self.next() != Some(0x7D) || val > 0x10FFFF {
          raise SyntaxError(message="invalid \\x{} escape")
        }
        Some(val)
      } else {
        Some(self.parse_hex_digits(2))
      }
    0x70 | 0x50 => {
      let neg = c == 0x50
      let name = if self.peek() == Some(0x7B) {
        let _ = self.next()
        let buf = StringBuilder()
        while self.peek() is Some(pc) && pc != 0x7D {
          buf.write_char(Int32::unsafe_to_char(pc))
          let _ = self.next()
        }
        if self.next() != Some(0x7D) {
          raise SyntaxError(message="unclosed \\p{...}")
        }
        buf.to_string()
      } else {
        guard self.next() is Some(pc) else {
          raise SyntaxError(message="truncated \\p")
        }
        let buf = StringBuilder()
        buf.write_char(Int32::unsafe_to_char(pc))
        buf.to_string()
      }
      guard unicode_class_ranges(name) is Some(ranges) else {
        raise SyntaxError(message="unknown character class \\p{\{name}}")
      }
      if neg {
        append_negated_ranges(out, ranges)
      } else {
        for r in ranges {
          out.push(r)
        }
      }
      None
    }
    _ => Some(c)
  }
}

///|
fn ReParser::parse_char_class(
  self : ReParser,
  flags : ReFlags,
) -> ReAst raise PatternError {
  // '[' already consumed
  let negated = if self.peek() == Some(0x5E) {
    let _ = self.next()
    true
  } else {
    false
  }
  let ranges : Array[(Int32, Int32)] = []
  let mut first = true
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == 0x5D && !first {
      self.pos += 1
      return Class({
        ranges: ReadOnlyArray::from_array(ranges),
        negated,
        ignore_case: flags.ignore_case,
      })
    }
    first = false
    // Check POSIX class `[:name:]` or `[:^name:]`
    if c == 0x5B &&
      self.pos + 1 < self.chars.length() &&
      self.chars[self.pos + 1] == 0x3A {
      let mut j = self.pos + 2
      let mut pneg = false
      if j < self.chars.length() && self.chars[j] == 0x5E {
        pneg = true
        j += 1
      }
      let buf = StringBuilder()
      let mut closed = false
      while j + 1 < self.chars.length() {
        if self.chars[j] == 0x3A && self.chars[j + 1] == 0x5D {
          closed = true
          break
        }
        buf.write_char(Int32::unsafe_to_char(self.chars[j]))
        j += 1
      }
      if closed {
        let pname = buf.to_string()
        guard posix_class_ranges(pname) is Some(pranges) else {
          raise SyntaxError(
            message="invalid POSIX character class [:\{pname}:]",
          )
        }
        if pneg {
          append_negated_ranges(ranges, pranges)
        } else {
          for r in pranges {
            ranges.push(r)
          }
        }
        self.pos = j + 2
        continue
      }
    }
    let start_cp : Int32? = if c == 0x5C {
      self.pos += 1
      self.parse_class_escape(ranges)
    } else {
      self.pos += 1
      Some(c)
    }
    match start_cp {
      None => ()
      Some(lo) =>
        if self.pos + 1 < self.chars.length() &&
          self.chars[self.pos] == 0x2D &&
          self.chars[self.pos + 1] != 0x5D {
          self.pos += 1 // consume '-'
          let hi_opt : Int32? = if self.chars[self.pos] == 0x5C {
            self.pos += 1
            self.parse_class_escape(ranges)
          } else {
            let hc = self.chars[self.pos]
            self.pos += 1
            Some(hc)
          }
          match hi_opt {
            None => raise SyntaxError(message="invalid character class range")
            Some(hi) => {
              if lo > hi {
                raise SyntaxError(message="invalid character class range")
              }
              ranges.push((lo, hi))
            }
          }
        } else {
          ranges.push((lo, lo))
        }
    }
  }
  raise SyntaxError(message="missing closing ']' in character class")
}

///|
fn ReParser::parse_alt(
  self : ReParser,
  flags : ReFlags,
) -> ReAst raise PatternError {
  let branches : Array[ReAst] = [self.parse_seq(flags)]
  while self.peek() == Some(0x7C) {
    let _ = self.next()
    branches.push(self.parse_seq(flags))
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    Alt(branches)
  }
}

///|
fn ReParser::parse_seq(
  self : ReParser,
  initial_flags : ReFlags,
) -> ReAst raise PatternError {
  let mut flags = initial_flags
  let items : Array[ReAst] = []
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == 0x7C || c == 0x29 {
      break
    }
    if c == 0x5D && self.reject_bare_rbracket {
      raise SyntaxError(
        message="set-close ']' with no preceding '[': the input provided is invalid",
      )
    }
    // Check inline flag-only directive `(?imsU-imsU)` or scoped group `(?...)`
    if c == 0x28 &&
      self.pos + 1 < self.chars.length() &&
      self.chars[self.pos + 1] == 0x3F {
      match self.try_parse_group_header(flags) {
        FlagOnly(new_flags) => {
          flags = new_flags
          continue
        }
        ScopedGroup(scoped_flags, cap_idx) => {
          self.enter_group()
          let inner = self.parse_alt(scoped_flags)
          self.leave_group()
          if self.next() != Some(0x29) {
            raise SyntaxError(message="missing closing ')'")
          }
          let atom = match cap_idx {
            Some(idx) => Capture(idx, inner)
            None => inner
          }
          items.push(self.parse_quantifier(atom, flags))
          continue
        }
      }
    }
    let atom = self.parse_atom(flags)
    items.push(self.parse_quantifier(atom, flags))
  }
  if items.is_empty() {
    Empty
  } else if items.length() == 1 {
    items[0]
  } else {
    Seq(items)
  }
}

///|
priv enum ReGroupHeader {
  FlagOnly(ReFlags)
  ScopedGroup(ReFlags, Int32?)
}

///|
fn ReParser::try_parse_group_header(
  self : ReParser,
  flags : ReFlags,
) -> ReGroupHeader raise PatternError {
  self.pos += 2
  guard self.peek() is Some(c) else {
    raise SyntaxError(message="invalid or unsupported Perl syntax")
  }
  if c == 0x3A {
    let _ = self.next()
    return ScopedGroup(flags, None)
  }
  if c == 0x50 {
    let _ = self.next()
    if self.next() != Some(0x3C) {
      raise SyntaxError(message="invalid named capture group")
    }
    let buf = StringBuilder()
    while self.peek() is Some(nc) && nc != 0x3E {
      if !is_word_cp(nc) {
        raise SyntaxError(message="invalid named capture group")
      }
      buf.write_char(Int32::unsafe_to_char(nc))
      let _ = self.next()
    }
    let name = buf.to_string()
    if name.is_empty() || self.next() != Some(0x3E) {
      raise SyntaxError(message="invalid named capture group")
    }
    let idx = self.next_group
    self.next_group += 1
    self.group_names.push((name, idx))
    return ScopedGroup(flags, Some(idx))
  }
  let mut f = flags
  let mut neg = false
  let mut saw_flag = false
  while self.peek() is Some(fc) {
    if fc == 0x29 {
      if !saw_flag {
        raise SyntaxError(message="invalid flag group")
      }
      let _ = self.next()
      return FlagOnly(f)
    } else if fc == 0x3A {
      let _ = self.next()
      return ScopedGroup(f, None)
    } else if fc == 0x2D && !neg {
      neg = true
      let _ = self.next()
    } else if fc == 0x69 {
      f = { ..f, ignore_case: !neg, }
      saw_flag = true
      let _ = self.next()
    } else if fc == 0x6D {
      f = { ..f, multiline: !neg, }
      saw_flag = true
      let _ = self.next()
    } else if fc == 0x73 {
      f = { ..f, dotall: !neg, }
      saw_flag = true
      let _ = self.next()
    } else if fc == 0x55 {
      f = { ..f, ungreedy: !neg, }
      saw_flag = true
      let _ = self.next()
    } else {
      raise SyntaxError(message="invalid or unsupported Perl syntax")
    }
  }
  raise SyntaxError(message="unclosed flag group")
}

///|
fn ReParser::parse_atom(
  self : ReParser,
  flags : ReFlags,
) -> ReAst raise PatternError {
  guard self.next() is Some(c) else {
    raise SyntaxError(message="unexpected end of pattern")
  }
  match c {
    0x2A | 0x2B | 0x3F =>
      raise SyntaxError(message="missing argument to repetition operator")
    0x2E => Any(flags.dotall)
    0x5E => Assert(if flags.multiline { StartLine } else { StartText })
    0x24 => Assert(if flags.multiline { EndLine } else { EndText })
    0x5B => self.parse_char_class(flags)
    0x28 => {
      self.enter_group()
      let idx = self.next_group
      self.next_group += 1
      let inner = self.parse_alt(flags)
      self.leave_group()
      if self.next() != Some(0x29) {
        raise SyntaxError(message="missing closing ')'")
      }
      Capture(idx, inner)
    }
    0x5C => {
      guard self.next() is Some(ec) else {
        raise SyntaxError(message="trailing backslash at end of expression")
      }
      match ec {
        0x41 => Assert(StartText)
        0x7A => Assert(EndText)
        0x62 => Assert(WordBoundary)
        0x42 => Assert(NonWordBoundary)
        0x64 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_digit()),
            negated: false,
            ignore_case: false,
          })
        0x44 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_digit()),
            negated: true,
            ignore_case: false,
          })
        0x77 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_word()),
            negated: false,
            ignore_case: false,
          })
        0x57 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_word()),
            negated: true,
            ignore_case: false,
          })
        0x73 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_space()),
            negated: false,
            ignore_case: false,
          })
        0x53 =>
          Class({
            ranges: ReadOnlyArray::from_array(class_space()),
            negated: true,
            ignore_case: false,
          })
        0x6E => Lit(0x0A, false)
        0x72 => Lit(0x0D, false)
        0x74 => Lit(0x09, false)
        0x66 => Lit(0x0C, false)
        0x76 => Lit(0x0B, false)
        0x61 => Lit(0x07, false)
        0x78 =>
          if self.peek() == Some(0x7B) {
            let _ = self.next()
            let mut val = 0
            let mut count = 0
            while self.peek() is Some(hc) && hc != 0x7D {
              let d = hex_nibble(hc)
              if d < 0 {
                raise SyntaxError(message="invalid hex escape")
              }
              val = (val << 4) | d
              count += 1
              let _ = self.next()
            }
            if count == 0 || self.next() != Some(0x7D) || val > 0x10FFFF {
              raise SyntaxError(message="invalid \\x{} escape")
            }
            Lit(val, flags.ignore_case)
          } else {
            Lit(self.parse_hex_digits(2), flags.ignore_case)
          }
        0x70 | 0x50 => {
          let neg = ec == 0x50
          let name = if self.peek() == Some(0x7B) {
            let _ = self.next()
            let buf = StringBuilder()
            while self.peek() is Some(pc) && pc != 0x7D {
              buf.write_char(Int32::unsafe_to_char(pc))
              let _ = self.next()
            }
            if self.next() != Some(0x7D) {
              raise SyntaxError(message="unclosed \\p{...}")
            }
            buf.to_string()
          } else {
            guard self.next() is Some(pc) else {
              raise SyntaxError(message="truncated \\p")
            }
            let buf = StringBuilder()
            buf.write_char(Int32::unsafe_to_char(pc))
            buf.to_string()
          }
          guard unicode_class_ranges(name) is Some(ranges) else {
            raise SyntaxError(message="unknown character class \\p{\{name}}")
          }
          Class({
            ranges: ReadOnlyArray::from_array(ranges),
            negated: neg,
            ignore_case: flags.ignore_case,
          })
        }
        0x51 => {
          let lits : Array[ReAst] = []
          while self.pos < self.chars.length() {
            if self.chars[self.pos] == 0x5C &&
              self.pos + 1 < self.chars.length() &&
              self.chars[self.pos + 1] == 0x45 {
              self.pos += 2
              break
            }
            lits.push(Lit(self.chars[self.pos], flags.ignore_case))
            self.pos += 1
          }
          if lits.is_empty() {
            Empty
          } else if lits.length() == 1 {
            lits[0]
          } else {
            Seq(lits)
          }
        }
        _ =>
          if (ec >= 0x30 && ec <= 0x39) ||
            (ec >= 0x41 && ec <= 0x5A) ||
            (ec >= 0x61 && ec <= 0x7A) {
            raise SyntaxError(message="invalid escape sequence")
          } else {
            Lit(ec, flags.ignore_case)
          }
      }
    }
    _ => Lit(c, flags.ignore_case)
  }
}

///|
fn ReParser::parse_quantifier(
  self : ReParser,
  atom : ReAst,
  flags : ReFlags,
) -> ReAst raise PatternError {
  guard self.peek() is Some(c) else { return atom }
  let (min_r, max_r) : (Int32, Int32?) = match c {
    0x2A => {
      let _ = self.next()
      (0, None)
    }
    0x2B => {
      let _ = self.next()
      (1, None)
    }
    0x3F => {
      let _ = self.next()
      (0, Some(1))
    }
    0x7B => {
      let save = self.pos
      let _ = self.next()
      let mut min_val = 0
      let mut has_min = false
      while self.peek() is Some(dc) && is_ascii_digit(dc) {
        has_min = true
        if min_val <= 10000 {
          min_val = min_val * 10 + (dc - 0x30)
        }
        let _ = self.next()
      }
      if !has_min {
        self.pos = save
        return atom
      }
      match self.peek() {
        Some(0x7D) => {
          let _ = self.next()
          if min_val > 1000 {
            raise SyntaxError(message="invalid repeat count")
          }
          (min_val, Some(min_val))
        }
        Some(0x2C) => {
          let _ = self.next()
          if self.peek() == Some(0x7D) {
            let _ = self.next()
            if min_val > 1000 {
              raise SyntaxError(message="invalid repeat count")
            }
            (min_val, None)
          } else {
            let mut max_val = 0
            let mut has_max = false
            while self.peek() is Some(dc) && is_ascii_digit(dc) {
              has_max = true
              if max_val <= 10000 {
                max_val = max_val * 10 + (dc - 0x30)
              }
              let _ = self.next()
            }
            if !has_max || self.peek() != Some(0x7D) {
              self.pos = save
              return atom
            }
            let _ = self.next()
            if min_val > 1000 || max_val > 1000 || min_val > max_val {
              raise SyntaxError(message="invalid repeat size")
            }
            (min_val, Some(max_val))
          }
        }
        _ => {
          self.pos = save
          return atom
        }
      }
    }
    _ => return atom
  }
  let mut greedy = !flags.ungreedy
  if self.peek() == Some(0x3F) {
    let _ = self.next()
    greedy = !greedy
  }
  if self.peek() is Some(nc) && (nc == 0x2A || nc == 0x2B || nc == 0x3F) {
    raise SyntaxError(message="invalid nested repetition operator")
  }
  Repeat(atom, min_r, max_r, greedy)
}

///|
fn parse_regex_ast(
  pattern : String,
  reject_bare_rbracket : Bool,
  max_depth : Int32,
) -> (ReAst, Int32, Array[(String, Int32)]) raise PatternError {
  let (chars, _) = string_to_codepoints_and_offsets(pattern)
  let parser : ReParser = {
    chars,
    pos: 0,
    next_group: 1,
    depth: 0,
    max_depth,
    group_names: [],
    reject_bare_rbracket,
  }
  let flags : ReFlags = {
    ignore_case: false,
    multiline: false,
    dotall: false,
    ungreedy: false,
  }
  let ast = parser.parse_alt(flags)
  if parser.pos < parser.chars.length() {
    raise SyntaxError(message="unexpected ')'")
  }
  (ast, parser.next_group - 1, parser.group_names)
}

///|
priv struct EmitState {
  insts : Array[ReInst]
  max_instructions : Int32
  mut visits : Int32
  max_visits : Int32
}

///|
fn EmitState::new(max_instructions : Int32) -> EmitState {
  let max_visits = if max_instructions > 500_000_000 {
    2_000_000_000
  } else {
    max_instructions * 4
  }
  { insts: [], max_instructions, visits: 0, max_visits, }
}

///|
fn EmitState::push(self : EmitState, inst : ReInst) -> Unit raise PatternError {
  if self.insts.length() >= self.max_instructions {
    raise ProgramTooLarge(max_instructions=self.max_instructions)
  }
  self.insts.push(inst)
}

///|
fn EmitState::tick_visit(self : EmitState) -> Unit raise PatternError {
  if self.visits >= self.max_visits {
    raise ProgramTooLarge(max_instructions=self.max_instructions)
  }
  self.visits += 1
}

///|
fn emit_re(ast : ReAst, state : EmitState) -> Unit raise PatternError {
  state.tick_visit()
  match ast {
    Empty => ()
    Lit(cp, ic) => state.push(Char(cp, ic))
    Any(dotall) => state.push(Any(dotall))
    Class(cc) => state.push(Class(cc))
    Assert(a) => state.push(Assert(a))
    Seq(items) =>
      for it in items {
        emit_re(it, state)
      }
    Alt(branches) => {
      if branches.is_empty() {
        return
      }
      if branches.length() == 1 {
        emit_re(branches[0], state)
        return
      }
      let jmp_patches : Array[Int32] = []
      for i in 0..<branches.length() {
        if i + 1 < branches.length() {
          let split_idx = state.insts.length()
          state.push(Split(split_idx + 1, 0))
          emit_re(branches[i], state)
          let jmp_idx = state.insts.length()
          state.push(Jmp(0))
          jmp_patches.push(jmp_idx)
          state.insts[split_idx] = Split(split_idx + 1, state.insts.length())
        } else {
          emit_re(branches[i], state)
        }
      }
      let end_pc = state.insts.length()
      for j in jmp_patches {
        state.insts[j] = Jmp(end_pc)
      }
    }
    Capture(idx, body) => {
      state.push(Save(idx * 2))
      emit_re(body, state)
      state.push(Save(idx * 2 + 1))
    }
    Repeat(child, min_r, max_opt, greedy) => {
      if child is Empty {
        return
      }
      for _ in 0..<min_r {
        emit_re(child, state)
      }
      match max_opt {
        Some(max_r) => {
          let opt_count = max_r - min_r
          for _ in 0..<opt_count {
            let split_idx = state.insts.length()
            state.push(Split(0, 0))
            let body_start = state.insts.length()
            emit_re(child, state)
            let after = state.insts.length()
            state.insts[split_idx] = if greedy {
              Split(body_start, after)
            } else {
              Split(after, body_start)
            }
          }
        }
        None => {
          let split_idx = state.insts.length()
          state.push(Split(0, 0))
          let body_start = state.insts.length()
          emit_re(child, state)
          state.push(Jmp(split_idx))
          let after = state.insts.length()
          state.insts[split_idx] = if greedy {
            Split(body_start, after)
          } else {
            Split(after, body_start)
          }
        }
      }
    }
  }
}

///|
/// Compiles an RE2 regular expression under the given `PatternLimits`.
pub fn RegexPattern::compile(
  pattern : String,
  reject_bare_rbracket~ : Bool = false,
  limits~ : PatternLimits = PatternLimits::default(),
) -> RegexPattern raise PatternError {
  check_pattern_length(pattern, limits)
  let (ast, num_groups, group_names) = parse_regex_ast(
    pattern,
    reject_bare_rbracket,
    limits.max_depth,
  )
  let state = EmitState::new(limits.max_instructions)
  state.push(Save(0))
  emit_re(ast, state)
  state.push(Save(1))
  state.push(Match)
  {
    source: pattern,
    program: {
      insts: ReadOnlyArray::from_array(state.insts),
      num_groups,
      group_names: ReadOnlyArray::from_array(group_names),
    },
  }
}

///|
fn eval_re_assert(a : ReAssert, chars : Array[Int32], pos : Int32) -> Bool {
  let n = chars.length()
  match a {
    StartText => pos == 0
    EndText => pos == n
    StartLine => pos == 0 || chars[pos - 1] == 0x0A
    EndLine => pos == n || chars[pos] == 0x0A
    WordBoundary => {
      let prev_w = pos > 0 && is_word_cp(chars[pos - 1])
      let next_w = pos < n && is_word_cp(chars[pos])
      prev_w != next_w
    }
    NonWordBoundary => {
      let prev_w = pos > 0 && is_word_cp(chars[pos - 1])
      let next_w = pos < n && is_word_cp(chars[pos])
      prev_w == next_w
    }
  }
}

///|
fn inst_matches_cp(inst : ReInst, cp : Int32) -> Bool {
  match inst {
    Char(target, ic) =>
      if cp == target {
        true
      } else if ic {
        match ascii_swap_case(target) {
          Some(alt) => cp == alt
          None => false
        }
      } else {
        false
      }
    Any(dotall) => dotall || cp != 0x0A
    Class(cc) => cc.matches(cp)
    _ => false
  }
}

///|
priv struct PikeThread {
  pc : Int32
  slots : Array[Int32]
}

///|
fn copy_slots(slots : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = Array::make(slots.length(), -1)
  for i in 0..<slots.length() {
    out[i] = slots[i]
  }
  out
}

///|
fn pike_add_thread(
  prog : ReProgram,
  chars : Array[Int32],
  pos : Int32,
  pc : Int32,
  slots : Array[Int32],
  list : Array[PikeThread],
  visited : Array[Int32],
  gen : Int32,
) -> Unit {
  let stack : Array[(Int32, Array[Int32])] = [(pc, slots)]
  while !stack.is_empty() {
    guard stack.pop() is Some((cur_pc, cur_slots)) else { break }
    if visited[cur_pc] == gen {
      continue
    }
    visited[cur_pc] = gen
    match prog.insts[cur_pc] {
      Jmp(target) => stack.push((target, cur_slots))
      Split(left, right) => {
        stack.push((right, cur_slots))
        stack.push((left, copy_slots(cur_slots)))
      }
      Save(slot) => {
        let next_slots = copy_slots(cur_slots)
        next_slots[slot] = pos
        stack.push((cur_pc + 1, next_slots))
      }
      Assert(a) =>
        if eval_re_assert(a, chars, pos) {
          stack.push((cur_pc + 1, cur_slots))
        }
      _ => list.push({ pc: cur_pc, slots: cur_slots, })
    }
  }
}

///|
fn pike_find_submatch(
  prog : ReProgram,
  chars : Array[Int32],
  start_pos : Int32,
  anchored_at_start : Bool,
) -> Array[Int32]? {
  let n = chars.length()
  let num_slots = (prog.num_groups + 1) * 2
  let visited : Array[Int32] = Array::make(prog.insts.length(), 0)
  let mut gen = 0
  let mut cur : Array[PikeThread] = []
  let mut next : Array[PikeThread] = []
  let mut best : Array[Int32]? = None

  for pos in start_pos..<=n {
    if !anchored_at_start || pos == start_pos {
      if best is None {
        gen += 1
        let init_slots = Array::make(num_slots, -1)
        let seed_visited : Array[Int32] = Array::make(prog.insts.length(), 0)
        for th in cur {
          seed_visited[th.pc] = 1
        }
        pike_add_thread(prog, chars, pos, 0, init_slots, cur, seed_visited, 1)
      }
    }
    if cur.is_empty() {
      if best is Some(_) || anchored_at_start {
        break
      }
      continue
    }
    gen += 1
    next = []
    for th in cur {
      match prog.insts[th.pc] {
        Match => {
          best = Some(th.slots)
          break
        }
        inst =>
          if pos < n && inst_matches_cp(inst, chars[pos]) {
            pike_add_thread(
              prog,
              chars,
              pos + 1,
              th.pc + 1,
              th.slots,
              next,
              visited,
              gen,
            )
          }
      }
    }
    cur = next
  }
  best
}

///|
fn pike_find_all_submatches(
  prog : ReProgram,
  text : String,
  limit : Int32,
) -> Array[Array[Int32]] {
  let (chars, _) = string_to_codepoints_and_offsets(text)
  let out : Array[Array[Int32]] = []
  if limit == 0 {
    return out
  }
  let n = chars.length()
  let mut pos = 0
  let mut last_match_end = -1
  while pos <= n {
    if limit > 0 && out.length() >= limit {
      break
    }
    guard pike_find_submatch(prog, chars, pos, false) is Some(slots) else {
      break
    }
    let m_start = slots[0]
    let m_end = slots[1]
    if m_start == m_end && m_end == last_match_end {
      if pos < n {
        pos += 1
        continue
      } else {
        break
      }
    }
    out.push(slots)
    last_match_end = m_end
    if m_end > m_start {
      pos = m_end
    } else if m_end < n {
      pos = m_end + 1
    } else {
      break
    }
  }
  out
}

///|
fn slice_cp_range(
  text : String,
  offsets : Array[Int32],
  s : Int32,
  e : Int32,
) -> String {
  if s < 0 || e < 0 || s > e {
    return ""
  }
  text.unsafe_substring(start=offsets[s], end=offsets[e])
}

///|
fn expand_regex_replacement(
  prog : ReProgram,
  text : String,
  offsets : Array[Int32],
  slots : Array[Int32],
  repl : String,
) -> String {
  let buf = StringBuilder()
  let n = repl.length()
  let mut i = 0
  while i < n {
    let c = repl.code_unit_at(i).to_int()
    if c == 0x24 && i + 1 < n {
      let next_c = repl.code_unit_at(i + 1).to_int()
      if next_c == 0x24 {
        buf.write_char('$')
        i += 2
        continue
      }
      if next_c == 0x7B {
        match repl.unsafe_substring(start=i + 2, end=n).find("}") {
          Some(rel_end) => {
            let key = repl.unsafe_substring(start=i + 2, end=i + 2 + rel_end)
            i = i + 2 + rel_end + 1
            let mut resolved : Int32? = None
            let mut is_num = !key.is_empty()
            let mut idx_val = 0
            for k in 0..<key.length() {
              let kc = key.code_unit_at(k).to_int()
              if !is_ascii_digit(kc) {
                is_num = false
                break
              }
              idx_val = idx_val * 10 + (kc - 0x30)
            }
            if is_num {
              resolved = Some(idx_val)
            } else {
              for pair in prog.group_names {
                if pair.0 == key {
                  resolved = Some(pair.1)
                  break
                }
              }
            }
            if resolved is Some(g) && g >= 0 && g <= prog.num_groups {
              buf.write_string(
                slice_cp_range(text, offsets, slots[g * 2], slots[g * 2 + 1]),
              )
            }
            continue
          }
          None => ()
        }
      } else if is_word_cp(next_c) {
        let mut j = i + 1
        while j < n && is_word_cp(repl.code_unit_at(j).to_int()) {
          j += 1
        }
        let key = repl.unsafe_substring(start=i + 1, end=j)
        i = j
        let mut resolved : Int32? = None
        let mut is_num = true
        let mut idx_val = 0
        for k in 0..<key.length() {
          let kc = key.code_unit_at(k).to_int()
          if !is_ascii_digit(kc) {
            is_num = false
            break
          }
          idx_val = idx_val * 10 + (kc - 0x30)
        }
        if is_num {
          resolved = Some(idx_val)
        } else {
          for pair in prog.group_names {
            if pair.0 == key {
              resolved = Some(pair.1)
              break
            }
          }
        }
        if resolved is Some(g) && g >= 0 && g <= prog.num_groups {
          buf.write_string(
            slice_cp_range(text, offsets, slots[g * 2], slots[g * 2 + 1]),
          )
        }
        continue
      }
    }
    buf.write_char(Int32::unsafe_to_char(c))
    i += 1
  }
  buf.to_string()
}

///|
/// Reports whether this RE2 pattern matches anywhere in `input`.
pub fn RegexPattern::is_match(self : RegexPattern, input : String) -> Bool {
  let (chars, _) = string_to_codepoints_and_offsets(input)
  pike_find_submatch(self.program, chars, 0, false) is Some(_)
}

///|
/// Reports whether this RE2 pattern matches starting at position `0` of `input`.
pub fn RegexPattern::is_match_at_start(
  self : RegexPattern,
  input : String,
) -> Bool {
  let (chars, _) = string_to_codepoints_and_offsets(input)
  pike_find_submatch(self.program, chars, 0, true) is Some(_)
}

///|
/// Finds up to `limit` non-overlapping matches (all matches when `limit < 0`).
pub fn RegexPattern::find_n(
  self : RegexPattern,
  input : String,
  limit : Int32,
) -> ReadOnlyArray[String] {
  let (_, offsets) = string_to_codepoints_and_offsets(input)
  let matches = pike_find_all_submatches(self.program, input, limit)
  let out : Array[String] = []
  for slots in matches {
    out.push(slice_cp_range(input, offsets, slots[0], slots[1]))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Finds up to `limit` non-overlapping submatch groups (all when `limit < 0`).
pub fn RegexPattern::find_all_submatch_n(
  self : RegexPattern,
  input : String,
  limit : Int32,
) -> ReadOnlyArray[ReadOnlyArray[String]] {
  let (_, offsets) = string_to_codepoints_and_offsets(input)
  let matches = pike_find_all_submatches(self.program, input, limit)
  let out : Array[ReadOnlyArray[String]] = []
  for slots in matches {
    let row : Array[String] = []
    for g in 0..<=self.program.num_groups {
      row.push(slice_cp_range(input, offsets, slots[g * 2], slots[g * 2 + 1]))
    }
    out.push(ReadOnlyArray::from_array(row))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Replaces every match of this pattern in `input` using RE2 replacement syntax.
pub fn RegexPattern::replace_all(
  self : RegexPattern,
  input : String,
  replacement : String,
) -> String {
  let (chars, offsets) = string_to_codepoints_and_offsets(input)
  let matches = pike_find_all_submatches(self.program, input, -1)
  let buf = StringBuilder()
  let mut prev = 0
  for slots in matches {
    let s = slots[0]
    let e = slots[1]
    buf.write_string(slice_cp_range(input, offsets, prev, s))
    buf.write_string(
      expand_regex_replacement(self.program, input, offsets, slots, replacement),
    )
    prev = e
  }
  buf.write_string(slice_cp_range(input, offsets, prev, chars.length()))
  buf.to_string()
}

///|
/// Splits `input` by matches of this pattern.
pub fn RegexPattern::split(
  self : RegexPattern,
  input : String,
) -> ReadOnlyArray[String] {
  let (chars, offsets) = string_to_codepoints_and_offsets(input)
  let matches = pike_find_all_submatches(self.program, input, -1)
  let out : Array[String] = []
  let mut prev = 0
  for slots in matches {
    out.push(slice_cp_range(input, offsets, prev, slots[0]))
    prev = slots[1]
  }
  out.push(slice_cp_range(input, offsets, prev, chars.length()))
  ReadOnlyArray::from_array(out)
}

///|
/// Escapes RE2 regular expression metacharacters in `text`.
pub fn regex_quote_meta(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    match ch {
      '\\'
      | '.'
      | '+'
      | '*'
      | '?'
      | '('
      | ')'
      | '|'
      | '['
      | ']'
      | '{'
      | '}'
      | '^'
      | '$' => {
        buf.write_char('\\')
        buf.write_char(ch)
      }
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Converts an OPA template pattern with custom delimiters into an anchored RE2
/// pattern string.
pub fn regex_template_to_pattern(
  template : String,
  delim_start : String,
  delim_end : String,
) -> String raise PatternError {
  if delim_start.is_empty() || delim_end.is_empty() {
    raise SyntaxError(message="delimiter cannot be empty")
  }
  let buf = StringBuilder()
  buf.write_string("\\A")
  let mut rest = template
  while !rest.is_empty() {
    match rest.find(delim_start) {
      None => {
        buf.write_string(regex_quote_meta(rest))
        break
      }
      Some(s_idx) => {
        if s_idx > 0 {
          buf.write_string(
            regex_quote_meta(rest.unsafe_substring(start=0, end=s_idx)),
          )
        }
        let after_start = rest.unsafe_substring(
          start=s_idx + delim_start.length(),
          end=rest.length(),
        )
        let mut depth = 1
        let mut pos = 0
        let mut found_end = -1
        while pos < after_start.length() {
          if delim_start != delim_end &&
            after_start
            .unsafe_substring(start=pos, end=after_start.length())
            .has_prefix(delim_start) {
            depth += 1
            pos += delim_start.length()
          } else if after_start
            .unsafe_substring(start=pos, end=after_start.length())
            .has_prefix(delim_end) {
            depth -= 1
            if depth == 0 {
              found_end = pos
              break
            }
            pos += delim_end.length()
          } else {
            pos += 1
          }
        }
        if found_end < 0 {
          raise SyntaxError(message="unbalanced template delimiters")
        }
        let inner = after_start.unsafe_substring(start=0, end=found_end)
        buf.write_string("(?:")
        buf.write_string(inner)
        buf.write_char(')')
        rest = after_start.unsafe_substring(
          start=found_end + delim_end.length(),
          end=after_start.length(),
        )
      }
    }
  }
  buf.write_string("\\z")
  buf.to_string()
}

///|
fn insts_have_common_char(a : ReInst, b : ReInst) -> Bool {
  let candidates : Array[Int32] = [
    0x00, 0x0A, 0x20, 0x30, 0x41, 0x61, 0x7F, 0x80,
  ]
  let push_inst_points = fn(inst : ReInst) {
    match inst {
      Char(cp, ic) => {
        candidates.push(cp)
        if cp > 0 {
          candidates.push(cp - 1)
        }
        if cp < 0x10FFFF {
          candidates.push(cp + 1)
        }
        if ic {
          if ascii_swap_case(cp) is Some(sw) {
            candidates.push(sw)
          }
        }
      }
      Class(cc) =>
        for r in cc.ranges {
          candidates.push(r.0)
          candidates.push(r.1)
          if r.0 > 0 {
            candidates.push(r.0 - 1)
          }
          if r.1 < 0x10FFFF {
            candidates.push(r.1 + 1)
          }
        }
      _ => ()
    }
  }
  push_inst_points(a)
  push_inst_points(b)
  for cp in candidates {
    if inst_matches_cp(a, cp) && inst_matches_cp(b, cp) {
      return true
    }
  }
  false
}

///|
fn nfa_epsilon_closure(prog : ReProgram, start : Int32) -> Array[Int32] {
  let visited : Array[Bool] = Array::make(prog.insts.length(), false)
  let stack : Array[Int32] = [start]
  let out : Array[Int32] = []
  while !stack.is_empty() {
    guard stack.pop() is Some(pc) else { break }
    if visited[pc] {
      continue
    }
    visited[pc] = true
    match prog.insts[pc] {
      Jmp(t) => stack.push(t)
      Split(l, r) => {
        stack.push(r)
        stack.push(l)
      }
      Save(_) | Assert(_) => stack.push(pc + 1)
      _ => out.push(pc)
    }
  }
  out
}

///|
/// Decides regular-language intersection non-emptiness between two compiled
/// patterns via product-automaton BFS over their Thompson NFAs.
pub fn RegexPattern::intersects(
  self : RegexPattern,
  other : RegexPattern,
) -> Bool {
  let prog1 = self.program
  let prog2 = other.program
  let n2 = prog2.insts.length()
  let visited : Map[Int32, Bool] = Map([])
  let queue : Array[(Int32, Int32)] = []
  let c1_init = nfa_epsilon_closure(prog1, 0)
  let c2_init = nfa_epsilon_closure(prog2, 0)
  for s1 in c1_init {
    for s2 in c2_init {
      let key = s1 * n2 + s2
      if !visited.contains(key) {
        visited.set(key, true)
        queue.push((s1, s2))
      }
    }
  }
  let mut head = 0
  let max_states = 50_000
  while head < queue.length() && head < max_states {
    let (s1, s2) = queue[head]
    head += 1
    match (prog1.insts[s1], prog2.insts[s2]) {
      (Match, Match) => return true
      (Match, _) | (_, Match) => continue
      (i1, i2) =>
        if insts_have_common_char(i1, i2) {
          let next1 = nfa_epsilon_closure(prog1, s1 + 1)
          let next2 = nfa_epsilon_closure(prog2, s2 + 1)
          for t1 in next1 {
            for t2 in next2 {
              let key = t1 * n2 + t2
              if !visited.contains(key) && visited.length() < max_states {
                visited.set(key, true)
                queue.push((t1, t2))
              }
            }
          }
        }
    }
  }
  false
}
