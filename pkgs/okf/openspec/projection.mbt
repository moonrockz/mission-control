// Projection from a ResourceView to SpecModel (OSP-2, TRUST-1).

///|
/// Splits `text.as_str()[u_start:u_end]` into `(1-based file line, line text)`
/// pairs without creating a phantom trailing line after a final line ending.
fn slice_numbered_lines(
  text : @text.DocumentText,
  u_start : Int32,
  u_end : Int32,
) -> Array[(Int32, String)] {
  let raw = text.as_str()
  let out : Array[(Int32, String)] = []
  let mut pos = u_start
  while pos < u_end {
    let line_start = pos
    let mut line_end = pos
    while line_end < u_end &&
          raw.code_unit_at(line_end) != 10 &&
          raw.code_unit_at(line_end) != 13 {
      line_end += 1
    }
    let line_num = match
      (Some(text.code_point_offset(line_start)) catch { _ => None }) {
      Some(cp) =>
        match (Some(text.line_column_of(cp).line + 1) catch { _ => None }) {
          Some(l) => l
          None => 1
        }
      None => 1
    }
    out.push((line_num, raw[line_start:line_end].to_owned()))
    if line_end < u_end {
      if raw.code_unit_at(line_end) == 13 &&
        line_end + 1 < u_end &&
        raw.code_unit_at(line_end + 1) == 10 {
        pos = line_end + 2
      } else {
        pos = line_end + 1
      }
    } else {
      break
    }
  }
  out
}

///|
fn part_start_line(text : @text.DocumentText, part : @view.Part) -> Int32 {
  match part.selector() {
    TextSpan(r) =>
      match
        (Some(text.line_column_of(r.start()).line + 1) catch { _ => None }) {
        Some(l) => l
        None => 1
      }
    Scheme(_, _) => 1
  }
}

///|
fn parse_delta_op_fact(value : String) -> DeltaOp? {
  match value.to_upper() {
    "ADDED" => Some(Added)
    "MODIFIED" => Some(Modified)
    "REMOVED" => Some(Removed)
    "RENAMED" => Some(Renamed)
    _ => None
  }
}

///|
fn resolve_capability(
  trusted : @view.ResourceView,
  explicit : CapabilityPath?,
) -> CapabilityPath {
  if explicit is Some(c) {
    return c
  }
  if trusted.value_of(Whole, openspec_fact_key("capability")) is Some(s) {
    if (Some(CapabilityPath(s)) catch { _ => None }) is Some(c) {
      return c
    }
  }
  let raw_path = match trusted.subject().location() {
    InWorkspace(path) => Show::to_string(path)
  }
  let rel = if raw_path.has_prefix("openspec/") {
    raw_path["openspec/".length():].to_owned()
  } else {
    raw_path
  }
  if (Some(@okf.BundlePath("/" + rel)) catch { _ => None }) is Some(bp) {
    match classify(bp) {
      Some(SpecFile(capability~)) | Some(DeltaFile(capability~, ..)) =>
        return capability
      _ => ()
    }
  }
  CapabilityPath("spec") catch {
    _ => abort("fallback capability name is invalid")
  }
}

///|
fn code_block_line_ranges(
  text : @text.DocumentText,
  part : @view.Part,
) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  for cb in collect_descendants(part, p => p.kind() is CodeBlock) {
    if cb.selector() is TextSpan(r) && r.end() > r.start() {
      let start_line = match
        (Some(text.line_column_of(r.start()).line + 1) catch { _ => None }) {
        Some(l) => l
        None => continue
      }
      let end_line = match
        (Some(text.line_column_of(r.end() - 1).line + 1) catch { _ => None }) {
        Some(l) => l
        None => start_line
      }
      out.push((start_line, end_line))
    }
  }
  out
}

///|
fn line_in_ranges(line : Int32, ranges : ArrayView[(Int32, Int32)]) -> Bool {
  for r in ranges {
    if line >= r.0 && line <= r.1 {
      return true
    }
  }
  false
}

