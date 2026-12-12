///|
/// Maximum number of unique candidate descriptors accepted in a trusted
/// `ModelCatalog`.
pub let max_catalog_candidates : Int32 = 256

///|
/// Maximum UTF-8 byte length permitted for an attached Rego policy source
/// (64 KiB).
pub let max_rego_source_bytes : Int32 = 65_536

///|
/// Hierarchy level in the five-level monotonic model policy stack.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum PolicyLevel {
  Workspace
  Workflow
  Stage
  Step
  Run
}

///|
/// Returns all five policy levels in evaluation order (`Workspace..Run`).
pub fn PolicyLevel::all() -> ReadOnlyArray[PolicyLevel] {
  [Workspace, Workflow, Stage, Step, Run]
}

///|
/// Returns the lowercase canonical label for this policy level.
pub fn PolicyLevel::label(self : PolicyLevel) -> String {
  match self {
    Workspace => "workspace"
    Workflow => "workflow"
    Stage => "stage"
    Step => "step"
    Run => "run"
  }
}

///|
pub impl Show for PolicyLevel with fn output(self, logger) {
  logger.write_string(self.label())
}

///|
/// Identifies the source responsible for blocking model selection.
#derive(Eq, Debug)
pub(all) enum BlockingSource {
  PolicyLevel(PolicyLevel)
  RuntimeAvailability
}

///|
pub impl Show for BlockingSource with fn output(self, logger) {
  match self {
    PolicyLevel(level) => logger.write_string("policy level `\{level}`")
    RuntimeAvailability => logger.write_string("runtime availability")
  }
}

///|
/// Raised when constructing a trusted `ModelCatalog` fails validation.
#derive(Eq, Debug)
pub(all) suberror CatalogError {
  /// The catalog exceeded the maximum candidate cap (`256`).
  CatalogTooLarge(max~ : Int32, actual~ : Int32)
  /// Two entries shared `(provider, id)` with conflicting `family` or `version`.
  ConflictingMetadata(
    provider~ : @agents_core.ProviderId,
    id~ : @agents_core.ModelName,
  )
}

///|
pub impl Show for CatalogError with fn output(self, logger) {
  match self {
    CatalogTooLarge(max~, actual~) =>
      logger.write_string(
        "model catalog has \{actual} unique candidates, exceeding maximum of \{max}",
      )
    ConflictingMetadata(provider~, id~) =>
      logger.write_string(
        "conflicting model catalog metadata for (\{provider}, \{id})",
      )
  }
}

///|
/// Raised when parsing or constructing a model policy value fails.
#derive(Eq, Debug)
pub(all) suberror ModelPolicyError {
  /// An identifier token was empty, whitespace-padded, contained control
  /// characters, or exceeded its maximum length.
  InvalidIdentifier(field~ : String, input~ : String, reason~ : String)
  /// A `default` selector contained wildcards, `family`/`version` keys, or an
  /// invalid `(provider, id)` pair.
  InvalidDefaultSelector(input~ : String, reason~ : String)
  /// A matcher mapping had none of `provider`, `family`, `version`, or `id`.
  EmptyMatcher(line~ : Int32?)
  /// A matcher field was empty or had a non-string value.
  InvalidMatcherField(field~ : String, line~ : Int32?, reason~ : String)
  /// A glob pattern failed syntax or hard compilation limits.
  InvalidGlobPattern(
    field~ : String,
    pattern~ : String,
    cause~ : @pattern.PatternError,
  )
  /// A Rego source exceeded the 64 KiB size cap.
  RegoSourceTooLarge(max_bytes~ : Int32, actual_bytes~ : Int32)
  /// A Rego policy failed syntax, entrypoint, or compilation checks.
  InvalidRegoPolicy(message~ : String)
  /// YAML text failed syntax parsing or structural constraints.
  YamlSyntaxError(line~ : Int32, message~ : String)
  /// A YAML mapping contained an unknown key.
  UnknownYamlKey(key~ : String, line~ : Int32)
  /// A YAML mapping contained a duplicate key.
  DuplicateYamlKey(key~ : String, line~ : Int32)
  /// A YAML field had an unexpected node type or invalid value.
  InvalidYamlField(field~ : String, line~ : Int32, message~ : String)
}

