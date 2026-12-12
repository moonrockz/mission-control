// Pure Superpowers intent projection (`SuperpowersIntentAdapter`) and sync
// adapter (`SuperpowersSyncAdapter`) implementing `@intent.IntentAdapter` and
// `@intent.IntentSyncAdapter` (SUPR-1). Zero-I/O, four-target.

///|
/// Configurable workspace-relative directories for Superpowers design specs
/// and implementation plans, matching upstream `obra/superpowers` path
/// overrides. Defaults to `docs/superpowers/specs` and
/// `docs/superpowers/plans`.
#derive(Eq, Debug)
pub struct SuperpowersAdapterOptions {
  priv specs_dir : @intent.DocumentPath
  priv plans_dir : @intent.DocumentPath
}

///|
pub extend SuperpowersAdapterOptions with Eq::{equal, not_equal}

///|
pub extend SuperpowersAdapterOptions with @debug.Debug::{to_repr}

///|
/// Default Superpowers directory options (`docs/superpowers/specs` and
/// `docs/superpowers/plans`).
pub fn SuperpowersAdapterOptions::default() -> SuperpowersAdapterOptions {
  let specs_dir = @intent.DocumentPath("docs/superpowers/specs") catch {
    _ => abort("docs/superpowers/specs is a valid DocumentPath")
  }
  let plans_dir = @intent.DocumentPath("docs/superpowers/plans") catch {
    _ => abort("docs/superpowers/plans is a valid DocumentPath")
  }
  { specs_dir, plans_dir, }
}

///|
/// Constructs a `SuperpowersAdapterOptions` with explicit directory overrides.
pub fn SuperpowersAdapterOptions::SuperpowersAdapterOptions(
  specs_dir~ : @intent.DocumentPath = SuperpowersAdapterOptions::default().specs_dir,
  plans_dir~ : @intent.DocumentPath = SuperpowersAdapterOptions::default().plans_dir,
) -> SuperpowersAdapterOptions {
  { specs_dir, plans_dir, }
}

///|
/// Configured workspace-relative directory for Superpowers design specs.
pub fn SuperpowersAdapterOptions::specs_dir(
  self : SuperpowersAdapterOptions,
) -> @intent.DocumentPath {
  self.specs_dir
}

///|
/// Configured workspace-relative directory for Superpowers implementation
/// plans.
pub fn SuperpowersAdapterOptions::plans_dir(
  self : SuperpowersAdapterOptions,
) -> @intent.DocumentPath {
  self.plans_dir
}

///|
/// Validated real Gregorian calendar date in `YYYY-MM-DD` form (rejecting
/// impossible dates such as `2026-02-30`).
#derive(Eq, Compare, Hash, Debug)
pub struct SuperpowersDate {
  priv text : String
  priv year : Int32
  priv month : Int32
  priv day : Int32
}

///|
pub extend SuperpowersDate with Eq::{equal, not_equal}

///|
pub extend SuperpowersDate with Compare::{compare}

///|
pub extend SuperpowersDate with Hash::{hash_combine}

///|
pub extend SuperpowersDate with @debug.Debug::{to_repr}

