// Property laws for the EARS classifier (CLS-3, Task 6.2).

///|
#derive(Debug)
priv struct EarsClassifierCase {
  has_feature : Bool
  has_precondition : Bool
  trigger_kind : Int32 // 0 = none, 1 = when, 2 = if..then
  bold_keyword : Bool
  bold_modal : Bool
  negated : Bool
  list_prefix : Int32 // 0 = none, 1 = "- ", 2 = "* ", 3 = "1. "
  with_pronoun_followup : Bool
  extra_spaces : Bool
  use_lexicon_system : Bool
}

///|
impl @quickcheck.Arbitrary for EarsClassifierCase with fn arbitrary(_size, rs) {
  {
    has_feature: rs.split().next_uint64() % 2UL == 0UL,
    has_precondition: rs.split().next_uint64() % 2UL == 0UL,
    trigger_kind: (rs.split().next_uint64() % 3UL).to_int(),
    bold_keyword: rs.split().next_uint64() % 2UL == 0UL,
    bold_modal: rs.split().next_uint64() % 2UL == 0UL,
    negated: rs.split().next_uint64() % 2UL == 0UL,
    list_prefix: (rs.split().next_uint64() % 4UL).to_int(),
    with_pronoun_followup: rs.split().next_uint64() % 2UL == 0UL,
    extra_spaces: rs.split().next_uint64() % 2UL == 0UL,
    use_lexicon_system: rs.split().next_uint64() % 2UL == 0UL,
  }
}

///|
impl @shrink.Shrink for EarsClassifierCase

///|
fn EarsClassifierCase::render(self : EarsClassifierCase) -> String {
  let sp = if self.extra_spaces { "  " } else { " " }
  let wrap = (kw : String) => {
    if self.bold_keyword {
      "**" + kw + "**"
    } else {
      kw
    }
  }
  let clauses : Array[String] = []
  if self.has_feature {
    clauses.push(wrap("WHERE") + sp + "scoring is enabled")
  }
  if self.has_precondition {
    clauses.push(wrap("WHILE") + sp + "a workspace is open")
  }
  if self.trigger_kind == 1 {
    clauses.push(wrap("WHEN") + sp + "a score is below the floor")
  } else if self.trigger_kind == 2 {
    clauses.push(wrap("IF") + sp + "a file is unreadable")
  }
  let subject = if self.use_lexicon_system {
    "Mission Control"
  } else if clauses.is_empty() && self.trigger_kind != 2 {
    "The gate"
  } else {
    "the gate"
  }
  let modal_word = if self.negated { "SHALL NOT" } else { "SHALL" }
  let modal = if self.bold_modal {
    "**" + modal_word + "**"
  } else {
    modal_word
  }
  let head = if self.trigger_kind == 2 { "THEN" + sp } else { "" }
  clauses.push(head + subject + sp + modal + sp + "report the failure.")
  let line1_body = clauses.join("," + sp)
  let prefix = match self.list_prefix {
    1 => "- "
    2 => "* "
    3 => "1. "
    _ => ""
  }
  let line1 = prefix + line1_body
  if self.with_pronoun_followup {
    line1 + "\nIt " + modal + " keep the log."
  } else {
    line1
  }
}

///|
fn strip_marks_and_collapse(text : String) -> String {
  let cleaned = text.replace_all(old="**", new="").replace_all(old="__", new="")
  let out = StringBuilder()
  let mut in_space = false
  let mut started = false
  for ch in cleaned {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      if started {
        in_space = true
      }
    } else {
      if in_space {
        out.write_char(' ')
        in_space = false
      }
      out.write_char(ch)
      started = true
    }
  }
  out.to_string()
}

///|
test "law: EARS classifier role ranges match role text after stripping marks and collapsing spaces" {
  let lexicon = @ears.Lexicon::from_yaml("systems:\n  - Mission Control\n")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect(), lexicon]
  let part = @view.PartKey("0")
  @expect.for_all(
    (c : EarsClassifierCase) => {
      let src = c.render()
      let doc = @text.document_text(src)
      let range = @text.TextRange(start=0, end=doc.length())
      let facts = @knowledge.classify_ears_range(doc, part, range, dialects[:])
      // Parse the same cleaned text with @ears.parse_block to get ground-truth requirements.
      let cleaned_lines = src
        .split("\n")
        .map(l => {
          let s = l.to_owned()
          let t = s.trim_start(chars=" \t").to_owned()
          let body = if t.has_prefix("- ") ||
            t.has_prefix("* ") ||
            t.has_prefix("+ ") {
            t[2:].to_owned()
          } else if t.has_prefix("1. ") {
            t[3:].to_owned()
          } else {
            t
          }
          body.replace_all(old="**", new="").replace_all(old="__", new="")
        })
        .collect()
      let parsed = @ears.parse_block(cleaned_lines.join("\n"), dialects~)
      let role_facts : Array[(String, String)] = []
      for f in facts {
        if f.target() is Within(_, r) && f.key().as_str() == "ears-role" {
          role_facts.push((f.value(), strip_marks_and_collapse(doc.slice(r))))
        }
      }
      // Build expected (role_name, check_predicate) list from parsed requirements.
      let expected : Array[(String, String, Bool)] = []
      for occ in parsed.requirements() {
        let req = occ.requirement()
        if req.feature() is Some(feat) {
          expected.push(("feature", feat, true))
        }
        for pre in req.preconditions() {
          expected.push(("precondition", pre, true))
        }
        match req.trigger() {
          Some(Event(t)) | Some(Unwanted(t)) =>
            expected.push(("trigger", t, true))
          None => ()
        }
        match req.subject() {
          Determined(system~, ..) => expected.push(("system", system, true))
          Noun(n) => expected.push(("system", n, false))
          Pronoun(opener~, ..) =>
            expected.push(("system", opener.to_string(), false))
        }
        let modal_verb = req.modal().verb.to_string()
        expected.push(("modal", modal_verb, true))
        expected.push(("response", req.response(), false))
      }
      @expect.expect_all(s => {
        s.expect(role_facts.length()).to_equal(expected.length())
        for i in 0..<expected.length() {
          let (got_role, got_text) = role_facts[i]
          let (exp_role, exp_text, is_affix) = expected[i]
          s.expect(got_role).to_equal(exp_role)
          if exp_role == "modal" {
            s
            .expect(got_text.to_lower().has_prefix(exp_text.to_lower()))
            .to_equal(true)
          } else if is_affix {
            s
            .expect(got_text.to_lower().has_suffix(exp_text.to_lower()))
            .to_equal(true)
          } else {
            s.expect(got_text.to_lower()).to_equal(exp_text.to_lower())
          }
        }
      })
    },
    count=120,
    max_size=12,
    max_shrinks=100,
    seed=6201,
  )
}
