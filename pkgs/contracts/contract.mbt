///|
/// A command the CLI, the web UI and the desktop shell all understand. A
/// command is a single word, such as `version`, or a noun and a verb, such as
/// `kb validate`. `desktop` is a command that also has verbs.
#derive(Eq, Debug)
pub(all) enum Command {
  Help
  Version
  Kb(KbCommand)
  Config(ConfigCommand)
  Project(ProjectCommand)
  Workspace(WorkspaceCommand)
  Trigger(TriggerCommand)
  Improve
  Approval(ApprovalCommand)
  Action(ActionCommand)
  Run(RunCommand)
  Product(ProductCommand)
  Workflow(WorkflowCommand)
  Planning(PlanningCommand)
  Intent(IntentCommand)
  Work(WorkCommand)
  Ledger(LedgerCommand)
  Dictionary(DictionaryCommand)
  Agent(AgentCommand)
  Tool(ToolCommand)
  Decision(DecisionCommand)
  Attest(AttestCommand)
  Release(ReleaseCommand)
  Flag(FlagCommand)
  Campaign(CampaignCommand)
  /// Opens Mission Control in the browser.
  Web
  /// Issues a short-lived access code to reconnect a browser view.
  Token
  /// Opens the desktop app, or installs it.
  Desktop(DesktopCommand)
  /// Shows the instances that run.
  Status
  /// Stops the server of an instance.
  Stop
  /// Runs the server of an instance in the foreground.
  Serve
  /// Runs the opt-in stdio MCP adapter for Mission Control tools.
  Mcp
  /// Checks host environment, configuration layers, mounts, and workspace readiness.
  Doctor
  /// Resume guided setup in this instance.
  Setup
  /// Compare approved source snapshots without changing the workspace.
  Dry
}

///|
/// A verb of the `kb` noun, which checks and inspects knowledge bundles.
#derive(Eq, Debug)
pub(all) enum KbCommand {
  Validate
  Rules(RulesCommand)
  Profiles(ProfilesCommand)
}

///|
/// A verb of `kb rules`.
#derive(Eq, Debug)
pub(all) enum RulesCommand {
  List
  Show
  Check
  Test
}

///|
/// A verb of `kb profiles`.
#derive(Eq, Debug)
pub(all) enum ProfilesCommand {
  List
  Show
}

///|
/// A verb of the `config` noun.
#derive(Eq, Debug)
pub(all) enum ConfigCommand {
  Show
  Claude
}

///|
/// A verb of the `project` noun, which changes and shows the project list of an
/// instance.
#derive(Eq, Debug)
pub(all) enum ProjectCommand {
  Add
  Remove
  List
  Show
}

///|
/// A verb of the `workspace` noun, which lists, inspects, and manages peer
/// workspaces of a project.
#derive(Eq, Debug)
pub(all) enum WorkspaceCommand {
  Add
  Forget
  List
  Show
  Sources
  Create
  Rename
  Reset
  Delete
}

///|
/// A verb of the `run` noun, which lists and manages the runs of a project: its
/// OpenSpec changes, campaigns, spikes, branches in flight, and durable live
/// workflow runs.
#derive(Eq, Debug)
pub(all) enum RunCommand {
  List
  Start
  Advance
  RecordStep
  Show
  Audit
}

///|
#derive(Eq, Debug)
pub(all) enum TriggerCommand {
  List
  Show
  History
  Preview
  Save
  Adopt
  Evaluate
  Pause
  Resume
  Grant
  Revoke
}

///|
#derive(Eq, Debug)
pub(all) enum ApprovalCommand {
  List
  Approve
  Reject
}

///|
#derive(Eq, Debug)
pub(all) enum ActionCommand {
  List
  Show
  Respond
}

///|
/// A verb of the `product` noun, which lists, authors, archives, restores,
/// bins, inspects trash, and permanently purges products, suites, and
/// components of a project.
#derive(Eq, Debug)
pub(all) enum ProductCommand {
  List
  Create
  Update
  Archive
  Restore
  Bin
  Trash
  Purge
}

///|
/// A verb of the `planning` noun, which shows the milestones, workstreams and
/// roadmaps of a project.
#derive(Eq, Debug)
pub(all) enum PlanningCommand {
  List
  Map
  Unmap
  Counterparts
  CreateGitHub
}

///|
pub extend PlanningCommand with Eq::{not_equal, equal}

///|
pub extend PlanningCommand with @debug.Debug::{to_repr}

///|
/// A verb of the `workflow` noun, which lists, shows, validates, and inspects
/// effective merged workflows of a project.
#derive(Eq, Debug)
pub(all) enum WorkflowCommand {
  List
  Show
  Validate
  Effective
}

///|
/// A verb of the `intent` noun, which inspects, adopts, materializes, and
/// reconciles product-to-framework intent links.
#derive(Eq, Debug)
pub(all) enum IntentCommand {
  Status
  Adopt
  Materialize
  Reconcile
}

///|
#derive(Eq, Debug)
pub(all) enum WorkCommand {
  Plan
  ProjectInspect
  ProjectLink
  ProjectList
  Inspect
  Track
  List
  Show
  Promote
  Materialize
}

///|
pub extend WorkCommand with Eq::{not_equal, equal}

///|
pub extend WorkCommand with @debug.Debug::{to_repr}

///|
/// A verb of the `ledger` noun, which records and queries workflow ledger
/// discoveries, revisions, deferrals, withdrawals, and intent handoffs.
#derive(Eq, Debug)
pub(all) enum LedgerCommand {
  Discover
  Revise
  Defer
  Withdraw
  Handoff
  Show
  List
  Effort
  Link
  Unlink
  Observe
  Correct
  Links
  Check
  Repair(LedgerRepairCommand)
  Publish(LedgerPublishCommand)
  Report(LedgerReportCommand)
  Archive(LedgerArchiveCommand)
}

///|
/// A verb of `ledger repair`, which previews, confirms, and undoes repairs of
/// damaged private workflow ledger files.
#derive(Eq, Debug)
pub(all) enum LedgerRepairCommand {
  Preview
  Confirm
  Undo
}

///|
/// A verb of `ledger publish`, which previews, confirms, synchronizes, and
/// inspects explicit opt-in publication of selected workflow ledger facts.
#derive(Eq, Debug)
pub(all) enum LedgerPublishCommand {
  Preview
  Confirm
  Sync
  Status
}

///|
/// A verb of `ledger report`, which queries local workflow ledger reports
/// (handoffs, progress, outcomes, history) and rebuilds the disposable index.
#derive(Eq, Debug)
pub(all) enum LedgerReportCommand {
  Handoffs
  Progress
  Outcomes
  History
  RebuildIndex
}

///|
/// A verb of `ledger archive`, which manages retention dispositions, holds,
/// previews, verified summaries, local compaction, inspection, and restoration.
#derive(Eq, Debug)
pub(all) enum LedgerArchiveCommand {
  Complete
  Hold
  Preview
  Confirm
  Compact
  Show
  Restore
}

///|
/// A verb of the `dictionary` noun, which reads, changes and audits the Data
/// Dictionary of a workspace without a server.
#derive(Eq, Debug)
pub(all) enum DictionaryCommand {
  Show
  Add
  Alias
  Deprecate
  Audit
  Format
}

///|
/// A verb of the `agent` noun, which lists providers and runs interactive AI
/// agent sessions.
#derive(Eq, Debug)
pub(all) enum AgentCommand {
  Providers
  Actions
  Start
  Send
  Sessions
  Show
  Cancel
  Apply
}

///|
/// A verb of the `tool` noun, which discovers, inspects, and invokes
/// policy-gated Mission Control tools without MCP.
#derive(Eq, Debug)
pub(all) enum ToolCommand {
  List
  Describe
  Call
}

///|
/// A verb of the `decision` noun, which evaluates and replays deterministic
/// Rego delivery decisions.
#derive(Eq, Debug)
pub(all) enum DecisionCommand {
  Evaluate
  Replay
}

///|
/// A verb of `attest publish` or `flag publish` for explicit digest-bound
/// publication to the consolidated `__mission-control__` state store.
#derive(Eq, Debug)
pub(all) enum StatePublishCommand {
  Preview
  Confirm
  Sync
  Status
}

///|
/// A verb of the `attest` noun, which records, inspects, verifies, revokes,
/// and publishes signed or CI-verified attestations.
#derive(Eq, Debug)
pub(all) enum AttestCommand {
  Record
  List
  Show
  Verify
  Revoke
  Publish(StatePublishCommand)
}

///|
/// A verb of the `release` noun, which inspects channel grades, promotes
/// verified releases without rebuilding, and records post-release checks.
#derive(Eq, Debug)
pub(all) enum CampaignCommand {
  Briefing
}

