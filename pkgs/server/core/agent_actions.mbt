// Pure four-target authoring action registry, closed `AuthoringAction` enum,
// platform-aware `AuthoringRelPath` smart constructor, typed `ScopeError`,
// raw-byte fingerprinting + lossless UTF-8 checks, action-specific bounded
// UTF-8 context packers (`ContextBudgetExceeded`), and bounded single-file
// proposal extraction (`AUTH-1`, `AUTH-3`). Performs no I/O.

///|
/// Default maximum serialized UTF-8 byte budget for an authoring context packet
/// (64 KiB).
pub let default_authoring_context_budget_bytes : Int32 = 65_536

///|
/// Maximum raw JSON payload bytes accepted for a single-file `ReadOnly`
/// proposal (`1 MiB`).
pub let max_agent_proposal_bytes : Int32 = 1_048_576

///|
/// Maximum JSON nesting depth accepted for a single-file `ReadOnly` proposal.
pub let max_agent_proposal_depth : Int32 = 16

///|
/// Closed enumeration of built-in Mission Control AI agent authoring actions.
/// Parse wire strings once at the request boundary via `AuthoringAction::parse`.
#derive(Eq, Debug)
pub(all) enum AuthoringAction {
  General
  AuthorDocument
  AuthorDataDictionary
  AuthorRegoRule
  ResolveFindings
  AssistForm
  LinkWork
  RepairRecords
}

///|
pub extend AuthoringAction with Eq::{not_equal, equal}

///|
pub extend AuthoringAction with @debug.Debug::{to_repr}

///|
/// Parses a canonical wire action identifier into a closed `AuthoringAction`.
pub fn AuthoringAction::parse(raw : String) -> AuthoringAction? {
  match raw {
    "general" => Some(General)
    "author-document" => Some(AuthorDocument)
    "author-data-dictionary" => Some(AuthorDataDictionary)
    "author-rego-rule" => Some(AuthorRegoRule)
    "resolve-findings" => Some(ResolveFindings)
    "assist-form" => Some(AssistForm)
    "link-work" => Some(LinkWork)
    "repair-records" => Some(RepairRecords)
    _ => None
  }
}

///|
/// Returns the canonical wire identifier of this authoring action.
pub fn AuthoringAction::as_id(self : AuthoringAction) -> String {
  match self {
    General => "general"
    AuthorDocument => "author-document"
    AuthorDataDictionary => "author-data-dictionary"
    AuthorRegoRule => "author-rego-rule"
    ResolveFindings => "resolve-findings"
    AssistForm => "assist-form"
    LinkWork => "link-work"
    RepairRecords => "repair-records"
  }
}

///|
/// Returns the wire descriptor for this built-in authoring action.
pub fn AuthoringAction::descriptor(
  self : AuthoringAction,
) -> @app.AgentActionDescriptorDto {
  match self {
    General =>
      {
        id: "general",
        display_name: "General",
        description: "Open-ended workspace inspection or assistance.",
        supported_targets: [
          WorkspaceKind,
          DocumentPathKind,
          ResourceIdKind,
          PartRangeKind,
          FindingRefKind,
          DictionaryTargetKind,
          RulePackTargetKind,
        ],
        default_mutation_policy: ReadOnly,
      }
    AuthorDocument =>
      {
        id: "author-document",
        display_name: "Author Document",
        description: "Draft or revise a writable workspace document against OKF, EARS, and Rubric checks.",
        supported_targets: [DocumentPathKind, ResourceIdKind, PartRangeKind],
        default_mutation_policy: ReadOnly,
      }
    AuthorDataDictionary =>
      {
        id: "author-data-dictionary",
        display_name: "Author Data Dictionary",
        description: "Draft or update a workspace RDF/SKOS data dictionary file with vocabulary projection and prose audit.",
        supported_targets: [DictionaryTargetKind],
        default_mutation_policy: ReadOnly,
      }
    AuthorRegoRule =>
      {
        id: "author-rego-rule",
        display_name: "Author Rego Rule",
        description: "Author or update an editable workspace rule pack or Rego policy with bounded test verification.",
        supported_targets: [RulePackTargetKind],
        default_mutation_policy: ReadOnly,
      }
    ResolveFindings =>
      {
        id: "resolve-findings",
        display_name: "Resolve Findings",
        description: "Resolve one or more specific validation or EARS findings with exact before/after Rubric score verification.",
        supported_targets: [FindingRefKind],
        default_mutation_policy: ReadOnly,
      }
    AssistForm =>
      {
        id: "assist-form",
        display_name: "Assist form",
        description: "Suggest grounded, ProductProfile-verified field values for an open Products Studio create or edit form without modifying files.",
        supported_targets: [ProductFormKind],
        default_mutation_policy: ReadOnly,
      }
    LinkWork =>
      {
        id: "link-work",
        display_name: "Link work",
        description: "Find the efforts, work items and pull requests that move a milestone. The agent suggests each link, and a person makes it. The target is the resource `milestone:<id>`.",
        supported_targets: [ResourceIdKind],
        default_mutation_policy: ReadOnly,
      }
    RepairRecords =>
      {
        id: "repair-records",
        display_name: "Repair records",
        description: "Find what a damaged or set-aside private ledger record said and suggest new efforts, links, or withdrawals for a person to add. Never suggests milestone results. The target is the resource `ledger-repair:<project_id>`.",
        supported_targets: [ResourceIdKind],
        default_mutation_policy: ReadOnly,
      }
  }
}

