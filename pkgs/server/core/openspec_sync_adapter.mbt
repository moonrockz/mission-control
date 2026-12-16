// Pure OpenSpec implementation of `@intent.IntentSyncAdapter` (OSPC-1).
// Enforces platform-aware `AuthoringRelPath` slug and capability validation,
// generates native OpenSpec change files with portable `mc-intent:` URI
// back-links and zero custom YAML frontmatter, preserves component-owned
// requirements and tasks during reconciliation, and preserves YAML comments
// and unknown `x-*` keys when updating `x-intent-sync`. Zero-I/O, four-target.

///|
/// OpenSpec synchronization adapter implementing `@intent.IntentSyncAdapter`
/// with `AdapterId::openspec()`.
pub struct OpenSpecSyncAdapter {
  priv platform : Platform
}

///|
/// Constructs an `OpenSpecSyncAdapter`. Defaults to `Windows` platform path
/// rules so materialized slugs and capability paths remain portable across
/// Linux, macOS, and Windows checkouts.
pub fn OpenSpecSyncAdapter::OpenSpecSyncAdapter(
  platform~ : Platform = Windows,
) -> OpenSpecSyncAdapter {
  { platform, }
}

///|
pub impl @intent.IntentSyncAdapter for OpenSpecSyncAdapter with fn adapter_id(
  _self,
) {
  @intent.AdapterId::openspec()
}

///|
/// Validates a single path segment slug using platform-aware `AuthoringRelPath`
/// rules, rejecting path separators, traversal, `.git` control paths, Windows
/// reserved device names, and trailing dots or spaces.
pub fn validate_sync_slug(
  slug : String,
  platform : Platform,
) -> String raise @intent.IntentSyncError {
  if slug.is_empty() {
    raise @intent.IntentSyncError::InvalidPath(
      input=slug,
      reason="Slug must not be empty.",
    )
  }
  if slug.contains("/") || slug.contains("\\") {
    raise @intent.IntentSyncError::InvalidPath(
      input=slug,
      reason="Slug must be a single path segment without directory separators.",
    )
  }
  let rel = AuthoringRelPath(slug, platform) catch {
    err =>
      raise @intent.IntentSyncError::InvalidPath(
        input=slug,
        reason=err.message(),
      )
  }
  let clean = rel.as_str()
  ignore(
    @intent.DocumentPath(clean) catch {
      _ =>
        raise @intent.IntentSyncError::InvalidPath(
          input=slug,
          reason="Slug is not a valid document path segment.",
        )
    },
  )
  clean
}

///|
/// Validates a capability path (one or more safe `/`-separated segments) using
/// platform-aware `AuthoringRelPath` rules.
fn validate_openspec_capability(
  raw : String,
  platform : Platform,
) -> String raise @intent.IntentSyncError {
  let rel = AuthoringRelPath(raw, platform) catch {
    err =>
      raise @intent.IntentSyncError::InvalidPath(
        input=raw,
        reason=err.message(),
      )
  }
  let clean = rel.as_str()
  ignore(
    @intent.DocumentPath("specs/\{clean}/spec.md") catch {
      _ =>
        raise @intent.IntentSyncError::InvalidPath(
          input=raw,
          reason="Capability path is not a valid document path.",
        )
    },
  )
  clean
}

///|
fn make_doc_path_or_raise(
  raw : String,
  platform : Platform,
) -> @intent.DocumentPath raise @intent.IntentSyncError {
  let rel = AuthoringRelPath(raw, platform) catch {
    err =>
      raise @intent.IntentSyncError::InvalidPath(
        input=raw,
        reason=err.message(),
      )
  }
  @intent.DocumentPath(rel.as_str()) catch {
    _ =>
      raise @intent.IntentSyncError::InvalidPath(
        input=raw,
        reason="Path failed document confinement validation.",
      )
  }
}

