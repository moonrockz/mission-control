// Wire DTOs for `list_runs` (design RUN-5).
//
// Each union uses the coding-standards union encoding: an object with the
// constructor name as its one key for a case with a payload, or the
// constructor name in a string for a case without a payload. A time is a
// `UnixMillis`, which is a JSON string.

///|
/// A rule of the name of an OpenSpec change folder.
#derive(Eq, Debug)
pub(all) enum ChangeNameRule {
  /// The text is empty.
  Empty
  /// The text has more than 255 characters.
  TooLong
  /// The text has whitespace, a control character, `/` or `\`.
  Character
  /// The text is `.`, `..` or `archive`. The folder `archive` keeps the
  /// changes that are done, so it is not a change.
  Reserved
}

///|
/// Raised when a text is not the name of an OpenSpec change folder.
#derive(Eq, Debug)
pub(all) suberror ChangeNameError {
  /// The text, and the first rule that it breaks.
  InvalidChangeName(text~ : String, rule~ : ChangeNameRule)
}

///|
let max_change_name_len : Int32 = 255

///|
/// The name of a folder in `openspec/changes/`, such as `add-shell-strip-and-home`.
/// The name is never `archive`, so an archive folder is never a change. The
/// order of names is the order of their code points.
#derive(Eq, Hash, Debug)
struct ChangeName {
  text : String
}

///|
/// Parses the name of a change folder: 1 to 255 characters, with no
/// whitespace, control character, `/` or `\`, and not `.`, `..` or `archive`.
pub fn ChangeName::ChangeName(
  text : String,
) -> ChangeName raise ChangeNameError {
  let mut count = 0
  for c in text {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7f || c == '/' || c == '\\' {
      raise InvalidChangeName(text~, rule=Character)
    }
    count += 1
  }
  guard count >= 1 else { raise InvalidChangeName(text~, rule=Empty) }
  guard count <= max_change_name_len else {
    raise InvalidChangeName(text~, rule=TooLong)
  }
  guard !(text is ("." | ".." | "archive")) else {
    raise InvalidChangeName(text~, rule=Reserved)
  }
  { text, }
}

///|
/// The name text.
pub fn ChangeName::to_string(self : ChangeName) -> String {
  self.text
}

///|
pub impl Show for ChangeName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for ChangeName with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for ChangeName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ChangeName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ChangeName::ChangeName(text) catch {
    InvalidChangeName(text~, rule~) => {
      let problem = match rule {
        Empty => "is empty"
        TooLong => "has more than \{max_change_name_len} characters"
        Character => "has whitespace, a control character, / or \\"
        Reserved => "is reserved"
      }
      raise path.error("the change name \"\{text}\" \{problem}")
    }
  }
}

///|
/// Raised when a text is not the name of a run.
#derive(Eq, Debug)
pub(all) suberror RunNameError {
  /// The text, and the first rule that it breaks. A run name has the rules of
  /// a line name.
  InvalidRunName(text~ : String, rule~ : LineNameRule)
}

///|
/// The name of a run: the change name of a `Change` run, the part after
/// `campaign/` of a campaign branch, or the branch name. The order of names is
/// the order of their code points.
#derive(Eq, Hash, Debug)
struct RunName {
  text : String
}

///|
/// Parses a run name: 1 to 255 characters, with no whitespace or control
/// character.
pub fn RunName::RunName(text : String) -> RunName raise RunNameError {
  ignore(LineName::LineName(text)) catch {
    InvalidLineName(text~, rule~) => raise InvalidRunName(text~, rule~)
  }
  { text, }
}

///|
/// The run name of a change.
pub fn RunName::of_change(change : ChangeName) -> RunName {
  { text: change.text, }
}

///|
/// The run name of a branch: the branch name.
pub fn RunName::of_branch(branch : LineName) -> RunName {
  { text: branch.to_string(), }
}

///|
/// The name text.
pub fn RunName::to_string(self : RunName) -> String {
  self.text
}

///|
pub impl Show for RunName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for RunName with fn compare(self, other) {
  compare_code_points(self.text, other.text)
}

///|
pub impl ToJson for RunName with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for RunName with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  RunName::RunName(text) catch {
    InvalidRunName(text~, rule~) =>
      raise path.error("the run name \"\{text}\" \{line_name_problem(rule)}")
  }
}

///|
fn line_name_problem(rule : LineNameRule) -> String {
  match rule {
    Empty => "is empty"
    TooLong => "has more than \{max_line_name_len} characters"
    WhitespaceOrControl => "has whitespace or a control character"
  }
}

///|
/// Raised when a number is not the number of a pull request.
#derive(Eq, Debug)
pub(all) suberror PullRequestNumberError {
  /// The number is less than 1.
  BelowOne(Int32)
}

///|
/// The number of a pull request, such as `121`. It is 1 or more.
#derive(Eq, Compare, Hash, Debug)
struct PullRequestNumber {
  value : Int32
}

///|
/// Makes the number of a pull request from a number that is 1 or more.
pub fn PullRequestNumber::PullRequestNumber(
  value : Int32,
) -> PullRequestNumber raise PullRequestNumberError {
  guard value >= 1 else { raise BelowOne(value) }
  { value, }
}

///|
/// The number.
pub fn PullRequestNumber::to_int(self : PullRequestNumber) -> Int32 {
  self.value
}

///|
pub impl Show for PullRequestNumber with fn output(self, logger) {
  logger.write_string("#\{self.value}")
}

///|
pub impl ToJson for PullRequestNumber with fn to_json(self) {
  Json::number(self.value.to_double())
}

