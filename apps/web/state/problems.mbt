// The problems of a workspace for the `Problems` tab of the bottom drawer
// (design UI-2 of `add-problems-panel`): the load of the list, the filters,
// the groups, the selection and the keys. Pure, with no DOM.

///|
/// The time between two timed calls of `list_workspace_problems`, in
/// milliseconds (design SRV-2).
pub let problems_refresh_millis : Int32 = 30_000

///|
/// The reason of a list that is not current because the UI is not connected.
pub let problems_not_connected : String = "Not connected to the server."

///|
/// The DOM id of the list of the `Problems` tab.
pub let problems_tree_id : String = "mc-problems-tree"

///|
/// The severity toggles of the `Problems` tab. Each is on at the start.
#derive(Eq, Debug)
pub struct SeverityFilter {
  errors : Bool
  warnings : Bool
  infos : Bool
}

///|
pub extend SeverityFilter with Eq::{equal, not_equal}

///|
pub extend SeverityFilter with @debug.Debug::{to_repr}

///|
/// Makes the toggles. A toggle that the caller does not give is on.
pub fn SeverityFilter::SeverityFilter(
  errors~ : Bool = true,
  warnings~ : Bool = true,
  infos~ : Bool = true,
) -> SeverityFilter {
  { errors, warnings, infos, }
}

///|
/// The toggle of this severity is on.
pub fn SeverityFilter::shows(
  self : SeverityFilter,
  severity : @app.WireFindingSeverity,
) -> Bool {
  match severity {
    Error => self.errors
    Warning => self.warnings
    Info => self.infos
  }
}

///|
/// The toggles with the toggle of this severity in its other state.
pub fn SeverityFilter::toggled(
  self : SeverityFilter,
  severity : @app.WireFindingSeverity,
) -> SeverityFilter {
  match severity {
    Error => { ..self, errors: !self.errors, }
    Warning => { ..self, warnings: !self.warnings, }
    Info => { ..self, infos: !self.infos, }
  }
}

///|
/// The severities in the order of the toggles: `Error`, `Warning`, `Info`.
pub fn problem_severities() -> ReadOnlyArray[@app.WireFindingSeverity] {
  [Error, Warning, Info]
}

///|
/// The word of a severity, for a row and for assistive technology.
pub fn problem_severity_label(severity : @app.WireFindingSeverity) -> String {
  match severity {
    Error => "Error"
    Warning => "Warning"
    Info => "Info"
  }
}

///|
/// The text of the toggle of a severity.
pub fn problem_severity_plural(severity : @app.WireFindingSeverity) -> String {
  match severity {
    Error => "Errors"
    Warning => "Warnings"
    Info => "Infos"
  }
}