///|
/// Returns true when this action supports `target`.
pub fn AuthoringAction::supports_target(
  self : AuthoringAction,
  target : @app.AgentActionTargetDto,
) -> Bool {
  self.descriptor().supported_targets.contains(agent_action_target_kind(target))
}

///|
/// Returns the built-in Mission Control authoring action descriptors in
/// canonical order (`list_agent_actions`).
pub fn builtin_agent_actions() -> Array[@app.AgentActionDescriptorDto] {
  [
    General.descriptor(),
    AuthorDocument.descriptor(),
    AuthorDataDictionary.descriptor(),
    AuthorRegoRule.descriptor(),
    ResolveFindings.descriptor(),
    AssistForm.descriptor(),
    LinkWork.descriptor(),
    RepairRecords.descriptor(),
  ]
}

///|
/// Returns the target kind tag of an `AgentActionTargetDto`.
pub fn agent_action_target_kind(
  target : @app.AgentActionTargetDto,
) -> @app.AgentActionTargetKindDto {
  match target {
    WorkspaceTarget(..) => WorkspaceKind
    DocumentPath(..) => DocumentPathKind
    ResourceTarget(..) => ResourceIdKind
    PartRange(..) => PartRangeKind
    FindingRef(..) => FindingRefKind
    DictionaryTarget(..) => DictionaryTargetKind
    RulePackTarget(..) => RulePackTargetKind
    ProductForm(_) => ProductFormKind
  }
}

///|
/// Computes a deterministic raw-byte FNV-1a 64-bit fingerprint paired with exact
/// byte length (`"fnv1a64:<16-hex>:<len>"`). Never decodes or normalizes text.
pub fn raw_byte_fingerprint(bytes : Bytes) -> String {
  let mut hash : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for b in bytes {
    hash = hash ^ b.to_uint64()
    hash = hash * prime
  }
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  sb.write_string("fnv1a64:")
  for i = 15; i >= 0; i = i - 1 {
    let shift = i * 4
    let nibble = ((hash >> shift) & 0x0fUL).to_int()
    sb.write_char(hex[nibble].to_int().unsafe_to_char())
  }
  sb.write_char(':')
  sb.write_string(bytes.length().to_string())
  sb.to_string()
}

///|
/// Decodes raw bytes strictly as lossless UTF-8. Returns `None` if any byte
/// sequence is malformed so non-UTF-8 files are refused rather than silently
/// mangled with replacement characters.
pub fn decode_lossless_utf8(bytes : Bytes) -> String? {
  Some(@utf8.decode(bytes[:])) catch {
    _ => None
  }
}

///|
/// Raised when a workspace-relative authoring path violates lexical containment
/// or platform safety rules.
#derive(Eq, Debug)
pub(all) suberror AuthoringPathError {
  EmptyPath
  ContainsControlOrNul(String)
  AbsoluteOrDrivePath(String)
  TraversalSegment(String)
  GitControlPath(String)
  EmptySegment(String)
  ColonOrAlternateStream(String)
  WindowsReservedOrTrailingSegment(String)
}

///|
pub extend AuthoringPathError with Eq::{not_equal, equal}

///|
pub extend AuthoringPathError with @debug.Debug::{to_repr}

///|
/// Human-readable reason for an `AuthoringPathError`.
pub fn AuthoringPathError::message(self : AuthoringPathError) -> String {
  match self {
    EmptyPath => "Target path must not be empty."
    ContainsControlOrNul(p) =>
      "Target path '\{p}' contains control or NUL characters."
    AbsoluteOrDrivePath(p) =>
      "Target path '\{p}' must be relative to the workspace root."
    TraversalSegment(p) =>
      "Target path '\{p}' contains a disallowed '..' or '.' traversal segment."
    GitControlPath(p) =>
      "Target path '\{p}' targets a protected '.git' control path."
    EmptySegment(p) => "Target path '\{p}' contains an empty path segment."
    ColonOrAlternateStream(p) =>
      "Target path '\{p}' contains a disallowed ':' character or NTFS alternate data stream."
    WindowsReservedOrTrailingSegment(p) =>
      "Target path '\{p}' contains a Windows reserved device name, short-name alias, or trailing dot/space."
  }
}