///|
pub impl @json.FromJson for PullRequestNumber with fn from_json(json, path) {
  let value : Int32 = @json.from_json(json, path~)
  PullRequestNumber::PullRequestNumber(value) catch {
    BelowOne(value) =>
      raise path.error("the pull request number \{value} is less than 1")
  }
}

///|
/// An open pull request of a project.
#derive(Eq, Debug)
pub(all) struct PullRequest {
  number : PullRequestNumber
  /// The title as GitHub gives it. It is free text.
  title : String
  /// True when the pull request is a draft.
  draft : Bool
  /// The web address as GitHub gives it. The UI only opens it.
  url : String
  /// The name of the head branch.
  head_branch : LineName
}

///|
pub impl ToJson for PullRequest with fn to_json(self) {
  Json::object({
    "number": self.number.to_json(),
    "title": Json::string(self.title),
    "draft": Json::boolean(self.draft),
    "url": Json::string(self.url),
    "head_branch": self.head_branch.to_json(),
  })
}

///|
pub impl @json.FromJson for PullRequest with fn from_json(json, path) {
  {
    number: required_field(json, path, "number"),
    title: required_field(json, path, "title"),
    draft: required_field(json, path, "draft"),
    url: required_field(json, path, "url"),
    head_branch: required_field(json, path, "head_branch"),
  }
}

///|
/// A pull request that merged.
#derive(Eq, Debug)
pub(all) struct Merge {
  number : PullRequestNumber
  /// The title as GitHub gives it. It is free text.
  title : String
  /// The web address as GitHub gives it. The UI only opens it.
  url : String
  merged_at : UnixMillis
}

///|
pub impl ToJson for Merge with fn to_json(self) {
  Json::object({
    "number": self.number.to_json(),
    "title": Json::string(self.title),
    "url": Json::string(self.url),
    "merged_at": self.merged_at.to_json(),
  })
}

///|
pub impl @json.FromJson for Merge with fn from_json(json, path) {
  {
    number: required_field(json, path, "number"),
    title: required_field(json, path, "title"),
    url: required_field(json, path, "url"),
    merged_at: required_field(json, path, "merged_at"),
  }
}

///|
/// The source of the data from GitHub.
#derive(Eq, Debug)
pub(all) enum GitHubAdapter {
  /// The `gh` command with its own login.
  GhCli
}

///|
pub impl ToJson for GitHubAdapter with fn to_json(self) {
  match self {
    GhCli => Json::string("GhCli")
  }
}

///|
pub impl @json.FromJson for GitHubAdapter with fn from_json(json, path) {
  match json {
    String("GhCli") => GhCli
    _ => raise path.error("expected \"GhCli\" for GitHubAdapter")
  }
}

///|
/// Whether the server knows the pull requests of a project.
#derive(Eq, Debug)
pub(all) enum PullRequestState {
  /// The server read the pull requests from this source.
  Known(GitHubAdapter)
  /// The server could not read the pull requests. The text is the reason for
  /// people, such as that `gh` is missing.
  Unknown(String)
}

///|
pub impl ToJson for PullRequestState with fn to_json(self) {
  match self {
    Known(adapter) => Json::object({ "Known": adapter.to_json() })
    Unknown(reason) => Json::object({ "Unknown": Json::string(reason) })
  }
}

///|
pub impl @json.FromJson for PullRequestState with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected an object with one key for PullRequestState")
  }
  let (name, payload, at) = single_case(cases, path, "PullRequestState")
  match name {
    "Known" => Known(@json.from_json(payload, path=at))
    "Unknown" => Unknown(@json.from_json(payload, path=at))
    _ => raise at.error("unknown PullRequestState variant \"\{name}\"")
  }
}

///|
/// Where the time of the last update of the base comes from.
#derive(Eq, Debug)
pub(all) enum BaseTimeSource {
  /// The reflog of the base reference.
  Reflog
  /// The committer time of the tip of the base, because the base has no
  /// reflog.
  TipCommit
}

///|
pub impl ToJson for BaseTimeSource with fn to_json(self) {
  match self {
    Reflog => Json::string("Reflog")
    TipCommit => Json::string("TipCommit")
  }
}

///|
pub impl @json.FromJson for BaseTimeSource with fn from_json(json, path) {
  match json {
    String("Reflog") => Reflog
    String("TipCommit") => TipCommit
    _ =>
      raise path.error(
        "expected \"Reflog\" or \"TipCommit\" for BaseTimeSource",
      )
  }
}

///|
/// The kind of a run.
#derive(Eq, Debug)
pub(all) enum RunKind {
  /// A branch whose name starts with `spike/`.
  Spike
  /// A branch whose name starts with `campaign/`, or whose commits change two
  /// or more change folders.
  Campaign
  /// A branch whose commits change one change folder, or a change with no
  /// branch.
  Change
  /// A branch in no flow.
  Branch
}

///|
let run_kinds : ReadOnlyArray[RunKind] = [Spike, Campaign, Change, Branch]

///|
fn RunKind::name(self : RunKind) -> String {
  match self {
    Spike => "Spike"
    Campaign => "Campaign"
    Change => "Change"
    Branch => "Branch"
  }
}

///|
pub impl ToJson for RunKind with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl @json.FromJson for RunKind with fn from_json(json, path) {
  guard json is String(text) &&
    run_kinds.iter().find_first(kind => kind.name() == text) is Some(kind) else {
    raise path.error(
      "expected \"Spike\", \"Campaign\", \"Change\" or \"Branch\" for RunKind",
    )
  }
  kind
}

