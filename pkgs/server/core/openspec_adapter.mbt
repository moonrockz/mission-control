///|
let max_openspec_files : Int32 = 256

///|
let max_openspec_depth : Int32 = 6

///|
/// Prepared pure context for `OpenSpecIntentAdapter` (ADP-1, LIMIT-1).
/// Holds no file handles and performs no I/O.
pub struct OpenSpecAdapterContext {
  classifiers_for_path : (String) -> Array[
    (&@view.Classifier, @view.FactOrigin),
  ]
  lexicon : @ears.Lexicon?
  limits : @packs.RegoClassifierLimits
  precomputed_views : ((String) -> (@text.DocumentText, @view.ResourceView)?)?
  caller_facts_for_path : ((String) -> Array[(@view.Fact, @view.FactOrigin)])?
}

///|
/// Constructs an `OpenSpecAdapterContext`.
pub fn OpenSpecAdapterContext::OpenSpecAdapterContext(
  classifiers_for_path~ : (String) -> Array[
    (&@view.Classifier, @view.FactOrigin),
  ] = _ => [],
  lexicon? : @ears.Lexicon,
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  precomputed_views? : (String) -> (@text.DocumentText, @view.ResourceView)?,
  caller_facts_for_path? : (String) -> Array[(@view.Fact, @view.FactOrigin)],
) -> OpenSpecAdapterContext {
  {
    classifiers_for_path,
    lexicon,
    limits,
    precomputed_views,
    caller_facts_for_path,
  }
}

///|
/// Built-in canonical intent adapter for OpenSpec workspaces (`openspec/`).
pub struct OpenSpecIntentAdapter {
  priv context : OpenSpecAdapterContext?
}

///|
/// Constructs an `OpenSpecIntentAdapter`, optionally backed by a prepared
/// pure `OpenSpecAdapterContext`.
pub fn OpenSpecIntentAdapter::OpenSpecIntentAdapter(
  context? : OpenSpecAdapterContext,
) -> OpenSpecIntentAdapter {
  OpenSpecIntentAdapter::{ context, }
}

///|
/// Returns the default registered intent adapters (`OpenSpecIntentAdapter`).
pub fn default_intent_adapters() -> Array[&@intent.IntentAdapter] {
  [OpenSpecIntentAdapter() as &@intent.IntentAdapter]
}

///|
fn sanitize_title_text(raw : String, fallback : String) -> @intent.IntentTitle {
  let buf = StringBuilder()
  let mut count = 0
  for c in raw.trim() {
    let code = c.to_int()
    if code >= 0x20 && code != 0x7f && count < 180 {
      buf.write_char(c)
      count += 1
    }
  }
  let candidate = buf.to_string().trim().to_owned()
  let chosen = if candidate.is_empty() { fallback } else { candidate }
  @intent.IntentTitle(chosen) catch {
    _ =>
      @intent.IntentTitle(fallback) catch {
        _ =>
          @intent.IntentTitle("Untitled") catch {
            _ => abort("Untitled is a valid IntentTitle")
          }
      }
  }
}

///|
fn humanize_slug(slug : String) -> String {
  let parts : Array[String] = []
  for seg in slug.split("-") {
    let word = seg.to_owned()
    if !word.is_empty() {
      let buf = StringBuilder()
      let mut first = true
      for c in word {
        if first && c is ('a'..<='z') {
          buf.write_char((c.to_int() - 32).unsafe_to_char())
        } else {
          buf.write_char(c)
        }
        first = false
      }
      parts.push(buf.to_string())
    }
  }
  if parts.is_empty() {
    slug
  } else {
    parts.join(" ")
  }
}

///|
fn split_markdown_lines(content : String) -> Array[String] {
  let out : Array[String] = []
  for raw in content.split("\n") {
    let line = raw.to_owned()
    if line.has_suffix("\r") {
      out.push(line[0:line.length() - 1].to_owned())
    } else {
      out.push(line)
    }
  }
  out
}

///|
fn strip_known_title_prefix(title : String) -> String {
  let prefixes : ReadOnlyArray[String] = [
    "Change Proposal: ", "Proposal: ", "Design: ", "Tasks: ",
  ]
  for prefix in prefixes {
    if title.strip_prefix(prefix) is Some(rest) {
      let trimmed = rest.trim().to_owned()
      if !trimmed.is_empty() {
        return trimmed
      }
    }
  }
  title
}

///|
fn is_generic_heading(text : String) -> Bool {
  match text.trim().to_owned().to_lower() {
    "proposal"
    | "change proposal"
    | "design"
    | "technical design"
    | "tasks"
    | "implementation tasks"
    | "spec"
    | "spec delta"
    | "specification"
    | "delta"
    | "overview"
    | "summary"
    | "why" => true
    _ => false
  }
}

///|
fn humanize_spec_domain(rel_path : String) -> String {
  let without_prefix = match rel_path.strip_prefix("specs/") {
    Some(rest) => rest.to_owned()
    None => rel_path
  }
  let without_suffix = match without_prefix.strip_suffix("/spec.md") {
    Some(rest) => rest.to_owned()
    None =>
      match without_prefix.strip_suffix(".md") {
        Some(rest) => rest.to_owned()
        None => without_prefix
      }
  }
  let segs : Array[String] = []
  for seg in without_suffix.split("/") {
    let part = seg.to_owned()
    if !part.is_empty() {
      segs.push(humanize_slug(part))
    }
  }
  if segs.is_empty() {
    rel_path
  } else {
    segs.join(" / ")
  }
}

