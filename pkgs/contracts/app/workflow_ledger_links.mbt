// Wire DTOs, smart-constructed identifiers, JSON codecs, and server commands
// for Group 2 of `add-workflow-ledger`: typed membership, artifact, execution,
// observation, release feedback, and correction/dispute links.
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
fn validate_forge_host(text : String) -> String? {
  let mut count = 0
  for c in text {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '.' ||
      c == '-' ||
      c == ':'
    if !ok {
      return Some(
        "may contain only lowercase ASCII letters, digits, '.', '-', and ':'",
      )
    }
    count += 1
  }
  if count == 0 {
    return Some("must not be empty")
  }
  if count > 128 {
    return Some("must have at most 128 characters")
  }
  None
}

///|
fn validate_repo_slug(text : String) -> String? {
  let mut count = 0
  let mut slash_pos = -1
  for c in text {
    if c == '/' {
      if slash_pos >= 0 {
        return Some("must have format '<owner>/<repo>' with a single '/'")
      }
      slash_pos = count
    } else if !(is_live_run_id_char(c) || c == '.') {
      return Some(
        "owner and repository may contain only ASCII letters, digits, '_', '-', and '.'",
      )
    }
    count += 1
  }
  if count == 0 || slash_pos <= 0 || slash_pos >= count - 1 {
    return Some("must have format '<owner>/<repo>' with non-empty segments")
  }
  if count > 200 {
    return Some("must have at most 200 characters")
  }
  let chars = text.to_array()
  let owner = String::from_array(chars[:slash_pos])
  let repo = String::from_array(chars[slash_pos + 1:])
  if owner == "." || owner == ".." || repo == "." || repo == ".." {
    return Some("owner and repository segments must not be '.' or '..'")
  }
  None
}

///|
/// Stable identifier of a workflow ledger effort (`1..64` ASCII `[A-Za-z0-9_-]`,
/// starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireEffortId {
  text : String
}

///|
/// Parses a `WireEffortId`.
pub fn WireEffortId::WireEffortId(
  text : String,
) -> WireEffortId raise WorkflowLedgerWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidEffortId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireEffortId::to_string(self : WireEffortId) -> String {
  self.text
}

///|
pub impl Show for WireEffortId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireEffortId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireEffortId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireEffortId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireEffortId::WireEffortId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// The identifier that the document of a milestone has (`1..64` ASCII
/// `[A-Za-z0-9_-]`, starting with `[A-Za-z0-9]`).
#derive(Eq, Hash, Debug)
struct WireMilestoneId {
  text : String
}

///|
/// Parses a `WireMilestoneId`.
pub fn WireMilestoneId::WireMilestoneId(
  text : String,
) -> WireMilestoneId raise WorkflowLedgerWireError {
  if validate_compact_id(text, 64) is Some(reason) {
    raise InvalidMilestoneId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireMilestoneId::to_string(self : WireMilestoneId) -> String {
  self.text
}

///|
pub impl Show for WireMilestoneId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireMilestoneId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireMilestoneId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireMilestoneId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireMilestoneId::WireMilestoneId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Stable work item identifier (`1..96` ASCII `[A-Za-z0-9_.:-]`).
#derive(Eq, Hash, Debug)
struct WireWorkItemKey {
  text : String
}

///|
pub fn WireWorkItemKey::WireWorkItemKey(
  text : String,
) -> WireWorkItemKey raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 96) is Some(reason) {
    raise InvalidWorkItemKey(text~, reason~)
  }
  { text, }
}

///|
pub fn WireWorkItemKey::to_string(self : WireWorkItemKey) -> String {
  self.text
}

