// Comparison of `SpecModel::of_view` against `parse_spec` across every
// specification and spec delta in `openspec/` and all OSP-2 fixtures (Task 6.3).

///|
#derive(Eq, Debug)
priv struct CmpScenario {
  name : String
  when_ : ReadOnlyArray[String]
  then_ : ReadOnlyArray[String]
  line : Int32
}

///|
#derive(Eq, Debug)
priv struct CmpRequirement {
  name : @openspec.RequirementName
  text : String
  scenarios : ReadOnlyArray[CmpScenario]
  line : Int32
  text_lines : ReadOnlyArray[Int32]
  sentences : ReadOnlyArray[@ears.Occurrence]
  sentence_diagnostics : ReadOnlyArray[@ears.Diagnostic]
}

///|
#derive(Eq, Debug)
priv struct CmpRename {
  from : @openspec.RequirementName
  to : @openspec.RequirementName
  line : Int32
}

///|
#derive(Eq, Debug)
priv struct CmpDelta {
  op : @openspec.DeltaOp
  requirements : ReadOnlyArray[CmpRequirement]
  renames : ReadOnlyArray[CmpRename]
  incomplete_renames : ReadOnlyArray[@openspec.IncompleteRename]
}

///|
#derive(Eq, Debug)
priv struct CmpModel {
  capability : @openspec.CapabilityPath
  purpose : String?
  requirements : ReadOnlyArray[CmpRequirement]
  deltas : ReadOnlyArray[CmpDelta]
  unnamed_requirements : ReadOnlyArray[Int32]
}

///|
fn cmp_model_of(m : @openspec.SpecModel) -> CmpModel {
  let map_req = (r : @openspec.Requirement) => {
    (
      {
        name: r.name,
        text: r.text,
        scenarios: ReadOnlyArray::from_array(
          r.scenarios
          .iter()
          .map(s => {
            (
              { name: s.name, when_: s.when_, then_: s.then_, line: s.line, } :
              CmpScenario)
          })
          .collect(),
        ),
        line: r.line,
        text_lines: r.text_lines,
        sentences: r.sentences,
        sentence_diagnostics: r.sentence_diagnostics,
      } : CmpRequirement)
  }
  {
    capability: m.capability,
    purpose: m.purpose,
    requirements: ReadOnlyArray::from_array(
      m.requirements.iter().map(map_req).collect(),
    ),
    deltas: ReadOnlyArray::from_array(
      m.deltas
      .iter()
      .map(d => {
        (
          {
            op: d.op,
            requirements: ReadOnlyArray::from_array(
              d.requirements.iter().map(map_req).collect(),
            ),
            renames: ReadOnlyArray::from_array(
              d.renames
              .iter()
              .map(rn => {
                ({ from: rn.from, to: rn.to, line: rn.line, } : CmpRename)
              })
              .collect(),
            ),
            incomplete_renames: d.incomplete_renames,
          } : CmpDelta)
      })
      .collect(),
    ),
    unnamed_requirements: m.unnamed_requirements,
  }
}

///|
fn cmp_heading(line : String) -> (Int32, String)? {
  let t = line.trim_start(chars=" ").to_owned()
  let mut level = 0
  while level < t.length() && t[level] == '#' {
    level += 1
  }
  if level == 0 || level > 6 || (level < t.length() && t[level] != ' ') {
    None
  } else {
    Some((level, t[level:].trim(chars=" \t").to_owned()))
  }
}

///|
fn cmp_clause(line : String) -> (String, String)? {
  let t = line.trim(chars=" \t").to_owned()
  guard t.has_prefix("- **") || t.has_prefix("* **") else { return None }
  let rest = t[4:].to_owned()
  guard rest.find("**") is Some(end) else { return None }
  let word = rest[:end].trim_end(chars=":").to_owned().to_upper()
  Some((word, rest[end + 2:].trim_start(chars=": \t").to_owned()))
}

///|
fn cmp_after_prefix(text : String, prefix : String) -> String? {
  if text.has_prefix(prefix) {
    Some(text[prefix.length():].trim(chars=" \t").to_owned())
  } else {
    None
  }
}