///|
fn packet_role_rank(role : @intent.ArtifactRole) -> Int32 {
  match role {
    Proposal => 0
    Design => 1
    SpecDelta => 2
    Tasks => 3
    MainSpec => 4
    Custom(_) => 5
  }
}

///|
fn extract_heading_title(
  lines : Array[String],
  fallback : String,
) -> @intent.IntentTitle {
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.strip_prefix("# ") is Some(rest) {
      let cleaned = strip_known_title_prefix(rest.trim().to_owned())
      if cleaned.is_empty() || is_generic_heading(cleaned) {
        return sanitize_title_text(fallback, "Untitled")
      }
      return sanitize_title_text(cleaned, fallback)
    }
  }
  sanitize_title_text(fallback, "Untitled")
}

///|
fn extract_summary(lines : Array[String]) -> String {
  let buf = StringBuilder()
  let mut in_code = false
  let mut collecting = false
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("```") {
      in_code = !in_code
      if collecting {
        break
      }
      continue
    }
    if in_code {
      continue
    }
    if trimmed.is_empty() {
      if collecting {
        break
      }
      continue
    }
    if trimmed.has_prefix("#") ||
      trimmed.has_prefix("- ") ||
      trimmed.has_prefix("* ") ||
      trimmed.has_prefix(">") ||
      trimmed.has_prefix("|") {
      if collecting {
        break
      }
      continue
    }
    if collecting {
      buf.write_char(' ')
    }
    buf.write_string(trimmed)
    collecting = true
    if buf.to_string().length() >= 220 {
      break
    }
  }
  let text = buf.to_string()
  truncate_chars(text, 240)
}

///|
fn strip_scenario_marker(line : String, keyword : String) -> String? {
  let trimmed = line.trim().to_owned()
  let body = if trimmed.strip_prefix("- ") is Some(r) {
    r.trim().to_owned()
  } else if trimmed.strip_prefix("* ") is Some(r) {
    r.trim().to_owned()
  } else {
    return None
  }
  let bold = "**\{keyword}**"
  if body.strip_prefix(bold) is Some(r) {
    return Some(r.trim().to_owned())
  }
  let plain = "\{keyword} "
  if body.strip_prefix(plain) is Some(r) {
    return Some(r.trim().to_owned())
  }
  None
}

///|

///|
/// Returns the zero-based closing delimiter line index of leading valid YAML
/// frontmatter (matching `@mdc.Frontmatter` and `apps/web/ui`), or `None`.
fn frontmatter_end_index(lines : Array[String]) -> Int32? {
  guard lines.length() >= 2 else { return None }
  let first_raw = match lines[0].strip_prefix("\u{FEFF}") {
    Some(rest) => rest.to_owned()
    None => lines[0]
  }
  guard first_raw.trim_end(chars=" \t") == "---" else { return None }
  for i = 1; i < lines.length(); i = i + 1 {
    let delimiter = lines[i].trim_end(chars=" \t")
    if delimiter == "---" || delimiter == "..." {
      let payload_lines : Array[String] = []
      for k = 1; k < i; k = k + 1 {
        payload_lines.push(lines[k])
      }
      let payload = payload_lines.join("\n")
      let is_valid = try {
        let _ = @mdc.Frontmatter::Frontmatter(payload)
        true
      } catch {
        _ => false
      }
      return if is_valid { Some(i) } else { None }
    }
  }
  None
}

///|
/// Strips leading valid YAML frontmatter, fenced code blocks, and HTML comments
/// (`<!-- ... -->`) outside matched inline code spans (including multiline
/// spans within a paragraph) and quoted HTML tag attributes so commented-out
/// or frontmatter-embedded requirements and tasks are never extracted as live

///|
/// Parses an ATX Markdown heading (`1..=6` `#` followed by space or tab) identically
/// to the web UI parser so block boundaries and requirement extraction stay in sync.
fn parse_atx_heading_line(trimmed : String) -> (Int32, String)? {
  let mut level = 0
  for ch in trimmed {
    if ch == '#' && level < 6 {
      level = level + 1
    } else {
      break
    }
  }
  guard level > 0 else { return None }
  let rest = trimmed[level:].to_owned()
  guard rest.has_prefix(" ") || rest.has_prefix("\t") else { return None }
  Some((level, rest.trim().to_owned()))
}