///|
#derive(Eq, Debug)
pub(all) enum ReleaseCommand {
  Status
  Channels
  Promote
  VerifyPostRelease
}

///|
/// A verb of the `flag` noun, which manages and evaluates out-of-band runtime
/// feature flags on `__mission-control__`.
#derive(Eq, Debug)
pub(all) enum FlagCommand {
  List
  Show
  Set
  Enable
  Disable
  Evaluate
  Publish(StatePublishCommand)
}

///|
/// What the `desktop` command does with the desktop app.
#derive(Eq, Debug)
pub(all) enum DesktopCommand {
  /// `desktop`: opens Mission Control in a window.
  Open
  Install
  /// `desktop update`, with the other name `desktop upgrade`.
  Update
}

///|
/// A noun that groups commands. The help text lists each noun once.
#derive(Eq, Debug)
pub(all) enum Noun {
  Kb
  KbRules
  WorkProject
  KbProfiles
  Config
  Project
  Workspace
  Run
  Trigger
  Approval
  Action
  Product
  Planning
  Workflow
  Intent
  Work
  Ledger
  LedgerRepair
  LedgerPublish
  LedgerReport
  LedgerArchive
  Dictionary
  Agent
  Tool
  Decision
  Attest
  AttestPublish
  Release
  Flag
  FlagPublish
  Campaign
}

///|
/// Raised when a text names no command.
#derive(Eq, Debug)
pub(all) suberror CommandError {
  /// The words are not the path or an alias of a command. The text is the
  /// words that were read, joined with spaces, such as `kb nope`.
  UnknownCommand(String)
  /// The words name a noun but no verb, such as `kb`.
  MissingVerb(Noun)
}

///|
/// Every command, in the order that the help text lists them.
pub let commands : ReadOnlyArray[Command] = [
  Kb(Validate),
  Kb(Rules(List)),
  Kb(Rules(Show)),
  Kb(Rules(Check)),
  Kb(Rules(Test)),
  Kb(Profiles(List)),
  Kb(Profiles(Show)),
  Config(Show),
  Config(Claude),
  Project(Add),
  Project(Remove),
  Project(List),
  Project(Show),
  Workspace(List),
  Workspace(Show),
  Workspace(Sources),
  Workspace(Add),
  Workspace(Forget),
  Workspace(Create),
  Workspace(Rename),
  Workspace(Reset),
  Workspace(Delete),
  Trigger(List),
  Improve,
  Trigger(Show),
  Trigger(History),
  Trigger(Preview),
  Trigger(Save),
  Trigger(Adopt),
  Trigger(Evaluate),
  Trigger(Pause),
  Trigger(Resume),
  Trigger(Grant),
  Trigger(Revoke),
  Approval(List),
  Approval(Approve),
  Approval(Reject),
  Action(List),
  Action(Show),
  Action(Respond),
  Run(List),
  Run(Start),
  Run(Advance),
  Run(RecordStep),
  Run(Show),
  Run(Audit),
  Product(List),
  Product(Create),
  Product(Update),
  Product(Archive),
  Product(Restore),
  Product(Bin),
  Product(Trash),
  Product(Purge),
  Planning(List),
  Planning(Map),
  Planning(Unmap),
  Planning(Counterparts),
  Planning(CreateGitHub),
  Workflow(List),
  Workflow(Show),
  Workflow(Validate),
  Workflow(Effective),
  Intent(Status),
  Intent(Adopt),
  Intent(Materialize),
  Intent(Reconcile),
  Work(Plan),
  Work(Inspect),
  Work(Track),
  Work(List),
  Work(Show),
  Work(Promote),
  Work(Materialize),
  Work(ProjectInspect),
  Work(ProjectLink),
  Work(ProjectList),
  Ledger(Discover),
  Ledger(Revise),
  Ledger(Defer),
  Ledger(Withdraw),
  Ledger(Handoff),
  Ledger(Show),
  Ledger(List),
  Ledger(Effort),
  Ledger(Link),
  Ledger(Unlink),
  Ledger(Observe),
  Ledger(Correct),
  Ledger(Links),
  Ledger(Check),
  Ledger(Repair(Preview)),
  Ledger(Repair(Confirm)),
  Ledger(Repair(Undo)),
  Ledger(Publish(Preview)),
  Ledger(Publish(Confirm)),
  Ledger(Publish(Sync)),
  Ledger(Publish(Status)),
  Ledger(Report(Handoffs)),
  Ledger(Report(Progress)),
  Ledger(Report(Outcomes)),
  Ledger(Report(History)),
  Ledger(Report(RebuildIndex)),
  Ledger(Archive(Complete)),
  Ledger(Archive(Hold)),
  Ledger(Archive(Preview)),
  Ledger(Archive(Confirm)),
  Ledger(Archive(Compact)),
  Ledger(Archive(Show)),
  Ledger(Archive(Restore)),
  Dictionary(Show),
  Dictionary(Add),
  Dictionary(Alias),
  Dictionary(Deprecate),
  Dictionary(Audit),
  Dictionary(Format),
  Agent(Providers),
  Agent(Actions),
  Agent(Start),
  Agent(Send),
  Agent(Sessions),
  Agent(Show),
  Agent(Cancel),
  Agent(Apply),
  Tool(List),
  Tool(Describe),
  Tool(Call),
  Decision(Evaluate),
  Decision(Replay),
  Attest(Record),
  Attest(List),
  Attest(Show),
  Attest(Verify),
  Attest(Revoke),
  Attest(Publish(Preview)),
  Attest(Publish(Confirm)),
  Attest(Publish(Sync)),
  Attest(Publish(Status)),
  Release(Status),
  Release(Channels),
  Release(Promote),
  Release(VerifyPostRelease),
  Flag(List),
  Flag(Show),
  Flag(Set),
  Flag(Enable),
  Flag(Disable),
  Flag(Evaluate),
  Flag(Publish(Preview)),
  Flag(Publish(Confirm)),
  Flag(Publish(Sync)),
  Flag(Publish(Status)),
  Campaign(Briefing),
  Web,
  Token,
  Desktop(Open),
  Desktop(Install),
  Desktop(Update),
  Status,
  Stop,
  Serve,
  Mcp,
  Doctor,
  Setup,
  Dry,
  Help,
  Version,
]

///|
/// The nouns at the top of the command tree, in help order.
pub let nouns : ReadOnlyArray[Noun] = [
  Kb,
  Config,
  Project,
  Workspace,
  Run,
  Trigger,
  Approval,
  Action,
  Product,
  Planning,
  Workflow,
  Intent,
  Work,
  Ledger,
  Dictionary,
  Agent,
  Tool,
  Decision,
  Attest,
  Release,
  Flag,
  Campaign,
]

///|
/// Reads a command path, such as `kb validate` or `version`. Words are
/// separated by spaces. `--help`, `-h`, `--version` and `-V` are accepted.
pub fn Command::Command(path : String) -> Command raise CommandError {
  let words = path
    .split(" ")
    .filter(w => w.length() > 0)
    .map(w => w.to_owned())
    .collect()
  let (command, rest) = Command::parse(words)
  guard rest.length() == 0 else { raise UnknownCommand(words.join(" ")) }
  command
}

