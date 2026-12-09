// Pure four-target authoring action registry, lexical path/scope validation,
// raw-byte fingerprinting + lossless UTF-8 checks, bounded UTF-8 context
// packing (`ContextBudgetExceeded`), and bounded single-file proposal
// extraction (`AUTH-1`, `AUTH-3`). Performs no I/O.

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
/// Canonical built-in authoring action identifiers.
pub let agent_action_general : String = "general"

///|
pub let agent_action_author_document : String = "author-document"

///|
pub let agent_action_author_data_dictionary : String = "author-data-dictionary"

///|
pub let agent_action_author_rego_rule : String = "author-rego-rule"

///|
pub let agent_action_resolve_findings : String = "resolve-findings"

///|
/// Returns the five built-in Mission Control authoring action descriptors in
/// canonical order (`list_agent_actions`).
pub fn builtin_agent_actions() -> Array[@app.AgentActionDescriptorDto] {
  [
    {
      id: agent_action_general,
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
    },
    {
      id: agent_action_author_document,
      display_name: "Author Document",
      description: "Draft or revise a writable workspace document against OKF, EARS, and Rubric checks.",
      supported_targets: [DocumentPathKind, ResourceIdKind, PartRangeKind],
      default_mutation_policy: ReadOnly,
    },
    {
      id: agent_action_author_data_dictionary,
      display_name: "Author Data Dictionary",
      description: "Draft or update a workspace RDF/SKOS data dictionary file with vocabulary projection and prose audit.",
      supported_targets: [DictionaryTargetKind],
      default_mutation_policy: ReadOnly,
    },
    {
      id: agent_action_author_rego_rule,
      display_name: "Author Rego Rule",
      description: "Author or update an editable workspace rule pack or Rego policy with bounded test verification.",
      supported_targets: [RulePackTargetKind],
      default_mutation_policy: ReadOnly,
    },
    {
      id: agent_action_resolve_findings,
      display_name: "Resolve Findings",
      description: "Resolve one or more specific validation or EARS findings with exact before/after Rubric score verification.",
      supported_targets: [FindingRefKind],
      default_mutation_policy: ReadOnly,
    },
  ]
}

///|
/// Looks up one built-in authoring action descriptor by canonical ID.
pub fn find_builtin_agent_action(
  action_id : String,
) -> @app.AgentActionDescriptorDto? {
  for desc in builtin_agent_actions() {
    if desc.id == action_id {
      return Some(desc)
    }
  }
  None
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
  }
}

///|
/// Returns true when `action_id` supports `target`.
pub fn action_supports_target(
  action_id : String,
  target : @app.AgentActionTargetDto,
) -> Bool {
  match find_builtin_agent_action(action_id) {
    Some(desc) =>
      desc.supported_targets.contains(agent_action_target_kind(target))
    None => false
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
/// or safety rules.
#derive(Eq, Debug)
pub(all) suberror AuthoringPathError {
  EmptyPath
  ContainsControlOrNul(String)
  AbsoluteOrDrivePath(String)
  TraversalSegment(String)
  GitControlPath(String)
  EmptySegment(String)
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
  }
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')
}

///|
/// Normalizes and validates a workspace-relative authoring file path using `/`
/// separators, rejecting absolute paths, Windows drive letters, UNC paths, NUL
/// / control bytes, `..`/`.` traversal segments, and `.git` control paths.
pub fn validate_authoring_relative_path(
  raw : String,
) -> String raise AuthoringPathError {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    raise EmptyPath
  }
  for ch in trimmed {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7F {
      raise ContainsControlOrNul(raw)
    }
  }
  let normalized = trimmed.replace_all(old="\\", new="/")
  if normalized.has_prefix("/") || normalized.has_prefix("//") {
    raise AbsoluteOrDrivePath(raw)
  }
  let chars = normalized.to_array()
  if chars.length() >= 2 && is_ascii_alpha(chars[0]) && chars[1] == ':' {
    raise AbsoluteOrDrivePath(raw)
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
    if s.to_lower() == ".git" {
      raise GitControlPath(raw)
    }
    parts.push(s)
  }
  if parts.is_empty() {
    raise EmptyPath
  }
  parts.join("/")
}