///|
fn extract_md_section_body(text : String, heading_name : String) -> String {
  let lines = split_markdown_lines(text)
  let target = heading_name.to_lower()
  let collected : Array[String] = []
  let mut active = false
  for line in lines {
    let trimmed = line.trim(chars=" \t").to_owned()
    if trimmed.has_prefix("## ") {
      let h = trimmed[3:].trim(chars=" \t").to_owned().to_lower()
      if active {
        break
      }
      if h == target {
        active = true
      }
    } else if trimmed.has_prefix("# ") && active {
      break
    } else if active {
      collected.push(line)
    }
  }
  collected.join("\n").trim().to_owned()
}

///|
/// Replaces the body of one `## <heading>` section in a Markdown document
/// while preserving all other sections verbatim. If the section does not
/// exist, appends it before the end of the document.
fn replace_md_section_body(
  text : String,
  heading_name : String,
  new_body : String,
) -> String {
  let lines = split_markdown_lines(text)
  let target = heading_name.to_lower()
  let out : Array[String] = []
  let mut i = 0
  let mut replaced = false
  while i < lines.length() {
    let trimmed = lines[i].trim(chars=" \t").to_owned()
    if !replaced && trimmed.has_prefix("## ") {
      let h = trimmed[3:].trim(chars=" \t").to_owned().to_lower()
      if h == target {
        out.push(lines[i])
        out.push("")
        for b in split_markdown_lines(new_body.trim().to_owned()) {
          out.push(b)
        }
        out.push("")
        replaced = true
        i += 1
        while i < lines.length() {
          let next_trimmed = lines[i].trim(chars=" \t").to_owned()
          if next_trimmed.has_prefix("## ") || next_trimmed.has_prefix("# ") {
            break
          }
          i += 1
        }
        continue
      }
    }
    out.push(lines[i])
    i += 1
  }
  if !replaced {
    if !out.is_empty() && !out[out.length() - 1].trim().is_empty() {
      out.push("")
    }
    out.push("## \{heading_name}")
    out.push("")
    for b in split_markdown_lines(new_body.trim().to_owned()) {
      out.push(b)
    }
    out.push("")
  }
  let joined = out.join("\n").trim_end(chars="\n").to_owned()
  joined + "\n"
}

///|
fn escape_yaml_double_quoted(raw : String) -> String {
  let sb = StringBuilder()
  let hex = "0123456789abcdef"
  for ch in raw {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => {
        let cp = ch.to_int()
        if cp < 0x20 || cp == 0x7F {
          let hi = hex[(cp >> 4) & 0x0F].to_int().unsafe_to_char()
          let lo = hex[cp & 0x0F].to_int().unsafe_to_char()
          sb.write_string("\\u00\{hi}\{lo}")
        } else {
          sb.write_char(ch)
        }
      }
    }
  }
  sb.to_string()
}

///|
fn render_product_intent_markdown(
  product_urn : @intent.ProductUrn,
  intent_id : @intent.IntentKey,
  title : @intent.IntentTitle,
  purpose : String,
  scope : String,
) -> String {
  let clean_purpose = if purpose.trim().is_empty() {
    "Adopted from delivery framework artifact for \{title.as_str()}."
  } else {
    purpose.trim().to_owned()
  }
  let clean_scope = if scope.trim().is_empty() {
    "- Deliver \{title.as_str()} as defined in the linked component change."
  } else {
    scope.trim().to_owned()
  }
  [
    "---",
    "type: Product Intent",
    "id: \{intent_id.as_str()}",
    "product_urn: \"\{escape_yaml_double_quoted(product_urn.as_str())}\"",
    "title: \"\{escape_yaml_double_quoted(title.as_str())}\"",
    "status: Ready",
    "---",
    "",
    "# \{title.as_str()}",
    "",
    "## Purpose",
    "",
    clean_purpose,
    "",
    "## Scope",
    "",
    clean_scope,
    "",
  ].join("\n")
}