///|
/// Collects all descendants of `part` in document order that satisfy `pred`.
fn collect_descendants(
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
/// Projects renames and incomplete renames of a `RENAMED Requirements` section
/// solely from built-in trusted `rename-from` and `rename-to` range facts in
/// `trusted` (REN-1, PROJ-1).
fn project_renames_of_section(
  trusted : @view.ResourceView,
  text : @text.DocumentText,
  section_part : @view.Part,
  builder : DeltaBuilder,
) -> Unit {
  let from_key = openspec_fact_key("rename-from")
  let to_key = openspec_fact_key("rename-to")
  let subtree : Array[@view.Part] = [section_part]
  for child in collect_descendants(section_part, _ => true) {
    subtree.push(child)
  }
  let entries : Array[(Int32, String?, String?)] = []
  for part in subtree {
    let key = part.key()
    let from_ranges = trusted.ranges_in(key, from_key)
    let to_ranges = trusted.ranges_in(key, to_key)
    if from_ranges.is_empty() && to_ranges.is_empty() {
      continue
    }
    let from_by_range : Map[@text.TextRange, String] = Map([])
    let to_by_range : Map[@text.TextRange, String] = Map([])
    let all_ranges : Array[@text.TextRange] = []
    for pair in from_ranges {
      if !from_by_range.contains(pair.0) {
        from_by_range[pair.0] = pair.1
        all_ranges.push(pair.0)
      }
    }
    for pair in to_ranges {
      if !to_by_range.contains(pair.0) {
        to_by_range[pair.0] = pair.1
        if !from_by_range.contains(pair.0) {
          all_ranges.push(pair.0)
        }
      }
    }
    for range in all_ranges {
      entries.push(
        (range.start(), from_by_range.get(range), to_by_range.get(range)),
      )
    }
  }
  entries.sort_by((a, b) => a.0.compare(b.0))
  for entry in entries {
    let (start_cp, from_opt, to_opt) = entry
    let line = (text.line_column_of(start_cp).line catch { _ => 0 }) + 1
    match (from_opt, to_opt) {
      (Some(f_raw), Some(t_raw)) => {
        let f_name = try RequirementName(f_raw) catch {
          _ => continue
        } noraise {
          n => n
        }
        let t_name = try RequirementName(t_raw) catch {
          _ => continue
        } noraise {
          n => n
        }
        builder.renames.push({ from: f_name, to: t_name, line, })
      }
      (Some(f_raw), None) =>
        if (Some(RequirementName(f_raw)) catch { _ => None }) is Some(from) {
          builder.incomplete.push(MissingTo(from~, line~))
        }
      (None, Some(t_raw)) =>
        if (Some(RequirementName(t_raw)) catch { _ => None }) is Some(to) {
          builder.incomplete.push(MissingFrom(to~, line~))
        }
      (None, None) => ()
    }
  }
}

///|
/// Projects a `SpecModel` from a resource view, its text, and caller EARS
/// dialects (defaulting to the OpenSpec dialect).
///
/// Reads only facts trusted by `BuiltIn` (`view.trusted_by(BuiltIn)`), so
/// classifier rules of lower layers cannot alter the structured content.
pub fn SpecModel::of_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
  capability? : CapabilityPath,
  dialects? : ArrayView[&@ears.Dialect],
) -> SpecModel {
  let trusted = view.trusted_by(BuiltIn)
  let default_dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let active_dialects = match dialects {
    Some(d) => d
    None => default_dialects[:]
  }
  let cap = resolve_capability(trusted, capability)
  let type_key = @view.FactKey::type_key()
  let op_key = openspec_fact_key("operation")
  let name_key = openspec_fact_key("name")
  let keyword_key = openspec_fact_key("keyword")
  let clause_role_key = openspec_fact_key("clause-role")
  let raw = text.as_str()
  let outline = trusted.outline()
  let all_parts = outline.all_parts()

  // 1. Purpose section(s).
  let mut has_purpose = false
  let purpose_lines : Array[String] = []
  for part in all_parts {
    if trusted.has_fact(Part(part.key()), type_key, "Purpose") &&
      part.selector() is TextSpan(r) {
      has_purpose = true
      let u_start = text.utf16_offset(r.start()) catch { _ => continue }
      let u_end = text.utf16_offset(r.end()) catch { _ => continue }
      let body_start = section_body_utf16_start(raw, u_start, u_end)
      for pair in slice_numbered_lines(text, body_start, u_end) {
        purpose_lines.push(pair.1)
      }
    }
  }
  let purpose = if has_purpose {
    Some(purpose_lines.join("\n").trim(chars="\n ").to_owned())
  } else {
    None
  }

  // 2. Delta sections.
  let deltas : Array[DeltaBuilder] = []
  let delta_by_key : Map[@view.PartKey, Int32] = Map([])
  for part in all_parts {
    let target = @view.Target::Part(part.key())
    if trusted.has_fact(target, type_key, "Delta Section") {
      if trusted.value_of(target, op_key).bind(parse_delta_op_fact) is Some(op) {
        let builder : DeltaBuilder = {
          op,
          requirements: [],
          renames: [],
          incomplete: [],
          pending_from: None,
        }
        if op is Renamed {
          project_renames_of_section(trusted, text, part, builder)
        }
        delta_by_key[part.key()] = deltas.length()
        deltas.push(builder)
      }
    }
  }

  // 3. Requirements, unnamed requirements, scenarios, and clauses.
  let requirements : Array[Requirement] = []
  let unnamed : Array[Int32] = []
  let is_scenario = (k : @view.PartKey) => {
    trusted.has_fact(Part(k), type_key, "Scenario")
  }
  for part in all_parts {
    let target = @view.Target::Part(part.key())
    guard trusted.has_fact(target, type_key, "Requirement") else { continue }
    let req_line = part_start_line(text, part)
    let req_name = match trusted.value_of(target, name_key) {
      Some(s) => Some(RequirementName(s)) catch { _ => None }
      None => None
    }
    guard req_name is Some(name) else {
      unnamed.push(req_line)
      continue
    }
    let cb_ranges = code_block_line_ranges(text, part)
    let raw_lines : Array[(Int32, String)] = match
      requirement_text_range(text, part, is_scenario) {
      Some(body_range) => {
        let u_start = text.utf16_offset(body_range.start()) catch { _ => 0 }
        let u_end = text.utf16_offset(body_range.end()) catch { _ => 0 }
        slice_numbered_lines(text, u_start, u_end)
        .iter()
        .filter(pair => !line_in_ranges(pair.0, cb_ranges[:]))
        .collect()
      }
      None => []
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

    // Scenarios under this requirement part.
    let scen_parts = collect_descendants(part, p => is_scenario(p.key()))
    let scenarios : Array[Scenario] = []
    for sp in scen_parts {
      let s_name = trusted.value_of(Part(sp.key()), name_key).unwrap_or("")
      let s_line = part_start_line(text, sp)
      let when_ : Array[String] = []
      let then_ : Array[String] = []
      let mut last_clause = ""
      let clause_parts = collect_descendants(sp, p => {
        trusted.has_fact(Part(p.key()), type_key, "Clause")
      })
      for cp in clause_parts {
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
      scenarios.push({
        name: s_name,
        when_: frozen(when_),
        then_: frozen(then_),
        line: s_line,
      })
    }

    let req : Requirement = {
      name,
      text: req_text,
      scenarios: frozen(scenarios),
      line: req_line,
      text_lines: frozen(text_lines),
      sentences: ears.requirements(),
      sentence_diagnostics: ears.diagnostics(),
    }

    // Attach to enclosing delta section if any; otherwise top-level.
    let mut enclosing_delta : Int32? = None
    for anc in outline.ancestors_of(part.key()) {
      if delta_by_key.get(anc.key()) is Some(idx) {
        enclosing_delta = Some(idx)
      }
    }
    match enclosing_delta {
      Some(idx) => deltas[idx].requirements.push(req)
      None => requirements.push(req)
    }
  }

  {
    capability: cap,
    purpose,
    requirements: frozen(requirements),
    deltas: frozen(deltas.map(d => d.build())),
    unnamed_requirements: frozen(unnamed),
  }
}
