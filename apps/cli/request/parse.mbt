///|
/// The arguments after the command, read one at a time. `--name=value` and
/// `--name value` are both accepted.
priv struct Reader {
  args : ArrayView[String]
  mut i : Int32
}

///|
/// The next argument, split into an option name and an inline value.
fn Reader::next(self : Reader) -> (String, String?)? {
  guard self.args.get(self.i) is Some(arg) else { return None }
  self.i += 1
  if arg.has_prefix("--") {
    match arg.find("=") {
      Some(at) => Some((arg[:at].to_owned(), Some(arg[at + 1:].to_owned())))
      None => Some((arg, None))
    }
  } else {
    Some((arg, None))
  }
}

///|
/// The value of an option: inline, or the next argument.
fn Reader::value(
  self : Reader,
  option : String,
  inline : String?,
) -> String raise UsageError {
  match inline {
    Some(v) => v
    None =>
      match self.args.get(self.i) {
        Some(v) if !v.has_prefix("--") => {
          self.i += 1
          v
        }
        _ => raise MissingValue(option)
      }
  }
}

///|
fn parse_format(value : String) -> OutputFormat raise UsageError {
  match value {
    "text" => Text
    "jsonl" => Jsonl
    _ => raise InvalidValue("--format", value, "use text or jsonl")
  }
}

///|
fn parse_rule_name(
  option : String,
  text : String,
) -> @knowledge.RuleName raise UsageError {
  @knowledge.RuleName::RuleName(text) catch {
    _ => raise InvalidValue(option, text, "a rule name is kebab case")
  }
}

///|
fn parse_severity(
  option : String,
  text : String,
) -> @knowledge.Severity raise UsageError {
  match text {
    "error" => Error
    "warn" => Warning
    "info" => Info
    _ => raise InvalidValue(option, text, "use error, warn or info")
  }
}

///|
/// `KEY=VALUE`, split at the first `=`.
fn key_value(
  option : String,
  text : String,
) -> (String, String) raise UsageError {
  match text.find("=") {
    Some(at) if at > 0 => (text[:at].to_owned(), text[at + 1:].to_owned())
    _ => raise InvalidValue(option, text, "use KEY=VALUE")
  }
}

///|
fn parse_depth(text : String) -> @okf.RelatedDepth raise UsageError {
  let rule = "a depth is a whole number from 1"
  guard text.length() > 0 &&
    text.length() <= 9 &&
    text.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue("--related", text, rule)
  }
  let mut n = 0
  for c in text {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  @okf.RelatedDepth::RelatedDepth(n) catch {
    _ => raise InvalidValue("--related", text, rule)
  }
}

///|
fn parse_direction(text : String) -> @okf.LinkDirection raise UsageError {
  match text {
    "both" => Both
    "out" => Outgoing
    "in" => Incoming
    _ => raise InvalidValue("--direction", text, "use both, out or in")
  }
}

///|
/// The options of `kb validate`, `kb rules list` and `kb rules show`.
fn parse_validate(
  args : ArrayView[String],
  positional_rule~ : Bool = false,
) -> (@knowledge.RuleName?, ValidateRequest) raise UsageError {
  let r : Reader = { args, i: 0, }
  let paths = []
  let select = []
  let uses = []
  let severities = []
  let skips = []
  let mut rule = None
  let mut stdin = false
  let mut strict = false
  let mut format = Text
  let mut depth = None
  let mut direction = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      "--strict" => strict = true
      "--stdin" => stdin = true
      "--use" => uses.push(parse_use_ref(r.value(arg, inline)))
      "--select" => {
        let (key, value) = key_value(arg, r.value(arg, inline))
        match @packs.selector_filter(key, value) {
          Some(filter) => select.push(filter)
          None =>
            raise InvalidValue(arg, "\{key}=\{value}", "not a valid filter")
        }
      }
      "--related" =>
        // The depth is only inline, so that a target after the flag stays a target.
        depth = Some(
          match inline {
            Some(text) => parse_depth(text)
            None => @okf.RelatedDepth::one()
          },
        )
      "--direction" => direction = Some(parse_direction(r.value(arg, inline)))
      "--severity" => {
        let (name, level) = key_value(arg, r.value(arg, inline))
        severities.push(
          (parse_rule_name(arg, name), parse_severity(arg, level)),
        )
      }
      "--skip" => skips.push(parse_rule_name(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        if positional_rule && rule is None {
          rule = Some(parse_rule_name("rule", arg))
        } else {
          paths.push(TargetPath::TargetPath(arg))
        }
    }
  }
  if positional_rule && rule is None {
    raise MissingValue("rule")
  }
  let targets = match (stdin, paths) {
    (true, []) => Stdin
    (true, [p, ..]) => raise Conflict("--stdin", p.to_string())
    (false, []) => CurrentDir
    (false, _) => Paths(ReadOnlyArray::from_array(paths))
  }
  let related = match (depth, direction) {
    (Some(depth), d) => Some({ depth, direction: d.unwrap_or(Both), })
    (None, Some(_)) => raise Needs("--direction", "--related")
    (None, None) => None
  }
  (
    rule,
    {
      targets,
      select: ReadOnlyArray::from_array(select),
      related,
      rules: {
        uses: ReadOnlyArray::from_array(uses),
        severities: ReadOnlyArray::from_array(severities),
        skips: ReadOnlyArray::from_array(skips),
      },
      strict,
      format,
    },
  )
}