///|
fn cmp_delta_op(text : String) -> @openspec.DeltaOp? {
  match text.to_upper() {
    "ADDED REQUIREMENTS" => Some(Added)
    "MODIFIED REQUIREMENTS" => Some(Modified)
    "REMOVED REQUIREMENTS" => Some(Removed)
    "RENAMED REQUIREMENTS" => Some(Renamed)
    _ => None
  }
}

///|
fn cmp_ears_line(line : String) -> String {
  let t = line.trim_start(chars=" \t").to_owned()
  let indent = line.length() - t.length()
  let marker = if t.has_prefix("- ") || t.has_prefix("* ") || t.has_prefix("+ ") {
    2
  } else {
    let mut d = 0
    while d < t.length() && t.code_unit_at(d) >= 48 && t.code_unit_at(d) <= 57 {
      d += 1
    }
    if d > 0 && t[d:].has_prefix(". ") {
      d + 2
    } else {
      0
    }
  }
  let rest = line[indent + marker:].to_owned()
  rest.replace_all(old="**", new="").replace_all(old="__", new="")
}

///|
fn cmp_requirement_name(text : String) -> @openspec.RequirementName? {
  let t = text.trim(chars=" \t`").to_owned()
  let name = match cmp_after_prefix(t, "### Requirement:") {
    Some(n) => n
    None => cmp_after_prefix(t, "Requirement:").unwrap_or(t)
  }
  Some(@openspec.RequirementName(name)) catch {
    _ => None
  }
}

///|
fn cmp_heading_requirement(text : String) -> @openspec.RequirementName? {
  Some(@openspec.RequirementName(text["Requirement:".length():].to_owned())) catch {
    _ => None
  }
}

///|
/// Line span (1-based inclusive `[start_line, end_line]`) of a part.
fn part_line_span(
  text : @text.DocumentText,
  part : @view.Part,
) -> (Int32, Int32)? {
  guard part.selector() is TextSpan(r) else { return None }
  let start_line = (text.line_column_of(r.start()).line catch {
      _ => return None
    }) +
    1
  let end_cp = if r.end() > r.start() { r.end() - 1 } else { r.start() }
  let end_line = (text.line_column_of(end_cp).line catch { _ => return None }) +
    1
  Some((start_line, end_line))
}

///|
priv struct DetectedDiffs {
  names : Array[String]
  /// Lines where a `#` heading line is suppressed (code block or list item).
  suppress_heading : Map[Int32, Bool]
  /// Lines where a clause bullet line is suppressed (code block).
  suppress_clause : Map[Int32, Bool]
  /// Setext heading: `line1 -> (level, title)` and `skip_underline[line2] = true`.
  underlined : Map[Int32, (Int32, String)]
  skip_underline : Map[Int32, Bool]
  /// Lines where a sibling heading of level <= 3 (in req) or <= 4 (in scenario)
  /// ends the open requirement/scenario.
  sibling_ends : Map[Int32, Int32]
  /// Lines where a level-1 heading after level-2 also closes Purpose and Delta.
  level_one_after_two : Map[Int32, Bool]
}

///|
fn push_unique(arr : Array[String], name : String) -> Unit {
  if !arr.contains(name) {
    arr.push(name)
  }
}

