///|
/// Shrink generation choices, then render again, preserving valid EARS syntax.
#derive(Debug)
priv struct RequirementCase {
  feature : Bool
  states : ReadOnlyArray[UInt32]
  trigger : UInt32
  style : UInt32
}

///|
impl @quickcheck.Arbitrary for RequirementCase with fn arbitrary(size, state) {
  let (feature, states, trigger, style) : (
    Bool,
    ReadOnlyArray[UInt32],
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { feature, states, trigger, style, }
}

///|
impl @shrink.Shrink for RequirementCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.feature, self.states, self.trigger, self.style)).map(parts => {
      let (feature, states, trigger, style) = parts
      { feature, states, trigger, style, }
    },
  )
}

///|
fn RequirementCase::system(self : RequirementCase) -> String {
  ["sensor", "Café controller", "🌙 monitor", "温度計"][(self.style % 4).reinterpret_as_int()]
}

///|
fn RequirementCase::preconditions(
  self : RequirementCase,
) -> ReadOnlyArray[String] {
  self.states.map(value => "state \{value} is active")
}

///|
fn RequirementCase::source(self : RequirementCase) -> String {
  let clauses = []
  if self.feature {
    clauses.push("WHERE logging is fitted")
  }
  for state in self.preconditions() {
    clauses.push("WHILE " + state)
  }
  match self.trigger % 3 {
    1 => clauses.push("WHEN polled")
    2 => clauses.push("IF disconnected")
    _ => ()
  }
  let prefix = if self.trigger % 3 == 2 { "THEN THE " } else { "THE " }
  clauses.push(
    prefix + self.system() + " SHALL report v1.2, status and temperature.",
  )
  clauses.join(", ")
}

///|
fn RequirementCase::newline(self : RequirementCase) -> String {
  match self.style % 3 {
    0 => "\n"
    1 => "\r\n"
    _ => "\r"
  }
}

