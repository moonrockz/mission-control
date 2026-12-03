///|
/// Character class represented as inclusive Unicode codepoint ranges.
priv struct CharClass {
  ranges : Array[(Int32, Int32)]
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
/// Compiled linear-time RE2 NFA program.
priv struct ReProgram {
  insts : Array[ReInst]
  num_groups : Int32
  group_names : Array[(String, Int32)]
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
fn ReParser::parse_hex_digits(
  self : ReParser,
  count : Int32,
) -> Result[Int32, String] {
  let mut val = 0
  for _ in 0..<count {
    guard self.next() is Some(c) else { return Err("incomplete hex escape") }
    let d = hex_nibble(c)
    if d < 0 {
      return Err("invalid hex digit in escape")
    }
    val = (val << 4) | d
  }
  Ok(val)
}

///|
fn ReParser::parse_class_escape(
  self : ReParser,
  out : Array[(Int32, Int32)],
) -> Result[Int32?, String] {
  guard self.next() is Some(c) else {
    return Err("trailing backslash in character class")
  }
  match c {
    0x64 => {
      // \d
      for r in class_digit() {
        out.push(r)
      }
      Ok(None)
    }
    0x44 => {
      // \D
      append_negated_ranges(out, class_digit())
      Ok(None)
    }
    0x77 => {
      // \w
      for r in class_word() {
        out.push(r)
      }
      Ok(None)
    }
    0x57 => {
      // \W
      append_negated_ranges(out, class_word())
      Ok(None)
    }
    0x73 => {
      // \s
      for r in class_space() {
        out.push(r)
      }
      Ok(None)
    }
    0x53 => {
      // \S
      append_negated_ranges(out, class_space())
      Ok(None)
    }
    0x6E => Ok(Some(0x0A))
    0x72 => Ok(Some(0x0D))
    0x74 => Ok(Some(0x09))
    0x66 => Ok(Some(0x0C))
    0x76 => Ok(Some(0x0B))
    0x61 => Ok(Some(0x07))
    0x78 =>
      // \xHH or \x{H+}
      if self.peek() == Some(0x7B) {
        let _ = self.next()
        let mut val = 0
        let mut count = 0
        while self.peek() is Some(hc) && hc != 0x7D {
          let d = hex_nibble(hc)
          if d < 0 {
            return Err("invalid hex escape")
          }
          val = (val << 4) | d
          count += 1
          let _ = self.next()
        }
        if count == 0 || self.next() != Some(0x7D) || val > 0x10FFFF {
          return Err("invalid \\x{} escape")
        }
        Ok(Some(val))
      } else {
        match self.parse_hex_digits(2) {
          Ok(v) => Ok(Some(v))
          Err(e) => Err(e)
        }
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
          return Err("unclosed \\p{...}")
        }
        buf.to_string()
      } else {
        guard self.next() is Some(pc) else { return Err("truncated \\p") }
        let buf = StringBuilder()
        buf.write_char(Int32::unsafe_to_char(pc))
        buf.to_string()
      }
      guard unicode_class_ranges(name) is Some(ranges) else {
        return Err("unknown character class \\p{\{name}}")
      }
      if neg {
        append_negated_ranges(out, ranges)
      } else {
        for r in ranges {
          out.push(r)
        }
      }
      Ok(None)
    }
    _ => Ok(Some(c))
  }
}

///|
fn ReParser::parse_char_class(
  self : ReParser,
  flags : ReFlags,
) -> Result[ReAst, String] {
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
      return Ok(Class({ ranges, negated, ignore_case: flags.ignore_case, }))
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
          return Err("invalid POSIX character class [:\{pname}:]")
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
      match self.parse_class_escape(ranges) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    } else {
      self.pos += 1
      Some(c)
    }
    match start_cp {
      None => ()
      Some(lo) =>
        // Check for range `lo-hi` (only if `-` is not followed by `]`)
        if self.pos + 1 < self.chars.length() &&
          self.chars[self.pos] == 0x2D &&
          self.chars[self.pos + 1] != 0x5D {
          self.pos += 1 // consume '-'
          let hi_res : Result[Int32?, String] = if self.chars[self.pos] == 0x5C {
            self.pos += 1
            self.parse_class_escape(ranges)
          } else {
            let hc = self.chars[self.pos]
            self.pos += 1
            Ok(Some(hc))
          }
          match hi_res {
            Err(e) => return Err(e)
            Ok(None) => return Err("invalid character class range")
            Ok(Some(hi)) => {
              if lo > hi {
                return Err("invalid character class range")
              }
              ranges.push((lo, hi))
            }
          }
        } else {
          ranges.push((lo, lo))
        }
    }
  }
  Err("missing closing ']' in character class")
}