///|
/// Validated, normalized (`/`-separated) workspace-relative authoring file path.
/// Always constructed through `AuthoringRelPath::AuthoringRelPath(raw, platform)`.
#derive(Eq, Debug)
pub struct AuthoringRelPath {
  priv value : String
}

///|
pub extend AuthoringRelPath with Eq::{not_equal, equal}

///|
pub extend AuthoringRelPath with @debug.Debug::{to_repr}

///|
/// Returns the canonical `/`-separated workspace-relative path text.
pub fn AuthoringRelPath::as_str(self : AuthoringRelPath) -> String {
  self.value
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_windows_reserved_device_name(seg : String) -> Bool {
  // Strip trailing dots/spaces and any extension before checking Win32 device names.
  let lower = seg.to_lower()
  let stem = match lower.find(".") {
    Some(idx) => lower[:idx].to_owned()
    None => lower
  }
  match stem {
    "con" | "prn" | "aux" | "nul" => true
    _ => {
      let chars = stem.to_array()
      if chars.length() == 4 {
        let prefix = stem[:3].to_owned()
        (prefix == "com" || prefix == "lpt") &&
        chars[3] >= '1' &&
        chars[3] <= '9'
      } else {
        false
      }
    }
  }
}

///|
fn is_windows_git_short_name(seg : String) -> Bool {
  let lower = seg.to_lower()
  match lower.find("~") {
    Some(tilde_idx) if tilde_idx > 0 && tilde_idx + 1 < lower.length() => {
      let before = lower[:tilde_idx].to_owned()
      let after = lower[tilde_idx + 1:].to_owned()
      let all_digits = after.iter().all(is_ascii_digit)
      all_digits && (before == "git" || before == ".git")
    }
    _ => false
  }
}

///|
/// Parses and validates a workspace-relative authoring file path for `platform`.
///
/// Rejects:
/// - empty paths, NUL / control bytes, absolute paths, Windows drive letters,
///   UNC paths, `..`/`.` traversal segments, empty segments
/// - `:` characters (preventing NTFS alternate data streams such as
///   `spec.md:stream` or `.git::$INDEX_ALLOCATION/config`)
/// - `.git` control path segments (including Windows trailing dot/space
///   `.git.`/`.git ` and 8.3 short-name aliases `GIT~1`)
/// - Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1`..`COM9`,
///   `LPT1`..`LPT9`, with or without extension) and segments ending in `.` or
///   `' '` when `platform == Windows`
pub fn AuthoringRelPath::AuthoringRelPath(
  raw : String,
  platform : Platform,
) -> AuthoringRelPath raise AuthoringPathError {
  if raw.is_empty() {
    raise EmptyPath
  }
  for ch in raw {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7F {
      raise ContainsControlOrNul(raw)
    }
  }
  let normalized = raw.replace_all(old="\\", new="/")
  if normalized.has_prefix("/") || normalized.has_prefix("//") {
    raise AbsoluteOrDrivePath(raw)
  }
  let chars = normalized.to_array()
  if chars.length() >= 2 && is_ascii_alpha(chars[0]) && chars[1] == ':' {
    raise AbsoluteOrDrivePath(raw)
  }
  if normalized.contains(":") {
    raise ColonOrAlternateStream(raw)
  }
  let parts : Array[String] = []
  for seg in normalized.split("/") {
    let s = seg.to_owned()
    if s.is_empty() {
      raise EmptySegment(raw)
    }
    if s == "." || s == ".." {
      raise TraversalSegment(raw)
    }
    // Strip trailing dots/spaces to catch `.git.` / `.git ` on all platforms
    // and reject any trailing dot/space segment on Windows.
    let mut end = s.length()
    while end > 0 && (s[end - 1] == '.' || s[end - 1] == ' ') {
      end -= 1
    }
    let stripped = s[:end].to_owned()
    if stripped.to_lower() == ".git" || is_windows_git_short_name(stripped) {
      raise GitControlPath(raw)
    }
    if platform == Windows {
      if end < s.length() || is_windows_reserved_device_name(stripped) {
        raise WindowsReservedOrTrailingSegment(raw)
      }
    }
    parts.push(s)
  }
  if parts.is_empty() {
    raise EmptyPath
  }
  { value: parts.join("/"), }
}

///|
/// Compares two validated workspace-relative paths respecting platform case
/// folding (`Windows` / `MacOs` case-insensitive vs. `Linux` case-sensitive).
pub fn same_relative_path(
  a : AuthoringRelPath,
  b : AuthoringRelPath,
  platform : Platform,
) -> Bool {
  match platform {
    Linux => a.value == b.value
    MacOs | Windows => a.value.to_lower() == b.value.to_lower()
  }
}

///|
/// Typed refusal raised when a proposal path lies outside an action's
/// authorized write scope or creates a case-folded alias conflict.
#derive(Eq, Debug)
pub(all) suberror ScopeError {
  InvalidPath(AuthoringPathError)
  CaseAliasConflict(proposed~ : String, authorized~ : String)
  OutOfScope(
    action~ : AuthoringAction,
    proposed~ : String,
    authorized~ : String,
  )
  DisallowedExtension(action~ : AuthoringAction, proposed~ : String)
  ActionDisallowsProposalApply(AuthoringAction)
}

///|
pub extend ScopeError with Eq::{not_equal, equal}

///|
pub extend ScopeError with @debug.Debug::{to_repr}

///|
/// Human-readable reason for a `ScopeError`.
pub fn ScopeError::message(self : ScopeError) -> String {
  match self {
    InvalidPath(err) => err.message()
    CaseAliasConflict(proposed~, authorized~) =>
      "Proposed path '\{proposed}' is a case-folded alias of authorized target '\{authorized}'."
    OutOfScope(action~, proposed~, authorized~) =>
      "Proposed path '\{proposed}' is outside the bound target '\{authorized}' for action '\{action.as_id()}'."
    DisallowedExtension(action~, proposed~) =>
      "Proposed path '\{proposed}' has a disallowed file extension for action '\{action.as_id()}'."
    ActionDisallowsProposalApply(action) =>
      "Action '\{action.as_id()}' does not authorize ReadOnly single-file proposal application."
  }
}

///|
/// Checks whether `proposed_raw` lies strictly within the write scope
/// authorized by `action` and its bound `authorized` path on `platform`.
pub fn check_proposal_in_action_scope(
  action : AuthoringAction,
  authorized : AuthoringRelPath,
  proposed_raw : String,
  platform : Platform,
) -> AuthoringRelPath raise ScopeError {
  let proposed = AuthoringRelPath(proposed_raw, platform) catch {
    err => raise InvalidPath(err)
  }
  if same_relative_path(proposed, authorized, platform) &&
    proposed.as_str() != authorized.as_str() {
    raise CaseAliasConflict(
      proposed=proposed.as_str(),
      authorized=authorized.as_str(),
    )
  }
  match action {
    AuthorDocument | ResolveFindings =>
      if proposed == authorized {
        proposed
      } else {
        raise OutOfScope(
          action~,
          proposed=proposed.as_str(),
          authorized=authorized.as_str(),
        )
      }
    AuthorDataDictionary => {
      let lower = proposed.as_str().to_lower()
      let is_rdf = lower.has_suffix(".ttl") ||
        lower.has_suffix(".jsonld") ||
        lower.has_suffix(".nt") ||
        lower.has_suffix(".nq") ||
        lower.has_suffix(".trig")
      if !is_rdf {
        raise DisallowedExtension(action~, proposed=proposed.as_str())
      }
      if proposed == authorized {
        proposed
      } else {
        raise OutOfScope(
          action~,
          proposed=proposed.as_str(),
          authorized=authorized.as_str(),
        )
      }
    }
    AuthorRegoRule => {
      let lower = proposed.as_str().to_lower()
      let is_policy_ext = lower.has_suffix(".rego") ||
        lower.has_suffix(".yaml") ||
        lower.has_suffix(".yml") ||
        lower.has_suffix(".toml") ||
        lower.has_suffix("/index.md") ||
        lower == "index.md"
      if !is_policy_ext {
        raise DisallowedExtension(action~, proposed=proposed.as_str())
      }
      if proposed == authorized {
        proposed
      } else {
        raise OutOfScope(
          action~,
          proposed=proposed.as_str(),
          authorized=authorized.as_str(),
        )
      }
    }
    General => raise ActionDisallowsProposalApply(General)
    AssistForm => raise ActionDisallowsProposalApply(AssistForm)
    LinkWork => raise ActionDisallowsProposalApply(LinkWork)
    RepairRecords => raise ActionDisallowsProposalApply(RepairRecords)
  }
}

///|
/// One validated optional surrounding context section supplied to a pure
/// authoring context packer.
#derive(Eq, Debug)
pub struct ContextSection {
  priv name : String
  priv content : String
}

///|
pub extend ContextSection with Eq::{not_equal, equal}

///|
pub extend ContextSection with @debug.Debug::{to_repr}

///|
/// Constructs a `ContextSection` with a non-empty heading label.
pub fn ContextSection::ContextSection(
  name~ : String,
  content~ : String,
) -> ContextSection {
  let clean = if name.trim().is_empty() {
    "Context"
  } else {
    name.trim().to_owned()
  }
  { name: clean, content, }
}

///|
pub fn ContextSection::name(self : ContextSection) -> String {
  self.name
}

///|
pub fn ContextSection::content(self : ContextSection) -> String {
  self.content
}

///|
/// Pure validated input to `pack_authoring_context`.
#derive(Eq, Debug)
pub struct AuthoringContextInput {
  priv action : AuthoringAction
  priv target : @app.AgentActionTargetDto
  priv target_rel_path : AuthoringRelPath
  priv prompt : String
  priv required_content : String
  priv optional_sections : ReadOnlyArray[ContextSection]
  priv budget_bytes : Int32
  priv include_proposal_schema : Bool
}

///|
pub extend AuthoringContextInput with Eq::{not_equal, equal}

///|
pub extend AuthoringContextInput with @debug.Debug::{to_repr}

///|
/// Raised when packing an authoring context packet fails deterministically.
#derive(Eq, Debug)
pub(all) suberror ContextPackError {
  UnsupportedTargetForAction(action~ : AuthoringAction, target_kind~ : String)
  InvalidBudget(Int32)
  ContextBudgetExceeded(required_bytes~ : Int32, budget_bytes~ : Int32)
}

///|
pub extend ContextPackError with Eq::{not_equal, equal}

///|
pub extend ContextPackError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `ContextPackError`.
pub fn ContextPackError::message(self : ContextPackError) -> String {
  match self {
    UnsupportedTargetForAction(action~, target_kind~) =>
      "Action '\{action.as_id()}' does not support target kind '\{target_kind}'."
    InvalidBudget(b) =>
      "Context byte budget must be strictly positive (got \{b})."
    ContextBudgetExceeded(required_bytes~, budget_bytes~) =>
      "Required authoring target exceeds UTF-8 context byte budget (\{required_bytes} bytes > \{budget_bytes} bytes)."
  }
}

///|
/// Smart constructor validating action-target compatibility and positive byte budget.
pub fn AuthoringContextInput::AuthoringContextInput(
  action~ : AuthoringAction,
  target~ : @app.AgentActionTargetDto,
  target_rel_path~ : AuthoringRelPath,
  prompt~ : String,
  required_content~ : String,
  optional_sections~ : ArrayView[ContextSection] = [],
  budget_bytes~ : Int32 = default_authoring_context_budget_bytes,
  include_proposal_schema~ : Bool = true,
) -> AuthoringContextInput raise ContextPackError {
  if !action.supports_target(target) {
    raise UnsupportedTargetForAction(
      action~,
      target_kind=@debug.to_string(agent_action_target_kind(target)),
    )
  }
  if budget_bytes <= 0 {
    raise InvalidBudget(budget_bytes)
  }
  {
    action,
    target,
    target_rel_path,
    prompt,
    required_content,
    optional_sections: ReadOnlyArray::from_array(optional_sections.to_owned()),
    budget_bytes,
    include_proposal_schema,
  }
}

///|
/// Assembled pure context packet ready for provider launch.
#derive(Eq, Debug)
pub struct PackedAuthoringContext {
  priv system_context : String
  priv prompt : String
  priv output_schema : Json?
  priv used_bytes : Int32
  priv omitted_sections : ReadOnlyArray[String]
}

///|
pub extend PackedAuthoringContext with Eq::{not_equal, equal}

///|
pub extend PackedAuthoringContext with @debug.Debug::{to_repr}

///|
pub fn PackedAuthoringContext::system_context(
  self : PackedAuthoringContext,
) -> String {
  self.system_context
}

///|
pub fn PackedAuthoringContext::prompt(self : PackedAuthoringContext) -> String {
  self.prompt
}

///|
pub fn PackedAuthoringContext::output_schema(
  self : PackedAuthoringContext,
) -> Json? {
  self.output_schema
}

///|
pub fn PackedAuthoringContext::used_bytes(
  self : PackedAuthoringContext,
) -> Int32 {
  self.used_bytes
}

///|
pub fn PackedAuthoringContext::omitted_sections(
  self : PackedAuthoringContext,
) -> ReadOnlyArray[String] {
  self.omitted_sections
}

///|
/// Returns the canonical JSON Schema enforced for `ReadOnly` single-file
/// authoring proposals (`{ path, content, summary }`).
pub fn single_file_proposal_output_schema() -> Json {
  {
    "type": "object",
    "additionalProperties": false,
    "required": ["path", "content", "summary"],
    "properties": {
      "path": {
        "type": "string",
        "description": "Workspace-relative path of the single target file being proposed.",
      },
      "content": {
        "type": "string",
        "description": "Complete proposed UTF-8 file contents.",
      },
      "summary": {
        "type": "string",
        "description": "Concise summary of the proposed change.",
      },
    },
  }
}

///|
fn utf8_byte_len(s : String) -> Int32 {
  @utf8.encode(s).length()
}

///|
/// Packs bounded pure authoring context within `input.budget_bytes` serialized
/// UTF-8 bytes.
pub fn pack_authoring_context(
  input : AuthoringContextInput,
) -> PackedAuthoringContext raise ContextPackError {
  let header = StringBuilder()
  header.write_string(
    "Mission Control authoring action: \{input.action.as_id()}\n",
  )
  header.write_string(
    "Authorized target path: \{input.target_rel_path.as_str()}\n",
  )
  if input.include_proposal_schema {
    header.write_string(
      "Return a single-file proposal JSON object with keys {\"path\", \"content\", \"summary\"} targeting only '\{input.target_rel_path.as_str()}'.\n",
    )
  }
  header.write_string("\n--- REQUIRED TARGET ---\n")
  header.write_string(input.required_content)
  let base_system = header.to_string()
  let required_bytes = utf8_byte_len(base_system) + utf8_byte_len(input.prompt)
  if required_bytes > input.budget_bytes {
    raise ContextBudgetExceeded(
      required_bytes~,
      budget_bytes=input.budget_bytes,
    )
  }
  let sys_sb = StringBuilder()
  sys_sb.write_string(base_system)
  let mut used = required_bytes
  let omitted : Array[String] = []
  for sec in input.optional_sections {
    let block = "\n\n--- \{sec.name} ---\n\{sec.content}"
    let block_bytes = utf8_byte_len(block)
    if used + block_bytes <= input.budget_bytes {
      sys_sb.write_string(block)
      used += block_bytes
    } else {
      omitted.push(sec.name)
    }
  }
  let output_schema = if input.include_proposal_schema {
    Some(single_file_proposal_output_schema())
  } else {
    None
  }
  {
    system_context: sys_sb.to_string(),
    prompt: input.prompt,
    output_schema,
    used_bytes: used,
    omitted_sections: ReadOnlyArray::from_array(omitted),
  }
}

///|
/// Action-specific pure packer for `AuthorDocument` (includes document text
/// plus prioritized outline, active OKF/EARS rules, and current findings).
pub fn pack_document_context(
  target~ : @app.AgentActionTargetDto,
  target_rel_path~ : AuthoringRelPath,
  prompt~ : String,
  document_content~ : String,
  outline~ : ArrayView[String] = [],
  active_rules_summary~ : String = "",
  current_findings_summary~ : String = "",
  extra_sections~ : ArrayView[ContextSection] = [],
  budget_bytes~ : Int32 = default_authoring_context_budget_bytes,
  include_proposal_schema~ : Bool = true,
) -> PackedAuthoringContext raise ContextPackError {
  let sections : Array[ContextSection] = []
  if !current_findings_summary.trim().is_empty() {
    sections.push(
      ContextSection(name="Current Findings", content=current_findings_summary),
    )
  }
  if !active_rules_summary.trim().is_empty() {
    sections.push(
      ContextSection(
        name="Active OKF & EARS Rules",
        content=active_rules_summary,
      ),
    )
  }
  if !outline.is_empty() {
    sections.push(
      ContextSection(
        name="Document Outline",
        content=outline.iter().collect().join("\n"),
      ),
    )
  }
  for s in extra_sections {
    sections.push(s)
  }
  let input = AuthoringContextInput(
    action=AuthorDocument,
    target~,
    target_rel_path~,
    prompt~,
    required_content=document_content,
    optional_sections=sections[:],
    budget_bytes~,
    include_proposal_schema~,
  )
  pack_authoring_context(input)
}

///|
/// Resolved finding details supplied to the pure `ResolveFindings` context packer.
#derive(Eq, Debug)
pub struct ResolvedFindingContext {
  priv rule_id : String
  priv part_label : String
  priv message : String
  priv points : @numerics.Decimal
  priv line : Int32?
  priv part_excerpt : String
}

///|
pub extend ResolvedFindingContext with Eq::{not_equal, equal}

///|
pub extend ResolvedFindingContext with @debug.Debug::{to_repr}

///|
pub fn ResolvedFindingContext::ResolvedFindingContext(
  rule_id~ : String,
  part_label~ : String,
  message~ : String,
  points~ : @numerics.Decimal,
  line~ : Int32? = None,
  part_excerpt~ : String,
) -> ResolvedFindingContext {
  { rule_id, part_label, message, points, line, part_excerpt, }
}

///|
/// Action-specific pure packer for `ResolveFindings`: packs the exact failing
/// part excerpt, finding rule/message, exact decimal point weight, and EARS
/// guidance into the required section, with the full document as prioritized
/// optional context.
pub fn pack_resolve_findings_context(
  target~ : @app.AgentActionTargetDto,
  target_rel_path~ : AuthoringRelPath,
  prompt~ : String,
  finding~ : ResolvedFindingContext,
  full_document~ : String,
  ears_guidance~ : String = "Write each requirement in EARS form: WHEN <trigger>, the <system> SHALL <response>.",
  extra_sections~ : ArrayView[ContextSection] = [],
  budget_bytes~ : Int32 = default_authoring_context_budget_bytes,
  include_proposal_schema~ : Bool = true,
) -> PackedAuthoringContext raise ContextPackError {
  let req_sb = StringBuilder()
  req_sb.write_string("Finding rule: \{finding.rule_id}\n")
  req_sb.write_string("Part: \{finding.part_label}\n")
  req_sb.write_string(
    "Rubric deduction: \{finding.points.to_string()} points\n",
  )
  if finding.line is Some(ln) {
    req_sb.write_string("Line: \{ln}\n")
  }
  req_sb.write_string("Message: \{finding.message}\n")
  req_sb.write_string("Guidance: \{ears_guidance}\n")
  req_sb.write_string("\nFailing part excerpt:\n")
  req_sb.write_string(finding.part_excerpt)
  let sections : Array[ContextSection] = [
    ContextSection(name="Full Document", content=full_document),
  ]
  for s in extra_sections {
    sections.push(s)
  }
  let input = AuthoringContextInput(
    action=ResolveFindings,
    target~,
    target_rel_path~,
    prompt~,
    required_content=req_sb.to_string(),
    optional_sections=sections[:],
    budget_bytes~,
    include_proposal_schema~,
  )
  pack_authoring_context(input)
}

///|
/// Action-specific pure packer for `AuthorDataDictionary` (RDF file + existing
/// vocabulary terms and prose audit findings).
pub fn pack_dictionary_context(
  target~ : @app.AgentActionTargetDto,
  target_rel_path~ : AuthoringRelPath,
  prompt~ : String,
  rdf_content~ : String,
  vocabulary_summary~ : String = "",
  prose_audit_summary~ : String = "",
  extra_sections~ : ArrayView[ContextSection] = [],
  budget_bytes~ : Int32 = default_authoring_context_budget_bytes,
  include_proposal_schema~ : Bool = true,
) -> PackedAuthoringContext raise ContextPackError {
  let sections : Array[ContextSection] = []
  if !vocabulary_summary.trim().is_empty() {
    sections.push(
      ContextSection(
        name="Existing Vocabulary Terms",
        content=vocabulary_summary,
      ),
    )
  }
  if !prose_audit_summary.trim().is_empty() {
    sections.push(
      ContextSection(
        name="Prose Term Audit Findings",
        content=prose_audit_summary,
      ),
    )
  }
  for s in extra_sections {
    sections.push(s)
  }
  let input = AuthoringContextInput(
    action=AuthorDataDictionary,
    target~,
    target_rel_path~,
    prompt~,
    required_content=rdf_content,
    optional_sections=sections[:],
    budget_bytes~,
    include_proposal_schema~,
  )
  pack_authoring_context(input)
}

///|
/// Action-specific pure packer for `AuthorRegoRule` (rule/pack file + active
/// rule-plan layers and companion test/fixture summary).
pub fn pack_rego_rule_context(
  target~ : @app.AgentActionTargetDto,
  target_rel_path~ : AuthoringRelPath,
  prompt~ : String,
  policy_content~ : String,
  rule_plan_layers_summary~ : String = "",
  companion_tests_summary~ : String = "",
  extra_sections~ : ArrayView[ContextSection] = [],
  budget_bytes~ : Int32 = default_authoring_context_budget_bytes,
  include_proposal_schema~ : Bool = true,
) -> PackedAuthoringContext raise ContextPackError {
  let sections : Array[ContextSection] = []
  if !companion_tests_summary.trim().is_empty() {
    sections.push(
      ContextSection(
        name="Companion Tests & Fixtures",
        content=companion_tests_summary,
      ),
    )
  }
  if !rule_plan_layers_summary.trim().is_empty() {
    sections.push(
      ContextSection(
        name="Active Rule Plan Layers",
        content=rule_plan_layers_summary,
      ),
    )
  }
  for s in extra_sections {
    sections.push(s)
  }
  let input = AuthoringContextInput(
    action=AuthorRegoRule,
    target~,
    target_rel_path~,
    prompt~,
    required_content=policy_content,
    optional_sections=sections[:],
    budget_bytes~,
    include_proposal_schema~,
  )
  pack_authoring_context(input)
}

///|
/// Extracted, bounded single-file proposal prior to domain verification.
/// `content_digest` is always derived from `content` inside the constructor.
#derive(Eq, Debug)
pub struct ExtractedSingleFileProposal {
  priv path : AuthoringRelPath
  priv content : String
  priv summary : String
  priv content_digest : String
}

///|
pub extend ExtractedSingleFileProposal with Eq::{not_equal, equal}

///|
pub extend ExtractedSingleFileProposal with @debug.Debug::{to_repr}

///|
pub fn ExtractedSingleFileProposal::path(
  self : ExtractedSingleFileProposal,
) -> AuthoringRelPath {
  self.path
}

///|
pub fn ExtractedSingleFileProposal::content(
  self : ExtractedSingleFileProposal,
) -> String {
  self.content
}

///|
pub fn ExtractedSingleFileProposal::summary(
  self : ExtractedSingleFileProposal,
) -> String {
  self.summary
}

///|
pub fn ExtractedSingleFileProposal::content_digest(
  self : ExtractedSingleFileProposal,
) -> String {
  self.content_digest
}

///|
/// Raised when extracting or validating a single-file `ReadOnly` proposal fails.
#derive(Eq, Debug)
pub(all) suberror ProposalParseError {
  OversizedPayload(actual_bytes~ : Int32, limit_bytes~ : Int32)
  DepthExceeded(limit~ : Int32)
  InvalidJson(String)
  MultipleEditsRefused(String)
  MissingRequiredField(String)
  EmptyContent
  InvalidPath(AuthoringPathError)
}

///|
pub extend ProposalParseError with Eq::{not_equal, equal}

///|
pub extend ProposalParseError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `ProposalParseError`.
pub fn ProposalParseError::message(self : ProposalParseError) -> String {
  match self {
    OversizedPayload(actual_bytes~, limit_bytes~) =>
      "Proposal payload (\{actual_bytes} bytes) exceeds limit of \{limit_bytes} bytes."
    DepthExceeded(limit~) =>
      "Proposal JSON exceeded maximum nesting depth of \{limit}."
    InvalidJson(msg) => "Proposal JSON could not be parsed: \{msg}"
    MultipleEditsRefused(msg) => "Multi-file proposal refused in v1: \{msg}"
    MissingRequiredField(f) =>
      "Proposal JSON is missing required string field '\{f}'."
    EmptyContent => "Proposal file content must not be empty."
    InvalidPath(err) => "Proposal path rejected: \{err.message()}"
  }
}

///|
fn json_nesting_depth(val : Json, current : Int32, limit : Int32) -> Bool {
  if current > limit {
    return false
  }
  match val {
    Array(items) => {
      for item in items {
        if !json_nesting_depth(item, current + 1, limit) {
          return false
        }
      }
      true
    }
    Object(map) => {
      for _, v in map {
        if !json_nesting_depth(v, current + 1, limit) {
          return false
        }
      }
      true
    }
    _ => true
  }
}

///|
fn extract_single_fenced_json_block(answer : String) -> String? {
  let mut found : String? = None
  let mut in_fence = false
  let mut is_json_fence = false
  let current = StringBuilder()
  let mut block_count = 0
  for raw_line in answer.split("\n") {
    let line = raw_line.to_owned()
    let trimmed = line.trim().to_owned()
    if !in_fence {
      if trimmed.has_prefix("```") {
        let lang = trimmed[3:].trim().to_owned().to_lower()
        in_fence = true
        is_json_fence = lang == "json" || lang.is_empty()
        current.reset()
      }
    } else if trimmed == "```" {
      if is_json_fence {
        block_count += 1
        found = Some(current.to_string().trim().to_owned())
      }
      in_fence = false
      is_json_fence = false
    } else if is_json_fence {
      current.write_string(line)
      current.write_char('\n')
    }
  }
  if block_count == 1 {
    found
  } else {
    None
  }
}

///|
/// Extracts and validates a single-file `ReadOnly` proposal from
/// `structured_output` first, falling back to a single fenced `json` block in
/// `answer` only when `structured_output` is `None`.
pub fn extract_single_file_proposal(
  structured_output : Json?,
  answer : String,
  platform~ : Platform = Linux,
  max_bytes~ : Int32 = max_agent_proposal_bytes,
  max_depth~ : Int32 = max_agent_proposal_depth,
) -> ExtractedSingleFileProposal raise ProposalParseError {
  let parsed : Json = match structured_output {
    Some(v) => {
      let bytes = utf8_byte_len(v.stringify())
      if bytes > max_bytes {
        raise OversizedPayload(actual_bytes=bytes, limit_bytes=max_bytes)
      }
      v
    }
    None => {
      let raw_json = match extract_single_fenced_json_block(answer) {
        Some(block) => block
        None =>
          raise InvalidJson(
            "expected structured_output or a single fenced json block",
          )
      }
      let bytes = utf8_byte_len(raw_json)
      if bytes > max_bytes {
        raise OversizedPayload(actual_bytes=bytes, limit_bytes=max_bytes)
      }
      @json.parse(raw_json) catch {
        err => raise InvalidJson("\{err}")
      }
    }
  }
  if !json_nesting_depth(parsed, 1, max_depth) {
    raise DepthExceeded(limit=max_depth)
  }
  guard parsed is Object(obj) else {
    raise InvalidJson("proposal root must be a JSON object")
  }
  if obj.contains("files") || obj.contains("edits") {
    raise MultipleEditsRefused(
      "v1 ReadOnly apply accepts one single-file {path, content, summary} object",
    )
  }
  let raw_path = match obj.get("path") {
    Some(String(s)) => s
    _ => raise MissingRequiredField("path")
  }
  let content = match obj.get("content") {
    Some(String(s)) => s
    _ => raise MissingRequiredField("content")
  }
  let summary = match obj.get("summary") {
    Some(String(s)) => s
    _ => raise MissingRequiredField("summary")
  }
  if content.is_empty() {
    raise EmptyContent
  }
  let path = AuthoringRelPath(raw_path, platform) catch {
    err => raise InvalidPath(err)
  }
  let content_digest = raw_byte_fingerprint(@utf8.encode(content))
  { path, content, summary, content_digest, }
}
