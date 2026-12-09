///|
/// Capability-tiered mutation policy for an enlisted agent session.
#derive(Compare, Eq, Hash, Debug)
pub(all) enum MutationPolicy {
  ReadOnly
  WorkspaceWrite
  IsolatedWorktree
}

///|
/// Default safe mutation policy (`ReadOnly`).
pub fn MutationPolicy::default() -> MutationPolicy {
  ReadOnly
}

///|
/// Returns the canonical policy order rank (`ReadOnly` < `WorkspaceWrite` <
/// `IsolatedWorktree`).
pub fn MutationPolicy::rank(self : MutationPolicy) -> Int32 {
  match self {
    ReadOnly => 0
    WorkspaceWrite => 1
    IsolatedWorktree => 2
  }
}

///|
/// Returns true when `self` does not exceed the trusted `ceiling`.
pub fn MutationPolicy::is_within_ceiling(
  self : MutationPolicy,
  ceiling : MutationPolicy,
) -> Bool {
  self.rank() <= ceiling.rank()
}

///|
/// Advertised streaming granularity for an agent provider dialect.
#derive(Eq, Hash, Debug)
pub(all) enum StreamGranularity {
  TokenDeltas
  ItemUpdates
  CompletedOnly
}

///|
/// Transport category for an agent provider.
#derive(Eq, Hash, Debug)
pub(all) enum ProviderTransport {
  LocalCli
  LocalServer
  RemoteApi
  Custom(String)
}

///|
/// Immutable declaration of an agent provider's capabilities.
#derive(Eq, Debug)
pub struct CapabilitySet {
  priv stream_granularity : StreamGranularity
  priv can_resume : Bool
  priv structured_output : Bool
  priv allowed_mutations : ReadOnlyArray[MutationPolicy]
  priv transport : ProviderTransport
}

///|
/// Constructs an immutable `CapabilitySet`, deduplicating `allowed_mutations`
/// in declaration order.
pub fn CapabilitySet::CapabilitySet(
  stream_granularity~ : StreamGranularity,
  can_resume~ : Bool,
  structured_output~ : Bool,
  allowed_mutations~ : ReadOnlyArray[MutationPolicy],
  transport~ : ProviderTransport,
) -> CapabilitySet {
  let unique : Array[MutationPolicy] = []
  for policy in allowed_mutations {
    if !unique.contains(policy) {
      unique.push(policy)
    }
  }
  {
    stream_granularity,
    can_resume,
    structured_output,
    allowed_mutations: ReadOnlyArray::from_array(unique),
    transport,
  }
}

///|
/// Returns the advertised streaming granularity.
pub fn CapabilitySet::stream_granularity(
  self : CapabilitySet,
) -> StreamGranularity {
  self.stream_granularity
}

///|
/// Returns true when the provider supports multi-turn session resumption.
pub fn CapabilitySet::supports_resume(self : CapabilitySet) -> Bool {
  self.can_resume
}

///|
/// Returns true when the provider supports structured JSON output schemas.
pub fn CapabilitySet::supports_structured_output(self : CapabilitySet) -> Bool {
  self.structured_output
}

///|
/// Returns the provider's declared mutation policies.
pub fn CapabilitySet::allowed_mutations(
  self : CapabilitySet,
) -> ReadOnlyArray[MutationPolicy] {
  self.allowed_mutations
}

///|
/// Returns true when `policy` is declared by this capability set.
pub fn CapabilitySet::supports_mutation(
  self : CapabilitySet,
  policy : MutationPolicy,
) -> Bool {
  self.allowed_mutations.contains(policy)
}