///|
/// Commands that take paths and `--format` only.
fn parse_paths(
  args : ArrayView[String],
) -> (Array[String], OutputFormat) raise UsageError {
  let r : Reader = { args, i: 0, }
  let paths = []
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => paths.push(arg)
    }
  }
  (paths, format)
}

///|
fn no_paths(args : ArrayView[String]) -> OutputFormat raise UsageError {
  let (paths, format) = parse_paths(args)
  if paths is [first, ..] {
    raise UnexpectedArgument(first)
  }
  format
}

///|
fn parse_workspace_create(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut path : TargetPath? = None
  let mut branch : String? = None
  let mut project : String? = None
  let mut start_point : String? = None
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--branch" | "-b" => branch = Some(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--from" => start_point = Some(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match path {
          None => path = Some(TargetPath::TargetPath(arg))
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  guard path is Some(target_path) else { raise MissingArgument("PATH") }
  guard branch is Some(br) else { raise MissingArgument("--branch") }
  WorkspaceCreate({
    path: target_path,
    branch: br,
    project,
    start_point,
    instance: { instance, format, },
  })
}

///|
fn parse_workspace_rename(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let pos : Array[String] = []
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => pos.push(arg)
    }
  }
  match pos {
    [new_branch] =>
      WorkspaceRename({
        new_branch,
        workspace: None,
        instance: { instance, format, },
      })
    [new_branch, workspace] =>
      WorkspaceRename({
        new_branch,
        workspace: Some(workspace),
        instance: { instance, format, },
      })
    [] => raise MissingArgument("BRANCH")
    [_, _, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
fn parse_workspace_reset(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut workspace : String? = None
  let mut target : String? = None
  let mut hard = false
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--to" => target = Some(r.value(arg, inline))
      "--hard" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        hard = true
      }
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match workspace {
          None => workspace = Some(arg)
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  WorkspaceReset({ workspace, target, hard, instance: { instance, format, }, })
}

///|
fn parse_workspace_delete(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut workspace : String? = None
  let mut force = false
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--force" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        force = true
      }
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        match workspace {
          None => workspace = Some(arg)
          Some(_) => raise UnexpectedArgument(arg)
        }
    }
  }
  guard workspace is Some(ws) else { raise MissingArgument("WORKSPACE") }
  WorkspaceDelete({ workspace: ws, force, instance: { instance, format, }, })
}

///|
fn parse_setup(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut status = false
  let mut instance = None
  let mut folder = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--status" if inline is None => status = true
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if folder is None => folder = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  Setup(folder, status, { instance, format: Text, })
}

///|
fn parse_doctor(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut fix = false
  let mut force = false
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--fix" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        fix = true
      }
      "--force" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        force = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  if force && !fix {
    raise Needs("--force", "--fix")
  }
  let mode : DoctorFixMode = match (fix, force) {
    (false, _) => Check
    (true, false) => FixSafe
    (true, true) => FixForce
  }
  Doctor({ mode, format, })
}

