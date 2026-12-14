///|
/// Extracts `when_` and `then_` clauses from all trusted `Clause` parts
/// matching `pred` inside `trusted`.
fn extract_clauses_from_parts(
  text : @text.DocumentText,
  trusted : @view.ResourceView,
  parts : ArrayView[@view.Part],
) -> (ReadOnlyArray[String], ReadOnlyArray[String]) {
  let type_key = @view.FactKey::type_key()
  let keyword_key = openspec_fact_key("keyword")
  let clause_role_key = openspec_fact_key("clause-role")
  let when_ : Array[String] = []
  let then_ : Array[String] = []
  let mut last_clause = ""
  for cp in parts {
    guard trusted.has_fact(Part(cp.key()), type_key, "Clause") else { continue }
    let kw = trusted
      .value_of(Part(cp.key()), keyword_key)
      .unwrap_or("")
      .to_upper()
    let mut clause_text = ""
    for entry in trusted.ranges_in(cp.key(), clause_role_key) {
      if entry.1 == "text" {
        clause_text = text.slice(entry.0) catch { _ => "" }
        break
      }
    }
    let eff = if kw == "AND" { last_clause } else { kw }
    if eff == "WHEN" || eff == "GIVEN" {
      when_.push(clause_text)
      last_clause = "WHEN"
    } else if eff == "THEN" {
      then_.push(clause_text)
      last_clause = "THEN"
    }
  }
  (frozen(when_), frozen(then_))
}

///|
/// Projects a native `Requirement` concept document from its resource view,
/// text, validated requirement name, frontmatter line, and EARS dialects
/// (PROJ-1, PROJ-2).
///
/// Reads only facts trusted by `BuiltIn` (`OfResource` and `BuiltIn`).
pub fn native_requirement_of_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
  name~ : RequirementName,
  line~ : Int32,
  dialects? : ArrayView[&@ears.Dialect],
) -> Requirement {
  let trusted = view.trusted_by(BuiltIn)
  let default_dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let active_dialects = match dialects {
    Some(d) => d
    None => default_dialects[:]
  }
  let type_key = @view.FactKey::type_key()
  let name_key = openspec_fact_key("name")
  let outline = trusted.outline()
  let all_parts = outline.all_parts()
  let is_scenario = (k : @view.PartKey) => {
    trusted.has_fact(Part(k), type_key, "Scenario")
  }

  // Find earliest Scenario part start (if any scenarios are embedded inside
  // the native Requirement concept file).
  let mut first_scen : Int32? = None
  for part in all_parts {
    if is_scenario(part.key()) && part.selector() is TextSpan(sr) {
      match first_scen {
        None => first_scen = Some(sr.start())
        Some(cur) => if sr.start() < cur { first_scen = Some(sr.start()) }
      }
    }
  }

  // Collect requirement text lines across one contiguous span from the first
  // non-scenario, non-code-block body part to `first_scen` (or the last body
  // part before `first_scen`), matching `SpecModel::of_view` so blank lines
  // separating paragraphs are preserved while code blocks are skipped.
  let raw_lines : Array[(Int32, String)] = []
  let mut body_start : Int32? = None
  let mut body_end : Int32 = 0
  let cb_ranges : Array[(Int32, Int32)] = []
  for part in outline.parts() {
    if is_scenario(part.key()) {
      continue
    }
    guard part.selector() is TextSpan(pr) else { continue }
    let end_cp = match first_scen {
      Some(s) =>
        if pr.start() >= s {
          continue
        } else if pr.end() > s {
          s
        } else {
          pr.end()
        }
      None => pr.end()
    }
    if part.kind() is CodeBlock {
      if (Some(text.line_column_of(pr.start())) catch { _ => None })
        is Some(slc) {
        let last_cp = if end_cp > pr.start() { end_cp - 1 } else { pr.start() }
        let elc = text.line_column_of(last_cp) catch { _ => slc }
        cb_ranges.push((slc.line + 1, elc.line + 1))
      }
      continue
    }
    for r in code_block_line_ranges(text, part) {
      cb_ranges.push(r)
    }
    if body_start is None {
      body_start = Some(pr.start())
    }
    if end_cp > body_end {
      body_end = end_cp
    }
  }
  if body_start is Some(bs) && body_end > bs {
    if (
        Some(text.utf16_offset(bs)) catch {
          _ => None
        },
        Some(text.utf16_offset(body_end)) catch {
          _ => None
        },
      )
      is (Some(u_start), Some(u_end)) &&
      u_end > u_start {
      for pair in slice_numbered_lines(text, u_start, u_end) {
        if !line_in_ranges(pair.0, cb_ranges[:]) {
          raw_lines.push(pair)
        }
      }
    }
  }

  let line_texts = raw_lines.map(p => p.1)
  let req_text = line_texts.join("\n").trim(chars="\n ").to_owned()
  let blank = (s : String) => s.iter().all(c => c == ' ')
  let mut first = 0
  let mut last = line_texts.length()
  while first < last && blank(line_texts[first]) {
    first += 1
  }
  while last > first && blank(line_texts[last - 1]) {
    last -= 1
  }
  let kept = line_texts[first:last].iter().map(ears_line).collect()
  let ears = @ears.parse_block(kept.join("\n"), dialects=active_dialects)
  let text_lines = raw_lines[first:last].iter().map(p => p.0).collect()

  // Project any embedded Scenario parts inside the Requirement concept.
  let scenarios : Array[Scenario] = []
  for part in all_parts {
    guard is_scenario(part.key()) else { continue }
    let s_name = trusted.value_of(Part(part.key()), name_key).unwrap_or("")
    let s_line = part_start_line(text, part)
    let clause_parts = collect_descendants(part, p => {
      trusted.has_fact(Part(p.key()), type_key, "Clause")
    })
    let (when_, then_) = extract_clauses_from_parts(
      text,
      trusted,
      clause_parts[:],
    )
    scenarios.push({ name: s_name, when_, then_, line: s_line, })
  }

  {
    name,
    text: req_text,
    scenarios: frozen(scenarios),
    line,
    text_lines: frozen(text_lines),
    sentences: ears.requirements(),
    sentence_diagnostics: ears.diagnostics(),
  }
}

///|
/// Projects a native `Scenario` concept document from its resource view, text,
/// resolved display name (`scenario` frontmatter field or display title), and
/// line (`scenario` line or `requirement` line) (PROJ-1, PROJ-2).
///
/// Reads only facts trusted by `BuiltIn` (`OfResource` and `BuiltIn`).
pub fn native_scenario_of_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
  name~ : String,
  line~ : Int32,
) -> Scenario {
  let trusted = view.trusted_by(BuiltIn)
  let all_parts = trusted.outline().all_parts()
  let (when_, then_) = extract_clauses_from_parts(text, trusted, all_parts[:])
  { name, when_, then_, line, }
}