///|
pub impl Show for ModelPolicyError with fn output(self, logger) {
  match self {
    InvalidIdentifier(field~, input~, reason~) =>
      logger.write_string("invalid `\{field}` value `\{input}`: \{reason}")
    InvalidDefaultSelector(input~, reason~) =>
      logger.write_string("invalid default selector `\{input}`: \{reason}")
    EmptyMatcher(line~) =>
      match line {
        Some(ln) =>
          logger.write_string(
            "line \{ln}: matcher requires at least one of provider, family, version, or id",
          )
        None =>
          logger.write_string(
            "matcher requires at least one of provider, family, version, or id",
          )
      }
    InvalidMatcherField(field~, line~, reason~) =>
      match line {
        Some(ln) =>
          logger.write_string(
            "line \{ln}: invalid matcher field `\{field}`: \{reason}",
          )
        None =>
          logger.write_string("invalid matcher field `\{field}`: \{reason}")
      }
    InvalidGlobPattern(field~, pattern~, cause~) =>
      logger.write_string(
        "invalid glob pattern for `\{field}` (`\{pattern}`): \{cause}",
      )
    RegoSourceTooLarge(max_bytes~, actual_bytes~) =>
      logger.write_string(
        "Rego source size \{actual_bytes} bytes exceeds limit of \{max_bytes} bytes",
      )
    InvalidRegoPolicy(message~) =>
      logger.write_string("invalid Rego model policy: \{message}")
    YamlSyntaxError(line~, message~) =>
      logger.write_string("line \{line}: YAML syntax error: \{message}")
    UnknownYamlKey(key~, line~) =>
      logger.write_string("line \{line}: unknown YAML key `\{key}`")
    DuplicateYamlKey(key~, line~) =>
      logger.write_string("line \{line}: duplicate YAML key `\{key}`")
    InvalidYamlField(field~, line~, message~) =>
      logger.write_string("line \{line}: invalid field `\{field}`: \{message}")
  }
}

///|
/// Raised when `check_narrowing_compatible` or `EffectiveCeiling` evaluation
/// detects a widening update, invalid default, or fail-closed narrowing error.
#derive(Eq, Debug)
pub(all) suberror WideningError {
  /// The candidate layer attempted to allow or select a model excluded by an
  /// ancestor ceiling.
  ExcludedModelReallowed(descriptor~ : @agents_core.ModelDescriptor)
  /// The candidate layer targeted a catalog model outside an active ancestor
  /// allowlist.
  OutsideHigherAllowlist(descriptor~ : @agents_core.ModelDescriptor)
  /// The candidate layer's `default` was absent from the catalog, outside its
  /// own allowlist, or excluded by its own rules.
  InvalidDefault(selector~ : ExactModelSelector, reason~ : String)
  /// Evaluating a cross-step relation or strict Rego rule failed closed
  /// (missing prior step, built-in error, invalid output shape, or budget
  /// exhaustion).
  EvaluationBlocked(reason~ : BlockReason)
}

///|
pub impl Show for WideningError with fn output(self, logger) {
  match self {
    ExcludedModelReallowed(descriptor~) =>
      logger.write_string(
        "cannot re-allow excluded model \{descriptor.provider()}/\{descriptor.id()}",
      )
    OutsideHigherAllowlist(descriptor~) =>
      logger.write_string(
        "model \{descriptor.provider()}/\{descriptor.id()} is outside higher allowlist",
      )
    InvalidDefault(selector~, reason~) =>
      logger.write_string("invalid default \{selector}: \{reason}")
    EvaluationBlocked(reason~) =>
      logger.write_string("policy narrowing blocked: \{Repr(reason)}")
  }
}

///|
fn has_control_char(text : String) -> Bool {
  for ch in text {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7F {
      return true
    }
  }
  false
}

///|
fn validate_token(
  field : String,
  input : String,
  max_length : Int32,
) -> String raise ModelPolicyError {
  if input.is_empty() {
    raise InvalidIdentifier(field~, input~, reason="must not be empty")
  }
  if input.trim().length() != input.length() {
    raise InvalidIdentifier(
      field~,
      input~,
      reason="must not have surrounding whitespace",
    )
  }
  if has_control_char(input) {
    raise InvalidIdentifier(
      field~,
      input~,
      reason="must not contain control characters",
    )
  }
  if input.length() > max_length {
    raise InvalidIdentifier(
      field~,
      input~,
      reason="length \{input.length()} exceeds maximum of \{max_length}",
    )
  }
  input
}