///|
fn ReParser::parse_alt(
  self : ReParser,
  flags : ReFlags,
) -> Result[ReAst, String] {
  let branches : Array[ReAst] = []
  match self.parse_seq(flags) {
    Ok(first) => branches.push(first)
    Err(e) => return Err(e)
  }
  while self.peek() == Some(0x7C) {
    let _ = self.next()
    match self.parse_seq(flags) {
      Ok(b) => branches.push(b)
      Err(e) => return Err(e)
    }
  }
  if branches.length() == 1 {
    Ok(branches[0])
  } else {
    Ok(Alt(branches))
  }
}

///|
fn ReParser::parse_seq(
  self : ReParser,
  initial_flags : ReFlags,
) -> Result[ReAst, String] {
  let mut flags = initial_flags
  let items : Array[ReAst] = []
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == 0x7C || c == 0x29 {
      break
    }
    if c == 0x5D && self.reject_bare_rbracket {
      return Err(
        "set-close ']' with no preceding '[': the input provided is invalid",
      )
    }
    // Check inline flag-only directive `(?imsU-imsU)` or scoped group `(?...)`
    if c == 0x28 &&
      self.pos + 1 < self.chars.length() &&
      self.chars[self.pos + 1] == 0x3F {
      match self.try_parse_group_header(flags) {
        Err(e) => return Err(e)
        Ok(FlagOnly(new_flags)) => {
          flags = new_flags
          continue
        }
        Ok(ScopedGroup(scoped_flags, cap_idx)) => {
          let inner = match self.parse_alt(scoped_flags) {
            Ok(a) => a
            Err(e) => return Err(e)
          }
          if self.next() != Some(0x29) {
            return Err("missing closing ')'")
          }
          let atom = match cap_idx {
            Some(idx) => Capture(idx, inner)
            None => inner
          }
          match self.parse_quantifier(atom, flags) {
            Ok(q) => items.push(q)
            Err(e) => return Err(e)
          }
          continue
        }
      }
    }
    let atom = match self.parse_atom(flags) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    match self.parse_quantifier(atom, flags) {
      Ok(q) => items.push(q)
      Err(e) => return Err(e)
    }
  }
  if items.is_empty() {
    Ok(Empty)
  } else if items.length() == 1 {
    Ok(items[0])
  } else {
    Ok(Seq(items))
  }
}

///|
priv enum ReGroupHeader {
  FlagOnly(ReFlags)
  ScopedGroup(ReFlags, Int32?)
}

///|
/// Parses `(?...)` header after verifying `(` followed by `?`.
fn ReParser::try_parse_group_header(
  self : ReParser,
  flags : ReFlags,
) -> Result[ReGroupHeader, String] {
  // Consume "(?"
  self.pos += 2
  guard self.peek() is Some(c) else {
    return Err("invalid or unsupported Perl syntax")
  }
  if c == 0x3A {
    // (?:...)
    let _ = self.next()
    return Ok(ScopedGroup(flags, None))
  }
  if c == 0x50 {
    // (?P<name>...)
    let _ = self.next()
    if self.next() != Some(0x3C) {
      return Err("invalid named capture group")
    }
    let buf = StringBuilder()
    while self.peek() is Some(nc) && nc != 0x3E {
      if !is_word_cp(nc) {
        return Err("invalid named capture group")
      }
      buf.write_char(Int32::unsafe_to_char(nc))
      let _ = self.next()
    }
    let name = buf.to_string()
    if name.is_empty() || self.next() != Some(0x3E) {
      return Err("invalid named capture group")
    }
    let idx = self.next_group
    self.next_group += 1
    self.group_names.push((name, idx))
    return Ok(ScopedGroup(flags, Some(idx)))
  }
  // Parse flags `(?imsU-imsU)` or `(?imsU-imsU:...)`
  let mut f = flags
  let mut neg = false
  let mut saw_flag = false
  while self.peek() is Some(fc) {
    if fc == 0x29 {
      if !saw_flag {
        return Err("invalid flag group")
      }
      let _ = self.next()
      return Ok(FlagOnly(f))
    } else if fc == 0x3A {
      let _ = self.next()
      return Ok(ScopedGroup(f, None))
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
      return Err("invalid or unsupported Perl syntax")
    }
  }
  Err("unclosed flag group")
}