///|
/// The health of a run.
#derive(Eq, Debug)
pub(all) enum RunHealth {
  /// Too many commits or requirement lines after the last delivery commit.
  OffPlan
  /// Each task is ticked, and the change is not archived.
  Stuck
  /// Requirements grow, and the run has no open pull request.
  Drifting
  /// No other health applies.
  OnPlan
  /// The run did not start, or has no new commit for some days.
  Idle
}

///|
/// Each health in the order of runs: `OffPlan` first.
pub let run_healths : ReadOnlyArray[RunHealth] = [
  OffPlan,
  Stuck,
  Drifting,
  OnPlan,
  Idle,
]

///|
/// The place of the health in the order of runs: 0 for `OffPlan`.
fn RunHealth::rank(self : RunHealth) -> Int32 {
  match self {
    OffPlan => 0
    Stuck => 1
    Drifting => 2
    OnPlan => 3
    Idle => 4
  }
}

///|
fn RunHealth::name(self : RunHealth) -> String {
  match self {
    OffPlan => "OffPlan"
    Stuck => "Stuck"
    Drifting => "Drifting"
    OnPlan => "OnPlan"
    Idle => "Idle"
  }
}

///|
/// The health as people read it, such as `Off plan`.
pub fn RunHealth::label(self : RunHealth) -> String {
  match self {
    OffPlan => "Off plan"
    Stuck => "Stuck"
    Drifting => "Drifting"
    OnPlan => "On plan"
    Idle => "Idle"
  }
}

// The thresholds of the health of a run. They are a first guess (decision
// 0021), so they are named here, in one place. The server decides the health
// with them, and the UI draws the budget of a run with them.

///|
/// A run with more commits than this after its last delivery commit is
/// `OffPlan`.
pub let off_plan_commits : Int32 = 5

///|
/// A run with more requirement lines than this after its last delivery commit
/// is `OffPlan`.
pub let off_plan_requirement_lines : Int32 = 2000

///|
/// A run with no open pull request and this many commits or more after its
/// last delivery commit is `Drifting`.
pub let drifting_commits : Int32 = 3

///|
/// A run with no open pull request and this many requirement lines or more
/// after its last delivery commit is `Drifting`.
pub let drifting_requirement_lines : Int32 = 1000

///|
/// A run whose last commit is older than this, in milliseconds (3 days), is
/// `Idle`.
pub let idle_after_millis : Int64 = 3L * 24L * 60L * 60L * 1000L

///|
pub impl ToJson for RunHealth with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl @json.FromJson for RunHealth with fn from_json(json, path) {
  guard json is String(text) &&
    run_healths.iter().find_first(health => health.name() == text)
    is Some(health) else {
    raise path.error(
      "expected \"OffPlan\", \"Stuck\", \"Drifting\", \"OnPlan\" or \"Idle\" for RunHealth",
    )
  }
  health
}

///|
/// Raised when the counts are not the tasks of a change.
#derive(Eq, Debug)
pub(all) suberror ChangeTasksError {
  /// A count is less than 0, or more tasks are ticked than the change has.
  InvalidChangeTasks(change~ : ChangeName, ticked~ : Int32, total~ : Int32)
}

///|
/// The ticked tasks and all tasks of one change. 0 <= ticked <= total.
#derive(Eq, Debug)
pub struct ChangeTasks {
  change : ChangeName
  ticked : Int32
  total : Int32
}

///|
/// Makes the tasks of a change. `ticked` is 0 or more, and `total` is
/// `ticked` or more.
pub fn ChangeTasks::ChangeTasks(
  change : ChangeName,
  ticked~ : Int32,
  total~ : Int32,
) -> ChangeTasks raise ChangeTasksError {
  guard ticked >= 0 && total >= ticked else {
    raise InvalidChangeTasks(change~, ticked~, total~)
  }
  { change, ticked, total, }
}

///|
/// The tasks of a change that has no `tasks.md`: 0 of 0.
pub fn ChangeTasks::no_file(change : ChangeName) -> ChangeTasks {
  { change, ticked: 0, total: 0, }
}

///|
pub impl ToJson for ChangeTasks with fn to_json(self) {
  Json::object({
    "change": self.change.to_json(),
    "ticked": Json::number(self.ticked.to_double()),
    "total": Json::number(self.total.to_double()),
  })
}

///|
pub impl @json.FromJson for ChangeTasks with fn from_json(json, path) {
  let change : ChangeName = required_field(json, path, "change")
  let ticked : Int32 = required_field(json, path, "ticked")
  let total : Int32 = required_field(json, path, "total")
  ChangeTasks::ChangeTasks(change, ticked~, total~) catch {
    InvalidChangeTasks(..) =>
      raise path.error(
        "the tasks of \"\{change}\" are not 0 <= ticked <= total: \{ticked} of \{total}",
      )
  }
}

///|
/// A count of a run size.
#derive(Eq, Debug)
pub(all) enum RunSizeField {
  Commits
  RequirementLines
  DeliveryLines
  CommitsAfterDelivery
  RequirementLinesAfterDelivery
}

///|
/// The JSON key of the count.
fn RunSizeField::key(self : RunSizeField) -> String {
  match self {
    Commits => "commits"
    RequirementLines => "requirement_lines"
    DeliveryLines => "delivery_lines"
    CommitsAfterDelivery => "commits_after_delivery"
    RequirementLinesAfterDelivery => "requirement_lines_after_delivery"
  }
}

