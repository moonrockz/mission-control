// Built-in OpenSpec classifiers: YAML classifier pack (Purpose, Delta Section,
// Requirement, Scenario), clause classifier in code, requirement change
// classifier in code, and EARS classifier wiring (OSP-1, CLS-3).

///|
/// The YAML classifier pack of the OpenSpec profile.
pub let openspec_classifier_pack_yaml : String =
  #|pack: openspec-classifiers
  #|classify:
  #|  - name: openspec-purpose
  #|    ignore-case: true
  #|    match:
  #|      kind: section
  #|      level: 2
  #|      title: "Purpose"
  #|    assert:
  #|      type: Purpose
  #|  - name: openspec-delta-section
  #|    ignore-case: true
  #|    match:
  #|      kind: section
  #|      level: 2
  #|      title: "{operation} Requirements"
  #|    where:
  #|      operation: [ADDED, MODIFIED, REMOVED, RENAMED]
  #|    assert:
  #|      type: Delta Section
  #|      operation: "{operation}"
  #|  - name: openspec-renames
  #|    in: { type: Requirements Specification, baseline: proposed }
  #|    rego:
  #|      budget: 1000000
  #|      module: |
  #|        package openspec.renames
  #|
  #|        code_blocks[p.key] := true if {
  #|          some p in input.parts
  #|          p.kind == "code-block"
  #|        }
  #|
  #|        extra_code_lines[n] := true if {
  #|          some p in input.parts
  #|          p.kind == "code-block"
  #|          input.lines[p.first_line - 1].part != p.key
  #|          some n in numbers.range(p.first_line, p.last_line)
  #|        }
  #|
  #|        is_renamed_section(s) if {
  #|          "Delta Section" in s.facts.type
  #|          some op in s.facts.operation
  #|          upper(op) == "RENAMED"
  #|        }
  #|
  #|        strip_req_prefix(s) := trim_prefix(s, "### Requirement:") if {
  #|          startswith(s, "### Requirement:")
  #|        } else := trim_prefix(s, "Requirement:") if {
  #|          startswith(s, "Requirement:")
  #|        } else := s
  #|
  #|        unwrap_req_name(raw) := name if {
  #|          unwrapped := trim(raw, " \t`")
  #|          name := trim(strip_req_prefix(unwrapped), " \t")
  #|          name != ""
  #|        }
  #|
  #|        rename_entry(l) := {"side": "from", "name": name, "line": l} if {
  #|          part := l.part
  #|          object.get(code_blocks, part, false) == false
  #|          object.get(extra_code_lines, l.number, false) == false
  #|          t := trim_left(l.text, " \t-")
  #|          startswith(t, "FROM:")
  #|          name := unwrap_req_name(trim_prefix(t, "FROM:"))
  #|        } else := {"side": "to", "name": name, "line": l} if {
  #|          part := l.part
  #|          object.get(code_blocks, part, false) == false
  #|          object.get(extra_code_lines, l.number, false) == false
  #|          t := trim_left(l.text, " \t-")
  #|          startswith(t, "TO:")
  #|          name := unwrap_req_name(trim_prefix(t, "TO:"))
  #|        }
  #|
  #|        is_orphan_to(_, i) if {
  #|          i == 0
  #|        }
  #|        is_orphan_to(list, i) if {
  #|          i > 0
  #|          list[i - 1].side != "from"
  #|        }
  #|
  #|        section_lists := [entries |
  #|          some s in input.parts
  #|          is_renamed_section(s)
  #|          entries := [e |
  #|            some l in array.slice(input.lines, s.first_line, s.last_line)
  #|            e := rename_entry(l)
  #|          ]
  #|          count(entries) > 0
  #|        ]
  #|
  #|        from_facts := [
  #|          {"part": e.line.part, "start": e.line.start, "end": e.line.end, "key": "rename-from", "value": e.name}
  #|          | some list in section_lists; some e in list; e.side == "from"
  #|        ]
  #|
  #|        paired_to_facts := [
  #|          {"part": e.line.part, "start": e.line.start, "end": e.line.end, "key": "rename-to", "value": list[i + 1].name}
  #|          | some list in section_lists; some i, e in list; e.side == "from"; list[i + 1].side == "to"
  #|        ]
  #|
  #|        orphan_to_facts := [
  #|          {"part": e.line.part, "start": e.line.start, "end": e.line.end, "key": "rename-to", "value": e.name}
  #|          | some list in section_lists; some i, e in list; e.side == "to"; is_orphan_to(list, i)
  #|        ]
  #|
  #|        facts := array.concat(array.concat(from_facts, paired_to_facts), orphan_to_facts)
  #|  - name: openspec-tasks
  #|    in: { type: Tasks }
  #|    rego:
  #|      budget: 1000000
  #|      module: |
  #|        package openspec.tasks
  #|
  #|        task_prefixes := {"- [": true, "* [": true}
  #|        done_marks := {"x": "true", "X": "true"}
  #|
  #|        code_blocks[p.key] := true if {
  #|          some p in input.parts
  #|          p.kind == "code-block"
  #|        }
  #|
  #|        extra_code_lines[n] := true if {
  #|          some p in input.parts
  #|          p.kind == "code-block"
  #|          input.lines[p.first_line - 1].part != p.key
  #|          some n in numbers.range(p.first_line, p.last_line)
  #|        }
  #|
  #|        task_rows := [
  #|          {"part": part, "start": l.start, "end": l.end, "done": done, "tail": tail}
  #|          |
  #|          some l in input.lines
  #|          part := l.part
  #|          object.get(code_blocks, part, false) == false
  #|          object.get(extra_code_lines, l.number, false) == false
  #|          t := trim_left(l.text, " \t")
  #|          count(t) >= 7
  #|          task_prefixes[substring(t, 0, 3)]
  #|          substring(t, 4, 1) == "]"
  #|          done := object.get(done_marks, substring(t, 3, 1), "false")
  #|          tail := trim(substring(t, 5, -1), " \t")
  #|        ]
  #|
  #|        done_facts := [
  #|          {"part": r.part, "start": r.start, "end": r.end, "key": "task-done", "value": r.done}
  #|          | some r in task_rows
  #|        ]
  #|
  #|        text_facts := [
  #|          {"part": r.part, "start": r.start, "end": r.end, "key": "task-text", "value": r.tail}
  #|          | some r in task_rows; r.tail != ""
  #|        ]
  #|
  #|        facts := array.concat(done_facts, text_facts)
  #|  - name: openspec-requirement
  #|    match:
  #|      kind: section
  #|      level: 3
  #|      title: "Requirement:{name}"
  #|    assert:
  #|      type: Requirement
  #|      name: "{name}"
  #|  - name: openspec-scenario
  #|    match:
  #|      kind: section
  #|      level: 4
  #|      title: "Scenario:{name}"
  #|    assert:
  #|      type: Scenario
  #|      name: "{name}"
  #|