///|
fn ReParser::parse_atom(
  self : ReParser,
  flags : ReFlags,
) -> Result[ReAst, String] {
  guard self.next() is Some(c) else { return Err("unexpected end of pattern") }
  match c {
    0x2A | 0x2B | 0x3F => Err("missing argument to repetition operator")
    0x2E => Ok(Any(flags.dotall))
    0x5E => Ok(Assert(if flags.multiline { StartLine } else { StartText }))
    0x24 => Ok(Assert(if flags.multiline { EndLine } else { EndText }))
    0x5B => self.parse_char_class(flags)
    0x28 => {
      let idx = self.next_group
      self.next_group += 1
      let inner = match self.parse_alt(flags) {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      if self.next() != Some(0x29) {
        return Err("missing closing ')'")
      }
      Ok(Capture(idx, inner))
    }
    0x5C => {
      guard self.next() is Some(ec) else {
        return Err("trailing backslash at end of expression")
      }
      match ec {
        0x41 => Ok(Assert(StartText))
        0x7A => Ok(Assert(EndText))
        0x62 => Ok(Assert(WordBoundary))
        0x42 => Ok(Assert(NonWordBoundary))
        0x64 =>
          Ok(
            Class({ ranges: class_digit(), negated: false, ignore_case: false, }),
          )
        0x44 =>
          Ok(
            Class({ ranges: class_digit(), negated: true, ignore_case: false, }),
          )
        0x77 =>
          Ok(
            Class({ ranges: class_word(), negated: false, ignore_case: false, }),
          )
        0x57 =>
          Ok(
            Class({ ranges: class_word(), negated: true, ignore_case: false, }),
          )
        0x73 =>
          Ok(
            Class({ ranges: class_space(), negated: false, ignore_case: false, }),
          )
        0x53 =>
          Ok(
            Class({ ranges: class_space(), negated: true, ignore_case: false, }),
          )
        0x6E => Ok(Lit(0x0A, false))
        0x72 => Ok(Lit(0x0D, false))
        0x74 => Ok(Lit(0x09, false))
        0x66 => Ok(Lit(0x0C, false))
        0x76 => Ok(Lit(0x0B, false))
        0x61 => Ok(Lit(0x07, false))
        0x78 =>
          if self.peek() == Some(0x7B) {
            let _ = self.next()
            let mut val = 0
            let mut count = 0
            while self.peek() is Some(hc) && hc != 0x7D {
              let d = hex_nibble(hc)
              if d < 0 {
                return Err("invalid hex escape")
              }
              val = (val << 4) | d
              count += 1
              let _ = self.next()
            }
            if count == 0 || self.next() != Some(0x7D) || val > 0x10FFFF {
              return Err("invalid \\x{} escape")
            }
            Ok(Lit(val, flags.ignore_case))
          } else {
            match self.parse_hex_digits(2) {
              Ok(v) => Ok(Lit(v, flags.ignore_case))
              Err(e) => Err(e)
            }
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
              return Err("unclosed \\p{...}")
            }
            buf.to_string()
          } else {
            guard self.next() is Some(pc) else { return Err("truncated \\p") }
            let buf = StringBuilder()
            buf.write_char(Int32::unsafe_to_char(pc))
            buf.to_string()
          }
          guard unicode_class_ranges(name) is Some(ranges) else {
            return Err("unknown character class \\p{\{name}}")
          }
          Ok(Class({ ranges, negated: neg, ignore_case: flags.ignore_case, }))
        }
        0x51 => {
          // \Q...\E literal quote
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
            Ok(Empty)
          } else if lits.length() == 1 {
            Ok(lits[0])
          } else {
            Ok(Seq(lits))
          }
        }
        _ =>
          if (ec >= 0x30 && ec <= 0x39) ||
            (ec >= 0x41 && ec <= 0x5A) ||
            (ec >= 0x61 && ec <= 0x7A) {
            Err("invalid escape sequence")
          } else {
            Ok(Lit(ec, flags.ignore_case))
          }
      }
    }
    _ => Ok(Lit(c, flags.ignore_case))
  }
}

