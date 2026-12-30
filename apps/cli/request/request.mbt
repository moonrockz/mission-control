///|
/// Raised when the arguments are not a valid use of a command. The command
/// prints the message and exits with the usage exit code 2.
#derive(Eq, Debug)
pub(all) suberror UsageError {
  /// An option that the command does not know.
  UnknownOption(String)
  /// An option without its value.
  MissingValue(String)
  /// An argument that the command needs, as its help names it.
  MissingArgument(String)
  /// An option value that breaks its rule: the option, the value and the rule.
  InvalidValue(String, String, String)
  /// An argument that the command does not take.
  UnexpectedArgument(String)
  /// Two options that cannot go together.
  Conflict(String, String)
  /// An option that needs another option.
  Needs(String, String)
}

///|
/// The message of a usage error, for people.
pub fn UsageError::message(self : UsageError) -> String {
  match self {
    UnknownOption(o) => "unknown option '\{o}'"
    MissingValue(o) => "the option '\{o}' needs a value"
    MissingArgument(a) => "the argument \{a} is missing"
    InvalidValue(o, v, rule) => "'\{v}' is not a valid value of '\{o}': \{rule}"
    UnexpectedArgument(a) => "unexpected argument '\{a}'"
    Conflict(a, b) => "'\{a}' and '\{b}' cannot be used together"
    Needs(a, b) => "'\{a}' needs '\{b}'"
  }
}

///|
/// The output format of a command.
#derive(Eq, Debug)
pub(all) enum OutputFormat {
  Text
  Jsonl
}

///|
/// A path that a user gave as a target. Display text that is not blank; the
/// shell resolves it.
#derive(Eq, Debug)
struct TargetPath {
  text : String
}

///|
pub fn TargetPath::TargetPath(text : String) -> TargetPath raise UsageError {
  guard text.length() > 0 else {
    raise InvalidValue("target", text, "a target must not be empty")
  }
  { text, }
}

///|
pub fn TargetPath::to_string(self : TargetPath) -> String {
  self.text
}

///|
/// The documents that a command starts from.
#derive(Eq, Debug)
pub(all) enum Targets {
  /// No target: the current directory.
  CurrentDir
  Paths(ReadOnlyArray[TargetPath])
  /// One target on each line of standard input.
  Stdin
}

///|
/// The path texts of the targets; empty for the current directory and for
/// standard input.
pub fn Targets::to_paths(self : Targets) -> Array[String] {
  match self {
    Paths(paths) => paths.iter().map(p => p.to_string()).collect()
    CurrentDir | Stdin => []
  }
}

///|
/// How far `--related` walks the link graph.
#derive(Eq, Debug)
pub(all) struct Related {
  depth : @okf.RelatedDepth
  direction : @okf.LinkDirection
}

///|
pub using @packs {
  type BuiltinProfile,
  type BuiltinRuleSet,
  type RuleSourceRef,
  builtin_profiles,
  builtin_rule_sets,
}

///|
/// Parses a `--use` option value into a `RuleSourceRef`, raising `UsageError`
/// when empty.
fn parse_use_ref(text : String) -> RuleSourceRef raise UsageError {
  @packs.RuleSourceRef::parse(text) catch {
    _ =>
      raise InvalidValue(
        "--use", text, "give a profile name or a rule pack path",
      )
  }
}

///|
/// The rule options of the command line: its layer.
#derive(Eq, Debug)
pub(all) struct RuleOptions {
  uses : ReadOnlyArray[RuleSourceRef]
  severities : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  skips : ReadOnlyArray[@knowledge.RuleName]
}

///|
/// `kb validate` and the commands that show rules for the same inputs.
#derive(Eq, Debug)
pub(all) struct ValidateRequest {
  targets : Targets
  select : ReadOnlyArray[@okf.Filter]
  related : Related?
  rules : RuleOptions
  strict : Bool
  format : OutputFormat
}

///|
/// `project add`: the folder to add, optional metadata, and instance/format options.
#derive(Eq, Debug)
pub(all) struct ProjectAddRequest {
  folder : TargetPath
  title : @app.ProjectTitle?
  caption : @app.ProjectCaption?
  instance : InstanceRequest
}

///|
/// `workspace create`: target path, branch name, optional project and start point.
#derive(Eq, Debug)
pub(all) struct WorkspaceCreateRequest {
  path : TargetPath
  branch : String
  project : String?
  start_point : String?
  instance : InstanceRequest
}

///|
/// `workspace rename`: new branch name and optional workspace target.
#derive(Eq, Debug)
pub(all) struct WorkspaceRenameRequest {
  new_branch : String
  workspace : String?
  instance : InstanceRequest
}