///|
fn extract_requirements(
  lines : Array[String],
) -> Array[@intent.RequirementDelta] {
  let visible_lines = visible_markdown_lines(lines)
  let out : Array[@intent.RequirementDelta] = []
  let mut current_kind : @intent.RequirementDeltaKind? = None
  let mut req_title : @intent.IntentTitle? = None
  let mut req_body : Array[String] = []
  let mut req_scenarios : Array[@intent.ScenarioEntry] = []
  let mut scen_title : @intent.IntentTitle? = None
  let mut scen_when : Array[String] = []
  let mut scen_then : Array[String] = []
  let mut scen_phase = 0 // 0=none, 1=when, 2=then

  fn flush_scenario() {
    match scen_title {
      Some(title) => {
        req_scenarios.push(
          @intent.ScenarioEntry(
            title~,
            when_text=scen_when.join(" "),
            then_text=scen_then.join(" "),
          ),
        )
        scen_title = None
        scen_when = []
        scen_then = []
        scen_phase = 0
      }
      None => ()
    }
  }

  fn flush_requirement() {
    flush_scenario()
    match (current_kind, req_title) {
      (Some(kind), Some(title)) => {
        out.push(
          @intent.RequirementDelta(
            kind~,
            title~,
            text=req_body.join(" ").trim().to_owned(),
            scenarios=req_scenarios,
          ),
        )
        req_title = None
        req_body = []
        req_scenarios = []
      }
      _ => {
        req_title = None
        req_body = []
        req_scenarios = []
      }
    }
  }

  for line in visible_lines {
    let trimmed = line.trim().to_owned()
    match parse_atx_heading_line(trimmed) {
      Some((2, h)) => {
        flush_requirement()
        current_kind = match h {
          "ADDED Requirements" | "Requirements" => Some(Added)
          "MODIFIED Requirements" => Some(Modified)
          "REMOVED Requirements" => Some(Removed)
          "RENAMED Requirements" => Some(Renamed)
          _ => None
        }
        continue
      }
      Some((3, h)) => {
        if current_kind is None {
          continue
        }
        if h.strip_prefix("Requirement:") is Some(rest) {
          flush_requirement()
          req_title = Some(
            sanitize_title_text(rest.trim().to_owned(), "Requirement"),
          )
          continue
        }
      }
      Some((4, h)) => {
        if current_kind is None {
          continue
        }
        if h.strip_prefix("Scenario:") is Some(rest) {
          flush_scenario()
          scen_title = Some(
            sanitize_title_text(rest.trim().to_owned(), "Scenario"),
          )
          continue
        }
      }
      _ => ()
    }
    if current_kind is None {
      continue
    }
    if scen_title is Some(_) {
      if strip_scenario_marker(trimmed, "WHEN") is Some(w) {
        scen_when.push(w)
        scen_phase = 1
      } else if strip_scenario_marker(trimmed, "THEN") is Some(t) {
        scen_then.push(t)
        scen_phase = 2
      } else if strip_scenario_marker(trimmed, "AND") is Some(a) {
        if scen_phase == 1 {
          scen_when.push("AND " + a)
        } else if scen_phase == 2 {
          scen_then.push("AND " + a)
        }
      }
      continue
    }
    if req_title is Some(_) && !trimmed.is_empty() && !trimmed.has_prefix("#") {
      req_body.push(trimmed)
    }
  }
  flush_requirement()
  out
}

///|
fn is_task_code(token : String) -> Bool {
  if token.is_empty() {
    return false
  }
  let mut has_digit = false
  for c in token {
    if c is ('0'..<='9') {
      has_digit = true
    } else if c != '.' {
      return false
    }
  }
  has_digit
}

///|
fn extract_tasks(lines : Array[String]) -> Array[@intent.TaskItem] {
  let out : Array[@intent.TaskItem] = []
  for line in visible_markdown_lines(lines) {
    let trimmed = line.trim().to_owned()
    let (completed, rest) : (Bool, String) = if trimmed.strip_prefix("- [x] ")
      is Some(r) {
      (true, r.trim().to_owned())
    } else if trimmed.strip_prefix("- [X] ") is Some(r) {
      (true, r.trim().to_owned())
    } else if trimmed.strip_prefix("- [ ] ") is Some(r) {
      (false, r.trim().to_owned())
    } else {
      continue
    }
    if rest.is_empty() {
      continue
    }
    let (code, label_text) = match rest.split_once(" ") {
      Some((first, tail)) => {
        let tok = first.to_owned()
        if is_task_code(tok) {
          (tok, tail.trim().to_owned())
        } else {
          ("", rest)
        }
      }
      None => ("", rest)
    }
    let label = sanitize_title_text(label_text, "Task")
    out.push(@intent.TaskItem(code~, label~, completed~))
  }
  out
}

///|
fn infer_change_stage_and_status(
  has_design : Bool,
  has_spec : Bool,
  progress : @intent.TaskProgress,
) -> (@intent.StageId, @intent.IntentStatus) {
  if progress.total() > 0 && progress.all_done() {
    (@intent.StageId::verify(), ReadyToVerify)
  } else if progress.total() > 0 {
    (@intent.StageId::implement(), Active)
  } else if has_design || has_spec {
    (@intent.StageId::propose(), Active)
  } else {
    (@intent.StageId::explore(), Active)
  }
}

///|
pub impl @intent.IntentAdapter for OpenSpecIntentAdapter with fn adapter_id(
  _self,
) {
  @intent.AdapterId::openspec()
}