///|
/// Detects the named OSP-2 differences between the Markdown outline and
/// `parse_spec`'s line rules on `lines`.
fn detect_named_diffs(
  text : @text.DocumentText,
  outline : @view.Outline,
  lines : ArrayView[(Int32, String)],
) -> DetectedDiffs {
  let names : Array[String] = []
  let suppress_heading : Map[Int32, Bool] = Map([])
  let suppress_clause : Map[Int32, Bool] = Map([])
  let underlined : Map[Int32, (Int32, String)] = Map([])
  let skip_underline : Map[Int32, Bool] = Map([])
  let sibling_ends : Map[Int32, Int32] = Map([])
  let level_one_after_two : Map[Int32, Bool] = Map([])

  let code_spans : Array[(Int32, Int32)] = []
  let list_item_spans : Array[(Int32, Int32)] = []
  let section_by_line : Map[Int32, (Int32, String)] = Map([])
  let mut first_level_two_line : Int32? = None
  for p in outline.all_parts() {
    guard part_line_span(text, p) is Some((s, e)) else { continue }
    match p.kind() {
      CodeBlock => code_spans.push((s, e))
      ListItem => list_item_spans.push((s, e))
      Section(level~) => {
        let title = p.title().unwrap_or("")
        section_by_line[s] = (level, title)
        if level == 2 && first_level_two_line is None {
          first_level_two_line = Some(s)
        }
      }
      _ => ()
    }
  }
  let in_spans = (spans : Array[(Int32, Int32)], ln : Int32) => {
    spans.iter().any(sp => ln >= sp.0 && ln <= sp.1)
  }

  let line_map : Map[Int32, String] = Map([])
  for pair in lines {
    line_map[pair.0] = pair.1
  }

  for s_line, info in section_by_line {
    let (level, title) = info
    if line_map.get(s_line) is Some(raw_line) {
      if cmp_heading(raw_line) is None {
        push_unique(names, "underlined-heading")
        underlined[s_line] = (level, title)
        skip_underline[s_line + 1] = true
      }
    }
    if level == 1 {
      if first_level_two_line is Some(l2) && s_line > l2 {
        push_unique(names, "level-one-heading")
        level_one_after_two[s_line] = true
      }
    }
  }

  let mut in_req = false
  let mut in_scen = false
  for pair in lines {
    let (ln, line) = pair
    if skip_underline.get(ln).unwrap_or(false) {
      continue
    }
    if in_spans(code_spans, ln) {
      if cmp_heading(line) is Some(_) {
        push_unique(names, "heading-in-code")
        suppress_heading[ln] = true
      }
      if in_scen && cmp_clause(line) is Some(_) {
        push_unique(names, "clause-in-code")
        suppress_clause[ln] = true
      }
      continue
    }
    if cmp_heading(line) is Some(_) &&
      section_by_line.get(ln) is None &&
      in_spans(list_item_spans, ln) {
      push_unique(names, "heading-in-list-item")
      suppress_heading[ln] = true
      continue
    }
    let eff_heading = match underlined.get(ln) {
      Some(h) => Some(h)
      None => cmp_heading(line)
    }
    match eff_heading {
      Some((1, _)) => {
        in_req = false
        in_scen = false
      }
      Some((2, _)) => {
        in_req = false
        in_scen = false
      }
      Some((3, t)) if t.has_prefix("Requirement:") => {
        in_req = cmp_heading_requirement(t) is Some(_)
        in_scen = false
      }
      Some((4, t)) if t.has_prefix("Scenario:") => if in_req { in_scen = true }
      Some((lvl, _)) =>
        if in_scen && lvl <= 4 {
          push_unique(names, "sibling-heading")
          sibling_ends[ln] = lvl
          in_scen = false
          if lvl <= 3 {
            in_req = false
          }
        } else if in_req && lvl <= 3 {
          push_unique(names, "sibling-heading")
          sibling_ends[ln] = lvl
          in_req = false
        }
      None => ()
    }
  }
  {
    names,
    suppress_heading,
    suppress_clause,
    underlined,
    skip_underline,
    sibling_ends,
    level_one_after_two,
  }
}

///|
priv struct AdjScenario {
  name : String
  when_ : Array[String]
  then_ : Array[String]
  line : Int32
}

///|
priv struct AdjReq {
  name : @openspec.RequirementName
  text : Array[String]
  scenarios : Array[CmpScenario]
  line : Int32
  lines : Array[Int32]
}

///|
priv struct AdjDelta {
  op : @openspec.DeltaOp
  requirements : Array[CmpRequirement]
  renames : Array[CmpRename]
  incomplete : Array[@openspec.IncompleteRename]
  mut pending_from : (@openspec.RequirementName, Int32)?
}

///|
fn AdjDelta::close_rename(self : AdjDelta) -> Unit {
  match self.pending_from {
    Some((from, line)) => self.incomplete.push(MissingTo(from~, line~))
    None => ()
  }
  self.pending_from = None
}

