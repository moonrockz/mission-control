// Pure Structured Specification Sheet and EARS highlight rendering driven
// solely by validated `@view.ResourceView` facts (UI-1, UI-3, UI-4).
// Zero EARS grammar parsing happens in the web UI.

///|
/// One ordered, non-overlapping segment inside a sentence range, either plain
/// text (`role: None`) or a highlighted EARS role (`role: Some(role_name)`).
#derive(Eq, Debug)
pub(all) struct HighlightSegment {
  range : @text.TextRange
  role : String?
}

///|
pub extend HighlightSegment with Eq::{equal, not_equal}

///|
pub extend HighlightSegment with @debug.Debug::{to_repr}

///|
/// Partitions `sent_range` into contiguous, ordered, non-overlapping plain and
/// role-highlighted segments covering `[sent_range.start(), sent_range.end())`.
pub fn build_sentence_segments(
  sent_range : @text.TextRange,
  roles : ArrayView[(@text.TextRange, String)],
) -> ReadOnlyArray[HighlightSegment] {
  let valid : Array[(@text.TextRange, String)] = []
  for pair in roles {
    let (r, role) = pair
    if r.start() >= sent_range.start() &&
      r.end() <= sent_range.end() &&
      r.start() < r.end() {
      valid.push((r, role))
    }
  }
  valid.sort_by((a, b) => {
    let c = a.0.start().compare(b.0.start())
    if c != 0 {
      c
    } else {
      a.0.end().compare(b.0.end())
    }
  })
  let out : Array[HighlightSegment] = []
  let mut cursor = sent_range.start()
  for pair in valid {
    let (r, role) = pair
    if r.start() < cursor {
      continue
    }
    if r.start() > cursor {
      if (Some(@text.TextRange(start=cursor, end=r.start())) catch {
          _ => None
        })
        is Some(gap) {
        out.push({ range: gap, role: None, })
      }
    }
    out.push({ range: r, role: Some(role), })
    cursor = r.end()
  }
  if cursor < sent_range.end() {
    if (Some(@text.TextRange(start=cursor, end=sent_range.end())) catch {
        _ => None
      })
      is Some(tail) {
      out.push({ range: tail, role: None, })
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Extracted scenario data from a view's built-in trusted facts.
#derive(Eq, Debug)
pub(all) struct ViewScenario {
  name : String
  clauses : ReadOnlyArray[(String, String)]
}

///|
pub extend ViewScenario with Eq::{equal, not_equal}

///|
pub extend ViewScenario with @debug.Debug::{to_repr}

///|
/// Extracted requirement data from a view's built-in trusted facts.
#derive(Eq, Debug)
pub(all) struct ViewRequirement {
  part_key : @view.PartKey
  name : String
  delta_op : String?
  pattern : String?
  scenarios : ReadOnlyArray[ViewScenario]
}

///|
pub extend ViewRequirement with Eq::{equal, not_equal}

///|
pub extend ViewRequirement with @debug.Debug::{to_repr}

///|
fn review_fact_key(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("invalid built-in fact key: \{name}")
  }
}

///|
fn collect_descendant_parts(
  part : @view.Part,
  pred : (@view.Part) -> Bool,
) -> Array[@view.Part] {
  let out : Array[@view.Part] = []
  fn walk(p : @view.Part) -> Unit {
    for child in p.parts() {
      if pred(child) {
        out.push(child)
      }
      walk(child)
    }
  }
  walk(part)
  out
}

///|
/// Collects all part keys inside `req_part` that are NOT inside any `Scenario`
/// part, including `req_part` itself.
fn non_scenario_part_keys(
  req_part : @view.Part,
  trusted : @view.ResourceView,
  type_key : @view.FactKey,
) -> Array[@view.PartKey] {
  let out : Array[@view.PartKey] = [req_part.key()]
  fn walk(p : @view.Part) -> Unit {
    for child in p.parts() {
      if trusted.has_fact(Part(child.key()), type_key, "Scenario") {
        continue
      }
      out.push(child.key())
      walk(child)
    }
  }
  walk(req_part)
  out
}

///|
/// Extracts all built-in trusted requirements and their scenarios/clauses from
/// `(text, view)` (matching OSP-2 / UI-1).
pub fn extract_view_requirements(
  text : @text.DocumentText,
  view : @view.ResourceView,
) -> ReadOnlyArray[ViewRequirement] {
  let trusted = view.trusted_by(BuiltIn)
  let type_key = @view.FactKey::type_key()
  let name_key = review_fact_key("name")
  let op_key = review_fact_key("operation")
  let pattern_key = review_fact_key("ears-pattern")
  let kw_key = review_fact_key("keyword")
  let clause_role_key = review_fact_key("clause-role")
  let out : Array[ViewRequirement] = []
  for part in trusted.outline().all_parts() {
    let target = @view.Target::Part(part.key())
    guard trusted.has_fact(target, type_key, "Requirement") else { continue }
    guard trusted.value_of(target, name_key) is Some(req_name) &&
      !req_name.trim().is_empty() else {
      continue
    }
    let mut delta_op : String? = None
    for anc in trusted.outline().ancestors_of(part.key()) {
      let at = @view.Target::Part(anc.key())
      if trusted.has_fact(at, type_key, "Delta Section") {
        if trusted.value_of(at, op_key) is Some(op) {
          delta_op = Some(op.to_upper())
        }
      }
    }
    let pattern = trusted.value_of(target, pattern_key)
    let scen_parts = collect_descendant_parts(part, p => {
      trusted.has_fact(Part(p.key()), type_key, "Scenario")
    })
    let scenarios : Array[ViewScenario] = []
    for sp in scen_parts {
      let s_name = trusted.value_of(Part(sp.key()), name_key).unwrap_or("")
      let clause_parts = collect_descendant_parts(sp, p => {
        trusted.has_fact(Part(p.key()), type_key, "Clause")
      })
      let clauses : Array[(String, String)] = []
      for cp in clause_parts {
        let kw = trusted
          .value_of(Part(cp.key()), kw_key)
          .unwrap_or("")
          .to_upper()
        let mut clause_text = ""
        for entry in trusted.ranges_in(cp.key(), clause_role_key) {
          if entry.1 == "text" {
            clause_text = text.slice(entry.0) catch { _ => "" }
            break
          }
        }
        clauses.push((kw, clause_text))
      }
      scenarios.push({
        name: s_name,
        clauses: ReadOnlyArray::from_array(clauses[:]),
      })
    }
    out.push({
      part_key: part.key(),
      name: req_name,
      delta_op,
      pattern,
      scenarios: ReadOnlyArray::from_array(scenarios[:]),
    })
  }
  ReadOnlyArray::from_array(out[:])
}

///|
priv struct EarsPatternInfo {
  label : String
  css_mod : String
}

///|
fn ears_pattern_info_of_name(name : String) -> EarsPatternInfo? {
  match name.to_lower() {
    "ubiquitous" =>
      Some({ label: "Ubiquitous", css_mod: "pattern-ubiquitous", })
    "event-driven" => Some({ label: "Event-driven", css_mod: "pattern-event", })
    "state-driven" => Some({ label: "State-driven", css_mod: "pattern-state", })
    "optional-feature" =>
      Some({ label: "Optional", css_mod: "pattern-optional", })
    "unwanted-behaviour" =>
      Some({ label: "Unwanted", css_mod: "pattern-unwanted", })
    "complex" => Some({ label: "Complex", css_mod: "pattern-complex", })
    _ => None
  }
}

///|
priv enum ViewSentenceFact {
  ValidSentence(@text.TextRange)
  ProblemSentence(@text.TextRange, String)
}

///|
fn render_role_span(role : String, slice : String) -> @html.Html {
  let rendered = render_md_inline_text(slice)
  let attrs = @html.Attrs::build().data_set("ears-role", role)
  match role {
    "feature" => @html.span(class="mc-ears-clause feature", attrs~, rendered)
    "precondition" => @html.span(class="mc-ears-clause state", attrs~, rendered)
    "trigger" => @html.span(class="mc-ears-clause event", attrs~, rendered)
    "system" => @html.span(class="mc-ears-subject", attrs~, rendered)
    "modal" => {
      let cls = if slice.to_upper().contains("NOT") {
        "mc-ears-modal negated"
      } else {
        "mc-ears-modal positive"
      }
      @html.span(class=cls, attrs~, rendered)
    }
    "response" => @html.span(class="mc-ears-response", attrs~, rendered)
    _ => @html.span(attrs~, rendered)
  }
}

///|
fn render_view_scenario_card(sc : ViewScenario) -> @html.Html {
  let rows : Array[@html.Html] = []
  for pair in sc.clauses {
    let (kw, body) = pair
    let chip_cls = match kw {
      "WHEN" | "GIVEN" => "mc-ears-kw-chip event"
      "THEN" => "mc-ears-kw-chip then"
      _ => "mc-ears-kw-chip lead"
    }
    rows.push(
      @html.span(class="mc-scenario-kw-cell", [@html.span(class=chip_cls, kw)]),
    )
    rows.push(@html.span(class="mc-scenario-body", render_md_inline_text(body)))
  }
  @html.div(class="mc-scenario-card", [
    @html.div(class="mc-scenario-title", render_md_inline_text(sc.name)),
    @html.div(class="mc-scenario-grid", rows),
  ])
}

///|
/// Renders one requirement card directly from `(text, view)` facts with
/// `data-card="part-<key>"`, delta badge, EARS pattern badge, role highlights,
/// problem marks, scenarios, and add-comment control (no range marks/pins).
fn render_requirement_card_from_view(
  idx : Int32,
  part_key : @view.PartKey,
  name : String,
  delta_op : String?,
  text : @text.DocumentText,
  view : @view.ResourceView,
  card_comments? : @ui.CardComments,
) -> @html.Html {
  let trusted = view.trusted_by(BuiltIn)
  let type_key = @view.FactKey::type_key()
  let pattern_key = review_fact_key("ears-pattern")
  let problem_key = review_fact_key("ears-problem")
  let role_key = review_fact_key("ears-role")
  let name_key = review_fact_key("name")
  let kw_key = review_fact_key("keyword")
  let clause_role_key = review_fact_key("clause-role")
  let part_pattern = trusted
    .value_of(@view.Target::Part(part_key), pattern_key)
    .bind(ears_pattern_info_of_name)
  let op_upper = delta_op.map(op => op.to_upper())
  let rail_cls = match op_upper {
    Some("ADDED") => "mc-spec-req delta-added"
    Some("MODIFIED") => "mc-spec-req delta-modified"
    Some("REMOVED") => "mc-spec-req delta-removed"
    Some("RENAMED") => "mc-spec-req delta-renamed"
    _ =>
      match part_pattern {
        Some(info) => "mc-spec-req \{info.css_mod}"
        None => "mc-spec-req"
      }
  }
  let meta_badges : Array[@html.Html] = []
  match op_upper {
    Some("ADDED") => meta_badges.push(@html.span(class="mc-pill-good", "ADDED"))
    Some("MODIFIED") =>
      meta_badges.push(@html.span(class="mc-pill-brand", "MODIFIED"))
    Some("REMOVED") =>
      meta_badges.push(@html.span(class="mc-pill-warn", "REMOVED"))
    Some("RENAMED") =>
      meta_badges.push(@html.span(class="mc-pill-brand", "RENAMED"))
    _ => ()
  }
  match part_pattern {
    Some(info) =>
      meta_badges.push(
        @html.span(class="mc-ears-pattern \{info.css_mod}", info.label),
      )
    None => ()
  }

  // Collect sentence facts, role facts, and scenarios from the requirement part.
  let sentence_items : Array[(Int32, ViewSentenceFact)] = []
  let role_items : Array[(@text.TextRange, String)] = []
  let scenarios : Array[ViewScenario] = []
  if trusted.outline().part(part_key) is Some(req_part) {
    for k in non_scenario_part_keys(req_part, trusted, type_key) {
      for pair in trusted.ranges_in(k, pattern_key) {
        sentence_items.push((pair.0.start(), ValidSentence(pair.0)))
      }
      for pair in trusted.ranges_in(k, problem_key) {
        sentence_items.push((pair.0.start(), ProblemSentence(pair.0, pair.1)))
      }
      for pair in trusted.ranges_in(k, role_key) {
        role_items.push(pair)
      }
    }
    let scen_parts = collect_descendant_parts(req_part, p => {
      trusted.has_fact(Part(p.key()), type_key, "Scenario")
    })
    for sp in scen_parts {
      let s_name = trusted.value_of(Part(sp.key()), name_key).unwrap_or("")
      let clause_parts = collect_descendant_parts(sp, p => {
        trusted.has_fact(Part(p.key()), type_key, "Clause")
      })
      let clauses : Array[(String, String)] = []
      for cp in clause_parts {
        let kw = trusted
          .value_of(Part(cp.key()), kw_key)
          .unwrap_or("")
          .to_upper()
        let mut clause_text = ""
        for entry in trusted.ranges_in(cp.key(), clause_role_key) {
          if entry.1 == "text" {
            clause_text = text.slice(entry.0) catch { _ => "" }
            break
          }
        }
        clauses.push((kw, clause_text))
      }
      scenarios.push({
        name: s_name,
        clauses: ReadOnlyArray::from_array(clauses[:]),
      })
    }
  }
  sentence_items.sort_by((a, b) => a.0.compare(b.0))

  let sc_count = scenarios.length()
  if sc_count > 0 {
    let sc_label = if sc_count == 1 {
      "1 scenario"
    } else {
      "\{sc_count} scenarios"
    }
    meta_badges.push(@html.span(class="mc-spec-req-count", sc_label))
  }

  let sentence_nodes : Array[@html.Html] = []
  for pair in sentence_items {
    match pair.1 {
      ValidSentence(sent_range) => {
        let segs = build_sentence_segments(sent_range, role_items[:])
        let nodes : Array[@html.Html] = []
        for seg in segs {
          let slice = text.slice(seg.range) catch { _ => "" }
          match seg.role {
            Some(role) => nodes.push(render_role_span(role, slice))
            None => nodes.push(render_md_inline_text(slice))
          }
        }
        sentence_nodes.push(@html.p(class="mc-ears-sentence", nodes))
      }
      ProblemSentence(sent_range, problem) => {
        let slice = text.slice(sent_range) catch { _ => "" }
        sentence_nodes.push(
          @html.p(
            class="mc-ears-sentence mc-ears-problem",
            attrs=@html.Attrs::build().data_set("ears-problem", problem),
            [
              @html.span(class="mc-ears-problem-tag", "Not EARS: \{problem}"),
              render_md_inline_text(slice),
            ],
          ),
        )
      }
    }
  }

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
      @html.fragment(scenarios.map(render_view_scenario_card)),
    ])
  } else {
    @html.nothing
  }

  let card = "part-\{part_key.as_str()}"
  if card_comments is Some(comments) {
    meta_badges.push(@ui.card_comment_button(comments, card, name))
  }
  @html.article(
    class=rail_cls,
    attrs=@html.Attrs::build().data_set("card", card),
    [
      @html.header(class="mc-spec-req-head", [
        @html.div(class="mc-spec-req-head-left", [
          @html.span(class="mc-spec-req-num", "R\{idx + 1}"),
          @html.h3(class="mc-spec-req-title", render_md_inline_text(name)),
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
  )
}

///|
/// Counts total scenarios across payload requirements for summary chips.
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
/// Renders the Reading Companion EARS Pattern Breakdown card strictly from
/// `ears-pattern` facts of built-in trusted requirements in `view`.
fn render_ears_pattern_breakdown_from_view(
  view : @view.ResourceView,
) -> @html.Html {
  let trusted = view.trusted_by(BuiltIn)
  let type_key = @view.FactKey::type_key()
  let name_key = review_fact_key("name")
  let pattern_key = review_fact_key("ears-pattern")
  let mut ubiquitous = 0
  let mut event_driven = 0
  let mut state_driven = 0
  let mut optional_feat = 0
  let mut unwanted = 0
  let mut complex = 0
  for part in trusted.outline().all_parts() {
    let target = @view.Target::Part(part.key())
    if trusted.has_fact(target, type_key, "Requirement") &&
      trusted.value_of(target, name_key) is Some(n) &&
      !n.trim().is_empty() {
      match trusted.value_of(target, pattern_key) {
        Some("ubiquitous") => ubiquitous += 1
        Some("event-driven") => event_driven += 1
        Some("state-driven") => state_driven += 1
        Some("optional-feature") => optional_feat += 1
        Some("unwanted-behaviour") => unwanted += 1
        Some("complex") => complex += 1
        _ => ()
      }
    }
  }
  let rows : Array[@html.Html] = []
  let add_row = (name : String, count : Int32) => {
    if count > 0 {
      if ears_pattern_info_of_name(name) is Some(info) {
        rows.push(
          @html.div(class="mc-spec-pattern-row", [
            @html.span(class="mc-ears-pattern \{info.css_mod}", info.label),
            @html.span(class="mc-spec-pattern-count", "\{count}"),
          ]),
        )
      }
    }
  }
  add_row("event-driven", event_driven)
  add_row("ubiquitous", ubiquitous)
  add_row("state-driven", state_driven)
  add_row("optional-feature", optional_feat)
  add_row("unwanted-behaviour", unwanted)
  add_row("complex", complex)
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

///|
/// Renders Structured mode of Review from a paired `(text, view)`:
/// interleaves section cards (with tags and prose marks) and requirement cards
/// (with EARS badges, role highlights, problem marks, scenarios, and comment
/// controls, with no prose marks) in document order, preceded by any
/// `InputNotUsed` notice.
pub fn render_review_structured_from_pair(
  pair : @state.ViewPair,
  id_prefix : String,
  model : Model,
  emit : @cmd.Emit[Msg],
  diagram_host : @diagrams.DiagramHost,
) -> @html.Html {
  let cards = @ui.build_structured_cards(
    pair.text,
    pair.view,
    include_requirements=true,
  )
  let rendered_lines = ReadOnlyArray::from_array(pair.text.lines())
  let card_comments = review_card_comments(model, emit)
  let nodes : Array[@html.Html] = []
  if !pair.problems.is_empty() {
    nodes.push(
      @ui.render_view_notice(
        @state.StructuredNotice::InputProblems(pair.problems).message(),
      ),
    )
  }
  let mut req_idx = 0
  let mut sec_idx = 0
  for item in cards {
    match item {
      SectionCard(sec) => {
        let rendered = review_md_section_cards(
          [sec],
          "\{id_prefix}-sec-\{sec_idx}",
          model,
          emit,
          diagram_host,
          rendered=rendered_lines,
        )
        for h in rendered {
          nodes.push(h)
        }
        sec_idx += 1
      }
      RequirementCard(part_key~, name~, delta_op~) => {
        nodes.push(
          render_requirement_card_from_view(
            req_idx,
            part_key,
            name,
            delta_op,
            pair.text,
            pair.view,
            card_comments?,
          ),
        )
        req_idx += 1
      }
    }
  }
  if nodes.is_empty() {
    return @html.p(
      style=["margin:0;font-size:0.875rem;color:var(--rui-muted-foreground)"],
      "This document has no readable content.",
    )
  }
  @html.div(class="mc-spec-sheet", nodes)
}