///|
fn normalize_scope_bullets(scope : String, fallback_title : String) -> String {
  let trimmed = scope.trim().to_owned()
  if trimmed.is_empty() {
    "- Deliver \{fallback_title} according to the linked product intent."
  } else {
    trimmed
  }
}

///|
fn render_openspec_proposal(
  title : String,
  purpose : String,
  scope : String,
  capability : String,
  target_workspace : String,
  uri : @intent.PortableIntentUri,
) -> String {
  let why_body = if purpose.trim().is_empty() {
    "Deliver \{title} in response to the linked product intent."
  } else {
    purpose.trim().to_owned()
  }
  let what_body = normalize_scope_bullets(scope, title)
  [
    "# Proposal",
    "",
    "## Why",
    "",
    why_body,
    "",
    "## What Changes",
    "",
    what_body,
    "",
    "## Capabilities",
    "",
    "### New Capabilities",
    "",
    "- `\{capability}`: \{title} materialized from product intent.",
    "",
    "### Modified Capabilities",
    "",
    "None.",
    "",
    "## Tracking",
    "",
    "- Product intent: [\{title}](\{uri.as_str()})",
    "",
    "## Impact",
    "",
    "- Target workspace: `\{target_workspace}`.",
    "",
  ].join("\n")
}

///|
fn render_openspec_design(
  title : String,
  uri : @intent.PortableIntentUri,
) -> String {
  [
    "# Design",
    "",
    "## Context",
    "",
    "Materialized from product intent [\{title}](\{uri.as_str()}). See [proposal.md](proposal.md) for purpose and scope.",
    "",
    "## Goals / Non-Goals",
    "",
    "**Goals:**",
    "",
    "- Deliver the product scope documented in [proposal.md](proposal.md).",
    "",
    "**Non-Goals:**",
    "",
    "- Silent two-way prose merges with the product knowledge bundle.",
    "",
    "## Decisions",
    "",
    "### D1. Component-owned delivery design",
    "",
    "Detailed technical design and task breakdown are owned by the component repository after Ready hand-off.",
    "",
    "## Risks / Trade-offs",
    "",
    "| Risk | Mitigation |",
    "| --- | --- |",
    "| Product intent evolves after hand-off | Run `mission-control intent reconcile` for digest-bound human-approved scope updates. |",
    "",
  ].join("\n")
}

///|
fn render_openspec_spec(
  capability : String,
  title : String,
  purpose : String,
) -> String {
  let clean_purpose = if purpose.trim().is_empty() {
    "deliver the agreed \{title} behavior"
  } else {
    let first_line = split_markdown_lines(purpose.trim().to_owned())[0]
      .trim()
      .to_owned()
    if first_line.is_empty() {
      "deliver the agreed \{title} behavior"
    } else {
      first_line
    }
  }
  [
    "# \{capability} Specification",
    "",
    "## ADDED Requirements",
    "",
    "### Requirement: \{title}",
    "The system SHALL satisfy the agreed product intent for \{title}: \{clean_purpose}",
    "",
    "#### Scenario: Primary \{title} behavior",
    "- **WHEN** the \{title} capability is invoked under normal operation",
    "- **THEN** the system fulfills the agreed product intent scope",
    "",
  ].join("\n")
}

///|
fn render_openspec_tasks(title : String) -> String {
  [
    "# Tasks",
    "",
    "## 1. Delivery",
    "",
    "- [ ] 1.1 Refine component requirements and technical design for \{title}.",
    "- [ ] 1.2 Implement and verify \{title}.",
    "",
  ].join("\n")
}