///|
/// Runs `parse_spec`'s exact algorithm, adjusted ONLY at the detected lines
/// of each named OSP-2 difference (with zero suppression of any other content).
fn adjusted_parse_spec(
  capability : @openspec.CapabilityPath,
  lines : ArrayView[(Int32, String)],
  diffs : DetectedDiffs,
  dialects : ArrayView[&@ears.Dialect],
) -> CmpModel {
  if diffs.names.is_empty() {
    return cmp_model_of(@openspec.parse_spec(capability, lines, dialects~))
  }
  let requirements : Array[CmpRequirement] = []
  let unnamed : Array[Int32] = []
  let deltas : Array[AdjDelta] = []
  let mut purpose : String? = None
  let mut in_purpose = false
  let purpose_lines : Array[String] = []
  let mut current_delta : AdjDelta? = None
  let mut current_req : AdjReq? = None
  let mut current_scenario : AdjScenario? = None
  let mut last_clause = ""
  let flush_scenario = () => {
    match (current_scenario, current_req) {
      (Some(s), Some(r)) =>
        r.scenarios.push({
          name: s.name,
          when_: ReadOnlyArray::from_array(s.when_),
          then_: ReadOnlyArray::from_array(s.then_),
          line: s.line,
        })
      _ => ()
    }
    current_scenario = None
  }
  let flush_req = () => {
    flush_scenario()
    match current_req {
      Some(r) => {
        let text = r.text.join("\n").trim(chars="\n ").to_owned()
        let blank = (s : String) => s.iter().all(c => c == ' ')
        let mut first = 0
        let mut last = r.text.length()
        while first < last && blank(r.text[first]) {
          first += 1
        }
        while last > first && blank(r.text[last - 1]) {
          last -= 1
        }
        let kept = r.text[first:last].iter().map(cmp_ears_line).collect()
        let ears = @ears.parse_block(kept.join("\n"), dialects~)
        let req : CmpRequirement = {
          name: r.name,
          text,
          scenarios: ReadOnlyArray::from_array(r.scenarios),
          line: r.line,
          text_lines: ReadOnlyArray::from_array(r.lines[first:last].to_owned()),
          sentences: ears.requirements(),
          sentence_diagnostics: ears.diagnostics(),
        }
        match current_delta {
          Some(d) => d.requirements.push(req)
          None => requirements.push(req)
        }
      }
      None => ()
    }
    current_req = None
  }
  for pair in lines {
    let (number, line) = pair
    if diffs.skip_underline.get(number).unwrap_or(false) {
      continue
    }
    let h = if diffs.suppress_heading.get(number).unwrap_or(false) {
      None
    } else {
      match diffs.underlined.get(number) {
        Some(u) => Some(u)
        None => cmp_heading(line)
      }
    }
    match h {
      Some((2, text)) => {
        flush_req()
        if in_purpose {
          purpose = Some(purpose_lines.join("\n").trim(chars="\n ").to_owned())
          in_purpose = false
        }
        match cmp_delta_op(text) {
          Some(op) => {
            let d : AdjDelta = {
              op,
              requirements: [],
              renames: [],
              incomplete: [],
              pending_from: None,
            }
            deltas.push(d)
            current_delta = Some(d)
          }
          None => {
            current_delta = None
            if text.to_lower() == "purpose" {
              in_purpose = true
            }
          }
        }
      }
      Some((3, text)) if text.has_prefix("Requirement:") => {
        flush_req()
        match cmp_heading_requirement(text) {
          Some(name) =>
            current_req = Some({
              name,
              text: [],
              scenarios: [],
              line: number,
              lines: [],
            })
          None => unnamed.push(number)
        }
      }
      Some((4, text)) if text.has_prefix("Scenario:") => {
        flush_scenario()
        current_scenario = Some({
          name: text["Scenario:".length():].trim(chars=" \t").to_owned(),
          when_: [],
          then_: [],
          line: number,
        })
      }
      Some((1, _)) => {
        flush_req()
        if diffs.level_one_after_two.get(number).unwrap_or(false) {
          if in_purpose {
            purpose = Some(
              purpose_lines.join("\n").trim(chars="\n ").to_owned(),
            )
            in_purpose = false
          }
          current_delta = None
        }
      }
      _ => {
        if diffs.sibling_ends.get(number) is Some(lvl) {
          if lvl <= 3 {
            flush_req()
          } else {
            flush_scenario()
          }
          continue
        }
        if in_purpose {
          purpose_lines.push(line)
          continue
        }
        match current_delta {
          Some(d) if d.op is Renamed => {
            let t = line.trim(chars=" \t-").to_owned()
            match cmp_after_prefix(t, "FROM:") {
              Some(from) =>
                match cmp_requirement_name(from) {
                  Some(name) => {
                    d.close_rename()
                    d.pending_from = Some((name, number))
                  }
                  None => ()
                }
              None =>
                match cmp_after_prefix(t, "TO:").bind(cmp_requirement_name) {
                  Some(to) =>
                    match d.pending_from {
                      Some((from, from_line)) => {
                        d.renames.push({ from, to, line: from_line, })
                        d.pending_from = None
                      }
                      None => d.incomplete.push(MissingFrom(to~, line=number))
                    }
                  None => ()
                }
            }
          }
          _ => ()
        }
        match current_scenario {
          Some(s) =>
            if !diffs.suppress_clause.get(number).unwrap_or(false) {
              match cmp_clause(line) {
                Some((word, text)) => {
                  let word = if word == "AND" { last_clause } else { word }
                  if word == "WHEN" || word == "GIVEN" {
                    s.when_.push(text)
                    last_clause = "WHEN"
                  } else if word == "THEN" {
                    s.then_.push(text)
                    last_clause = "THEN"
                  }
                }
                None => ()
              }
            }
          None =>
            match current_req {
              Some(r) => {
                r.text.push(line)
                r.lines.push(number)
              }
              None => ()
            }
        }
      }
    }
  }
  flush_req()
  if in_purpose {
    purpose = Some(purpose_lines.join("\n").trim(chars="\n ").to_owned())
  }
  {
    capability,
    purpose,
    requirements: ReadOnlyArray::from_array(requirements),
    deltas: ReadOnlyArray::from_array(
      deltas.map(d => {
        d.close_rename()
        (
          {
            op: d.op,
            requirements: ReadOnlyArray::from_array(d.requirements),
            renames: ReadOnlyArray::from_array(d.renames),
            incomplete_renames: ReadOnlyArray::from_array(d.incomplete),
          } : CmpDelta)
      }),
    ),
    unnamed_requirements: ReadOnlyArray::from_array(unnamed),
  }
}