///|
/// Classifies a workspace-relative path into `(slug, role)` when it belongs to
/// a live OpenSpec change (excluding `openspec/changes/archive/` and
/// unrecognized files). Shared by the intent adapter, server scoring,
/// `read_resource_view`, and `kb validate` (CONT-1).
pub fn live_openspec_change_role(
  rel_path : String,
) -> (String, @intent.ArtifactRole)? {
  guard rel_path.has_suffix(".md") else { return None }
  guard rel_path.strip_prefix("openspec/changes/") is Some(rel_view) else {
    return None
  }
  let rel = rel_view.to_owned()
  guard rel.split_once("/") is Some((s, r)) else { return None }
  let slug = s.to_owned()
  let inner = r.to_owned()
  if slug == "archive" || slug.is_empty() {
    return None
  }
  let role : @intent.ArtifactRole = if inner == "proposal.md" {
    Proposal
  } else if inner == "design.md" {
    Design
  } else if inner == "tasks.md" {
    Tasks
  } else if inner.has_prefix("specs/") && inner.has_suffix("/spec.md") {
    SpecDelta
  } else {
    return None
  }
  Some((slug, role))
}

///|
/// Returns the canonical `IntentId` of the live OpenSpec change that owns
/// `rel_path` in the workspace identified by `workspace_id`, or `None` when
/// `rel_path` does not belong to a live change (CONT-1).
pub fn live_intent_id_for_path(
  workspace_id : @app.WorkspaceId,
  rel_path : String,
) -> @intent.IntentId? {
  match live_openspec_change_role(rel_path) {
    Some((slug, _)) =>
      Some(
        @intent.IntentId::for_origin(
          workspace_urn=workspace_id.to_string(),
          adapter=@intent.AdapterId::openspec(),
          label=slug,
          origin_key="openspec/changes/\{slug}",
        ),
      )
    None => None
  }
}

///|
fn collapse_requirement_text(raw : String) -> String {
  let parts : Array[String] = []
  for seg in raw.split("\n") {
    let line = seg.to_owned()
    let clean = if line.has_suffix("\r") {
      line[0:line.length() - 1].to_owned()
    } else {
      line
    }
    let trimmed = clean.trim(chars=" \t").to_owned()
    if !trimmed.is_empty() {
      parts.push(trimmed)
    }
  }
  parts.join(" ")
}

///|
fn map_delta_op(op : @openspec.DeltaOp) -> @intent.RequirementDeltaKind {
  match op {
    Added => Added
    Modified => Modified
    Removed => Removed
    Renamed => Renamed
  }
}

///|
fn map_requirement_to_delta(
  kind : @intent.RequirementDeltaKind,
  req : @openspec.Requirement,
) -> @intent.RequirementDelta {
  let scenarios : Array[@intent.ScenarioEntry] = []
  for s in req.scenarios {
    scenarios.push(
      @intent.ScenarioEntry(
        title=sanitize_title_text(s.name, "Scenario"),
        when_text=s.when_.iter().collect().join(" AND "),
        then_text=s.then_.iter().collect().join(" AND "),
      ),
    )
  }
  @intent.RequirementDelta(
    kind~,
    title=sanitize_title_text(req.name.to_string(), "Requirement"),
    text=collapse_requirement_text(req.text),
    scenarios~,
  )
}

///|
fn project_requirements_from_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
  dialects : ArrayView[&@ears.Dialect],
) -> (Array[@intent.RequirementDelta], Bool) {
  let model = @openspec.SpecModel::of_view(view, text, dialects~)
  let entries : Array[(Int32, @intent.RequirementDelta)] = []
  for r in model.requirements {
    entries.push((r.line, map_requirement_to_delta(Added, r)))
  }
  let mut has_renames = false
  for d in model.deltas {
    if !d.renames.is_empty() || !d.incomplete_renames.is_empty() {
      has_renames = true
    }
    let kind = map_delta_op(d.op)
    for r in d.requirements {
      entries.push((r.line, map_requirement_to_delta(kind, r)))
    }
  }
  entries.sort_by((a, b) => a.0.compare(b.0))
  let reqs = entries.map(e => e.1)
  let has_content = !reqs.is_empty() || has_renames
  (reqs, has_content)
}

///|
fn project_tasks_from_view(
  view : @view.ResourceView,
  text : @text.DocumentText,
) -> Array[@intent.TaskItem] {
  let out : Array[@intent.TaskItem] = []
  for group in @openspec.task_groups_of_view(view, text) {
    for t in group.tasks {
      if t.text.trim().is_empty() {
        continue
      }
      let code = match t.number {
        Some(n) => n.to_string()
        None => ""
      }
      let label = sanitize_title_text(t.text, "Task")
      out.push(@intent.TaskItem(code~, label~, completed=t.done))
    }
  }
  out
}

///|
fn default_caller_facts_for_adapter(
  workspace_urn : String,
  path_str : String,
) -> Array[(@view.Fact, @view.FactOrigin)] {
  match (Some(@app.WorkspaceId(workspace_urn)) catch { _ => None }) {
    Some(ws_id) =>
      match live_intent_id_for_path(ws_id, path_str) {
        Some(id) =>
          match
            (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
              _ => None
            }) {
            Some(container) => [@scoring.containment_fact(container)]
            None => []
          }
        None => []
      }
    None => []
  }
}