///|
/// Compares two validated workspace-relative paths respecting platform case
/// folding (`Windows` / `MacOs` case-insensitive vs. `Linux` case-sensitive).
pub fn same_relative_path(a : String, b : String, platform : Platform) -> Bool {
  match platform {
    Linux => a == b
    MacOs | Windows => a.to_lower() == b.to_lower()
  }
}

///|
/// Checks whether `proposed_rel` (already validated by
/// `validate_authoring_relative_path`) lies strictly within the write scope
/// authorized by `action_id` and its bound `authorized_rel_target`.
///
/// Rejects case-folded alias mismatches (e.g. `Docs/Spec.md` vs `docs/spec.md`)
/// when the canonical path spellings diverge.
pub fn check_proposal_in_action_scope(
  action_id : String,
  authorized_rel_target : String,
  proposed_raw : String,
  platform : Platform,
) -> Result[String, String] {
  let proposed = validate_authoring_relative_path(proposed_raw) catch {
    err => return Err(err.message())
  }
  let authorized = validate_authoring_relative_path(authorized_rel_target) catch {
    err => return Err("Authorized target is invalid: \{err.message()}")
  }
  // Reject case-folded aliases that spell the same file differently on
  // case-insensitive hosts so proposals never create ambiguous path aliases.
  if same_relative_path(proposed, authorized, platform) &&
    proposed != authorized {
    return Err(
      "Proposed path '\{proposed}' is a case-folded alias of authorized target '\{authorized}'.",
    )
  }
  match action_id {
    "author-document" | "resolve-findings" =>
      if proposed == authorized {
        Ok(proposed)
      } else {
        Err(
          "Proposed path '\{proposed}' is outside the bound document target '\{authorized}'.",
        )
      }
    "author-data-dictionary" => {
      let lower = proposed.to_lower()
      let is_rdf = lower.has_suffix(".ttl") ||
        lower.has_suffix(".jsonld") ||
        lower.has_suffix(".nt") ||
        lower.has_suffix(".nq") ||
        lower.has_suffix(".trig")
      if !is_rdf {
        return Err(
          "Proposed dictionary path '\{proposed}' must be an RDF file (.ttl, .jsonld, .nt, .nq, or .trig).",
        )
      }
      if proposed == authorized {
        Ok(proposed)
      } else {
        Err(
          "Proposed path '\{proposed}' is outside the bound dictionary target '\{authorized}'.",
        )
      }
    }
    "author-rego-rule" => {
      let lower = proposed.to_lower()
      let is_policy_ext = lower.has_suffix(".rego") ||
        lower.has_suffix(".yaml") ||
        lower.has_suffix(".yml") ||
        lower.has_suffix(".toml") ||
        lower.has_suffix("/index.md") ||
        lower == "index.md"
      if !is_policy_ext {
        return Err(
          "Proposed rule path '\{proposed}' must be a rule pack (.yaml/.yml), Rego policy (.rego), or config/index file.",
        )
      }
      if proposed == authorized {
        Ok(proposed)
      } else {
        Err(
          "Proposed path '\{proposed}' is outside the bound rule-pack target '\{authorized}'.",
        )
      }
    }
    _ =>
      Err(
        "Action '\{action_id}' does not authorize ReadOnly single-file proposal application.",
      )
  }
}

///|
/// One optional surrounding context section supplied to `pack_authoring_context`.
#derive(Eq, Debug)
pub(all) struct ContextSection {
  name : String
  content : String
}

///|
pub extend ContextSection with Eq::{not_equal, equal}

///|
pub extend ContextSection with @debug.Debug::{to_repr}

///|
/// Pure input to `pack_authoring_context`.
#derive(Eq, Debug)
pub(all) struct AuthoringContextInput {
  action_id : String
  target : @app.AgentActionTargetDto
  target_rel_path : String
  prompt : String
  /// Mandatory bound target excerpt (document, failing part, dictionary, or rule).
  required_content : String
  /// Optional surrounding sections ordered highest-priority first.
  optional_sections : ReadOnlyArray[ContextSection]
  /// Serialized UTF-8 byte cap for the assembled system context + prompt.
  budget_bytes : Int32
  /// Whether to attach the single-file `ReadOnly` proposal JSON Schema.
  include_proposal_schema : Bool
}

///|
pub extend AuthoringContextInput with Eq::{not_equal, equal}

///|
pub extend AuthoringContextInput with @debug.Debug::{to_repr}