///|
fn make_spec_view(
  path : String,
  content : String,
  dialects : ArrayView[&@ears.Dialect],
  extra_classifiers? : Array[(&@view.Classifier, @view.FactOrigin)],
) -> (@text.DocumentText, @view.ResourceView) raise {
  let text = @text.document_text(content)
  let outline = @markdown.MarkdownProvider().outline(text)
  let subject = @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = @openspec.openspec_classifiers(
    dialects~,
  ).map(c => (c, @view.FactOrigin::BuiltIn))
  if extra_classifiers is Some(more) {
    for pair in more {
      classifiers.push(pair)
    }
  }
  let view = @view.build_view(
    subject~,
    text~,
    outline~,
    classifiers=classifiers[:],
  )
  (text, view)
}

///|
fn raw_prose_lines(content : String) -> Array[(Int32, String)] {
  let text = @text.document_text(content)
  let out : Array[(Int32, String)] = []
  let lines = text.lines()
  for i in 0..<lines.length() {
    out.push((i + 1, lines[i]))
  }
  out
}

///|
fn compare_spec_text(
  label : String,
  path : String,
  capability : @openspec.CapabilityPath,
  content : String,
  dialects : ArrayView[&@ears.Dialect],
) -> (Array[String], @openspec.SpecModel, @openspec.SpecModel) raise {
  let (text, view) = make_spec_view(path, content, dialects)
  let lines = raw_prose_lines(content)
  let raw_ref = @openspec.parse_spec(capability, lines[:], dialects~)
  let view_model = @openspec.SpecModel::of_view(
    view,
    text,
    capability~,
    dialects~,
  )
  let diffs = detect_named_diffs(text, view.outline(), lines[:])
  let adj_ref = adjusted_parse_spec(capability, lines[:], diffs, dialects)
  let cmp_view = cmp_model_of(view_model)
  if cmp_view != adj_ref {
    fail(
      "projection mismatch for \{label} (diffs=\{diffs.names.join(", ")}):\nview=\{@debug.to_string(cmp_view)}\nref=\{@debug.to_string(adj_ref)}",
    )
  }
  if diffs.names.is_empty() && view_model != raw_ref {
    fail("unnamed difference for \{label}")
  }
  (diffs.names, raw_ref, view_model)
}