///|
fn OpenSpecIntentAdapter::resolve_doc_view(
  self : OpenSpecIntentAdapter,
  workspace_urn : String,
  path_str : String,
  content : String,
) -> (@text.DocumentText, @view.ResourceView) {
  if self.context is Some(ctx) {
    if ctx.precomputed_views is Some(lookup) {
      if lookup(path_str) is Some(pair) {
        return pair
      }
    }
  }
  let text = @text.document_text(content)
  let subject = make_unbound_subject(path_str)
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = match
    self.context {
    Some(ctx) => (ctx.classifiers_for_path)(path_str)
    None => []
  }
  let lexicon : @ears.Lexicon? = match self.context {
    Some(ctx) => ctx.lexicon
    None => None
  }
  let limits = match self.context {
    Some(ctx) => ctx.limits
    None => @packs.RegoClassifierLimits::default()
  }
  let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
    self.context {
    Some(ctx) =>
      match ctx.caller_facts_for_path {
        Some(f) => f(path_str)
        None => default_caller_facts_for_adapter(workspace_urn, path_str)
      }
    None => default_caller_facts_for_adapter(workspace_urn, path_str)
  }
  let view_ctx = ViewContext(
    subject~,
    classifiers=classifiers[:],
    lexicon?,
    caller_facts=caller_facts[:],
    limits~,
  )
  let view = match
    (Some(resource_view_of(text, view_ctx)) catch { _ => None }) {
    Some(out) => out.view
    None => {
      let empty_ol = @view.Outline::empty_for(text)
      @view.build_view(subject~, text~, outline=empty_ol) catch {
        _ => abort("empty fallback view failed")
      }
    }
  }
  (text, view)
}

///|
fn append_classifier_problem_diagnostics(
  view : @view.ResourceView,
  doc_path : @intent.DocumentPath,
  diagnostics : Array[@intent.IntentDiagnostic],
) -> Unit {
  for pair in @packs.classifier_problems_of_view(view) {
    diagnostics.push(
      @intent.IntentDiagnostic(
        kind=ParseProblem("classifier_problem"),
        path=Some(doc_path),
        message=pair.0,
      ),
    )
  }
}

///|
pub impl @intent.IntentAdapter for OpenSpecIntentAdapter with fn project(
  self,
  workspace_urn~,
  docs,
) {
  let adapter = @intent.AdapterId::openspec()
  let lexicon : @ears.Lexicon? = match self.context {
    Some(ctx) => ctx.lexicon
    None => None
  }
  let profile = @openspec.OpenSpecProfile(lexicon?)
  let dialects = profile.dialects()
  let change_inputs : Map[String, Array[(Int32, String, @intent.DocumentInput)]] = Map([],
  )
  let change_titles : Map[String, @intent.IntentTitle] = Map([])
  let change_flags : Map[String, (Bool, Bool)] = Map([]) // (has_design, has_spec)
  let main_specs : Array[@intent.PacketDocument] = []
  let diagnostics : Array[@intent.IntentDiagnostic] = []

  for pair in docs {
    let (doc_path, content) = pair
    let path_str = doc_path.as_str()
    if !path_str.has_suffix(".md") {
      continue
    }
    let lines = split_markdown_lines(content)
    if live_openspec_change_role(path_str) is Some((slug, role)) {
      let inner = path_str["openspec/changes/".length() + slug.length() + 1:].to_owned()
      let fallback_title = match role {
        Proposal => humanize_slug(slug)
        Design => "Design: " + humanize_slug(slug)
        Tasks => "Tasks: " + humanize_slug(slug)
        SpecDelta => humanize_spec_domain(inner)
        _ => inner
      }
      let title = extract_heading_title(lines, fallback_title)
      let (doc_text, doc_view) = self.resolve_doc_view(
        workspace_urn, path_str, content,
      )
      append_classifier_problem_diagnostics(doc_view, doc_path, diagnostics)
      let (requirements, has_spec_content) = match role {
        SpecDelta =>
          project_requirements_from_view(doc_view, doc_text, dialects[:])
        _ => ([], true)
      }
      let tasks = match role {
        Tasks => project_tasks_from_view(doc_view, doc_text)
        _ => []
      }
      let summary = match role {
        Tasks => {
          let prog = @intent.TaskProgress::from_tasks(tasks)
          if prog.total() > 0 {
            "\{prog.completed()}/\{prog.total()} tasks completed"
          } else {
            extract_summary(lines)
          }
        }
        _ => extract_summary(lines)
      }
      let input = @intent.DocumentInput(
        role~,
        title~,
        path=doc_path,
        summary~,
        source_lines=lines,
        requirements~,
        tasks~,
      )
      let entry = (packet_role_rank(role), path_str, input)
      match change_inputs.get(slug) {
        Some(list) => list.push(entry)
        None => change_inputs[slug] = [entry]
      }
      if role is Proposal {
        change_titles[slug] = title
      }
      let (prev_design, prev_spec) = match change_flags.get(slug) {
        Some(flags) => flags
        None => (false, false)
      }
      change_flags[slug] = (
        prev_design || role is Design,
        prev_spec || role is SpecDelta,
      )
      if role is SpecDelta && !has_spec_content {
        diagnostics.push(
          @intent.IntentDiagnostic(
            kind=EmptySpec,
            path=Some(doc_path),
            message="Spec delta contains no parsed requirements",
          ),
        )
      }
    } else if path_str.strip_prefix("openspec/specs/") is Some(rel_view) {
      let rel = rel_view.to_owned()
      let title = extract_heading_title(lines, humanize_spec_domain(rel))
      let (doc_text, doc_view) = self.resolve_doc_view(
        workspace_urn, path_str, content,
      )
      append_classifier_problem_diagnostics(doc_view, doc_path, diagnostics)
      let (requirements, _) = project_requirements_from_view(
        doc_view,
        doc_text,
        dialects[:],
      )
      let summary = extract_summary(lines)
      let doc = @intent.PacketDocument::standalone(
        @intent.DocumentInput(
          role=MainSpec,
          title~,
          path=doc_path,
          summary~,
          source_lines=lines,
          requirements~,
        ),
      )
      main_specs.push(doc)
    }
  }

  let slugs : Array[String] = []
  for pair in change_inputs {
    slugs.push(pair.0)
  }
  slugs.sort_by((a, b) => a.lexical_compare(b))

  let items : Array[@intent.IntentItem] = []
  for slug in slugs {
    let entries = match change_inputs.get(slug) {
      Some(list) => list
      None => continue
    }
    entries.sort_by((a, b) => {
      if a.0 != b.0 {
        a.0.compare(b.0)
      } else {
        a.1.lexical_compare(b.1)
      }
    })
    let inputs = entries.map(e => e.2)
    let packet = @intent.ReadingPacket(inputs)
    let (has_design, has_spec) = match change_flags.get(slug) {
      Some(flags) => flags
      None => (false, false)
    }
    let (stage, status) = infer_change_stage_and_status(
      has_design,
      has_spec,
      packet.task_progress(),
    )
    let title = match change_titles.get(slug) {
      Some(t) => t
      None => sanitize_title_text(humanize_slug(slug), slug)
    }
    let origin_str = "openspec/changes/\{slug}"
    let origin_path = @intent.DocumentPath(origin_str) catch {
      _ =>
        @intent.DocumentPath("openspec/changes") catch {
          _ => abort("openspec/changes is a valid DocumentPath")
        }
    }
    let id = @intent.IntentId::for_origin(
      workspace_urn~,
      adapter~,
      label=slug,
      origin_key=origin_str,
    )
    items.push(
      @intent.IntentItem(
        id~,
        slug~,
        title~,
        adapter~,
        stage~,
        status~,
        origin_path~,
        packet~,
      ),
    )
  }

  main_specs.sort_by((a, b) => {
    a.path().as_str().lexical_compare(b.path().as_str())
  })
  @intent.IntentProjection(items~, specs=main_specs, diagnostics~)
}