///|
/// Reads the command at the start of the arguments, and returns it with the
/// arguments that follow it. No arguments is the help command.
pub fn Command::parse(
  args : ArrayView[String],
) -> (Command, ArrayView[String]) raise CommandError {
  // The verb after a noun; a missing verb or an option ends the path.
  fn verb(i : Int32) -> String? {
    match args.get(i) {
      Some(word) if !word.has_prefix("-") => Some(word)
      _ => None
    }
  }

  fn unknown(n : Int32) -> CommandError {
    UnknownCommand(args[0:n].iter().collect().join(" "))
  }

  match args.get(0) {
    None => (Help, args)
    Some("help" | "--help" | "-h") => (Help, args[1:])
    Some("version" | "--version" | "-V") => (Version, args[1:])
    Some("web") => (Web, args[1:])
    Some("token") => (Token, args[1:])
    // Another word is a folder to open.
    Some("desktop") =>
      match args.get(1) {
        Some("install") => (Desktop(Install), args[2:])
        Some("update" | "upgrade") => (Desktop(Update), args[2:])
        _ => (Desktop(Open), args[1:])
      }
    Some("status") => (Status, args[1:])
    Some("stop") => (Stop, args[1:])
    Some("serve") => (Serve, args[1:])
    Some("mcp") => (Mcp, args[1:])
    Some("dry") => (Dry, args[1:])
    Some("setup") => (Setup, args[1:])
    Some("doctor") => (Doctor, args[1:])
    Some("kb") =>
      match verb(1) {
        None => raise MissingVerb(Kb)
        Some("validate") => (Kb(Validate), args[2:])
        Some("rules") =>
          match verb(2) {
            None => raise MissingVerb(KbRules)
            Some("list") => (Kb(Rules(List)), args[3:])
            Some("show") => (Kb(Rules(Show)), args[3:])
            Some("check") => (Kb(Rules(Check)), args[3:])
            Some("test") => (Kb(Rules(Test)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some("profiles") =>
          match verb(2) {
            None => raise MissingVerb(KbProfiles)
            Some("list") => (Kb(Profiles(List)), args[3:])
            Some("show") => (Kb(Profiles(Show)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some(_) => raise unknown(2)
      }
    Some("config") =>
      match verb(1) {
        None => raise MissingVerb(Config)
        Some("show") => (Config(Show), args[2:])
        Some("claude") => (Config(Claude), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("project") =>
      match verb(1) {
        None => raise MissingVerb(Project)
        Some("add") => (Project(Add), args[2:])
        Some("remove") => (Project(Remove), args[2:])
        Some("list") => (Project(List), args[2:])
        Some("show") => (Project(Show), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("workspace") =>
      match verb(1) {
        None => raise MissingVerb(Workspace)
        Some("list") => (Workspace(List), args[2:])
        Some("show") => (Workspace(Show), args[2:])
        Some("sources") => (Workspace(Sources), args[2:])
        Some("add") => (Workspace(Add), args[2:])
        Some("forget") => (Workspace(Forget), args[2:])
        Some("create") => (Workspace(Create), args[2:])
        Some("rename") => (Workspace(Rename), args[2:])
        Some("reset") => (Workspace(Reset), args[2:])
        Some("delete") => (Workspace(Delete), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("run") =>
      match verb(1) {
        None => raise MissingVerb(Run)
        Some("list") => (Run(List), args[2:])
        Some("start") => (Run(Start), args[2:])
        Some("advance") => (Run(Advance), args[2:])
        Some("record-step") => (Run(RecordStep), args[2:])
        Some("show") => (Run(Show), args[2:])
        Some("audit") => (Run(Audit), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("improve") => (Improve, args[1:])
    Some("trigger") =>
      match verb(1) {
        None => raise MissingVerb(Trigger)
        Some("list") => (Trigger(List), args[2:])
        Some("show") => (Trigger(Show), args[2:])
        Some("history") => (Trigger(History), args[2:])
        Some("save") => (Trigger(Save), args[2:])
        Some("preview") => (Trigger(Preview), args[2:])
        Some("adopt") => (Trigger(Adopt), args[2:])
        Some("evaluate") => (Trigger(Evaluate), args[2:])
        Some("pause") => (Trigger(Pause), args[2:])
        Some("resume") => (Trigger(Resume), args[2:])
        Some("grant") => (Trigger(Grant), args[2:])
        Some("revoke") => (Trigger(Revoke), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("approval") =>
      match verb(1) {
        None => raise MissingVerb(Approval)
        Some("list") => (Approval(List), args[2:])
        Some("approve") => (Approval(Approve), args[2:])
        Some("reject") => (Approval(Reject), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("action") =>
      match verb(1) {
        None => raise MissingVerb(Action)
        Some("list") => (Action(List), args[2:])
        Some("show") => (Action(Show), args[2:])
        Some("respond") => (Action(Respond), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("product") =>
      match verb(1) {
        None => raise MissingVerb(Product)
        Some("list") => (Product(List), args[2:])
        Some("create") => (Product(Create), args[2:])
        Some("update") => (Product(Update), args[2:])
        Some("archive") => (Product(Archive), args[2:])
        Some("restore") => (Product(Restore), args[2:])
        Some("bin") => (Product(Bin), args[2:])
        Some("trash") => (Product(Trash), args[2:])
        Some("purge") => (Product(Purge), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("planning") =>
      match verb(1) {
        None => raise MissingVerb(Planning)
        Some("list") => (Planning(List), args[2:])
        Some("map") => (Planning(Map), args[2:])
        Some("unmap") => (Planning(Unmap), args[2:])
        Some("counterparts") => (Planning(Counterparts), args[2:])
        Some("create-github") => (Planning(CreateGitHub), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("workflow") =>
      match verb(1) {
        None => raise MissingVerb(Workflow)
        Some("list") => (Workflow(List), args[2:])
        Some("show") => (Workflow(Show), args[2:])
        Some("validate") => (Workflow(Validate), args[2:])
        Some("effective") => (Workflow(Effective), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("intent") =>
      match verb(1) {
        None => raise MissingVerb(Intent)
        Some("status") => (Intent(Status), args[2:])
        Some("adopt") => (Intent(Adopt), args[2:])
        Some("materialize") => (Intent(Materialize), args[2:])
        Some("reconcile") => (Intent(Reconcile), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("work") =>
      match verb(1) {
        None => raise MissingVerb(Work)
        Some("project") =>
          match verb(2) {
            None => raise MissingVerb(WorkProject)
            Some("inspect") => (Work(ProjectInspect), args[3:])
            Some("link") => (Work(ProjectLink), args[3:])
            Some("list") => (Work(ProjectList), args[3:])
            Some(_) => raise unknown(3)
          }
        Some("plan") => (Work(Plan), args[2:])
        Some("inspect") => (Work(Inspect), args[2:])
        Some("track") => (Work(Track), args[2:])
        Some("list") => (Work(List), args[2:])
        Some("show") => (Work(Show), args[2:])
        Some("promote") => (Work(Promote), args[2:])
        Some("materialize") => (Work(Materialize), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("ledger") =>
      match verb(1) {
        None => raise MissingVerb(Ledger)
        Some("discover") => (Ledger(Discover), args[2:])
        Some("revise") => (Ledger(Revise), args[2:])
        Some("defer") => (Ledger(Defer), args[2:])
        Some("withdraw") => (Ledger(Withdraw), args[2:])
        Some("handoff") => (Ledger(Handoff), args[2:])
        Some("show") => (Ledger(Show), args[2:])
        Some("list") => (Ledger(List), args[2:])
        Some("effort") => (Ledger(Effort), args[2:])
        Some("link") => (Ledger(Link), args[2:])
        Some("unlink") => (Ledger(Unlink), args[2:])
        Some("observe") => (Ledger(Observe), args[2:])
        Some("correct") => (Ledger(Correct), args[2:])
        Some("links") => (Ledger(Links), args[2:])
        Some("check") => (Ledger(Check), args[2:])
        Some("repair") =>
          match verb(2) {
            None => raise MissingVerb(LedgerRepair)
            Some("preview") => (Ledger(Repair(Preview)), args[3:])
            Some("confirm") => (Ledger(Repair(Confirm)), args[3:])
            Some("undo") => (Ledger(Repair(Undo)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some("publish") =>
          match verb(2) {
            None => raise MissingVerb(LedgerPublish)
            Some("preview") => (Ledger(Publish(Preview)), args[3:])
            Some("confirm") => (Ledger(Publish(Confirm)), args[3:])
            Some("sync") => (Ledger(Publish(Sync)), args[3:])
            Some("status") => (Ledger(Publish(Status)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some("report") =>
          match verb(2) {
            None => raise MissingVerb(LedgerReport)
            Some("handoffs") => (Ledger(Report(Handoffs)), args[3:])
            Some("progress") => (Ledger(Report(Progress)), args[3:])
            Some("outcomes") => (Ledger(Report(Outcomes)), args[3:])
            Some("history") => (Ledger(Report(History)), args[3:])
            Some("rebuild-index") => (Ledger(Report(RebuildIndex)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some("archive") =>
          match verb(2) {
            None => raise MissingVerb(LedgerArchive)
            Some("complete") => (Ledger(Archive(Complete)), args[3:])
            Some("hold") => (Ledger(Archive(Hold)), args[3:])
            Some("preview") => (Ledger(Archive(Preview)), args[3:])
            Some("confirm") => (Ledger(Archive(Confirm)), args[3:])
            Some("compact") => (Ledger(Archive(Compact)), args[3:])
            Some("show") => (Ledger(Archive(Show)), args[3:])
            Some("restore") => (Ledger(Archive(Restore)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some(_) => raise unknown(2)
      }
    Some("dictionary") =>
      match verb(1) {
        None => raise MissingVerb(Dictionary)
        Some("show") => (Dictionary(Show), args[2:])
        Some("add") => (Dictionary(Add), args[2:])
        Some("alias") => (Dictionary(Alias), args[2:])
        Some("deprecate") => (Dictionary(Deprecate), args[2:])
        Some("audit") => (Dictionary(Audit), args[2:])
        Some("format") => (Dictionary(Format), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("agent") =>
      match verb(1) {
        None => raise MissingVerb(Agent)
        Some("providers") => (Agent(Providers), args[2:])
        Some("actions") => (Agent(Actions), args[2:])
        Some("start") => (Agent(Start), args[2:])
        Some("send") => (Agent(Send), args[2:])
        Some("sessions") => (Agent(Sessions), args[2:])
        Some("show") => (Agent(Show), args[2:])
        Some("cancel") => (Agent(Cancel), args[2:])
        Some("apply") => (Agent(Apply), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("tool") =>
      match verb(1) {
        None => raise MissingVerb(Tool)
        Some("list") => (Tool(List), args[2:])
        Some("describe") => (Tool(Describe), args[2:])
        Some("call") => (Tool(Call), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("decision") =>
      match verb(1) {
        None => raise MissingVerb(Decision)
        Some("evaluate") => (Decision(Evaluate), args[2:])
        Some("replay") => (Decision(Replay), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("attest") =>
      match verb(1) {
        None => raise MissingVerb(Attest)
        Some("record") => (Attest(Record), args[2:])
        Some("list") => (Attest(List), args[2:])
        Some("show") => (Attest(Show), args[2:])
        Some("verify") => (Attest(Verify), args[2:])
        Some("revoke") => (Attest(Revoke), args[2:])
        Some("publish") =>
          match verb(2) {
            None => raise MissingVerb(AttestPublish)
            Some("preview") => (Attest(Publish(Preview)), args[3:])
            Some("confirm") => (Attest(Publish(Confirm)), args[3:])
            Some("sync") => (Attest(Publish(Sync)), args[3:])
            Some("status") => (Attest(Publish(Status)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some(_) => raise unknown(2)
      }
    Some("release") =>
      match verb(1) {
        None => raise MissingVerb(Release)
        Some("status") => (Release(Status), args[2:])
        Some("channels") => (Release(Channels), args[2:])
        Some("promote") => (Release(Promote), args[2:])
        Some("verify-post-release") => (Release(VerifyPostRelease), args[2:])
        Some(_) => raise unknown(2)
      }
    Some("flag") =>
      match verb(1) {
        None => raise MissingVerb(Flag)
        Some("list") => (Flag(List), args[2:])
        Some("show") => (Flag(Show), args[2:])
        Some("set") => (Flag(Set), args[2:])
        Some("enable") => (Flag(Enable), args[2:])
        Some("disable") => (Flag(Disable), args[2:])
        Some("evaluate") => (Flag(Evaluate), args[2:])
        Some("publish") =>
          match verb(2) {
            None => raise MissingVerb(FlagPublish)
            Some("preview") => (Flag(Publish(Preview)), args[3:])
            Some("confirm") => (Flag(Publish(Confirm)), args[3:])
            Some("sync") => (Flag(Publish(Sync)), args[3:])
            Some("status") => (Flag(Publish(Status)), args[3:])
            Some(_) => raise unknown(3)
          }
        Some(_) => raise unknown(2)
      }
    Some("campaign") =>
      match verb(1) {
        None => raise MissingVerb(Campaign)
        Some("briefing") => (Campaign(Briefing), args[2:])
        Some(_) => raise unknown(2)
      }
    Some(_) => raise unknown(1)
  }
}

///|
/// A resolved explicit CLI help request: top-level usage, a command group, or
/// one concrete command.
#derive(Eq, Debug)
pub(all) enum HelpTarget {
  TopLevel
  Group(Noun)
  CommandHelp(Command)
}

///|
pub extend HelpTarget with Eq::{equal, not_equal}

///|
pub extend HelpTarget with @debug.Debug::{to_repr}

///|
fn is_help_token(word : String) -> Bool {
  word == "help" || word == "--help" || word == "-h"
}

///|
/// Recognizes explicit CLI help invocations: no arguments, `help`, `--help`,
/// `-h`, `help <group>`, `help <command>`, `<group> help`, `<group> --help`,
/// and `<group> -h`. Returns `None` for normal commands and bare groups without
/// verbs, and raises `UnknownCommand` for unknown help targets such as
/// `help nope`.
pub fn Command::parse_help(
  args : ArrayView[String],
) -> HelpTarget? raise CommandError {
  match args {
    [] | ["help"] | ["--help"] | ["-h"] => Some(TopLevel)
    ["help", .. rest] => {
      let parsed = try {
        let (command, trailing) = Command::parse(rest)
        Ok((command, trailing))
      } catch {
        err => Err(err)
      }
      match parsed {
        Ok((Help, trailing)) if trailing.length() == 0 => Some(TopLevel)
        Ok((command, trailing)) if trailing.length() == 0 =>
          Some(CommandHelp(command))
        Ok(_) => raise UnknownCommand(rest.iter().collect().join(" "))
        Err(MissingVerb(noun)) =>
          if rest.iter().collect() == noun.path() {
            Some(Group(noun))
          } else {
            raise UnknownCommand(rest.iter().collect().join(" "))
          }
        Err(err) => raise err
      }
    }
    _ => {
      guard args.length() >= 2 && is_help_token(args[args.length() - 1]) else {
        return None
      }
      let prefix : Array[String] = []
      for i in 0..<(args.length() - 1) {
        prefix.push(args[i])
      }
      let groups : Array[Noun] = [
        ..nouns,
        KbRules,
        KbProfiles,
        LedgerRepair,
        LedgerPublish,
        LedgerReport,
        LedgerArchive,
        AttestPublish,
        FlagPublish,
        WorkProject,
      ]
      for group in groups {
        if prefix == group.path() {
          return Some(Group(group))
        }
      }
      None
    }
  }
}

///|
/// The words of the command on the command line, such as `["kb", "validate"]`.
pub fn Command::path(self : Command) -> Array[String] {
  match self {
    Help => ["help"]
    Version => ["version"]
    Kb(Validate) => ["kb", "validate"]
    Kb(Rules(verb)) =>
      [
        "kb",
        "rules",
        match verb {
          List => "list"
          Show => "show"
          Check => "check"
          Test => "test"
        },
      ]
    Kb(Profiles(verb)) =>
      [
        "kb",
        "profiles",
        match verb {
          List => "list"
          Show => "show"
        },
      ]
    Config(Show) => ["config", "show"]
    Config(Claude) => ["config", "claude"]
    Project(verb) =>
      [
        "project",
        match verb {
          Add => "add"
          Remove => "remove"
          List => "list"
          Show => "show"
        },
      ]
    Workspace(verb) =>
      [
        "workspace",
        match verb {
          List => "list"
          Show => "show"
          Sources => "sources"
          Add => "add"
          Forget => "forget"
          Create => "create"
          Rename => "rename"
          Reset => "reset"
          Delete => "delete"
        },
      ]
    Improve => ["improve"]
    Trigger(verb) =>
      [
        "trigger",
        match verb {
          List => "list"
          Show => "show"
          History => "history"
          Preview => "preview"
          Save => "save"
          Adopt => "adopt"
          Evaluate => "evaluate"
          Pause => "pause"
          Resume => "resume"
          Grant => "grant"
          Revoke => "revoke"
        },
      ]
    Approval(verb) =>
      [
        "approval",
        match verb {
          List => "list"
          Approve => "approve"
          Reject => "reject"
        },
      ]
    Action(verb) =>
      [
        "action",
        match verb {
          Respond => "respond"
          List => "list"
          Show => "show"
        },
      ]
    Run(verb) =>
      [
        "run",
        match verb {
          List => "list"
          Start => "start"
          Advance => "advance"
          RecordStep => "record-step"
          Show => "show"
          Audit => "audit"
        },
      ]
    Product(verb) =>
      [
        "product",
        match verb {
          List => "list"
          Create => "create"
          Update => "update"
          Archive => "archive"
          Restore => "restore"
          Bin => "bin"
          Trash => "trash"
          Purge => "purge"
        },
      ]
    Planning(verb) =>
      [
        "planning",
        match verb {
          List => "list"
          Map => "map"
          Unmap => "unmap"
          Counterparts => "counterparts"
          CreateGitHub => "create-github"
        },
      ]
    Workflow(verb) =>
      [
        "workflow",
        match verb {
          List => "list"
          Show => "show"
          Validate => "validate"
          Effective => "effective"
        },
      ]
    Intent(verb) =>
      [
        "intent",
        match verb {
          Status => "status"
          Adopt => "adopt"
          Materialize => "materialize"
          Reconcile => "reconcile"
        },
      ]
    Ledger(Repair(verb)) =>
      [
        "ledger",
        "repair",
        match verb {
          Preview => "preview"
          Confirm => "confirm"
          Undo => "undo"
        },
      ]
    Ledger(Publish(verb)) =>
      [
        "ledger",
        "publish",
        match verb {
          Preview => "preview"
          Confirm => "confirm"
          Sync => "sync"
          Status => "status"
        },
      ]
    Ledger(Report(verb)) =>
      [
        "ledger",
        "report",
        match verb {
          Handoffs => "handoffs"
          Progress => "progress"
          Outcomes => "outcomes"
          History => "history"
          RebuildIndex => "rebuild-index"
        },
      ]
    Ledger(Archive(verb)) =>
      [
        "ledger",
        "archive",
        match verb {
          Complete => "complete"
          Hold => "hold"
          Preview => "preview"
          Confirm => "confirm"
          Compact => "compact"
          Show => "show"
          Restore => "restore"
        },
      ]
    Work(ProjectInspect) => ["work", "project", "inspect"]
    Work(ProjectLink) => ["work", "project", "link"]
    Work(ProjectList) => ["work", "project", "list"]
    Work(Plan) => ["work", "plan"]
    Work(Inspect) => ["work", "inspect"]
    Work(Track) => ["work", "track"]
    Work(List) => ["work", "list"]
    Work(Show) => ["work", "show"]
    Work(Promote) => ["work", "promote"]
    Work(Materialize) => ["work", "materialize"]
    Ledger(verb) =>
      [
        "ledger",
        match verb {
          Discover => "discover"
          Revise => "revise"
          Defer => "defer"
          Withdraw => "withdraw"
          Handoff => "handoff"
          Show => "show"
          List => "list"
          Effort => "effort"
          Link => "link"
          Unlink => "unlink"
          Observe => "observe"
          Correct => "correct"
          Links => "links"
          Check => "check"
          Repair(_) => "repair"
          Publish(_) => "publish"
          Report(_) => "report"
          Archive(_) => "archive"
        },
      ]
    Dictionary(verb) =>
      [
        "dictionary",
        match verb {
          Show => "show"
          Add => "add"
          Alias => "alias"
          Deprecate => "deprecate"
          Audit => "audit"
          Format => "format"
        },
      ]
    Agent(verb) =>
      [
        "agent",
        match verb {
          Providers => "providers"
          Actions => "actions"
          Start => "start"
          Send => "send"
          Sessions => "sessions"
          Show => "show"
          Cancel => "cancel"
          Apply => "apply"
        },
      ]
    Tool(verb) =>
      [
        "tool",
        match verb {
          List => "list"
          Describe => "describe"
          Call => "call"
        },
      ]
    Decision(verb) =>
      [
        "decision",
        match verb {
          Evaluate => "evaluate"
          Replay => "replay"
        },
      ]
    Attest(Publish(verb)) =>
      [
        "attest",
        "publish",
        match verb {
          Preview => "preview"
          Confirm => "confirm"
          Sync => "sync"
          Status => "status"
        },
      ]
    Attest(verb) =>
      [
        "attest",
        match verb {
          Record => "record"
          List => "list"
          Show => "show"
          Verify => "verify"
          Revoke => "revoke"
          Publish(_) => "publish"
        },
      ]
    Release(verb) =>
      [
        "release",
        match verb {
          Status => "status"
          Channels => "channels"
          Promote => "promote"
          VerifyPostRelease => "verify-post-release"
        },
      ]
    Flag(Publish(verb)) =>
      [
        "flag",
        "publish",
        match verb {
          Preview => "preview"
          Confirm => "confirm"
          Sync => "sync"
          Status => "status"
        },
      ]
    Flag(verb) =>
      [
        "flag",
        match verb {
          List => "list"
          Show => "show"
          Set => "set"
          Enable => "enable"
          Disable => "disable"
          Evaluate => "evaluate"
          Publish(_) => "publish"
        },
      ]
    Campaign(Briefing) => ["campaign", "briefing"]
    Web => ["web"]
    Token => ["token"]
    Desktop(Open) => ["desktop"]
    Desktop(Install) => ["desktop", "install"]
    Desktop(Update) => ["desktop", "update"]
    Status => ["status"]
    Stop => ["stop"]
    Serve => ["serve"]
    Mcp => ["mcp"]
    Dry => ["dry"]
    Setup => ["setup"]
    Doctor => ["doctor"]
  }
}

///|
/// The command path as one text, such as `kb validate`.
pub fn Command::path_text(self : Command) -> String {
  self.path().join(" ")
}

///|
/// The noun that the command belongs to. A single word, such as `web`, has none, and
/// `desktop` with its verbs is no noun, because it is also a command.
pub fn Command::noun(self : Command) -> Noun? {
  match self {
    Help
    | Version
    | Web
    | Token
    | Desktop(_)
    | Status
    | Stop
    | Serve
    | Mcp
    | Dry
    | Setup
    | Improve
    | Doctor => None
    Kb(Validate) => Some(Kb)
    Kb(Rules(_)) => Some(KbRules)
    Kb(Profiles(_)) => Some(KbProfiles)
    Config(_) => Some(Config)
    Project(_) => Some(Project)
    Workspace(_) => Some(Workspace)
    Trigger(_) => Some(Trigger)
    Approval(_) => Some(Approval)
    Action(_) => Some(Action)
    Run(_) => Some(Run)
    Product(_) => Some(Product)
    Planning(_) => Some(Planning)
    Workflow(_) => Some(Workflow)
    Intent(_) => Some(Intent)
    Ledger(Repair(_)) => Some(LedgerRepair)
    Ledger(Publish(_)) => Some(LedgerPublish)
    Ledger(Report(_)) => Some(LedgerReport)
    Ledger(Archive(_)) => Some(LedgerArchive)
    Work(ProjectInspect | ProjectLink | ProjectList) => Some(WorkProject)
    Work(_) => Some(Work)
    Ledger(_) => Some(Ledger)
    Dictionary(_) => Some(Dictionary)
    Agent(_) => Some(Agent)
    Tool(_) => Some(Tool)
    Decision(_) => Some(Decision)
    Attest(Publish(_)) => Some(AttestPublish)
    Attest(_) => Some(Attest)
    Release(_) => Some(Release)
    Flag(Publish(_)) => Some(FlagPublish)
    Flag(_) => Some(Flag)
    Campaign(_) => Some(Campaign)
  }
}

///|
/// The ID of the Proton command that the desktop shell exposes: the path
/// joined with `.` after `mission-control.`.
pub fn Command::proton_id(self : Command) -> String {
  "mission-control." + self.path().join(".")
}

///|
/// One line that describes the command in the help text.
pub fn Command::description(self : Command) -> String {
  match self {
    Help => "Print this help"
    Version => "Print the version"
    Kb(Validate) => "Check bundles, sets of documents or one document"
    Kb(Rules(List)) => "List the active rules"
    Kb(Rules(Show)) => "Show one rule and where it comes from"
    Kb(Rules(Check)) => "Check that rule packs parse"
    Kb(Rules(Test)) => "Run the test cases of rule packs"
    Kb(Profiles(List)) => "List the built-in profiles"
    Kb(Profiles(Show)) => "Show the keys and rules of one profile"
    Config(Claude) =>
      "Check or change Claude Code Preferences for this instance"
    Config(Show) =>
      "Show the merged configuration and where each value comes from"
    Project(Add) => "Add a folder to the project list"
    Project(Remove) => "Remove a project from the list and keep its files"
    Project(List) => "List the projects"
    Project(Show) => "Show the details of one project"
    Workspace(List) => "List the peer workspaces of a project"
    Workspace(Show) => "Show the details of one workspace"
    Workspace(Sources) =>
      "List the composed sources and mounts of one workspace"
    Workspace(Add) => "Register an existing Git checkout"
    Workspace(Forget) => "Forget a registration and keep the checkout"
    Workspace(Create) => "Create a new Git worktree workspace for a project"
    Workspace(Rename) => "Rename the active branch of a Git workspace"
    Workspace(Reset) => "Reset a Git workspace to a target commit or HEAD"
    Workspace(Delete) => "Remove a non-default Git worktree workspace"
    Trigger(List) => "List pinned triggers"
    Improve => "Review evidence and decide workflow improvements"
    Trigger(Show) => "Show the selected trigger"
    Trigger(History) => "Show the execution history of a trigger"
    Trigger(Preview) => "Review a draft or adoption on a selected run"
    Trigger(Save) => "Save a reviewed rule for future runs"
    Trigger(Adopt) => "Adopt a reviewed trigger on one run"
    Trigger(Evaluate) => "Evaluate the current observation or preview a sample"
    Trigger(Pause) => "Pause a trigger"
    Trigger(Resume) => "Resume a trigger"
    Trigger(Grant) => "Pre-authorize a trigger until expiry"
    Trigger(Revoke) => "Revoke a trigger grant"
    Approval(List) => "List pending trigger approvals"
    Approval(Approve) => "Approve one reviewed request"
    Approval(Reject) => "Reject one reviewed request"
    Action(List) => "List pending trigger actions"
    Action(Show) => "Show one pending action"
    Action(Respond) => "Answer a pending trigger item"
    Run(List) => "List the runs of a project and the health of each run"
    Run(Start) => "Start a live workflow run for a project"
    Run(Advance) =>
      "Advance a live workflow run stage, narrow its policy, resolve a block, complete, or cancel it"
    Run(RecordStep) =>
      "Record a live workflow run step with authoritative server-side model policy evaluation"
    Run(Show) =>
      "Show the projected state, hierarchy, policy, and blocked items of a live workflow run"
    Run(Audit) =>
      "List the ordered event-sourced audit trail of a live workflow run"
    Product(List) =>
      "List declared products, suites, and standalone components of a project"
    Product(Create) =>
      "Create a new product, product suite, or component in a knowledge bundle"
    Product(Update) =>
      "Losslessly update an existing product, product suite, or component"
    Product(Archive) =>
      "Archive a product, product suite, or component in place"
    Product(Restore) =>
      "Restore a product, product suite, or component from archive or recycle bin"
    Product(Bin) =>
      "Move a product, product suite, or component into the local recycle bin"
    Product(Trash) => "List entries in the local product recycle bin"
    Product(Purge) =>
      "Permanently delete one or all entries from the local product recycle bin"
    Planning(List) =>
      "List the roadmaps, milestones and workstreams of a project with their work"
    Planning(Map) =>
      "Map a milestone to one or more counterparts on outside platforms"
    Planning(Unmap) =>
      "Remove one or more counterpart mappings from a milestone"
    Planning(CreateGitHub) =>
      "Review and create a GitHub milestone from a plan milestone"
    Planning(Counterparts) =>
      "List open counterparts that outside platforms offer for a project"
    Workflow(List) => "List available workflow packs of a project"
    Workflow(Show) =>
      "Show the metadata, stages, steps, roles, and transitions of one workflow pack"
    Workflow(Validate) =>
      "Validate workflow packs, nested references, cycles, limits, and embedded tests"
    Workflow(Effective) => "Inspect the effective merged workflow of a project"
    Intent(Status) =>
      "Show synchronization status and drift for linked intent items"
    Intent(Adopt) =>
      "Adopt an unlinked framework artifact into a product knowledge bundle"
    Intent(Materialize) =>
      "Materialize a Ready product intent document into a framework repository"
    Intent(Reconcile) =>
      "Plan or apply digest-bound human-approved reconciliation for a drifted intent link"
    Work(ProjectInspect) =>
      "Preview visible GitHub Projects for a tracked issue"
    Work(ProjectLink) => "Save or refresh one confirmed GitHub Project link"
    Work(ProjectList) => "List saved GitHub Project observations offline"
    Work(Plan) =>
      "Plan a GitHub issue interactively, review a proposal or follow it in Today"
    Work(Inspect) =>
      "Preview a GitHub issue, Discussion or failed Actions attempt"
    Work(Track) => "Track a confirmed GitHub source in this workspace"
    Work(List) => "List locally tracked items"
    Work(Show) => "Show a tracked item and its delivery evidence"
    Work(Promote) => "Preview or apply a product Draft"
    Work(Materialize) => "Publish the selected Ready revision to OpenSpec"
    Ledger(Discover) =>
      "Record a product discovery in the workflow ledger without requiring a branch or run"
    Ledger(Revise) =>
      "Record a new intent revision linked to its preceding revision in the workflow ledger"
    Ledger(Defer) => "Defer a workflow ledger discovery with a rationale"
    Ledger(Withdraw) => "Withdraw a workflow ledger discovery with a rationale"
    Ledger(Handoff) =>
      "Offer a Ready intent revision for delivery after verifying exact source and gate evidence"
    Ledger(Show) =>
      "Show one workflow ledger discovery, its revisions, decisions, handoffs, and source freshness"
    Ledger(List) =>
      "List workflow ledger discoveries for a project with source freshness"
    Ledger(Effort) =>
      "Register a workflow ledger planning effort group (epic, sprint, spree, campaign, workstream, or a declared kind)"
    Ledger(Link) =>
      "Add a typed relationship link between two project-qualified ledger entities"
    Ledger(Unlink) =>
      "Remove an active workflow ledger relationship link while preserving its history"
    Ledger(Observe) =>
      "Record a delivery, run outcome, release, goal assessment, or post-release feedback observation"
    Ledger(Correct) =>
      "Record a correction or dispute against an earlier workflow ledger fact"
    Ledger(Links) =>
      "Show workflow ledger efforts, relationship history, distinct counts, release outcomes, and discrepancies"
    Ledger(Check) =>
      "Check all private workflow ledger records of a project and show each damaged or possibly newer one"
    Ledger(Repair(Preview)) =>
      "Preview a repair plan, projected result, and confirmation digest for damaged private ledger files without changing any file"
    Ledger(Repair(Confirm)) =>
      "Confirm a digest-bound private ledger repair and save immutable copies before changing any file"
    Ledger(Repair(Undo)) =>
      "Undo a confirmed private ledger repair when the affected files have not changed since"
    Ledger(Publish(Preview)) =>
      "Preview shareable workflow ledger facts, exclusions, and confirmation digest without publishing"
    Ledger(Publish(Confirm)) =>
      "Confirm a digest-bound workflow ledger publication preview and queue or sync to the journal branch"
    Ledger(Publish(Sync)) =>
      "Synchronize queued workflow ledger batches with the configured Git journal branch"
    Ledger(Publish(Status)) =>
      "Show workflow ledger publication status, pending queue, receipts, and conflicts without publishing"
    Ledger(Report(Handoffs)) =>
      "Show workflow ledger Ready backlog, handed-off revisions, delivery links, and unresolved decisions"
    Ledger(Report(Progress)) =>
      "Show workflow ledger effort progress with deduplicated cross-group pull request, run, and artifact counts"
    Ledger(Report(Outcomes)) =>
      "Show workflow ledger release and effort outcomes, missing evidence, and post-release feedback"
    Ledger(Report(History)) =>
      "Show workflow ledger historical provenance across discoveries, efforts, and ordered facts"
    Ledger(Report(RebuildIndex)) =>
      "Rebuild and verify the disposable local SQLite workflow ledger report index"
    Ledger(Archive(Complete)) =>
      "Record an explicit completion disposition for a workflow ledger discovery or effort"
    Ledger(Archive(Hold)) =>
      "Place or release a named retention hold on a workflow ledger discovery or effort"
    Ledger(Archive(Preview)) =>
      "Preview workflow ledger retention eligibility, blockers, and proposed verified summaries"
    Ledger(Archive(Confirm)) =>
      "Seal an immutable verified archive summary for an eligible discovery or effort"
    Ledger(Archive(Compact)) =>
      "Verify retained sources and trial report rebuilds before compacting recoverable local detail"
    Ledger(Archive(Show)) =>
      "Show sealed workflow ledger archive summaries, late corrections, and local detail availability"
    Ledger(Archive(Restore)) =>
      "Verify a retained source digest and restore locally compacted workflow ledger detail"
    Dictionary(Show) => "Show the terms of the Data Dictionary, or one term"
    Dictionary(Add) => "Add a concept to a file of the local dictionary"
    Dictionary(Alias) => "Add a non-preferred label to a term"
    Dictionary(Deprecate) => "Mark a term as deprecated, with its replacement"
    Dictionary(Audit) =>
      "Find deprecated and non-preferred labels in Markdown files"
    Dictionary(Format) =>
      "Write the files of the local dictionary in the canonical form"
    Agent(Providers) => "List discovered AI agent providers and capabilities"
    Agent(Actions) => "List available AI agent authoring actions"
    Agent(Start) => "Start a new AI agent session and stream the first turn"
    Agent(Send) => "Send a follow-up turn to an existing AI agent session"
    Agent(Sessions) => "List AI agent sessions"
    Agent(Show) => "Show the transcript and status of one AI agent session"
    Agent(Cancel) => "Cancel the active turn of an AI agent session"
    Agent(Apply) => "Apply a verified read-only AI agent proposal atomically"
    Tool(List) => "List exposed Mission Control tools"
    Tool(Describe) =>
      "Show the JSON Schema or TypeScript declaration of one tool"
    Tool(Call) => "Invoke one exposed Mission Control tool"
    Decision(Evaluate) =>
      "Evaluate the Rego delivery decision policy for a workspace or canonical input"
    Decision(Replay) =>
      "Replay a recorded Rego delivery decision and verify against drift"
    Attest(Record) =>
      "Record a typed, commit- or artifact-digest-bound attestation locally"
    Attest(List) => "List local and published attestations"
    Attest(Show) =>
      "Show one attestation with its digest and verification status"
    Attest(Verify) =>
      "Verify an attestation signature, signer authority, expiry, and revocation"
    Attest(Revoke) =>
      "Append an immutable revocation for an existing attestation"
    Attest(Publish(Preview)) =>
      "Preview shareable attestations and compute the confirmation digest"
    Attest(Publish(Confirm)) =>
      "Confirm attestation publication bound to a preview digest"
    Attest(Publish(Sync)) =>
      "Synchronize pending attestation batches with the state journal"
    Attest(Publish(Status)) =>
      "Inspect attestation publication receipts and capacity status"
    Release(Status) =>
      "Show release channel, verification, and promotion status"
    Release(Channels) =>
      "List release channels and their Non-Production or Production grades"
    Release(Promote) =>
      "Promote a verified Non-Production release to Stable without rebuilding"
    Release(VerifyPostRelease) =>
      "Inspect or record asynchronous post-release verification results"
    Flag(List) => "List out-of-band feature flags and their active rules"
    Flag(Show) => "Show one feature flag rule and verification requirements"
    Flag(Set) => "Create or update a scoped feature flag rule locally"
    Flag(Enable) => "Enable a feature flag for a channel or verified release"
    Flag(Disable) =>
      "Disable a feature flag immediately with a kill-switch reason"
    Flag(Evaluate) =>
      "Evaluate a feature flag for a channel, platform, and version"
    Flag(Publish(Preview)) =>
      "Preview feature flag updates and compute the confirmation digest"
    Flag(Publish(Confirm)) =>
      "Confirm feature flag publication bound to a preview digest"
    Flag(Publish(Sync)) =>
      "Synchronize pending feature flag batches with the state journal"
    Flag(Publish(Status)) =>
      "Inspect feature flag publication receipts and capacity status"
    Campaign(Briefing) =>
      "Export a redaction-safe Delivery Campaign briefing (IDs and counts only)"
    Web => "Open Mission Control in the browser"
    Token => "Issue an access code to reconnect a browser view"
    Desktop(Open) => "Open Mission Control in a window"
    Desktop(Install) => "Install the desktop app"
    Desktop(Update) => "Update the desktop app"
    Status => "Show the instances of Mission Control that run"
    Stop => "Stop Mission Control"
    Serve => "Run the server of Mission Control in this terminal"
    Mcp => "Run the opt-in stdio MCP adapter for Mission Control tools"
    Dry =>
      "Report duplication and possible reuse from a source snapshot on stdin"
    Setup => "Resume guided setup for this instance or a repository"
    Doctor => "Diagnose environment, configuration, mounts, and workspace setup"
  }
}

///|
/// The words of the noun on the command line, such as `["kb", "rules"]`.
pub fn Noun::path(self : Noun) -> Array[String] {
  match self {
    Kb => ["kb"]
    KbRules => ["kb", "rules"]
    KbProfiles => ["kb", "profiles"]
    Config => ["config"]
    Project => ["project"]
    Workspace => ["workspace"]
    Trigger => ["trigger"]
    Approval => ["approval"]
    Action => ["action"]
    Run => ["run"]
    Product => ["product"]
    Planning => ["planning"]
    Workflow => ["workflow"]
    Intent => ["intent"]
    WorkProject => ["work", "project"]
    Work => ["work"]
    Ledger => ["ledger"]
    LedgerRepair => ["ledger", "repair"]
    LedgerPublish => ["ledger", "publish"]
    LedgerReport => ["ledger", "report"]
    LedgerArchive => ["ledger", "archive"]
    Dictionary => ["dictionary"]
    Agent => ["agent"]
    Tool => ["tool"]
    Decision => ["decision"]
    Attest => ["attest"]
    AttestPublish => ["attest", "publish"]
    Release => ["release"]
    Flag => ["flag"]
    FlagPublish => ["flag", "publish"]
    Campaign => ["campaign"]
  }
}

///|
/// The noun path as one text, such as `kb rules`.
pub fn Noun::path_text(self : Noun) -> String {
  self.path().join(" ")
}

///|
/// One line that describes the noun in the help text.
pub fn Noun::description(self : Noun) -> String {
  match self {
    Kb => "Check and inspect knowledge bundles"
    KbRules => "List, show, check and test rules"
    KbProfiles => "List and show profiles"
    Config => "Show the configuration"
    Project => "Add, remove, list and show projects"
    Workspace => "List and show peer workspaces"
    Trigger => "Inspect and control workflow triggers"
    Approval => "Review pending trigger requests"
    Action => "Inspect pending trigger actions"
    Run => "List and manage runs and live workflow runs of a project"
    Product =>
      "List, author, archive, and manage products, suites, and components"
    Planning => "Show the milestones, workstreams and roadmaps of a project"
    Workflow => "List, show, validate, and inspect workflows"
    Intent =>
      "Inspect, adopt, materialize, and reconcile product-to-framework intent"
    WorkProject => "Link GitHub Projects to a tracked issue"
    Work => "Track GitHub issues, Discussions and failed Actions attempts"
    Ledger =>
      "Record and query workflow ledger discoveries, revisions, and intent handoffs"
    LedgerRepair =>
      "Preview, confirm, and undo repairs of damaged private workflow ledger files"
    LedgerPublish =>
      "Preview, confirm, synchronize, and inspect opt-in workflow ledger publication"
    LedgerReport =>
      "Query local workflow ledger handoff, progress, outcome, and history reports"
    LedgerArchive =>
      "Preview retention, seal verified archive summaries, compact recoverable local detail, and restore archived work"
    Dictionary => "Show, change and audit the terms of the Data Dictionary"
    Agent => "List providers and run AI agent sessions"
    Tool => "Discover, describe, and invoke Mission Control tools"
    Decision => "Evaluate and replay deterministic Rego delivery decisions"
    Attest =>
      "Record, verify, revoke, and publish commit- and digest-bound attestations"
    AttestPublish =>
      "Preview, confirm, synchronize, and inspect attestation publication"
    Release =>
      "Inspect channel grades, post-release verification, and release promotion"
    Flag => "Manage and evaluate out-of-band runtime feature flags"
    FlagPublish =>
      "Preview, confirm, synchronize, and inspect feature flag publication"
    Campaign => "Export redaction-safe Delivery Campaign briefings"
  }
}

///|
/// The commands whose path starts with the path of the noun, in help order.
pub fn Noun::commands(self : Noun) -> Array[Command] {
  let prefix = self.path()
  commands.iter().filter(c => extends_path(c.path(), prefix)).collect()
}

///|
/// True when `path` is longer than `prefix` and starts with its words.
fn extends_path(path : Array[String], prefix : Array[String]) -> Bool {
  guard path.length() > prefix.length() else { return false }
  for i, word in prefix {
    guard path[i] == word else { return false }
  }
  true
}

///|
/// Raised when a text is not a version.
#derive(Eq, Debug)
pub(all) suberror VersionError {
  /// The text is not three non-negative integers joined with `.`, without
  /// leading zeros.
  InvalidVersion(String)
}

///|
/// A version such as `0.0.2`: three non-negative integer parts.
#derive(Eq, Compare, Hash, Debug)
struct Version {
  major : Int32
  minor : Int32
  patch : Int32
}

///|
/// Parses `X.Y.Z`. Each part is a non-negative integer with at most nine
/// digits and no leading zero.
pub fn Version::Version(text : String) -> Version raise VersionError {
  let parts = text.split(".").map(p => p.to_owned()).collect()
  guard parts.length() == 3 else { raise InvalidVersion(text) }
  let numbers = []
  for part in parts {
    let ok = part.length() > 0 &&
      part.length() <= 9 &&
      part.iter().all(c => c >= '0' && c <= '9') &&
      !(part.length() > 1 && part.has_prefix("0"))
    guard ok else { raise InvalidVersion(text) }
    let mut n = 0
    for c in part {
      n = n * 10 + (c.to_int() - '0'.to_int())
    }
    numbers.push(n)
  }
  { major: numbers[0], minor: numbers[1], patch: numbers[2], }
}

///|
pub fn Version::major(self : Version) -> Int32 {
  self.major
}

///|
pub fn Version::minor(self : Version) -> Int32 {
  self.minor
}

///|
pub fn Version::patch(self : Version) -> Int32 {
  self.patch
}

///|
pub fn Version::to_string(self : Version) -> String {
  "\{self.major}.\{self.minor}.\{self.patch}"
}

///|
pub impl Show for Version with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// The JSON form of a version is its text, such as `"0.0.2"`.
pub impl ToJson for Version with fn to_json(self) {
  Json::string(self.to_string())
}

///|
pub impl @json.FromJson for Version with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  Version::Version(text) catch {
    InvalidVersion(text) =>
      raise path.error("\"\{text}\" is not a version such as 1.2.3")
  }
}

///|
/// The version text of this module. `scripts/versions.mbtx` sets it to the
/// workspace version.
let current_version : String = "0.20.0"

///|
/// The version of this module. It matches the workspace version.
pub fn Version::current() -> Version {
  // A test checks that the text above parses.
  Version::Version(current_version) catch {
    _ => abort("the contract version is not a version: \{current_version}")
  }
}

///|
/// The version of this module. It matches the workspace version.
pub fn version() -> Version {
  Version::current()
}

///|
/// Stability classification of a release channel (`CHAN-1`).
#derive(Eq, Debug)
pub(all) enum ChannelGrade {
  NonProduction
  Production
}

///|
/// The JSON form of a channel grade is its exact MoonBit constructor name.
pub impl ToJson for ChannelGrade with fn to_json(self) {
  let name = match self {
    NonProduction => "NonProduction"
    Production => "Production"
  }
  Json::string(name)
}

///|
pub impl @json.FromJson for ChannelGrade with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  match text {
    "NonProduction" => NonProduction
    "Production" => Production
    _ =>
      raise path.error("\"\{text}\" is not one of: NonProduction, Production")
  }
}

///|
/// How a build is published.
#derive(Eq, Debug)
pub(all) enum Channel {
  Dev
  Nightly
  Insiders
  Preview
  Stable
}

///|
/// The name of the channel: `dev`, `nightly`, `insiders`, `preview` or `stable`.
pub fn Channel::name(self : Channel) -> String {
  match self {
    Dev => "dev"
    Nightly => "nightly"
    Insiders => "insiders"
    Preview => "preview"
    Stable => "stable"
  }
}

///|
/// The stability grade of this channel: `NonProduction` for `Dev`, `Nightly`,
/// `Insiders`, and `Preview`; `Production` for `Stable` (`CHAN-1`).
pub fn Channel::grade(self : Channel) -> ChannelGrade {
  match self {
    Dev | Nightly | Insiders | Preview => NonProduction
    Stable => Production
  }
}

///|
/// The channel of this build. A build from the repository is `Stable`.
pub fn Channel::current() -> Channel {
  build_stamp.map(build => build.runtime_channel()).unwrap_or(Stable)
}

///|
/// The JSON form of a channel is its exact MoonBit constructor name.
pub impl ToJson for Channel with fn to_json(self) {
  let name = match self {
    Dev => "Dev"
    Nightly => "Nightly"
    Insiders => "Insiders"
    Preview => "Preview"
    Stable => "Stable"
  }
  Json::string(name)
}

///|
pub impl @json.FromJson for Channel with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  match text {
    "Dev" => Dev
    "Nightly" => Nightly
    "Insiders" => Insiders
    "Preview" => Preview
    "Stable" => Stable
    _ =>
      raise path.error(
        "\"\{text}\" is not one of: Dev, Nightly, Insiders, Preview, Stable",
      )
  }
}

///|
pub extend Command with Eq::{not_equal, equal}

///|
pub extend Command with @debug.Debug::{to_repr}

///|
pub extend KbCommand with Eq::{not_equal, equal}

///|
pub extend KbCommand with @debug.Debug::{to_repr}

///|
pub extend RulesCommand with Eq::{not_equal, equal}

///|
pub extend RulesCommand with @debug.Debug::{to_repr}

///|
pub extend ProfilesCommand with Eq::{not_equal, equal}

///|
pub extend ProfilesCommand with @debug.Debug::{to_repr}

///|
pub extend ConfigCommand with Eq::{not_equal, equal}

///|
pub extend ConfigCommand with @debug.Debug::{to_repr}

///|
pub extend ProjectCommand with Eq::{not_equal, equal}

///|
pub extend ProjectCommand with @debug.Debug::{to_repr}

///|
pub extend WorkspaceCommand with Eq::{not_equal, equal}

///|
pub extend WorkspaceCommand with @debug.Debug::{to_repr}

///|
pub extend RunCommand with Eq::{not_equal, equal}

///|
pub extend RunCommand with @debug.Debug::{to_repr}

///|
pub extend ProductCommand with Eq::{not_equal, equal}

///|
pub extend ProductCommand with @debug.Debug::{to_repr}

///|
pub extend DictionaryCommand with Eq::{not_equal, equal}

///|
pub extend DictionaryCommand with @debug.Debug::{to_repr}

///|
pub extend AgentCommand with Eq::{not_equal, equal}

///|
pub extend AgentCommand with @debug.Debug::{to_repr}

///|
pub extend ToolCommand with Eq::{not_equal, equal}

///|
pub extend ToolCommand with @debug.Debug::{to_repr}

///|
pub extend DecisionCommand with Eq::{not_equal, equal}

///|
pub extend DecisionCommand with @debug.Debug::{to_repr}

///|
pub extend DesktopCommand with Eq::{not_equal, equal}

///|
pub extend DesktopCommand with @debug.Debug::{to_repr}

///|
pub extend Noun with Eq::{not_equal, equal}

///|
pub extend Noun with @debug.Debug::{to_repr}

///|
pub extend CommandError with Eq::{not_equal, equal}

///|
pub extend CommandError with @debug.Debug::{to_repr}

///|
pub extend VersionError with Eq::{not_equal, equal}

///|
pub extend VersionError with @debug.Debug::{to_repr}

///|
pub extend Version with Eq::{not_equal, equal}

///|
pub extend Version with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Version with Hash::{hash, hash_combine}

///|
pub extend Version with @debug.Debug::{to_repr}

///|
pub extend Version with Show::{output}

///|
pub extend Version with ToJson::{to_json}

///|
pub extend Version with @json.FromJson::{from_json}

///|
pub extend Channel with Eq::{not_equal, equal}

///|
pub extend Channel with @debug.Debug::{to_repr}

///|
pub extend Channel with ToJson::{to_json}

///|
pub extend Channel with @json.FromJson::{from_json}

///|
pub extend ChannelGrade with Eq::{not_equal, equal}

///|
pub extend ChannelGrade with @debug.Debug::{to_repr}

///|
pub extend ChannelGrade with ToJson::{to_json}

///|
pub extend ChannelGrade with @json.FromJson::{from_json}

///|
pub extend StatePublishCommand with Eq::{not_equal, equal}

///|
pub extend StatePublishCommand with @debug.Debug::{to_repr}

///|
pub extend AttestCommand with Eq::{not_equal, equal}

///|
pub extend AttestCommand with @debug.Debug::{to_repr}

///|
pub extend ReleaseCommand with Eq::{not_equal, equal}

///|
pub extend ReleaseCommand with @debug.Debug::{to_repr}

///|
pub extend CampaignCommand with Eq::{not_equal, equal}

///|
pub extend CampaignCommand with @debug.Debug::{to_repr}

///|
pub extend FlagCommand with Eq::{not_equal, equal}

///|
pub extend FlagCommand with @debug.Debug::{to_repr}

///|
pub extend WorkflowCommand with Eq::{not_equal, equal}

///|
pub extend WorkflowCommand with @debug.Debug::{to_repr}

///|
pub extend IntentCommand with Eq::{not_equal, equal}

///|
pub extend IntentCommand with @debug.Debug::{to_repr}

///|
pub extend LedgerCommand with Eq::{not_equal, equal}

///|
pub extend LedgerCommand with @debug.Debug::{to_repr}

///|
pub extend LedgerRepairCommand with Eq::{not_equal, equal}

///|
pub extend LedgerRepairCommand with @debug.Debug::{to_repr}

///|
pub extend LedgerPublishCommand with Eq::{not_equal, equal}

///|
pub extend LedgerPublishCommand with @debug.Debug::{to_repr}

///|
pub extend LedgerReportCommand with Eq::{not_equal, equal}

///|
pub extend LedgerReportCommand with @debug.Debug::{to_repr}

///|
pub extend LedgerArchiveCommand with Eq::{not_equal, equal}

///|
pub extend LedgerArchiveCommand with @debug.Debug::{to_repr}