///|
/// Intersects this capability set's allowed mutations with a trusted policy
/// ceiling.
pub fn CapabilitySet::effective_allowed_mutations(
  self : CapabilitySet,
  ceiling : MutationPolicy,
) -> ReadOnlyArray[MutationPolicy] {
  let out : Array[MutationPolicy] = []
  for policy in self.allowed_mutations {
    if policy.is_within_ceiling(ceiling) {
      out.push(policy)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the provider transport category.
pub fn CapabilitySet::transport(self : CapabilitySet) -> ProviderTransport {
  self.transport
}

///|
/// Closed lifecycle status for tool execution activity reported by a provider.
#derive(Eq, Hash, Debug)
pub(all) enum ToolActivityStatus {
  Started
  Invoked
  InProgress
  Updated
  Completed
  Failed
}

///|
/// Metadata describing one registered agent provider.
#derive(Eq, Debug)
pub struct ProviderDescriptor {
  priv id : ProviderId
  priv display_name : String
  priv capabilities : CapabilitySet
}

///|
/// Constructs a validated `ProviderDescriptor`.
pub fn ProviderDescriptor::ProviderDescriptor(
  id~ : ProviderId,
  display_name~ : String,
  capabilities~ : CapabilitySet,
) -> ProviderDescriptor raise IdentifierError {
  let clean_name = validate_non_empty_token("display_name", display_name, 128)
  { id, display_name: clean_name, capabilities, }
}

///|
/// Returns the provider identifier.
pub fn ProviderDescriptor::id(self : ProviderDescriptor) -> ProviderId {
  self.id
}

///|
/// Returns the human-readable provider name.
pub fn ProviderDescriptor::display_name(self : ProviderDescriptor) -> String {
  self.display_name
}

///|
/// Returns the provider's declared capabilities.
pub fn ProviderDescriptor::capabilities(
  self : ProviderDescriptor,
) -> CapabilitySet {
  self.capabilities
}

///|
/// Scope of token counters emitted by a provider dialect.
#derive(Eq, Hash, Debug)
pub(all) enum UsageReportScope {
  /// Counters already represent only the current turn.
  TurnDelta
  /// Counters represent cumulative session totals across resumed turns.
  CumulativeSessionSnapshot
}

///|
/// Typed notice explaining why usage accounting was reset or approximated.
#derive(Eq, Hash, Debug)
pub(all) enum UsageNote {
  /// Provider cumulative counter dropped below the prior committed baseline.
  BaselineReset
  /// Exact decimal cost arithmetic exceeded the configured precision limit.
  DecimalPrecisionExceeded
  /// Free-text provider-supplied accounting note.
  ProviderNote(String)
}

///|
/// Raised when constructing an invalid `Usage` value.
#derive(Eq, Debug)
pub(all) suberror UsageError {
  NegativeTokens(field~ : String, value~ : Int64)
  CachedExceedsInput(cached~ : Int64, input~ : Int64)
  NegativeCost(cost~ : @numerics.Decimal)
}

///|
/// Owned token and exact decimal cost accounting for a turn or session.
#derive(Eq, Debug)
pub struct Usage {
  priv input_tokens : Int64
  priv cached_input_tokens : Int64
  priv output_tokens : Int64
  priv cost_usd : @numerics.Decimal?
  priv scope : UsageReportScope
  priv note : UsageNote?
}

///|
/// Constructs a validated `Usage` record.
pub fn Usage::Usage(
  input_tokens~ : Int64,
  cached_input_tokens~ : Int64 = 0L,
  output_tokens~ : Int64,
  cost_usd~ : @numerics.Decimal? = None,
  scope~ : UsageReportScope = TurnDelta,
  note~ : UsageNote? = None,
) -> Usage raise UsageError {
  if input_tokens < 0L {
    raise NegativeTokens(field="input_tokens", value=input_tokens)
  }
  if cached_input_tokens < 0L {
    raise NegativeTokens(field="cached_input_tokens", value=cached_input_tokens)
  }
  if output_tokens < 0L {
    raise NegativeTokens(field="output_tokens", value=output_tokens)
  }
  if cached_input_tokens > input_tokens {
    raise CachedExceedsInput(cached=cached_input_tokens, input=input_tokens)
  }
  if cost_usd is Some(cost) && cost.is_negative() {
    raise NegativeCost(cost~)
  }
  { input_tokens, cached_input_tokens, output_tokens, cost_usd, scope, note, }
}

///|
/// Zero token and cost usage (`TurnDelta` scope).
pub fn Usage::zero() -> Usage {
  {
    input_tokens: 0L,
    cached_input_tokens: 0L,
    output_tokens: 0L,
    cost_usd: None,
    scope: TurnDelta,
    note: None,
  }
}

///|
/// Returns input tokens (including cached input tokens).
pub fn Usage::input_tokens(self : Usage) -> Int64 {
  self.input_tokens
}

///|
/// Returns cached input tokens (always `<= input_tokens`).
pub fn Usage::cached_input_tokens(self : Usage) -> Int64 {
  self.cached_input_tokens
}

///|
/// Returns output tokens.
pub fn Usage::output_tokens(self : Usage) -> Int64 {
  self.output_tokens
}

///|
/// Returns exact decimal USD cost when reported by the provider.
pub fn Usage::cost_usd(self : Usage) -> @numerics.Decimal? {
  self.cost_usd
}

///|
/// Returns the provider reporting scope.
pub fn Usage::scope(self : Usage) -> UsageReportScope {
  self.scope
}

///|
/// Returns any typed accounting notice recorded on this usage value.
pub fn Usage::note(self : Usage) -> UsageNote? {
  self.note
}

///|
/// Adds two turn-delta `Usage` values without losing exact decimal precision.
pub fn Usage::add(self : Usage, other : Usage) -> Usage {
  let mut overflow_note : UsageNote? = None
  let cost = match (self.cost_usd, other.cost_usd) {
    (Some(a), Some(b)) =>
      Some(a.add(b)) catch {
        _ => {
          overflow_note = Some(DecimalPrecisionExceeded)
          None
        }
      }
    (Some(a), None) => Some(a)
    (None, Some(b)) => Some(b)
    (None, None) => None
  }
  let merged_note = match (overflow_note, self.note, other.note) {
    (Some(n), _, _) => Some(n)
    (None, Some(n), _) => Some(n)
    (None, None, Some(n)) => Some(n)
    (None, None, None) => None
  }
  {
    input_tokens: self.input_tokens + other.input_tokens,
    cached_input_tokens: self.cached_input_tokens + other.cached_input_tokens,
    output_tokens: self.output_tokens + other.output_tokens,
    cost_usd: cost,
    scope: TurnDelta,
    note: merged_note,
  }
}

///|
/// Normalizes a provider-reported `Usage` against an optional prior cumulative
/// snapshot baseline, returning `(normalized_turn_delta, new_baseline, baseline_reset)`.
pub fn Usage::normalize_against_baseline(
  self : Usage,
  previous_baseline : Usage?,
) -> (Usage, Usage?, Bool) {
  match self.scope {
    TurnDelta => (self, previous_baseline, false)
    CumulativeSessionSnapshot =>
      match previous_baseline {
        None => {
          let delta : Usage = {
            input_tokens: self.input_tokens,
            cached_input_tokens: self.cached_input_tokens,
            output_tokens: self.output_tokens,
            cost_usd: self.cost_usd,
            scope: TurnDelta,
            note: self.note,
          }
          (delta, Some(self), false)
        }
        Some(prev) => {
          let mut cost_regressed = false
          let mut precision_overflow = false
          let computed_cost : @numerics.Decimal? = match
            (self.cost_usd, prev.cost_usd) {
            (Some(cur), Some(old)) =>
              try {
                let d = cur.sub(old)
                if d.is_negative() {
                  cost_regressed = true
                  None
                } else {
                  Some(d)
                }
              } catch {
                _ => {
                  precision_overflow = true
                  None
                }
              }
            (Some(cur), None) => Some(cur)
            (None, _) => None
          }
          if self.input_tokens < prev.input_tokens ||
            self.output_tokens < prev.output_tokens ||
            self.cached_input_tokens < prev.cached_input_tokens ||
            cost_regressed {
            // Provider cumulative counter dropped (for example compaction or reset).
            // Record a typed BaselineReset notice rather than negative deltas.
            let delta : Usage = {
              input_tokens: self.input_tokens,
              cached_input_tokens: self.cached_input_tokens,
              output_tokens: self.output_tokens,
              cost_usd: self.cost_usd,
              scope: TurnDelta,
              note: Some(BaselineReset),
            }
            (delta, Some(self), true)
          } else {
            let input_delta = self.input_tokens - prev.input_tokens
            let raw_cached_delta = self.cached_input_tokens -
              prev.cached_input_tokens
            let cached_delta = if raw_cached_delta > input_delta {
              input_delta
            } else {
              raw_cached_delta
            }
            let output_delta = self.output_tokens - prev.output_tokens
            let delta_note = if precision_overflow {
              Some(DecimalPrecisionExceeded)
            } else {
              self.note
            }
            let delta : Usage = {
              input_tokens: input_delta,
              cached_input_tokens: cached_delta,
              output_tokens: output_delta,
              cost_usd: computed_cost,
              scope: TurnDelta,
              note: delta_note,
            }
            (delta, Some(self), false)
          }
        }
      }
  }
}

///|
/// Typed Mission Control entity reference bound to an agent session or action.
/// Workspace identifiers and paths are stored verbatim as supplied by the
/// Mission Control workspace registry; `occurrence_index` is validated non-negative.
#derive(Eq, Hash, Debug)
pub(all) enum SubjectRef {
  Workspace(workspace_id~ : String)
  DocumentPath(workspace_id~ : String, path~ : String)
  ResourceId(workspace_id~ : String, resource_id~ : String)
  PartRange(workspace_id~ : String, path~ : String, part_id~ : String)
  FindingRef(
    workspace_id~ : String,
    document_path~ : String,
    document_fingerprint~ : String,
    rule_id~ : String,
    part_id_or_ordinal~ : String,
    occurrence_index~ : NonNegCount,
  )
  DictionaryTarget(workspace_id~ : String, graph_id~ : String?)
  RulePackTarget(workspace_id~ : String, pack_path~ : String)
}

///|
/// Replayable admission state for a `ReadOnly` proposal.
#derive(Eq, Hash, Debug)
pub(all) enum ProposalAdmissionState {
  PendingVerification
  Eligible
  BlockedByVerification(String)
  Applying
  Applied
  Stale
  Superseded
}

///|
/// Overall status of a post-turn domain verification report.
#derive(Eq, Hash, Debug)
pub(all) enum VerificationStatus {
  Passed
  PassedWithWarnings
  Failed
}

///|
/// Domain validator that produced a verification check.
#derive(Eq, Hash, Debug)
pub(all) enum VerificationDomain {
  Okf
  Ears
  Rdf
  Rego
  Rubric
}

///|
/// One check entry inside a `VerificationReport`. `message` is unconstrained
/// human-readable diagnostic text.
#derive(Eq, Debug)
pub struct VerificationCheck {
  priv id : String
  priv domain : VerificationDomain
  priv status : VerificationStatus
  priv message : String
  priv path : String?
}

///|
/// Constructs a validated `VerificationCheck`.
pub fn VerificationCheck::VerificationCheck(
  id~ : String,
  domain~ : VerificationDomain,
  status~ : VerificationStatus,
  message~ : String,
  path~ : String? = None,
) -> VerificationCheck raise IdentifierError {
  let clean_id = validate_non_empty_token("check_id", id, 128)
  { id: clean_id, domain, status, message, path, }
}

///|
/// Returns the check identifier.
pub fn VerificationCheck::id(self : VerificationCheck) -> String {
  self.id
}

///|
/// Returns the verification domain that produced this check.
pub fn VerificationCheck::domain(
  self : VerificationCheck,
) -> VerificationDomain {
  self.domain
}

///|
/// Returns the outcome status of this check.
pub fn VerificationCheck::status(
  self : VerificationCheck,
) -> VerificationStatus {
  self.status
}

///|
/// Returns the human-readable diagnostic message for this check.
pub fn VerificationCheck::message(self : VerificationCheck) -> String {
  self.message
}

///|
/// Returns the optional workspace path referenced by this check.
pub fn VerificationCheck::path(self : VerificationCheck) -> String? {
  self.path
}

///|
/// Exact decimal rubric score comparison across a turn.
#derive(Eq, Debug)
pub struct ScoreDelta {
  priv before : @numerics.Decimal
  priv after : @numerics.Decimal
  priv delta : @numerics.Decimal
  priv resolved_findings : NonNegCount
  priv new_findings : NonNegCount
}

///|
/// Constructs a `ScoreDelta`, deriving `delta = after - before` exactly.
pub fn ScoreDelta::ScoreDelta(
  before~ : @numerics.Decimal,
  after~ : @numerics.Decimal,
  resolved_findings~ : NonNegCount,
  new_findings~ : NonNegCount,
) -> ScoreDelta raise @numerics.DecimalError {
  { before, after, delta: after.sub(before), resolved_findings, new_findings, }
}

///|
/// Returns the exact decimal score before the turn.
pub fn ScoreDelta::before(self : ScoreDelta) -> @numerics.Decimal {
  self.before
}

///|
/// Returns the exact decimal score after the turn.
pub fn ScoreDelta::after(self : ScoreDelta) -> @numerics.Decimal {
  self.after
}

///|
/// Returns the exact decimal score delta (`after - before`).
pub fn ScoreDelta::delta(self : ScoreDelta) -> @numerics.Decimal {
  self.delta
}

///|
/// Returns the non-negative count of findings resolved by the turn.
pub fn ScoreDelta::resolved_findings(self : ScoreDelta) -> NonNegCount {
  self.resolved_findings
}

///|
/// Returns the non-negative count of new findings introduced by the turn.
pub fn ScoreDelta::new_findings(self : ScoreDelta) -> NonNegCount {
  self.new_findings
}

///|
/// Immutable post-turn verification report attached to a turn/proposal.
#derive(Eq, Debug)
pub struct VerificationReport {
  priv status : VerificationStatus
  priv checks : ReadOnlyArray[VerificationCheck]
  priv score_delta : ScoreDelta?
}

///|
/// Constructs a `VerificationReport`.
pub fn VerificationReport::VerificationReport(
  status~ : VerificationStatus,
  checks~ : ReadOnlyArray[VerificationCheck],
  score_delta~ : ScoreDelta? = None,
) -> VerificationReport {
  { status, checks, score_delta, }
}

///|
/// Returns the aggregate verification status.
pub fn VerificationReport::status(
  self : VerificationReport,
) -> VerificationStatus {
  self.status
}

///|
/// Returns the immutable list of verification checks.
pub fn VerificationReport::checks(
  self : VerificationReport,
) -> ReadOnlyArray[VerificationCheck] {
  self.checks
}

///|
/// Returns the optional exact rubric score delta.
pub fn VerificationReport::score_delta(
  self : VerificationReport,
) -> ScoreDelta? {
  self.score_delta
}

///|
/// Single-file `ReadOnly` draft proposal bound to a turn, target path, and
/// pre-turn raw-byte base fingerprint. `summary` and `proposed_content` are
/// unconstrained free-text fields.
#derive(Eq, Debug)
pub struct Proposal {
  priv proposal_id : ProposalId
  priv turn_id : TurnId
  priv target_path : String
  priv base_fingerprint : String?
  priv content_digest : String
  priv summary : String
  priv proposed_content : String
  priv admission : ProposalAdmissionState
}

///|
/// Constructs a validated immutable `Proposal`.
pub fn Proposal::Proposal(
  proposal_id~ : ProposalId,
  turn_id~ : TurnId,
  target_path~ : String,
  base_fingerprint~ : String?,
  content_digest~ : String,
  summary~ : String,
  proposed_content~ : String,
  admission~ : ProposalAdmissionState = PendingVerification,
) -> Proposal raise IdentifierError {
  let clean_path = validate_non_empty_token("target_path", target_path, 1024)
  let clean_digest = validate_non_empty_token(
    "content_digest", content_digest, 256,
  )
  {
    proposal_id,
    turn_id,
    target_path: clean_path,
    base_fingerprint,
    content_digest: clean_digest,
    summary,
    proposed_content,
    admission,
  }
}

///|
/// Returns the proposal identifier.
pub fn Proposal::proposal_id(self : Proposal) -> ProposalId {
  self.proposal_id
}

///|
/// Returns the turn identifier that produced this proposal.
pub fn Proposal::turn_id(self : Proposal) -> TurnId {
  self.turn_id
}

///|
/// Returns the target workspace file path for this proposal.
pub fn Proposal::target_path(self : Proposal) -> String {
  self.target_path
}

///|
/// Returns the optional pre-turn base file fingerprint.
pub fn Proposal::base_fingerprint(self : Proposal) -> String? {
  self.base_fingerprint
}

///|
/// Returns the content digest of `proposed_content`.
pub fn Proposal::content_digest(self : Proposal) -> String {
  self.content_digest
}

///|
/// Returns the human-readable change summary.
pub fn Proposal::summary(self : Proposal) -> String {
  self.summary
}

///|
/// Returns the full proposed file content.
pub fn Proposal::proposed_content(self : Proposal) -> String {
  self.proposed_content
}

///|
/// Returns the current replayable proposal admission state.
pub fn Proposal::admission(self : Proposal) -> ProposalAdmissionState {
  self.admission
}

///|
/// Returns a copy of `self` with an updated `ProposalAdmissionState`.
pub fn Proposal::with_admission(
  self : Proposal,
  admission : ProposalAdmissionState,
) -> Proposal {
  { ..self, admission, }
}