///|
pub impl Show for WireWorkItemKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireWorkItemKey with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireWorkItemKey with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireWorkItemKey with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireWorkItemKey::WireWorkItemKey(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Lowercase forge host authority (`1..128` `[a-z0-9.:-]`, e.g. `github.com`).
#derive(Eq, Hash, Debug)
struct WireForgeHost {
  text : String
}

///|
pub fn WireForgeHost::WireForgeHost(
  text : String,
) -> WireForgeHost raise WorkflowLedgerWireError {
  if validate_forge_host(text) is Some(reason) {
    raise InvalidForgeHost(text~, reason~)
  }
  { text, }
}

///|
pub fn WireForgeHost::to_string(self : WireForgeHost) -> String {
  self.text
}

///|
pub impl Show for WireForgeHost with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireForgeHost with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireForgeHost with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireForgeHost with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireForgeHost::WireForgeHost(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Forge repository slug (`<owner>/<repo>`, `3..200` chars).
#derive(Eq, Hash, Debug)
struct WireRepositorySlug {
  text : String
}

///|
pub fn WireRepositorySlug::WireRepositorySlug(
  text : String,
) -> WireRepositorySlug raise WorkflowLedgerWireError {
  if validate_repo_slug(text) is Some(reason) {
    raise InvalidRepositorySlug(text~, reason~)
  }
  { text, }
}

///|
pub fn WireRepositorySlug::to_string(self : WireRepositorySlug) -> String {
  self.text
}

///|
pub impl Show for WireRepositorySlug with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireRepositorySlug with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireRepositorySlug with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireRepositorySlug with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireRepositorySlug::WireRepositorySlug(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Positive pull request number (`>= 1`).
#derive(Eq, Compare, Hash, Debug)
struct WirePullRequestNumber {
  value : Int32
}

///|
pub fn WirePullRequestNumber::WirePullRequestNumber(
  value : Int32,
) -> WirePullRequestNumber raise WorkflowLedgerWireError {
  guard value >= 1 else {
    raise InvalidPullRequestNumber(value~, reason="must be at least 1")
  }
  { value, }
}

///|
pub fn WirePullRequestNumber::to_int(self : WirePullRequestNumber) -> Int32 {
  self.value
}

///|
pub impl Show for WirePullRequestNumber with fn output(self, logger) {
  logger.write_string(self.value.to_string())
}

///|
pub impl ToJson for WirePullRequestNumber with fn to_json(self) {
  @json.to_json(self.value)
}

///|
pub impl @json.FromJson for WirePullRequestNumber with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  WirePullRequestNumber::WirePullRequestNumber(value) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Release tag or identifier (`1..128` non-blank token, e.g. `v1.4.0`).
#derive(Eq, Hash, Debug)
struct WireReleaseTag {
  text : String
}

///|
pub fn WireReleaseTag::WireReleaseTag(
  text : String,
) -> WireReleaseTag raise WorkflowLedgerWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidReleaseTag(text~, reason~)
  }
  { text, }
}

///|
pub fn WireReleaseTag::to_string(self : WireReleaseTag) -> String {
  self.text
}

///|
pub impl Show for WireReleaseTag with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireReleaseTag with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireReleaseTag with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireReleaseTag with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireReleaseTag::WireReleaseTag(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Identifier of the source authority recording an observation or link
/// (`1..128` non-blank token, e.g. `forge:github.com/acme/search-lib`).
#derive(Eq, Hash, Debug)
struct WireSourceAuthorityId {
  text : String
}

///|
pub fn WireSourceAuthorityId::WireSourceAuthorityId(
  text : String,
) -> WireSourceAuthorityId raise WorkflowLedgerWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidSourceAuthorityId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireSourceAuthorityId::to_string(self : WireSourceAuthorityId) -> String {
  self.text
}

///|
pub impl Show for WireSourceAuthorityId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireSourceAuthorityId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireSourceAuthorityId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireSourceAuthorityId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireSourceAuthorityId::WireSourceAuthorityId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Source revision token (commit SHA, digest, PR head SHA, or release tag,
/// `1..128` non-blank token).
#derive(Eq, Hash, Debug)
struct WireSourceRevision {
  text : String
}

///|
pub fn WireSourceRevision::WireSourceRevision(
  text : String,
) -> WireSourceRevision raise WorkflowLedgerWireError {
  if validate_non_blank_token(text, 128) is Some(reason) {
    raise InvalidSourceRevision(text~, reason~)
  }
  { text, }
}

///|
pub fn WireSourceRevision::to_string(self : WireSourceRevision) -> String {
  self.text
}

///|
pub impl Show for WireSourceRevision with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireSourceRevision with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireSourceRevision with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireSourceRevision with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireSourceRevision::WireSourceRevision(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Stable identifier of one relationship link (`1..96` ASCII `[A-Za-z0-9_.:-]`).
#derive(Eq, Hash, Debug)
struct WireLinkId {
  text : String
}

///|
pub fn WireLinkId::WireLinkId(
  text : String,
) -> WireLinkId raise WorkflowLedgerWireError {
  if validate_ledger_fact_id(text, 96) is Some(reason) {
    raise InvalidLinkId(text~, reason~)
  }
  { text, }
}

///|
pub fn WireLinkId::to_string(self : WireLinkId) -> String {
  self.text
}

///|
pub impl Show for WireLinkId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for WireLinkId with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for WireLinkId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for WireLinkId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  WireLinkId::WireLinkId(text) catch {
    err => raise path.error(err.message())
  }
}

///|
/// Project-qualified and source-qualified entity identity in the workflow
/// ledger relationship graph. Uses constructor-wrapper JSON encoding with zero
/// `"kind"` or `"type"` discriminator fields.
#derive(Eq, Hash, Debug)
pub(all) enum WireLedgerEntityRef {
  Effort(
    project~ : ProjectId,
    effort_id~ : WireEffortId,
    effort_kind~ : WireEffortKind,
  )
  DiscoveryRevision(
    project~ : ProjectId,
    discovery_id~ : WireDiscoveryId,
    revision~ : WireRevisionNumber,
  )
  WorkItem(project~ : ProjectId, work_item_id~ : WireWorkItemKey)
  LiveRun(project~ : ProjectId, run_id~ : LiveRunId)
  PullRequest(
    project~ : ProjectId,
    forge~ : WireForgeHost,
    repository~ : WireRepositorySlug,
    number~ : WirePullRequestNumber,
  )
  Release(
    project~ : ProjectId,
    forge~ : WireForgeHost,
    repository~ : WireRepositorySlug,
    tag~ : WireReleaseTag,
  )
  Artifact(
    project~ : ProjectId,
    source~ : WireSourceAuthorityId,
    source_ref~ : WireSourceRef,
  )
  /// A milestone, by the identifier of its document.
  Milestone(project~ : ProjectId, milestone_id~ : WireMilestoneId)
}

///|
pub fn WireLedgerEntityRef::project(self : WireLedgerEntityRef) -> ProjectId {
  match self {
    Effort(project~, ..)
    | DiscoveryRevision(project~, ..)
    | WorkItem(project~, ..)
    | LiveRun(project~, ..)
    | PullRequest(project~, ..)
    | Release(project~, ..)
    | Artifact(project~, ..)
    | Milestone(project~, ..) => project
  }
}

///|
pub fn WireLedgerEntityRef::display(self : WireLedgerEntityRef) -> String {
  match self {
    Effort(effort_id~, effort_kind~, ..) =>
      "effort:\{effort_kind.label()}:\{effort_id.to_string()}"
    DiscoveryRevision(discovery_id~, revision~, ..) =>
      "discovery:\{discovery_id.to_string()}@r\{revision.to_int()}"
    WorkItem(work_item_id~, ..) => "work:\{work_item_id.to_string()}"
    LiveRun(run_id~, ..) => "run:\{run_id.to_string()}"
    PullRequest(forge~, repository~, number~, ..) =>
      "pr:\{forge.to_string()}/\{repository.to_string()}#\{number.to_int()}"
    Release(forge~, repository~, tag~, ..) =>
      "release:\{forge.to_string()}/\{repository.to_string()}@\{tag.to_string()}"
    Artifact(source~, source_ref~, ..) =>
      "artifact:\{source.to_string()}:\{source_ref.to_string()}"
    Milestone(milestone_id~, ..) => "milestone:\{milestone_id.to_string()}"
  }
}

///|
pub impl ToJson for WireLedgerEntityRef with fn to_json(self) {
  match self {
    Effort(project~, effort_id~, effort_kind~) =>
      union_variant(
        "Effort",
        Json::object({
          "project": project.to_json(),
          "effort_id": effort_id.to_json(),
          "effort_kind": effort_kind.to_json(),
        }),
      )
    DiscoveryRevision(project~, discovery_id~, revision~) =>
      union_variant(
        "DiscoveryRevision",
        Json::object({
          "project": project.to_json(),
          "discovery_id": discovery_id.to_json(),
          "revision": revision.to_json(),
        }),
      )
    WorkItem(project~, work_item_id~) =>
      union_variant(
        "WorkItem",
        Json::object({
          "project": project.to_json(),
          "work_item_id": work_item_id.to_json(),
        }),
      )
    LiveRun(project~, run_id~) =>
      union_variant(
        "LiveRun",
        Json::object({
          "project": project.to_json(),
          "run_id": run_id.to_json(),
        }),
      )
    PullRequest(project~, forge~, repository~, number~) =>
      union_variant(
        "PullRequest",
        Json::object({
          "project": project.to_json(),
          "forge": forge.to_json(),
          "repository": repository.to_json(),
          "number": number.to_json(),
        }),
      )
    Release(project~, forge~, repository~, tag~) =>
      union_variant(
        "Release",
        Json::object({
          "project": project.to_json(),
          "forge": forge.to_json(),
          "repository": repository.to_json(),
          "tag": tag.to_json(),
        }),
      )
    Artifact(project~, source~, source_ref~) =>
      union_variant(
        "Artifact",
        Json::object({
          "project": project.to_json(),
          "source": source.to_json(),
          "source_ref": source_ref.to_json(),
        }),
      )
    Milestone(project~, milestone_id~) =>
      union_variant(
        "Milestone",
        Json::object({
          "project": project.to_json(),
          "milestone_id": milestone_id.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireLedgerEntityRef with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Effort" =>
      Effort(
        project=required_field(payload, inner, "project"),
        effort_id=required_field(payload, inner, "effort_id"),
        effort_kind=required_field(payload, inner, "effort_kind"),
      )
    "DiscoveryRevision" =>
      DiscoveryRevision(
        project=required_field(payload, inner, "project"),
        discovery_id=required_field(payload, inner, "discovery_id"),
        revision=required_field(payload, inner, "revision"),
      )
    "WorkItem" =>
      WorkItem(
        project=required_field(payload, inner, "project"),
        work_item_id=required_field(payload, inner, "work_item_id"),
      )
    "LiveRun" =>
      LiveRun(
        project=required_field(payload, inner, "project"),
        run_id=required_field(payload, inner, "run_id"),
      )
    "PullRequest" =>
      PullRequest(
        project=required_field(payload, inner, "project"),
        forge=required_field(payload, inner, "forge"),
        repository=required_field(payload, inner, "repository"),
        number=required_field(payload, inner, "number"),
      )
    "Release" =>
      Release(
        project=required_field(payload, inner, "project"),
        forge=required_field(payload, inner, "forge"),
        repository=required_field(payload, inner, "repository"),
        tag=required_field(payload, inner, "tag"),
      )
    "Artifact" =>
      Artifact(
        project=required_field(payload, inner, "project"),
        source=required_field(payload, inner, "source"),
        source_ref=required_field(payload, inner, "source_ref"),
      )
    "Milestone" =>
      Milestone(
        project=required_field(payload, inner, "project"),
        milestone_id=required_field(payload, inner, "milestone_id"),
      )
    other =>
      raise inner.error("\"\{other}\" is not a valid WireLedgerEntityRef")
  }
}

///|
/// Typed relationship connecting two qualified ledger entities.
#derive(Eq, Hash, Debug)
pub(all) enum WireLinkRelation {
  ContributesTo
  DeliversRevision
  ExecutesFor
  ProducesArtifact
  FeedbackFrom
  Corrects
}

///|
pub fn WireLinkRelation::label(self : WireLinkRelation) -> String {
  match self {
    ContributesTo => "ContributesTo"
    DeliversRevision => "DeliversRevision"
    ExecutesFor => "ExecutesFor"
    ProducesArtifact => "ProducesArtifact"
    FeedbackFrom => "FeedbackFrom"
    Corrects => "Corrects"
  }
}

///|
pub impl ToJson for WireLinkRelation with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireLinkRelation with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [
      ContributesTo,
      DeliversRevision,
      ExecutesFor,
      ProducesArtifact,
      FeedbackFrom,
      Corrects,
    ],
    WireLinkRelation::label,
  )
}

///|
/// Observed state of a pull request from a forge or delivery claim.
#derive(Eq, Hash, Debug)
pub(all) enum WirePullRequestObservedState {
  Open
  Merged
  ClosedUnmerged
}

///|
pub fn WirePullRequestObservedState::label(
  self : WirePullRequestObservedState,
) -> String {
  match self {
    Open => "Open"
    Merged => "Merged"
    ClosedUnmerged => "ClosedUnmerged"
  }
}

///|
pub impl ToJson for WirePullRequestObservedState with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WirePullRequestObservedState with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [Open, Merged, ClosedUnmerged],
    WirePullRequestObservedState::label,
  )
}

///|
/// Observed execution outcome of a live run attempt.
#derive(Eq, Hash, Debug)
pub(all) enum WireRunObservedOutcome {
  Running
  Succeeded
  Failed
  Cancelled
  Unknown
}

///|
pub fn WireRunObservedOutcome::label(self : WireRunObservedOutcome) -> String {
  match self {
    Running => "Running"
    Succeeded => "Succeeded"
    Failed => "Failed"
    Cancelled => "Cancelled"
    Unknown => "Unknown"
  }
}

///|
pub impl ToJson for WireRunObservedOutcome with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireRunObservedOutcome with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Running, Succeeded, Failed, Cancelled, Unknown],
    WireRunObservedOutcome::label,
  )
}