///|
test "SpecModel::of_view matches parse_spec across every spec and delta under openspec/" {
  let tree = repository_tree()
  let profile = @openspec.OpenSpecProfile::of_tree(
    tree,
    @okf.StoreDir("openspec"),
  )
  let dialects = profile.dialects()
  let mut checked = 0
  let mut diff_count = 0
  for entry in tree.entries() {
    let sp = entry.path.to_string()
    guard sp.has_prefix("openspec/") else { continue }
    let rel = sp["openspec/".length():].to_owned()
    let bp = @okf.BundlePath("/" + rel) catch { _ => continue }
    let cap = match @openspec.classify(bp) {
      Some(SpecFile(capability~)) => capability
      Some(DeltaFile(capability~, ..)) => capability
      _ => continue
    }
    let content = entry.content.text()
    let (diffs, raw_ref, view_model) = compare_spec_text(
      sp,
      sp,
      cap,
      content,
      dialects[:],
    )
    checked += 1
    if !diffs.is_empty() {
      diff_count += 1
      let changed = if view_model != raw_ref {
        "model differs"
      } else {
        "models equal"
      }
      println(
        "OSP-2 named difference: \{sp} -> \{diffs.join(", ")} (\{changed})",
      )
    }
  }
  println(
    "OSP-2 comparison checked \{checked} specs/deltas; \{diff_count} files with named differences",
  )
  assert_true(checked > 0)
}

///|
test "OSP-2 fixture: heading-in-code" {
  let content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|Goals.
    #|
    #|```rego
    #|# METADATA
    #|# title: Rule
    #|```
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (diffs, raw_ref, view_model) = compare_spec_text(
    "fixture/heading-in-code",
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(diffs).to_equal(["heading-in-code"])
    check
    .expect(view_model.purpose.unwrap_or("").contains("# METADATA"))
    .to_be_true()
    check.expect(raw_ref.purpose != view_model.purpose).to_be_true()
  })
}

///|
test "OSP-2 fixture: clause-in-code" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Score floor
    #|WHEN a score is low, the gate SHALL fail.
    #|
    #|#### Scenario: Low score
    #|- **WHEN** score is 80
    #|- **THEN** gate fails
    #|
    #|```markdown
    #|- **THEN** this is example code
    #|```
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (diffs, raw_ref, view_model) = compare_spec_text(
    "fixture/clause-in-code",
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(diffs).to_equal(["clause-in-code"])
    check
    .expect(view_model.requirements[0].scenarios[0].then_)
    .to_equal(["gate fails"])
    check
    .expect(raw_ref.requirements[0].scenarios[0].then_)
    .to_equal(["gate fails", "this is example code"])
  })
}

///|
test "OSP-2 fixture: heading-in-list-item" {
  let content =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: Score floor
    #|- item one
    #|
    #|  ## Notes
    #|
    #|### Requirement: Score log
    #|The gate SHALL write a log.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (diffs, raw_ref, view_model) = compare_spec_text(
    "fixture/heading-in-list-item",
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(diffs).to_equal(["heading-in-list-item"])
    check.expect(view_model.deltas.length()).to_equal(1)
    check
    .expect(view_model.deltas[0].requirements.map(r => r.name.to_string()))
    .to_equal(["Score floor", "Score log"])
    check
    .expect(raw_ref.deltas[0].requirements.map(r => r.name.to_string()))
    .to_equal(["Score floor"])
    check
    .expect(raw_ref.requirements.map(r => r.name.to_string()))
    .to_equal(["Score log"])
  })
}

///|
test "OSP-2 fixture: underlined-heading" {
  let content =
    #|# Spec
    #|
    #|Purpose
    #|-------
    #|
    #|Goals.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (diffs, raw_ref, view_model) = compare_spec_text(
    "fixture/underlined-heading",
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(diffs).to_equal(["underlined-heading"])
    check.expect(view_model.purpose).to_equal(Some("Goals."))
    check.expect(raw_ref.purpose).to_equal(None)
  })
}

