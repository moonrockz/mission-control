// Pure EARS analysis and Structured Specification Sheet rendering for OpenSpec
// Main Specifications and Change Spec Deltas.
// Uses `moonrockz/ears` (`@ears.parse_block` with `@ears.openspec_dialect`) as
// the primary grammar analyzer, with a lossless lexical fallback for custom
// project system nouns or explanatory prose sentences.

///|
/// One ordered sentence inside a specification requirement block.
priv enum AnalyzedSentence {
  ParsedEars(@ears.Requirement)
  LexicalFallback(String)
}

///|
/// Display metadata for an EARS pattern classification.
priv struct EarsPatternInfo {
  label : String
  css_mod : String
}

///|
fn ears_pattern_info(pattern : @ears.Pattern) -> EarsPatternInfo {
  match pattern {
    Ubiquitous => { label: "Ubiquitous", css_mod: "pattern-ubiquitous", }
    EventDriven => { label: "Event-driven", css_mod: "pattern-event", }
    StateDriven => { label: "State-driven", css_mod: "pattern-state", }
    OptionalFeature => { label: "Optional", css_mod: "pattern-optional", }
    UnwantedBehaviour => { label: "Unwanted", css_mod: "pattern-unwanted", }
    Complex => { label: "Complex", css_mod: "pattern-complex", }
  }
}

///|
/// Infers an EARS pattern for a fallback sentence that used a custom system
/// noun outside `openspec_dialect()`.
fn infer_fallback_pattern(text : String) -> @ears.Pattern? {
  let upper = text.trim().to_owned().to_upper()
  let has_modal = upper.contains(" SHALL ") ||
    upper.contains(" SHALL.") ||
    upper.contains(" MUST ") ||
    upper.contains(" MUST.")
  guard has_modal else { return None }
  let has_where = upper.has_prefix("WHERE ") || upper.contains(", WHERE ")
  let has_while = upper.has_prefix("WHILE ") || upper.contains(", WHILE ")
  let has_when = upper.has_prefix("WHEN ") || upper.contains(", WHEN ")
  let has_if = upper.has_prefix("IF ") || upper.contains(", IF ")
  let count = (if has_where { 1 } else { 0 }) +
    (if has_while { 1 } else { 0 }) +
    (if has_when { 1 } else { 0 }) +
    (if has_if { 1 } else { 0 })
  if count > 1 {
    Some(Complex)
  } else if has_where {
    Some(OptionalFeature)
  } else if has_while {
    Some(StateDriven)
  } else if has_when {
    Some(EventDriven)
  } else if has_if {
    Some(UnwantedBehaviour)
  } else {
    Some(Ubiquitous)
  }
}

///|
fn origin_start(origin : @ears.Origin) -> Int32 {
  match origin {
    Text(range) => range.start_offset()
    Markdown(span=Some(range), ..) => range.start_offset()
    Markdown(span=None, ..) => 0
  }
}

///|
/// Analyzes a requirement paragraph into ordered EARS sentences and derives
/// the requirement's dominant EARS pattern.
fn analyze_requirement_text(
  text : String,
) -> (ReadOnlyArray[AnalyzedSentence], @ears.Pattern?) {
  let spec = @ears.parse_block(text, dialects=[@ears.openspec_dialect()])
  let items : Array[(Int32, AnalyzedSentence)] = []
  for occ in spec.requirements() {
    items.push((origin_start(occ.origin()), ParsedEars(occ.requirement())))
  }
  for diag in spec.diagnostics() {
    let trimmed = diag.text().trim().to_owned()
    if !trimmed.is_empty() {
      items.push((origin_start(diag.origin()), LexicalFallback(trimmed)))
    }
  }
  items.sort_by((a, b) => a.0.compare(b.0))
  let sentences : Array[AnalyzedSentence] = items.map(pair => pair.1)
  if sentences.is_empty() {
    let trimmed = text.trim().to_owned()
    if !trimmed.is_empty() {
      sentences.push(LexicalFallback(trimmed))
    }
  }
  // Pick the most specific pattern across the requirement's sentences so a
  // requirement with a `WHEN ...` lead sentence and a ubiquitous follow-up
  // classifies as `Event-driven` rather than collapsing to `Ubiquitous`.
  let mut dominant : @ears.Pattern? = None
  for sent in sentences {
    let pat : @ears.Pattern? = match sent {
      ParsedEars(r) => Some(r.pattern())
      LexicalFallback(raw) => infer_fallback_pattern(raw)
    }
    match (dominant, pat) {
      (None, Some(p)) => dominant = Some(p)
      (Some(Ubiquitous), Some(p)) if p != Ubiquitous => dominant = Some(p)
      (_, Some(Complex)) => dominant = Some(Complex)
      _ => ()
    }
  }
  (ReadOnlyArray::from_array(sentences), dominant)
}

