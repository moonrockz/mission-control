///|
/// The local identifier of a trigger.
#derive(Eq, Hash, Compare, Debug)
struct TriggerId {
  text : String
}

///|
/// Returns the local identifier of a trigger as text.
pub fn TriggerId::to_string(self : TriggerId) -> String {
  self.text
}

///|
/// The registry name of a check, repository or root.
#derive(Eq, Hash, Compare, Debug)
struct TriggerRef {
  text : String
}

///|
/// Returns the registry name of a check, repository or root as text.
pub fn TriggerRef::to_string(self : TriggerRef) -> String {
  self.text
}

///|
/// The relative glob under a subscribed root.
#derive(Eq, Hash, Compare, Debug)
struct TriggerPattern {
  text : String
}

///|
/// Returns the relative glob under a subscribed root as text.
pub fn TriggerPattern::to_string(self : TriggerPattern) -> String {
  self.text
}

///|
/// The nonblank template for an item or an issue.
#derive(Eq, Hash, Compare, Debug)
struct TriggerTemplate {
  text : String
}

///|
/// Returns the nonblank template for an item or an issue as text.
pub fn TriggerTemplate::to_string(self : TriggerTemplate) -> String {
  self.text
}

///|
/// The time zone name for a clock provider.
#derive(Eq, Hash, Compare, Debug)
struct TriggerZone {
  text : String
}

///|
/// Returns the time zone name for a clock provider as text.
pub fn TriggerZone::to_string(self : TriggerZone) -> String {
  self.text
}

///|
/// The local time in HH:MM format.
#derive(Eq, Hash, Compare, Debug)
struct TriggerTime {
  text : String
}

///|
/// Returns the local time in HH:MM format as text.
pub fn TriggerTime::to_string(self : TriggerTime) -> String {
  self.text
}

///|
/// The SHA-256 digest of a canonical trigger.
#derive(Eq, Hash, Compare, Debug)
struct TriggerRevision {
  text : String
}

///|
/// Returns the SHA-256 digest of a canonical trigger as text.
pub fn TriggerRevision::to_string(self : TriggerRevision) -> String {
  self.text
}

///|
/// The project, workflow path and local rule identifier.
#derive(Eq, Hash, Compare, Debug)
struct TriggerIdentity {
  text : String
}

///|
/// Returns the project, workflow path and local rule identifier as text.
pub fn TriggerIdentity::to_string(self : TriggerIdentity) -> String {
  self.text
}

///|
/// A positive interval, exact to the millisecond.
#derive(Eq, Compare, Debug)
struct TriggerDuration {
  value : Int64
}

///|
/// Returns the interval in milliseconds.
pub fn TriggerDuration::millis(self : TriggerDuration) -> Int64 {
  self.value
}

///|
/// A health state of a run.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerHealth {
  OffPlan
  Stuck
  Drifting
  OnPlan
  Idle
}

///|
/// A branch budget.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerBudget {
  Lines
  Commits
}

///|
/// A result of a check.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerCheckResult {
  Pending
  Passed
  Failed
  Cancelled
  Skipped
}

///|
/// A kind of file change.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerFileChange {
  Added
  Modified
  Deleted
  Renamed
}

///|
/// A local day of a schedule.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerWeekday {
  Monday
  Tuesday
  Wednesday
  Thursday
  Friday
  Saturday
  Sunday
}

///|
/// A requested execution policy, in order of increasing restriction.
#derive(Eq, Compare, Debug)
pub(all) enum TriggerPolicy {
  Automatic
  Notify
  Approval
  Prohibited
}

///|
/// A filter on an observed fact. A missing fact cannot satisfy a filter.
#derive(Eq, Debug)
pub(all) enum TriggerCondition {
  Stage(StageId)
  Step(StepId)
  Health(TriggerHealth)
  CheckResult(TriggerCheckResult)
  ArtifactStatus(ArtifactKind, ContractStatus)
}

///|
/// A request to observe relative paths. The root name grants no access.
#derive(Eq, Debug)
pub struct TriggerFiles {
  root : TriggerRef
  patterns : ReadOnlyArray[TriggerPattern]
  exclude : ReadOnlyArray[TriggerPattern]
  changes : ReadOnlyArray[TriggerFileChange]
  debounce : TriggerDuration?
}

///|
/// A local calendar slot. The clock provider must support the zone.
#derive(Eq, Debug)
pub struct TriggerSchedule {
  time : TriggerTime
  weekdays : ReadOnlyArray[TriggerWeekday]
  zone : TriggerZone
}

///|
/// The single event that can start a trigger evaluation.
#derive(Eq, Debug)
pub(all) enum TriggerSource {
  RunStarted
  RunStageEntered(StageId?)
  RunStepRecorded(StepId?)
  RunBlocked
  RunCompleted
  RunCancelled
  RunHealthChanged(TriggerHealth)
  RunBudgetExceeded(TriggerBudget?)
  PrChecksChanged(TriggerCheckResult?)
  FilesystemChanged(TriggerFiles)
  TimeElapsed(TriggerDuration, TriggerCondition)
  TimeSchedule(TriggerSchedule)
}

///|
/// A requested action. The executor resolves references and checks rights.
#derive(Eq, Debug)
pub(all) enum TriggerAction {
  RunCheck(TriggerRef)
  EnlistAgent(Role)
  CreateActionItem(TriggerTemplate)
  OpenIssue(TriggerRef, TriggerTemplate)
  DraftImprovement(TriggerDraft)
}

///|
/// A complete validated rule, without its file location or merge history.
#derive(Eq, Debug)
pub struct Trigger {
  id : TriggerId
  enabled : Bool
  overridable : Bool
  source : TriggerSource
  conditions : ReadOnlyArray[TriggerCondition]
  action : TriggerAction
  policy : TriggerPolicy
  cooldown : TriggerDuration?
}

///|
/// A declaration and its one-based line in a workflow pack.
#derive(Eq, Debug)
pub struct TriggerDeclaration {
  rule : Trigger
  line : Int32
}

///|
/// A change pack can supply a complete rule or restrict an inherited one.
#derive(Eq, Debug)
pub enum TriggerChange {
  Declare(TriggerDeclaration)
  Restrict(TriggerRestriction)
}

///|
/// Additional limits on an inherited rule. An omitted field keeps its value.
#derive(Eq, Debug)
pub struct TriggerRestriction {
  id : TriggerId
  line : Int32
  disable : Bool
  conditions : ReadOnlyArray[TriggerCondition]
  policy : TriggerPolicy?
  cooldown : TriggerDuration?
}

///|
/// A child can name only its own run. Independent plans need a concrete target.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum DraftTarget {
  Current
  Product(TriggerRef)
  Work(TriggerRef)
}

///|
/// Revisions and proposed content are pinned along with the action.
#derive(Eq, Hash, Compare, Debug)
pub struct TriggerDraft {
  target : DraftTarget
  learnings : ReadOnlyArray[String]
  change : TriggerTemplate
  measure : TriggerTemplate
}