///|
fn utf8_byte_length(text : String) -> Int32 {
  let mut bytes = 0
  for ch in text {
    let cp = ch.to_int()
    if cp <= 0x7F {
      bytes += 1
    } else if cp <= 0x7FF {
      bytes += 2
    } else if cp <= 0xFFFF {
      bytes += 3
    } else {
      bytes += 4
    }
  }
  bytes
}

///|
fn contains_glob_wildcard(text : String) -> Bool {
  for ch in text {
    match ch {
      '*' | '?' | '[' | '{' => return true
      _ => ()
    }
  }
  false
}

///|
/// Validated provenance identifier for a single policy layer (for example a
/// workspace id, nested workflow id, stage id, step id, or run id).
#derive(Eq, Compare, Hash, Debug)
pub struct LayerId {
  priv value : String
}

///|
/// Constructs a validated `LayerId`.
pub fn LayerId::LayerId(input : String) -> LayerId raise ModelPolicyError {
  { value: validate_token("layer_id", input, 128), }
}

///|
/// Returns the canonical layer identifier text.
pub fn LayerId::as_string(self : LayerId) -> String {
  self.value
}

///|
pub impl Show for LayerId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated identifier for a workflow, stage, step, or run in
/// `ResolutionContext`.
#derive(Eq, Compare, Hash, Debug)
pub struct ScopeId {
  priv value : String
}

///|
/// Constructs a validated `ScopeId`.
pub fn ScopeId::ScopeId(input : String) -> ScopeId raise ModelPolicyError {
  { value: validate_token("scope_id", input, 128), }
}

///|
/// Returns the canonical scope identifier text.
pub fn ScopeId::as_string(self : ScopeId) -> String {
  self.value
}

///|
pub impl Show for ScopeId with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated reference to a prior workflow stage or step used by
/// `different-family-from` and `different-model-from`.
#derive(Eq, Compare, Hash, Debug)
pub struct StepReference {
  priv value : String
}

///|
/// Constructs a validated `StepReference`.
pub fn StepReference::StepReference(
  input : String,
) -> StepReference raise ModelPolicyError {
  { value: validate_token("step_reference", input, 128), }
}

///|
/// Returns the canonical referenced stage or step name.
pub fn StepReference::as_string(self : StepReference) -> String {
  self.value
}

///|
pub impl Show for StepReference with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Unambiguous exact `(provider, id)` selector required for `default` policy
/// declarations. Rejects wildcard characters (`*`, `?`, `[`, `{`).
#derive(Eq, Compare, Hash, Debug)
pub struct ExactModelSelector {
  priv provider : @agents_core.ProviderId
  priv id : @agents_core.ModelName
}

///|
/// Constructs a validated `ExactModelSelector` from a `ProviderId` and exact
/// `ModelName`, rejecting wildcard characters.
pub fn ExactModelSelector::ExactModelSelector(
  provider~ : @agents_core.ProviderId,
  id~ : @agents_core.ModelName,
) -> ExactModelSelector raise ModelPolicyError {
  let id_str = id.as_string()
  if contains_glob_wildcard(id_str) {
    raise InvalidDefaultSelector(
      input="\{provider}/\{id_str}",
      reason="default requires an exact (provider, id) selector without wildcards",
    )
  }
  { provider, id, }
}