///|
/// Explicit goal outcome assessment status. Defaults to `Unknown` when no
/// assessment has been recorded, even after pull requests merge or releases
/// ship (`design.md` INT-1).
#derive(Eq, Hash, Debug)
pub(all) enum WireGoalOutcomeStatus {
  Unknown
  Achieved
  PartiallyAchieved
  NotAchieved
}

///|
pub fn WireGoalOutcomeStatus::label(self : WireGoalOutcomeStatus) -> String {
  match self {
    Unknown => "Unknown"
    Achieved => "Achieved"
    PartiallyAchieved => "PartiallyAchieved"
    NotAchieved => "NotAchieved"
  }
}

///|
pub impl ToJson for WireGoalOutcomeStatus with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for WireGoalOutcomeStatus with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Unknown, Achieved, PartiallyAchieved, NotAchieved],
    WireGoalOutcomeStatus::label,
  )
}

///|
/// Resolution recorded by a correction fact naming an earlier fact.
#derive(Eq, Debug)
pub(all) enum WireCorrectionResolution {
  Superseded
  Retracted
  Disputed(authoritative_fact~ : WireFactId?)
}

///|
pub fn WireCorrectionResolution::label(
  self : WireCorrectionResolution,
) -> String {
  match self {
    Superseded => "Superseded"
    Retracted => "Retracted"
    Disputed(..) => "Disputed"
  }
}

