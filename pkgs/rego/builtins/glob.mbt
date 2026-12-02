///|
/// Pure `gobwas/glob`-compatible parser compiling OPA glob patterns directly
/// into our linear-time RE2 NFA (`ReAst` -> `ReProgram`).
priv struct GlobParser {
  chars : Array[Int32]
  mut pos : Int32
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
    Class({ ranges, negated: true, ignore_case: false, })
  }
}

///|
fn GlobParser::parse_seq(
  self : GlobParser,
  in_brace : Bool,
) -> Result[ReAst, String] {
  let items : Array[ReAst] = []
  let n = self.chars.length()
  while self.pos < n {
    let c = self.chars[self.pos]
    if in_brace && (c == 0x2C || c == 0x7D) {
      break
    }
    if c == 0x5C {
      // Escape next character literally.
      self.pos += 1
      if self.pos >= n {
        return Err("unexpected end of glob after '\\'")
      }
      items.push(Lit(self.chars[self.pos], false))
      self.pos += 1
    } else if c == 0x2A {
      // Count consecutive `*`: 1 = single-level wildcard, >=2 = super wildcard `**`.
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
      match self.parse_char_class() {
        Ok(cc) => items.push(cc)
        Err(e) => return Err(e)
      }
    } else if c == 0x7B {
      self.pos += 1
      let alts : Array[ReAst] = []
      while true {
        match self.parse_seq(true) {
          Ok(branch) => alts.push(branch)
          Err(e) => return Err(e)
        }
        if self.pos >= n {
          return Err("unclosed '{' in glob pattern")
        }
        if self.chars[self.pos] == 0x2C {
          self.pos += 1
        } else if self.chars[self.pos] == 0x7D {
          self.pos += 1
          break
        } else {
          return Err("unexpected character in glob brace group")
        }
      }
      items.push(if alts.length() == 1 { alts[0] } else { Alt(alts) })
    } else {
      items.push(Lit(c, false))
      self.pos += 1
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
fn GlobParser::parse_char_class(self : GlobParser) -> Result[ReAst, String] {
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
      return Ok(Class({ ranges, negated, ignore_case: false, }))
    }
    first = false
    let lo = if c == 0x5C {
      self.pos += 1
      if self.pos >= n {
        return Err("unclosed '[' in glob pattern")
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
      self.pos += 1 // consume '-'
      let hi = if self.chars[self.pos] == 0x5C {
        self.pos += 1
        if self.pos >= n {
          return Err("unclosed '[' in glob pattern")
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
        return Err("invalid range in glob character class")
      }
      ranges.push((lo, hi))
    } else {
      ranges.push((lo, lo))
    }
  }
  Err("unclosed '[' in glob pattern")
}

///|
fn compile_glob(
  pattern : String,
  delims : Array[Int32],
) -> Result[ReProgram, String] {
  let (chars, _) = string_to_codepoints_and_offsets(pattern)
  let parser : GlobParser = { chars, pos: 0, delims, }
  let body = match parser.parse_seq(false) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let insts : Array[ReInst] = []
  insts.push(Save(0))
  insts.push(Assert(StartText))
  emit_re(body, insts)
  insts.push(Assert(EndText))
  insts.push(Save(1))
  insts.push(Match)
  Ok({ insts, num_groups: 0, group_names: [], })
}

///|
fn glob_quote_meta_str(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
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

///|
fn register_glob_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "glob.match", 3, fn(args, _) {
    guard args[0] is String(pattern) else {
      return Err(
        EvalFailure(name="glob.match", message="operand 1 must be string"),
      )
    }
    // Delimiters:
    // - Null => no delimiters
    // - Empty array => default delimiter ['.']
    // - Non-empty array of single-character strings => those delimiters
    let delims : Array[Int32] = match args[1] {
      Null => []
      Array(items) =>
        if items.is_empty() {
          [0x2E]
        } else {
          let ds : Array[Int32] = []
          for it in items {
            guard it is String(ds_str) else {
              return Err(
                EvalFailure(
                  name="glob.match",
                  message="operand 2 elements must be strings",
                ),
              )
            }
            let (cps, _) = string_to_codepoints_and_offsets(ds_str)
            if cps.length() != 1 {
              return Err(
                EvalFailure(
                  name="glob.match",
                  message="delimiter must be a single character",
                ),
              )
            }
            ds.push(cps[0])
          }
          ds
        }
      _ =>
        return Err(
          EvalFailure(
            name="glob.match",
            message="operand 2 must be array or null",
          ),
        )
    }
    guard args[2] is String(target) else {
      return Err(
        EvalFailure(name="glob.match", message="operand 3 must be string"),
      )
    }
    let prog = match compile_glob(pattern, delims) {
      Ok(p) => p
      Err(msg) => return Err(EvalFailure(name="glob.match", message=msg))
    }
    let (chars, _) = string_to_codepoints_and_offsets(target)
    Ok(
      Some(
        @value.Value::Bool(pike_find_submatch(prog, chars, 0, true) is Some(_)),
      ),
    )
  })

  add_fn(list, "glob.quote_meta", 1, fn(args, _) {
    guard args[0] is String(s) else {
      return Err(
        EvalFailure(name="glob.quote_meta", message="operand 1 must be string"),
      )
    }
    Ok(Some(@value.Value::String(glob_quote_meta_str(s))))
  })
}
