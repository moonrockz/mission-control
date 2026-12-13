// The Today view of Home (spec `app/home`): the facts that the view shows,
// derived from the last reply of `list_runs` for each project. The view only
// draws them.

///|
/// A view of Home in its list column.
#derive(Eq, Debug)
pub(all) enum HomeView {
  /// The work that needs the person, and the health of the runs in flight.
  Today
  /// The view of a persona. No persona has a view yet.
  PersonaView(Persona)
}

///|
pub extend HomeView with Eq::{equal, not_equal}

///|
pub extend HomeView with @debug.Debug::{to_repr}

///|
/// A persona that Home can have a view for. The product bundle has not decided
/// these views yet (design "Open Questions").
#derive(Eq, Debug)
pub(all) enum Persona {
  Owner
  Reviewer
}

///|
pub extend Persona with Eq::{equal, not_equal}

///|
pub extend Persona with @debug.Debug::{to_repr}

///|
/// The views of Home in the order of the list column.
pub fn HomeView::all() -> ReadOnlyArray[HomeView] {
  [Today, PersonaView(Owner), PersonaView(Reviewer)]
}

///|
/// The name of the view.
pub fn HomeView::label(self : HomeView) -> String {
  match self {
    Today => "Today"
    PersonaView(Owner) => "Owner"
    PersonaView(Reviewer) => "Reviewer"
  }
}

///|
/// The view has content. A persona view has none yet, so the user cannot
/// select it.
pub fn HomeView::is_ready(self : HomeView) -> Bool {
  self is Today
}

///|
/// The DOM ID of the title of the Today view.
pub let today_title_id : String = "mc-today-title"

///|
/// The difference between the local time of the browser and UTC, in minutes,
/// such as `120` for UTC+2. The page reads it one time, when it starts.
#derive(Eq, Debug)
pub struct UtcOffset {
  minutes : Int32
}

///|
pub extend UtcOffset with Eq::{equal, not_equal}

///|
pub extend UtcOffset with @debug.Debug::{to_repr}

///|
/// Raised when a number of minutes is not the offset of a time zone.
#derive(Eq, Debug)
pub(all) suberror UtcOffsetError {
  /// The number is out of -14 h to +14 h.
  OffsetOutOfRange(Int32)
}

///|
/// Makes an offset of -840 to 840 minutes (-14 h to +14 h).
pub fn UtcOffset::UtcOffset(minutes : Int32) -> UtcOffset raise UtcOffsetError {
  guard minutes >= -840 && minutes <= 840 else {
    raise OffsetOutOfRange(minutes)
  }
  { minutes, }
}

///|
/// The offset of UTC itself.
pub fn UtcOffset::utc() -> UtcOffset {
  { minutes: 0, }
}

///|
/// The time of day of `at` in the local time, such as `09:05`.
pub fn clock_text(at : @app.UnixMillis, offset : UtcOffset) -> String {
  let day = 24L * 60L
  let minutes = at.to_int64() / 60_000L + offset.minutes.to_int64()
  let of_day = (minutes % day + day) % day
  let hours = (of_day / 60L).to_int()
  let mins = (of_day % 60L).to_int()
  "\{hours.to_string().pad_start(2, '0')}:\{mins.to_string().pad_start(2, '0')}"
}

///|
/// The time from `since` to `until` in whole minutes, hours or days, such as
/// `6m`, `3h` or `1d`. A time after `until` is `0m`. The CLI shows the same text
/// (`run list`).
pub fn age_text(since : @app.UnixMillis, until : @app.UnixMillis) -> String {
  let elapsed = until.to_int64() - since.to_int64()
  let minutes = if elapsed > 0L { elapsed / 60_000L } else { 0L }
  if minutes < 60L {
    "\{minutes}m"
  } else if minutes < 24L * 60L {
    "\{minutes / 60L}h"
  } else {
    "\{minutes / (24L * 60L)}d"
  }
}

///|
/// The kind of a run as people read it, such as `Campaign`.
pub fn run_kind_label(kind : @app.RunKind) -> String {
  match kind {
    Spike => "Spike"
    Campaign => "Campaign"
    Change => "Change"
    Branch => "Branch"
  }
}

///|
/// The ticked tasks and all tasks of the changes of a run, or `None` for a run
/// that names no change.
pub fn run_tasks(run : @app.Run) -> (Int32, Int32)? {
  guard !run.changes.is_empty() else { None }
  let ticked = run.changes.iter().fold(init=0, (sum, t) => sum + t.ticked)
  let total = run.changes.iter().fold(init=0, (sum, t) => sum + t.total)
  Some((ticked, total))
}