///|
pub impl ToJson for WireCorrectionResolution with fn to_json(self) {
  match self {
    Superseded => Json::string("Superseded")
    Retracted => Json::string("Retracted")
    Disputed(authoritative_fact~) => {
      let obj : Map[String, Json] = Map([])
      if authoritative_fact is Some(fid) {
        obj["authoritative_fact"] = fid.to_json()
      }
      union_variant("Disputed", Json::object(obj))
    }
  }
}

///|
pub impl @json.FromJson for WireCorrectionResolution with fn from_json(
  json,
  path,
) {
  match json {
    String("Superseded") => Superseded
    String("Retracted") => Retracted
    String(other) =>
      raise path.error("\"\{other}\" is not Superseded or Retracted")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Disputed" =>
          Disputed(
            authoritative_fact=optional_field(
              payload, inner, "authoritative_fact",
            ),
          )
        other => raise inner.error("\"\{other}\" is not Disputed")
      }
    }
    _ => raise path.error("expected WireCorrectionResolution string or object")
  }
}

///|
/// Provenance carried by every relationship, observation, and correction fact.
#derive(Eq, Debug)
pub(all) struct WireObservationProvenance {
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  observed_at : UnixMillis
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for WireObservationProvenance with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("observed_at", self.observed_at.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireObservationProvenance with fn from_json(
  json,
  path,
) {
  {
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    observed_at: required_field(json, path, "observed_at"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Project-qualified pull request reference (makes non-PR references
/// unrepresentable in PR observations).
#derive(Eq, Hash, Debug)
pub(all) struct WirePullRequestRef {
  project : ProjectId
  forge : WireForgeHost
  repository : WireRepositorySlug
  number : WirePullRequestNumber
}

///|
pub fn WirePullRequestRef::display(self : WirePullRequestRef) -> String {
  "pr:\{self.forge.to_string()}/\{self.repository.to_string()}#\{self.number.to_int()}"
}

///|
pub fn WirePullRequestRef::to_entity_ref(
  self : WirePullRequestRef,
) -> WireLedgerEntityRef {
  PullRequest(
    project=self.project,
    forge=self.forge,
    repository=self.repository,
    number=self.number,
  )
}

///|
pub impl ToJson for WirePullRequestRef with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "forge": self.forge.to_json(),
    "repository": self.repository.to_json(),
    "number": self.number.to_json(),
  })
}

///|
pub impl @json.FromJson for WirePullRequestRef with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    forge: required_field(json, path, "forge"),
    repository: required_field(json, path, "repository"),
    number: required_field(json, path, "number"),
  }
}

///|
/// Project-qualified release reference (makes non-release references
/// unrepresentable in release publications, feedback, and outcome summaries).
#derive(Eq, Hash, Debug)
pub(all) struct WireReleaseRef {
  project : ProjectId
  forge : WireForgeHost
  repository : WireRepositorySlug
  tag : WireReleaseTag
}

///|
pub fn WireReleaseRef::display(self : WireReleaseRef) -> String {
  "release:\{self.forge.to_string()}/\{self.repository.to_string()}@\{self.tag.to_string()}"
}

///|
pub fn WireReleaseRef::to_entity_ref(
  self : WireReleaseRef,
) -> WireLedgerEntityRef {
  Release(
    project=self.project,
    forge=self.forge,
    repository=self.repository,
    tag=self.tag,
  )
}

///|
pub impl ToJson for WireReleaseRef with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "forge": self.forge.to_json(),
    "repository": self.repository.to_json(),
    "tag": self.tag.to_json(),
  })
}

///|
pub impl @json.FromJson for WireReleaseRef with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    forge: required_field(json, path, "forge"),
    repository: required_field(json, path, "repository"),
    tag: required_field(json, path, "tag"),
  }
}

///|
/// Project-qualified discovery revision reference.
#derive(Eq, Hash, Debug)
pub(all) struct WireDiscoveryRevisionRef {
  project : ProjectId
  discovery_id : WireDiscoveryId
  revision : WireRevisionNumber
}

///|
pub fn WireDiscoveryRevisionRef::display(
  self : WireDiscoveryRevisionRef,
) -> String {
  "discovery:\{self.discovery_id.to_string()}@r\{self.revision.to_int()}"
}

///|
pub fn WireDiscoveryRevisionRef::to_entity_ref(
  self : WireDiscoveryRevisionRef,
) -> WireLedgerEntityRef {
  DiscoveryRevision(
    project=self.project,
    discovery_id=self.discovery_id,
    revision=self.revision,
  )
}

///|
pub impl ToJson for WireDiscoveryRevisionRef with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "discovery_id": self.discovery_id.to_json(),
    "revision": self.revision.to_json(),
  })
}

///|
pub impl @json.FromJson for WireDiscoveryRevisionRef with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    discovery_id: required_field(json, path, "discovery_id"),
    revision: required_field(json, path, "revision"),
  }
}

///|
/// Project-qualified live run reference (ensures run outcome observations carry
/// explicit project qualification for cross-project boundary enforcement).
#derive(Eq, Hash, Debug)
pub(all) struct WireLiveRunRef {
  project : ProjectId
  run_id : LiveRunId
}

///|
pub fn WireLiveRunRef::display(self : WireLiveRunRef) -> String {
  "run:\{self.run_id.to_string()}"
}

///|
pub fn WireLiveRunRef::to_entity_ref(
  self : WireLiveRunRef,
) -> WireLedgerEntityRef {
  LiveRun(project=self.project, run_id=self.run_id)
}

///|
pub impl ToJson for WireLiveRunRef with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "run_id": self.run_id.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLiveRunRef with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    run_id: required_field(json, path, "run_id"),
  }
}