///|
let cached_openspec_pack : Ref[@packs.RulePack?] = { val: None, }

///|
/// Parses the built-in OpenSpec classifier rule pack (compiled once and cached
/// with built-in profile source `profile openspec`).
pub fn openspec_classifier_pack() -> @packs.RulePack {
  match cached_openspec_pack.val {
    Some(pack) => pack
    None => {
      let origin = @packs.PackOrigin("openspec-classifiers") catch {
        _ => abort("built-in openspec pack origin is invalid")
      }
      let source = @packs.RegoClassifierSource::built_in_profile("openspec") catch {
        _ => abort("openspec is a valid built-in profile name")
      }
      let pack = @packs.RulePack(
        origin,
        openspec_classifier_pack_yaml,
        classifier_source=source,
      ) catch {
        e =>
          abort(
            "built-in openspec classifier pack failed to parse: \{@debug.to_string(e)}",
          )
      }
      cached_openspec_pack.val = Some(pack)
      pack
    }
  }
}

///|
fn openspec_fact_key(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("invalid built-in fact key: \{name}")
  }
}

///|
/// Finds the UTF-16 offset where a section's body starts (immediately after its
/// heading line, or after both lines for an underlined Setext heading).
fn section_body_utf16_start(
  raw : String,
  u_start : Int32,
  u_end : Int32,
) -> Int32 {
  let mut line1_end = u_start
  while line1_end < u_end &&
        raw.code_unit_at(line1_end) != 10 &&
        raw.code_unit_at(line1_end) != 13 {
    line1_end += 1
  }
  let mut after_line1 = line1_end
  if after_line1 < u_end {
    if raw.code_unit_at(after_line1) == 13 &&
      after_line1 + 1 < u_end &&
      raw.code_unit_at(after_line1 + 1) == 10 {
      after_line1 += 2
    } else {
      after_line1 += 1
    }
  }
  // Check whether line 1 is an ATX heading; if not, check for a Setext
  // underline (`===` or `---`) on line 2.
  let line1_trimmed = raw[u_start:line1_end].trim_start(chars=" \t").to_owned()
  if line1_trimmed.has_prefix("#") || after_line1 >= u_end {
    return after_line1
  }
  let mut line2_end = after_line1
  while line2_end < u_end &&
        raw.code_unit_at(line2_end) != 10 &&
        raw.code_unit_at(line2_end) != 13 {
    line2_end += 1
  }
  let line2_trimmed = raw[after_line1:line2_end].trim(chars=" \t").to_owned()
  let is_setext = !line2_trimmed.is_empty() &&
    (
      line2_trimmed.iter().all(c => c == '=') ||
      line2_trimmed.iter().all(c => c == '-')
    )
  if !is_setext {
    return after_line1
  }
  let mut after_line2 = line2_end
  if after_line2 < u_end {
    if raw.code_unit_at(after_line2) == 13 &&
      after_line2 + 1 < u_end &&
      raw.code_unit_at(after_line2 + 1) == 10 {
      after_line2 += 2
    } else {
      after_line2 += 1
    }
  }
  after_line2
}