///|
pub impl @intent.IntentSyncAdapter for OpenSpecSyncAdapter with fn plan_adopt(
  self,
  input,
) {
  if input.framework_files().is_empty() {
    raise @intent.IntentSyncError::MissingArtifact(
      path=input.origin_path().as_str(),
      reason="No OpenSpec files were supplied for adoption.",
    )
  }
  let adapter = OpenSpecIntentAdapter()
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
  }
  if matched is None && proj.items().length() == 1 {
    matched = Some(proj.items()[0])
  }
  guard matched is Some(item) else {
    raise @intent.IntentSyncError::MissingArtifact(
      path=input.origin_path().as_str(),
      reason="Could not project an OpenSpec change at '\{input.origin_path().as_str()}'.",
    )
  }
  let mut proposal_text = ""
  for pair in input.framework_files() {
    if pair.0.as_str().has_suffix("/proposal.md") {
      proposal_text = pair.1
      break
    }
  }
  let purpose = {
    let why = extract_md_section_body(proposal_text, "Why")
    if !why.is_empty() {
      why
    } else {
      match item.packet().document_by_role(Proposal) {
        Some(doc) => doc.summary()
        None => ""
      }
    }
  }
  let scope = extract_md_section_body(proposal_text, "What Changes")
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
    framework=@intent.AdapterId::openspec(),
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
pub impl @intent.IntentSyncAdapter for OpenSpecSyncAdapter with fn plan_materialize(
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
    existing.framework() == @intent.AdapterId::openspec() {
    raise @intent.IntentSyncError::AlreadyLinked(
      existing=existing.origin_path().as_str(),
    )
  }
  let slug = validate_sync_slug(input.slug(), self.platform)
  let raw_cap = match input.capability() {
    Some(cap) if !cap.trim().is_empty() => cap.trim().to_owned()
    _ => doc.intent_id().as_str()
  }
  let capability = validate_openspec_capability(raw_cap, self.platform)
  let origin_path = make_doc_path_or_raise(
    "openspec/changes/\{slug}",
    self.platform,
  )
  let proposal_path = make_doc_path_or_raise(
    "openspec/changes/\{slug}/proposal.md",
    self.platform,
  )
  let design_path = make_doc_path_or_raise(
    "openspec/changes/\{slug}/design.md",
    self.platform,
  )
  let spec_path = make_doc_path_or_raise(
    "openspec/changes/\{slug}/specs/\{capability}/spec.md",
    self.platform,
  )
  let tasks_path = make_doc_path_or_raise(
    "openspec/changes/\{slug}/tasks.md",
    self.platform,
  )
  let uri = @intent.PortableIntentUri::build(
    product_urn=doc.product_urn(),
    intent_id=doc.intent_id(),
    path=doc.path(),
  )
  let proposal_md = render_openspec_proposal(
    doc.title().as_str(),
    doc.purpose(),
    doc.scope(),
    capability,
    input.target_workspace().as_str(),
    uri,
  )
  let design_md = render_openspec_design(doc.title().as_str(), uri)
  let spec_md = render_openspec_spec(
    capability,
    doc.title().as_str(),
    doc.purpose(),
  )
  let tasks_md = render_openspec_tasks(doc.title().as_str())
  let generated : Array[(@intent.DocumentPath, String)] = [
    (design_path, design_md),
    (proposal_path, proposal_md),
    (spec_path, spec_md),
    (tasks_path, tasks_md),
  ]
  let framework_fp = @intent.SemanticFingerprint::of_framework_files(
    generated[:],
  )
  let link = @intent.SyncLink(
    product_urn=doc.product_urn(),
    intent_id=doc.intent_id(),
    product_path=doc.path(),
    framework=@intent.AdapterId::openspec(),
    target_workspace=input.target_workspace(),
    origin_path~,
    product_fingerprint=doc.semantic_fingerprint(),
    framework_fingerprint=framework_fp,
  )
  let updated_product = @intent.upsert_intent_sync_frontmatter(
    doc.raw_text(),
    link,
  )
  let writes : Array[@intent.PlannedFileWrite] = [
    @intent.PlannedFileWrite(
      workspace_role=FrameworkWorkspace,
      path=proposal_path,
      kind=CreateFile,
      content=proposal_md,
    ),
    @intent.PlannedFileWrite(
      workspace_role=FrameworkWorkspace,
      path=design_path,
      kind=CreateFile,
      content=design_md,
    ),
    @intent.PlannedFileWrite(
      workspace_role=FrameworkWorkspace,
      path=spec_path,
      kind=CreateFile,
      content=spec_md,
    ),
    @intent.PlannedFileWrite(
      workspace_role=FrameworkWorkspace,
      path=tasks_path,
      kind=CreateFile,
      content=tasks_md,
    ),
    @intent.PlannedFileWrite(
      workspace_role=ProductWorkspace,
      path=doc.path(),
      kind=UpdateFile,
      content=updated_product,
    ),
  ]
  let expected_tokens : Array[@intent.ExpectedFileToken] = [
    @intent.ExpectedFileToken(
      workspace_role=FrameworkWorkspace,
      path=proposal_path,
      expected_digest=None,
    ),
    @intent.ExpectedFileToken(
      workspace_role=FrameworkWorkspace,
      path=design_path,
      expected_digest=None,
    ),
    @intent.ExpectedFileToken(
      workspace_role=FrameworkWorkspace,
      path=spec_path,
      expected_digest=None,
    ),
    @intent.ExpectedFileToken(
      workspace_role=FrameworkWorkspace,
      path=tasks_path,
      expected_digest=None,
    ),
    @intent.ExpectedFileToken(
      workspace_role=ProductWorkspace,
      path=doc.path(),
      expected_digest=Some(doc.exact_digest()),
    ),
  ]
  @intent.MaterializePlan(link~, writes~, expected_tokens~)
}