///|
/// Temporary Task 5.2 comparison helper (removed in Task 6.2): compares the
/// legacy line parsers (`extract_requirements` / `extract_tasks`) against the
/// view-based projection on one OpenSpec document snapshot.
pub fn compare_openspec_doc_legacy_vs_view(
  path_str : String,
  content : String,
) -> (
  Array[@intent.RequirementDelta],
  Array[@intent.RequirementDelta],
  Array[@intent.TaskItem],
  Array[@intent.TaskItem],
  Bool,
  Bool,
) {
  let lines = split_markdown_lines(content)
  let adapter = OpenSpecIntentAdapter()
  let profile = @openspec.OpenSpecProfile()
  let dialects = profile.dialects()
  let (doc_text, doc_view) = adapter.resolve_doc_view(
    "urn:mc:ws:compare-00000000", path_str, content,
  )
  if path_str.has_suffix("/tasks.md") {
    let old_tasks = extract_tasks(lines)
    let new_tasks = project_tasks_from_view(doc_view, doc_text)
    ([], [], old_tasks, new_tasks, false, false)
  } else {
    let old_reqs = extract_requirements(lines)
    let (new_reqs, has_content) = project_requirements_from_view(
      doc_view,
      doc_text,
      dialects[:],
    )
    let is_delta = live_openspec_change_role(path_str) is Some((_, SpecDelta))
    let old_empty = is_delta && old_reqs.is_empty()
    let new_empty = is_delta && !has_content
    (old_reqs, new_reqs, [], [], old_empty, new_empty)
  }
}

///|
pub extend OpenSpecIntentAdapter with @intent.IntentAdapter::{
  adapter_id,
  project,
}

///|
fn walk_openspec_dir(
  dir_path : FolderPath,
  rel_prefix : String,
  real_root : FolderPath,
  depth : Int32,
  skip_archive : Bool,
  collected : Array[(@intent.DocumentPath, String)],
  diagnostics : Array[@intent.IntentDiagnostic],
) -> Inquiry[Unit] {
  if depth > max_openspec_depth || collected.length() >= max_openspec_files {
    return Done(())
  }
  RealPath(dir_path, dir_real => {
    match dir_real {
      Resolved(real_dir) =>
        if !real_root.contains(real_dir) {
          let maybe_doc = Some(@intent.DocumentPath(rel_prefix)) catch {
            _ => None
          }
          diagnostics.push(
            @intent.IntentDiagnostic(
              kind=ParseProblem("symlink_escape"),
              path=maybe_doc,
              message="Skipped directory whose real path escapes the workspace root",
            ),
          )
          Done(())
        } else {
          Names(dir_path, listing => {
            match listing {
              Entries(raw_entries) => {
                let entries : Array[String] = []
                for e in raw_entries {
                  if !e.has_prefix(".") && !(skip_archive && e == "archive") {
                    entries.push(e)
                  }
                }
                entries.sort()
                walk_openspec_entries(
                  dir_path, rel_prefix, real_root, depth, entries, 0, collected,
                  diagnostics,
                )
              }
              Missing | Failed(_) => Done(())
            }
          })
        }
      Missing => Done(())
      TimedOut => {
        let maybe_doc = Some(@intent.DocumentPath(rel_prefix)) catch {
          _ => None
        }
        diagnostics.push(
          @intent.IntentDiagnostic(
            kind=ParseProblem("timeout"),
            path=maybe_doc,
            message="Timed out resolving canonical directory path",
          ),
        )
        Done(())
      }
      Failed(reason) => {
        let maybe_doc = Some(@intent.DocumentPath(rel_prefix)) catch {
          _ => None
        }
        diagnostics.push(
          @intent.IntentDiagnostic(
            kind=ParseProblem(reason),
            path=maybe_doc,
            message="Failed to inspect directory: \{reason}",
          ),
        )
        Done(())
      }
    }
  })
}