///|
/// True when the line text immediately preceding `item_u_start` has a `-` or
/// `*` bullet marker (matching `clause` in `model.mbt`).
fn has_bullet_marker_before(raw : String, item_u_start : Int32) -> Bool {
  let mut line_start = item_u_start
  while line_start > 0 &&
        raw.code_unit_at(line_start - 1) != 10 &&
        raw.code_unit_at(line_start - 1) != 13 {
    line_start -= 1
  }
  let prefix = raw[line_start:item_u_start].trim(chars=" \t").to_owned()
  prefix == "-" || prefix == "*"
}

///|
/// Built-in classifier for OpenSpec scenario clauses (`- **WHEN** ...`,
/// `* **THEN** ...`, etc.) inside parts classified as `Scenario`.
priv enum ClauseClassifier {
  ClauseClassifier
}

///|
impl @view.Classifier for ClauseClassifier with fn name(_) {
  "openspec-clause"
}

///|
impl @view.Classifier for ClauseClassifier with fn classify(_, input) {
  let type_key = @view.FactKey::type_key()
  let keyword_key = openspec_fact_key("keyword")
  let clause_role_key = openspec_fact_key("clause-role")
  let text = input.text()
  let raw = text.as_str()
  let out : Array[@view.Fact] = []
  for part in input.outline().all_parts() {
    guard part.kind() == ListItem else { continue }
    guard part.selector() is TextSpan(item_range) else { continue }
    let in_scenario = input.has_fact(Whole, type_key, "Scenario") ||
      input
      .outline()
      .ancestors_of(part.key())
      .iter()
      .any(anc => input.has_fact(Part(anc.key()), type_key, "Scenario"))
    guard in_scenario else { continue }
    let item_u_start = text.utf16_offset(item_range.start()) catch {
      _ => continue
    }
    let item_u_end = text.utf16_offset(item_range.end()) catch { _ => continue }
    guard has_bullet_marker_before(raw, item_u_start) else { continue }
    let mut first_line_end = item_u_start
    while first_line_end < item_u_end &&
          raw.code_unit_at(first_line_end) != 10 &&
          raw.code_unit_at(first_line_end) != 13 {
      first_line_end += 1
    }
    let mut pos = item_u_start
    while pos < first_line_end &&
          (raw.code_unit_at(pos) == 32 || raw.code_unit_at(pos) == 9) {
      pos += 1
    }
    guard pos + 4 <= first_line_end &&
      raw.code_unit_at(pos) == 42 &&
      raw.code_unit_at(pos + 1) == 42 else {
      continue
    }
    let rest_start = pos + 2
    let first_line_rest = raw[rest_start:first_line_end].to_owned()
    guard first_line_rest.find("**") is Some(rel_end) else { continue }
    let word = first_line_rest[:rel_end]
      .trim_end(chars=":")
      .to_owned()
      .to_upper()
    guard word == "GIVEN" || word == "WHEN" || word == "THEN" || word == "AND" else {
      continue
    }
    let mut text_u_start = rest_start + rel_end + 2
    while text_u_start < first_line_end &&
          (
            raw.code_unit_at(text_u_start) == 58 || // ':'
            raw.code_unit_at(text_u_start) == 32 || // ' '
            raw.code_unit_at(text_u_start) == // '\t'
            9
          ) {
      text_u_start += 1
    }
    let mut text_u_end = first_line_end
    while text_u_end > text_u_start &&
          (
            raw.code_unit_at(text_u_end - 1) == 32 ||
            raw.code_unit_at(text_u_end - 1) == 9
          ) {
      text_u_end -= 1
    }
    let target = @view.Target::Part(part.key())
    out.push(@view.Fact(target~, key=type_key, value="Clause"))
    out.push(@view.Fact(target~, key=keyword_key, value=word))
    let cp_start = text.code_point_offset(text_u_start) catch { _ => continue }
    let cp_end = text.code_point_offset(text_u_end) catch { _ => continue }
    if (try @text.TextRange(start=cp_start, end=cp_end) catch {
        _ => None
      } noraise {
        r => Some(r)
      })
      is Some(text_range) {
      out.push(
        @view.Fact(
          target=Within(part.key(), text_range),
          key=clause_role_key,
          value="text",
        ),
      )
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// The key of the fact that states the change of a requirement. The key
/// `change` of the profile is the name of a change, thus this key has the
/// longer name.
pub let requirement_change_key : String = "requirement-change"

///|
/// Built-in classifier for the change of a requirement. In a proposed
/// requirements specification, for each part with the type `Requirement` that
/// is inside a delta section with the operation `ADDED`, `MODIFIED` or
/// `REMOVED`, it gives the fact `requirement-change` with the operation in
/// lower case. A requirement heading in a `RENAMED Requirements` section gets
/// no fact: OpenSpec states a rename with `FROM:` and `TO:` lines. A document
/// that is not a proposed requirements specification gets no fact, also when
/// it has a delta heading. It reads only the outline and the facts.
priv enum RequirementChangeClassifier {
  RequirementChangeClassifier
}

///|
impl @view.Classifier for RequirementChangeClassifier with fn name(_) {
  "openspec-requirement-change"
}

///|
/// Tells if the facts about the full resource give a proposed requirements
/// specification: the type `Requirements Specification` and the baseline
/// `proposed`. The selector of `openspec-renames` has the same limit. The view
/// builder gives a classifier only the facts that its origin trusts, thus a
/// baseline from a bundle pack has no effect.
fn is_proposed_specification(input : @view.ClassifierInput) -> Bool {
  guard input.value_of(Whole, @view.FactKey::type_key()) is Some(type_text) else {
    return false
  }
  OpenSpecType::of_type_and_baseline(
    type_text,
    input.value_of(Whole, openspec_fact_key(baseline_key)),
  )
  is Some(SpecDelta)
}

///|
impl @view.Classifier for RequirementChangeClassifier with fn classify(_, input) {
  // Only a change proposes a change of a requirement. The OpenSpec adapter
  // gives no change for a current requirements specification.
  guard is_proposed_specification(input) else { return [] }
  let type_key = @view.FactKey::type_key()
  let op_key = openspec_fact_key("operation")
  let change_key = openspec_fact_key(requirement_change_key)
  let outline = input.outline()
  let out : Array[@view.Fact] = []
  for part in outline.all_parts() {
    let target = @view.Target::Part(part.key())
    guard input.has_fact(target, type_key, "Requirement") else { continue }
    // The delta section of the part, by the rule of `SpecModel::of_view`.
    let mut op : DeltaOp? = None
    for anc in outline.ancestors_of(part.key()) {
      let section = @view.Target::Part(anc.key())
      if input.has_fact(section, type_key, "Delta Section") &&
        input.value_of(section, op_key).bind(parse_delta_op_fact) is Some(found) {
        op = Some(found)
      }
    }
    guard op.bind(DeltaOp::requirement_change) is Some(value) else { continue }
    out.push(@view.Fact(target~, key=change_key, value~))
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Finds the earliest scenario start code-point offset inside `req_part`.
fn first_scenario_start(
  part : @view.Part,
  is_scenario : (@view.PartKey) -> Bool,
) -> Int32? {
  let mut earliest : Int32? = None
  fn visit(p : @view.Part) -> Unit {
    for child in p.parts() {
      if is_scenario(child.key()) {
        if child.selector() is TextSpan(sr) {
          match earliest {
            None => earliest = Some(sr.start())
            Some(cur) => if sr.start() < cur { earliest = Some(sr.start()) }
          }
        }
      } else {
        visit(child)
      }
    }
  }
  visit(part)
  earliest
}

///|
/// Computes the requirement text range (from the end of the requirement
/// heading to the start of its first scenario, or the end of the requirement).
fn requirement_text_range(
  text : @text.DocumentText,
  part : @view.Part,
  is_scenario : (@view.PartKey) -> Bool,
) -> @text.TextRange? {
  guard part.selector() is TextSpan(req_range) else { return None }
  let raw = text.as_str()
  let req_u_start = text.utf16_offset(req_range.start()) catch {
    _ => return None
  }
  let req_u_end = text.utf16_offset(req_range.end()) catch { _ => return None }
  let body_u_start = section_body_utf16_start(raw, req_u_start, req_u_end)
  let body_cp_start = text.code_point_offset(body_u_start) catch {
    _ => return None
  }
  let body_cp_end = match first_scenario_start(part, is_scenario) {
    Some(s) => s
    None => req_range.end()
  }
  if body_cp_start >= body_cp_end {
    return None
  }
  try @text.TextRange(start=body_cp_start, end=body_cp_end) catch {
    _ => None
  } noraise {
    r => Some(r)
  }
}

///|
/// Returns the built-in classifiers of the OpenSpec profile, in order:
/// 1. The six classifier rules from `openspec_classifier_pack_yaml` (four
///    pattern rules plus `openspec-renames` and `openspec-tasks`)
/// 2. The scenario clause classifier
/// 3. The requirement change classifier (`openspec-requirement-change`)
/// 4. The EARS classifier configured with `dialects` (default: OpenSpec dialect)
pub fn openspec_classifiers(
  dialects? : ArrayView[&@ears.Dialect],
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
) -> Array[&@view.Classifier] {
  let default_dialects : Array[&@ears.Dialect] = [@ears.openspec_dialect()]
  let active_dialects = match dialects {
    Some(d) => d
    None => default_dialects[:]
  }
  let out : Array[&@view.Classifier] = []
  let pack = openspec_classifier_pack()
  let view_budget = @packs.ViewStepBudget(limits)
  for rule in pack.classifiers() {
    out.push(
      @packs.without_classifier_problems(rule.to_classifier(view_budget~)),
    )
  }
  out.push(@packs.without_classifier_problems(ClauseClassifier))
  out.push(@packs.without_classifier_problems(RequirementChangeClassifier))
  let type_key = @view.FactKey::type_key()
  let name_key = openspec_fact_key("name")
  let ears = @knowledge.EarsClassifier(name="openspec-ears", active_dialects, input => {
    let ranges : Array[(@view.PartKey, @text.TextRange)] = []
    let text = input.text()
    let is_scenario = (k : @view.PartKey) => {
      input.has_fact(Part(k), type_key, "Scenario")
    }
    if input.has_fact(Whole, type_key, "Requirement") {
      // Native Requirement concept: collect non-scenario top-level parts
      // before the first Scenario part.
      let mut first_scen : Int32? = None
      for part in input.outline().all_parts() {
        if is_scenario(part.key()) && part.selector() is TextSpan(sr) {
          match first_scen {
            None => first_scen = Some(sr.start())
            Some(cur) => if sr.start() < cur { first_scen = Some(sr.start()) }
          }
        }
      }
      for part in input.outline().parts() {
        if is_scenario(part.key()) {
          continue
        }
        if part.selector() is TextSpan(pr) {
          let before_scen = match first_scen {
            Some(s) => pr.end() <= s
            None => true
          }
          if before_scen {
            ranges.push((part.key(), pr))
          }
        }
      }
    }
    for part in input.outline().all_parts() {
      let target = @view.Target::Part(part.key())
      if input.has_fact(target, type_key, "Requirement") &&
        input.value_of(target, name_key) is Some(_) {
        if requirement_text_range(text, part, is_scenario) is Some(r) {
          ranges.push((part.key(), r))
        }
      }
    }
    ranges
  })
  out.push(@packs.without_classifier_problems(ears))
  out
}