///|
fn ReParser::parse_quantifier(
  self : ReParser,
  atom : ReAst,
  flags : ReFlags,
) -> Result[ReAst, String] {
  guard self.peek() is Some(c) else { return Ok(atom) }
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
      // Try parsing `{m}`, `{m,}`, `{m,n}` — in RE2 if not a valid count, `{` is literal.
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
        return Ok(atom)
      }
      match self.peek() {
        Some(0x7D) => {
          let _ = self.next()
          if min_val > 1000 {
            return Err("invalid repeat count")
          }
          (min_val, Some(min_val))
        }
        Some(0x2C) => {
          let _ = self.next()
          if self.peek() == Some(0x7D) {
            let _ = self.next()
            if min_val > 1000 {
              return Err("invalid repeat count")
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
              return Ok(atom)
            }
            let _ = self.next()
            if min_val > 1000 || max_val > 1000 || min_val > max_val {
              return Err("invalid repeat size")
            }
            (min_val, Some(max_val))
          }
        }
        _ => {
          self.pos = save
          return Ok(atom)
        }
      }
    }
    _ => return Ok(atom)
  }
  let mut greedy = !flags.ungreedy
  if self.peek() == Some(0x3F) {
    let _ = self.next()
    greedy = !greedy
  }
  // Reject stacked quantifiers like `a++` or `a**` matching RE2.
  if self.peek() is Some(nc) && (nc == 0x2A || nc == 0x2B || nc == 0x3F) {
    return Err("invalid nested repetition operator")
  }
  Ok(Repeat(atom, min_r, max_r, greedy))
}

///|
fn parse_regex_ast(
  pattern : String,
  reject_bare_rbracket~ : Bool = false,
) -> Result[(ReAst, Int32, Array[(String, Int32)]), String] {
  let (chars, _) = string_to_codepoints_and_offsets(pattern)
  let parser : ReParser = {
    chars,
    pos: 0,
    next_group: 1,
    group_names: [],
    reject_bare_rbracket,
  }
  let flags : ReFlags = {
    ignore_case: false,
    multiline: false,
    dotall: false,
    ungreedy: false,
  }
  let ast = match parser.parse_alt(flags) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if parser.pos < parser.chars.length() {
    return Err("unexpected ')'")
  }
  Ok((ast, parser.next_group - 1, parser.group_names))
}