///|
test "OSP-2 fixture: sibling-heading" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
    #|### Notes
    #|Keep this.
    #|
    #|#### Scenario: Example
    #|- **WHEN** saving
    #|- **THEN** saved
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (diffs, raw_ref, view_model) = compare_spec_text(
    "fixture/sibling-heading",
    "openspec/specs/app/demo/spec.md",
    cap,
    content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(diffs).to_equal(["sibling-heading"])
    check
    .expect(view_model.requirements[0].text)
    .to_equal("The store SHALL save.")
    check.expect(view_model.requirements[0].scenarios.length()).to_equal(0)
    check
    .expect(raw_ref.requirements[0].text.contains("### Notes"))
    .to_be_true()
    check.expect(raw_ref.requirements[0].scenarios.length()).to_equal(1)
  })
}

///|
test "OSP-2 fixture: level-one-heading in delta section and Purpose section" {
  let delta_content =
    #|# Spec Delta
    #|
    #|## ADDED Requirements
    #|
    #|# Appendix
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
  let purpose_content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|Goals.
    #|
    #|# Appendix
    #|
    #|Unrelated.
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (d_diffs, d_raw, d_view) = compare_spec_text(
    "fixture/level-one-heading-delta",
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    delta_content,
    dialects[:],
  )
  let (p_diffs, p_raw, p_view) = compare_spec_text(
    "fixture/level-one-heading-purpose",
    "openspec/specs/app/demo/spec.md",
    cap,
    purpose_content,
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(d_diffs).to_equal(["level-one-heading"])
    check.expect(d_view.deltas[0].requirements.length()).to_equal(0)
    check.expect(d_raw.deltas[0].requirements.length()).to_equal(1)
    check.expect(p_diffs).to_equal(["level-one-heading"])
    check.expect(p_view.purpose).to_equal(Some("Goals."))
    check
    .expect(p_raw.purpose.unwrap_or("").contains("Unrelated."))
    .to_be_true()
  })
}

///|
test "OSP-2 fixture: heading-in-code does not mask a dropped requirement or rename" {
  let req_content =
    #|# Spec
    #|
    #|## Purpose
    #|
    #|```sh
    #|# comment
    #|```
    #|
    #|## Requirements
    #|
    #|### Requirement: Keep me
    #|The store SHALL save.
    #|
  let rename_content =
    #|# Spec Delta
    #|
    #|## Purpose
    #|
    #|```sh
    #|# comment
    #|```
    #|
    #|## RENAMED Requirements
    #|- FROM: `### Requirement: Old name`
    #|- TO: `### Requirement: New name`
    #|
  let cap = @openspec.CapabilityPath("app/demo")
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (r_diffs, _, r_view) = compare_spec_text(
    "fixture/heading-in-code-and-req",
    "openspec/specs/app/demo/spec.md",
    cap,
    req_content,
    dialects[:],
  )
  let (rn_diffs, _, rn_view) = compare_spec_text(
    "fixture/heading-in-code-and-rename",
    "openspec/changes/c/specs/app/demo/spec.md",
    cap,
    rename_content,
    dialects[:],
  )
  let r_cmp = cmp_model_of(r_view)
  let dropped_req : CmpModel = {
    capability: r_cmp.capability,
    purpose: r_cmp.purpose,
    requirements: [],
    deltas: r_cmp.deltas,
    unnamed_requirements: r_cmp.unnamed_requirements,
  }
  let rn_cmp = cmp_model_of(rn_view)
  let dropped_rename : CmpModel = {
    capability: rn_cmp.capability,
    purpose: rn_cmp.purpose,
    requirements: rn_cmp.requirements,
    deltas: [
      {
        op: @openspec.DeltaOp::Renamed,
        requirements: [],
        renames: [],
        incomplete_renames: [],
      },
    ],
    unnamed_requirements: rn_cmp.unnamed_requirements,
  }
  let (r_text, r_v) = make_spec_view(
    "openspec/specs/app/demo/spec.md",
    req_content,
    dialects[:],
  )
  let r_lines = raw_prose_lines(req_content)
  let r_adj = adjusted_parse_spec(
    cap,
    r_lines[:],
    detect_named_diffs(r_text, r_v.outline(), r_lines[:]),
    dialects[:],
  )
  let (rn_text, rn_v) = make_spec_view(
    "openspec/changes/c/specs/app/demo/spec.md",
    rename_content,
    dialects[:],
  )
  let rn_lines = raw_prose_lines(rename_content)
  let rn_adj = adjusted_parse_spec(
    cap,
    rn_lines[:],
    detect_named_diffs(rn_text, rn_v.outline(), rn_lines[:]),
    dialects[:],
  )
  @expect.expect_all(check => {
    check.expect(r_diffs).to_equal(["heading-in-code"])
    check.expect(r_view.requirements.length()).to_equal(1)
    check.expect(dropped_req != r_adj).to_be_true()
    check.expect(rn_diffs).to_equal(["heading-in-code"])
    check.expect(rn_view.deltas[0].renames.length()).to_equal(1)
    check.expect(dropped_rename != rn_adj).to_be_true()
  })
}

