///|
/// Immutable compiled linear-time `gobwas/glob`-compatible glob pattern.
#derive(Eq, Debug)
pub struct GlobPattern {
  priv source : String
  priv delimiters : ReadOnlyArray[Char]
  priv program : ReProgram
}

///|
/// Returns the original glob pattern text.
pub fn GlobPattern::source(self : GlobPattern) -> String {
  self.source
}

///|
/// Returns the delimiter characters configured for this glob pattern.
pub fn GlobPattern::delimiters(self : GlobPattern) -> ReadOnlyArray[Char] {
  self.delimiters
}

///|
/// Returns the number of compiled NFA instructions in this glob pattern.
pub fn GlobPattern::instruction_count(self : GlobPattern) -> Int32 {
  self.program.insts.length()
}

///|
/// Pure `gobwas/glob`-compatible parser compiling OPA glob patterns directly
/// into our linear-time RE2 NFA (`ReAst` -> `ReProgram`).
priv struct GlobParser {
  chars : Array[Int32]
  mut pos : Int32
  mut depth : Int32
  max_depth : Int32
  delims : Array[Int32]
}

///|
fn GlobParser::non_delim_atom(self : GlobParser) -> ReAst {
  if self.delims.is_empty() {
    Any(true)
  } else {
    let ranges : Array[(Int32, Int32)] = []
    for d in self.delims {
      ranges.push((d, d))
    }
    Class({
      ranges: ReadOnlyArray::from_array(ranges),
      negated: true,
      ignore_case: false,
    })
  }
}

///|
fn GlobParser::parse_seq(
  self : GlobParser,
  in_brace : Bool,
) -> ReAst raise PatternError {
  let items : Array[ReAst] = []
  let n = self.chars.length()
  while self.pos < n {
    let c = self.chars[self.pos]
    if in_brace && (c == 0x2C || c == 0x7D) {
      break
    }
    if c == 0x5C {
      self.pos += 1
      if self.pos >= n {
        raise SyntaxError(message="unexpected end of glob after '\\'")
      }
      items.push(Lit(self.chars[self.pos], false))
      self.pos += 1
    } else if c == 0x2A {
      let mut count = 0
      while self.pos < n && self.chars[self.pos] == 0x2A {
        count += 1
        self.pos += 1
      }
      if count >= 2 {
        items.push(Repeat(Any(true), 0, None, true))
      } else {
        items.push(Repeat(self.non_delim_atom(), 0, None, true))
      }
    } else if c == 0x3F {
      self.pos += 1
      items.push(self.non_delim_atom())
    } else if c == 0x5B {
      self.pos += 1
      items.push(self.parse_char_class())
    } else if c == 0x7B {
      self.pos += 1
      self.depth += 1
      if self.depth > self.max_depth {
        raise NestingTooDeep(max_depth=self.max_depth)
      }
      let alts : Array[ReAst] = []
      while true {
        alts.push(self.parse_seq(true))
        if self.pos >= n {
          raise SyntaxError(message="unclosed '{' in glob pattern")
        }
        if self.chars[self.pos] == 0x2C {
          self.pos += 1
        } else if self.chars[self.pos] == 0x7D {
          self.pos += 1
          break
        } else {
          raise SyntaxError(message="unexpected character in glob brace group")
        }
      }
      self.depth -= 1
      items.push(if alts.length() == 1 { alts[0] } else { Alt(alts) })
    } else {
      items.push(Lit(c, false))
      self.pos += 1
    }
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
fn GlobParser::parse_char_class(self : GlobParser) -> ReAst raise PatternError {
  let n = self.chars.length()
  let negated = if self.pos < n && self.chars[self.pos] == 0x21 {
    self.pos += 1
    true
  } else {
    false
  }
  let ranges : Array[(Int32, Int32)] = []
  let mut first = true
  while self.pos < n {
    let c = self.chars[self.pos]
    if c == 0x5D && !first {
      self.pos += 1
      return Class({
        ranges: ReadOnlyArray::from_array(ranges),
        negated,
        ignore_case: false,
      })
    }
    first = false
    let lo = if c == 0x5C {
      self.pos += 1
      if self.pos >= n {
        raise SyntaxError(message="unclosed '[' in glob pattern")
      }
      let ec = self.chars[self.pos]
      self.pos += 1
      ec
    } else {
      self.pos += 1
      c
    }
    if self.pos + 1 < n &&
      self.chars[self.pos] == 0x2D &&
      self.chars[self.pos + 1] != 0x5D {
      self.pos += 1
      let hi = if self.chars[self.pos] == 0x5C {
        self.pos += 1
        if self.pos >= n {
          raise SyntaxError(message="unclosed '[' in glob pattern")
        }
        let ec = self.chars[self.pos]
        self.pos += 1
        ec
      } else {
        let hc = self.chars[self.pos]
        self.pos += 1
        hc
      }
      if lo > hi {
        raise SyntaxError(message="invalid range in glob character class")
      }
      ranges.push((lo, hi))
    } else {
      ranges.push((lo, lo))
    }
  }
  raise SyntaxError(message="unclosed '[' in glob pattern")
}

///|
/// Compiles a `gobwas/glob`-compatible glob pattern under the given
/// `PatternLimits`.
pub fn GlobPattern::compile(
  pattern : String,
  delimiters~ : ReadOnlyArray[Char] = [],
  limits~ : PatternLimits = PatternLimits::default(),
) -> GlobPattern raise PatternError {
  check_pattern_length(pattern, limits)
  let (chars, _) = string_to_codepoints_and_offsets(pattern)
  let delims : Array[Int32] = []
  for ch in delimiters {
    delims.push(ch.to_int())
  }
  let parser : GlobParser = {
    chars,
    pos: 0,
    depth: 0,
    max_depth: limits.max_depth,
    delims,
  }
  let body = parser.parse_seq(false)
  let state = EmitState::new(limits.max_instructions)
  state.push(Save(0))
  state.push(Assert(StartText))
  emit_re(body, state)
  state.push(Assert(EndText))
  state.push(Save(1))
  state.push(Match)
  {
    source: pattern,
    delimiters,
    program: {
      insts: ReadOnlyArray::from_array(state.insts),
      num_groups: 0,
      group_names: [],
    },
  }
}

///|
/// Reports whether this glob pattern matches the full `input` string.
pub fn GlobPattern::matches(self : GlobPattern, input : String) -> Bool {
  let (chars, _) = string_to_codepoints_and_offsets(input)
  pike_find_submatch(self.program, chars, 0, true) is Some(_)
}

///|
/// Escapes glob metacharacters in `text`.
pub fn glob_quote_meta(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    match ch {
      '*' | '?' | '[' | ']' | '{' | '}' | '\\' => {
        buf.write_char('\\')
        buf.write_char(ch)
      }
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}