///|
/// Raised when the counts are not the size of a run.
#derive(Eq, Debug)
pub(all) suberror RunSizeError {
  /// A count is less than 0.
  BelowZero(field~ : RunSizeField, value~ : Int32)
  /// A count after the last delivery commit is more than the whole count.
  AfterDeliveryAboveWhole(field~ : RunSizeField, after~ : Int32, whole~ : Int32)
  /// There are lines with no commit: lines and 0 commits, or requirement
  /// lines after the last delivery commit and 0 commits after it.
  LinesWithoutCommits(field~ : RunSizeField)
}

///|
/// The size of a branch run. A requirement line is a line that a commit adds
/// under `openspec/changes/`, except under `openspec/changes/archive/`. Each
/// other added line is a delivery line. Merge commits and removed lines do
/// not count.
#derive(Eq, Debug)
pub struct RunSize {
  commits : Int32
  requirement_lines : Int32
  delivery_lines : Int32
  commits_after_delivery : Int32
  requirement_lines_after_delivery : Int32
}

///|
/// Makes the size of a run. Each count is 0 or more, a count after the last
/// delivery commit is not more than the whole count, and no lines come
/// without a commit.
pub fn RunSize::RunSize(
  commits~ : Int32,
  requirement_lines~ : Int32,
  delivery_lines~ : Int32,
  commits_after_delivery~ : Int32,
  requirement_lines_after_delivery~ : Int32,
) -> RunSize raise RunSizeError {
  for
    count in [
      (Commits, commits),
      (RequirementLines, requirement_lines),
      (DeliveryLines, delivery_lines),
      (CommitsAfterDelivery, commits_after_delivery),
      (RequirementLinesAfterDelivery, requirement_lines_after_delivery),
    ] {
    guard count.1 >= 0 else { raise BelowZero(field=count.0, value=count.1) }
  }
  guard commits_after_delivery <= commits else {
    raise AfterDeliveryAboveWhole(
      field=CommitsAfterDelivery,
      after=commits_after_delivery,
      whole=commits,
    )
  }
  guard requirement_lines_after_delivery <= requirement_lines else {
    raise AfterDeliveryAboveWhole(
      field=RequirementLinesAfterDelivery,
      after=requirement_lines_after_delivery,
      whole=requirement_lines,
    )
  }
  guard commits > 0 || requirement_lines + delivery_lines == 0 else {
    raise LinesWithoutCommits(field=Commits)
  }
  guard commits_after_delivery > 0 || requirement_lines_after_delivery == 0 else {
    raise LinesWithoutCommits(field=CommitsAfterDelivery)
  }
  {
    commits,
    requirement_lines,
    delivery_lines,
    commits_after_delivery,
    requirement_lines_after_delivery,
  }
}

///|
pub impl ToJson for RunSize with fn to_json(self) {
  Json::object({
    "commits": Json::number(self.commits.to_double()),
    "requirement_lines": Json::number(self.requirement_lines.to_double()),
    "delivery_lines": Json::number(self.delivery_lines.to_double()),
    "commits_after_delivery": Json::number(
      self.commits_after_delivery.to_double(),
    ),
    "requirement_lines_after_delivery": Json::number(
      self.requirement_lines_after_delivery.to_double(),
    ),
  })
}

///|
pub impl @json.FromJson for RunSize with fn from_json(json, path) {
  let commits : Int32 = required_field(json, path, "commits")
  let requirement_lines : Int32 = required_field(
    json, path, "requirement_lines",
  )
  let delivery_lines : Int32 = required_field(json, path, "delivery_lines")
  let commits_after_delivery : Int32 = required_field(
    json, path, "commits_after_delivery",
  )
  let requirement_lines_after_delivery : Int32 = required_field(
    json, path, "requirement_lines_after_delivery",
  )
  RunSize::RunSize(
    commits~,
    requirement_lines~,
    delivery_lines~,
    commits_after_delivery~,
    requirement_lines_after_delivery~,
  ) catch {
    BelowZero(field~, value~) =>
      raise path.error("the count \{field.key()} is less than 0: \{value}")
    AfterDeliveryAboveWhole(field~, after~, whole~) =>
      raise path.error(
        "the count \{field.key()} is more than the whole count: \{after} > \{whole}",
      )
    LinesWithoutCommits(field~) =>
      raise path.error("the size has lines but \{field.key()} is 0")
  }
}

///|
/// A rule of a run.
#derive(Eq, Debug)
pub(all) enum RunRule {
  /// A run with no branch is not of the kind `Change`.
  NoBranchNotChange
  /// A run with no branch does not name exactly one change.
  NoBranchChanges
  /// A run with no branch has a size or a pull request.
  NoBranchWithBranchFacts
  /// A branch run has no size.
  BranchWithoutSize
  /// The pull request of a run has a different head branch.
  PullRequestOfOtherBranch
}

///|
fn RunRule::problem(self : RunRule) -> String {
  match self {
    NoBranchNotChange => "has no branch and is not a Change run"
    NoBranchChanges => "has no branch and does not name exactly one change"
    NoBranchWithBranchFacts => "has no branch but has a size or a pull request"
    BranchWithoutSize => "has a branch but no size"
    PullRequestOfOtherBranch => "has a pull request of a different branch"
  }
}

///|
/// Raised when the facts are not a run.
#derive(Eq, Debug)
pub(all) suberror RunError {
  /// The name of the run, and the first rule that it breaks.
  InvalidRun(name~ : RunName, rule~ : RunRule)
}