///|
fn parse_fixed_digits(s : String) -> Int32? {
  if s.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in s {
    if !(ch >= '0' && ch <= '9') {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
/// Parses a real calendar `YYYY-MM-DD` date, raising
/// `@intent.IntentSyncError::InvalidDate` for malformed or impossible dates.
pub fn SuperpowersDate::SuperpowersDate(
  raw : String,
) -> SuperpowersDate raise @intent.IntentSyncError {
  guard raw.length() == 10 &&
    raw.code_unit_at(4) == '-' &&
    raw.code_unit_at(7) == '-' else {
    raise @intent.IntentSyncError::InvalidDate(
      input=raw,
      reason="Date must match YYYY-MM-DD.",
    )
  }
  guard parse_fixed_digits(raw[:4].to_owned()) is Some(year) &&
    parse_fixed_digits(raw[5:7].to_owned()) is Some(month) &&
    parse_fixed_digits(raw[8:10].to_owned()) is Some(day) else {
    raise @intent.IntentSyncError::InvalidDate(
      input=raw,
      reason="Date year, month, and day must be ASCII digits.",
    )
  }
  guard year >= 1970 && year <= 9999 else {
    raise @intent.IntentSyncError::InvalidDate(
      input=raw,
      reason="Year must be between 1970 and 9999.",
    )
  }
  guard month >= 1 && month <= 12 else {
    raise @intent.IntentSyncError::InvalidDate(
      input=raw,
      reason="Month must be between 01 and 12.",
    )
  }
  let max_day = days_in_month(year.to_int64(), month.to_int64()).to_int()
  guard day >= 1 && day <= max_day else {
    raise @intent.IntentSyncError::InvalidDate(
      input=raw,
      reason="Day \{day} is out of range for \{year}-\{month} (max \{max_day}).",
    )
  }
  { text: raw, year, month, day, }
}

///|
pub fn SuperpowersDate::as_str(self : SuperpowersDate) -> String {
  self.text
}

///|
pub fn SuperpowersDate::year(self : SuperpowersDate) -> Int32 {
  self.year
}

///|
pub fn SuperpowersDate::month(self : SuperpowersDate) -> Int32 {
  self.month
}

///|
pub fn SuperpowersDate::day(self : SuperpowersDate) -> Int32 {
  self.day
}

///|
pub impl Show for SuperpowersDate with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Built-in canonical intent projection adapter for Superpowers workspaces.
pub struct SuperpowersIntentAdapter {
  priv options : SuperpowersAdapterOptions
}

///|
/// Constructs a `SuperpowersIntentAdapter` with optional directory overrides.
pub fn SuperpowersIntentAdapter::SuperpowersIntentAdapter(
  options~ : SuperpowersAdapterOptions = SuperpowersAdapterOptions::default(),
) -> SuperpowersIntentAdapter {
  { options, }
}

///|
/// Returns the configured directory options of this adapter.
pub fn SuperpowersIntentAdapter::options(
  self : SuperpowersIntentAdapter,
) -> SuperpowersAdapterOptions {
  self.options
}

///|
pub impl @intent.IntentAdapter for SuperpowersIntentAdapter with fn adapter_id(
  _self,
) {
  @intent.AdapterId::superpowers()
}

///|
/// Counts leading spaces (treating a leading tab as 4 spaces).
fn leading_indent(line : String) -> Int32 {
  let mut count = 0
  for ch in line {
    if ch == ' ' {
      count += 1
    } else if ch == '\t' {
      count += 4
    } else {
      break
    }
  }
  count
}

///|
/// Detects a CommonMark opening code fence (` ``` ` or `~~~`) with 0..3
/// leading spaces. Returns `(fence_char, fence_len)`.
fn detect_opening_fence(line : String) -> (Char, Int32)? {
  let indent = leading_indent(line)
  if indent > 3 {
    return None
  }
  let trimmed = line.trim_start(chars=" ").to_owned()
  if trimmed.length() < 3 {
    return None
  }
  let first = trimmed.code_unit_at(0).to_int().unsafe_to_char()
  if first != '`' && first != '~' {
    return None
  }
  let mut count = 0
  for ch in trimmed {
    if ch == first {
      count += 1
    } else {
      break
    }
  }
  if count < 3 {
    return None
  }
  // Backtick fence info string cannot contain backticks per CommonMark.
  if first == '`' {
    let rest = trimmed[count:].to_owned()
    if rest.contains("`") {
      return None
    }
  }
  Some((first, count))
}

///|
/// True when `line` closes an active fenced code block `(fence_char, min_len)`.
fn is_closing_fence(line : String, fence_char : Char, min_len : Int32) -> Bool {
  let indent = leading_indent(line)
  if indent > 3 {
    return false
  }
  let trimmed = line.trim_start(chars=" ").to_owned()
  let mut count = 0
  let mut idx = 0
  for ch in trimmed {
    if ch == fence_char {
      count += 1
      idx += 1
    } else {
      break
    }
  }
  if count < min_len {
    return false
  }
  trimmed[idx:].trim(chars=" \t").is_empty()
}

///|
fn is_ordered_list_marker(trimmed : String) -> Bool {
  let mut digits = 0
  for ch in trimmed {
    if ch >= '0' && ch <= '9' {
      digits += 1
    } else if digits > 0 && (ch == '.' || ch == ')') {
      let rest = trimmed[digits + 1:].to_owned()
      return rest.has_prefix(" ") || rest.has_prefix("\t")
    } else {
      return false
    }
  }
  false
}

///|
/// Extracts task items from a Superpowers implementation plan, counting ONLY
/// non-fenced task/step checkboxes (`- [ ]`, `- [x]`, `- [X]`) at top level
/// or inside list continuations, while ignoring fenced code blocks
/// (` ``` ` / `~~~`), indented code blocks (4+ spaces without active list
/// continuation), and Markdown blockquote blocks (`>`).
pub fn extract_superpowers_tasks(
  lines : Array[String],
) -> Array[@intent.TaskItem] {
  let out : Array[@intent.TaskItem] = []
  let mut active_fence : (Char, Int32)? = None
  let mut in_list = false
  let mut task_num = 0
  for line in lines {
    match active_fence {
      Some((fc, flen)) => {
        if is_closing_fence(line, fc, flen) {
          active_fence = None
        }
        continue
      }
      None => ()
    }
    if detect_opening_fence(line) is Some(fence) {
      active_fence = Some(fence)
      continue
    }
    let indent = leading_indent(line)
    let trimmed = line.trim(chars=" \t").to_owned()
    if trimmed.is_empty() {
      continue
    }
    if trimmed.has_prefix(">") {
      in_list = false
      continue
    }
    if indent >= 4 && !in_list {
      // Indented code block outside an active list continuation.
      continue
    }
    let checkbox_parsed : (Bool, String)? = if trimmed.strip_prefix("- [ ]")
      is Some(rest) {
      let r = rest.to_owned()
      if r.is_empty() || r.has_prefix(" ") || r.has_prefix("\t") {
        Some((false, r.trim(chars=" \t").to_owned()))
      } else {
        None
      }
    } else if trimmed.strip_prefix("- [x]") is Some(rest) {
      let r = rest.to_owned()
      if r.is_empty() || r.has_prefix(" ") || r.has_prefix("\t") {
        Some((true, r.trim(chars=" \t").to_owned()))
      } else {
        None
      }
    } else if trimmed.strip_prefix("- [X]") is Some(rest) {
      let r = rest.to_owned()
      if r.is_empty() || r.has_prefix(" ") || r.has_prefix("\t") {
        Some((true, r.trim(chars=" \t").to_owned()))
      } else {
        None
      }
    } else {
      None
    }
    match checkbox_parsed {
      Some((done, raw_label)) => {
        in_list = true
        if !raw_label.is_empty() {
          task_num += 1
          let label = sanitize_title_text(raw_label, "Task \{task_num}")
          out.push(
            @intent.TaskItem(code=task_num.to_string(), label~, completed=done),
          )
        }
      }
      None =>
        if trimmed.has_prefix("- ") ||
          trimmed.has_prefix("* ") ||
          trimmed.has_prefix("+ ") ||
          is_ordered_list_marker(trimmed) {
          in_list = true
        } else if indent == 0 {
          in_list = false
        }
    }
  }
  out
}

///|
/// Parses a Superpowers filename `<YYYY-MM-DD>-<slug>-design.md` or
/// `<YYYY-MM-DD>-<slug>.md` into `(pair_key, slug, is_spec)`.
fn parse_superpowers_filename(
  filename : String,
  expect_spec : Bool,
) -> (String, String)? {
  guard filename.has_suffix(".md") && !filename.contains("/") else {
    return None
  }
  let stem = if expect_spec {
    match filename.strip_suffix("-design.md") {
      Some(s) => s.to_owned()
      None => return None
    }
  } else {
    if filename.has_suffix("-design.md") {
      return None
    }
    match filename.strip_suffix(".md") {
      Some(s) => s.to_owned()
      None => return None
    }
  }
  guard stem.length() >= 12 && stem.code_unit_at(10) == '-' else { return None }
  let date_str = stem[:10].to_owned()
  let slug = stem[11:].to_owned()
  if slug.is_empty() {
    return None
  }
  let valid_date : SuperpowersDate? = Some(SuperpowersDate(date_str)) catch {
    _ => None
  }
  guard valid_date is Some(_) else { return None }
  Some((stem, slug))
}

///|
pub impl @intent.IntentAdapter for SuperpowersIntentAdapter with fn project(
  self,
  workspace_urn~,
  docs,
) {
  let adapter = @intent.AdapterId::superpowers()
  let specs_prefix = self.options.specs_dir().as_str() + "/"
  let plans_prefix = self.options.plans_dir().as_str() + "/"
  let spec_docs : Map[String, (String, @intent.DocumentPath, String)] = Map([])
  let plan_docs : Map[String, (String, @intent.DocumentPath, String)] = Map([])
  let pair_keys : Array[String] = []
  let seen_keys : Map[String, Bool] = Map([])

  for pair in docs {
    let (doc_path, content) = pair
    let path_str = doc_path.as_str()
    if path_str.strip_prefix(specs_prefix) is Some(rest_view) {
      let filename = rest_view.to_owned()
      if parse_superpowers_filename(filename, true) is Some((key, slug)) {
        spec_docs[key] = (slug, doc_path, content)
        if !seen_keys.contains(key) {
          seen_keys[key] = true
          pair_keys.push(key)
        }
      }
    } else if path_str.strip_prefix(plans_prefix) is Some(rest_view) {
      let filename = rest_view.to_owned()
      if parse_superpowers_filename(filename, false) is Some((key, slug)) {
        plan_docs[key] = (slug, doc_path, content)
        if !seen_keys.contains(key) {
          seen_keys[key] = true
          pair_keys.push(key)
        }
      }
    }
  }

  if pair_keys.is_empty() {
    return @intent.IntentProjection::empty()
  }
  pair_keys.sort_by((a, b) => a.lexical_compare(b))

  let items : Array[@intent.IntentItem] = []
  for key in pair_keys {
    let inputs : Array[@intent.DocumentInput] = []
    let mut slug = ""
    let mut origin_path : @intent.DocumentPath? = None
    let mut item_title : @intent.IntentTitle? = None
    let mut has_spec = false

    if spec_docs.get(key) is Some((s, path, content)) {
      slug = s
      origin_path = Some(path)
      has_spec = true
      let lines = split_markdown_lines(content)
      let fallback = humanize_slug(slug)
      let raw_title = extract_heading_title(lines, fallback)
      item_title = Some(raw_title)
      inputs.push(
        @intent.DocumentInput(
          role=Design,
          title=raw_title,
          path~,
          summary=extract_summary(lines),
          source_lines=lines,
        ),
      )
    }

    if plan_docs.get(key) is Some((s, path, content)) {
      if slug.is_empty() {
        slug = s
      }
      if origin_path is None {
        origin_path = Some(path)
      }
      let lines = split_markdown_lines(content)
      let fallback = "Plan: " + humanize_slug(slug)
      let title = extract_heading_title(lines, fallback)
      if item_title is None {
        item_title = Some(title)
      }
      let tasks = extract_superpowers_tasks(lines)
      let prog = @intent.TaskProgress::from_tasks(tasks)
      let summary = if prog.total() > 0 {
        "\{prog.completed()}/\{prog.total()} tasks completed"
      } else {
        extract_summary(lines)
      }
      inputs.push(
        @intent.DocumentInput(
          role=Tasks,
          title~,
          path~,
          summary~,
          source_lines=lines,
          tasks~,
        ),
      )
    }

    guard origin_path is Some(orig) else { continue }
    let packet = @intent.ReadingPacket(inputs)
    let (stage, status) = infer_change_stage_and_status(
      has_spec,
      false,
      packet.task_progress(),
    )
    let title = match item_title {
      Some(t) => t
      None => sanitize_title_text(humanize_slug(slug), slug)
    }
    let id = @intent.IntentId::for_origin(
      workspace_urn~,
      adapter~,
      label=slug,
      origin_key=orig.as_str(),
    )
    items.push(
      @intent.IntentItem(
        id~,
        slug~,
        title~,
        adapter~,
        stage~,
        status~,
        origin_path=orig,
        packet~,
      ),
    )
  }

  items.sort_by((a, b) => a.id().compare(b.id()))
  @intent.IntentProjection(items~)
}

///|
pub extend SuperpowersIntentAdapter with @intent.IntentAdapter::{
  adapter_id,
  project,
}

///|
/// Superpowers synchronization adapter implementing `@intent.IntentSyncAdapter`
/// with `AdapterId::superpowers()` and configurable spec/plan directories.
pub struct SuperpowersSyncAdapter {
  priv options : SuperpowersAdapterOptions
  priv platform : Platform
}

///|
/// Constructs a `SuperpowersSyncAdapter`.
pub fn SuperpowersSyncAdapter::SuperpowersSyncAdapter(
  options~ : SuperpowersAdapterOptions = SuperpowersAdapterOptions::default(),
  platform~ : Platform = Windows,
) -> SuperpowersSyncAdapter {
  { options, platform, }
}

///|
/// Returns the configured directory options of this sync adapter.
pub fn SuperpowersSyncAdapter::options(
  self : SuperpowersSyncAdapter,
) -> SuperpowersAdapterOptions {
  self.options
}

///|
pub impl @intent.IntentSyncAdapter for SuperpowersSyncAdapter with fn adapter_id(
  _self,
) {
  @intent.AdapterId::superpowers()
}

///|
fn render_superpowers_design_spec(
  title : String,
  purpose : String,
  scope : String,
  uri : @intent.PortableIntentUri,
) -> String {
  let clean_purpose = if purpose.trim().is_empty() {
    "Deliver \{title} from the linked product intent."
  } else {
    purpose.trim().to_owned()
  }
  let clean_scope = normalize_scope_bullets(scope, title)
  [
    "# \{title}",
    "",
    "**Product Intent:** [\{title}](\{uri.as_str()})",
    "",
    "## Purpose",
    "",
    clean_purpose,
    "",
    "## Scope",
    "",
    clean_scope,
    "",
    "## Design",
    "",
    "Component-owned architecture and detailed design for \{title}.",
    "",
  ].join("\n")
}

///|
fn render_superpowers_plan(
  title : String,
  spec_path : @intent.DocumentPath,
  uri : @intent.PortableIntentUri,
) -> String {
  [
    "# \{title} Implementation Plan",
    "",
    "**Design Spec:** `\{spec_path.as_str()}`",
    "**Product Intent:** [\{title}](\{uri.as_str()})",
    "",
    "## Tasks",
    "",
    "- [ ] Refine component implementation details for \{title}.",
    "- [ ] Implement and verify \{title}.",
    "",
  ].join("\n")
}

///|
pub impl @intent.IntentSyncAdapter for SuperpowersSyncAdapter with fn plan_adopt(
  self,
  input,
) {
  if input.framework_files().is_empty() {
    raise @intent.IntentSyncError::MissingArtifact(
      path=input.origin_path().as_str(),
      reason="No Superpowers files were supplied for adoption.",
    )
  }
  let adapter = SuperpowersIntentAdapter(options=self.options)
  let proj = adapter.project(
    workspace_urn=input.target_workspace().as_str(),
    input.framework_files(),
  )
  let mut matched : @intent.IntentItem? = None
  for item in proj.items() {
    if item.origin_path() == input.origin_path() {
      matched = Some(item)
      break
    }
    for doc in item.packet().documents() {
      if doc.path() == input.origin_path() {
        matched = Some(item)
        break
      }
    }
  }
  if matched is None && proj.items().length() == 1 {
    matched = Some(proj.items()[0])
  }
  guard matched is Some(item) else {
    raise @intent.IntentSyncError::MissingArtifact(
      path=input.origin_path().as_str(),
      reason="Could not project a Superpowers spec or plan at '\{input.origin_path().as_str()}'.",
    )
  }
  let mut spec_text = ""
  for pair in input.framework_files() {
    if pair.0.as_str().has_suffix("-design.md") {
      spec_text = pair.1
      break
    }
  }
  let purpose = {
    let p = extract_md_section_body(spec_text, "Purpose")
    if !p.is_empty() {
      p
    } else {
      let g = extract_md_section_body(spec_text, "Goal")
      if !g.is_empty() {
        g
      } else {
        match item.packet().document_by_role(Design) {
          Some(doc) => doc.summary()
          None => ""
        }
      }
    }
  }
  let scope = extract_md_section_body(spec_text, "Scope")
  let intent_id = match input.intent_id() {
    Some(id) => id
    None => @intent.IntentKey::from_label(item.slug())
  }
  let product_path = make_doc_path_or_raise(
    "\{input.bundle_path().as_str()}/\{intent_id.as_str()}.md",
    self.platform,
  )
  let base_product = render_product_intent_markdown(
    input.product_urn(),
    intent_id,
    item.title(),
    purpose,
    scope,
  )
  let product_fp = @intent.SemanticFingerprint::of_product_document(
    base_product,
  )
  let framework_fp = @intent.SemanticFingerprint::of_framework_files(
    input.framework_files()[:],
  )
  let link = @intent.SyncLink(
    product_urn=input.product_urn(),
    intent_id~,
    product_path~,
    framework=@intent.AdapterId::superpowers(),
    target_workspace=input.target_workspace(),
    origin_path=item.origin_path(),
    product_fingerprint=product_fp,
    framework_fingerprint=framework_fp,
  )
  let final_product = @intent.upsert_intent_sync_frontmatter(base_product, link)
  let expected_tokens : Array[@intent.ExpectedFileToken] = [
    @intent.ExpectedFileToken(
      workspace_role=ProductWorkspace,
      path=product_path,
      expected_digest=None,
    ),
  ]
  for pair in input.framework_digests() {
    expected_tokens.push(
      @intent.ExpectedFileToken(
        workspace_role=FrameworkWorkspace,
        path=pair.0,
        expected_digest=Some(pair.1),
      ),
    )
  }
  @intent.AdoptPlan(
    link~,
    writes=[
      @intent.PlannedFileWrite(
        workspace_role=ProductWorkspace,
        path=product_path,
        kind=CreateFile,
        content=final_product,
      ),
    ],
    expected_tokens~,
  )
}

///|
pub impl @intent.IntentSyncAdapter for SuperpowersSyncAdapter with fn plan_materialize(
  self,
  input,
) {
  let doc = input.product_doc()
  guard doc.status() is Ready else {
    raise @intent.IntentSyncError::NotReady(
      reason="Product intent '\{doc.path().as_str()}' must have status 'Ready' before materializing (found '\{doc.status().as_str()}').",
    )
  }
  if doc.existing_link() is Some(existing) &&
    existing.framework() == @intent.AdapterId::superpowers() {
    raise @intent.IntentSyncError::AlreadyLinked(
      existing=existing.origin_path().as_str(),
    )
  }
  let slug = validate_sync_slug(input.slug(), self.platform)
  let raw_date = match input.date() {
    Some(d) => d.trim().to_owned()
    None =>
      raise @intent.IntentSyncError::InvalidDate(
        input="",
        reason="Superpowers materialization requires an explicit YYYY-MM-DD date.",
      )
  }
  let date = SuperpowersDate(raw_date)
  let spec_path = make_doc_path_or_raise(
    "\{self.options.specs_dir().as_str()}/\{date.as_str()}-\{slug}-design.md",
    self.platform,
  )
  let plan_path = make_doc_path_or_raise(
    "\{self.options.plans_dir().as_str()}/\{date.as_str()}-\{slug}.md",
    self.platform,
  )
  let uri = @intent.PortableIntentUri::build(
    product_urn=doc.product_urn(),
    intent_id=doc.intent_id(),
    path=doc.path(),
  )
  let spec_md = render_superpowers_design_spec(
    doc.title().as_str(),
    doc.purpose(),
    doc.scope(),
    uri,
  )
  let plan_md = render_superpowers_plan(doc.title().as_str(), spec_path, uri)
  let generated : Array[(@intent.DocumentPath, String)] = [
    (spec_path, spec_md),
    (plan_path, plan_md),
  ]
  let framework_fp = @intent.SemanticFingerprint::of_framework_files(
    generated[:],
  )
  let link = @intent.SyncLink(
    product_urn=doc.product_urn(),
    intent_id=doc.intent_id(),
    product_path=doc.path(),
    framework=@intent.AdapterId::superpowers(),
    target_workspace=input.target_workspace(),
    origin_path=spec_path,
    product_fingerprint=doc.semantic_fingerprint(),
    framework_fingerprint=framework_fp,
  )
  let updated_product = @intent.upsert_intent_sync_frontmatter(
    doc.raw_text(),
    link,
  )
  @intent.MaterializePlan(
    link~,
    writes=[
      @intent.PlannedFileWrite(
        workspace_role=FrameworkWorkspace,
        path=spec_path,
        kind=CreateFile,
        content=spec_md,
      ),
      @intent.PlannedFileWrite(
        workspace_role=FrameworkWorkspace,
        path=plan_path,
        kind=CreateFile,
        content=plan_md,
      ),
      @intent.PlannedFileWrite(
        workspace_role=ProductWorkspace,
        path=doc.path(),
        kind=UpdateFile,
        content=updated_product,
      ),
    ],
    expected_tokens=[
      @intent.ExpectedFileToken(
        workspace_role=FrameworkWorkspace,
        path=spec_path,
        expected_digest=None,
      ),
      @intent.ExpectedFileToken(
        workspace_role=FrameworkWorkspace,
        path=plan_path,
        expected_digest=None,
      ),
      @intent.ExpectedFileToken(
        workspace_role=ProductWorkspace,
        path=doc.path(),
        expected_digest=Some(doc.exact_digest()),
      ),
    ],
  )
}

///|
pub impl @intent.IntentSyncAdapter for SuperpowersSyncAdapter with fn plan_reconcile(
  _self,
  input,
) {
  let link = input.link()
  let current_product_fp = input
    .product_doc()
    .map(d => d.semantic_fingerprint())
  let current_framework_fp : @intent.SemanticFingerprint? = if input
    .framework_files()
    .is_empty() {
    None
  } else {
    Some(
      @intent.SemanticFingerprint::of_framework_files(
        input.framework_files()[:],
      ),
    )
  }
  let drift = @intent.classify_drift(
    recorded_product=link.product_fingerprint(),
    recorded_framework=link.framework_fingerprint(),
    current_product=current_product_fp,
    current_framework=current_framework_fp,
  )
  let expected_tokens : Array[@intent.ExpectedFileToken] = []
  match input.product_doc() {
    Some(doc) =>
      expected_tokens.push(
        @intent.ExpectedFileToken(
          workspace_role=ProductWorkspace,
          path=doc.path(),
          expected_digest=Some(doc.exact_digest()),
        ),
      )
    None =>
      expected_tokens.push(
        @intent.ExpectedFileToken(
          workspace_role=ProductWorkspace,
          path=link.product_path(),
          expected_digest=None,
        ),
      )
  }
  for pair in input.framework_digests() {
    expected_tokens.push(
      @intent.ExpectedFileToken(
        workspace_role=FrameworkWorkspace,
        path=pair.0,
        expected_digest=Some(pair.1),
      ),
    )
  }
  let mut spec_entry : (@intent.DocumentPath, String)? = None
  for pair in input.framework_files() {
    if pair.0.as_str().has_suffix("-design.md") {
      spec_entry = Some(pair)
      break
    }
  }
  match drift {
    InSync =>
      @intent.ReconcileDraft(
        link~,
        drift~,
        current_product_fingerprint=current_product_fp,
        current_framework_fingerprint=current_framework_fp,
        expected_tokens~,
        approval_required=false,
      )
    MissingProduct | MissingFramework | PeerWorkspaceUnavailable(..) =>
      @intent.ReconcileDraft(
        link~,
        drift~,
        current_product_fingerprint=current_product_fp,
        current_framework_fingerprint=current_framework_fp,
        expected_tokens~,
        approval_required=true,
      )
    ProductChanged => {
      guard input.product_doc() is Some(doc) else {
        return @intent.ReconcileDraft(
          link~,
          drift=MissingProduct,
          current_product_fingerprint=None,
          current_framework_fingerprint=current_framework_fp,
          expected_tokens~,
          approval_required=true,
        )
      }
      let writes : Array[@intent.PlannedFileWrite] = []
      let mut next_fw_fp = match current_framework_fp {
        Some(fp) => fp
        None => link.framework_fingerprint()
      }
      if spec_entry is Some((sp_path, sp_text)) {
        let with_purpose = if !doc.purpose().trim().is_empty() {
          replace_md_section_body(sp_text, "Purpose", doc.purpose())
        } else {
          sp_text
        }
        let updated_spec = if !doc.scope().trim().is_empty() {
          replace_md_section_body(with_purpose, "Scope", doc.scope())
        } else {
          with_purpose
        }
        let updated_files = replace_file_in_snapshot(
          input.framework_files(),
          sp_path,
          updated_spec,
        )
        next_fw_fp = @intent.SemanticFingerprint::of_framework_files(
          updated_files[:],
        )
        writes.push(
          @intent.PlannedFileWrite(
            workspace_role=FrameworkWorkspace,
            path=sp_path,
            kind=UpdateFile,
            content=updated_spec,
          ),
        )
      }
      let next_link = link.with_fingerprints(
        product_fingerprint=doc.semantic_fingerprint(),
        framework_fingerprint=next_fw_fp,
      )
      let updated_product = @intent.upsert_intent_sync_frontmatter(
        doc.raw_text(),
        next_link,
      )
      writes.push(
        @intent.PlannedFileWrite(
          workspace_role=ProductWorkspace,
          path=doc.path(),
          kind=UpdateFile,
          content=updated_product,
        ),
      )
      @intent.ReconcileDraft(
        link=next_link,
        drift~,
        current_product_fingerprint=current_product_fp,
        current_framework_fingerprint=current_framework_fp,
        writes~,
        expected_tokens~,
        approval_required=true,
      )
    }
    FrameworkChanged => {
      guard input.product_doc() is Some(doc) else {
        return @intent.ReconcileDraft(
          link~,
          drift=MissingProduct,
          current_product_fingerprint=None,
          current_framework_fingerprint=current_framework_fp,
          expected_tokens~,
          approval_required=true,
        )
      }
      let next_fw_fp = match current_framework_fp {
        Some(fp) => fp
        None => link.framework_fingerprint()
      }
      let next_link = link.with_fingerprints(
        product_fingerprint=doc.semantic_fingerprint(),
        framework_fingerprint=next_fw_fp,
      )
      let updated_product = @intent.upsert_intent_sync_frontmatter(
        doc.raw_text(),
        next_link,
      )
      @intent.ReconcileDraft(
        link=next_link,
        drift~,
        current_product_fingerprint=current_product_fp,
        current_framework_fingerprint=current_framework_fp,
        writes=[
          @intent.PlannedFileWrite(
            workspace_role=ProductWorkspace,
            path=doc.path(),
            kind=UpdateFile,
            content=updated_product,
          ),
        ],
        expected_tokens~,
        approval_required=true,
      )
    }
    BothChanged => {
      guard input.product_doc() is Some(doc) else {
        return @intent.ReconcileDraft(
          link~,
          drift=MissingProduct,
          current_product_fingerprint=None,
          current_framework_fingerprint=current_framework_fp,
          expected_tokens~,
          approval_required=true,
        )
      }
      let fw_purpose = match spec_entry {
        Some((_, text)) => extract_md_section_body(text, "Purpose")
        None => ""
      }
      let fw_scope = match spec_entry {
        Some((_, text)) => extract_md_section_body(text, "Scope")
        None => ""
      }
      let conflicts : Array[@intent.SyncConflict] = []
      if doc.purpose().trim().to_owned() != fw_purpose.trim().to_owned() {
        conflicts.push(
          @intent.SyncConflict(
            section=Purpose,
            summary="Both product intent Purpose and Superpowers design spec Purpose changed since the last sync.",
            product_excerpt=doc.purpose(),
            framework_excerpt=fw_purpose,
          ),
        )
      }
      if doc.scope().trim().to_owned() != fw_scope.trim().to_owned() {
        conflicts.push(
          @intent.SyncConflict(
            section=Scope,
            summary="Both product intent Scope and Superpowers design spec Scope changed since the last sync.",
            product_excerpt=doc.scope(),
            framework_excerpt=fw_scope,
          ),
        )
      }
      if conflicts.is_empty() {
        conflicts.push(
          @intent.SyncConflict(
            section=Requirements,
            summary="Both product intent and Superpowers delivery artifacts changed since the last sync.",
            product_excerpt=doc.scope(),
            framework_excerpt=fw_scope,
          ),
        )
      }
      let resolutions : Array[@intent.ConflictDecision] = []
      let mut all_resolved = true
      for c in conflicts {
        match find_decision(input.resolutions(), c.section()) {
          Some(res) =>
            resolutions.push(
              @intent.ConflictDecision(section=c.section(), resolution=res),
            )
          None => all_resolved = false
        }
      }
      let writes : Array[@intent.PlannedFileWrite] = []
      let mut next_link = link
      if all_resolved {
        let mut next_fw_fp = match current_framework_fp {
          Some(fp) => fp
          None => link.framework_fingerprint()
        }
        if spec_entry is Some((sp_path, sp_text)) {
          let mut updated_spec = sp_text
          let mut spec_modified = false
          for dec in resolutions {
            match (dec.section(), dec.resolution()) {
              (Purpose, KeepProductScope) =>
                if !doc.purpose().trim().is_empty() {
                  updated_spec = replace_md_section_body(
                    updated_spec,
                    "Purpose",
                    doc.purpose(),
                  )
                  spec_modified = true
                }
              (Scope, KeepProductScope) =>
                if !doc.scope().trim().is_empty() {
                  updated_spec = replace_md_section_body(
                    updated_spec,
                    "Scope",
                    doc.scope(),
                  )
                  spec_modified = true
                }
              (Purpose, ManualMergedDraft(merged)) => {
                updated_spec = replace_md_section_body(
                  updated_spec, "Purpose", merged,
                )
                spec_modified = true
              }
              (Scope, ManualMergedDraft(merged)) => {
                updated_spec = replace_md_section_body(
                  updated_spec, "Scope", merged,
                )
                spec_modified = true
              }
              (Requirements, KeepProductScope) =>
                if !doc.scope().trim().is_empty() {
                  updated_spec = replace_md_section_body(
                    updated_spec,
                    "Scope",
                    doc.scope(),
                  )
                  spec_modified = true
                }
              (Requirements, ManualMergedDraft(merged)) => {
                updated_spec = replace_md_section_body(
                  updated_spec, "Scope", merged,
                )
                spec_modified = true
              }
              (_, KeepFramework) => ()
            }
          }
          if spec_modified {
            let updated_files = replace_file_in_snapshot(
              input.framework_files(),
              sp_path,
              updated_spec,
            )
            next_fw_fp = @intent.SemanticFingerprint::of_framework_files(
              updated_files[:],
            )
            writes.push(
              @intent.PlannedFileWrite(
                workspace_role=FrameworkWorkspace,
                path=sp_path,
                kind=UpdateFile,
                content=updated_spec,
              ),
            )
          }
        }
        next_link = link.with_fingerprints(
          product_fingerprint=doc.semantic_fingerprint(),
          framework_fingerprint=next_fw_fp,
        )
        let updated_product = @intent.upsert_intent_sync_frontmatter(
          doc.raw_text(),
          next_link,
        )
        writes.push(
          @intent.PlannedFileWrite(
            workspace_role=ProductWorkspace,
            path=doc.path(),
            kind=UpdateFile,
            content=updated_product,
          ),
        )
      }
      @intent.ReconcileDraft(
        link=next_link,
        drift~,
        current_product_fingerprint=current_product_fp,
        current_framework_fingerprint=current_framework_fp,
        conflicts~,
        resolutions~,
        writes~,
        expected_tokens~,
        approval_required=true,
      )
    }
  }
}

///|
pub extend SuperpowersSyncAdapter with @intent.IntentSyncAdapter::{
  adapter_id,
  plan_adopt,
  plan_materialize,
  plan_reconcile,
}