///|
/// The part of the budget of a run that it used after its last delivery commit,
/// from 0 to 1: the larger of its requirement lines and its commits against the
/// limits of `Off plan`. A run with no branch uses none of it.
pub fn run_budget_used(run : @app.Run) -> Double {
  guard run.size is Some(size) else { 0.0 }
  let lines = size.requirement_lines_after_delivery.to_double() /
    @app.off_plan_requirement_lines.to_double()
  let commits = size.commits_after_delivery.to_double() /
    @app.off_plan_commits.to_double()
  let used = if lines > commits { lines } else { commits }
  if used > 1.0 {
    1.0
  } else {
    used
  }
}

///|
/// The run is above its budget: it has more requirement lines or commits after
/// its last delivery commit than the limits of `Off plan`.
pub fn run_over_budget(run : @app.Run) -> Bool {
  guard run.size is Some(size) else { false }
  size.requirement_lines_after_delivery > @app.off_plan_requirement_lines ||
  size.commits_after_delivery > @app.off_plan_commits
}

///|
/// A count and its noun, such as `1 line` or `2,400 lines`.
pub fn count_text(count : Int32, noun : String) -> String {
  if count == 1 {
    "1 \{noun}"
  } else {
    "\{grouped(count)} \{noun}s"
  }
}

///|
/// A number with a comma between each group of three digits, such as `2,400`.
pub fn grouped(count : Int32) -> String {
  let digits = count.abs().to_string()
  let out = StringBuilder()
  if count < 0 {
    out.write_char('-')
  }
  let n = digits.length()
  for i, ch in digits {
    if i > 0 && (n - i) % 3 == 0 {
      out.write_char(',')
    }
    out.write_char(ch)
  }
  out.to_string()
}

///|
/// A run of a project on Home, with the time of the reply that gave it.
#derive(Eq, Debug)
pub struct HomeRun {
  verdict : @app.TriggerActivity?
  project : @app.Project
  run : @app.Run
  /// The time of the reply. The idle time of the run is counted to it.
  at : @app.UnixMillis
}

///|
pub extend HomeRun with Eq::{equal, not_equal}

///|
pub extend HomeRun with @debug.Debug::{to_repr}

///|
/// An item of the panel `Action items`: a thing that needs the person.
#derive(Eq, Debug)
pub(all) enum ActionItem {
  /// An open pull request that is not a draft. Its control opens it on its host.
  ReviewPullRequest(@app.Project, @app.PullRequest)
  /// A run whose tasks are all ticked, and whose change is not archived.
  ArchiveRun(@app.Project, @app.Run)
  /// A run with more requirements or commits after delivery than its budget.
  ReplanRun(@app.Project, @app.Run)
  TriggerDecision(@app.Project, @app.Run, @app.TriggerEntry)
}

///|
pub extend ActionItem with Eq::{equal, not_equal}

///|
pub extend ActionItem with @debug.Debug::{to_repr}

///|
/// An event of the panel `Recent`.
#derive(Eq, Debug)
pub(all) enum RecentEvent {
  /// A pull request that merged in the 24 hours before the reply.
  Merged(@app.Project, @app.Merge)
  /// The last commit of a run.
  Committed(@app.Project, @app.Run)
}

///|
pub extend RecentEvent with Eq::{equal, not_equal}

///|
pub extend RecentEvent with @debug.Debug::{to_repr}

///|
/// The time of the event.
pub fn RecentEvent::at(self : RecentEvent) -> @app.UnixMillis {
  match self {
    Merged(_, merge) => merge.merged_at
    Committed(_, run) => run.last_commit_at
  }
}

///|
/// The number of events in the panel `Recent`.
pub let recent_limit : Int32 = 10

///|
/// The base of a project and the time of its last update, from one reply.
#derive(Eq, Debug)
pub struct BaseAge {
  project : @app.Project
  base : @app.LineName
  updated_at : @app.UnixMillis
  source : @app.BaseTimeSource
  /// The time of the reply. The age of the base is counted to it.
  at : @app.UnixMillis
}

///|
pub extend BaseAge with Eq::{equal, not_equal}

///|
pub extend BaseAge with @debug.Debug::{to_repr}