///|
/// `workspace reset`: optional workspace target, optional commit/ref, and `--hard` flag.
#derive(Eq, Debug)
pub(all) struct WorkspaceResetRequest {
  workspace : String?
  target : String?
  hard : Bool
  instance : InstanceRequest
}

///|
/// `workspace delete`: workspace target and `--force` flag.
#derive(Eq, Debug)
pub(all) struct WorkspaceDeleteRequest {
  workspace : String
  force : Bool
  instance : InstanceRequest
}

///|
/// Repair mode for `mission-control doctor`: check only, safe auto-repair
/// (`--fix`), or forced repair overwriting locally edited managed files
/// (`--fix --force`).
#derive(Eq, Debug)
pub(all) enum DoctorFixMode {
  Check
  FixSafe
  FixForce
}

///|
/// `doctor`: diagnostic mode and output format.
#derive(Eq, Debug)
pub(all) struct DoctorRequest {
  mode : DoctorFixMode
  format : OutputFormat
}

///|
/// A parsed command line.

///|
/// `workflow show <name> [<project>]`.
#derive(Eq, Debug)
pub(all) struct WorkflowShowRequest {
  name : String
  project : String?
  instance : InstanceRequest
}

///|
/// `workflow effective [<project>] [--preset <name>]`.
#derive(Eq, Debug)
pub(all) struct WorkflowEffectiveRequest {
  project : String?
  preset : String?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger discover`.
#derive(Eq, Debug)
pub(all) struct LedgerDiscoverRequest {
  discovery_id : @app.WireDiscoveryId
  project : String?
  title : @app.WireDiscoveryTitle
  producer : @app.WireProducerRef
  source_ref : @app.WireSourceRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger revise`.
#derive(Eq, Debug)
pub(all) struct LedgerReviseRequest {
  discovery_id : @app.WireDiscoveryId
  project : String?
  workspace : String?
  source_ref : @app.WireSourceRef
  source_digest : @app.WireSourceDigest?
  intent_uri : @app.WirePortableIntentUri?
  status : @app.WireRevisionStatus?
  producer : @app.WireProducerRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger defer` or `ledger withdraw`.
#derive(Eq, Debug)
pub(all) struct LedgerDispositionRequest {
  discovery_id : @app.WireDiscoveryId
  project : String?
  producer : @app.WireProducerRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger handoff`.
#derive(Eq, Debug)
pub(all) struct LedgerHandoffRequest {
  discovery_id : @app.WireDiscoveryId
  project : String?
  workspace : String?
  revision : @app.WireRevisionNumber
  expected_source_digest : @app.WireSourceDigest?
  evidence_refs : ReadOnlyArray[@app.WireEvidenceRef]
  producer : @app.WireProducerRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger show`.
#derive(Eq, Debug)
pub(all) struct LedgerShowRequest {
  discovery_id : @app.WireDiscoveryId
  project : String?
  instance : InstanceRequest
}

///|
/// Qualified entity reference parsed by the CLI before project resolution.
#derive(Eq, Debug)
pub(all) enum LedgerEntitySpec {
  Effort(effort_id~ : @app.WireEffortId, effort_kind~ : @app.WireEffortKind)
  DiscoveryRevision(
    discovery_id~ : @app.WireDiscoveryId,
    revision~ : @app.WireRevisionNumber,
  )
  WorkItem(work_item_id~ : @app.WireWorkItemKey)
  LiveRun(run_id~ : @app.LiveRunId)
  PullRequest(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    number~ : @app.WirePullRequestNumber,
  )
  Release(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    tag~ : @app.WireReleaseTag,
  )
  Artifact(
    source~ : @app.WireSourceAuthorityId,
    source_ref~ : @app.WireSourceRef,
  )
  Milestone(milestone_id~ : @app.WireMilestoneId)
}

///|
/// Qualified observation payload parsed by the CLI before project resolution.
#derive(Eq, Debug)
pub(all) enum LedgerObservationSpec {
  PullRequestState(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    number~ : @app.WirePullRequestNumber,
    state~ : @app.WirePullRequestObservedState,
    authoritative~ : Bool,
  )
  RunOutcome(run_id~ : @app.LiveRunId, outcome~ : @app.WireRunObservedOutcome)
  ReleasePublished(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    tag~ : @app.WireReleaseTag,
    delivered_revision~ : (@app.WireDiscoveryId, @app.WireRevisionNumber)?,
  )
  OutcomeAssessed(
    subject~ : LedgerEntitySpec,
    status~ : @app.WireGoalOutcomeStatus,
    summary~ : @app.WireRationale,
  )
  ReleaseFeedback(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    tag~ : @app.WireReleaseTag,
    origin_discovery~ : @app.WireDiscoveryId,
    origin_revision~ : @app.WireRevisionNumber,
    followup_discovery~ : @app.WireDiscoveryId,
    summary~ : @app.WireRationale,
  )
}

///|
/// Parsed request for `ledger effort`.
#derive(Eq, Debug)
pub(all) struct LedgerEffortRequest {
  effort_id : @app.WireEffortId
  project : String?
  effort_kind : @app.WireEffortKind
  title : @app.WireDiscoveryTitle
  producer : @app.WireProducerRef
  source : @app.WireSourceAuthorityId
  source_revision : @app.WireSourceRevision
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger link`.
#derive(Eq, Debug)
pub(all) struct LedgerLinkRequest {
  link_id : @app.WireLinkId
  project : String?
  from_entity : LedgerEntitySpec
  from_project : @app.ProjectId?
  to_entity : LedgerEntitySpec
  to_project : @app.ProjectId?
  relation : @app.WireLinkRelation
  producer : @app.WireProducerRef
  source : @app.WireSourceAuthorityId
  source_revision : @app.WireSourceRevision
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger unlink`.
#derive(Eq, Debug)
pub(all) struct LedgerUnlinkRequest {
  link_id : @app.WireLinkId
  project : String?
  producer : @app.WireProducerRef
  source : @app.WireSourceAuthorityId
  source_revision : @app.WireSourceRevision
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger observe`.
#derive(Eq, Debug)
pub(all) struct LedgerObserveRequest {
  project : String?
  observation : LedgerObservationSpec
  subject_project : @app.ProjectId?
  producer : @app.WireProducerRef
  source : @app.WireSourceAuthorityId
  source_revision : @app.WireSourceRevision
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger correct`.
#derive(Eq, Debug)
pub(all) struct LedgerCorrectRequest {
  corrects_fact : @app.WireFactId
  project : String?
  resolution : @app.WireCorrectionResolution
  producer : @app.WireProducerRef
  source : @app.WireSourceAuthorityId
  source_revision : @app.WireSourceRevision
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger links`.
#derive(Eq, Debug)
pub(all) struct LedgerLinksRequest {
  project : String?
  effort_id : @app.WireEffortId?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger check`.
#derive(Eq, Debug)
pub(all) struct LedgerCheckRequest {
  project : String?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger repair preview`.
#derive(Eq, Debug)
pub(all) struct LedgerRepairPreviewRequest {
  project : String?
  workspace : String?
  choices : ReadOnlyArray[@app.WireRepairSelection]
  /// Raw `--choice` option texts preserved verbatim for printing the
  /// confirmation command.
  choice_specs : ReadOnlyArray[String]
  producer : @app.WireProducerRef
  default_reason : @app.WireRationale?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger repair confirm`.
#derive(Eq, Debug)
pub(all) struct LedgerRepairConfirmRequest {
  project : String?
  workspace : String?
  choices : ReadOnlyArray[@app.WireRepairSelection]
  expected_digest : @app.WirePreviewDigest
  producer : @app.WireProducerRef
  default_reason : @app.WireRationale?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger repair undo`.
#derive(Eq, Debug)
pub(all) struct LedgerRepairUndoRequest {
  repair_id : @app.WireRepairId
  project : String?
  producer : @app.WireProducerRef
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger publish preview`.
#derive(Eq, Debug)
pub(all) struct LedgerPublishPreviewRequest {
  project : String?
  workspace : String?
  selection : @app.WirePublicationSelection
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger publish confirm`.
#derive(Eq, Debug)
pub(all) struct LedgerPublishConfirmRequest {
  project : String?
  workspace : String?
  branch : @app.WireJournalBranchName
  selection : @app.WirePublicationSelection
  expected_digest : @app.WirePreviewDigest
  queue_only : Bool
  attempts : @app.WireSyncAttempts?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger publish sync`.
#derive(Eq, Debug)
pub(all) struct LedgerPublishSyncRequest {
  project : String?
  workspace : String?
  attempts : @app.WireSyncAttempts?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger publish status`.
#derive(Eq, Debug)
pub(all) struct LedgerPublishStatusRequest {
  project : String?
  workspace : String?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger report handoffs`.
#derive(Eq, Debug)
pub(all) struct LedgerReportHandoffsRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  discovery_id : @app.WireDiscoveryId?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger report progress`.
#derive(Eq, Debug)
pub(all) struct LedgerReportProgressRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  effort_id : @app.WireEffortId?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger report outcomes`.
#derive(Eq, Debug)
pub(all) struct LedgerReportOutcomesRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  release : @app.WireReleaseFilter?
  effort_id : @app.WireEffortId?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger report history`.
#derive(Eq, Debug)
pub(all) struct LedgerReportHistoryRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  discovery_id : @app.WireDiscoveryId?
  effort_id : @app.WireEffortId?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger report rebuild-index`.
#derive(Eq, Debug)
pub(all) struct LedgerReportRebuildIndexRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive complete`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveCompleteRequest {
  project : String?
  subject : @app.WireRetentionSubject
  disposition : @app.WireDisposition
  producer : @app.WireProducerRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive hold`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveHoldRequest {
  project : String?
  action : @app.WireRetentionHoldAction
  hold_id : @app.WireRetentionHoldId
  subject : @app.WireRetentionSubject
  producer : @app.WireProducerRef
  rationale : @app.WireRationale
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive preview`.
#derive(Eq, Debug)
pub(all) struct LedgerArchivePreviewRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  detail_class : @app.WireRetentionDetailClass
  subject : @app.WireRetentionSubject?
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive confirm`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveConfirmRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  subject : @app.WireRetentionSubject
  expected_digest : @app.WirePreviewDigest
  retain_snapshot : Bool
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive compact`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveCompactRequest {
  project : String?
  workspace : String?
  scope : @app.WireReportScope
  archive_id : @app.WireArchiveId
  detail_class : @app.WireRetentionDetailClass
  expected_digest : @app.WirePreviewDigest
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive show`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveShowRequest {
  project : String?
  archive_id : @app.WireArchiveId?
  subject : @app.WireRetentionSubject?
  include_attempts : Bool
  instance : InstanceRequest
}

///|
/// Parsed request for `ledger archive restore`.
#derive(Eq, Debug)
pub(all) struct LedgerArchiveRestoreRequest {
  project : String?
  workspace : String?
  archive_id : @app.WireArchiveId
  instance : InstanceRequest
}

///|
/// `intent status [ITEM] [--workspace WS] [--check]`.
#derive(Eq, Debug)
pub(all) struct IntentStatusRequest {
  item : String?
  workspace : String?
  check : Bool
  instance : InstanceRequest
}

///|
/// `intent adopt FRAMEWORK_PATH --bundle BUNDLE ...`.
#derive(Eq, Debug)
pub(all) struct IntentAdoptRequest {
  framework_path : String
  bundle : String
  framework : @app.AdapterId?
  workspace : String?
  source_workspace : String?
  intent_id : String?
  dry_run : Bool
  instance : InstanceRequest
}

///|
/// `intent materialize PRODUCT_INTENT --framework FW --slug SLUG ...`.
#derive(Eq, Debug)
pub(all) struct IntentMaterializeRequest {
  product_intent : String
  framework : @app.AdapterId
  slug : String
  workspace : String?
  target_workspace : String?
  capability : String?
  date : String?
  dry_run : Bool
  instance : InstanceRequest
}

///|
/// `intent reconcile PRODUCT_INTENT ...`.
#derive(Eq, Debug)
pub(all) struct IntentReconcileRequest {
  product_intent : String
  workspace : String?
  resolve : @app.WireConflictResolution?
  approve : Bool
  draft_digest : String?
  expected_product_digest : String?
  expected_framework_digest : String?
  check : Bool
  instance : InstanceRequest
}

///|
#derive(Eq, Debug)
pub(all) enum Request {
  Help
  Version
  /// `--help` or `-h` after a command: the usage of that command.
  CommandHelp(@contracts.Command)
  Validate(ValidateRequest)
  /// `kb rules list`: the rules for the targets and options of `kb validate`.
  RulesList(ValidateRequest)
  RulesShow(@knowledge.RuleName, ValidateRequest)
  /// `kb rules check` and `kb rules test`: pack paths, or none for the active
  /// packs.
  RulesCheck(ReadOnlyArray[String], OutputFormat)
  RulesTest(ReadOnlyArray[String], OutputFormat)
  ProfilesList(OutputFormat)
  /// The name as the user gave it; the command looks it up.
  ProfilesShow(String, OutputFormat)
  ConfigShow(OutputFormat)
  ConfigClaude(InstanceRequest)
  ProjectAdd(ProjectAddRequest)
  /// The project is a URN ID, short ID, path, title or name, as the user typed it.
  /// Only the command knows the current folder, which says what a path means.
  ProjectRemove(String, InstanceRequest)
  ProjectList(InstanceRequest)
  /// No project is the project of the current folder.
  ProjectShow(String?, InstanceRequest)
  /// No project is the project of the current folder.
  WorkspaceAdd(String, TargetPath, InstanceRequest)
  WorkspaceForget(String, InstanceRequest)
  WorkspaceList(String?, InstanceRequest)
  /// No workspace is the workspace of the current folder.
  WorkspaceShow(String?, InstanceRequest)
  /// No workspace is the workspace of the current folder.
  WorkspaceSources(String?, InstanceRequest)
  WorkspaceCreate(WorkspaceCreateRequest)
  WorkspaceRename(WorkspaceRenameRequest)
  WorkspaceReset(WorkspaceResetRequest)
  WorkspaceDelete(WorkspaceDeleteRequest)
  /// `run list`. No project is the project of the current folder.
  RunList(String?, InstanceRequest)
  /// `run start`.
  RunStart(RunStartRequest)
  /// `run advance`.
  RunAdvance(RunAdvanceRequest)
  /// `run record-step`.
  RunRecordStep(RunRecordStepRequest)
  /// `run show`.
  RunShow(RunShowRequest)
  /// `run audit`.
  Automation(AutomationRequest)
  RunAudit(RunAuditRequest)
  /// `product list`. No project is the project of the current folder.
  ProductList(ProductListRequest)
  ProductCreate(ProductCreateRequest)
  ProductUpdate(ProductUpdateRequest)
  ProductArchive(ProductArchiveRequest)
  ProductRestore(ProductRestoreRequest)
  ProductBin(ProductBinRequest)
  ProductTrash(ProductTrashRequest)
  ProductPurge(ProductPurgeRequest)
  /// `planning list`. No project is the project of the current folder.
  PlanningList(PlanningListRequest)
  /// `planning map`.
  PlanningMap(PlanningMapRequest)
  /// `planning unmap`.
  PlanningUnmap(PlanningMapRequest)
  /// `planning counterparts`.
  PlanningCounterparts(PlanningCounterpartsRequest)
  PlanningCreateGitHub(PlanningCreateGitHubRequest)
  /// `workflow list`. No project is the project of the current folder.
  WorkflowList(String?, InstanceRequest)
  /// `workflow show <name> [<project>]`.
  WorkflowShow(WorkflowShowRequest)
  /// `workflow validate`. No project is the project of the current folder.
  WorkflowValidate(String?, InstanceRequest)
  /// `workflow effective [<project>] [--preset <name>]`.
  WorkflowEffective(WorkflowEffectiveRequest)
  /// `intent status [ITEM]`.
  IntentStatus(IntentStatusRequest)
  /// `intent adopt FRAMEWORK_PATH --bundle BUNDLE`.
  IntentAdopt(IntentAdoptRequest)
  /// `intent materialize PRODUCT_INTENT --framework FW --slug SLUG`.
  IntentMaterialize(IntentMaterializeRequest)
  /// `intent reconcile PRODUCT_INTENT`.
  IntentReconcile(IntentReconcileRequest)
  /// `ledger discover DISCOVERY_ID ...`.
  Work(WorkRequest)
  LedgerDiscover(LedgerDiscoverRequest)
  /// `ledger revise DISCOVERY_ID ...`.
  LedgerRevise(LedgerReviseRequest)
  /// `ledger defer DISCOVERY_ID ...`.
  LedgerDefer(LedgerDispositionRequest)
  /// `ledger withdraw DISCOVERY_ID ...`.
  LedgerWithdraw(LedgerDispositionRequest)
  /// `ledger handoff DISCOVERY_ID ...`.
  LedgerHandoff(LedgerHandoffRequest)
  /// `ledger show DISCOVERY_ID [PROJECT]`.
  LedgerShow(LedgerShowRequest)
  /// `ledger list [PROJECT]`.
  LedgerList(String?, InstanceRequest)
  /// `ledger effort EFFORT_ID [PROJECT] ...`.
  LedgerEffort(LedgerEffortRequest)
  /// `ledger link LINK_ID [PROJECT] ...`.
  LedgerLink(LedgerLinkRequest)
  /// `ledger unlink LINK_ID [PROJECT] ...`.
  LedgerUnlink(LedgerUnlinkRequest)
  /// `ledger observe [PROJECT] ...`.
  LedgerObserve(LedgerObserveRequest)
  /// `ledger correct FACT_ID [PROJECT] ...`.
  LedgerCorrect(LedgerCorrectRequest)
  /// `ledger links [PROJECT] [--effort EFFORT_ID]`.
  LedgerLinks(LedgerLinksRequest)
  /// `ledger check [PROJECT]`.
  LedgerCheck(LedgerCheckRequest)
  /// `ledger repair preview [PROJECT] ...`.
  LedgerRepairPreview(LedgerRepairPreviewRequest)
  /// `ledger repair confirm [PROJECT] --digest SHA256 ...`.
  LedgerRepairConfirm(LedgerRepairConfirmRequest)
  /// `ledger repair undo REPAIR_ID [PROJECT] ...`.
  LedgerRepairUndo(LedgerRepairUndoRequest)
  /// `ledger publish preview [PROJECT] ...`.
  LedgerPublishPreview(LedgerPublishPreviewRequest)
  /// `ledger publish confirm [PROJECT] --digest SHA256 ...`.
  LedgerPublishConfirm(LedgerPublishConfirmRequest)
  /// `ledger publish sync [PROJECT] ...`.
  LedgerPublishSync(LedgerPublishSyncRequest)
  /// `ledger publish status [PROJECT] ...`.
  LedgerPublishStatus(LedgerPublishStatusRequest)
  /// `ledger report handoffs [PROJECT] ...`.
  LedgerReportHandoffs(LedgerReportHandoffsRequest)
  /// `ledger report progress [PROJECT] ...`.
  LedgerReportProgress(LedgerReportProgressRequest)
  /// `ledger report outcomes [PROJECT] ...`.
  LedgerReportOutcomes(LedgerReportOutcomesRequest)
  /// `ledger report history [PROJECT] ...`.
  LedgerReportHistory(LedgerReportHistoryRequest)
  /// `ledger report rebuild-index [PROJECT] ...`.
  LedgerReportRebuildIndex(LedgerReportRebuildIndexRequest)
  /// `ledger archive complete [PROJECT] ...`.
  LedgerArchiveComplete(LedgerArchiveCompleteRequest)
  /// `ledger archive hold [PROJECT] ...`.
  LedgerArchiveHold(LedgerArchiveHoldRequest)
  /// `ledger archive preview [PROJECT] ...`.
  LedgerArchivePreview(LedgerArchivePreviewRequest)
  /// `ledger archive confirm [PROJECT] ...`.
  LedgerArchiveConfirm(LedgerArchiveConfirmRequest)
  /// `ledger archive compact [PROJECT] ...`.
  LedgerArchiveCompact(LedgerArchiveCompactRequest)
  /// `ledger archive show [PROJECT] ...`.
  LedgerArchiveShow(LedgerArchiveShowRequest)
  /// `ledger archive restore [PROJECT] ...`.
  LedgerArchiveRestore(LedgerArchiveRestoreRequest)
  DictionaryShow(DictionaryShowRequest)
  DictionaryAdd(DictionaryAddRequest)
  DictionaryAlias(DictionaryAliasRequest)
  DictionaryDeprecate(DictionaryDeprecateRequest)
  DictionaryAudit(DictionaryAuditRequest)
  DictionaryFormat(DictionaryFormatRequest)
  Web(WebRequest)
  Token(TokenRequest)
  Desktop(DesktopRequest)
  DesktopInstall(DesktopInstallRequest)
  DesktopUpdate(DesktopUpdateRequest)
  Status(InstanceRequest)
  Stop(InstanceRequest)
  Serve(ServeRequest)
  Mcp(McpRequest)
  Dry(ProviderPermit?, OutputFormat)
  Setup(String?, Bool, InstanceRequest)
  /// Plan a repository change independently of positional registration.
  RepositorySetup(
    @app.RepositoryTarget,
    @app.RepositoryOptions,
    ReviewMode,
    InstanceRequest,
  )
  Doctor(DoctorRequest)
  AgentProviders(AgentProvidersRequest)
  AgentActions(AgentActionsRequest)
  AgentStart(AgentStartRequest)
  AgentSend(AgentSendRequest)
  AgentSessions(AgentSessionsRequest)
  AgentShow(AgentShowRequest)
  AgentCancel(AgentCancelRequest)
  AgentApply(AgentApplyRequest)
  ToolList(ToolListRequest)
  ToolDescribe(ToolDescribeRequest)
  ToolCall(ToolCallRequest)
  DecisionEvaluate(DecisionEvaluateRequest)
  DecisionReplay(DecisionReplayRequest)
  AttestRecord(AttestRecordCliRequest)
  AttestList(AttestListCliRequest)
  AttestShow(AttestShowCliRequest)
  AttestVerify(AttestVerifyCliRequest)
  AttestRevoke(AttestRevokeCliRequest)
  AttestPublish(AttestPublishCliRequest)
  ReleaseStatus(ReleaseStatusCliRequest)
  ReleaseChannels(ReleaseChannelsCliRequest)
  ReleasePromote(ReleasePromoteCliRequest)
  ReleaseVerifyPostRelease(ReleaseVerifyPostReleaseCliRequest)
  FlagList(FlagListCliRequest)
  FlagShow(FlagShowCliRequest)
  FlagSet(FlagSetCliRequest)
  FlagEnable(FlagEnableCliRequest)
  FlagDisable(FlagDisableCliRequest)
  FlagEvaluate(FlagEvaluateCliRequest)
  FlagPublish(FlagPublishCliRequest)
  CampaignBriefing(CampaignBriefingCliRequest)
}

///|
/// The output format of the request.
pub fn Request::format(self : Request) -> OutputFormat {
  match self {
    Help | Version | CommandHelp(_) => Text
    Validate(r) | RulesList(r) | RulesShow(_, r) => r.format
    RulesCheck(_, f)
    | RulesTest(_, f)
    | ProfilesList(f)
    | ProfilesShow(_, f)
    | ConfigShow(f) => f
    Web(r) => r.format
    Token(r) => r.format
    Desktop(r) => r.format
    DesktopInstall(r) => r.format
    DesktopUpdate(r) => r.format
    ProjectAdd(r) => r.instance.format
    WorkspaceCreate(r) => r.instance.format
    WorkspaceRename(r) => r.instance.format
    WorkspaceReset(r) => r.instance.format
    WorkspaceDelete(r) => r.instance.format
    ProjectRemove(_, r)
    | ConfigClaude(r)
    | Setup(_, _, r)
    | RepositorySetup(_, _, _, r)
    | ProjectList(r)
    | ProjectShow(_, r)
    | WorkspaceAdd(_, _, r)
    | WorkspaceForget(_, r)
    | WorkspaceList(_, r)
    | WorkspaceShow(_, r)
    | WorkspaceSources(_, r)
    | RunList(_, r)
    | WorkflowList(_, r)
    | WorkflowValidate(_, r)
    | LedgerList(_, r)
    | Status(r)
    | Stop(r) => r.format
    RunStart(r) => r.instance.format
    RunAdvance(r) => r.instance.format
    RunRecordStep(r) => r.instance.format
    RunShow(r) => r.instance.format
    Automation(r) => r.instance.format
    RunAudit(r) => r.instance.format
    ProductList(r) => r.instance.format
    ProductCreate(r) => r.instance.format
    ProductUpdate(r) => r.instance.format
    ProductArchive(r) => r.instance.format
    ProductRestore(r) => r.instance.format
    ProductBin(r) => r.instance.format
    ProductTrash(r) => r.instance.format
    ProductPurge(r) => r.instance.format
    PlanningList(r) => r.instance.format
    PlanningMap(r) | PlanningUnmap(r) => r.instance.format
    PlanningCounterparts(r) => r.instance.format
    PlanningCreateGitHub(r) => r.instance.format
    WorkflowShow(r) => r.instance.format
    WorkflowEffective(r) => r.instance.format
    IntentStatus(r) => r.instance.format
    IntentAdopt(r) => r.instance.format
    IntentMaterialize(r) => r.instance.format
    IntentReconcile(r) => r.instance.format
    Work(r) => r.instance.format
    LedgerDiscover(r) => r.instance.format
    LedgerRevise(r) => r.instance.format
    LedgerDefer(r) => r.instance.format
    LedgerWithdraw(r) => r.instance.format
    LedgerHandoff(r) => r.instance.format
    LedgerShow(r) => r.instance.format
    LedgerEffort(r) => r.instance.format
    LedgerLink(r) => r.instance.format
    LedgerUnlink(r) => r.instance.format
    LedgerObserve(r) => r.instance.format
    LedgerCorrect(r) => r.instance.format
    LedgerLinks(r) => r.instance.format
    LedgerCheck(r) => r.instance.format
    LedgerRepairPreview(r) => r.instance.format
    LedgerRepairConfirm(r) => r.instance.format
    LedgerRepairUndo(r) => r.instance.format
    LedgerPublishPreview(r) => r.instance.format
    LedgerPublishConfirm(r) => r.instance.format
    LedgerPublishSync(r) => r.instance.format
    LedgerPublishStatus(r) => r.instance.format
    LedgerReportHandoffs(r) => r.instance.format
    LedgerReportProgress(r) => r.instance.format
    LedgerReportOutcomes(r) => r.instance.format
    LedgerReportHistory(r) => r.instance.format
    LedgerReportRebuildIndex(r) => r.instance.format
    LedgerArchiveComplete(r) => r.instance.format
    LedgerArchiveHold(r) => r.instance.format
    LedgerArchivePreview(r) => r.instance.format
    LedgerArchiveConfirm(r) => r.instance.format
    LedgerArchiveCompact(r) => r.instance.format
    LedgerArchiveShow(r) => r.instance.format
    LedgerArchiveRestore(r) => r.instance.format
    Serve(r) => r.format
    Mcp(_) => Text
    Dry(_, format) => format
    Doctor(r) => r.format
    DictionaryShow(r) => r.scope.format
    DictionaryAdd(r) => r.scope.format
    DictionaryAlias(r) => r.scope.format
    DictionaryDeprecate(r) => r.scope.format
    DictionaryAudit(r) => r.scope.format
    DictionaryFormat(r) => r.scope.format
    AgentProviders(r) => r.instance.format
    AgentActions(r) => r.instance.format
    AgentStart(r) => r.instance.format
    AgentSend(r) => r.instance.format
    AgentSessions(r) => r.instance.format
    AgentShow(r) => r.instance.format
    AgentCancel(r) => r.instance.format
    AgentApply(r) => r.instance.format
    ToolList(r) => r.instance.format
    ToolDescribe(r) => r.instance.format
    ToolCall(r) => r.instance.format
    DecisionEvaluate(r) => r.format
    DecisionReplay(r) => r.format
    AttestRecord(r) => r.instance.format
    AttestList(r) => r.instance.format
    AttestShow(r) => r.instance.format
    AttestVerify(r) => r.instance.format
    AttestRevoke(r) => r.instance.format
    AttestPublish(r) => r.instance.format
    ReleaseStatus(r) => r.instance.format
    ReleaseChannels(r) => r.instance.format
    ReleasePromote(r) => r.instance.format
    ReleaseVerifyPostRelease(r) => r.instance.format
    FlagList(r) => r.instance.format
    FlagShow(r) => r.instance.format
    FlagSet(r) => r.instance.format
    FlagEnable(r) => r.instance.format
    FlagDisable(r) => r.instance.format
    FlagEvaluate(r) => r.instance.format
    FlagPublish(r) => r.instance.format
    CampaignBriefing(_) => Text
  }
}

///|
pub extend UsageError with Eq::{not_equal, equal}

///|
pub extend UsageError with @debug.Debug::{to_repr}

///|
pub extend OutputFormat with Eq::{not_equal, equal}

///|
pub extend OutputFormat with @debug.Debug::{to_repr}

///|
pub extend TargetPath with Eq::{not_equal, equal}

///|
pub extend TargetPath with @debug.Debug::{to_repr}

///|
pub extend Targets with Eq::{not_equal, equal}

///|
pub extend Targets with @debug.Debug::{to_repr}

///|
pub extend Related with Eq::{not_equal, equal}

///|
pub extend Related with @debug.Debug::{to_repr}

///|
pub extend RuleOptions with Eq::{not_equal, equal}

///|
pub extend RuleOptions with @debug.Debug::{to_repr}

///|
pub extend ValidateRequest with Eq::{not_equal, equal}

///|
pub extend ValidateRequest with @debug.Debug::{to_repr}

///|
pub extend ProjectAddRequest with Eq::{not_equal, equal}

///|
pub extend WorkspaceCreateRequest with Eq::{not_equal, equal}

///|
pub extend WorkspaceCreateRequest with @debug.Debug::{to_repr}

///|
pub extend WorkspaceRenameRequest with Eq::{not_equal, equal}

///|
pub extend WorkspaceRenameRequest with @debug.Debug::{to_repr}

///|
pub extend WorkspaceResetRequest with Eq::{not_equal, equal}

///|
pub extend WorkspaceResetRequest with @debug.Debug::{to_repr}

///|
pub extend WorkspaceDeleteRequest with Eq::{not_equal, equal}

///|
pub extend WorkspaceDeleteRequest with @debug.Debug::{to_repr}

///|
pub extend DoctorRequest with Eq::{not_equal, equal}

///|
pub extend DoctorRequest with @debug.Debug::{to_repr}

///|
pub extend ProjectAddRequest with @debug.Debug::{to_repr}

///|

///|
pub extend WorkflowShowRequest with Eq::{not_equal, equal}

///|
pub extend WorkflowShowRequest with @debug.Debug::{to_repr}

///|
pub extend WorkflowEffectiveRequest with Eq::{not_equal, equal}

///|
pub extend WorkflowEffectiveRequest with @debug.Debug::{to_repr}

///|
pub extend IntentStatusRequest with Eq::{not_equal, equal}

///|
pub extend IntentStatusRequest with @debug.Debug::{to_repr}

///|
pub extend IntentAdoptRequest with Eq::{not_equal, equal}

///|
pub extend IntentAdoptRequest with @debug.Debug::{to_repr}

///|
pub extend IntentMaterializeRequest with Eq::{not_equal, equal}

///|
pub extend IntentMaterializeRequest with @debug.Debug::{to_repr}

///|
pub extend IntentReconcileRequest with Eq::{not_equal, equal}

///|
pub extend IntentReconcileRequest with @debug.Debug::{to_repr}

///|
pub extend Request with Eq::{not_equal, equal}

///|
pub extend Request with @debug.Debug::{to_repr}