///|
/// Typed observation payload recorded in a project's workflow ledger link stream.
#derive(Eq, Debug)
pub(all) enum WireLedgerObservationPayload {
  PullRequestStateObserved(
    pr~ : WirePullRequestRef,
    state~ : WirePullRequestObservedState,
    authoritative~ : Bool,
  )
  RunOutcomeObserved(run~ : WireLiveRunRef, outcome~ : WireRunObservedOutcome)
  ReleasePublished(
    release~ : WireReleaseRef,
    delivered_revision~ : WireDiscoveryRevisionRef?,
  )
  OutcomeAssessed(
    subject~ : WireLedgerEntityRef,
    status~ : WireGoalOutcomeStatus,
    summary~ : WireRationale,
  )
  ReleaseFeedbackRecorded(
    release~ : WireReleaseRef,
    origin_discovery~ : WireDiscoveryId,
    origin_revision~ : WireRevisionNumber,
    followup_discovery~ : WireDiscoveryId,
    summary~ : WireRationale,
  )
}

///|
pub impl ToJson for WireLedgerObservationPayload with fn to_json(self) {
  match self {
    PullRequestStateObserved(pr~, state~, authoritative~) =>
      union_variant(
        "PullRequestStateObserved",
        Json::object({
          "pr": pr.to_json(),
          "state": state.to_json(),
          "authoritative": Json::boolean(authoritative),
        }),
      )
    RunOutcomeObserved(run~, outcome~) =>
      union_variant(
        "RunOutcomeObserved",
        Json::object({ "run": run.to_json(), "outcome": outcome.to_json() }),
      )
    ReleasePublished(release~, delivered_revision~) => {
      let obj : Map[String, Json] = Map([("release", release.to_json())])
      if delivered_revision is Some(rev) {
        obj["delivered_revision"] = rev.to_json()
      }
      union_variant("ReleasePublished", Json::object(obj))
    }
    OutcomeAssessed(subject~, status~, summary~) =>
      union_variant(
        "OutcomeAssessed",
        Json::object({
          "subject": subject.to_json(),
          "status": status.to_json(),
          "summary": summary.to_json(),
        }),
      )
    ReleaseFeedbackRecorded(
      release~,
      origin_discovery~,
      origin_revision~,
      followup_discovery~,
      summary~,
    ) =>
      union_variant(
        "ReleaseFeedbackRecorded",
        Json::object({
          "release": release.to_json(),
          "origin_discovery": origin_discovery.to_json(),
          "origin_revision": origin_revision.to_json(),
          "followup_discovery": followup_discovery.to_json(),
          "summary": summary.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireLedgerObservationPayload with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "PullRequestStateObserved" =>
      PullRequestStateObserved(
        pr=required_field(payload, inner, "pr"),
        state=required_field(payload, inner, "state"),
        authoritative=required_field(payload, inner, "authoritative"),
      )
    "RunOutcomeObserved" =>
      RunOutcomeObserved(
        run=required_field(payload, inner, "run"),
        outcome=required_field(payload, inner, "outcome"),
      )
    "ReleasePublished" =>
      ReleasePublished(
        release=required_field(payload, inner, "release"),
        delivered_revision=optional_field(payload, inner, "delivered_revision"),
      )
    "OutcomeAssessed" =>
      OutcomeAssessed(
        subject=required_field(payload, inner, "subject"),
        status=required_field(payload, inner, "status"),
        summary=required_field(payload, inner, "summary"),
      )
    "ReleaseFeedbackRecorded" =>
      ReleaseFeedbackRecorded(
        release=required_field(payload, inner, "release"),
        origin_discovery=required_field(payload, inner, "origin_discovery"),
        origin_revision=required_field(payload, inner, "origin_revision"),
        followup_discovery=required_field(payload, inner, "followup_discovery"),
        summary=required_field(payload, inner, "summary"),
      )
    other =>
      raise inner.error(
        "\"\{other}\" is not a valid WireLedgerObservationPayload",
      )
  }
}

///|
/// Lifecycle state of one link in a project's relationship history.
#derive(Eq, Debug)
pub(all) enum WireLinkLifecycle {
  Active
  Removed(
    removed_fact_id~ : WireFactId,
    removed_at~ : UnixMillis,
    producer~ : WireProducerRef,
    rationale~ : WireRationale,
  )
}

///|
pub fn WireLinkLifecycle::label(self : WireLinkLifecycle) -> String {
  match self {
    Active => "Active"
    Removed(..) => "Removed"
  }
}

///|
pub impl ToJson for WireLinkLifecycle with fn to_json(self) {
  match self {
    Active => Json::string("Active")
    Removed(removed_fact_id~, removed_at~, producer~, rationale~) =>
      union_variant(
        "Removed",
        Json::object({
          "removed_fact_id": removed_fact_id.to_json(),
          "removed_at": removed_at.to_json(),
          "producer": producer.to_json(),
          "rationale": rationale.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireLinkLifecycle with fn from_json(json, path) {
  match json {
    String("Active") => Active
    String(other) => raise path.error("\"\{other}\" is not Active")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Removed" =>
          Removed(
            removed_fact_id=required_field(payload, inner, "removed_fact_id"),
            removed_at=required_field(payload, inner, "removed_at"),
            producer=required_field(payload, inner, "producer"),
            rationale=required_field(payload, inner, "rationale"),
          )
        other => raise inner.error("\"\{other}\" is not Removed")
      }
    }
    _ => raise path.error("expected WireLinkLifecycle string or object")
  }
}

///|
/// Projected effort record with deduplicated distinct counts across overlapping
/// membership paths.
#derive(Eq, Debug)
pub(all) struct WireLedgerEffortRecord {
  fact_id : WireFactId
  project : ProjectId
  effort_id : WireEffortId
  effort_kind : WireEffortKind
  title : WireDiscoveryTitle
  provenance : WireObservationProvenance
  distinct_work_item_count : Int32
  distinct_run_count : Int32
  distinct_pull_request_count : Int32
  distinct_merged_pr_count : Int32
  linked_runs : ReadOnlyArray[LiveRunId]
  linked_pull_requests : ReadOnlyArray[WireLedgerEntityRef]
}

///|
pub impl ToJson for WireLedgerEffortRecord with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "project": self.project.to_json(),
    "effort_id": self.effort_id.to_json(),
    "effort_kind": self.effort_kind.to_json(),
    "title": self.title.to_json(),
    "provenance": self.provenance.to_json(),
    "distinct_work_item_count": @json.to_json(self.distinct_work_item_count),
    "distinct_run_count": @json.to_json(self.distinct_run_count),
    "distinct_pull_request_count": @json.to_json(
      self.distinct_pull_request_count,
    ),
    "distinct_merged_pr_count": @json.to_json(self.distinct_merged_pr_count),
    "linked_runs": Json::array(
      self.linked_runs.iter().map(r => r.to_json()).collect(),
    ),
    "linked_pull_requests": Json::array(
      self.linked_pull_requests.iter().map(p => p.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for WireLedgerEffortRecord with fn from_json(json, path) {
  let distinct_work_item_count : Int32 = required_field(
    json, path, "distinct_work_item_count",
  )
  let distinct_run_count : Int32 = required_field(
    json, path, "distinct_run_count",
  )
  let distinct_pull_request_count : Int32 = required_field(
    json, path, "distinct_pull_request_count",
  )
  let distinct_merged_pr_count : Int32 = required_field(
    json, path, "distinct_merged_pr_count",
  )
  guard distinct_work_item_count >= 0 &&
    distinct_run_count >= 0 &&
    distinct_pull_request_count >= 0 &&
    distinct_merged_pr_count >= 0 else {
    raise path.error("distinct counts must be non-negative")
  }
  let linked_runs : Array[LiveRunId] = required_field(json, path, "linked_runs")
  let linked_pull_requests : Array[WireLedgerEntityRef] = required_field(
    json, path, "linked_pull_requests",
  )
  {
    fact_id: required_field(json, path, "fact_id"),
    project: required_field(json, path, "project"),
    effort_id: required_field(json, path, "effort_id"),
    effort_kind: required_field(json, path, "effort_kind"),
    title: required_field(json, path, "title"),
    provenance: required_field(json, path, "provenance"),
    distinct_work_item_count,
    distinct_run_count,
    distinct_pull_request_count,
    distinct_merged_pr_count,
    linked_runs: ReadOnlyArray::from_array(linked_runs),
    linked_pull_requests: ReadOnlyArray::from_array(linked_pull_requests),
  }
}

///|
/// Projected link record retaining creation provenance and removal history.
#derive(Eq, Debug)
pub(all) struct WireLedgerLinkRecord {
  fact_id : WireFactId
  link_id : WireLinkId
  from_ref : WireLedgerEntityRef
  to_ref : WireLedgerEntityRef
  relation : WireLinkRelation
  lifecycle : WireLinkLifecycle
  provenance : WireObservationProvenance
}

///|
pub impl ToJson for WireLedgerLinkRecord with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "link_id": self.link_id.to_json(),
    "from_ref": self.from_ref.to_json(),
    "to_ref": self.to_ref.to_json(),
    "relation": self.relation.to_json(),
    "lifecycle": self.lifecycle.to_json(),
    "provenance": self.provenance.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerLinkRecord with fn from_json(json, path) {
  {
    fact_id: required_field(json, path, "fact_id"),
    link_id: required_field(json, path, "link_id"),
    from_ref: required_field(json, path, "from_ref"),
    to_ref: required_field(json, path, "to_ref"),
    relation: required_field(json, path, "relation"),
    lifecycle: required_field(json, path, "lifecycle"),
    provenance: required_field(json, path, "provenance"),
  }
}

///|
/// Projected observation record.
#derive(Eq, Debug)
pub(all) struct WireLedgerObservationRecord {
  fact_id : WireFactId
  observation : WireLedgerObservationPayload
  provenance : WireObservationProvenance
  disputed : Bool
}

///|
pub impl ToJson for WireLedgerObservationRecord with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "observation": self.observation.to_json(),
    "provenance": self.provenance.to_json(),
    "disputed": Json::boolean(self.disputed),
  })
}

///|
pub impl @json.FromJson for WireLedgerObservationRecord with fn from_json(
  json,
  path,
) {
  {
    fact_id: required_field(json, path, "fact_id"),
    observation: required_field(json, path, "observation"),
    provenance: required_field(json, path, "provenance"),
    disputed: required_field(json, path, "disputed"),
  }
}

///|
/// Projected discrepancy when a recorded claim conflicts with authoritative
/// forge evidence or an explicit dispute correction. Never authorizes a gate.
#derive(Eq, Debug)
pub(all) struct WireLedgerDiscrepancyRecord {
  subject : WireLedgerEntityRef
  claim_fact_id : WireFactId
  authoritative_fact_id : WireFactId?
  reason : String
  can_authorize_gate : Bool
}

///|
pub impl ToJson for WireLedgerDiscrepancyRecord with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("subject", self.subject.to_json()),
    ("claim_fact_id", self.claim_fact_id.to_json()),
    ("reason", Json::string(self.reason)),
    ("can_authorize_gate", Json::boolean(self.can_authorize_gate)),
  ])
  if self.authoritative_fact_id is Some(af) {
    obj["authoritative_fact_id"] = af.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireLedgerDiscrepancyRecord with fn from_json(
  json,
  path,
) {
  let can_authorize_gate : Bool = required_field(
    json, path, "can_authorize_gate",
  )
  if can_authorize_gate {
    raise path
      .add_key("can_authorize_gate")
      .error("a discrepancy can never authorize a workflow gate")
  }
  {
    subject: required_field(json, path, "subject"),
    claim_fact_id: required_field(json, path, "claim_fact_id"),
    authoritative_fact_id: optional_field(json, path, "authoritative_fact_id"),
    reason: required_field(json, path, "reason"),
    can_authorize_gate,
  }
}

///|
/// Projected correction fact record.
#derive(Eq, Debug)
pub(all) struct WireLedgerCorrectionRecord {
  fact_id : WireFactId
  corrects_fact : WireFactId
  resolution : WireCorrectionResolution
  provenance : WireObservationProvenance
}

///|
pub impl ToJson for WireLedgerCorrectionRecord with fn to_json(self) {
  Json::object({
    "fact_id": self.fact_id.to_json(),
    "corrects_fact": self.corrects_fact.to_json(),
    "resolution": self.resolution.to_json(),
    "provenance": self.provenance.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerCorrectionRecord with fn from_json(
  json,
  path,
) {
  {
    fact_id: required_field(json, path, "fact_id"),
    corrects_fact: required_field(json, path, "corrects_fact"),
    resolution: required_field(json, path, "resolution"),
    provenance: required_field(json, path, "provenance"),
  }
}

///|
/// Projected release outcome and post-release feedback summary. Outcome remains
/// `Unknown` until explicitly assessed.
#derive(Eq, Debug)
pub(all) struct WireReleaseOutcomeSummary {
  release : WireReleaseRef
  delivered_revision : WireDiscoveryRevisionRef?
  outcome : WireGoalOutcomeStatus
  feedback_discoveries : ReadOnlyArray[WireDiscoveryId]
}

///|
pub impl ToJson for WireReleaseOutcomeSummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("release", self.release.to_json()),
    ("outcome", self.outcome.to_json()),
    (
      "feedback_discoveries",
      Json::array(
        self.feedback_discoveries.iter().map(d => d.to_json()).collect(),
      ),
    ),
  ])
  if self.delivered_revision is Some(rev) {
    obj["delivered_revision"] = rev.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireReleaseOutcomeSummary with fn from_json(
  json,
  path,
) {
  let feedback_discoveries : Array[WireDiscoveryId] = required_field(
    json, path, "feedback_discoveries",
  )
  {
    release: required_field(json, path, "release"),
    delivered_revision: optional_field(json, path, "delivered_revision"),
    outcome: required_field(json, path, "outcome"),
    feedback_discoveries: ReadOnlyArray::from_array(feedback_discoveries),
  }
}

///|
/// Full read-only projection of a project's workflow ledger relationship,
/// observation, discrepancy, correction, and release-outcome state.
#derive(Eq, Debug)
pub(all) struct WireLedgerLinksView {
  project : ProjectId
  efforts : ReadOnlyArray[WireLedgerEffortRecord]
  links : ReadOnlyArray[WireLedgerLinkRecord]
  observations : ReadOnlyArray[WireLedgerObservationRecord]
  discrepancies : ReadOnlyArray[WireLedgerDiscrepancyRecord]
  corrections : ReadOnlyArray[WireLedgerCorrectionRecord]
  release_outcomes : ReadOnlyArray[WireReleaseOutcomeSummary]
  freshness : WireLedgerFreshness
}

///|
pub impl ToJson for WireLedgerLinksView with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "efforts": Json::array(self.efforts.iter().map(e => e.to_json()).collect()),
    "links": Json::array(self.links.iter().map(l => l.to_json()).collect()),
    "observations": Json::array(
      self.observations.iter().map(o => o.to_json()).collect(),
    ),
    "discrepancies": Json::array(
      self.discrepancies.iter().map(d => d.to_json()).collect(),
    ),
    "corrections": Json::array(
      self.corrections.iter().map(c => c.to_json()).collect(),
    ),
    "release_outcomes": Json::array(
      self.release_outcomes.iter().map(r => r.to_json()).collect(),
    ),
    "freshness": self.freshness.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerLinksView with fn from_json(json, path) {
  let efforts : Array[WireLedgerEffortRecord] = required_field(
    json, path, "efforts",
  )
  let links : Array[WireLedgerLinkRecord] = required_field(json, path, "links")
  let observations : Array[WireLedgerObservationRecord] = required_field(
    json, path, "observations",
  )
  let discrepancies : Array[WireLedgerDiscrepancyRecord] = required_field(
    json, path, "discrepancies",
  )
  let corrections : Array[WireLedgerCorrectionRecord] = required_field(
    json, path, "corrections",
  )
  let release_outcomes : Array[WireReleaseOutcomeSummary] = required_field(
    json, path, "release_outcomes",
  )
  {
    project: required_field(json, path, "project"),
    efforts: ReadOnlyArray::from_array(efforts),
    links: ReadOnlyArray::from_array(links),
    observations: ReadOnlyArray::from_array(observations),
    discrepancies: ReadOnlyArray::from_array(discrepancies),
    corrections: ReadOnlyArray::from_array(corrections),
    release_outcomes: ReadOnlyArray::from_array(release_outcomes),
    freshness: required_field(json, path, "freshness"),
  }
}

///|
/// Request to register a planning effort group (`Epic`, `Sprint`, `Spree`,
/// `FeaturePush`, `Campaign`, or a kind that the project declares).
#derive(Eq, Debug)
pub(all) struct RegisterLedgerEffortRequest {
  project : ProjectId
  effort_id : WireEffortId
  effort_kind : WireEffortKind
  title : WireDiscoveryTitle
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for RegisterLedgerEffortRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("effort_id", self.effort_id.to_json()),
    ("effort_kind", self.effort_kind.to_json()),
    ("title", self.title.to_json()),
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RegisterLedgerEffortRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    effort_id: required_field(json, path, "effort_id"),
    effort_kind: required_field(json, path, "effort_kind"),
    title: required_field(json, path, "title"),
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to add a typed relationship link between two qualified entities.
#derive(Eq, Debug)
pub(all) struct AddLedgerLinkRequest {
  project : ProjectId
  link_id : WireLinkId
  from_ref : WireLedgerEntityRef
  to_ref : WireLedgerEntityRef
  relation : WireLinkRelation
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for AddLedgerLinkRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("link_id", self.link_id.to_json()),
    ("from_ref", self.from_ref.to_json()),
    ("to_ref", self.to_ref.to_json()),
    ("relation", self.relation.to_json()),
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for AddLedgerLinkRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    link_id: required_field(json, path, "link_id"),
    from_ref: required_field(json, path, "from_ref"),
    to_ref: required_field(json, path, "to_ref"),
    relation: required_field(json, path, "relation"),
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to remove an active link while preserving its earlier history.
#derive(Eq, Debug)
pub(all) struct RemoveLedgerLinkRequest {
  project : ProjectId
  link_id : WireLinkId
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for RemoveLedgerLinkRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("link_id", self.link_id.to_json()),
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RemoveLedgerLinkRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    link_id: required_field(json, path, "link_id"),
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to record a delivery, run outcome, release, goal assessment, or
/// post-release feedback observation.
#derive(Eq, Debug)
pub(all) struct RecordLedgerObservationRequest {
  project : ProjectId
  observation : WireLedgerObservationPayload
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for RecordLedgerObservationRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("observation", self.observation.to_json()),
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RecordLedgerObservationRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    observation: required_field(json, path, "observation"),
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to record a correction or dispute against an earlier fact ID.
#derive(Eq, Debug)
pub(all) struct CorrectLedgerFactRequest {
  project : ProjectId
  corrects_fact : WireFactId
  resolution : WireCorrectionResolution
  producer : WireProducerRef
  source : WireSourceAuthorityId
  source_revision : WireSourceRevision
  effective_at : UnixMillis?
  rationale : WireRationale
}

///|
pub impl ToJson for CorrectLedgerFactRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("corrects_fact", self.corrects_fact.to_json()),
    ("resolution", self.resolution.to_json()),
    ("producer", self.producer.to_json()),
    ("source", self.source.to_json()),
    ("source_revision", self.source_revision.to_json()),
    ("rationale", self.rationale.to_json()),
  ])
  if self.effective_at is Some(eff) {
    obj["effective_at"] = eff.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CorrectLedgerFactRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    corrects_fact: required_field(json, path, "corrects_fact"),
    resolution: required_field(json, path, "resolution"),
    producer: required_field(json, path, "producer"),
    source: required_field(json, path, "source"),
    source_revision: required_field(json, path, "source_revision"),
    effective_at: optional_field(json, path, "effective_at"),
    rationale: required_field(json, path, "rationale"),
  }
}

///|
/// Request to inspect a project's relationship, observation, discrepancy, and
/// release-outcome view, optionally filtered to one effort.
#derive(Eq, Debug)
pub(all) struct ShowLedgerLinksRequest {
  project : ProjectId
  effort_id : WireEffortId?
}

///|
pub impl ToJson for ShowLedgerLinksRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.effort_id is Some(eid) {
    obj["effort_id"] = eid.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ShowLedgerLinksRequest with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    effort_id: optional_field(json, path, "effort_id"),
  }
}

///|
/// Reply from workflow ledger relationship/observation/correction RPC commands.
#derive(Eq, Debug)
pub(all) enum LedgerLinksReply {
  Ready(view~ : WireLedgerLinksView)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerLinksReply with fn to_json(self) {
  match self {
    Ready(view~) =>
      union_variant("Ready", Json::object({ "view": view.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerLinksReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Ready" => Ready(view=required_field(payload, inner, "view"))
    "Refused" =>
      Refused(
        code=required_field(payload, inner, "code"),
        reason=required_field(payload, inner, "reason"),
      )
    other => raise inner.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Registers an effort group in a project's private workflow ledger link stream.
pub let register_ledger_effort : @proton_contract.Command[
  RegisterLedgerEffortRequest,
  LedgerLinksReply,
] = @proton_contract.command("register_ledger_effort")

///|
/// Adds a typed relationship link between two qualified ledger entities.
pub let add_ledger_link : @proton_contract.Command[
  AddLedgerLinkRequest,
  LedgerLinksReply,
] = @proton_contract.command("add_ledger_link")

///|
/// Removes an active relationship link while preserving its earlier history.
pub let remove_ledger_link : @proton_contract.Command[
  RemoveLedgerLinkRequest,
  LedgerLinksReply,
] = @proton_contract.command("remove_ledger_link")

///|
/// Records a delivery, run outcome, release, goal assessment, or post-release
/// feedback observation.
pub let record_ledger_observation : @proton_contract.Command[
  RecordLedgerObservationRequest,
  LedgerLinksReply,
] = @proton_contract.command("record_ledger_observation")

///|
/// Records a correction or dispute against an earlier ledger fact.
pub let correct_ledger_fact : @proton_contract.Command[
  CorrectLedgerFactRequest,
  LedgerLinksReply,
] = @proton_contract.command("correct_ledger_fact")

///|
/// Read-only query returning a project's efforts, active and historical links,
/// distinct counts, release outcomes, and discrepancies.
pub let show_ledger_links : @proton_contract.Command[
  ShowLedgerLinksRequest,
  LedgerLinksReply,
] = @proton_contract.command("show_ledger_links")

///|
pub extend WireEffortId with ToJson::{to_json}

///|
pub extend WireMilestoneId with ToJson::{to_json}

///|
pub extend WireWorkItemKey with ToJson::{to_json}

///|
pub extend WireForgeHost with ToJson::{to_json}

///|
pub extend WireRepositorySlug with ToJson::{to_json}

///|
pub extend WirePullRequestNumber with ToJson::{to_json}

///|
pub extend WireReleaseTag with ToJson::{to_json}

///|
pub extend WireSourceAuthorityId with ToJson::{to_json}

///|
pub extend WireSourceRevision with ToJson::{to_json}

///|
pub extend WireLinkId with ToJson::{to_json}

///|
pub extend WirePullRequestRef with ToJson::{to_json}

///|
pub extend WireReleaseRef with ToJson::{to_json}

///|
pub extend WireDiscoveryRevisionRef with ToJson::{to_json}

///|
pub extend WireLiveRunRef with ToJson::{to_json}

///|
pub extend WireLedgerEntityRef with ToJson::{to_json}

///|
pub extend WireLinkRelation with ToJson::{to_json}

///|
pub extend WirePullRequestObservedState with ToJson::{to_json}

///|
pub extend WireRunObservedOutcome with ToJson::{to_json}

///|
pub extend WireGoalOutcomeStatus with ToJson::{to_json}

///|
pub extend WireCorrectionResolution with ToJson::{to_json}

///|
pub extend WireObservationProvenance with ToJson::{to_json}

///|
pub extend WireLedgerObservationPayload with ToJson::{to_json}

///|
pub extend WireLinkLifecycle with ToJson::{to_json}

///|
pub extend WireLedgerEffortRecord with ToJson::{to_json}

///|
pub extend WireLedgerLinkRecord with ToJson::{to_json}

///|
pub extend WireLedgerObservationRecord with ToJson::{to_json}

///|
pub extend WireLedgerDiscrepancyRecord with ToJson::{to_json}

///|
pub extend WireLedgerCorrectionRecord with ToJson::{to_json}

///|
pub extend WireReleaseOutcomeSummary with ToJson::{to_json}

///|
pub extend WireLedgerLinksView with ToJson::{to_json}

///|
pub extend RegisterLedgerEffortRequest with ToJson::{to_json}

///|
pub extend AddLedgerLinkRequest with ToJson::{to_json}

///|
pub extend RemoveLedgerLinkRequest with ToJson::{to_json}

///|
pub extend RecordLedgerObservationRequest with ToJson::{to_json}

///|
pub extend CorrectLedgerFactRequest with ToJson::{to_json}

///|
pub extend ShowLedgerLinksRequest with ToJson::{to_json}

///|
pub extend LedgerLinksReply with ToJson::{to_json}