///|
/// A piece of work in flight: an OpenSpec change, a campaign, a spike or a
/// branch in no flow.
#derive(Eq, Debug)
pub struct Run {
  name : RunName
  kind : RunKind
  /// The branch, or `None` for a change on the base with no branch.
  branch : LineName?
  /// The tasks of each change that the run names, in the order of the names.
  changes : ReadOnlyArray[ChangeTasks]
  /// The size of a branch run, or `None` for a run with no branch.
  size : RunSize?
  last_commit_at : UnixMillis
  /// The open pull request of the branch in the same repository.
  pull_request : PullRequest?
  health : RunHealth
  /// Optional matching live workflow run overlay (design LRUN-4).
  live : LiveRunOverlay?
}

///|
/// Makes a run. A run with no branch is a `Change` run with one change, no
/// size and no pull request. A branch run has a size, and its pull request
/// has the branch as its head.
pub fn Run::Run(
  name~ : RunName,
  kind~ : RunKind,
  branch~ : LineName?,
  changes~ : ReadOnlyArray[ChangeTasks],
  size~ : RunSize?,
  last_commit_at~ : UnixMillis,
  pull_request~ : PullRequest?,
  health~ : RunHealth,
  live? : LiveRunOverlay,
) -> Run raise RunError {
  match branch {
    None => {
      guard kind is Change else {
        raise InvalidRun(name~, rule=NoBranchNotChange)
      }
      guard changes.length() == 1 else {
        raise InvalidRun(name~, rule=NoBranchChanges)
      }
      guard size is None && pull_request is None else {
        raise InvalidRun(name~, rule=NoBranchWithBranchFacts)
      }
    }
    Some(branch) => {
      guard size is Some(_) else {
        raise InvalidRun(name~, rule=BranchWithoutSize)
      }
      if pull_request is Some(pull_request) {
        guard pull_request.head_branch == branch else {
          raise InvalidRun(name~, rule=PullRequestOfOtherBranch)
        }
      }
    }
  }
  {
    name,
    kind,
    branch,
    changes,
    size,
    last_commit_at,
    pull_request,
    health,
    live,
  }
}

///|
/// Returns a copy of this run with `live` overlay attached or replaced.
pub fn Run::with_live(self : Run, live : LiveRunOverlay?) -> Run {
  { ..self, live, }
}

///|
/// The order of runs: by health in the order `OffPlan`, `Stuck`, `Drifting`,
/// `OnPlan`, `Idle`, then by the time of the last commit, newest first, then
/// by the name in code-point order. The result is less than 0 when `self` is
/// first.
pub fn Run::compare(self : Run, other : Run) -> Int32 {
  let by_health = Compare::compare(self.health.rank(), other.health.rank())
  guard by_health == 0 else { return by_health }
  let by_time = Compare::compare(other.last_commit_at, self.last_commit_at)
  guard by_time == 0 else { return by_time }
  Compare::compare(self.name, other.name)
}

///|
/// Compares two texts by their code points. `String::compare` puts a shorter
/// text first, and compares UTF-16 code units, so it is not this order.
fn compare_code_points(a : String, b : String) -> Int32 {
  let left : Array[Char] = a.iter().collect()
  let right : Array[Char] = b.iter().collect()
  let common = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  for i in 0..<common {
    let by_char = Compare::compare(left[i].to_int(), right[i].to_int())
    guard by_char == 0 else { return by_char }
  }
  Compare::compare(left.length(), right.length())
}

///|
pub impl ToJson for Run with fn to_json(self) {
  let fields : Map[String, Json] = {
    "name": self.name.to_json(),
    "kind": self.kind.to_json(),
    "changes": Json::array(self.changes.iter().map(c => c.to_json()).collect()),
    "last_commit_at": self.last_commit_at.to_json(),
    "health": self.health.to_json(),
  }
  if self.branch is Some(branch) {
    fields["branch"] = branch.to_json()
  }
  if self.size is Some(size) {
    fields["size"] = size.to_json()
  }
  if self.pull_request is Some(pull_request) {
    fields["pull_request"] = pull_request.to_json()
  }
  if self.live is Some(live) {
    fields["live"] = live.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for Run with fn from_json(json, path) {
  let name : RunName = required_field(json, path, "name")
  let changes : Array[ChangeTasks] = required_field(json, path, "changes")
  let kind : RunKind = required_field(json, path, "kind")
  let branch : LineName? = optional_field(json, path, "branch")
  let size : RunSize? = optional_field(json, path, "size")
  let last_commit_at : UnixMillis = required_field(json, path, "last_commit_at")
  let pull_request : PullRequest? = optional_field(json, path, "pull_request")
  let health : RunHealth = required_field(json, path, "health")
  let live : LiveRunOverlay? = optional_field(json, path, "live")
  Run::Run(
    name~,
    kind~,
    branch~,
    changes=ReadOnlyArray::from_array(changes),
    size~,
    last_commit_at~,
    pull_request~,
    health~,
    live?,
  ) catch {
    InvalidRun(rule~, ..) =>
      raise path.error("the run \"\{name}\" \{rule.problem()}")
  }
}

///|
/// Why a run is parked (design RUN-6).
#derive(Eq, Debug)
pub(all) enum ParkedReason {
  /// The branch is the head of this merged pull request of the same
  /// repository, and it has no open pull request.
  Merged(PullRequestNumber)
  /// The branch has no commit in the last 3 days, or the change on the base
  /// has the health `Idle`.
  Idle
}

///|
pub impl ToJson for ParkedReason with fn to_json(self) {
  match self {
    Merged(number) => Json::object({ "Merged": number.to_json() })
    Idle => Json::string("Idle")
  }
}

///|
pub impl @json.FromJson for ParkedReason with fn from_json(json, path) {
  match json {
    String("Idle") => Idle
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "ParkedReason")
      guard name == "Merged" else {
        raise at.error("unknown ParkedReason variant \"\{name}\"")
      }
      Merged(@json.from_json(payload, path=at))
    }
    _ =>
      raise path.error("expected \"Idle\" or {\"Merged\": n} for ParkedReason")
  }
}