///|
fn is_word_boundary_char(c : Char) -> Bool {
  !((c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-')
}

///|
/// Matches an uppercase/case-insensitive EARS token (`SHALL NOT`, `SHALL`,
/// `MUST NOT`, `MUST`, `WHEN`, `WHILE`, `WHERE`, `IF`, `THEN`) at `pos` outside
/// backtick code spans, respecting word boundaries.
fn match_ears_token_at(
  chars : Array[Char],
  pos : Int32,
  token : String,
  require_upper~ : Bool,
) -> Int32? {
  let len = chars.length()
  let tok_chars = token.iter().to_array()
  let tlen = tok_chars.length()
  if pos + tlen > len {
    return None
  }
  if pos > 0 && !is_word_boundary_char(chars[pos - 1]) {
    return None
  }
  if pos + tlen < len && !is_word_boundary_char(chars[pos + tlen]) {
    return None
  }
  for j = 0; j < tlen; j = j + 1 {
    let actual = chars[pos + j]
    let expected = tok_chars[j]
    if require_upper {
      if actual != expected {
        return None
      }
    } else if actual.to_string().to_upper() != expected.to_string().to_upper() {
      return None
    }
  }
  Some(pos + tlen)
}

///|
fn chars_slice(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Highlights secondary RFC 2119 modals (`SHALL NOT`, `SHALL`, `MUST NOT`,
/// `MUST`) inside an EARS response string while preserving backtick code spans
/// and inline Markdown.
fn render_ears_response_inline(text : String) -> @html.Html {
  let chars = text.iter().to_array()
  let len = chars.length()
  let nodes : Array[@html.Html] = []
  let mut plain_start = 0
  let mut i = 0
  let mut in_code = false
  let flush_plain = (end_idx : Int32) => {
    if end_idx > plain_start {
      nodes.push(
        render_md_inline_text(chars_slice(chars, plain_start, end_idx)),
      )
    }
  }
  while i < len {
    if chars[i] == '`' {
      in_code = !in_code
      i += 1
      continue
    }
    if !in_code {
      if match_ears_token_at(chars, i, "SHALL NOT", require_upper=true)
        is Some(next_i) {
        flush_plain(i)
        nodes.push(@html.span(class="mc-ears-modal negated", "SHALL NOT"))
        i = next_i
        plain_start = i
        continue
      }
      if match_ears_token_at(chars, i, "MUST NOT", require_upper=true)
        is Some(next_i) {
        flush_plain(i)
        nodes.push(@html.span(class="mc-ears-modal negated", "MUST NOT"))
        i = next_i
        plain_start = i
        continue
      }
      if match_ears_token_at(chars, i, "SHALL", require_upper=true)
        is Some(next_i) {
        flush_plain(i)
        nodes.push(@html.span(class="mc-ears-modal positive", "SHALL"))
        i = next_i
        plain_start = i
        continue
      }
      if match_ears_token_at(chars, i, "MUST", require_upper=true)
        is Some(next_i) {
        flush_plain(i)
        nodes.push(@html.span(class="mc-ears-modal positive", "MUST"))
        i = next_i
        plain_start = i
        continue
      }
    }
    i += 1
  }
  flush_plain(len)
  @html.fragment(nodes)
}

///|
/// Highlights EARS keywords (`WHERE`, `WHILE`, `WHEN`, `IF`, `THEN`, `SHALL NOT`,
/// `SHALL`, `MUST NOT`, `MUST`) in a fallback sentence while preserving backtick
/// code spans and inline Markdown.
fn render_lexical_ears_sentence(text : String) -> @html.Html {
  let chars = text.iter().to_array()
  let len = chars.length()
  let nodes : Array[@html.Html] = []
  let mut plain_start = 0
  let mut i = 0
  let mut in_code = false
  let flush_plain = (end_idx : Int32) => {
    if end_idx > plain_start {
      nodes.push(
        render_md_inline_text(chars_slice(chars, plain_start, end_idx)),
      )
    }
  }
  let keywords : ReadOnlyArray[(String, String, Bool)] = [
    ("SHALL NOT", "mc-ears-modal negated", true),
    ("MUST NOT", "mc-ears-modal negated", true),
    ("SHALL", "mc-ears-modal positive", true),
    ("MUST", "mc-ears-modal positive", true),
    ("WHERE", "mc-ears-kw-chip feature", true),
    ("WHILE", "mc-ears-kw-chip state", true),
    ("WHEN", "mc-ears-kw-chip event", true),
    ("IF", "mc-ears-kw-chip unwanted", true),
    ("THEN", "mc-ears-kw-chip unwanted", true),
  ]
  while i < len {
    if chars[i] == '`' {
      in_code = !in_code
      i += 1
      continue
    }
    if !in_code {
      let mut matched = false
      for spec in keywords {
        let (tok, cls, upper_only) = spec
        if match_ears_token_at(chars, i, tok, require_upper=upper_only)
          is Some(next_i) {
          flush_plain(i)
          nodes.push(@html.span(class=cls, tok))
          i = next_i
          plain_start = i
          matched = true
          break
        }
      }
      if matched {
        continue
      }
    }
    i += 1
  }
  flush_plain(len)
  @html.p(class="mc-ears-sentence", nodes)
}

///|
fn cap_word(word : String, at_start : Bool) -> String {
  let lower = word.to_lower()
  if at_start && lower.length() > 0 {
    lower[0:1].to_owned().to_upper() + lower[1:].to_owned()
  } else {
    lower
  }
}

///|
/// Renders one parsed `@ears.Requirement` as a fluid, clause-highlighted
/// sentence where trigger/state/feature clauses, system subject, and RFC 2119
/// modal (`SHALL` / `SHALL NOT`) are visually distinct while reading naturally.
fn render_parsed_ears_sentence(req : @ears.Requirement) -> @html.Html {
  let nodes : Array[@html.Html] = []
  let mut has_leading_clause = false
  let push_comma = () => nodes.push(@html.span(class="mc-ears-punct", ", "))
  match req.lead_in() {
    Some(lead) => {
      nodes.push(@html.span(class="mc-ears-kw-chip lead", lead.to_upper()))
      push_comma()
      has_leading_clause = true
    }
    None => ()
  }
  match req.feature() {
    Some(feature) => {
      nodes.push(
        @html.span(class="mc-ears-clause feature", [
          @html.span(class="mc-ears-kw-chip feature", "WHERE"),
          render_md_inline_text(feature),
        ]),
      )
      push_comma()
      has_leading_clause = true
    }
    None => ()
  }
  for state in req.preconditions() {
    nodes.push(
      @html.span(class="mc-ears-clause state", [
        @html.span(class="mc-ears-kw-chip state", "WHILE"),
        render_md_inline_text(state),
      ]),
    )
    push_comma()
    has_leading_clause = true
  }
  let mut unwanted = false
  match req.trigger() {
    Some(Event(event)) => {
      nodes.push(
        @html.span(class="mc-ears-clause event", [
          @html.span(class="mc-ears-kw-chip event", "WHEN"),
          render_md_inline_text(event),
        ]),
      )
      push_comma()
      has_leading_clause = true
    }
    Some(Unwanted(cond)) => {
      nodes.push(
        @html.span(class="mc-ears-clause unwanted", [
          @html.span(class="mc-ears-kw-chip unwanted", "IF"),
          render_md_inline_text(cond),
        ]),
      )
      push_comma()
      nodes.push(@html.span(class="mc-ears-kw-chip unwanted", "THEN"))
      has_leading_clause = true
      unwanted = true
    }
    None => ()
  }
  let at_start = !has_leading_clause
  let (subject_text, subject_title) : (String, String?) = match req.subject() {
    Determined(opener~, system~) =>
      ("\{cap_word(opener.to_string(), at_start && !unwanted)} \{system}", None)
    Noun(system) => (system, None)
    Pronoun(opener~, resolved~) =>
      (
        cap_word(opener.to_string(), at_start && !unwanted),
        resolved.map(sys => "Refers to \{sys}"),
      )
  }
  let subject_node : @html.Html = match subject_title {
    Some(title) => @html.span(class="mc-ears-subject", title~, subject_text)
    None => @html.span(class="mc-ears-subject", subject_text)
  }
  nodes.push(subject_node)
  let modal = req.modal()
  let modal_text = modal.verb.to_string().to_upper() +
    (if modal.negated { " NOT" } else { "" })
  let modal_cls = if modal.negated {
    "mc-ears-modal negated"
  } else {
    "mc-ears-modal positive"
  }
  nodes.push(@html.text(" "))
  nodes.push(@html.span(class=modal_cls, modal_text))
  nodes.push(@html.text(" "))
  nodes.push(render_ears_response_inline(req.response()))
  @html.p(class="mc-ears-sentence", nodes)
}

///|
fn render_scenario_card(sc : @app.WireScenario) -> @html.Html {
  @html.div(class="mc-scenario-card", [
    @html.div(class="mc-scenario-title", render_md_inline_text(sc.title)),
    @html.div(class="mc-scenario-grid", [
      @html.span(class="mc-scenario-kw-cell", [
        @html.span(class="mc-ears-kw-chip event", "WHEN"),
      ]),
      @html.span(class="mc-scenario-body", render_md_inline_text(sc.when_text)),
      @html.span(class="mc-scenario-kw-cell", [
        @html.span(class="mc-ears-kw-chip then", "THEN"),
      ]),
      @html.span(class="mc-scenario-body", render_md_inline_text(sc.then_text)),
    ]),
  ])
}

///|
/// Renders all requirements of a Main Specification or Change Spec Delta as a
/// structured Engineering Specification Sheet with EARS clause highlighting
/// and aligned `WHEN` / `THEN` verification scenario cards.
fn render_structured_spec_requirements(
  reqs : ReadOnlyArray[@app.WireRequirementDelta],
  heading_title~ : String = "",
  is_delta~ : Bool,
  card_offset~ : Int32 = 0,
  card_comments? : @ui.CardComments,
  show_section_times~ : @ui.SectionReadingTime = Hidden,
  req_duration~ : @ui.ReadingDuration = @ui.ReadingDuration::zero(),
  narration~ : @ui.SectionNarration = Hidden,
  section_index? : @ui.SectionIndex,
  is_speakable? : Bool,
) -> @html.Html {
  let cards : Array[@html.Html] = []
  let req_time_label = if show_section_times.is_shown() {
    req_duration.section_label()
  } else {
    ""
  }
  let is_speaking = match (narration, section_index) {
    (Ready(active_section=Some(active), ..), Some(sidx)) => active == sidx
    _ => false
  }
  let label_title = if !heading_title.trim().is_empty() {
    heading_title.trim().to_owned()
  } else if is_delta {
    "Requirement Deltas"
  } else {
    "Requirements"
  }
  let can_read_section = match is_speakable {
    Some(flag) => flag
    None =>
      match (narration, section_index) {
        (Ready(speakable_sections~, ..), Some(sidx)) =>
          speakable_sections.contains(sidx)
        _ => false
      }
  }
  let listen_btn : @html.Html = match (narration, section_index) {
    (Ready(on_read_section~, ..), Some(sidx)) if can_read_section =>
      @html.button(
        type_="button",
        class=if is_speaking {
          "mc-section-speak-btn active"
        } else {
          "mc-section-speak-btn"
        },
        title=if is_speaking {
          "Reading \"\{label_title}\" aloud"
        } else {
          "Read \"\{label_title}\" aloud"
        },
        attrs=@html.Attrs::build().aria_label(
          if is_speaking {
            "Reading \{label_title} aloud"
          } else {
            "Read \{label_title} aloud"
          },
        ),
        on_click=on_read_section(sidx),
        @assets.decorative_icon(
          if is_speaking {
            Volume2
          } else {
            Play
          },
          size=Xs,
        ),
      )
    _ => @html.nothing
  }
  let show_req_header = !heading_title.trim().is_empty() ||
    !req_time_label.is_empty() ||
    can_read_section
  if show_req_header {
    let base_attrs = match section_index {
      Some(sidx) =>
        @html.Attrs::build().data_set("speech-section", "\{sidx.as_int()}")
      None => @html.Attrs::build()
    }
    let hdr_attrs = if is_speaking {
      base_attrs.aria_current("true")
    } else {
      base_attrs
    }
    cards.push(
      @html.div(
        class=if is_speaking {
          "mc-spec-reqs-header speaking"
        } else {
          "mc-spec-reqs-header"
        },
        attrs=hdr_attrs,
        [
          @html.span(class="mc-kicker", "\{label_title} (\{reqs.length()})"),
          @html.span(class="mc-struct-heading-tools", [
            if !req_time_label.is_empty() {
              @html.span(class="mc-section-time-badge", [
                @assets.decorative_icon(Clock, size=Xs),
                @html.span(req_time_label),
              ])
            } else {
              @html.nothing
            },
            listen_btn,
          ]),
        ],
      ),
    )
  }
  for idx = 0; idx < reqs.length(); idx = idx + 1 {
    let req = reqs[idx]
    let (sentences, dominant_pattern) = analyze_requirement_text(req.text)
    let pattern_info = dominant_pattern.map(ears_pattern_info)
    let rail_cls = if is_delta {
      match req.kind {
        Added => "mc-spec-req delta-added"
        Modified => "mc-spec-req delta-modified"
        Removed => "mc-spec-req delta-removed"
        Renamed => "mc-spec-req delta-renamed"
      }
    } else {
      match pattern_info {
        Some(info) => "mc-spec-req \{info.css_mod}"
        None => "mc-spec-req"
      }
    }
    let meta_badges : Array[@html.Html] = []
    if is_delta {
      let (delta_label, delta_cls) = match req.kind {
        Added => ("Added", "mc-pill-good")
        Modified => ("Modified", "mc-pill-brand")
        Removed => ("Removed", "mc-pill-warn")
        Renamed => ("Renamed", "mc-pill-brand")
      }
      meta_badges.push(@html.span(class=delta_cls, delta_label))
    }
    match pattern_info {
      Some(info) =>
        meta_badges.push(
          @html.span(class="mc-ears-pattern \{info.css_mod}", info.label),
        )
      None => ()
    }
    let sc_count = req.scenarios.length()
    if sc_count > 0 {
      let sc_label = if sc_count == 1 {
        "1 scenario"
      } else {
        "\{sc_count} scenarios"
      }
      meta_badges.push(@html.span(class="mc-spec-req-count", sc_label))
    }
    let sentence_nodes = sentences
      .iter()
      .map(s => {
        match s {
          ParsedEars(r) => render_parsed_ears_sentence(r)
          LexicalFallback(raw) => render_lexical_ears_sentence(raw)
        }
      })
      .to_array()
    let scenarios_block : @html.Html = if sc_count > 0 {
      @html.div(class="mc-spec-scenarios", [
        @html.div(class="mc-spec-scenarios-head", [
          @html.span(
            if sc_count == 1 {
              "Verification scenario"
            } else {
              "Verification scenarios (\{sc_count})"
            },
          ),
        ]),
        @html.fragment(
          req.scenarios.iter().map(render_scenario_card).to_array(),
        ),
      ])
    } else {
      @html.nothing
    }
    let global_idx = card_offset + idx
    let card = "requirement-\{global_idx}"
    if card_comments is Some(comments) {
      meta_badges.push(@ui.card_comment_button(comments, card, req.title))
    }
    cards.push(
      @html.article(
        class=rail_cls,
        attrs=@html.Attrs::build().data_set("card", card),
        [
          @html.header(class="mc-spec-req-head", [
            @html.div(class="mc-spec-req-head-left", [
              @html.span(class="mc-spec-req-num", "R\{global_idx + 1}"),
              @html.h3(
                class="mc-spec-req-title",
                render_md_inline_text(req.title),
              ),
            ]),
            @html.div(class="mc-spec-req-meta", meta_badges),
          ]),
          @html.div(class="mc-ears-sentences", sentence_nodes),
          scenarios_block,
          match card_comments {
            Some(comments) => @ui.card_composer(comments, card)
            None => @html.nothing
          },
        ],
      ),
    )
  }
  @html.fragment(cards)
}

///|
/// Counts total scenarios and EARS pattern distribution across a specification
/// document for the Reading Companion panel.
fn count_spec_scenarios(
  reqs : ReadOnlyArray[@app.WireRequirementDelta],
) -> Int32 {
  let mut total = 0
  for req in reqs {
    total += req.scenarios.length()
  }
  total
}

///|
/// Renders an EARS Pattern Breakdown card in the Reading Companion panel when
/// a specification has parsed requirements.
fn render_ears_pattern_breakdown(
  reqs : ReadOnlyArray[@app.WireRequirementDelta],
) -> @html.Html {
  if reqs.is_empty() {
    return @html.nothing
  }
  let mut ubiquitous = 0
  let mut event_driven = 0
  let mut state_driven = 0
  let mut optional_feat = 0
  let mut unwanted = 0
  let mut complex = 0
  for req in reqs {
    let (_, pat) = analyze_requirement_text(req.text)
    match pat {
      Some(Ubiquitous) => ubiquitous += 1
      Some(EventDriven) => event_driven += 1
      Some(StateDriven) => state_driven += 1
      Some(OptionalFeature) => optional_feat += 1
      Some(UnwantedBehaviour) => unwanted += 1
      Some(Complex) => complex += 1
      None => ()
    }
  }
  let rows : Array[@html.Html] = []
  let add_row = (pat : @ears.Pattern, count : Int32) => {
    if count > 0 {
      let info = ears_pattern_info(pat)
      rows.push(
        @html.div(class="mc-spec-pattern-row", [
          @html.span(class="mc-ears-pattern \{info.css_mod}", info.label),
          @html.span(class="mc-spec-pattern-count", "\{count}"),
        ]),
      )
    }
  }
  add_row(EventDriven, event_driven)
  add_row(Ubiquitous, ubiquitous)
  add_row(StateDriven, state_driven)
  add_row(OptionalFeature, optional_feat)
  add_row(UnwantedBehaviour, unwanted)
  add_row(Complex, complex)
  if rows.is_empty() {
    return @html.nothing
  }
  @html.div(
    class="mc-surface-card",
    style=[
      "padding:0.75rem;display:flex;flex-direction:column;gap:0.45rem;font-size:0.75rem",
    ],
    [
      @html.span(class="mc-kicker", "EARS Patterns"),
      @html.div(class="mc-spec-pattern-list", rows),
    ],
  )
}
