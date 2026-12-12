// Pure structured-card construction from a paired (DocumentText, ResourceView)
// for Review and Knowledge Base Structured mode (UI-1, UI-3, UI-4, UI-5).

///|
/// Computes the 0-based inclusive line span of `part` in `text`, or `None` for
/// a non-text (`Scheme`) selector. An empty text range `[p, p)` spans the
/// single line holding `p`.
pub fn part_line_span(
  text : @text.DocumentText,
  part : @view.Part,
) -> MdLineSpan? {
  match part.selector() {
    TextSpan(r) => {
      let first = text.line_column_of(r.start()).line catch { _ => return None }
      let last = if r.end() > r.start() {
        text.line_column_of(r.end() - 1).line catch {
          _ => first
        }
      } else {
        first
      }
      Some({ first, last, })
    }
    Scheme(_, _) => None
  }
}

///|
/// Returns the 0-based closing line index of a leading YAML frontmatter block
/// (`---` on line 0 through `---` or `...`), or `None` when none is present.
fn frontmatter_end_line(lines : ReadOnlyArray[String]) -> Int32? {
  guard lines.length() >= 2 && lines[0].trim() == "---" else { return None }
  for i = 1; i < lines.length(); i = i + 1 {
    let t = lines[i].trim()
    if t == "---" || t == "..." {
      return Some(i)
    }
  }
  None
}

///|
/// Parses Markdown blocks from `lines`, skipping any leading YAML frontmatter
/// block while keeping original 0-based file line numbers in each `MdLineSpan`.
fn parse_md_blocks_skipping_frontmatter(
  lines : ReadOnlyArray[String],
) -> Array[SpannedBlock] {
  match frontmatter_end_line(lines) {
    None => parse_md_blocks(lines)
    Some(fm_end) => {
      let body_start = fm_end + 1
      if body_start >= lines.length() {
        return []
      }
      let tail = ReadOnlyArray::from_array(lines[body_start:].to_owned())
      parse_md_blocks(tail).map(sb => {
        block: sb.block,
        span: {
          first: sb.span.first + body_start,
          last: sb.span.last + body_start,
        },
      })
    }
  }
}

///|
/// Returns the 0-based last line of a section's heading starting at `first`
/// (`first` for ATX `#` headings, or `first + 1` for Setext `===` / `---`
/// underlined headings).
fn section_heading_end_line(
  lines : ReadOnlyArray[String],
  first : Int32,
) -> Int32 {
  if first < 0 || first >= lines.length() {
    return first
  }
  if lines[first].trim_start(chars=" \t").has_prefix("#") {
    return first
  }
  if first + 1 < lines.length() {
    let next = lines[first + 1].trim().to_owned()
    if !next.is_empty() &&
      (next.iter().all(c => c == '=') || next.iter().all(c => c == '-')) {
      return first + 1
    }
  }
  first
}

///|
/// The change that a requirements specification states for one requirement.
/// It comes from the fact `requirement-change` about the part of the
/// requirement.
#derive(Eq, Debug)
pub(all) enum RequirementChange {
  Added
  Modified
  Removed
}

///|
pub extend RequirementChange with Eq::{equal, not_equal}

///|
pub extend RequirementChange with @debug.Debug::{to_repr}

///|
/// The key of the fact that gives the change of a requirement. A reader gets
/// the value about the part of the requirement, among the facts that the
/// built-in origin trusts, and does not read the facts of a different part.
pub fn RequirementChange::fact_key() -> @view.FactKey {
  ui_fact_key("requirement-change")
}

///|
/// The change for a value of the fact `requirement-change`. A value that is
/// not `added`, `modified` or `removed` gives `None`.
pub fn RequirementChange::of_fact_value(value : String) -> RequirementChange? {
  match value {
    "added" => Some(Added)
    "modified" => Some(Modified)
    "removed" => Some(Removed)
    _ => None
  }
}

///|
/// The text of the badge of a requirement card.
pub fn RequirementChange::label(self : RequirementChange) -> String {
  match self {
    Added => "Added"
    Modified => "Modified"
    Removed => "Removed"
  }
}

///|
/// The CSS class of a requirement card with this change.
pub fn RequirementChange::css_class(self : RequirementChange) -> String {
  match self {
    Added => "change-added"
    Modified => "change-modified"
    Removed => "change-removed"
  }
}