///|
/// Parses `"<provider>/<id>"` shorthand into a validated `ExactModelSelector`.
pub fn ExactModelSelector::parse_shorthand(
  input : String,
) -> ExactModelSelector raise ModelPolicyError {
  if contains_glob_wildcard(input) {
    raise InvalidDefaultSelector(
      input~,
      reason="default requires an exact (provider, id) selector without wildcards",
    )
  }
  guard input.find("/") is Some(slash) else {
    raise InvalidDefaultSelector(
      input~,
      reason="expected `<provider>/<id>` shorthand or `{ provider, id }` mapping",
    )
  }
  let provider_raw = input[:slash].to_owned()
  let id_raw = input[slash + 1:].to_owned()
  if provider_raw.is_empty() || id_raw.is_empty() {
    raise InvalidDefaultSelector(
      input~,
      reason="default requires non-empty provider and id",
    )
  }
  let provider = @agents_core.ProviderId(provider_raw) catch {
    err =>
      raise InvalidDefaultSelector(
        input~,
        reason="invalid provider: \{Repr(err)}",
      )
  }
  let id = @agents_core.ModelName(id_raw) catch {
    err =>
      raise InvalidDefaultSelector(input~, reason="invalid id: \{Repr(err)}")
  }
  ExactModelSelector(provider~, id~)
}

///|
/// Returns the exact provider identifier.
pub fn ExactModelSelector::provider(
  self : ExactModelSelector,
) -> @agents_core.ProviderId {
  self.provider
}

///|
/// Returns the exact model identifier.
pub fn ExactModelSelector::id(
  self : ExactModelSelector,
) -> @agents_core.ModelName {
  self.id
}

///|
/// Reports whether `descriptor` has the exact `(provider, id)` targeted by
/// this selector.
pub fn ExactModelSelector::matches(
  self : ExactModelSelector,
  descriptor : @agents_core.ModelDescriptor,
) -> Bool {
  descriptor.provider() == self.provider && descriptor.id() == self.id
}

///|
pub impl Show for ExactModelSelector with fn output(self, logger) {
  logger.write_string("\{self.provider}/\{self.id}")
}

///|
/// Immutable compiled glob matcher over one or more fields (`provider`,
/// `family`, `version`, `id`) of a `ModelDescriptor`.
#derive(Eq, Debug)
pub struct ModelMatcher {
  priv provider : @pattern.GlobPattern?
  priv family : @pattern.GlobPattern?
  priv version : @pattern.GlobPattern?
  priv id : @pattern.GlobPattern?
}

///|
fn compile_matcher_field(
  field : String,
  raw : String?,
  line : Int32?,
) -> @pattern.GlobPattern? raise ModelPolicyError {
  match raw {
    None => None
    Some(text) => {
      if text.is_empty() {
        raise InvalidMatcherField(
          field~,
          line~,
          reason="glob pattern must not be empty",
        )
      }
      let compiled = @pattern.GlobPattern::compile(
        text,
        delimiters=[],
        limits=@pattern.PatternLimits::default(),
      ) catch {
        cause => raise InvalidGlobPattern(field~, pattern=text, cause~)
      }
      Some(compiled)
    }
  }
}

///|
/// Constructs a validated `ModelMatcher` compiling each specified field with
/// the shared bounded linear-time glob engine (`delimiters = []`,
/// `PatternLimits::default()`).
pub fn ModelMatcher::ModelMatcher(
  provider? : String,
  family? : String,
  version? : String,
  id? : String,
) -> ModelMatcher raise ModelPolicyError {
  if provider is None && family is None && version is None && id is None {
    raise EmptyMatcher(line=None)
  }
  {
    provider: compile_matcher_field("provider", provider, None),
    family: compile_matcher_field("family", family, None),
    version: compile_matcher_field("version", version, None),
    id: compile_matcher_field("id", id, None),
  }
}

///|
fn make_matcher_at_line(
  provider : String?,
  family : String?,
  version : String?,
  id : String?,
  line : Int32,
) -> ModelMatcher raise ModelPolicyError {
  if provider is None && family is None && version is None && id is None {
    raise EmptyMatcher(line=Some(line))
  }
  {
    provider: compile_matcher_field("provider", provider, Some(line)),
    family: compile_matcher_field("family", family, Some(line)),
    version: compile_matcher_field("version", version, Some(line)),
    id: compile_matcher_field("id", id, Some(line)),
  }
}

///|
/// Returns the compiled `provider` glob pattern, if specified.
pub fn ModelMatcher::provider_pattern(
  self : ModelMatcher,
) -> @pattern.GlobPattern? {
  self.provider
}

///|
/// Returns the compiled `family` glob pattern, if specified.
pub fn ModelMatcher::family_pattern(
  self : ModelMatcher,
) -> @pattern.GlobPattern? {
  self.family
}