///|
/// The facts of the Today view (spec `app/home`).
#derive(Eq, Debug)
pub struct TodayFacts {
  /// The active runs of each available project in the order of
  /// `Run::compare`.
  runs : ReadOnlyArray[HomeRun]
  /// The parked runs of each available project in the order of
  /// `ParkedRun::compare`. No number counts them (spec "Four numbers").
  parked : ReadOnlyArray[HomeParkedRun]
  action_items : ReadOnlyArray[ActionItem]
  /// The newest events first, at most `recent_limit`.
  recent : ReadOnlyArray[RecentEvent]
  /// The active runs that have a branch.
  runs_in_flight : Int32
  /// The active runs with the health `Off plan`.
  off_plan : Int32
  /// The open pull requests of each project, or `None` when the state of the
  /// pull requests of a project is `Unknown`.
  open_pull_requests : Int32?
  /// Each project whose runs are unavailable, with the reason.
  unavailable : ReadOnlyArray[(@app.Project, String)]
  /// Each project whose pull requests are unknown, with the reason.
  unknown_pull_requests : ReadOnlyArray[(@app.Project, String)]
  /// The base of each available project.
  bases : ReadOnlyArray[BaseAge]
  /// The time of the newest reply, or `None` before the first reply.
  replied_at : @app.UnixMillis?
  /// A project of the list has no reply yet.
  waiting : Bool
  /// The list has more than one project, so each run names its project.
  names_projects : Bool
}

///|
pub extend TodayFacts with Eq::{equal, not_equal}

///|
pub extend TodayFacts with @debug.Debug::{to_repr}

///|
/// The facts of the Today view from the last reply of each project in the list.
pub fn Model::today(self : Model) -> TodayFacts {
  let projects = self.projects
    .unwrap_or([])
    .filter(p => self.discovery is None || self.discovery == Some(p.id))
  let runs : Array[HomeRun] = []
  let parked : Array[HomeParkedRun] = []
  let reviews : Array[ActionItem] = []
  let merges : Array[RecentEvent] = []
  let unavailable : Array[(@app.Project, String)] = []
  let unknown : Array[(@app.Project, String)] = []
  let bases : Array[BaseAge] = []
  let mut open_pull_requests : Int32? = Some(0)
  let mut replied_at : @app.UnixMillis? = None
  let mut waiting = false
  for project in projects {
    guard self.runs_load(project.id).bind(RunsLoad::reply) is Some(reply) else {
      waiting = true
      continue
    }
    if reply.runs is Empty && reply.at == @app.UnixMillis::zero() {
      continue
    }
    replied_at = match replied_at {
      Some(time) if time >= reply.at => Some(time)
      _ => Some(reply.at)
    }
    match reply.runs {
      Empty => ()
      Unavailable(reason) => unavailable.push((project, reason))
      Available(report) => {
        for run in report.runs {
          runs.push({
            project,
            run,
            at: reply.at,
            verdict: self.automation.latest(project.id, run),
          })
        }
        for item in report.parked {
          parked.push({ project, parked: item, at: reply.at, })
        }
        bases.push({
          project,
          base: report.base,
          updated_at: report.base_updated_at,
          source: report.base_time_source,
          at: reply.at,
        })
        match report.pull_requests {
          Unknown(reason) => {
            unknown.push((project, reason))
            open_pull_requests = None
          }
          Known(_) =>
            open_pull_requests = open_pull_requests.map(count => {
              count + report.open_pull_requests.length()
            })
        }
        for pull_request in report.open_pull_requests {
          if !pull_request.draft {
            reviews.push(ReviewPullRequest(project, pull_request))
          }
        }
        for merge in report.recent_merges {
          merges.push(Merged(project, merge))
        }
      }
    }
  }
  runs.sort_by((a, b) => a.run.compare(b.run))
  parked.sort_by((a, b) => a.parked.compare(b.parked))
  let action_items : Array[ActionItem] = [..reviews]
  for item in runs {
    if item.run.health is Stuck {
      action_items.push(ArchiveRun(item.project, item.run))
    }
  }
  for item in runs {
    if item.run.health is OffPlan {
      action_items.push(ReplanRun(item.project, item.run))
    }
  }
  self.automation.append_inbox(runs, action_items)
  let recent : Array[RecentEvent] = [..merges]
  for item in runs {
    recent.push(Committed(item.project, item.run))
  }
  // Newest first. The sort is stable, so events of the same time keep the
  // order of the merges and then of the runs.
  recent.sort_by((a, b) => Compare::compare(b.at(), a.at()))
  let recent = if recent.length() > recent_limit {
    recent[:recent_limit].to_owned()
  } else {
    recent
  }
  {
    runs: ReadOnlyArray::from_array(runs),
    parked: ReadOnlyArray::from_array(parked),
    action_items: ReadOnlyArray::from_array(action_items),
    recent: ReadOnlyArray::from_array(recent),
    runs_in_flight: runs
    .iter()
    .filter(item => item.run.branch is Some(_))
    .count(),
    off_plan: runs.iter().filter(item => item.run.health is OffPlan).count(),
    open_pull_requests: if bases.is_empty() {
      None
    } else {
      open_pull_requests
    },
    unavailable: ReadOnlyArray::from_array(unavailable),
    unknown_pull_requests: ReadOnlyArray::from_array(unknown),
    bases: ReadOnlyArray::from_array(bases),
    replied_at,
    waiting,
    names_projects: projects.length() > 1,
  }
}