///|
/// One item in the ordered structured-mode card stream built from a view.
pub(all) enum StructuredCard {
  SectionCard(MdSection)
  RequirementCard(
    part_key~ : @view.PartKey,
    name~ : String,
    change~ : RequirementChange?,
  )
}

///|
priv struct ReqCardInfo {
  part_key : @view.PartKey
  name : String
  change : RequirementChange?
  span : MdLineSpan
  mut attached_to_section : Bool
}

///|
priv struct SecCardInfo {
  part_key : @view.PartKey
  title : String
  span : MdLineSpan
  heading_last : Int32
  tags : ReadOnlyArray[String]
  blocks : Array[SpannedBlock]
}

///|
fn ui_fact_key(name : String) -> @view.FactKey {
  @view.FactKey(name) catch {
    _ => abort("invalid built-in fact key: \{name}")
  }
}

///|
/// Builds the ordered structured-mode cards (section cards, `Overview` cards,
/// and optionally Review requirement cards) from `(text, view)`.
///
/// - Requirement cards read ONLY `view.trusted_by(BuiltIn)` (UI-1, TRUST-1).
/// - Section card tags read ALL origins from `view`, deduplicated (UI-1).
/// - Each non-heading, non-frontmatter block outside requirement cards lands
///   in exactly one section or `Overview` card (UI-3).
pub fn build_structured_cards(
  text : @text.DocumentText,
  view : @view.ResourceView,
  include_requirements~ : Bool = false,
) -> ReadOnlyArray[StructuredCard] {
  let lines = ReadOnlyArray::from_array(text.lines())
  let blocks = parse_md_blocks_skipping_frontmatter(lines)
  let trusted = view.trusted_by(BuiltIn)
  let type_key = @view.FactKey::type_key()
  let name_key = ui_fact_key("name")
  let change_key = RequirementChange::fact_key()

  // 1. Collect built-in Requirement cards (only when requested, i.e. Review).
  let reqs : Array[ReqCardInfo] = []
  if include_requirements {
    for part in trusted.outline().all_parts() {
      let target = @view.Target::Part(part.key())
      if trusted.has_fact(target, type_key, "Requirement") {
        if trusted.value_of(target, name_key) is Some(req_name) &&
          !req_name.trim().is_empty() {
          if part_line_span(text, part) is Some(span) {
            reqs.push({
              part_key: part.key(),
              name: req_name,
              change: trusted
              .value_of(target, change_key)
              .bind(RequirementChange::of_fact_value),
              span,
              attached_to_section: false,
            })
          }
        }
      }
    }
  }

  // 2. Collect level-2 section parts.
  let secs : Array[SecCardInfo] = []
  for part in view.outline().all_parts() {
    if part.kind() == Section(level=2) {
      if part_line_span(text, part) is Some(span) {
        let heading_last = section_heading_end_line(lines, span.first)
        let tags = view.values_of(@view.Target::Part(part.key()), type_key)
        secs.push({
          part_key: part.key(),
          title: part.title().unwrap_or(""),
          span,
          heading_last,
          tags,
          blocks: [],
        })
      }
    }
  }

  // 3. Identify a leading level-1 document title heading (omitted from cards).
  let leading_h1_lines : MdLineSpan? = if !blocks.is_empty() {
    let first_block_line = blocks[0].span.first
    let mut found : MdLineSpan? = None
    for part in view.outline().all_parts() {
      if part.kind() == Section(level=1) {
        if part_line_span(text, part) is Some(span) &&
          span.first == first_block_line {
          let end_line = section_heading_end_line(lines, span.first)
          found = Some({ first: span.first, last: end_line, })
          break
        }
      }
    }
    if found is None && blocks[0].block is Heading(level=1, ..) {
      found = Some(blocks[0].span)
    }
    found
  } else {
    None
  }

  // 4. Assign each block to a Requirement card, a level-2 Section card, or an
  //    unassigned ("overview") slot.
  let unassigned : Array[SpannedBlock] = []
  for sb in blocks {
    let line = sb.span.first
    if leading_h1_lines is Some(h1) && h1.holds(line) {
      continue
    }
    let in_req = reqs.iter().any(r => r.span.holds(line))
    if in_req {
      continue
    }
    let mut matched_sec : Int32? = None
    for i, sec in secs {
      if sec.span.holds(line) {
        matched_sec = Some(i)
        break
      }
    }
    match matched_sec {
      Some(idx) =>
        if line > secs[idx].heading_last {
          secs[idx].blocks.push(sb)
        }
      None => unassigned.push(sb)
    }
  }

  // 5. Mark which requirement cards belong inside a level-2 section.
  let sec_reqs : Array[Array[Int32]] = secs.map(_ => [])
  for r_idx, req in reqs {
    for s_idx, sec in secs {
      if sec.span.holds(req.span.first) {
        sec_reqs[s_idx].push(r_idx)
        req.attached_to_section = true
        break
      }
    }
  }

  // 6. Build ordered top-level anchors (level-2 sections, standalone
  //    requirements, and runs of unassigned blocks between them).
  // Collect boundary lines of sections and standalone requirements so
  // consecutive unassigned blocks with no section/req between them form one
  // Overview run.
  let boundaries : Array[Int32] = []
  for s_idx, sec in secs {
    if !sec.blocks.is_empty() || !sec_reqs[s_idx].is_empty() {
      boundaries.push(sec.span.first)
    }
  }
  for req in reqs {
    if !req.attached_to_section {
      boundaries.push(req.span.first)
    }
  }
  boundaries.sort()

  let overview_runs : Array[(Int32, Array[SpannedBlock])] = []
  let mut cur_run : Array[SpannedBlock] = []
  let mut cur_start = -1
  let mut prev_line = -1
  for sb in unassigned {
    let has_boundary_between = cur_start >= 0 &&
      boundaries.iter().any(b => b > prev_line && b < sb.span.first)
    if has_boundary_between && !cur_run.is_empty() {
      overview_runs.push((cur_start, cur_run))
      cur_run = []
      cur_start = -1
    }
    if cur_start < 0 {
      cur_start = sb.span.first
    }
    cur_run.push(sb)
    prev_line = sb.span.last
  }
  if !cur_run.is_empty() {
    overview_runs.push((cur_start, cur_run))
  }

  // Merge all top-level entries by their start line.
  // Tag: 0 = overview run, 1 = level-2 section, 2 = standalone requirement.
  let entries : Array[(Int32, Int32, Int32)] = []
  for i, run in overview_runs {
    entries.push((run.0, 0, i))
  }
  for i, sec in secs {
    if !sec.blocks.is_empty() || !sec_reqs[i].is_empty() {
      entries.push((sec.span.first, 1, i))
    }
  }
  for i, req in reqs {
    if !req.attached_to_section {
      entries.push((req.span.first, 2, i))
    }
  }
  entries.sort_by((a, b) => {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })

  let out : Array[StructuredCard] = []
  let mut ov_seq = 0
  let mut sec_seq = 0
  for entry in entries {
    let (_, kind, idx) = entry
    if kind == 0 {
      let run_blocks = overview_runs[idx].1
      out.push(
        SectionCard({
          index: SectionIndex::of_non_negative(sec_seq),
          card_id: Some("overview-\{ov_seq}"),
          title: "Overview",
          title_line: None,
          tags: [],
          blocks: run_blocks,
        }),
      )
      sec_seq = sec_seq + 1
      ov_seq = ov_seq + 1
    } else if kind == 1 {
      let sec = secs[idx]
      if !sec.blocks.is_empty() {
        out.push(
          SectionCard({
            index: SectionIndex::of_non_negative(sec_seq),
            card_id: Some("part-\{sec.part_key.as_str()}"),
            title: sec.title,
            title_line: Some(sec.span.first),
            tags: sec.tags,
            blocks: sec.blocks,
          }),
        )
        sec_seq = sec_seq + 1
      }
      for r_idx in sec_reqs[idx] {
        let req = reqs[r_idx]
        out.push(
          RequirementCard(
            part_key=req.part_key,
            name=req.name,
            change=req.change,
          ),
        )
      }
    } else {
      let req = reqs[idx]
      out.push(
        RequirementCard(part_key=req.part_key, name=req.name, change=req.change),
      )
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Builds section cards only (no requirement cards) from `(text, view)`,
/// used by the Knowledge Base reader and section-card tests.
pub fn section_cards_from_view(
  text : @text.DocumentText,
  view : @view.ResourceView,
) -> ReadOnlyArray[MdSection] {
  let cards = build_structured_cards(text, view, include_requirements=false)
  let out : Array[MdSection] = []
  for card in cards {
    if card is SectionCard(sec) {
      out.push(sec)
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Looks up the `DocumentReading` `SectionIndex` matching a heading's 0-based
/// `title_line` (or `None` for the implicit leading `Overview` section).
pub fn reading_section_index_for(
  reading : DocumentReading,
  title_line : Int32?,
) -> SectionIndex? {
  for sec in reading.sections() {
    if sec.title_line() == title_line {
      return Some(sec.index())
    }
  }
  None
}

///|
/// Aligns each section card's `SectionIndex` to the matching `DocumentReading`
/// section (by 0-based `title_line`) so reading-time badges and read-aloud
/// controls address the exact same section even when empty or requirements-only
/// sections are omitted from section cards.
pub fn align_md_sections_to_reading(
  sections : ReadOnlyArray[MdSection],
  reading : DocumentReading,
) -> ReadOnlyArray[MdSection] {
  let by_line : Map[Int32, SectionIndex] = Map([])
  let mut overview_idx : SectionIndex? = None
  for rsec in reading.sections() {
    match rsec.title_line() {
      Some(line) => by_line[line] = rsec.index()
      None => if overview_idx is None { overview_idx = Some(rsec.index()) }
    }
  }
  let mut matched_overview = false
  let aligned : Array[MdSection] = []
  for sec in sections {
    let idx = match sec.title_line() {
      Some(line) => by_line.get(line).unwrap_or(sec.index())
      None =>
        if !matched_overview {
          matched_overview = true
          overview_idx.unwrap_or(sec.index())
        } else {
          sec.index()
        }
    }
    aligned.push(sec.with_index(idx))
  }
  ReadOnlyArray::from_array(aligned[:])
}

///|
/// Returns the rendered block line spans of `text` (excluding frontmatter and
/// any leading H1 / section heading lines) for property-law testing.
pub fn rendered_body_block_spans_for_view(
  text : @text.DocumentText,
  view : @view.ResourceView,
) -> ReadOnlyArray[MdLineSpan] {
  let lines = ReadOnlyArray::from_array(text.lines())
  let blocks = parse_md_blocks_skipping_frontmatter(lines)
  let secs : Array[(MdLineSpan, Int32)] = []
  for part in view.outline().all_parts() {
    if part.kind() == Section(level=2) {
      if part_line_span(text, part) is Some(span) {
        secs.push((span, section_heading_end_line(lines, span.first)))
      }
    }
  }
  let leading_h1_lines : MdLineSpan? = if !blocks.is_empty() {
    let first_block_line = blocks[0].span.first
    let mut found : MdLineSpan? = None
    for part in view.outline().all_parts() {
      if part.kind() == Section(level=1) {
        if part_line_span(text, part) is Some(span) &&
          span.first == first_block_line {
          found = Some({
            first: span.first,
            last: section_heading_end_line(lines, span.first),
          })
          break
        }
      }
    }
    if found is None && blocks[0].block is Heading(level=1, ..) {
      found = Some(blocks[0].span)
    }
    found
  } else {
    None
  }
  let out : Array[MdLineSpan] = []
  for sb in blocks {
    let line = sb.span.first
    if leading_h1_lines is Some(h1) && h1.holds(line) {
      continue
    }
    let mut is_sec_heading = false
    for pair in secs {
      if pair.0.holds(line) && line <= pair.1 {
        is_sec_heading = true
        break
      }
    }
    if !is_sec_heading {
      out.push(sb.span)
    }
  }
  ReadOnlyArray::from_array(out[:])
}

///|
/// Renders a plain notice banner for Structured mode when classification is
/// unavailable or an auxiliary input file was not used (UI-5).
pub fn render_view_notice(message : String) -> @html.Html {
  @html.div(
    class="mc-view-notice",
    attrs=@html.Attrs::build().attribute("role", "status"),
    message,
  )
}