///|
/// Returns the compiled `version` glob pattern, if specified.
pub fn ModelMatcher::version_pattern(
  self : ModelMatcher,
) -> @pattern.GlobPattern? {
  self.version
}

///|
/// Returns the compiled `id` glob pattern, if specified.
pub fn ModelMatcher::id_pattern(self : ModelMatcher) -> @pattern.GlobPattern? {
  self.id
}

///|
/// Formats a compact human-readable description of this matcher for audit traces.
pub fn ModelMatcher::describe(self : ModelMatcher) -> String {
  let parts : Array[String] = []
  if self.provider is Some(p) {
    parts.push("provider=\{p.source()}")
  }
  if self.family is Some(f) {
    parts.push("family=\{f.source()}")
  }
  if self.version is Some(v) {
    parts.push("version=\{v.source()}")
  }
  if self.id is Some(i) {
    parts.push("id=\{i.source()}")
  }
  "{" + parts.join(", ") + "}"
}

///|
/// Evaluates this matcher under `allow` semantics: every specified field must
/// match, and constraining `family` or `version` evaluates to `false` when the
/// candidate has `None` metadata.
pub fn ModelMatcher::matches_allow(
  self : ModelMatcher,
  descriptor : @agents_core.ModelDescriptor,
) -> Bool {
  if self.provider is Some(g) && !g.matches(descriptor.provider().as_string()) {
    return false
  }
  if self.id is Some(g) && !g.matches(descriptor.id().as_string()) {
    return false
  }
  if self.family is Some(g) {
    match descriptor.family() {
      Some(f) => if !g.matches(f.as_string()) { return false }
      None => return false
    }
  }
  if self.version is Some(g) {
    match descriptor.version() {
      Some(v) => if !g.matches(v.as_string()) { return false }
      None => return false
    }
  }
  true
}

///|
/// Evaluates this matcher under fail-closed `exclude` semantics: `provider`
/// and `id` match normally, while if `family` or `version` is specified and
/// the candidate has `None` metadata, that field is treated as matching so the
/// candidate is excluded fail-closed rather than bypassing the exclusion.
pub fn ModelMatcher::matches_exclude(
  self : ModelMatcher,
  descriptor : @agents_core.ModelDescriptor,
) -> Bool {
  if self.provider is Some(g) && !g.matches(descriptor.provider().as_string()) {
    return false
  }
  if self.id is Some(g) && !g.matches(descriptor.id().as_string()) {
    return false
  }
  if self.family is Some(g) {
    match descriptor.family() {
      Some(f) => if !g.matches(f.as_string()) { return false }
      None => ()
    }
  }
  if self.version is Some(g) {
    match descriptor.version() {
      Some(v) => if !g.matches(v.as_string()) { return false }
      None => ()
    }
  }
  true
}

///|
/// Validated canonical catalog of trusted `ModelDescriptor` candidates.
///
/// Enforces at most `256` unique `(provider, id)` entries, rejects duplicate
/// `(provider, id)` entries with conflicting `family` or `version` metadata,
/// deduplicates identical entries, and stores entries in canonical sorted
/// `(provider, id)` order.
#derive(Eq, Debug)
pub struct ModelCatalog {
  priv entries : ReadOnlyArray[@agents_core.ModelDescriptor]
}

///|
fn descriptor_key(
  descriptor : @agents_core.ModelDescriptor,
) -> (String, String) {
  (descriptor.provider().as_string(), descriptor.id().as_string())
}

///|
fn lexical_compare(a : String, b : String) -> Int32 {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i in 0..<min_len {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca != cb {
      return ca - cb
    }
  }
  len_a - len_b
}