///|
test "law: parsing generated syntax preserves each independent clause" {
  @expect.for_all(
    (input : RequirementCase) => {
      let requirement = @ears.parse(input.source())
      let feature = if input.feature { Some("logging is fitted") } else { None }
      // The trigger as text: `when <event>` or `if <event>`.
      let trigger = match input.trigger % 3 {
        1 => Some("when polled")
        2 => Some("if disconnected")
        _ => None
      }
      let actual = requirement
        .trigger()
        .map(t => {
          match t {
            Event(event) => "when " + event
            Unwanted(event) => "if " + event
          }
        })
      @expect.expect_all(s => {
        s.expect(requirement.feature()).to_equal(feature)
        s.expect(requirement.preconditions()).to_equal(input.preconditions())
        s.expect(actual).to_equal(trigger)
        s.expect(requirement.system()).to_equal(Some(input.system()))
        s
        .expect(requirement.response())
        .to_equal("report v1.2, status and temperature.")
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2101,
  )
}

///|
test "law: canonical rendering round-trips and whitespace changes preserve meaning" {
  @expect.for_all(
    (input : RequirementCase) => {
      let requirement = @ears.parse(input.source())
      let canonical = requirement.to_string()
      let spaced = " \t" + input.source().replace(old=" ", new="\t\r\n ") + "\r"
      @expect.expect_all(s => {
        s.expect(@ears.parse(canonical)).to_equal(requirement)
        s.expect(@ears.parse(spaced)).to_equal(requirement)
        s.expect(@ears.parse(canonical).to_string()).to_equal(canonical)
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2102,
  )
}

///|
test "law: text and Markdown extraction agree and spans recover the original sentence" {
  @expect.for_all(
    (input : RequirementCase) => {
      let sentence = input.source()
      let expected = @ears.parse(sentence)
      let nl = input.newline()
      let text = "\u{FEFF}\t" + sentence + nl + "invalid" + nl + sentence
      let with_header = input.style % 2 == 0
      let prefix = if with_header {
        "\u{FEFF}---\{nl}title: '🌙 Café'\{nl}---\{nl}# Requirements\{nl}\{nl}- "
      } else {
        "\u{FEFF}- "
      }
      let source = prefix + sentence + nl
      let plain = @ears.parse_text(text)
      let markdown = @ears.parse_markdown(source)
      @expect.expect_all(s => {
        s.expect(plain.requirements().length()).to_equal(2)
        s.expect(plain.diagnostics().length()).to_equal(1)
        s.expect(markdown.requirements().length()).to_equal(1)
        s.expect(markdown.diagnostics().length()).to_equal(0)
      })
      guard markdown.requirements().get(0) is Some(item) else {
        fail("missing Markdown requirement")
      }
      guard item.origin() is Markdown(span=Some(span), ..) else {
        fail("no span")
      }
      @expect.expect_all(s => {
        s.expect(item.requirement()).to_equal(expected)
        s.expect(span.start_offset()).to_equal(prefix.length())
        s.expect(span.start().line()).to_equal(if with_header { 6 } else { 1 })
        s
        .expect(span.start().column())
        .to_equal(if with_header { 3 } else { 4 })
        s
        .expect(source[span.start_offset():span.end_offset()].to_owned())
        .to_equal(sentence)
        s.expect(plain.requirements()[0].requirement()).to_equal(expected)
        s.expect(plain.requirements()[1].requirement()).to_equal(expected)
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2103,
  )
}

///|
/// A sentence in a dialect: the clauses of a strict case, with a lead-in, a
/// subject opener or system noun, and a modal verb that the dialect adds.
#derive(Debug)
priv struct DialectCase {
  base : RequirementCase
  lead : UInt32
  opener : UInt32
  modal : Bool
  negated : Bool
}

///|
impl @quickcheck.Arbitrary for DialectCase with fn arbitrary(size, state) {
  let (base, lead, opener, modal, negated) : (
    RequirementCase,
    UInt32,
    UInt32,
    Bool,
    Bool,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { base, lead, opener, modal, negated, }
}

///|
impl @shrink.Shrink for DialectCase with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.base, self.lead, self.opener, self.modal, self.negated),
  ).map(parts => {
    let (base, lead, opener, modal, negated) = parts
    { base, lead, opener, modal, negated, }
  })
}

///|
fn DialectCase::source(self : DialectCase) -> String {
  let clauses = []
  match self.lead % 3 {
    1 => clauses.push("Otherwise")
    2 => clauses.push("For each document")
    _ => ()
  }
  if self.base.feature {
    clauses.push("WHERE logging is fitted")
  }
  for state in self.base.preconditions() {
    clauses.push("WHILE " + state)
  }
  match self.base.trigger % 3 {
    1 => clauses.push("WHEN polled")
    2 => clauses.push("IF disconnected")
    _ => ()
  }
  let subject = match self.opener % 4 {
    0 => "THE " + self.base.system()
    1 => "EACH " + self.base.system()
    2 => "IT"
    _ => "Mission Control"
  }
  let then = if self.base.trigger % 3 == 2 { "THEN " } else { "" }
  let modal = (if self.modal { "MUST" } else { "SHALL" }) +
    (if self.negated { " NOT" } else { "" })
  clauses.push(
    then + subject + " " + modal + " report v1.2, status and temperature.",
  )
  clauses.join(", ")
}

///|
fn law_lexicon() -> @ears.Lexicon raise {
  @ears.Lexicon(
    modals=[@ears.Word("must")],
    determiners=[@ears.Word("each")],
    pronouns=[@ears.Word("it")],
    systems=[@ears.Phrase("Mission Control")],
    lead_ins=[@ears.Phrase("otherwise"), @ears.Phrase("for each")],
  )
}

///|
test "law: an empty dialect gives the strict results" {
  let empty : Array[&@ears.Dialect] = [@ears.Lexicon()]
  let outcome = (text : String, dialects : Array[&@ears.Dialect]) => {
    try @ears.parse(text, dialects~) catch {
      e => Err(@debug.to_string(e))
    } noraise {
      r => Ok(r)
    }
  }
  @expect.for_all(
    (input : DialectCase) => {
      let strict = input.base.source()
      let dialect = input.source()
      @expect.expect_all(s => {
        s.expect(outcome(strict, empty)).to_equal(outcome(strict, []))
        s.expect(outcome(dialect, empty)).to_equal(outcome(dialect, []))
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2104,
  )
}

///|
test "law: dialect sentences render and parse to an equal requirement" {
  let dialects : Array[&@ears.Dialect] = [law_lexicon()]
  @expect.for_all(
    (input : DialectCase) => {
      let requirement = @ears.parse(input.source(), dialects~)
      let canonical = requirement.to_string()
      @expect.expect_all(s => {
        s.expect(@ears.parse(canonical, dialects~)).to_equal(requirement)
        s
        .expect(@ears.parse(canonical, dialects~).to_string())
        .to_equal(canonical)
        s.expect(requirement.modal().negated).to_equal(input.negated)
        s.expect(requirement.lead_in() is None).to_equal(input.lead % 3 == 0)
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2105,
  )
}

///|
fn collapse_spaces(text : String) -> String {
  let out = StringBuilder()
  let mut in_space = false
  let mut started = false
  for ch in text {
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
fn check_occurrence_role_ranges(
  block : String,
  occ : @ears.Occurrence,
) -> Unit raise {
  guard occ.origin() is Text(span) else { fail("expected Text origin") }
  let req = occ.requirement()
  let roles = occ.role_ranges()
  let spans = roles.spans()
  @expect.expect_all(s => {
    // Inside source range, ordered, and non-overlapping.
    for i in 0..<spans.length() {
      let r = spans[i].range()
      s.expect(r.start() >= span.start_offset()).to_equal(true)
      s.expect(r.end() <= span.end_offset()).to_equal(true)
      s.expect(r.start() < r.end()).to_equal(true)
      if i + 1 < spans.length() {
        s.expect(r.end() <= spans[i + 1].range().start()).to_equal(true)
      }
    }
    // Feature ends with feature text.
    match (req.feature(), roles.feature()) {
      (Some(f), Some(r)) =>
        s
        .expect(
          collapse_spaces(block[r.start():r.end()].to_owned()).has_suffix(f),
        )
        .to_equal(true)
      (None, None) => ()
      _ => s.expect(true).to_equal(false)
    }
    // Preconditions end with each precondition text.
    s
    .expect(roles.preconditions().length())
    .to_equal(req.preconditions().length())
    for i in 0..<req.preconditions().length() {
      let r = roles.preconditions()[i]
      s
      .expect(
        collapse_spaces(block[r.start():r.end()].to_owned()).has_suffix(
          req.preconditions()[i],
        ),
      )
      .to_equal(true)
    }
    // Trigger ends with trigger condition text.
    match (req.trigger(), roles.trigger()) {
      (Some(Event(t)), Some(r)) | (Some(Unwanted(t)), Some(r)) =>
        s
        .expect(
          collapse_spaces(block[r.start():r.end()].to_owned()).has_suffix(t),
        )
        .to_equal(true)
      (None, None) => ()
      _ => s.expect(true).to_equal(false)
    }
    // System: ends with system for Determined/Noun; equals written pronoun for Pronoun
    // with resolved_system checked separately.
    let sys_text = collapse_spaces(
      block[roles.system().start():roles.system().end()].to_owned(),
    )
    match req.subject() {
      Determined(system~, ..) | Noun(system) =>
        s.expect(sys_text.has_suffix(system)).to_equal(true)
      Pronoun(opener~, resolved~) => {
        s.expect(sys_text).to_equal(opener.to_string())
        s.expect(req.resolved_system()).to_equal(resolved)
        s.expect(req.system()).to_equal(resolved)
      }
    }
    // Modal starts with the modal verb.
    let modal_text = collapse_spaces(
      block[roles.modal().start():roles.modal().end()].to_owned(),
    )
    s.expect(modal_text.has_prefix(req.modal().verb.to_string())).to_equal(true)
    // Response equals the requirement response.
    let resp_text = collapse_spaces(
      block[roles.response().start():roles.response().end()].to_owned(),
    )
    s.expect(resp_text).to_equal(req.response())
  })
}

///|
test "law: role ranges lie inside source range, stay ordered without overlap, and match each role text" {
  let dialects : Array[&@ears.Dialect] = [law_lexicon()]
  @expect.for_all(
    (input : DialectCase) => {
      // Prepend a concrete sentence so pronoun subjects resolve cleanly.
      let lead = "The store SHALL list files."
      let raw = input.source()
      let nl = input.base.newline()
      let spaced = raw.replace(old=" ", new=nl + "  ")
      let block = "  " + lead + "  " + spaced + "  "
      let spec = @ears.parse_block(block, dialects~)
      @expect.expect(spec.requirements().length()).to_equal(2)
      check_occurrence_role_ranges(block, spec.requirements()[0])
      check_occurrence_role_ranges(block, spec.requirements()[1])
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2106,
  )
}