///|
fn walk_openspec_entries(
  dir_path : FolderPath,
  rel_prefix : String,
  real_root : FolderPath,
  depth : Int32,
  entries : Array[String],
  idx : Int32,
  collected : Array[(@intent.DocumentPath, String)],
  diagnostics : Array[@intent.IntentDiagnostic],
) -> Inquiry[Unit] {
  if idx >= entries.length() || collected.length() >= max_openspec_files {
    return Done(())
  }
  let name = entries[idx]
  let child_path = dir_path.join([name])
  let child_rel = "\{rel_prefix}/\{name}"
  let next = () => {
    walk_openspec_entries(
      dir_path,
      rel_prefix,
      real_root,
      depth,
      entries,
      idx + 1,
      collected,
      diagnostics,
    )
  }
  Look(child_path, looked => {
    match looked {
      Folder =>
        walk_openspec_dir(
          child_path,
          child_rel,
          real_root,
          depth + 1,
          false,
          collected,
          diagnostics,
        ).then(_ => next())
      File =>
        if !name.has_suffix(".md") {
          next()
        } else {
          let maybe_doc = Some(@intent.DocumentPath(child_rel)) catch {
            _ => None
          }
          match maybe_doc {
            None => next()
            Some(doc_path) =>
              RealPath(child_path, file_real => {
                match file_real {
                  Resolved(real_file) =>
                    if !real_root.contains(real_file) {
                      diagnostics.push(
                        @intent.IntentDiagnostic(
                          kind=ParseProblem("symlink_escape"),
                          path=Some(doc_path),
                          message="Skipped file whose real path escapes the workspace root",
                        ),
                      )
                      next()
                    } else {
                      ReadFile(child_path, text => {
                        match text {
                          Found(content) => collected.push((doc_path, content))
                          TooLarge =>
                            diagnostics.push(
                              @intent.IntentDiagnostic(
                                kind=ParseProblem("too_large"),
                                path=Some(doc_path),
                                message="Skipped file exceeding 1 MiB read cap",
                              ),
                            )
                          TimedOut =>
                            diagnostics.push(
                              @intent.IntentDiagnostic(
                                kind=ParseProblem("timeout"),
                                path=Some(doc_path),
                                message="Timed out reading file",
                              ),
                            )
                          Failed(reason) =>
                            diagnostics.push(
                              @intent.IntentDiagnostic(
                                kind=ParseProblem(reason),
                                path=Some(doc_path),
                                message="Failed reading file: \{reason}",
                              ),
                            )
                          Missing => ()
                        }
                        next()
                      })
                    }
                  Missing => next()
                  TimedOut | Failed(_) => {
                    diagnostics.push(
                      @intent.IntentDiagnostic(
                        kind=ParseProblem("real_path_failed"),
                        path=Some(doc_path),
                        message="Failed resolving real path of file",
                      ),
                    )
                    next()
                  }
                }
              })
          }
        }
      Missing | TimedOut | Failed(_) => next()
    }
  })
}

///|
fn role_to_wire(role : @intent.ArtifactRole) -> @app.WireArtifactRole {
  match role {
    Proposal => Proposal
    Design => Design
    SpecDelta => SpecDelta
    Tasks => Tasks
    MainSpec => MainSpec
    Custom(id) => Custom(id.as_str())
  }
}

///|
fn delta_kind_to_wire(
  kind : @intent.RequirementDeltaKind,
) -> @app.WireRequirementDeltaKind {
  match kind {
    Added => Added
    Modified => Modified
    Removed => Removed
    Renamed => Renamed
  }
}

///|
fn document_to_wire(doc : @intent.PacketDocument) -> @app.WirePacketDocument {
  let reqs : Array[@app.WireRequirementDelta] = []
  for r in doc.requirements() {
    let scens : Array[@app.WireScenario] = []
    for s in r.scenarios() {
      scens.push({
        title: s.title().as_str(),
        when_text: s.when_text(),
        then_text: s.then_text(),
      })
    }
    reqs.push({
      kind: delta_kind_to_wire(r.kind()),
      title: r.title().as_str(),
      text: r.text(),
      scenarios: ReadOnlyArray::from_array(scens),
    })
  }
  let tasks : Array[@app.WireTaskItem] = []
  for t in doc.tasks() {
    tasks.push({
      code: t.code(),
      label: t.label().as_str(),
      completed: t.completed(),
    })
  }
  {
    step: doc.step(),
    role: role_to_wire(doc.role()),
    title: doc.title().as_str(),
    path: doc.path().as_str(),
    summary: doc.summary(),
    source_lines: doc.source_lines(),
    requirements: ReadOnlyArray::from_array(reqs),
    tasks: ReadOnlyArray::from_array(tasks),
  }
}