///|
/// Constructs a validated canonical `ModelCatalog`.
pub fn ModelCatalog::ModelCatalog(
  descriptors : ArrayView[@agents_core.ModelDescriptor],
) -> ModelCatalog raise CatalogError {
  let seen : Map[(String, String), @agents_core.ModelDescriptor] = Map([])
  let unique : Array[@agents_core.ModelDescriptor] = []
  for desc in descriptors {
    let key = descriptor_key(desc)
    match seen.get(key) {
      Some(existing) =>
        if existing.family() != desc.family() ||
          existing.version() != desc.version() {
          raise ConflictingMetadata(provider=desc.provider(), id=desc.id())
        }
      None => {
        seen[key] = desc
        unique.push(desc)
      }
    }
  }
  if unique.length() > max_catalog_candidates {
    raise CatalogTooLarge(max=max_catalog_candidates, actual=unique.length())
  }
  unique.sort_by((a, b) => {
    let p_cmp = lexical_compare(
      a.provider().as_string(),
      b.provider().as_string(),
    )
    if p_cmp != 0 {
      p_cmp
    } else {
      lexical_compare(a.id().as_string(), b.id().as_string())
    }
  })
  { entries: ReadOnlyArray::from_array(unique), }
}

///|
/// Returns all canonical catalog entries in sorted `(provider, id)` order.
pub fn ModelCatalog::entries(
  self : ModelCatalog,
) -> ReadOnlyArray[@agents_core.ModelDescriptor] {
  self.entries
}

///|
/// Returns the number of unique candidates in this catalog.
pub fn ModelCatalog::length(self : ModelCatalog) -> Int32 {
  self.entries.length()
}

///|
/// Reports whether this catalog contains zero candidates.
pub fn ModelCatalog::is_empty(self : ModelCatalog) -> Bool {
  self.entries.is_empty()
}

///|
/// Looks up a descriptor matching `selector` `(provider, id)`.
pub fn ModelCatalog::find(
  self : ModelCatalog,
  selector : ExactModelSelector,
) -> @agents_core.ModelDescriptor? {
  for desc in self.entries {
    if selector.matches(desc) {
      return Some(desc)
    }
  }
  None
}

///|
/// Reports whether `(provider, id)` exists in this catalog.
pub fn ModelCatalog::contains_key(
  self : ModelCatalog,
  provider : @agents_core.ProviderId,
  id : @agents_core.ModelName,
) -> Bool {
  for desc in self.entries {
    if desc.provider() == provider && desc.id() == id {
      return true
    }
  }
  false
}

///|
/// Records a model descriptor previously selected by an earlier stage or step.
#derive(Eq, Debug)
pub struct PriorStepSelection {
  priv reference : StepReference
  priv descriptor : @agents_core.ModelDescriptor
}

///|
/// Constructs a `PriorStepSelection`.
pub fn PriorStepSelection::PriorStepSelection(
  reference~ : StepReference,
  descriptor~ : @agents_core.ModelDescriptor,
) -> PriorStepSelection {
  { reference, descriptor, }
}

///|
/// Returns the referenced stage or step name.
pub fn PriorStepSelection::reference(
  self : PriorStepSelection,
) -> StepReference {
  self.reference
}

///|
/// Returns the model descriptor selected by the prior step.
pub fn PriorStepSelection::descriptor(
  self : PriorStepSelection,
) -> @agents_core.ModelDescriptor {
  self.descriptor
}

///|
/// Execution context attached to a resolution request and audit record,
/// independent of `okf/workflow-packs` data structures.
#derive(Eq, Debug)
pub struct ResolutionContext {
  priv workflow_id : ScopeId?
  priv stage_id : ScopeId?
  priv step_id : ScopeId?
  priv run_id : ScopeId?
}

///|
/// Constructs a `ResolutionContext`.
pub fn ResolutionContext::ResolutionContext(
  workflow_id? : ScopeId,
  stage_id? : ScopeId,
  step_id? : ScopeId,
  run_id? : ScopeId,
) -> ResolutionContext {
  { workflow_id, stage_id, step_id, run_id, }
}

///|
/// Returns the workflow identifier, if any.
pub fn ResolutionContext::workflow_id(self : ResolutionContext) -> ScopeId? {
  self.workflow_id
}

///|
/// Returns the stage identifier, if any.
pub fn ResolutionContext::stage_id(self : ResolutionContext) -> ScopeId? {
  self.stage_id
}

///|
/// Returns the step identifier, if any.
pub fn ResolutionContext::step_id(self : ResolutionContext) -> ScopeId? {
  self.step_id
}

///|
/// Returns the run identifier, if any.
pub fn ResolutionContext::run_id(self : ResolutionContext) -> ScopeId? {
  self.run_id
}