///|
/// Assembled pure context packet ready for provider launch.
#derive(Eq, Debug)
pub(all) struct PackedAuthoringContext {
  system_context : String
  prompt : String
  output_schema : Json?
  used_bytes : Int32
  omitted_sections : ReadOnlyArray[String]
}

///|
pub extend PackedAuthoringContext with Eq::{not_equal, equal}

///|
pub extend PackedAuthoringContext with @debug.Debug::{to_repr}

///|
/// Raised when packing an authoring context packet fails deterministically.
#derive(Eq, Debug)
pub(all) suberror ContextPackError {
  UnsupportedAction(String)
  UnsupportedTargetForAction(action_id~ : String, target_kind~ : String)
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
    UnsupportedAction(id) => "Unknown agent authoring action '\{id}'."
    UnsupportedTargetForAction(action_id~, target_kind~) =>
      "Action '\{action_id}' does not support target kind '\{target_kind}'."
    ContextBudgetExceeded(required_bytes~, budget_bytes~) =>
      "Required authoring target exceeds UTF-8 context byte budget (\{required_bytes} bytes > \{budget_bytes} bytes)."
  }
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
///
/// - Required target content + prompt + action header are always included; if
///   they alone exceed `budget_bytes`, raises `ContextBudgetExceeded`
///   deterministically across all four targets.
/// - Optional surrounding sections are added in priority order; sections that
///   do not fit are dropped cleanly and named in `omitted_sections`.
pub fn pack_authoring_context(
  input : AuthoringContextInput,
) -> PackedAuthoringContext raise ContextPackError {
  guard find_builtin_agent_action(input.action_id) is Some(_) else {
    raise UnsupportedAction(input.action_id)
  }
  if !action_supports_target(input.action_id, input.target) {
    raise UnsupportedTargetForAction(
      action_id=input.action_id,
      target_kind=@debug.to_string(agent_action_target_kind(input.target)),
    )
  }
  let budget = if input.budget_bytes > 0 {
    input.budget_bytes
  } else {
    default_authoring_context_budget_bytes
  }
  let header = StringBuilder()
  header.write_string("Mission Control authoring action: \{input.action_id}\n")
  header.write_string("Authorized target path: \{input.target_rel_path}\n")
  if input.include_proposal_schema {
    header.write_string(
      "Return a single-file proposal JSON object with keys {\"path\", \"content\", \"summary\"} targeting only '\{input.target_rel_path}'.\n",
    )
  }
  header.write_string("\n--- REQUIRED TARGET ---\n")
  header.write_string(input.required_content)
  let base_system = header.to_string()
  let required_bytes = utf8_byte_len(base_system) + utf8_byte_len(input.prompt)
  if required_bytes > budget {
    raise ContextBudgetExceeded(required_bytes~, budget_bytes=budget)
  }
  let sys_sb = StringBuilder()
  sys_sb.write_string(base_system)
  let mut used = required_bytes
  let omitted : Array[String] = []
  for sec in input.optional_sections {
    let block = "\n\n--- \{sec.name} ---\n\{sec.content}"
    let block_bytes = utf8_byte_len(block)
    if used + block_bytes <= budget {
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
/// Extracted, bounded single-file proposal prior to domain verification.
#derive(Eq, Debug)
pub(all) struct ExtractedSingleFileProposal {
  path : String
  content : String
  summary : String
  content_digest : String
}

///|
pub extend ExtractedSingleFileProposal with Eq::{not_equal, equal}

///|
pub extend ExtractedSingleFileProposal with @debug.Debug::{to_repr}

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
  InvalidPath(String)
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
    InvalidPath(msg) => "Proposal path rejected: \{msg}"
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
///
/// Enforces:
/// - `<= 1 MiB` serialized UTF-8 payload cap
/// - `<= 16` JSON nesting depth
/// - single-file object (`{ path, content, summary }`), refusing multi-file
///   `files` / `edits` arrays
/// - non-empty content and lexically valid workspace-relative path
pub fn extract_single_file_proposal(
  structured_output : Json?,
  answer : String,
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
  let path = validate_authoring_relative_path(raw_path) catch {
    err => raise InvalidPath(err.message())
  }
  let content_digest = raw_byte_fingerprint(@utf8.encode(content))
  { path, content, summary, content_digest, }
}