///|
/// What a parked run is: a branch, or a change on the base with no branch.
#derive(Eq, Debug)
pub(all) enum ParkedSubject {
  Branch(LineName)
  BaseChange(ChangeName)
}

///|
/// Raised when the facts are not a parked run.
#derive(Eq, Debug)
pub(all) suberror ParkedRunError {
  /// A change on the base has no branch, so no pull request of it merged.
  MergedWithoutBranch(ChangeName)
}

///|
/// A run that the server parked: a branch whose pull request merged, or a run
/// with no recent work. The server did not read its commits, so it has no
/// kind, size or tasks.
#derive(Eq, Debug)
pub struct ParkedRun {
  subject : ParkedSubject
  /// The committer time of the tip of the branch, or of the last commit of the
  /// base that changed the change folder.
  last_commit_at : UnixMillis
  reason : ParkedReason
}

///|
/// Makes a parked run. Only a branch can have the reason `Merged`.
pub fn ParkedRun::ParkedRun(
  subject~ : ParkedSubject,
  last_commit_at~ : UnixMillis,
  reason~ : ParkedReason,
) -> ParkedRun raise ParkedRunError {
  if subject is BaseChange(change) && reason is Merged(_) {
    raise MergedWithoutBranch(change)
  }
  { subject, last_commit_at, reason, }
}

///|
/// The name of the parked run: the branch name, or the change name.
pub fn ParkedRun::name(self : ParkedRun) -> RunName {
  match self.subject {
    Branch(branch) => RunName::of_branch(branch)
    BaseChange(change) => RunName::of_change(change)
  }
}

///|
/// The branch of the parked run, or `None` for a change on the base.
pub fn ParkedRun::branch(self : ParkedRun) -> LineName? {
  match self.subject {
    Branch(branch) => Some(branch)
    BaseChange(_) => None
  }
}

///|
/// The order of parked runs: by the time of the last commit, newest first,
/// then by the name in code-point order. The result is less than 0 when `self`
/// is first.
pub fn ParkedRun::compare(self : ParkedRun, other : ParkedRun) -> Int32 {
  let by_time = Compare::compare(other.last_commit_at, self.last_commit_at)
  guard by_time == 0 else { return by_time }
  Compare::compare(self.name(), other.name())
}