///|
test "OSP-2 fixture: The store SHALL save. parses differently with two lexicons and matches parse_spec" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Requirement: Save
    #|The store SHALL save.
    #|
  let cap = @openspec.CapabilityPath("app/store")
  let d1 : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let lex = @ears.Lexicon::from_yaml("systems:\n  - The store\n")
  let d2 : Array[&@ears.Dialect] = [@ears.openspec_dialect(), lex]
  let (diffs1, raw1, view1) = compare_spec_text(
    "fixture/two-lexicons-1",
    "openspec/specs/app/store/spec.md",
    cap,
    content,
    d1[:],
  )
  let (diffs2, raw2, view2) = compare_spec_text(
    "fixture/two-lexicons-2",
    "openspec/specs/app/store/spec.md",
    cap,
    content,
    d2[:],
  )
  let subj1_ok = match
    view1.requirements[0].sentences[0].requirement().subject() {
    Determined(opener~, system~) =>
      opener.to_string() == "The" && system == "store"
    _ => false
  }
  let subj2_ok = match
    view2.requirements[0].sentences[0].requirement().subject() {
    Noun(n) => n == "The store"
    _ => false
  }
  @expect.expect_all(check => {
    check.expect(diffs1).to_equal([])
    check.expect(diffs2).to_equal([])
    check.expect(view1).to_equal(raw1)
    check.expect(view2).to_equal(raw2)
    check.expect(subj1_ok).to_be_true()
    check.expect(subj2_ok).to_be_true()
  })
}

///|
test "TRUST-1: bundle-layer Requirement classifier adds no requirement to SpecModel::of_view" {
  let content =
    #|# Spec
    #|
    #|## Requirements
    #|
    #|### Notes
    #|Not a requirement.
    #|
  let pack_yaml =
    #|pack: team-x
    #|classify:
    #|  - name: notes-is-req
    #|    match: { kind: section, level: 3, title: "Notes" }
    #|    assert: { type: Requirement, name: "Notes" }
    #|
  let pack = @packs.RulePack(@packs.PackOrigin("team-x.yaml"), pack_yaml)
  let label = @view.LayerLabel("team-x")
  let extra : Array[(&@view.Classifier, @view.FactOrigin)] = pack
    .classifiers()
    .map(r => (r.to_classifier(), @view.FactOrigin::BundleLayer(label)))
    .iter()
    .collect()
  let dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let (text, view) = make_spec_view(
    "openspec/specs/app/notes/spec.md",
    content,
    dialects[:],
    extra_classifiers=extra,
  )
  let model = @openspec.SpecModel::of_view(view, text, dialects=dialects[:])
  @expect.expect_all(check => {
    check
    .expect(
      view.origins_of(
        @view.Target::Part(@view.PartKey("0.0.0")),
        @view.FactKey::type_key(),
        "Requirement",
      ),
    )
    .to_equal([@view.FactOrigin::BundleLayer(label)])
    check.expect(model.requirements.length()).to_equal(0)
  })
}