///|
/// The place of a severity in the order of problems: `Error`, `Warning`,
/// `Info`.
fn problem_severity_place(severity : @app.WireFindingSeverity) -> Int32 {
  match severity {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
/// The path or the label of a subject. It is the header of the group of the
/// subject.
pub fn problem_subject_label(subject : @app.WireFindingSubject) -> String {
  match subject {
    Document(path~) | PolicyFile(path~) | Configuration(path~) => path
    Other(label~) => label
  }
}

///|
/// The place of the kind of a subject in the order of the reply:
/// `Configuration`, `PolicyFile`, `Other`, `Document`.
fn problem_subject_place(subject : @app.WireFindingSubject) -> Int32 {
  match subject {
    Configuration(..) => 0
    PolicyFile(..) => 1
    Other(..) => 2
    Document(..) => 3
  }
}

///|
/// The text of the source of a problem in its row: the name of the rule, or
/// the name of the check.
pub fn problem_source_label(source : @app.WireProblemSource) -> String {
  match source {
    Rule(rule~) => rule
    RulePlan => "Rule plan"
    Configuration => "Configuration"
    TermAudit => "Prose Term Audit"
    Workflow(code~) =>
      match code {
        OverrideRefused => "workflow-override-refused"
        ChangeRefused => "workflow-change-refused"
        ChangeNotApplied => "workflow-change-not-applied"
        NameConflict => "workflow-name-conflict"
        NotUsable => "workflow-not-usable"
        PolicyNotApplied => "workflow-policy-not-applied"
        PackInvalid => "workflow-pack-invalid"
        NestedWorkflowUnknown => "workflow-nested-unknown"
        NestedWorkflowCycle => "workflow-nested-cycle"
        NestedWorkflowLimitExceeded => "workflow-nested-limit-exceeded"
        Unknown(_) => "workflow-problem-unknown"
      }
  }
}

///|
/// The text of the line of a problem in its row, such as `Ln 14`.
pub fn problem_line_label(line : Int32) -> String {
  "Ln \{line}"
}

///|
/// The order of two texts by their code points. `String::compare` puts a
/// shorter text first, so it is not this order.
fn compare_code_points(left : String, right : String) -> Int32 {
  let a : Array[Char] = left.iter().collect()
  let b : Array[Char] = right.iter().collect()
  let common = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<common {
    let by_char = Compare::compare(a[i].to_int(), b[i].to_int())
    guard by_char == 0 else { return by_char }
  }
  Compare::compare(a.length(), b.length())
}

///|
/// The text of a text filter as the filter compares it: without the spaces at
/// its two ends, and with the case folding of the palette. An empty text is no
/// filter.
fn problem_filter_text(query : String) -> String {
  lower_case(query.trim().to_owned())
}

///|
/// The problem passes the severity toggles and a text filter that
/// `problem_filter_text` made: the message, the source or the subject contains
/// the text, without regard to case.
fn problem_passes(
  problem : @app.WireProblem,
  severities : SeverityFilter,
  text : String,
) -> Bool {
  guard severities.shows(problem.severity) else { return false }
  text.is_empty() ||
  lower_case(problem.message.as_str()).contains(text) ||
  lower_case(problem_source_label(problem.source)).contains(text) ||
  lower_case(problem_subject_label(problem.subject)).contains(text)
}

///|
/// The problem passes the severity toggles and the text filter (requirement
/// `Filters of the Problems tab`).
pub fn problem_matches(
  problem : @app.WireProblem,
  severities : SeverityFilter,
  query : String,
) -> Bool {
  problem_passes(problem, severities, problem_filter_text(query))
}

///|
/// What stays the same while a problem is the same one: its five fields, and
/// its number among the equal problems of the list, from 0. Two findings of
/// one document can be equal in the five fields.
#derive(Eq, Debug)
pub struct ProblemKey {
  problem : @app.WireProblem
  occurrence : Int32
}

///|
pub extend ProblemKey with Eq::{equal, not_equal}

///|
pub extend ProblemKey with @debug.Debug::{to_repr}

///|
/// The problems in the order of the reply: by subject, and then in the order
/// of one subject. A reply of the server has this order, and then the function
/// makes no sort.
fn in_reply_order(
  problems : Array[@app.WireProblem],
) -> Array[@app.WireProblem] {
  let mut sorted = true
  for i in 1..<problems.length() {
    if problems[i - 1].compare(problems[i]) > 0 {
      sorted = false
      break
    }
  }
  if !sorted {
    problems.sort_by((left, right) => left.compare(right))
  }
  problems
}

///|
/// The key of each problem of a list, in the order of the reply.
pub fn problem_keys(
  problems : ReadOnlyArray[@app.WireProblem],
) -> ReadOnlyArray[ProblemKey] {
  let keys : Array[ProblemKey] = []
  for problem in in_reply_order(problems.iter().collect()) {
    let occurrence = match keys.last() {
      Some(earlier) if earlier.problem == problem => earlier.occurrence + 1
      _ => 0
    }
    keys.push({ problem, occurrence, })
  }
  ReadOnlyArray::from_array(keys)
}

///|
/// The matching problems of one subject, in the order of the rows: by line
/// with a row without a line first, then by severity, then by source, then by
/// message.
#derive(Eq, Debug)
pub struct ProblemGroup {
  subject : @app.WireFindingSubject
  rows : ReadOnlyArray[ProblemKey]
  collapsed : Bool
}

///|
pub extend ProblemGroup with Eq::{equal, not_equal}

///|
pub extend ProblemGroup with @debug.Debug::{to_repr}

///|
/// The header of the group: the path or the label of its subject.
pub fn ProblemGroup::label(self : ProblemGroup) -> String {
  problem_subject_label(self.subject)
}

///|
/// The highest severity of the matching problems of the group. A group has at
/// least one row.
pub fn ProblemGroup::severity(self : ProblemGroup) -> @app.WireFindingSeverity {
  let mut highest : @app.WireFindingSeverity = Info
  for row in self.rows {
    if problem_severity_place(row.problem.severity) <
      problem_severity_place(highest) {
      highest = row.problem.severity
    }
  }
  highest
}

///|
/// The groups of the `Problems` tab: one group for each subject that has a
/// matching problem. A group with an error is first, then a group with a
/// warning and no error, then a group with only infos. Groups of one class are
/// in the order of the text of the subject without regard to case, then with
/// regard to case, then of the kind of the subject. The result is the same for
/// each order of the same problems.
pub fn problem_groups(
  problems : ReadOnlyArray[@app.WireProblem],
  severities : SeverityFilter,
  query : String,
  collapsed : ReadOnlyArray[@app.WireFindingSubject],
) -> ReadOnlyArray[ProblemGroup] {
  let text = problem_filter_text(query)
  let matching = in_reply_order(
    problems
    .iter()
    .filter(problem => problem_passes(problem, severities, text))
    .collect(),
  )
  let groups : Array[ProblemGroup] = []
  let mut rows : Array[ProblemKey] = []
  for problem in matching {
    match rows.last() {
      Some(earlier) if earlier.problem.subject != problem.subject => {
        groups.push({
          subject: earlier.problem.subject,
          rows: ReadOnlyArray::from_array(rows),
          collapsed: collapsed.contains(earlier.problem.subject),
        })
        rows = []
      }
      _ => ()
    }
    let occurrence = match rows.last() {
      Some(earlier) if earlier.problem == problem => earlier.occurrence + 1
      _ => 0
    }
    rows.push({ problem, occurrence, })
  }
  if rows.last() is Some(last) {
    groups.push({
      subject: last.problem.subject,
      rows: ReadOnlyArray::from_array(rows),
      collapsed: collapsed.contains(last.problem.subject),
    })
  }
  // The class and the folded text of each group, made one time for the sort.
  let ordered = groups.map(group => {
    (problem_severity_place(group.severity()), lower_case(group.label()), group)
  })
  ordered.sort_by((left, right) => {
    let by_class = Compare::compare(left.0, right.0)
    guard by_class == 0 else { return by_class }
    let by_folded = compare_code_points(left.1, right.1)
    guard by_folded == 0 else { return by_folded }
    let by_text = compare_code_points(left.2.label(), right.2.label())
    guard by_text == 0 else { return by_text }
    Compare::compare(
      problem_subject_place(left.2.subject),
      problem_subject_place(right.2.subject),
    )
  })
  ReadOnlyArray::from_array(ordered.map(entry => entry.2))
}

///|
/// The matching problems of the groups in the order of the list, also the
/// ones of a collapsed group.
pub fn matching_problems(
  groups : ReadOnlyArray[ProblemGroup],
) -> ReadOnlyArray[ProblemKey] {
  let keys : Array[ProblemKey] = []
  for group in groups {
    for row in group.rows {
      keys.push(row)
    }
  }
  ReadOnlyArray::from_array(keys)
}

///|
/// The matching problem after the selected one, and the first one after the
/// last. With no selection, or with a selection that is not a matching
/// problem, it is the first matching problem. `None` when no problem matches.
pub fn next_problem(
  groups : ReadOnlyArray[ProblemGroup],
  selected : ProblemKey?,
) -> ProblemKey? {
  let keys = matching_problems(groups)
  guard !keys.is_empty() else { return None }
  match selected.bind(key => keys.search(key)) {
    Some(index) => Some(keys[(index + 1) % keys.length()])
    None => Some(keys[0])
  }
}

///|
/// The matching problem before the selected one, and the last one before the
/// first. With no selection, or with a selection that is not a matching
/// problem, it is the last matching problem. `None` when no problem matches.
pub fn previous_problem(
  groups : ReadOnlyArray[ProblemGroup],
  selected : ProblemKey?,
) -> ProblemKey? {
  let keys = matching_problems(groups)
  guard !keys.is_empty() else { return None }
  match selected.bind(key => keys.search(key)) {
    Some(index) => Some(keys[(index + keys.length() - 1) % keys.length()])
    None => Some(keys[keys.length() - 1])
  }
}

///|
/// An item of the list of the `Problems` tab: the header of a group, or the
/// row of a problem.
#derive(Eq, Debug)
pub(all) enum ProblemsTreeItem {
  GroupHeader(@app.WireFindingSubject)
  ProblemRow(ProblemKey)
}

///|
pub extend ProblemsTreeItem with Eq::{equal, not_equal}

///|
pub extend ProblemsTreeItem with @debug.Debug::{to_repr}

///|
/// The place of an item in the list: the number of its group, and for a row
/// its number in the group, both from 0. The DOM id of the item is made from
/// it, so two items of one list have different ids.
#derive(Eq, Debug)
pub enum ProblemsTreePlace {
  HeaderAt(Int32)
  RowAt(Int32, Int32)
}

///|
pub extend ProblemsTreePlace with Eq::{equal, not_equal}

///|
pub extend ProblemsTreePlace with @debug.Debug::{to_repr}

///|
/// Makes a header place when `group` is non-negative.
pub fn ProblemsTreePlace::header_at(group : Int32) -> ProblemsTreePlace? {
  if group >= 0 {
    Some(HeaderAt(group))
  } else {
    None
  }
}

///|
/// Makes a row place when `group` and `row` are non-negative.
pub fn ProblemsTreePlace::row_at(
  group : Int32,
  row : Int32,
) -> ProblemsTreePlace? {
  if group >= 0 && row >= 0 {
    Some(RowAt(group, row))
  } else {
    None
  }
}

///|
/// The DOM id of the item at this place.
pub fn ProblemsTreePlace::id(self : ProblemsTreePlace) -> String {
  match self {
    HeaderAt(group) => "mc-problems-group-\{group}"
    RowAt(group, row) => "mc-problems-row-\{group}-\{row}"
  }
}

///|
/// The headers, and the rows of the expanded groups, in the order of the list.
/// These are the items that the arrow keys move over.
pub fn visible_tree_items(
  groups : ReadOnlyArray[ProblemGroup],
) -> ReadOnlyArray[ProblemsTreeItem] {
  let items : Array[ProblemsTreeItem] = []
  for group in groups {
    items.push(GroupHeader(group.subject))
    if !group.collapsed {
      for row in group.rows {
        items.push(ProblemRow(row))
      }
    }
  }
  ReadOnlyArray::from_array(items)
}

///|
/// The place of an item in the groups, or `None` when no group has it.
pub fn tree_place_of(
  groups : ReadOnlyArray[ProblemGroup],
  item : ProblemsTreeItem,
) -> ProblemsTreePlace? {
  for index, group in groups {
    match item {
      GroupHeader(subject) =>
        if group.subject == subject {
          return Some(HeaderAt(index))
        }
      ProblemRow(key) =>
        if group.subject == key.problem.subject {
          return group.rows.search(key).map(row => RowAt(index, row))
        }
    }
  }
  None
}

///|
/// The item of the list that has the tab stop: the item that the user moved
/// to last when it is in view, and the first header if not. `None` for a list
/// with no group.
pub fn tree_tab_stop(
  groups : ReadOnlyArray[ProblemGroup],
  focus : ProblemsTreeItem?,
) -> ProblemsTreeItem? {
  let items = visible_tree_items(groups)
  match focus {
    Some(item) if items.contains(item) => Some(item)
    _ => items.get(0)
  }
}

///|
/// What a key does on an item of the list.
#derive(Eq, Debug)
pub(all) enum ProblemsTreeStep {
  /// The focus goes to a different item.
  MoveFocus(ProblemsTreeItem)
  /// A group collapses (`true`) or expands (`false`).
  SetCollapsed(@app.WireFindingSubject, Bool)
  /// The problem of a row is selected, and its document or its view opens.
  Activate(ProblemKey)
}

///|
pub extend ProblemsTreeStep with Eq::{equal, not_equal}

///|
pub extend ProblemsTreeStep with @debug.Debug::{to_repr}

///|
/// The message of the step.
pub fn ProblemsTreeStep::msg(self : ProblemsTreeStep) -> Msg {
  match self {
    MoveFocus(item) => ProblemsFocusMoved(item)
    SetCollapsed(subject, collapsed) =>
      ProblemsGroupCollapseSet(subject, collapsed)
    Activate(key) => ProblemActivated(key)
  }
}

///|
/// The step of a key on an item of the list, or `None` for a key that does
/// nothing there (requirement `Keyboard use of the problem list`).
pub fn problems_tree_key(
  groups : ReadOnlyArray[ProblemGroup],
  item : ProblemsTreeItem,
  key~ : String,
) -> ProblemsTreeStep? {
  let items = visible_tree_items(groups)
  guard items.search(item) is Some(index) else { return None }
  let moved = (to : Int32) => {
    if to >= 0 && to < items.length() && to != index {
      Some(ProblemsTreeStep::MoveFocus(items[to]))
    } else {
      None
    }
  }
  match (key, item) {
    ("ArrowDown", _) => moved(index + 1)
    ("ArrowUp", _) => moved(index - 1)
    ("Home", _) => moved(0)
    ("End", _) => moved(items.length() - 1)
    ("ArrowLeft", GroupHeader(subject)) =>
      match groups.iter().find_first(group => group.subject == subject) {
        Some(group) if !group.collapsed => Some(SetCollapsed(subject, true))
        _ => None
      }
    ("ArrowLeft", ProblemRow(row)) =>
      Some(SetCollapsed(row.problem.subject, true))
    ("ArrowRight", GroupHeader(subject)) =>
      match groups.iter().find_first(group => group.subject == subject) {
        Some(group) if group.collapsed => Some(SetCollapsed(subject, false))
        Some(_) => moved(index + 1)
        None => None
      }
    ("ArrowRight", ProblemRow(_)) => None
    ("Enter" | " ", GroupHeader(subject)) =>
      match groups.iter().find_first(group => group.subject == subject) {
        Some(group) => Some(SetCollapsed(subject, !group.collapsed))
        None => None
      }
    ("Enter" | " ", ProblemRow(row)) => Some(Activate(row))
    _ => None
  }
}

///|
/// The list of the problems of a workspace in the UI, and its state on the
/// server. A failed first call has no list, and a list always has a state, so
/// the tab never shows "no problems" for a list that it does not have
/// (design UI-7).
#derive(Eq, Debug)
pub(all) enum ProblemsLoad {
  /// The first call is in progress.
  Loading
  /// The list of the last call.
  Ready(@app.WorkspaceProblems)
  /// A new call is in progress, and the list of the call before it stays.
  Refreshing(@app.WorkspaceProblems)
  /// The list of an earlier call. The last call failed, or the UI is not
  /// connected.
  NotCurrent(@app.WorkspaceProblems, reason~ : String)
  /// The call failed, and the UI has no list.
  Failed(String)
}

///|
pub extend ProblemsLoad with Eq::{equal, not_equal}

///|
pub extend ProblemsLoad with @debug.Debug::{to_repr}

///|
/// The list that the UI has, also when it is not current.
pub fn ProblemsLoad::list(self : ProblemsLoad) -> @app.WorkspaceProblems? {
  match self {
    Ready(list) | Refreshing(list) | NotCurrent(list, ..) => Some(list)
    Loading | Failed(_) => None
  }
}

///|
/// A call for the workspace is in progress.
pub fn ProblemsLoad::in_progress(self : ProblemsLoad) -> Bool {
  self is (Loading | Refreshing(_))
}

///|
/// The problems of the workspaces, and what the user selected in the
/// `Problems` tab. The filters, the collapsed groups and the selection are in
/// memory only.
#derive(Eq, Debug)
pub struct ProblemsState {
  priv pending_direction : Bool?
  loads : ReadOnlyArray[(@app.WorkspaceId, ProblemsLoad)]
  /// The number of the last call that the UI started for each workspace. A
  /// reply or a failure with a different number is of an older call.
  priv generations : ReadOnlyArray[(@app.WorkspaceId, Int32)]
  severities : SeverityFilter
  query : String
  collapsed : ReadOnlyArray[@app.WireFindingSubject]
  selected : ProblemKey?
  /// The item of the list that the user moved to last with the keyboard. It
  /// has the tab stop of the list.
  focus : ProblemsTreeItem?
}

///|
pub extend ProblemsState with Eq::{equal, not_equal}

///|
pub extend ProblemsState with @debug.Debug::{to_repr}

///|
/// The state of a new page: no list, each toggle on, no text filter.
pub fn ProblemsState::initial() -> ProblemsState {
  {
    loads: [],
    generations: [],
    pending_direction: None,
    severities: SeverityFilter(),
    query: "",
    collapsed: [],
    selected: None,
    focus: None,
  }
}

///|
/// The list of a workspace and its state, or `None` when the UI asked for
/// none.
pub fn ProblemsState::load_of(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
) -> ProblemsLoad? {
  self.loads.iter().find_first(pair => pair.0 == workspace).map(pair => pair.1)
}

///|
/// The number of the last call for a workspace, and 0 before the first call.
pub fn ProblemsState::generation_of(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
) -> Int32 {
  self.generations
  .iter()
  .find_first(pair => pair.0 == workspace)
  .map(pair => pair.1)
  .unwrap_or(0)
}

///|
/// The state with this list for a workspace, or with no list for `None`.
fn ProblemsState::with_load(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
  load : ProblemsLoad?,
) -> ProblemsState {
  let next = self.loads.iter().filter(pair => pair.0 != workspace).collect()
  if load is Some(load) {
    next.push((workspace, load))
  }
  { ..self, loads: ReadOnlyArray::from_array(next), }
}

///|
/// The state after the UI starts a call for a workspace, and the number of
/// that call. The list that the UI has stays in view.
fn ProblemsState::started(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
) -> (ProblemsState, Int32) {
  let generation = self.generation_of(workspace) + 1
  let generations = self.generations
    .iter()
    .filter(pair => pair.0 != workspace)
    .collect()
  generations.push((workspace, generation))
  let load : ProblemsLoad = match self.load_of(workspace) {
    Some(Ready(list) | Refreshing(list) | NotCurrent(list, ..)) =>
      Refreshing(list)
    Some(Loading | Failed(_)) | None => Loading
  }
  (
    {
      ..self.with_load(workspace, Some(load)),
      generations: ReadOnlyArray::from_array(generations),
    },
    generation,
  )
}

///|
/// The state after a reply. The reply of a call that is not the last call for
/// the workspace changes nothing.
fn ProblemsState::replied(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
  generation : Int32,
  reply : @app.WorkspaceProblems,
) -> ProblemsState {
  guard generation == self.generation_of(workspace) else { return self }
  self.with_load(workspace, Some(Ready(reply)))
}

///|
/// The state after a call failed. The failure of a call that is not the last
/// call for the workspace changes nothing. A list that the UI has stays, and
/// is not current.
fn ProblemsState::refused(
  self : ProblemsState,
  workspace : @app.WorkspaceId,
  generation : Int32,
  reason : String,
) -> ProblemsState {
  guard generation == self.generation_of(workspace) else { return self }
  match self.load_of(workspace) {
    Some(Loading) => self.with_load(workspace, Some(Failed(reason)))
    Some(Refreshing(list)) =>
      self.with_load(workspace, Some(NotCurrent(list, reason~)))
    Some(Ready(_) | NotCurrent(_, ..) | Failed(_)) | None => self
  }
}

///|
/// The state after the connection to the server is lost: each list stays and
/// is not current, a first call that was in progress has no list, and every
/// workspace with an in-flight call advances its generation so any late reply
/// or failure from the dropped call is ignored.
fn ProblemsState::disconnected(self : ProblemsState) -> ProblemsState {
  let loads : Array[(@app.WorkspaceId, ProblemsLoad)] = []
  let bumped : Array[@app.WorkspaceId] = []
  for pair in self.loads {
    match pair.1 {
      Ready(list) =>
        loads.push((pair.0, NotCurrent(list, reason=problems_not_connected)))
      Refreshing(list) => {
        bumped.push(pair.0)
        loads.push((pair.0, NotCurrent(list, reason=problems_not_connected)))
      }
      NotCurrent(_, ..) | Failed(_) => loads.push(pair)
      Loading => bumped.push(pair.0)
    }
  }
  let generations = self.generations.iter().collect()
  for workspace in bumped {
    let next = self.generation_of(workspace) + 1
    let mut updated = false
    for i in 0..<generations.length() {
      if generations[i].0 == workspace {
        generations[i] = (workspace, next)
        updated = true
        break
      }
    }
    if !updated {
      generations.push((workspace, next))
    }
  }
  {
    ..self,
    loads: ReadOnlyArray::from_array(loads),
    generations: ReadOnlyArray::from_array(generations),
  }
}

///|
/// The state without the selection, the collapsed groups and the tab stop that
/// this list does not have.
fn ProblemsState::kept_for(
  self : ProblemsState,
  list : @app.WorkspaceProblems,
) -> ProblemsState {
  let keys = problem_keys(list.problems)
  let has_subject = (subject : @app.WireFindingSubject) => {
    keys.iter().any(key => key.problem.subject == subject)
  }
  {
    ..self,
    selected: self.selected.filter(key => keys.contains(key)),
    collapsed: self.collapsed.filter(has_subject),
    focus: match self.focus {
      Some(GroupHeader(subject)) if has_subject(subject) => self.focus
      Some(ProblemRow(key)) if keys.contains(key) => self.focus
      _ => None
    },
  }
}

///|
/// The state for a different workspace in view: no selection, no collapsed
/// group. The filters stay.
fn ProblemsState::for_other_workspace(self : ProblemsState) -> ProblemsState {
  {
    ..self,
    collapsed: [],
    selected: None,
    focus: None,
    pending_direction: None,
  }
}

///|
/// A severity toggle is off, or the text filter has text.
pub fn ProblemsState::has_filter(self : ProblemsState) -> Bool {
  self.severities != SeverityFilter() || !self.query.trim().is_empty()
}

///|
/// The list of the active workspace and its state, or `None` when no
/// workspace is open or the UI asked for no list.
pub fn Model::active_problems_load(self : Model) -> ProblemsLoad? {
  self.active_workspace_value().bind(ws => self.problems.load_of(ws.id))
}

///|
/// The list of the active workspace that the UI has, also when it is not
/// current.
pub fn Model::active_problems(self : Model) -> @app.WorkspaceProblems? {
  self.active_problems_load().bind(load => load.list())
}

///|
/// The groups of the `Problems` tab for the active workspace, with the filters
/// of the user. No list gives no group.
pub fn Model::active_problem_groups(
  self : Model,
) -> ReadOnlyArray[ProblemGroup] {
  match self.active_problems() {
    Some(list) =>
      problem_groups(
        list.problems,
        self.problems.severities,
        self.problems.query,
        self.problems.collapsed,
      )
    None => []
  }
}

///|
/// The list of the active workspace has a matching problem.
pub fn Model::has_matching_problem(self : Model) -> Bool {
  let text = problem_filter_text(self.problems.query)
  match self.active_problems() {
    Some(list) =>
      list.problems
      .iter()
      .any(problem => problem_passes(problem, self.problems.severities, text))
    None => false
  }
}

///|
/// The timer of the `Problems` tab is on: the tab is in view, the page is
/// visible, the UI is connected, and a workspace is open (design SRV-2). The
/// subscription exists only then.
pub fn Model::problems_timer_on(self : Model) -> Bool {
  self.diagnostics.shows_problems() &&
  self.page_visibility is PageVisible &&
  self.connection is Connected &&
  self.active_workspace_ref() is Some(_)
}

///|
/// The model that starts a call of `list_workspace_problems` for a workspace,
/// with a new number.
fn Model::start_problems_call(
  self : Model,
  workspace : @app.WorkspaceRef,
) -> (Model, Array[Effect]) {
  let (problems, generation) = self.problems.started(workspace.workspace)
  ({ ..self, problems, }, [Call(ReadWorkspaceProblems(workspace, generation))])
}

///|
/// Asks for the problems of a workspace with its analysis (design SRV-2).
/// Without `force`, a list that is current and a call in progress stay. With
/// `force`, the UI starts a new call.
fn Model::ensure_problems(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let workspace : @app.WorkspaceRef = {
    project: project_id,
    workspace: workspace_id,
  }
  match self.problems.load_of(workspace_id) {
    Some(Ready(_) | Loading | Refreshing(_)) if !force => (self, [])
    _ => self.start_problems_call(workspace)
  }
}

///|
/// Starts a new call for the active workspace: for `Refresh` and `Retry`.
fn Model::refresh_problems(self : Model) -> (Model, Array[Effect]) {
  guard self.connection is Connected &&
    self.active_workspace_ref() is Some(workspace) else {
    return (self, [])
  }
  self.start_problems_call(workspace)
}

///|
/// The step of the timer of the `Problems` tab. It starts no call while a
/// call for the workspace is in progress.
fn Model::problems_refresh_due(self : Model) -> (Model, Array[Effect]) {
  guard self.problems_timer_on() &&
    self.active_workspace_ref() is Some(workspace) else {
    return (self, [])
  }
  match self.problems.load_of(workspace.workspace) {
    Some(load) if load.in_progress() => (self, [])
    _ => self.start_problems_call(workspace)
  }
}

///|
/// The model after a reply of `list_workspace_problems`. A key of the
/// selection or of a collapsed group that the new list of the active workspace
/// does not have is removed.
fn Model::problems_replied(
  self : Model,
  workspace : @app.WorkspaceId,
  generation : Int32,
  reply : @app.WorkspaceProblems,
) -> Model {
  guard self.connection is Connected else { return self }
  let problems = self.problems.replied(workspace, generation, reply)
  guard problems != self.problems else { return self }
  let problems = if self.active_workspace_id() == Some(workspace) {
    problems.kept_for(reply)
  } else {
    problems
  }
  { ..self, problems, }
}

///|
/// Where the UI goes when a user activates a problem (design UI-4, NAV-2, NAV-3).
#derive(Eq, Debug)
pub(all) enum ProblemDestination {
  /// A document of the packet of a live change, in Review.
  ChangeDocument(item_id~ : String, doc_index~ : Int32)
  /// A current specification, in Review.
  SpecDocument(index~ : Int32)
  /// A document of the Knowledge Base, in its reader.
  KnowledgeDocument(doc_id~ : String)
  /// An active declared product, suite, or standalone component in `Products`.
  ProductItem(selection~ : ProductsSelection)
  /// A resolved scope in the main-canvas configuration code editor.
  ConfigEditorTarget(scope~ : @app.ConfigFileScope)
  /// The `Rules` view of Knowledge, with an optional matching policy/rule target.
  RulesView(target~ : RulesTarget?)
  /// The Plan view that shows the effective workflow (`StateMachine`).
  WorkflowView
  /// An in-workspace file outside any bundle, opened in the read-only source reader.
  WorkspaceFile(String)
  /// The problem opens nothing: its row is text with no control.
  NoDestination
}

///|
pub extend ProblemDestination with Eq::{equal, not_equal}

///|
pub extend ProblemDestination with @debug.Debug::{to_repr}

///|
/// Normalizes path separators to `/` and lowercases ASCII characters for
/// case-insensitive suffix and filename checks.
fn normalize_config_path_ascii(raw : String) -> String {
  let out = StringBuilder()
  for ch in raw {
    if ch == '\\' {
      out.write_char('/')
    } else if ch >= 'A' && ch <= 'Z' {
      out.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      out.write_char(ch)
    }
  }
  out.to_string()
}

///|
fn is_config_extension(lower_name : String) -> Bool {
  lower_name.has_suffix(".toml") ||
  lower_name.has_suffix(".yaml") ||
  lower_name.has_suffix(".yml")
}

///|
fn is_committed_project_config_path(lower_path : String) -> Bool {
  match lower_path {
    "mission-control.toml"
    | "mission-control.yaml"
    | "mission-control.yml"
    | ".mission-control/mission-control.toml"
    | ".mission-control/mission-control.yaml"
    | ".mission-control/mission-control.yml"
    | ".mission-control/config.toml"
    | ".mission-control/config.yaml"
    | ".mission-control/config.yml"
    | ".config/mission-control/config.toml"
    | ".config/mission-control/config.yaml"
    | ".config/mission-control/config.yml" => true
    _ => false
  }
}

///|
fn is_local_override_config_path(lower_path : String) -> Bool {
  let (dir, name) = match lower_path.rev_find("/") {
    Some(at) => (lower_path[:at].to_owned(), lower_path[at + 1:].to_owned())
    None => ("", lower_path)
  }
  let valid_dir = dir == "" ||
    dir == ".mission-control" ||
    dir == ".config/mission-control"
  valid_dir &&
  is_config_extension(name) &&
  (name.contains(".local.") || name.contains(".user."))
}

///|
/// Maps a problem subject to its editable `ConfigFileScope`, covering all
/// committed project config filenames, local/user override filenames, and the
/// fixed `Other` configuration labels (design NAV-2).
pub fn config_scope_for_subject(
  subject : @app.WireFindingSubject,
) -> @app.ConfigFileScope? {
  match subject {
    Other(label="User configuration") => Some(User)
    Other(label="System configuration") => Some(Global)
    Other(label="Workspace configuration") => Some(Project)
    Configuration(path~) => {
      let lower = normalize_config_path_ascii(path)
      if is_local_override_config_path(lower) {
        Some(LocalOverride)
      } else if is_committed_project_config_path(lower) {
        Some(Project)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
/// Verifies that opening `scope` in the configuration editor will open the same
/// file named by `subject` once `config_files` are loaded (design NAV-2).
fn Model::config_scope_matches_subject(
  self : Model,
  scope : @app.ConfigFileScope,
  subject : @app.WireFindingSubject,
) -> Bool {
  match subject {
    Other(_) => true
    Configuration(path~) =>
      match self.config_file_entry(scope) {
        Some(entry) =>
          match entry.path {
            Some(resolved) => {
              let norm_resolved = normalize_config_path_ascii(resolved)
              let norm_subject = normalize_config_path_ascii(path)
              norm_resolved == norm_subject ||
              norm_resolved.has_suffix("/" + norm_subject)
            }
            None => false
          }
        None => true
      }
    _ => false
  }
}

///|
/// Read-only lookup of documents and declared products in the active workspace
/// that a reader or Products view can open, keyed by workspace-relative path.
pub struct DocumentDestinations {
  priv by_path : Map[String, ProblemDestination]
  priv by_product_path : Map[String, ProductsSelection]
}

///|
/// Returns the destination for `path`, or `None` when no loaded list has it.
pub fn DocumentDestinations::get(
  self : DocumentDestinations,
  path : String,
) -> ProblemDestination? {
  self.by_path.get(path)
}

///|
/// Returns the declared product or standalone component selection for `path`,
/// if any.
pub fn DocumentDestinations::product_get(
  self : DocumentDestinations,
  path : String,
) -> ProductsSelection? {
  self.by_product_path.get(path)
}

///|
/// Returns the number of indexed workspace documents.
pub fn DocumentDestinations::length(self : DocumentDestinations) -> Int32 {
  self.by_path.length()
}

///|
fn product_workspace_path(
  bundle_roots : Map[String, String],
  bundle_label : String,
  document_path : String,
) -> String {
  let mut rest = document_path[:]
  while rest.has_prefix("/") {
    rest = rest[1:]
  }
  let base = match bundle_roots.get(bundle_label) {
    Some(root) => root
    None => if bundle_label == "." { "" } else { bundle_label }
  }
  if base.is_empty() {
    rest.to_owned()
  } else {
    "\{base}/\{rest}"
  }
}

///|
/// The documents and declared products of the active workspace that a reader or
/// `Products` view can show, by workspace-relative path.
pub fn Model::document_destinations(self : Model) -> DocumentDestinations {
  let found : Map[String, ProblemDestination] = Map([])
  let products_by_path : Map[String, ProductsSelection] = Map([])
  guard self.active_workspace_value() is Some(ws) else {
    return { by_path: found, by_product_path: products_by_path, }
  }
  let add = (path : String, destination : ProblemDestination) => {
    if !found.contains(path) {
      found[path] = destination
    }
  }
  if self.intent_load(ws.id) is Ready(intent) {
    for item in intent.items {
      for index, doc in item.packet.documents {
        add(doc.path, ChangeDocument(item_id=item.id, doc_index=index))
      }
    }
    for index, doc in intent.specs {
      add(doc.path, SpecDocument(index~))
    }
  }
  let bundle_roots : Map[String, String] = Map([])
  if self.knowledge_load(ws.id) is Ready(kb) {
    for bundle in kb.bundles {
      if bundle.source.container is Workspace {
        let root_path = match bundle.source.location {
          Root => ""
          Subpath(folder) => folder.to_string()
        }
        bundle_roots[bundle.source.name.to_string()] = root_path
      }
    }
    for doc in kb.documents {
      if kb_document_path(kb, doc) is Some(WorkspaceDocument(key)) {
        add(key.path, KnowledgeDocument(doc_id=doc.id))
      }
    }
  }
  if self.active_products_report() is Some(report) {
    for prod in report.products {
      let ws_path = product_workspace_path(
        bundle_roots,
        prod.bundle_label,
        prod.document_path,
      )
      if !products_by_path.contains(ws_path) {
        products_by_path[ws_path] = SelectedProduct(
          prod.bundle_label,
          prod.document_path,
        )
      }
    }
    for comp in report.standalone_components {
      let ws_path = product_workspace_path(
        bundle_roots,
        comp.bundle_label,
        comp.document_path,
      )
      if !products_by_path.contains(ws_path) {
        products_by_path[ws_path] = SelectedStandaloneComponent(
          comp.bundle_label,
          comp.document_path,
        )
      }
    }
  }
  { by_path: found, by_product_path: products_by_path, }
}

///|
/// Where a problem opens, with the documents and declared products that a
/// reader or structured view can show (design UI-4, NAV-2, NAV-3).
pub fn Model::problem_destination_among(
  self : Model,
  documents : DocumentDestinations,
  problem : @app.WireProblem,
) -> ProblemDestination {
  if problem.subject is Document(path~) {
    if problem.line is None &&
      documents.product_get(path) is Some(selection) &&
      self.has_perspectives() {
      return ProductItem(selection~)
    }
    if documents.get(path) is Some(destination) {
      return destination
    }
  }
  if problem.source is Workflow(..) && self.has_perspectives() {
    return WorkflowView
  }
  if problem.source is RulePlan && self.has_perspectives() {
    let target : RulesTarget? = match problem.subject {
      PolicyFile(path~) | Configuration(path~) => Some(PolicyOnly(path~))
      _ => None
    }
    return RulesView(target~)
  }
  if problem.subject is PolicyFile(path~) && self.has_perspectives() {
    let target : RulesTarget = match problem.source {
      Rule(rule~) => PolicyAndRule(path~, name=rule)
      _ => PolicyOnly(path~)
    }
    return RulesView(target=Some(target))
  }
  if config_scope_for_subject(problem.subject) is Some(scope) &&
    self.config_scope_matches_subject(scope, problem.subject) {
    let allowed = match scope {
      Project | LocalOverride => self.active_workspace_ref() is Some(_)
      User | Global => self.connection is Connected
    }
    if allowed {
      return ConfigEditorTarget(scope~)
    }
  }
  if problem.subject is Document(path~) &&
    self.active_workspace_ref() is Some(_) &&
    (Some(@resource.WorkspacePath(path)) catch { _ => None }) is Some(_) {
    return WorkspaceFile(path)
  }
  NoDestination
}

///|
/// Where a problem of the active workspace opens (design UI-4).
pub fn Model::problem_destination(
  self : Model,
  problem : @app.WireProblem,
) -> ProblemDestination {
  self.problem_destination_among(self.document_destinations(), problem)
}

///|
/// Switches to the Plan perspective on the State Machine view, which shows the
/// effective workflow and its problems, and records one navigation history
/// entry so `Alt+Left` returns to the previous perspective or view.
fn Model::open_workflow_view(self : Model) -> (Model, Array[Effect]) {
  let keep_pinned = self.inspector_dock is Pinned
  let base = if keep_pinned {
    self
  } else {
    self.update_active_mockup(ws => ws.close_inspector())
  }
  let moved : Model = {
    ..base.with_perspective(Plan),
    plan_view: StateMachine,
  }
  let history = base.history.push(moved.nav_target())
  (
    {
      ..moved,
      main_surface: PerspectiveSurface,
      settings: Closed,
      sidebar_hover: None,
      live_inspector: if keep_pinned {
        base.live_inspector
      } else {
        LiveInspectorClosed
      },
      history,
    },
    [],
  )
}

///|
/// Ensures `intent`, `knowledge`, and `products` loads start when the
/// `Problems` drawer is open so document and product problem rows resolve their
/// destinations from any starting perspective (design NAV-1).
fn Model::ensure_problem_destinations(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected else { return (self, []) }
  let (m1, e1) = self.ensure_intent(project_id, workspace_id)
  let (m2, e2) = m1.ensure_knowledge(project_id, workspace_id)
  let (m3, e3) = m2.ensure_products(project_id, workspace_id)
  (m3, [..e1, ..e2, ..e3])
}

///|
/// Switches to the `Products` strip item and selects `selection` (design NAV-3).
fn Model::open_product_for_problem(
  self : Model,
  selection : ProductsSelection,
) -> (Model, Array[Effect]) {
  let moved : Model = {
    ..self,
    strip: Products,
    main_surface: PerspectiveSurface,
    settings: Closed,
    sidebar_hover: None,
    products_selection: selection,
    product_detail_tab: Overview,
  }
  let history = self.history.push(moved.nav_target())
  ({ ..moved, history, }, [])
}

///|
/// Opens `scope` in the main-canvas configuration code editor and records a
/// pending line jump when `line` is present (design NAV-2).
fn Model::open_config_editor_for_problem(
  self : Model,
  scope : @app.ConfigFileScope,
  subject : @app.WireFindingSubject,
  line : Int32?,
) -> (Model, Array[Effect]) {
  let pending_config_problem : PendingConfigProblem? = match subject {
    Configuration(path~) => Some({ scope, path, })
    _ => None
  }
  let (opened, effects) = self.do_action(OpenConfigEditor(scope))
  match line {
    Some(n) => {
      let req_id = opened.next_config_line_request + 1
      let line_index = if n > 0 { n - 1 } else { 0 }
      (
        {
          ..opened,
          focused_config_line: Some({
            scope,
            line: line_index,
            request_id: req_id,
          }),
          pending_config_problem,
          next_config_line_request: req_id,
          rule_plans: { ..opened.rule_plans, pending_target: None, },
        },
        effects,
      )
    }
    None =>
      (
        {
          ..opened,
          focused_config_line: None,
          pending_config_problem,
          rule_plans: { ..opened.rule_plans, pending_target: None, },
        },
        effects,
      )
  }
}

///|
/// Opens `Knowledge -> Rules` and selects the matching policy and/or rule
/// immediately when the rule plan is ready, or stores `pending_target` bound
/// to the active `(workspace, scope)` until `RulePlanRead` arrives (design NAV-3).
fn Model::open_rules_view_for_problem(
  self : Model,
  target~ : RulesTarget?,
) -> (Model, Array[Effect]) {
  let (opened, effects) = self.do_action(SetKnowledgeView(Rules))
  guard target is Some(t) else {
    return (
      { ..opened, rule_plans: { ..opened.rule_plans, pending_target: None, }, },
      effects,
    )
  }
  guard opened.active_workspace_ref() is Some(ws_ref) else {
    return (
      { ..opened, rule_plans: { ..opened.rule_plans, pending_target: None, }, },
      effects,
    )
  }
  let key : RulePlanScopeKey = {
    workspace: ws_ref.workspace,
    scope: opened.rule_plans.scope,
  }
  match opened.rule_plans.load_of(key) {
    Some(RulePlanReady(plan)) => {
      let (targeted, target_effects) = opened.apply_or_switch_rules_target(
        ws_ref, plan, t,
      )
      (targeted, [..effects, ..target_effects])
    }
    _ =>
      (
        {
          ..opened,
          rule_plans: {
            ..opened.rule_plans,
            pending_target: Some({ key, target: t, }),
          },
        },
        effects,
      )
  }
}

///|
/// Opens `Knowledge -> Rules` targeting `rule_name` directly from a clickable
/// rule pill in the `Problems` drawer, using `subject` to switch to the owning
/// bundle scope when `rule_name` belongs to a bundle layer.
fn Model::open_problem_rule(
  self : Model,
  rule_name : RuleName,
  subject : @app.WireFindingSubject,
) -> (Model, Array[Effect]) {
  guard self.has_perspectives() else { return (self, []) }
  let (opened, effects) = self.open_rules_view_for_problem(
    target=Some(RuleWithSubject(name=rule_name.as_str(), subject~)),
  )
  (
    {
      ..opened,
      main_surface: PerspectiveSurface,
      settings: Closed,
      focused_config_line: None,
      pending_config_problem: None,
    },
    effects,
  )
}

///|
/// The model with the destination of a problem in view. A problem with a line
/// gets the `Source` mode of its reader and the line in view, as a finding of
/// the `Scoring` tab does.
fn Model::open_problem(
  self : Model,
  problem : @app.WireProblem,
) -> (Model, Array[Effect]) {
  if problem.subject is Document(_) &&
    self.connection is Connected &&
    self.active_workspace_ref() is Some(ws) &&
    self.problem_destination(problem) is WorkspaceFile(_) {
    let (loading, effects) = self.ensure_problem_destinations(
      ws.project,
      ws.workspace,
    )
    if loading.destinations_loading(ws.workspace) {
      return (
        { ..loading, main_surface: ResolvingDocument(ws, problem), },
        effects,
      )
    }
  }
  self.open_resolved_problem(problem)
}

///|
fn Model::destinations_loading(self : Model, id : @app.WorkspaceId) -> Bool {
  self.intent_load(id) is Loading ||
  self.products_load(id) is Loading ||
  self.knowledge_load(id) is Loading
}

///|
fn Model::open_resolved_problem(
  self : Model,
  problem : @app.WireProblem,
) -> (Model, Array[Effect]) {
  let dest = self.problem_destination(problem)
  if dest is ConfigEditorTarget(scope~) {
    return self.open_config_editor_for_problem(
      scope,
      problem.subject,
      problem.line,
    )
  }
  let (opened, effects) : (Model, Array[Effect]) = match dest {
    ChangeDocument(item_id~, doc_index~) =>
      step_alone(self, LivePacketOpened(item_id, doc_index))
    SpecDocument(index~) => step_alone(self, LiveSpecOpened(index))
    KnowledgeDocument(doc_id~) => self.open_kb_document_from_elsewhere(doc_id)
    ProductItem(selection~) => self.open_product_for_problem(selection)
    RulesView(target~) => self.open_rules_view_for_problem(target~)
    WorkflowView => self.open_workflow_view()
    WorkspaceFile(path) => {
      guard self.active_workspace_ref() is Some(workspace) else {
        return (self, [])
      }
      let generation = self.source_generation + 1
      let req : SourceRequest = {
        workspace,
        path,
        line: problem.line,
        generation,
      }
      return (
        {
          ..self,
          source_generation: generation,
          main_surface: WorkspaceSource(req, None),
          settings: Closed,
          focused_config_line: None,
          pending_config_problem: None,
          rule_plans: { ..self.rule_plans, pending_target: None, },
        },
        [Call(ReadWorkspaceSource(req))],
      )
    }
    ConfigEditorTarget(..) | NoDestination => return (self, [])
  }
  // The destination is in the main area, also when a configuration editor
  // was there. Clear any stale pending Rules target when opening a non-Rules
  // destination.
  let next_rule_plans = if dest is RulesView(..) {
    opened.rule_plans
  } else {
    { ..opened.rule_plans, pending_target: None, }
  }
  let opened = {
    ..opened,
    main_surface: PerspectiveSurface,
    settings: Closed,
    focused_config_line: None,
    pending_config_problem: None,
    rule_plans: next_rule_plans,
  }
  guard problem.line is Some(line) &&
    opened.open_comment_document() is Some(WorkspaceDocument(key)) else {
    return (opened, effects)
  }
  let line_index = line - 1
  let read_mode : ReadMode = if opened.perspective is Review {
    Source
  } else {
    opened.read_mode
  }
  let kb_read_mode = if opened.perspective is Knowledge {
    KbSource
  } else {
    opened.kb_read_mode
  }
  let base = if read_mode == opened.read_mode &&
    kb_read_mode == opened.kb_read_mode {
    opened
  } else {
    opened.with_composer_closed()
  }
  (
    {
      ..base,
      read_mode,
      kb_read_mode,
      scorecards: {
        ..base.scorecards,
        focused_source_line: Some((key, line_index)),
      },
    },
    [..effects, ScrollToSourceLine(line_index)],
  )
}

///|
/// The model with a problem selected and its destination in view. The drawer
/// stays open, and the focus stays on the row.
fn Model::activate_problem(
  self : Model,
  key : ProblemKey,
) -> (Model, Array[Effect]) {
  let selected : Model = {
    ..self,
    problems: {
      ..self.problems,
      selected: Some(key),
      focus: Some(ProblemRow(key)),
    },
  }
  let (opened, effects) = selected.open_problem(key.problem)
  match tree_place_of(opened.active_problem_groups(), ProblemRow(key)) {
    Some(place) => (opened, [..effects, KeepFocusOn(ProblemsTreeItemAt(place))])
    None => (opened, effects)
  }
}

///|
/// The step of `F8` and `Shift+F8`, and of their palette entries: the next or
/// the previous matching problem is selected, the `Problems` tab shows it in
/// its expanded group, and its destination opens (requirement `What the
/// problem keys show`). With no matching problem the model does not change.
fn Model::go_to_problem(
  self : Model,
  forward~ : Bool,
) -> (Model, Array[Effect]) {
  if self.active_problems() is None &&
    self.active_workspace_ref() is Some(target) {
    let shown = {
      ..self,
      sidebar_hover: None,
      diagnostics: { ..self.diagnostics, open: true, tab: Problems, },
      problems: { ..self.problems, pending_direction: Some(forward), },
    }
    return shown.ensure_problems(target.project, target.workspace)
  }
  let groups = self.active_problem_groups()
  let key = if forward {
    next_problem(groups, self.problems.selected)
  } else {
    previous_problem(groups, self.problems.selected)
  }
  guard key is Some(key) else { return (self, []) }
  let shown : Model = {
    ..self,
    sidebar_hover: None,
    diagnostics: { ..self.diagnostics, open: true, tab: Problems, },
    problems: {
      ..self.problems,
      selected: Some(key),
      focus: Some(ProblemRow(key)),
      collapsed: self.problems.collapsed.filter(subject => {
        subject != key.problem.subject
      }),
    },
  }
  let (with_dests, dest_effects) = match
    (shown.open_id(), shown.active_workspace_value()) {
    (Some(project_id), Some(ws)) =>
      shown.ensure_problem_destinations(project_id, ws.id)
    _ => (shown, [])
  }
  let (opened, effects) = with_dests.open_problem(key.problem)
  let all_effects : Array[Effect] = [..dest_effects, ..effects]
  match tree_place_of(opened.active_problem_groups(), ProblemRow(key)) {
    Some(place) => (opened, [..all_effects, ShowElement(place.id())])
    None => (opened, all_effects)
  }
}

///|
/// The model with a group collapsed or expanded, and the focus on its header.
fn Model::set_problem_group_collapsed(
  self : Model,
  subject : @app.WireFindingSubject,
  collapsed : Bool,
) -> (Model, Array[Effect]) {
  let others = self.problems.collapsed
    .iter()
    .filter(other => other != subject)
    .collect()
  if collapsed {
    others.push(subject)
  }
  let next : Model = {
    ..self,
    problems: {
      ..self.problems,
      collapsed: ReadOnlyArray::from_array(others),
      focus: Some(GroupHeader(subject)),
    },
  }
  match tree_place_of(next.active_problem_groups(), GroupHeader(subject)) {
    Some(place) => (next, [Focus(ProblemsTreeItemAt(place))])
    None => (next, [])
  }
}

///|
/// The model with the tab stop of the list on an item, and the focus there.
fn Model::move_problems_focus(
  self : Model,
  item : ProblemsTreeItem,
) -> (Model, Array[Effect]) {
  guard tree_place_of(self.active_problem_groups(), item) is Some(place) else {
    return (self, [])
  }
  (
    { ..self, problems: { ..self.problems, focus: Some(item), }, },
    [Focus(ProblemsTreeItemAt(place))],
  )
}

///|
/// The model with each group of the list of the active workspace collapsed.
fn Model::collapse_all_problem_groups(self : Model) -> Model {
  guard self.active_problems() is Some(list) else { return self }
  let subjects : Array[@app.WireFindingSubject] = []
  for key in problem_keys(list.problems) {
    if subjects.last() != Some(key.problem.subject) {
      subjects.push(key.problem.subject)
    }
  }
  let focus = match self.problems.focus {
    Some(ProblemRow(key)) => Some(GroupHeader(key.problem.subject))
    other => other
  }
  {
    ..self,
    problems: {
      ..self.problems,
      collapsed: ReadOnlyArray::from_array(subjects),
      focus,
    },
  }
}

///|
/// A count with a comma before each group of three digits, such as `1,240`.
/// A number below 0 is not a count, and gets no comma.
fn grouped_digits(value : Int64) -> String {
  let digits = value.to_string()
  guard value >= 0L else { return digits }
  let out = StringBuilder()
  let length = digits.length()
  for index, ch in digits {
    if index > 0 && (length - index) % 3 == 0 {
      out.write_char(',')
    }
    out.write_char(ch)
  }
  out.to_string()
}

///|
/// A count with its word: `1 error`, `2 errors`.
fn counted(count : Int32, word : String) -> String {
  if count == 1 {
    "1 \{word}"
  } else {
    "\{count} \{word}s"
  }
}

///|
/// The accessible name of the `Problems` control of the status bar: the word,
/// and the numbers of errors and of warnings when the UI has a list
/// (requirement `Problems control in the status bar`).
pub fn problems_control_label(counts : @app.WireProblemCounts?) -> String {
  match counts {
    Some(counts) => {
      let errors = counted(counts.errors, "error")
      let warnings = counted(counts.warnings, "warning")
      "Problems: \{errors}, \{warnings}"
    }
    None => "Problems"
  }
}

///|
/// The accessible name of the row of a problem: the severity, the message, the
/// source, and the line when the problem has one.
pub fn problem_row_label(problem : @app.WireProblem) -> String {
  let severity = problem_severity_label(problem.severity)
  let source = problem_source_label(problem.source)
  let place = match problem.line {
    Some(line) => "\{source}, line \{line}"
    None => source
  }
  "\{severity}: \{problem.message.as_str()} (\{place})"
}

///|
/// The accessible name of the header of the group: the subject and the number
/// of its matching problems.
pub fn ProblemGroup::header_label(self : ProblemGroup) -> String {
  let count = counted(self.rows.length(), "problem")
  "\{self.label()}, \{count}"
}

///|
/// The text for a reply that does not have each problem of the workspace, or
/// `None` when it has each one (requirement `States of the tab without
/// problems in view`).
pub fn problems_omitted_text(list : @app.WorkspaceProblems) -> String? {
  guard list.omitted > 0 else { return None }
  let shown = grouped_digits(list.problems.length().to_int64())
  let total = grouped_digits(list.counts.total())
  Some("Showing \{shown} of \{total} problems. Errors show first.")
}

///|
/// What the `Problems` tab shows below its filters (design UI-7). A list that
/// the UI does not have is never a list with no problem.
#derive(Eq, Debug)
pub(all) enum ProblemsTabBody {
  /// No workspace is open.
  NoWorkspace
  /// The first call for the workspace is in progress.
  FirstLoad
  /// The UI has no list, with the reason.
  NoList(String)
  /// The list is loaded and has no problem.
  Clean
  /// The list has problems, and the filters hide each of them.
  AllFiltered
  /// The groups of the matching problems.
  Groups(ReadOnlyArray[ProblemGroup])
}

///|
pub extend ProblemsTabBody with Eq::{equal, not_equal}

///|
pub extend ProblemsTabBody with @debug.Debug::{to_repr}

///|
/// What the `Problems` tab shows for the workspace in view.
pub fn Model::problems_tab_body(self : Model) -> ProblemsTabBody {
  guard self.active_workspace_value() is Some(_) else { return NoWorkspace }
  match self.active_problems_load() {
    None =>
      if self.connection is Connected {
        FirstLoad
      } else {
        NoList(problems_not_connected)
      }
    Some(Loading) => FirstLoad
    Some(Failed(reason)) => NoList(reason)
    Some(Ready(list) | Refreshing(list) | NotCurrent(list, ..)) => {
      guard !list.problems.is_empty() else { return Clean }
      let groups = self.active_problem_groups()
      if groups.is_empty() {
        AllFiltered
      } else {
        Groups(groups)
      }
    }
  }
}

///|
/// The reason of a list in view that is not current, or `None` for a list that
/// is current and for no list (requirement `Failed and old problem lists`).
pub fn Model::problems_not_current(self : Model) -> String? {
  match self.active_problems_load() {
    Some(NotCurrent(_, reason~)) => Some(reason)
    _ => None
  }
}