///|
fn status_to_wire(status : @intent.IntentStatus) -> @app.WireIntentStatus {
  match status {
    Active => Active
    ReadyToVerify => ReadyToVerify
    Archived => Archived
    Blocked(reason) => Blocked(reason)
  }
}

///|
fn diagnostic_to_wire(
  diag : @intent.IntentDiagnostic,
) -> @app.WireIntentDiagnostic {
  let kind = match diag.kind() {
    MissingArtifact(role) => "missing_artifact:\{role.label()}"
    ParseProblem(code) => "parse_problem:\{code}"
    EmptySpec => "empty_spec"
    DuplicateId(id) => "duplicate_id:\{id.as_str()}"
  }
  { kind, path: diag.path().map(p => p.as_str()), message: diag.message(), }
}

///|
/// Projects a pure domain `@intent.IntentProjection` into the wire DTO reply
/// `@app.WorkspaceIntent`.
pub fn intent_projection_to_wire(
  workspace : @app.WorkspaceId,
  projection : @intent.IntentProjection,
) -> @app.WorkspaceIntent {
  let items : Array[@app.WireIntentItem] = []
  for item in projection.items() {
    let adapter = @app.AdapterId(item.adapter().as_str()) catch {
      _ => @app.AdapterId::openspec()
    }
    let docs : Array[@app.WirePacketDocument] = []
    for d in item.packet().documents() {
      docs.push(document_to_wire(d))
    }
    let prog = item.task_progress()
    items.push({
      id: item.id().as_str(),
      slug: item.slug(),
      title: item.title().as_str(),
      adapter,
      stage: item.stage().as_str(),
      status: status_to_wire(item.status()),
      origin_path: item.origin_path().as_str(),
      task_progress: { completed: prog.completed(), total: prog.total(), },
      packet: { documents: ReadOnlyArray::from_array(docs), },
    })
  }
  let specs : Array[@app.WirePacketDocument] = []
  for spec in projection.specs() {
    specs.push(document_to_wire(spec))
  }
  let diagnostics : Array[@app.WireIntentDiagnostic] = []
  for d in projection.diagnostics() {
    diagnostics.push(diagnostic_to_wire(d))
  }
  {
    workspace,
    items: ReadOnlyArray::from_array(items),
    specs: ReadOnlyArray::from_array(specs),
    diagnostics: ReadOnlyArray::from_array(diagnostics),
  }
}

///|
/// Pure `Inquiry` inspecting a workspace root's `openspec/` directory under
/// strict symlink confinement and running registered `@intent.IntentAdapter`s.
pub fn inspect_workspace_intent(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  adapters~ : Array[&@intent.IntentAdapter] = default_intent_adapters(),
) -> Inquiry[@app.WorkspaceIntent] {
  RealPath(workspace_root, root_real => {
    match root_real {
      Missing =>
        Done({ workspace: workspace_id, items: [], specs: [], diagnostics: [], })
      TimedOut =>
        Done({
          workspace: workspace_id,
          items: [],
          specs: [],
          diagnostics: [
            {
              kind: "parse_problem:timeout",
              path: None,
              message: "Timed out resolving workspace root",
            },
          ],
        })
      Failed(reason) =>
        Done({
          workspace: workspace_id,
          items: [],
          specs: [],
          diagnostics: [
            {
              kind: "parse_problem:root_unavailable",
              path: None,
              message: "Failed resolving workspace root: \{reason}",
            },
          ],
        })
      Resolved(real_root) => {
        let openspec_dir = workspace_root.join(["openspec"])
        Look(openspec_dir, looked => {
          match looked {
            Folder => {
              let collected : Array[(@intent.DocumentPath, String)] = []
              let extra_diags : Array[@intent.IntentDiagnostic] = []
              let changes_dir = openspec_dir.join(["changes"])
              let specs_dir = openspec_dir.join(["specs"])
              walk_openspec_dir(
                changes_dir, "openspec/changes", real_root, 0, true, collected, extra_diags,
              ).then(_ => {
                walk_openspec_dir(
                  specs_dir, "openspec/specs", real_root, 0, false, collected, extra_diags,
                ).map(_ => {
                  let base = @intent.run_adapters(
                    adapters,
                    workspace_urn=workspace_id.to_string(),
                    ReadOnlyArray::from_array(collected),
                  )
                  let combined = if extra_diags.is_empty() {
                    base
                  } else {
                    @intent.compose_projections([
                      base,
                      @intent.IntentProjection(diagnostics=extra_diags),
                    ])
                  }
                  intent_projection_to_wire(workspace_id, combined)
                })
              })
            }
            File | Missing | TimedOut | Failed(_) =>
              Done({
                workspace: workspace_id,
                items: [],
                specs: [],
                diagnostics: [],
              })
          }
        })
      }
    }
  })
}
