// Pure four-target domain types for Group 2 of `add-workflow-ledger`:
// planning efforts, project- and source-qualified entity identities,
// typed membership/delivery/execution/artifact/feedback relationships,
// observations, release outcomes, and correction/dispute records.

///|
fn check_forge_host(text : String) -> String? {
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
fn check_repository_slug(text : String) -> String? {
  let mut count = 0
  let mut slash_pos = -1
  for c in text {
    if c == '/' {
      if slash_pos >= 0 {
        return Some("must have format '<owner>/<repo>' with a single '/'")
      }
      slash_pos = count
    } else if !(is_ascii_alnum(c) || c == '-' || c == '_' || c == '.') {
      return Some(
        "owner and repository may contain only ASCII letters, digits, '-', '_', and '.'",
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
/// Stable identifier of a planning effort group (`1..64` compact slug).
#derive(Eq, Compare, Hash, Debug)
pub struct EffortId {
  priv text : String
}

///|
pub fn EffortId::EffortId(text : String) -> EffortId raise WorkflowLedgerError {
  if check_compact_slug(text, 64) is Some(rule) {
    raise InvalidEffortId(input=text, rule~)
  }
  { text, }
}

///|
pub fn EffortId::as_str(self : EffortId) -> String {
  self.text
}

///|
pub impl Show for EffortId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The identifier that the document of a milestone has (`1..64` compact slug).
/// The ledger keeps only the identifier and never the path of the document.
#derive(Eq, Compare, Hash, Debug)
pub struct MilestoneId {
  priv text : String
}

///|
pub fn MilestoneId::MilestoneId(
  text : String,
) -> MilestoneId raise WorkflowLedgerError {
  if check_compact_slug(text, 64) is Some(rule) {
    raise InvalidMilestoneId(input=text, rule~)
  }
  { text, }
}

///|
pub fn MilestoneId::as_str(self : MilestoneId) -> String {
  self.text
}

///|
pub impl Show for MilestoneId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Classification of a planning effort group (`design.md` TERM-1). Labels imply
/// no new gate or automatic schedule.
#derive(Eq, Hash, Debug)
pub(all) enum EffortKind {
  Epic
  Sprint
  Spree
  /// A kind of earlier versions. The ledger reads it and accepts no new effort
  /// with it.
  FeaturePush
  Campaign
  Workstream
  /// A kind that the RDF files of the project declare. Its IRI is its identity.
  Declared(@app.DeclaredEffortKind)
  /// A kind of a later version, kept as it is.
  Unknown(@app.UnknownEffortKind)
}

///|
/// The kind for the wire and for a stored record. Both have one encoding.
pub fn EffortKind::to_wire(self : EffortKind) -> @app.WireEffortKind {
  match self {
    Epic => Epic
    Sprint => Sprint
    Spree => Spree
    FeaturePush => FeaturePush
    Campaign => Campaign
    Workstream => Workstream
    Declared(kind) => Declared(kind)
    Unknown(kind) => Unknown(kind)
  }
}

///|
/// The kind of a request or of a stored record.
pub fn EffortKind::of_wire(kind : @app.WireEffortKind) -> EffortKind {
  match kind {
    Epic => Epic
    Sprint => Sprint
    Spree => Spree
    FeaturePush => FeaturePush
    Campaign => Campaign
    Workstream => Workstream
    Declared(kind) => Declared(kind)
    Unknown(kind) => Unknown(kind)
  }
}

///|
/// The name of the kind for a person.
pub fn EffortKind::label(self : EffortKind) -> String {
  self.to_wire().label()
}

///|
/// Stable identifier of a work item (`1..96` ASCII `[A-Za-z0-9_.:-]`).
#derive(Eq, Compare, Hash, Debug)
pub struct WorkItemKey {
  priv text : String
}

///|
pub fn WorkItemKey::WorkItemKey(
  text : String,
) -> WorkItemKey raise WorkflowLedgerError {
  if check_fact_id(text, 96) is Some(rule) {
    raise InvalidWorkItemKey(input=text, rule~)
  }
  { text, }
}

///|
pub fn WorkItemKey::as_str(self : WorkItemKey) -> String {
  self.text
}

///|
pub impl Show for WorkItemKey with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Lowercase forge host identifier (e.g. `github.com`).
#derive(Eq, Compare, Hash, Debug)
pub struct ForgeHost {
  priv text : String
}

///|
pub fn ForgeHost::ForgeHost(
  text : String,
) -> ForgeHost raise WorkflowLedgerError {
  if check_forge_host(text) is Some(rule) {
    raise InvalidForgeHost(input=text, rule~)
  }
  { text, }
}

///|
pub fn ForgeHost::as_str(self : ForgeHost) -> String {
  self.text
}

///|
pub impl Show for ForgeHost with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Repository identifier in `<owner>/<repo>` format.
#derive(Eq, Compare, Hash, Debug)
pub struct RepositorySlug {
  priv text : String
}

///|
pub fn RepositorySlug::RepositorySlug(
  text : String,
) -> RepositorySlug raise WorkflowLedgerError {
  if check_repository_slug(text) is Some(rule) {
    raise InvalidRepositorySlug(input=text, rule~)
  }
  { text, }
}

///|
pub fn RepositorySlug::as_str(self : RepositorySlug) -> String {
  self.text
}

///|
pub impl Show for RepositorySlug with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Positive pull request number (`>= 1`).
#derive(Eq, Compare, Hash, Debug)
pub struct PullRequestNumber {
  priv value : Int32
}

///|
pub fn PullRequestNumber::PullRequestNumber(
  value : Int32,
) -> PullRequestNumber raise WorkflowLedgerError {
  guard value >= 1 else {
    raise InvalidPullRequestNumber(input=value, rule="must be at least 1")
  }
  { value, }
}

///|
pub fn PullRequestNumber::to_int(self : PullRequestNumber) -> Int32 {
  self.value
}

///|
pub impl Show for PullRequestNumber with fn output(self, logger) {
  logger.write_string(self.value.to_string())
}

///|
/// Release tag or identifier (`1..128` non-blank token).
#derive(Eq, Compare, Hash, Debug)
pub struct ReleaseTag {
  priv text : String
}

///|
pub fn ReleaseTag::ReleaseTag(
  text : String,
) -> ReleaseTag raise WorkflowLedgerError {
  if check_non_blank_token(text, 128) is Some(rule) {
    raise InvalidReleaseTag(input=text, rule~)
  }
  { text, }
}

///|
pub fn ReleaseTag::as_str(self : ReleaseTag) -> String {
  self.text
}

///|
pub impl Show for ReleaseTag with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Source authority recording an observation, link, or correction (`1..128`
/// non-blank token, e.g. `forge:github.com/acme/search-lib`).
#derive(Eq, Compare, Hash, Debug)
pub struct SourceAuthorityId {
  priv text : String
}

///|
pub fn SourceAuthorityId::SourceAuthorityId(
  text : String,
) -> SourceAuthorityId raise WorkflowLedgerError {
  if check_non_blank_token(text, 128) is Some(rule) {
    raise InvalidSourceAuthorityId(input=text, rule~)
  }
  { text, }
}

///|
pub fn SourceAuthorityId::as_str(self : SourceAuthorityId) -> String {
  self.text
}

///|
pub impl Show for SourceAuthorityId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Source revision token (commit SHA, PR head SHA, digest, or release tag).
#derive(Eq, Compare, Hash, Debug)
pub struct SourceRevision {
  priv text : String
}

///|
pub fn SourceRevision::SourceRevision(
  text : String,
) -> SourceRevision raise WorkflowLedgerError {
  if check_non_blank_token(text, 128) is Some(rule) {
    raise InvalidSourceRevision(input=text, rule~)
  }
  { text, }
}

///|
pub fn SourceRevision::as_str(self : SourceRevision) -> String {
  self.text
}

///|
pub impl Show for SourceRevision with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Stable identifier of one relationship link (`1..96` ASCII `[A-Za-z0-9_.:-]`).
#derive(Eq, Compare, Hash, Debug)
pub struct LinkId {
  priv text : String
}

///|
pub fn LinkId::LinkId(text : String) -> LinkId raise WorkflowLedgerError {
  if check_fact_id(text, 96) is Some(rule) {
    raise InvalidLinkId(input=text, rule~)
  }
  { text, }
}

///|
pub fn LinkId::as_str(self : LinkId) -> String {
  self.text
}

///|
pub impl Show for LinkId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Project-qualified and source-qualified entity identity in the workflow
/// ledger. Pull request 12 in `org/lib` and pull request 12 in `org/cli` are
/// distinct values because forge and repository are part of the identity.
#derive(Eq, Hash, Debug)
pub(all) enum LedgerEntityRef {
  Effort(project~ : @app.ProjectId, effort_id~ : EffortId, kind~ : EffortKind)
  DiscoveryRevision(
    project~ : @app.ProjectId,
    discovery_id~ : DiscoveryId,
    revision~ : RevisionNumber,
  )
  WorkItem(project~ : @app.ProjectId, work_item_id~ : WorkItemKey)
  LiveRun(project~ : @app.ProjectId, run_id~ : @app.LiveRunId)
  PullRequest(
    project~ : @app.ProjectId,
    forge~ : ForgeHost,
    repository~ : RepositorySlug,
    number~ : PullRequestNumber,
  )
  Release(
    project~ : @app.ProjectId,
    forge~ : ForgeHost,
    repository~ : RepositorySlug,
    tag~ : ReleaseTag,
  )
  Artifact(
    project~ : @app.ProjectId,
    source~ : SourceAuthorityId,
    source_ref~ : SourceRef,
  )
  /// A milestone, by the identifier of its document.
  Milestone(project~ : @app.ProjectId, milestone_id~ : MilestoneId)
}

///|
/// Returns the owning project URN of this qualified ledger entity.
pub fn LedgerEntityRef::project(self : LedgerEntityRef) -> @app.ProjectId {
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
/// Canonical display key of this entity (used in diagnostics and gate evidence
/// dispute matching).
pub fn LedgerEntityRef::display(self : LedgerEntityRef) -> String {
  match self {
    Effort(effort_id~, kind~, ..) => {
      let kind_s = match kind {
        Epic => "epic"
        Sprint => "sprint"
        Spree => "spree"
        FeaturePush => "feature-push"
        Campaign => "campaign"
        Workstream => "workstream"
        Declared(kind) => kind.iri()
        Unknown(kind) => kind.label()
      }
      "effort:\{kind_s}:\{effort_id.as_str()}"
    }
    DiscoveryRevision(discovery_id~, revision~, ..) =>
      "discovery:\{discovery_id.as_str()}@r\{revision.to_int()}"
    WorkItem(work_item_id~, ..) => "work:\{work_item_id.as_str()}"
    LiveRun(run_id~, ..) => "run:\{run_id.to_string()}"
    PullRequest(forge~, repository~, number~, ..) =>
      "pr:\{forge.as_str()}/\{repository.as_str()}#\{number.to_int()}"
    Release(forge~, repository~, tag~, ..) =>
      "release:\{forge.as_str()}/\{repository.as_str()}@\{tag.as_str()}"
    Artifact(source~, source_ref~, ..) =>
      "artifact:\{source.as_str()}:\{source_ref.as_str()}"
    Milestone(milestone_id~, ..) => "milestone:\{milestone_id.as_str()}"
  }
}

///|
/// Project-qualified pull request reference (makes non-PR references
/// unrepresentable in PR observations).
#derive(Eq, Hash, Debug)
pub struct PullRequestRef {
  priv project : @app.ProjectId
  priv forge : ForgeHost
  priv repository : RepositorySlug
  priv number : PullRequestNumber
}

///|
/// Constructs a project-qualified `PullRequestRef`.
pub fn PullRequestRef::PullRequestRef(
  project~ : @app.ProjectId,
  forge~ : ForgeHost,
  repository~ : RepositorySlug,
  number~ : PullRequestNumber,
) -> PullRequestRef {
  { project, forge, repository, number, }
}

///|
/// Owning project URN of this pull request reference.
pub fn PullRequestRef::project(self : PullRequestRef) -> @app.ProjectId {
  self.project
}

///|
/// Forge host of this pull request reference.
pub fn PullRequestRef::forge(self : PullRequestRef) -> ForgeHost {
  self.forge
}

///|
/// Repository slug (`<owner>/<repo>`) of this pull request reference.
pub fn PullRequestRef::repository(self : PullRequestRef) -> RepositorySlug {
  self.repository
}

///|
/// Positive pull request number.
pub fn PullRequestRef::number(self : PullRequestRef) -> PullRequestNumber {
  self.number
}

///|
/// Converts this pull request reference into a `LedgerEntityRef::PullRequest`.
pub fn PullRequestRef::to_entity_ref(self : PullRequestRef) -> LedgerEntityRef {
  PullRequest(
    project=self.project,
    forge=self.forge,
    repository=self.repository,
    number=self.number,
  )
}

///|
/// Project-qualified release reference (makes non-release references
/// unrepresentable in release publications, feedback, and summaries).
#derive(Eq, Hash, Debug)
pub struct ReleaseRef {
  priv project : @app.ProjectId
  priv forge : ForgeHost
  priv repository : RepositorySlug
  priv tag : ReleaseTag
}

///|
/// Constructs a project-qualified `ReleaseRef`.
pub fn ReleaseRef::ReleaseRef(
  project~ : @app.ProjectId,
  forge~ : ForgeHost,
  repository~ : RepositorySlug,
  tag~ : ReleaseTag,
) -> ReleaseRef {
  { project, forge, repository, tag, }
}

///|
/// Owning project URN of this release reference.
pub fn ReleaseRef::project(self : ReleaseRef) -> @app.ProjectId {
  self.project
}

///|
/// Forge host of this release reference.
pub fn ReleaseRef::forge(self : ReleaseRef) -> ForgeHost {
  self.forge
}

///|
/// Repository slug (`<owner>/<repo>`) of this release reference.
pub fn ReleaseRef::repository(self : ReleaseRef) -> RepositorySlug {
  self.repository
}

///|
/// Release tag of this release reference.
pub fn ReleaseRef::tag(self : ReleaseRef) -> ReleaseTag {
  self.tag
}

///|
/// Converts this release reference into a `LedgerEntityRef::Release`.
pub fn ReleaseRef::to_entity_ref(self : ReleaseRef) -> LedgerEntityRef {
  Release(
    project=self.project,
    forge=self.forge,
    repository=self.repository,
    tag=self.tag,
  )
}

///|
/// Project-qualified discovery revision reference.
#derive(Eq, Hash, Debug)
pub struct DiscoveryRevisionRef {
  priv project : @app.ProjectId
  priv discovery_id : DiscoveryId
  priv revision : RevisionNumber
}

///|
/// Constructs a project-qualified `DiscoveryRevisionRef`.
pub fn DiscoveryRevisionRef::DiscoveryRevisionRef(
  project~ : @app.ProjectId,
  discovery_id~ : DiscoveryId,
  revision~ : RevisionNumber,
) -> DiscoveryRevisionRef {
  { project, discovery_id, revision, }
}

///|
/// Owning project URN of this discovery revision reference.
pub fn DiscoveryRevisionRef::project(
  self : DiscoveryRevisionRef,
) -> @app.ProjectId {
  self.project
}

///|
/// Discovery ID of this revision reference.
pub fn DiscoveryRevisionRef::discovery_id(
  self : DiscoveryRevisionRef,
) -> DiscoveryId {
  self.discovery_id
}

///|
/// Positive revision number of this revision reference.
pub fn DiscoveryRevisionRef::revision(
  self : DiscoveryRevisionRef,
) -> RevisionNumber {
  self.revision
}

///|
/// Converts this discovery revision reference into `LedgerEntityRef::DiscoveryRevision`.
pub fn DiscoveryRevisionRef::to_entity_ref(
  self : DiscoveryRevisionRef,
) -> LedgerEntityRef {
  DiscoveryRevision(
    project=self.project,
    discovery_id=self.discovery_id,
    revision=self.revision,
  )
}

///|
/// Project-qualified live run reference (guarantees run outcome observations
/// carry explicit project qualification for cross-project boundary checks).
#derive(Eq, Hash, Debug)
pub struct LiveRunRef {
  priv project : @app.ProjectId
  priv run_id : @app.LiveRunId
}

///|
/// Constructs a project-qualified `LiveRunRef`.
pub fn LiveRunRef::LiveRunRef(
  project~ : @app.ProjectId,
  run_id~ : @app.LiveRunId,
) -> LiveRunRef {
  { project, run_id, }
}

///|
/// Owning project URN of this live run reference.
pub fn LiveRunRef::project(self : LiveRunRef) -> @app.ProjectId {
  self.project
}

///|
/// Live run identifier of this reference.
pub fn LiveRunRef::run_id(self : LiveRunRef) -> @app.LiveRunId {
  self.run_id
}

///|
/// Converts this live run reference into `LedgerEntityRef::LiveRun`.
pub fn LiveRunRef::to_entity_ref(self : LiveRunRef) -> LedgerEntityRef {
  LiveRun(project=self.project, run_id=self.run_id)
}

///|
/// Typed relationship connecting two qualified ledger entities.
#derive(Eq, Hash, Debug)
pub(all) enum LinkRelation {
  ContributesTo
  DeliversRevision
  ExecutesFor
  ProducesArtifact
  FeedbackFrom
  Corrects
}

///|
/// Observed state of a pull request from a forge or claim.
#derive(Eq, Hash, Debug)
pub(all) enum PullRequestObservedState {
  Open
  Merged
  ClosedUnmerged
}

///|
/// Observed execution outcome of a live workflow run attempt.
#derive(Eq, Hash, Debug)
pub(all) enum RunObservedOutcome {
  Running
  Succeeded
  Failed
  Cancelled
  Unknown
}

///|
/// Goal outcome status for a release or effort. Defaults to `Unknown` when no
/// assessment has been recorded (`design.md` INT-1).
#derive(Eq, Hash, Debug)
pub(all) enum GoalOutcomeStatus {
  Unknown
  Achieved
  PartiallyAchieved
  NotAchieved
}

///|
/// Resolution recorded by a correction fact naming an earlier fact.
#derive(Eq, Debug)
pub(all) enum CorrectionResolution {
  Superseded
  Retracted
  Disputed(authoritative_fact~ : FactId?)
}

///|
/// Provenance attached to every relationship, observation, and correction fact.
#derive(Eq, Debug)
pub struct ObservationProvenance {
  priv producer : ProducerRef
  priv source : SourceAuthorityId
  priv source_revision : SourceRevision
  priv observed_at : @app.UnixMillis
  priv effective_at : @app.UnixMillis?
  priv rationale : Rationale
}

///|
pub fn ObservationProvenance::ObservationProvenance(
  producer~ : ProducerRef,
  source~ : SourceAuthorityId,
  source_revision~ : SourceRevision,
  observed_at~ : @app.UnixMillis,
  effective_at~ : @app.UnixMillis? = None,
  rationale~ : Rationale,
) -> ObservationProvenance {
  { producer, source, source_revision, observed_at, effective_at, rationale, }
}

///|
pub fn ObservationProvenance::producer(
  self : ObservationProvenance,
) -> ProducerRef {
  self.producer
}

///|
pub fn ObservationProvenance::source(
  self : ObservationProvenance,
) -> SourceAuthorityId {
  self.source
}

///|
pub fn ObservationProvenance::source_revision(
  self : ObservationProvenance,
) -> SourceRevision {
  self.source_revision
}

///|
pub fn ObservationProvenance::observed_at(
  self : ObservationProvenance,
) -> @app.UnixMillis {
  self.observed_at
}

///|
pub fn ObservationProvenance::effective_at(
  self : ObservationProvenance,
) -> @app.UnixMillis? {
  self.effective_at
}

///|
pub fn ObservationProvenance::rationale(
  self : ObservationProvenance,
) -> Rationale {
  self.rationale
}

///|
/// Typed observation recorded in a project's link/observation stream.
#derive(Eq, Debug)
pub(all) enum LedgerObservationPayload {
  PullRequestStateObserved(
    pr~ : PullRequestRef,
    state~ : PullRequestObservedState,
    authoritative~ : Bool,
  )
  RunOutcomeObserved(run~ : LiveRunRef, outcome~ : RunObservedOutcome)
  ReleasePublished(
    release~ : ReleaseRef,
    delivered_revision~ : DiscoveryRevisionRef?,
  )
  OutcomeAssessed(
    subject~ : LedgerEntityRef,
    status~ : GoalOutcomeStatus,
    summary~ : Rationale,
  )
  ReleaseFeedbackRecorded(
    release~ : ReleaseRef,
    origin_discovery~ : DiscoveryId,
    origin_revision~ : RevisionNumber,
    followup_discovery~ : DiscoveryId,
    summary~ : Rationale,
  )
}