///|
fn emit_re(ast : ReAst, out : Array[ReInst]) -> Unit {
  match ast {
    Empty => ()
    Lit(cp, ic) => out.push(Char(cp, ic))
    Any(dotall) => out.push(Any(dotall))
    Class(cc) => out.push(Class(cc))
    Assert(a) => out.push(Assert(a))
    Seq(items) =>
      for it in items {
        emit_re(it, out)
      }
    Alt(branches) => {
      if branches.is_empty() {
        return
      }
      if branches.length() == 1 {
        emit_re(branches[0], out)
        return
      }
      let jmp_patches : Array[Int32] = []
      for i in 0..<branches.length() {
        if i + 1 < branches.length() {
          let split_idx = out.length()
          out.push(Split(split_idx + 1, 0))
          emit_re(branches[i], out)
          let jmp_idx = out.length()
          out.push(Jmp(0))
          jmp_patches.push(jmp_idx)
          out[split_idx] = Split(split_idx + 1, out.length())
        } else {
          emit_re(branches[i], out)
        }
      }
      let end_pc = out.length()
      for j in jmp_patches {
        out[j] = Jmp(end_pc)
      }
    }
    Capture(idx, body) => {
      out.push(Save(idx * 2))
      emit_re(body, out)
      out.push(Save(idx * 2 + 1))
    }
    Repeat(child, min_r, max_opt, greedy) => {
      for _ in 0..<min_r {
        emit_re(child, out)
      }
      match max_opt {
        Some(max_r) => {
          let opt_count = max_r - min_r
          for _ in 0..<opt_count {
            let split_idx = out.length()
            out.push(Split(0, 0))
            let body_start = out.length()
            emit_re(child, out)
            let after = out.length()
            out[split_idx] = if greedy {
              Split(body_start, after)
            } else {
              Split(after, body_start)
            }
          }
        }
        None => {
          let split_idx = out.length()
          out.push(Split(0, 0))
          let body_start = out.length()
          emit_re(child, out)
          out.push(Jmp(split_idx))
          let after = out.length()
          out[split_idx] = if greedy {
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
fn compile_regex(
  pattern : String,
  reject_bare_rbracket~ : Bool = false,
) -> Result[ReProgram, String] {
  let (ast, num_groups, group_names) = match
    parse_regex_ast(pattern, reject_bare_rbracket~) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let insts : Array[ReInst] = []
  insts.push(Save(0))
  emit_re(ast, insts)
  insts.push(Save(1))
  insts.push(Match)
  Ok({ insts, num_groups, group_names, })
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
  // Explicit stack to avoid stack overflow on large regexes.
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
        // Push right first so left is explored first (leftmost-first priority).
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
/// Linear-time PikeVM leftmost-first submatch search starting at or after
/// `start_pos`. Returns capture codepoint indices `[s0, e0, s1, e1, ...]`.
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
        // Add already-existing threads with current gen? No: seed at lowest priority AFTER existing threads!
        // We handle seeding after stepping or by running existing threads first.
        // Here: existing `cur` threads have strictly higher priority than a new start at `pos`.
        // So first mark all existing `cur` pcs? No, `cur` is already closed at `pos`!
        // We need a fresh gen only for adding the new start thread, WITHOUT clobbering `cur`.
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
          // Leftmost-first: lower-priority threads in `cur` cannot beat this match.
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
      // Avoid duplicate zero-width match right after a non-empty match ending here.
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
        // ${name} or ${num}
        match repl.unsafe_substring(start=i + 2, end=n).find("}") {
          Some(rel_end) => {
            let key = repl.unsafe_substring(start=i + 2, end=i + 2 + rel_end)
            i = i + 2 + rel_end + 1
            let mut resolved : Int32? = None
            // Try integer index first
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
fn regex_quote_meta_str(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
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
fn regex_template_to_pattern(
  template : String,
  delim_start : String,
  delim_end : String,
) -> Result[String, String] {
  if delim_start.is_empty() || delim_end.is_empty() {
    return Err("delimiter cannot be empty")
  }
  let buf = StringBuilder()
  buf.write_string("\\A")
  let mut rest = template
  while !rest.is_empty() {
    match rest.find(delim_start) {
      None => {
        buf.write_string(regex_quote_meta_str(rest))
        break
      }
      Some(s_idx) => {
        if s_idx > 0 {
          buf.write_string(
            regex_quote_meta_str(rest.unsafe_substring(start=0, end=s_idx)),
          )
        }
        let after_start = rest.unsafe_substring(
          start=s_idx + delim_start.length(),
          end=rest.length(),
        )
        // Find matching delim_end respecting nested delim_start when distinct.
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
          return Err("unbalanced template delimiters")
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
  Ok(buf.to_string())
}

///|
/// Checks whether two character-consuming NFA instructions can match a common
/// Unicode codepoint (used for `regex.globs_match` product-NFA intersection).
fn insts_have_common_char(a : ReInst, b : ReInst) -> Bool {
  // Collect candidate test points from endpoints of both instructions.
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
/// Decides regular-language intersection non-emptiness for `regex.globs_match`
/// via product-automaton BFS over the two Thompson NFAs.
fn regex_globs_intersect(p1 : String, p2 : String) -> Result[Bool, String] {
  let prog1 = match compile_regex(p1, reject_bare_rbracket=true) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let prog2 = match compile_regex(p2, reject_bare_rbracket=true) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let n1 = prog1.insts.length()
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
      (Match, Match) => return Ok(true)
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
  let _ = n1
  Ok(false)
}

///|
fn register_regex_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "regex.is_valid", 1, fn(args, _) {
    match args[0] {
      String(pat) => Ok(Some(@value.Value::Bool(compile_regex(pat) is Ok(_))))
      _ => Ok(Some(@value.Value::Bool(false)))
    }
  })

  add_fn(list, "regex.match", 2, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.match", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.match", message="operand 2 must be string"),
      )
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) => return Err(EvalFailure(name="regex.match", message=msg))
    }
    let (chars, _) = string_to_codepoints_and_offsets(val)
    Ok(
      Some(
        @value.Value::Bool(pike_find_submatch(prog, chars, 0, false) is Some(_)),
      ),
    )
  })

  add_fn(list, "regex.find_n", 3, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 2 must be string"),
      )
    }
    guard args[2] is Number(n_dec) && n_dec.to_int() is Some(limit) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 3 must be integer"),
      )
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) => return Err(EvalFailure(name="regex.find_n", message=msg))
    }
    let (_, offsets) = string_to_codepoints_and_offsets(val)
    let matches = pike_find_all_submatches(prog, val, limit)
    let out : Array[@value.Value] = []
    for slots in matches {
      out.push(
        @value.Value::String(slice_cp_range(val, offsets, slots[0], slots[1])),
      )
    }
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.find_all_string_submatch_n", 3, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 2 must be string",
        ),
      )
    }
    guard args[2] is Number(n_dec) && n_dec.to_int() is Some(limit) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 3 must be integer",
        ),
      )
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) =>
        return Err(
          EvalFailure(name="regex.find_all_string_submatch_n", message=msg),
        )
    }
    let (_, offsets) = string_to_codepoints_and_offsets(val)
    let matches = pike_find_all_submatches(prog, val, limit)
    let out : Array[@value.Value] = []
    for slots in matches {
      let row : Array[@value.Value] = []
      for g in 0..<=prog.num_groups {
        row.push(
          @value.Value::String(
            slice_cp_range(val, offsets, slots[g * 2], slots[g * 2 + 1]),
          ),
        )
      }
      out.push(@value.Value::array(row))
    }
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.replace", 3, fn(args, _) {
    guard args[0] is String(val) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(pat) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 2 must be string"),
      )
    }
    guard args[2] is String(repl) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 3 must be string"),
      )
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) => return Err(EvalFailure(name="regex.replace", message=msg))
    }
    let (chars, offsets) = string_to_codepoints_and_offsets(val)
    let matches = pike_find_all_submatches(prog, val, -1)
    let buf = StringBuilder()
    let mut prev = 0
    for slots in matches {
      let s = slots[0]
      let e = slots[1]
      buf.write_string(slice_cp_range(val, offsets, prev, s))
      buf.write_string(
        expand_regex_replacement(prog, val, offsets, slots, repl),
      )
      prev = e
    }
    buf.write_string(slice_cp_range(val, offsets, prev, chars.length()))
    Ok(Some(@value.Value::String(buf.to_string())))
  })

  add_fn(list, "regex.split", 2, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.split", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.split", message="operand 2 must be string"),
      )
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) => return Err(EvalFailure(name="regex.split", message=msg))
    }
    let (chars, offsets) = string_to_codepoints_and_offsets(val)
    let matches = pike_find_all_submatches(prog, val, -1)
    let out : Array[@value.Value] = []
    let mut prev = 0
    for slots in matches {
      out.push(
        @value.Value::String(slice_cp_range(val, offsets, prev, slots[0])),
      )
      prev = slots[1]
    }
    out.push(
      @value.Value::String(slice_cp_range(val, offsets, prev, chars.length())),
    )
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.template_match", 4, fn(args, _) {
    guard args[0] is String(tmpl) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 2 must be string",
        ),
      )
    }
    guard args[2] is String(d_start) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 3 must be string",
        ),
      )
    }
    guard args[3] is String(d_end) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 4 must be string",
        ),
      )
    }
    let pat = match regex_template_to_pattern(tmpl, d_start, d_end) {
      Ok(p) => p
      Err(msg) =>
        return Err(EvalFailure(name="regex.template_match", message=msg))
    }
    let prog = match compile_regex(pat) {
      Ok(p) => p
      Err(msg) =>
        return Err(EvalFailure(name="regex.template_match", message=msg))
    }
    let (chars, _) = string_to_codepoints_and_offsets(val)
    Ok(
      Some(
        @value.Value::Bool(pike_find_submatch(prog, chars, 0, true) is Some(_)),
      ),
    )
  })

  add_fn(list, "regex.globs_match", 2, fn(args, _) {
    guard args[0] is String(p1) else {
      return Err(
        EvalFailure(
          name="regex.globs_match",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(p2) else {
      return Err(
        EvalFailure(
          name="regex.globs_match",
          message="operand 2 must be string",
        ),
      )
    }
    match regex_globs_intersect(p1, p2) {
      Ok(res) => Ok(Some(@value.Value::Bool(res)))
      Err(msg) => Err(EvalFailure(name="regex.globs_match", message=msg))
    }
  })
}