///|
fn find_decision(
  decisions : ReadOnlyArray[@intent.ConflictDecision],
  section : @intent.ConflictSection,
) -> @intent.ConflictResolution? {
  for d in decisions {
    if d.section() == section {
      return Some(d.resolution())
    }
  }
  None
}

///|
fn replace_file_in_snapshot(
  files : ReadOnlyArray[(@intent.DocumentPath, String)],
  target : @intent.DocumentPath,
  content : String,
) -> Array[(@intent.DocumentPath, String)] {
  let out : Array[(@intent.DocumentPath, String)] = []
  let mut replaced = false
  for pair in files {
    if pair.0 == target {
      out.push((target, content))
      replaced = true
    } else {
      out.push(pair)
    }
  }
  if !replaced {
    out.push((target, content))
  }
  out
}

///|
pub impl @intent.IntentSyncAdapter for OpenSpecSyncAdapter with fn plan_reconcile(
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
  let mut proposal_entry : (@intent.DocumentPath, String)? = None
  for pair in input.framework_files() {
    if pair.0.as_str().has_suffix("/proposal.md") {
      proposal_entry = Some(pair)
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
      if proposal_entry is Some((prop_path, prop_text)) {
        let with_why = if !doc.purpose().trim().is_empty() {
          replace_md_section_body(prop_text, "Why", doc.purpose())
        } else {
          prop_text
        }
        let updated_prop = if !doc.scope().trim().is_empty() {
          replace_md_section_body(with_why, "What Changes", doc.scope())
        } else {
          with_why
        }
        let updated_files = replace_file_in_snapshot(
          input.framework_files(),
          prop_path,
          updated_prop,
        )
        next_fw_fp = @intent.SemanticFingerprint::of_framework_files(
          updated_files[:],
        )
        writes.push(
          @intent.PlannedFileWrite(
            workspace_role=FrameworkWorkspace,
            path=prop_path,
            kind=UpdateFile,
            content=updated_prop,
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
      let fw_why = match proposal_entry {
        Some((_, text)) => extract_md_section_body(text, "Why")
        None => ""
      }
      let fw_what = match proposal_entry {
        Some((_, text)) => extract_md_section_body(text, "What Changes")
        None => ""
      }
      let conflicts : Array[@intent.SyncConflict] = []
      if doc.purpose().trim().to_owned() != fw_why.trim().to_owned() {
        conflicts.push(
          @intent.SyncConflict(
            section=Purpose,
            summary="Both product intent Purpose and OpenSpec proposal Why changed since the last sync.",
            product_excerpt=doc.purpose(),
            framework_excerpt=fw_why,
          ),
        )
      }
      if doc.scope().trim().to_owned() != fw_what.trim().to_owned() {
        conflicts.push(
          @intent.SyncConflict(
            section=Scope,
            summary="Both product intent Scope and OpenSpec proposal What Changes changed since the last sync.",
            product_excerpt=doc.scope(),
            framework_excerpt=fw_what,
          ),
        )
      }
      if conflicts.is_empty() {
        conflicts.push(
          @intent.SyncConflict(
            section=Requirements,
            summary="Both product intent and OpenSpec delivery artifacts changed since the last sync.",
            product_excerpt=doc.scope(),
            framework_excerpt=fw_what,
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
        if proposal_entry is Some((prop_path, prop_text)) {
          let mut updated_prop = prop_text
          let mut prop_modified = false
          for dec in resolutions {
            match (dec.section(), dec.resolution()) {
              (Purpose, KeepProductScope) =>
                if !doc.purpose().trim().is_empty() {
                  updated_prop = replace_md_section_body(
                    updated_prop,
                    "Why",
                    doc.purpose(),
                  )
                  prop_modified = true
                }
              (Scope, KeepProductScope) =>
                if !doc.scope().trim().is_empty() {
                  updated_prop = replace_md_section_body(
                    updated_prop,
                    "What Changes",
                    doc.scope(),
                  )
                  prop_modified = true
                }
              (Purpose, ManualMergedDraft(merged)) => {
                updated_prop = replace_md_section_body(
                  updated_prop, "Why", merged,
                )
                prop_modified = true
              }
              (Scope, ManualMergedDraft(merged)) => {
                updated_prop = replace_md_section_body(
                  updated_prop, "What Changes", merged,
                )
                prop_modified = true
              }
              (Requirements, KeepProductScope) =>
                if !doc.scope().trim().is_empty() {
                  updated_prop = replace_md_section_body(
                    updated_prop,
                    "What Changes",
                    doc.scope(),
                  )
                  prop_modified = true
                }
              (Requirements, ManualMergedDraft(merged)) => {
                updated_prop = replace_md_section_body(
                  updated_prop, "What Changes", merged,
                )
                prop_modified = true
              }
              (_, KeepFramework) => ()
            }
          }
          if prop_modified {
            let updated_files = replace_file_in_snapshot(
              input.framework_files(),
              prop_path,
              updated_prop,
            )
            next_fw_fp = @intent.SemanticFingerprint::of_framework_files(
              updated_files[:],
            )
            writes.push(
              @intent.PlannedFileWrite(
                workspace_role=FrameworkWorkspace,
                path=prop_path,
                kind=UpdateFile,
                content=updated_prop,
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
pub extend OpenSpecSyncAdapter with @intent.IntentSyncAdapter::{
  adapter_id,
  plan_adopt,
  plan_materialize,
  plan_reconcile,
}

///|
/// Show the same reviewed section that the OpenSpec adapter adopts.
pub fn issue_section(text : String, heading : String) -> String {
  extract_md_section_body(text, heading)
}

///|
/// Replace the two reviewed sections in the Product Intent. Keep the proposal
/// and all other sections of the Product Intent unchanged.
pub fn revise_issue_sections(
  product : String,
  purpose~ : String,
  scope~ : String,
) -> String {
  let revised = replace_md_section_body(product, "Purpose", purpose)
  replace_md_section_body(revised, "Scope", scope)
}