///|
pub impl ToJson for ParkedRun with fn to_json(self) {
  let fields : Map[String, Json] = {
    "last_commit_at": self.last_commit_at.to_json(),
    "reason": self.reason.to_json(),
  }
  match self.subject {
    Branch(branch) => fields["branch"] = branch.to_json()
    BaseChange(change) => fields["change"] = change.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for ParkedRun with fn from_json(json, path) {
  let branch : LineName? = optional_field(json, path, "branch")
  let change : ChangeName? = optional_field(json, path, "change")
  let subject : ParkedSubject = match (branch, change) {
    (Some(branch), None) => Branch(branch)
    (None, Some(change)) => BaseChange(change)
    _ =>
      raise path.error(
        "expected exactly one of \"branch\" and \"change\" for ParkedRun",
      )
  }
  let last_commit_at : UnixMillis = required_field(json, path, "last_commit_at")
  let reason : ParkedReason = required_field(json, path, "reason")
  ParkedRun::ParkedRun(subject~, last_commit_at~, reason~) catch {
    MergedWithoutBranch(change) =>
      raise path.error(
        "the parked change \"\{change}\" has no branch but the reason Merged",
      )
  }
}

///|
/// Raised when the facts are not the runs of a project.
#derive(Eq, Debug)
pub(all) suberror RunsReportError {
  /// The pull request state is `Unknown`, but the report has pull requests,
  /// merges or a run parked by a merge.
  PullRequestsWhileUnknown
}

///|
/// The runs of a project, with the base and the pull requests.
#derive(Eq, Debug)
pub struct RunsReport {
  /// The base reference, such as `origin/main`.
  base : LineName
  /// The time of the last update of the base.
  base_updated_at : UnixMillis
  base_time_source : BaseTimeSource
  pull_requests : PullRequestState
  /// Each open pull request of the project, also when no run has its branch.
  open_pull_requests : ReadOnlyArray[PullRequest]
  /// The active runs in the order of `Run::compare`.
  runs : ReadOnlyArray[Run]
  /// The parked runs in the order of `ParkedRun::compare` (design RUN-6).
  parked : ReadOnlyArray[ParkedRun]
  /// The pull requests that merged in the 24 hours before the request.
  recent_merges : ReadOnlyArray[Merge]
  /// Durable live workflow runs of the project, or why the live run store was
  /// unavailable (design LRUN-4).
  live_runs : LiveRunsState
}

///|
/// Makes the runs of a project. The report keeps the runs in the order of
/// `Run::compare` and the parked runs in the order of `ParkedRun::compare`.
/// When the pull request state is `Unknown`, the report has no pull request,
/// no merge and no run parked by a merge.
pub fn RunsReport::RunsReport(
  base~ : LineName,
  base_updated_at~ : UnixMillis,
  base_time_source~ : BaseTimeSource,
  pull_requests~ : PullRequestState,
  open_pull_requests~ : ReadOnlyArray[PullRequest],
  runs~ : ReadOnlyArray[Run],
  parked~ : ReadOnlyArray[ParkedRun],
  recent_merges~ : ReadOnlyArray[Merge],
  live_runs~ : LiveRunsState = Known([]),
) -> RunsReport raise RunsReportError {
  if pull_requests is Unknown(_) {
    guard open_pull_requests.length() == 0 &&
      recent_merges.length() == 0 &&
      runs.iter().all(run => run.pull_request is None) &&
      parked.iter().all(run => !(run.reason is Merged(_))) else {
      raise PullRequestsWhileUnknown
    }
  }
  let ordered = runs.iter().collect()
  ordered.sort_by(Run::compare)
  let ordered_parked = parked.iter().collect()
  ordered_parked.sort_by(ParkedRun::compare)
  {
    base,
    base_updated_at,
    base_time_source,
    pull_requests,
    open_pull_requests,
    runs: ReadOnlyArray::from_array(ordered),
    parked: ReadOnlyArray::from_array(ordered_parked),
    recent_merges,
    live_runs,
  }
}

///|
pub impl ToJson for RunsReport with fn to_json(self) {
  let obj : Map[String, Json] = {
    "base": self.base.to_json(),
    "base_updated_at": self.base_updated_at.to_json(),
    "base_time_source": self.base_time_source.to_json(),
    "pull_requests": self.pull_requests.to_json(),
    "open_pull_requests": Json::array(
      self.open_pull_requests.iter().map(p => p.to_json()).collect(),
    ),
    "runs": Json::array(self.runs.iter().map(r => r.to_json()).collect()),
    "parked": Json::array(self.parked.iter().map(r => r.to_json()).collect()),
    "recent_merges": Json::array(
      self.recent_merges.iter().map(m => m.to_json()).collect(),
    ),
  }
  match self.live_runs {
    Known(items) if items.is_empty() => ()
    other => obj["live_runs"] = other.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for RunsReport with fn from_json(json, path) {
  let base : LineName = required_field(json, path, "base")
  let base_updated_at : UnixMillis = required_field(
    json, path, "base_updated_at",
  )
  let base_time_source : BaseTimeSource = required_field(
    json, path, "base_time_source",
  )
  let pull_requests : PullRequestState = required_field(
    json, path, "pull_requests",
  )
  let open_pull_requests : Array[PullRequest] = required_field(
    json, path, "open_pull_requests",
  )
  let runs : Array[Run] = required_field(json, path, "runs")
  let parked : Array[ParkedRun] = required_field(json, path, "parked")
  let recent_merges : Array[Merge] = required_field(json, path, "recent_merges")
  let live_runs : LiveRunsState = match
    optional_field(json, path, "live_runs") {
    Some(state) => state
    None => Known([])
  }
  RunsReport::RunsReport(
    base~,
    base_updated_at~,
    base_time_source~,
    pull_requests~,
    open_pull_requests=ReadOnlyArray::from_array(open_pull_requests),
    runs=ReadOnlyArray::from_array(runs),
    parked=ReadOnlyArray::from_array(parked),
    recent_merges=ReadOnlyArray::from_array(recent_merges),
    live_runs~,
  ) catch {
    PullRequestsWhileUnknown =>
      raise path.error(
        "the pull request state is Unknown, but the report has pull requests",
      )
  }
}

///|
/// The reply to `list_runs`.
#derive(Eq, Debug)
pub(all) enum ProjectRuns {
  /// The runs of the project.
  Available(RunsReport)
  /// The server could not derive the runs. The text is the reason for
  /// people, such as that the folder is not a Git repository.
  Unavailable(String)
}

///|
pub impl ToJson for ProjectRuns with fn to_json(self) {
  match self {
    Available(report) => Json::object({ "Available": report.to_json() })
    Unavailable(reason) => Json::object({ "Unavailable": Json::string(reason) })
  }
}

///|
pub impl @json.FromJson for ProjectRuns with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected an object with one key for ProjectRuns")
  }
  let (name, payload, at) = single_case(cases, path, "ProjectRuns")
  match name {
    "Available" => Available(@json.from_json(payload, path=at))
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    _ => raise at.error("unknown ProjectRuns variant \"\{name}\"")
  }
}

///|
pub extend ChangeNameRule with Eq::{not_equal, equal}

///|
pub extend ChangeNameRule with @debug.Debug::{to_repr}

///|
pub extend ChangeNameError with Eq::{not_equal, equal}

///|
pub extend ChangeNameError with @debug.Debug::{to_repr}

///|
pub extend ChangeName with Eq::{not_equal, equal}

///|
pub extend ChangeName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend ChangeName with Hash::{hash, hash_combine}

///|
pub extend ChangeName with @debug.Debug::{to_repr}

///|
pub extend ChangeName with Show::{output}

///|
pub extend ChangeName with ToJson::{to_json}

///|
pub extend ChangeName with @json.FromJson::{from_json}

///|
pub extend RunNameError with Eq::{not_equal, equal}

///|
pub extend RunNameError with @debug.Debug::{to_repr}

///|
pub extend RunName with Eq::{not_equal, equal}

///|
pub extend RunName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RunName with Hash::{hash, hash_combine}

///|
pub extend RunName with @debug.Debug::{to_repr}

///|
pub extend RunName with Show::{output}

///|
pub extend RunName with ToJson::{to_json}

///|
pub extend RunName with @json.FromJson::{from_json}

///|
pub extend PullRequestNumberError with Eq::{not_equal, equal}

///|
pub extend PullRequestNumberError with @debug.Debug::{to_repr}

///|
pub extend PullRequestNumber with Eq::{not_equal, equal}

///|
pub extend PullRequestNumber with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend PullRequestNumber with Hash::{hash, hash_combine}

///|
pub extend PullRequestNumber with @debug.Debug::{to_repr}

///|
pub extend PullRequestNumber with Show::{output}

///|
pub extend PullRequestNumber with ToJson::{to_json}

///|
pub extend PullRequestNumber with @json.FromJson::{from_json}

///|
pub extend PullRequest with Eq::{not_equal, equal}

///|
pub extend PullRequest with @debug.Debug::{to_repr}

///|
pub extend PullRequest with ToJson::{to_json}

///|
pub extend PullRequest with @json.FromJson::{from_json}

///|
pub extend Merge with Eq::{not_equal, equal}

///|
pub extend Merge with @debug.Debug::{to_repr}

///|
pub extend Merge with ToJson::{to_json}

///|
pub extend Merge with @json.FromJson::{from_json}

///|
pub extend GitHubAdapter with Eq::{not_equal, equal}

///|
pub extend GitHubAdapter with @debug.Debug::{to_repr}

///|
pub extend GitHubAdapter with ToJson::{to_json}

///|
pub extend GitHubAdapter with @json.FromJson::{from_json}

///|
pub extend PullRequestState with Eq::{not_equal, equal}

///|
pub extend PullRequestState with @debug.Debug::{to_repr}

///|
pub extend PullRequestState with ToJson::{to_json}

///|
pub extend PullRequestState with @json.FromJson::{from_json}

///|
pub extend BaseTimeSource with Eq::{not_equal, equal}

///|
pub extend BaseTimeSource with @debug.Debug::{to_repr}

///|
pub extend BaseTimeSource with ToJson::{to_json}

///|
pub extend BaseTimeSource with @json.FromJson::{from_json}

///|
pub extend RunKind with Eq::{not_equal, equal}

///|
pub extend RunKind with @debug.Debug::{to_repr}

///|
pub extend RunKind with ToJson::{to_json}

///|
pub extend RunKind with @json.FromJson::{from_json}

///|
pub extend RunHealth with Eq::{not_equal, equal}

///|
pub extend RunHealth with @debug.Debug::{to_repr}

///|
pub extend RunHealth with ToJson::{to_json}

///|
pub extend RunHealth with @json.FromJson::{from_json}

///|
pub extend ChangeTasksError with Eq::{not_equal, equal}

///|
pub extend ChangeTasksError with @debug.Debug::{to_repr}

///|
pub extend ChangeTasks with Eq::{not_equal, equal}

///|
pub extend ChangeTasks with @debug.Debug::{to_repr}

///|
pub extend ChangeTasks with ToJson::{to_json}

///|
pub extend ChangeTasks with @json.FromJson::{from_json}

///|
pub extend RunSizeField with Eq::{not_equal, equal}

///|
pub extend RunSizeField with @debug.Debug::{to_repr}

///|
pub extend RunSizeError with Eq::{not_equal, equal}

///|
pub extend RunSizeError with @debug.Debug::{to_repr}

///|
pub extend RunSize with Eq::{not_equal, equal}

///|
pub extend RunSize with @debug.Debug::{to_repr}

///|
pub extend RunSize with ToJson::{to_json}

///|
pub extend RunSize with @json.FromJson::{from_json}

///|
pub extend RunRule with Eq::{not_equal, equal}

///|
pub extend RunRule with @debug.Debug::{to_repr}

///|
pub extend RunError with Eq::{not_equal, equal}

///|
pub extend RunError with @debug.Debug::{to_repr}

///|
pub extend Run with Eq::{not_equal, equal}

///|
pub extend Run with @debug.Debug::{to_repr}

///|
pub extend Run with ToJson::{to_json}

///|
pub extend Run with @json.FromJson::{from_json}

///|
pub extend ParkedReason with Eq::{not_equal, equal}

///|
pub extend ParkedReason with @debug.Debug::{to_repr}

///|
pub extend ParkedReason with ToJson::{to_json}

///|
pub extend ParkedReason with @json.FromJson::{from_json}

///|
pub extend ParkedSubject with Eq::{not_equal, equal}

///|
pub extend ParkedSubject with @debug.Debug::{to_repr}

///|
pub extend ParkedRunError with Eq::{not_equal, equal}

///|
pub extend ParkedRunError with @debug.Debug::{to_repr}

///|
pub extend ParkedRun with Eq::{not_equal, equal}

///|
pub extend ParkedRun with @debug.Debug::{to_repr}

///|
pub extend ParkedRun with ToJson::{to_json}

///|
pub extend ParkedRun with @json.FromJson::{from_json}

///|
pub extend RunsReportError with Eq::{not_equal, equal}

///|
pub extend RunsReportError with @debug.Debug::{to_repr}

///|
pub extend RunsReport with Eq::{not_equal, equal}

///|
pub extend RunsReport with @debug.Debug::{to_repr}

///|
pub extend RunsReport with ToJson::{to_json}

///|
pub extend RunsReport with @json.FromJson::{from_json}

///|
pub extend ProjectRuns with Eq::{not_equal, equal}

///|
pub extend ProjectRuns with @debug.Debug::{to_repr}

///|
pub extend ProjectRuns with ToJson::{to_json}

///|
pub extend ProjectRuns with @json.FromJson::{from_json}