///|
/// Parses the arguments after a command into its request.
pub fn Request::parse(
  command : @contracts.Command,
  args : ArrayView[String],
) -> Request raise UsageError {
  for a in args {
    if a == "--" {
      break
    }
    if a == "--help" || a == "-h" {
      return CommandHelp(command)
    }
  }
  match command {
    Help => Help
    Version => Version
    Kb(Validate) => Validate(parse_validate(args).1)
    Kb(Rules(List)) => RulesList(parse_validate(args).1)
    Kb(Rules(Show)) =>
      match parse_validate(args, positional_rule=true) {
        (Some(rule), request) => RulesShow(rule, request)
        (None, _) => raise MissingValue("rule")
      }
    Kb(Rules(Check)) => {
      let (paths, format) = parse_paths(args)
      RulesCheck(ReadOnlyArray::from_array(paths), format)
    }
    Kb(Rules(Test)) => {
      let (paths, format) = parse_paths(args)
      RulesTest(ReadOnlyArray::from_array(paths), format)
    }
    Kb(Profiles(List)) => ProfilesList(no_paths(args))
    Kb(Profiles(Show)) => {
      let (names, format) = parse_paths(args)
      match names {
        [name] => ProfilesShow(name, format)
        [] => raise MissingValue("profile")
        [_, extra, ..] => raise UnexpectedArgument(extra)
      }
    }
    Config(Show) => ConfigShow(no_paths(args))
    Config(Claude) => {
      let reader : Reader = { args, i: 0, }
      let mut instance = None
      while reader.next() is Some((arg, inline)) {
        match arg {
          "--instance" if instance is None =>
            instance = Some(parse_instance(arg, reader.value(arg, inline)))
          _ if arg.has_prefix("-") => raise UnknownOption(arg)
          _ => raise UnexpectedArgument(arg)
        }
      }
      ConfigClaude({ instance, format: Text, })
    }
    Project(Add) => parse_project_add(args)
    Project(Remove) => parse_project_remove(args)
    Project(List) => ProjectList(parse_instance_only(args))
    Project(Show) => parse_project_show(args)
    Workspace(List) => parse_workspace_list(args)
    Workspace(Show) => parse_workspace_show(args)
    Workspace(Sources) => parse_workspace_sources(args)
    Workspace(Add) => parse_workspace_add(args)
    Workspace(Forget) => {
      let (target, request) = parse_single_argument(args)
      guard target is Some(ws) else {
        raise MissingArgument("PROJECT/WORKSPACE")
      }
      WorkspaceForget(ws, request)
    }
    Workspace(Create) => parse_workspace_create(args)
    Workspace(Rename) => parse_workspace_rename(args)
    Workspace(Reset) => parse_workspace_reset(args)
    Workspace(Delete) => parse_workspace_delete(args)
    Run(List) => parse_run_list(args)
    Run(Start) => parse_run_start(args)
    Run(Advance) => parse_run_advance(args)
    Run(RecordStep) => parse_run_record_step(args)
    Run(Show) => parse_run_show(args)
    Trigger(_) | Approval(_) | Action(_) => parse_automation(command, args)
    Improve => parse_improvement(args)
    Run(Audit) => parse_run_audit(args)
    Product(List) => parse_product_list(args)
    Product(Create) => parse_product_create(args)
    Product(Update) => parse_product_update(args)
    Product(Archive) => parse_product_archive(args)
    Product(Restore) => parse_product_restore(args)
    Product(Bin) => parse_product_bin(args)
    Product(Trash) => parse_product_trash(args)
    Product(Purge) => parse_product_purge(args)
    Planning(List) => parse_planning_list(args)
    Workflow(List) => parse_workflow_list(args)
    Workflow(Show) => parse_workflow_show(args)
    Workflow(Validate) => parse_workflow_validate(args)
    Workflow(Effective) => parse_workflow_effective(args)
    Intent(Status) => parse_intent_status(args)
    Intent(Adopt) => parse_intent_adopt(args)
    Intent(Materialize) => parse_intent_materialize(args)
    Intent(Reconcile) => parse_intent_reconcile(args)
    Work(verb) => parse_work(verb, args)
    Ledger(Discover) => parse_ledger_discover(args)
    Ledger(Revise) => parse_ledger_revise(args)
    Ledger(Defer) => parse_ledger_disposition(args, withdraw=false)
    Ledger(Withdraw) => parse_ledger_disposition(args, withdraw=true)
    Ledger(Handoff) => parse_ledger_handoff(args)
    Ledger(Show) => parse_ledger_show(args)
    Ledger(List) => parse_ledger_list(args)
    Ledger(Effort) => parse_ledger_effort(args)
    Ledger(Link) => parse_ledger_link(args)
    Ledger(Unlink) => parse_ledger_unlink(args)
    Ledger(Observe) => parse_ledger_observe(args)
    Ledger(Correct) => parse_ledger_correct(args)
    Ledger(Links) => parse_ledger_links(args)
    Ledger(Publish(Preview)) => parse_ledger_publish_preview(args)
    Ledger(Publish(Confirm)) => parse_ledger_publish_confirm(args)
    Ledger(Publish(Sync)) => parse_ledger_publish_sync(args)
    Ledger(Publish(Status)) => parse_ledger_publish_status(args)
    Ledger(Report(Handoffs)) => parse_ledger_report_handoffs(args)
    Ledger(Report(Progress)) => parse_ledger_report_progress(args)
    Ledger(Report(Outcomes)) => parse_ledger_report_outcomes(args)
    Ledger(Report(History)) => parse_ledger_report_history(args)
    Ledger(Report(RebuildIndex)) => parse_ledger_report_rebuild_index(args)
    Ledger(Archive(Complete)) => parse_ledger_archive_complete(args)
    Ledger(Archive(Hold)) => parse_ledger_archive_hold(args)
    Ledger(Archive(Preview)) => parse_ledger_archive_preview(args)
    Ledger(Archive(Confirm)) => parse_ledger_archive_confirm(args)
    Ledger(Archive(Compact)) => parse_ledger_archive_compact(args)
    Ledger(Archive(Show)) => parse_ledger_archive_show(args)
    Ledger(Archive(Restore)) => parse_ledger_archive_restore(args)
    Dictionary(Show) => parse_dictionary_show(args)
    Dictionary(Add) => parse_dictionary_add(args)
    Dictionary(Alias) => parse_dictionary_alias(args)
    Dictionary(Deprecate) => parse_dictionary_deprecate(args)
    Dictionary(Audit) => parse_dictionary_audit(args)
    Dictionary(Format) => parse_dictionary_format(args)
    Web => Web(parse_web(args))
    Token => Token(parse_token(args))
    Desktop(Open) => Desktop(parse_desktop(args))
    Desktop(Install) => DesktopInstall(parse_desktop_install(args))
    Desktop(Update) => DesktopUpdate(parse_desktop_update(args))
    Status => Status(parse_instance_only(args))
    Stop => Stop(parse_instance_only(args))
    Serve => Serve(parse_serve(args))
    Mcp => parse_mcp(args)
    Dry => parse_dry(args)
    Setup => parse_setup(args)
    Doctor => parse_doctor(args)
    Agent(Providers) => parse_agent_providers(args)
    Agent(Actions) => parse_agent_actions(args)
    Agent(Start) => parse_agent_start(args)
    Agent(Send) => parse_agent_send(args)
    Agent(Sessions) => parse_agent_sessions(args)
    Agent(Show) => parse_agent_show(args)
    Agent(Cancel) => parse_agent_cancel(args)
    Agent(Apply) => parse_agent_apply(args)
    Tool(List) => parse_tool_list(args)
    Tool(Describe) => parse_tool_describe(args)
    Tool(Call) => parse_tool_call(args)
    Decision(Evaluate) => parse_decision_evaluate(args)
    Decision(Replay) => parse_decision_replay(args)
    Attest(Record) => parse_attest_record(args)
    Attest(List) => parse_attest_list(args)
    Attest(Show) => parse_attest_show(args)
    Attest(Verify) => parse_attest_verify(args)
    Attest(Revoke) => parse_attest_revoke(args)
    Attest(Publish(sub)) => parse_attest_publish(sub, args)
    Release(Status) => parse_release_status(args)
    Release(Channels) => parse_release_channels(args)
    Release(Promote) => parse_release_promote(args)
    Release(VerifyPostRelease) => parse_release_verify_post_release(args)
    Flag(List) => parse_flag_list(args)
    Flag(Show) => parse_flag_show(args)
    Flag(Set) => parse_flag_set_or_enable(false, args)
    Flag(Enable) => parse_flag_set_or_enable(true, args)
    Flag(Disable) => parse_flag_disable(args)
    Flag(Evaluate) => parse_flag_evaluate(args)
    Flag(Publish(sub)) => parse_flag_publish(sub, args)
  }
}

///|
fn parse_workspace_add(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut instance : @app.InstanceName? = None
  let mut format = Text
  let values = []
  while r.next() is Some((arg, inline)) {
    match arg {
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if values.length() >= 2 => raise UnexpectedArgument(arg)
      _ => values.push(arg)
    }
  }
  guard values is [project, path] else { raise MissingArgument("PROJECT PATH") }
  WorkspaceAdd(project, TargetPath::TargetPath(path), { instance, format, })
}
