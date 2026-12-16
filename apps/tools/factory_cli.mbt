///|
/// Pure CLI parser and typed command model for `mission-control-tools factory`.
/// All domain identifiers, flags, and JSON finding specifications are parsed
/// into `pkgs/factory` domain types here before any filesystem or Git I/O.

///|
/// Storage backend mode selected on the command line for `factory` commands.
pub(all) enum FactoryStorageOption {
  Branch(branch_name~ : @factory.BranchName)
  Journal(branch_name~ : @factory.BranchName)
  Local(path~ : @extension.RepositoryPath)
  InTree(path~ : @extension.RepositoryPath)
}

///|
/// Common repository and storage options parsed for every `factory` command.
pub struct FactoryContext {
  priv repository : @extension.RepositoryPath
  priv storage : FactoryStorageOption
}

///|
/// Return the repository root path.
pub fn FactoryContext::repository(
  self : FactoryContext,
) -> @extension.RepositoryPath {
  self.repository
}

///|
/// Return the resolved storage mode.
pub fn FactoryContext::storage(self : FactoryContext) -> FactoryStorageOption {
  self.storage
}

///|
/// Parsed `mission-control-tools factory <subcommand>` action.
pub(all) enum FactoryAction {
  Open(
    change_id~ : @factory.ChangeId,
    base_branch~ : @factory.BranchName,
    openspec_change~ : @factory.ChangeId?,
    required_checks~ : @factory.RequiredCheckSet,
    loop_threshold~ : @factory.LoopThreshold,
  )
  Close(change_id~ : @factory.ChangeId, outcome~ : @factory.ChangeCloseOutcome)
  RecordReview(
    change_id~ : @factory.ChangeId,
    review_id~ : @factory.ReviewId,
    kind~ : @factory.ReviewKind,
    scope_id~ : @factory.ReviewScopeId,
    revision~ : @factory.Revision,
    reviewer~ : @factory.ReviewerIdentity,
    findings~ : ReadOnlyArray[@factory.FindingOpened],
  )
  AuthorizeReview(
    change_id~ : @factory.ChangeId,
    kind~ : @factory.ReviewKind,
    scope_id~ : @factory.ReviewScopeId,
    authorized_by~ : @factory.OwnerIdentity,
    reason~ : @factory.NonEmptyText,
  )
  CloseFinding(
    change_id~ : @factory.ChangeId,
    finding_id~ : @factory.FindingId,
    evidence_id~ : @factory.EvidenceId,
    note~ : String,
    input_overrides~ : @factory.CurrentInputs,
  )
  RecordEvidence(
    change_id~ : @factory.ChangeId,
    evidence_id~ : @factory.EvidenceId,
    check_name~ : @factory.CheckName,
    kind~ : @factory.RecordedEvidenceKind,
    revision~ : @factory.Revision,
    input_digest~ : @factory.InputDigest?,
    target_env~ : String,
    command_or_location~ : String,
    addresses_findings~ : ReadOnlyArray[@factory.FindingId],
    addresses_situations~ : ReadOnlyArray[@factory.SituationId],
    outcome~ : @factory.EvidenceOutcome,
  )
  OpenSituation(
    change_id~ : @factory.ChangeId,
    situation_id~ : @factory.SituationId,
    kind~ : @factory.SituationKind,
    summary~ : @factory.NonEmptyText,
    input_digest~ : @factory.InputDigest?,
    check_name~ : @factory.CheckName?,
  )
  RecordAttempt(
    change_id~ : @factory.ChangeId,
    situation_id~ : @factory.SituationId,
    input_digest~ : @factory.InputDigest?,
    outcome~ : @factory.AttemptOutcome,
  )
  EscalateSituation(
    change_id~ : @factory.ChangeId,
    situation_id~ : @factory.SituationId,
    reason~ : @factory.EscalationReason,
  )
  ResolveSituation(
    change_id~ : @factory.ChangeId,
    situation_id~ : @factory.SituationId,
    resolution~ : @factory.SituationResolution,
    input_overrides~ : @factory.CurrentInputs,
  )
  RecordException(
    change_id~ : @factory.ChangeId,
    exception_id~ : @factory.ExceptionId,
    finding_id~ : @factory.FindingId,
    scope~ : @factory.NonEmptyText,
    rationale~ : @factory.NonEmptyText,
    evidence_ref~ : @factory.NonEmptyText,
    authorized_by~ : @factory.OwnerIdentity,
    author_actor~ : @factory.ReviewerIdentity,
    check_name~ : @factory.CheckName,
    input_digest~ : @factory.InputDigest?,
    recorded_at_ms~ : Int64?,
    expires_at_ms~ : Int64?,
  )
  InvalidateException(
    change_id~ : @factory.ChangeId,
    exception_id~ : @factory.ExceptionId,
    reason~ : @factory.ExceptionInvalidationReason,
    invalidated_at_ms~ : Int64?,
  )
  CanAttempt(
    change_id~ : @factory.ChangeId,
    situation_id~ : @factory.SituationId,
    input_digest~ : @factory.InputDigest?,
    format~ : Format,
  )
  Brief(
    change_id~ : @factory.ChangeId,
    extra_required_checks~ : @factory.RequiredCheckSet,
    input_overrides~ : @factory.CurrentInputs,
    now_ms~ : Int64?,
    format~ : Format,
  )
  Summary(
    change_id~ : @factory.ChangeId,
    extra_required_checks~ : @factory.RequiredCheckSet,
    input_overrides~ : @factory.CurrentInputs,
    now_ms~ : Int64?,
    format~ : Format,
  )
  Health(format~ : Format)
  Sync(remote~ : @factory.BranchName, format~ : Format)
  Migrate(
    from_branch~ : @factory.BranchName,
    to_branch~ : @factory.BranchName,
    format~ : Format,
  )
}

///|
/// A fully parsed `factory` command ready for host execution.
pub struct FactoryCommand {
  priv context : FactoryContext
  priv action : FactoryAction
}

///|
/// Return the repository and storage context.
pub fn FactoryCommand::context(self : FactoryCommand) -> FactoryContext {
  self.context
}

///|
/// Return the parsed action.
pub fn FactoryCommand::action(self : FactoryCommand) -> FactoryAction {
  self.action
}

///|
/// The prefix of each failure line of a `factory` command on standard error.
let factory_problem_prefix : String = "mission-control-tools factory: "

///|
/// A failure outcome for `factory` commands: prefixed on stderr, exit code 1.
pub fn factory_failure_outcome(lines : Array[String]) -> Outcome {
  {
    stdout: [],
    stderr: lines.map(line => factory_problem_prefix + line),
    exit_code: Failure,
  }
}

///|
priv struct ParsedFlags {
  singles : Map[String, String]
  multiples : Map[String, Array[String]]
  booleans : Map[String, Bool]
  positionals : Array[String]
}

///|
fn parse_flag_set(
  args : ArrayView[String],
  single_opts : Array[String],
  multi_opts : Array[String],
  bool_opts : Array[String],
  max_positionals : Int32,
) -> ParsedFlags raise UsageError {
  let singles : Map[String, String] = Map([])
  let multiples : Map[String, Array[String]] = Map([])
  let booleans : Map[String, Bool] = Map([])
  let positionals : Array[String] = []
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg.has_prefix("-") {
      if bool_opts.contains(arg) {
        if booleans.get(arg) is Some(_) {
          raise RepeatedOption(arg)
        }
        booleans[arg] = true
        i += 1
      } else if single_opts.contains(arg) {
        if singles.get(arg) is Some(_) {
          raise RepeatedOption(arg)
        }
        if i + 1 >= args.length() {
          raise MissingOptionValue(arg)
        }
        singles[arg] = args[i + 1]
        i += 2
      } else if multi_opts.contains(arg) {
        if i + 1 >= args.length() {
          raise MissingOptionValue(arg)
        }
        match multiples.get(arg) {
          Some(list) => list.push(args[i + 1])
          None => multiples[arg] = [args[i + 1]]
        }
        i += 2
      } else {
        raise UnknownOption(arg)
      }
    } else {
      if positionals.length() >= max_positionals {
        raise UnexpectedFactoryArgument(arg)
      }
      positionals.push(arg)
      i += 1
    }
  }
  { singles, multiples, booleans, positionals, }
}

///|
fn common_single_opts(extra : Array[String]) -> Array[String] {
  let out = ["--repo", "--storage", "--branch", "--store-path"]
  for opt in extra {
    out.push(opt)
  }
  out
}

///|
fn require_single(
  flags : ParsedFlags,
  name : String,
) -> String raise UsageError {
  match flags.singles.get(name) {
    Some(value) => value
    None => raise MissingRequiredOption(name)
  }
}

///|
fn require_change_id(flags : ParsedFlags) -> @factory.ChangeId raise UsageError {
  if flags.positionals.is_empty() {
    raise MissingRequiredArgument("<change-id>")
  }
  @factory.ChangeId(flags.positionals[0]) catch {
    err => raise InvalidFactoryArgument(field="change-id", message="\{err}")
  }
}

///|
fn parse_context(flags : ParsedFlags) -> FactoryContext raise UsageError {
  let repo = repository(flags.singles.get("--repo"))
  let storage_raw = flags.singles.get("--storage").unwrap_or("branch")
  let storage : FactoryStorageOption = match storage_raw {
    "branch" => {
      if flags.singles.get("--store-path") is Some(_) {
        raise InvalidFactoryArgument(
          field="--store-path",
          message="--store-path cannot be used with --storage branch",
        )
      }
      let branch_raw = flags.singles.get("--branch").unwrap_or("factory-ledger")
      let branch_name = @factory.BranchName(branch_raw) catch {
        err => raise InvalidFactoryArgument(field="--branch", message="\{err}")
      }
      Branch(branch_name~)
    }
    "journal" => {
      if flags.singles.get("--store-path") is Some(_) {
        raise InvalidFactoryArgument(
          field="--store-path",
          message="--store-path cannot be used with --storage journal",
        )
      }
      let branch_raw = flags.singles
        .get("--branch")
        .unwrap_or("__mission-control__")
      validate_factory_journal_branch(branch_raw) catch {
        err =>
          raise InvalidFactoryArgument(field="--branch", message=err.message())
      }
      let branch_name = @factory.BranchName(branch_raw) catch {
        err => raise InvalidFactoryArgument(field="--branch", message="\{err}")
      }
      Journal(branch_name~)
    }
    "local" => {
      if flags.singles.get("--branch") is Some(_) {
        raise InvalidFactoryArgument(
          field="--branch",
          message="--branch can only be used with --storage branch or --storage journal",
        )
      }
      let path_raw = flags.singles.get("--store-path").unwrap_or(".dev/factory")
      let path = repository(Some(path_raw))
      Local(path~)
    }
    "in-tree" => {
      if flags.singles.get("--branch") is Some(_) {
        raise InvalidFactoryArgument(
          field="--branch",
          message="--branch can only be used with --storage branch or --storage journal",
        )
      }
      let path_raw = flags.singles.get("--store-path").unwrap_or(".factory")
      let path = repository(Some(path_raw))
      InTree(path~)
    }
    other =>
      raise InvalidFactoryArgument(
        field="--storage",
        message="expected branch, journal, local, or in-tree, found '\{other}'",
      )
  }
  { repository: repo, storage, }
}

///|
fn parse_review_kind(raw : String) -> @factory.ReviewKind raise UsageError {
  match raw {
    "adversarial" => Adversarial
    "code" => Code
    _ =>
      raise InvalidFactoryArgument(
        field="--kind",
        message="expected adversarial or code, found '\{raw}'",
      )
  }
}

///|
fn parse_situation_kind(
  raw : String,
) -> @factory.SituationKind raise UsageError {
  match raw {
    "blocker" => Blocker
    "flaky-check" => FlakyCheck
    "environment-fault" => EnvironmentFault
    "external-wait" => ExternalWait
    "scope-conflict" => ScopeConflict
    _ =>
      raise InvalidFactoryArgument(
        field="--kind",
        message="expected blocker, flaky-check, environment-fault, external-wait, or scope-conflict, found '\{raw}'",
      )
  }
}

///|
fn parse_required_checks(
  raws : Array[String],
) -> @factory.RequiredCheckSet raise UsageError {
  let checks : Array[@factory.CheckName] = []
  for raw in raws {
    let chk = @factory.CheckName(raw) catch {
      err =>
        raise InvalidFactoryArgument(field="--require-check", message="\{err}")
    }
    checks.push(chk)
  }
  @factory.RequiredCheckSet(ReadOnlyArray::from_array(checks))
}

///|
fn parse_input_overrides(
  raws : Array[String],
) -> @factory.CurrentInputs raise UsageError {
  let pairs : Array[(@factory.CheckName, @factory.InputDigest)] = []
  for raw in raws {
    match parse_input_digest_override(raw) {
      Ok(pair) => pairs.push(pair)
      Err(msg) =>
        raise InvalidFactoryArgument(field="--input-digest", message=msg)
    }
  }
  @factory.CurrentInputs(ReadOnlyArray::from_array(pairs))
}

///|
fn parse_positive_int32(raw : String) -> Int32 raise UsageError {
  if raw.is_empty() {
    raise InvalidFactoryArgument(
      field="--loop-threshold",
      message="expected positive integer, found empty string",
    )
  }
  let mut acc : Int32 = 0
  for ch in raw {
    let code = ch.to_int()
    if code < '0'.to_int() || code > '9'.to_int() {
      raise InvalidFactoryArgument(
        field="--loop-threshold",
        message="expected positive integer, found '\{raw}'",
      )
    }
    let digit = code - '0'.to_int()
    if acc > 214748364 || (acc == 214748364 && digit > 7) {
      raise InvalidFactoryArgument(
        field="--loop-threshold",
        message="integer overflow in '\{raw}'",
      )
    }
    acc = acc * 10 + digit
  }
  acc
}

///|
fn parse_non_negative_int64(
  field : String,
  raw : String,
) -> Int64 raise UsageError {
  if raw.is_empty() {
    raise InvalidFactoryArgument(
      field~,
      message="expected non-negative epoch milliseconds, found empty string",
    )
  }
  let max_safe : Int64 = 9007199254740991L
  let mut acc : Int64 = 0L
  for ch in raw {
    let code = ch.to_int()
    if code < '0'.to_int() || code > '9'.to_int() {
      raise InvalidFactoryArgument(
        field~,
        message="expected non-negative epoch milliseconds, found '\{raw}'",
      )
    }
    let digit = (code - '0'.to_int()).to_int64()
    if acc > (max_safe - digit) / 10L {
      raise InvalidFactoryArgument(
        field~,
        message="epoch milliseconds out of range in '\{raw}'",
      )
    }
    acc = acc * 10L + digit
  }
  acc
}

///|
fn parse_finding_json(raw : String) -> @factory.FindingOpened raise UsageError {
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => raise InvalidFactoryArgument(field="--finding", message="\{err}")
  }
  guard parsed is Object(obj) else {
    raise InvalidFactoryArgument(
      field="--finding",
      message="finding must be a JSON object",
    )
  }
  let fid_str = match obj.get("finding_id") {
    Some(String(s)) => s
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="finding requires string field 'finding_id'",
      )
  }
  let finding_id = @factory.FindingId(fid_str) catch {
    err => raise InvalidFactoryArgument(field="--finding", message="\{err}")
  }
  let severity : @factory.FindingSeverity = match obj.get("severity") {
    Some(String("Blocker")) | Some(String("blocker")) => Blocker
    Some(String("Normal")) | Some(String("normal")) => Normal
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="finding requires severity 'Blocker' or 'Normal'",
      )
  }
  let required_evidence : @factory.RequiredEvidenceKind = match
    obj.get("required_evidence") {
    Some(String("Structural")) | Some(String("structural")) => Structural
    Some(Object(req_obj)) => {
      if req_obj.length() != 1 {
        raise InvalidFactoryArgument(
          field="--finding",
          message="required_evidence object must have exactly one constructor key",
        )
      }
      match req_obj.get("Behavioral") {
        Some(Object(b_obj)) =>
          match b_obj.get("require_reproduction") {
            Some(True) => Behavioral(require_reproduction=true)
            Some(False) => Behavioral(require_reproduction=false)
            _ =>
              raise InvalidFactoryArgument(
                field="--finding",
                message="Behavioral requires boolean 'require_reproduction'",
              )
          }
        _ =>
          match req_obj.get("Proof") {
            Some(Object(p_obj)) =>
              match p_obj.get("obligation") {
                Some(String(ob)) => {
                  let obligation = @factory.ObligationId(ob) catch {
                    err =>
                      raise InvalidFactoryArgument(
                        field="--finding",
                        message="\{err}",
                      )
                  }
                  Proof(obligation~)
                }
                _ =>
                  raise InvalidFactoryArgument(
                    field="--finding",
                    message="Proof requires string 'obligation'",
                  )
              }
            _ =>
              raise InvalidFactoryArgument(
                field="--finding",
                message="invalid required_evidence object",
              )
          }
      }
    }
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="finding requires 'required_evidence'",
      )
  }
  let expected_check : @factory.CheckName? = match obj.get("expected_check") {
    None | Some(Null) => None
    Some(String(s)) => {
      let chk = @factory.CheckName(s) catch {
        err => raise InvalidFactoryArgument(field="--finding", message="\{err}")
      }
      Some(chk)
    }
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="'expected_check' must be a string or null",
      )
  }
  let closure_str = match obj.get("closure_condition") {
    Some(String(s)) => s
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="finding requires string field 'closure_condition'",
      )
  }
  let closure_condition = @factory.NonEmptyText(
    closure_str,
    field="closure_condition",
  ) catch {
    err => raise InvalidFactoryArgument(field="--finding", message="\{err}")
  }
  let summary_str = match obj.get("summary") {
    Some(String(s)) => s
    _ =>
      raise InvalidFactoryArgument(
        field="--finding",
        message="finding requires string field 'summary'",
      )
  }
  let summary = @factory.NonEmptyText(summary_str, field="summary") catch {
    err => raise InvalidFactoryArgument(field="--finding", message="\{err}")
  }
  @factory.FindingOpened(
    finding_id~,
    severity~,
    required_evidence~,
    expected_check~,
    closure_condition~,
    summary~,
  )
}

///|
fn flag_format(flags : ParsedFlags) -> Format {
  if flags.booleans.get("--json") is Some(true) {
    JsonReport
  } else {
    Text
  }
}

///|
/// Parse `factory <subcommand> ...` arguments into a validated `FactoryCommand`.
pub fn parse_factory(
  args : ArrayView[String],
) -> FactoryCommand raise UsageError {
  match args {
    [] => raise MissingFactoryCommand
    [sub, .. rest] =>
      match sub {
        "open" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--base-branch", "--openspec-change", "--loop-threshold",
            ]),
            ["--require-check"],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let base_branch = @factory.BranchName(
            flags.singles.get("--base-branch").unwrap_or("main"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--base-branch",
                message="\{err}",
              )
          }
          let openspec_change = match flags.singles.get("--openspec-change") {
            None => None
            Some(raw) => {
              let id = @factory.ChangeId(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--openspec-change",
                    message="\{err}",
                  )
              }
              Some(id)
            }
          }
          let required_checks = parse_required_checks(
            flags.multiples.get("--require-check").unwrap_or([]),
          )
          let loop_threshold = match flags.singles.get("--loop-threshold") {
            None => @factory.LoopThreshold::default()
            Some(raw) => {
              let n = parse_positive_int32(raw)
              @factory.LoopThreshold(n) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--loop-threshold",
                    message="\{err}",
                  )
              }
            }
          }
          {
            context,
            action: Open(
              change_id~,
              base_branch~,
              openspec_change~,
              required_checks~,
              loop_threshold~,
            ),
          }
        }
        "close" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--merged", "--pr-url", "--abandoned"]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let outcome : @factory.ChangeCloseOutcome = match
            (flags.singles.get("--merged"), flags.singles.get("--abandoned")) {
            (Some(rev_raw), None) => {
              let commit = @factory.Revision(rev_raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--merged",
                    message="\{err}",
                  )
              }
              Merged(commit~, pr_url=flags.singles.get("--pr-url"))
            }
            (None, Some(reason_raw)) => {
              if flags.singles.get("--pr-url") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--pr-url",
                  message="--pr-url cannot be combined with --abandoned",
                )
              }
              let reason = @factory.NonEmptyText(reason_raw, field="reason") catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--abandoned",
                    message="\{err}",
                  )
              }
              Abandoned(reason~)
            }
            (Some(_), Some(_)) =>
              raise InvalidFactoryArgument(
                field="--merged",
                message="choose either --merged or --abandoned, not both",
              )
            (None, None) =>
              raise MissingRequiredOption("--merged or --abandoned")
          }
          { context, action: Close(change_id~, outcome~), }
        }
        "record-review" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--review-id", "--kind", "--scope", "--revision", "--reviewer",
            ]),
            ["--finding"],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let review_id = @factory.ReviewId(
            require_single(flags, "--review-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--review-id",
                message="\{err}",
              )
          }
          let kind = parse_review_kind(require_single(flags, "--kind"))
          let scope_id = @factory.ReviewScopeId(
            require_single(flags, "--scope"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--scope", message="\{err}")
          }
          let revision = @factory.Revision(require_single(flags, "--revision")) catch {
            err =>
              raise InvalidFactoryArgument(field="--revision", message="\{err}")
          }
          let reviewer = @factory.ReviewerIdentity(
            require_single(flags, "--reviewer"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--reviewer", message="\{err}")
          }
          let findings_arr : Array[@factory.FindingOpened] = []
          for raw in flags.multiples.get("--finding").unwrap_or([]) {
            findings_arr.push(parse_finding_json(raw))
          }
          {
            context,
            action: RecordReview(
              change_id~,
              review_id~,
              kind~,
              scope_id~,
              revision~,
              reviewer~,
              findings=ReadOnlyArray::from_array(findings_arr),
            ),
          }
        }
        "authorize-review" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--kind", "--scope", "--authorized-by", "--reason",
            ]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let kind = parse_review_kind(require_single(flags, "--kind"))
          let scope_id = @factory.ReviewScopeId(
            require_single(flags, "--scope"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--scope", message="\{err}")
          }
          let authorized_by = @factory.OwnerIdentity(
            require_single(flags, "--authorized-by"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--authorized-by",
                message="\{err}",
              )
          }
          let reason = @factory.NonEmptyText(
            require_single(flags, "--reason"),
            field="reason",
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--reason", message="\{err}")
          }
          {
            context,
            action: AuthorizeReview(
              change_id~,
              kind~,
              scope_id~,
              authorized_by~,
              reason~,
            ),
          }
        }
        "close-finding" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--finding-id", "--evidence-id", "--note"]),
            ["--input-digest"],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let finding_id = @factory.FindingId(
            require_single(flags, "--finding-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--finding-id",
                message="\{err}",
              )
          }
          let evidence_id = @factory.EvidenceId(
            require_single(flags, "--evidence-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--evidence-id",
                message="\{err}",
              )
          }
          let note = flags.singles.get("--note").unwrap_or("")
          let input_overrides = parse_input_overrides(
            flags.multiples.get("--input-digest").unwrap_or([]),
          )
          {
            context,
            action: CloseFinding(
              change_id~,
              finding_id~,
              evidence_id~,
              note~,
              input_overrides~,
            ),
          }
        }
        "record-evidence" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--evidence-id", "--check", "--kind", "--reproduced-by", "--obligation",
              "--revision", "--input-digest", "--target-env", "--command", "--outcome",
              "--detail",
            ]),
            ["--addresses-finding", "--addresses-situation"],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let evidence_id = @factory.EvidenceId(
            require_single(flags, "--evidence-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--evidence-id",
                message="\{err}",
              )
          }
          let check_name = @factory.CheckName(require_single(flags, "--check")) catch {
            err =>
              raise InvalidFactoryArgument(field="--check", message="\{err}")
          }
          let kind_raw = require_single(flags, "--kind")
          let kind : @factory.RecordedEvidenceKind = match kind_raw {
            "structural" => {
              if flags.singles.get("--reproduced-by") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--reproduced-by",
                  message="--reproduced-by is only valid for --kind behavioral",
                )
              }
              if flags.singles.get("--obligation") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--obligation",
                  message="--obligation is only valid for --kind proof",
                )
              }
              Structural
            }
            "behavioral" => {
              if flags.singles.get("--obligation") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--obligation",
                  message="--obligation is only valid for --kind proof",
                )
              }
              let repro = match flags.singles.get("--reproduced-by") {
                None => None
                Some(raw) => {
                  let id = @factory.EvidenceId(raw) catch {
                    err =>
                      raise InvalidFactoryArgument(
                        field="--reproduced-by",
                        message="\{err}",
                      )
                  }
                  Some(id)
                }
              }
              Behavioral(reproduced_before_fix=repro)
            }
            "proof" => {
              if flags.singles.get("--reproduced-by") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--reproduced-by",
                  message="--reproduced-by is only valid for --kind behavioral",
                )
              }
              let ob = @factory.ObligationId(
                require_single(flags, "--obligation"),
              ) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--obligation",
                    message="\{err}",
                  )
              }
              Proof(obligation=ob)
            }
            _ =>
              raise InvalidFactoryArgument(
                field="--kind",
                message="expected structural, behavioral, or proof, found '\{kind_raw}'",
              )
          }
          let revision = @factory.Revision(require_single(flags, "--revision")) catch {
            err =>
              raise InvalidFactoryArgument(field="--revision", message="\{err}")
          }
          let input_digest : @factory.InputDigest? = match
            flags.singles.get("--input-digest") {
            None => None
            Some(raw) => {
              let d = @factory.InputDigest(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--input-digest",
                    message="\{err}",
                  )
              }
              Some(d)
            }
          }
          let target_env = flags.singles.get("--target-env").unwrap_or("")
          let command_or_location = flags.singles.get("--command").unwrap_or("")
          let finding_ids : Array[@factory.FindingId] = []
          for raw in flags.multiples.get("--addresses-finding").unwrap_or([]) {
            let id = @factory.FindingId(raw) catch {
              err =>
                raise InvalidFactoryArgument(
                  field="--addresses-finding",
                  message="\{err}",
                )
            }
            finding_ids.push(id)
          }
          let situation_ids : Array[@factory.SituationId] = []
          for raw in flags.multiples.get("--addresses-situation").unwrap_or([]) {
            let id = @factory.SituationId(raw) catch {
              err =>
                raise InvalidFactoryArgument(
                  field="--addresses-situation",
                  message="\{err}",
                )
            }
            situation_ids.push(id)
          }
          let outcome_raw = require_single(flags, "--outcome")
          let detail = flags.singles.get("--detail").unwrap_or("")
          let outcome : @factory.EvidenceOutcome = match outcome_raw {
            "passed" => Passed
            "failed" => Failed(detail~)
            "unresolved" => Unresolved(reason=detail)
            _ =>
              raise InvalidFactoryArgument(
                field="--outcome",
                message="expected passed, failed, or unresolved, found '\{outcome_raw}'",
              )
          }
          {
            context,
            action: RecordEvidence(
              change_id~,
              evidence_id~,
              check_name~,
              kind~,
              revision~,
              input_digest~,
              target_env~,
              command_or_location~,
              addresses_findings=ReadOnlyArray::from_array(finding_ids),
              addresses_situations=ReadOnlyArray::from_array(situation_ids),
              outcome~,
            ),
          }
        }
        "open-situation" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--situation-id", "--kind", "--summary", "--input-digest", "--check",
            ]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let situation_id = @factory.SituationId(
            require_single(flags, "--situation-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--situation-id",
                message="\{err}",
              )
          }
          let kind = parse_situation_kind(require_single(flags, "--kind"))
          let summary = @factory.NonEmptyText(
            require_single(flags, "--summary"),
            field="summary",
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--summary", message="\{err}")
          }
          let input_digest : @factory.InputDigest? = match
            flags.singles.get("--input-digest") {
            None => None
            Some(raw) => {
              let d = @factory.InputDigest(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--input-digest",
                    message="\{err}",
                  )
              }
              Some(d)
            }
          }
          let check_name = match flags.singles.get("--check") {
            None => None
            Some(raw) => {
              let chk = @factory.CheckName(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--check",
                    message="\{err}",
                  )
              }
              Some(chk)
            }
          }
          {
            context,
            action: OpenSituation(
              change_id~,
              situation_id~,
              kind~,
              summary~,
              input_digest~,
              check_name~,
            ),
          }
        }
        "record-attempt" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--situation-id", "--input-digest", "--outcome", "--detail", "--evidence-id",
            ]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let situation_id = @factory.SituationId(
            require_single(flags, "--situation-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--situation-id",
                message="\{err}",
              )
          }
          let input_digest : @factory.InputDigest? = match
            flags.singles.get("--input-digest") {
            None => None
            Some(raw) => {
              let d = @factory.InputDigest(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--input-digest",
                    message="\{err}",
                  )
              }
              Some(d)
            }
          }
          let outcome_raw = require_single(flags, "--outcome")
          let outcome : @factory.AttemptOutcome = match outcome_raw {
            "failed" => {
              if flags.singles.get("--evidence-id") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--evidence-id",
                  message="--evidence-id is only valid for --outcome passed",
                )
              }
              Failed(detail=flags.singles.get("--detail").unwrap_or(""))
            }
            "progress" => {
              if flags.singles.get("--evidence-id") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--evidence-id",
                  message="--evidence-id is only valid for --outcome passed",
                )
              }
              Progress(detail=flags.singles.get("--detail").unwrap_or(""))
            }
            "passed" => {
              if flags.singles.get("--detail") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--detail",
                  message="--detail is not valid for --outcome passed",
                )
              }
              let ev_id = @factory.EvidenceId(
                require_single(flags, "--evidence-id"),
              ) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--evidence-id",
                    message="\{err}",
                  )
              }
              Passed(evidence_id=ev_id)
            }
            _ =>
              raise InvalidFactoryArgument(
                field="--outcome",
                message="expected failed, progress, or passed, found '\{outcome_raw}'",
              )
          }
          {
            context,
            action: RecordAttempt(
              change_id~,
              situation_id~,
              input_digest~,
              outcome~,
            ),
          }
        }
        "escalate-situation" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--situation-id", "--reason-kind", "--detail"]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let situation_id = @factory.SituationId(
            require_single(flags, "--situation-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--situation-id",
                message="\{err}",
              )
          }
          let detail = @factory.NonEmptyText(
            require_single(flags, "--detail"),
            field="detail",
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--detail", message="\{err}")
          }
          let reason : @factory.EscalationReason = match
            require_single(flags, "--reason-kind") {
            "owner-decision" => OwnerDecisionNeeded(question=detail)
            "external-blocked" => ExternalBlocked(detail~)
            other =>
              raise InvalidFactoryArgument(
                field="--reason-kind",
                message="expected owner-decision or external-blocked, found '\{other}'",
              )
          }
          {
            context,
            action: EscalateSituation(change_id~, situation_id~, reason~),
          }
        }
        "resolve-situation" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--situation-id", "--evidence-id", "--mitigated", "--waived-by", "--reason",
            ]),
            ["--input-digest"],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let situation_id = @factory.SituationId(
            require_single(flags, "--situation-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--situation-id",
                message="\{err}",
              )
          }
          let resolution : @factory.SituationResolution = match
            (
              flags.singles.get("--evidence-id"),
              flags.singles.get("--mitigated"),
              flags.singles.get("--waived-by"),
            ) {
            (Some(ev_raw), None, None) => {
              if flags.singles.get("--reason") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--reason",
                  message="--reason is only valid with --waived-by",
                )
              }
              let ev_id = @factory.EvidenceId(ev_raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--evidence-id",
                    message="\{err}",
                  )
              }
              ClosedByEvidence(evidence_id=ev_id)
            }
            (None, Some(note_raw), None) => {
              if flags.singles.get("--reason") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--reason",
                  message="--reason is only valid with --waived-by",
                )
              }
              let note = @factory.NonEmptyText(note_raw, field="note") catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--mitigated",
                    message="\{err}",
                  )
              }
              Mitigated(note~)
            }
            (None, None, Some(owner_raw)) => {
              let authorized_by = @factory.OwnerIdentity(owner_raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--waived-by",
                    message="\{err}",
                  )
              }
              let reason = @factory.NonEmptyText(
                require_single(flags, "--reason"),
                field="reason",
              ) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--reason",
                    message="\{err}",
                  )
              }
              WaivedByOwner(authorized_by~, reason~)
            }
            (None, None, None) =>
              raise MissingRequiredOption(
                "--evidence-id, --mitigated, or --waived-by",
              )
            _ =>
              raise InvalidFactoryArgument(
                field="--evidence-id",
                message="choose only one of --evidence-id, --mitigated, or --waived-by",
              )
          }
          let input_overrides = parse_input_overrides(
            flags.multiples.get("--input-digest").unwrap_or([]),
          )
          {
            context,
            action: ResolveSituation(
              change_id~,
              situation_id~,
              resolution~,
              input_overrides~,
            ),
          }
        }
        "record-exception" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--exception-id", "--finding-id", "--scope", "--rationale", "--evidence",
              "--authorized-by", "--author", "--check", "--input-digest", "--recorded-at",
              "--expires-at",
            ]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let exception_id = @factory.ExceptionId(
            require_single(flags, "--exception-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--exception-id",
                message="\{err}",
              )
          }
          let finding_id = @factory.FindingId(
            require_single(flags, "--finding-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--finding-id",
                message="\{err}",
              )
          }
          let scope = @factory.NonEmptyText(
            require_single(flags, "--scope"),
            field="scope",
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--scope", message="\{err}")
          }
          let rationale = @factory.NonEmptyText(
            require_single(flags, "--rationale"),
            field="rationale",
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--rationale",
                message="\{err}",
              )
          }
          let evidence_ref = @factory.NonEmptyText(
            require_single(flags, "--evidence"),
            field="evidence_ref",
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--evidence", message="\{err}")
          }
          let authorized_by = @factory.OwnerIdentity(
            require_single(flags, "--authorized-by"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--authorized-by",
                message="\{err}",
              )
          }
          let author_actor = @factory.ReviewerIdentity(
            require_single(flags, "--author"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--author", message="\{err}")
          }
          let check_name = @factory.CheckName(require_single(flags, "--check")) catch {
            err =>
              raise InvalidFactoryArgument(field="--check", message="\{err}")
          }
          let input_digest : @factory.InputDigest? = match
            flags.singles.get("--input-digest") {
            None => None
            Some(raw) => {
              let d = @factory.InputDigest(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--input-digest",
                    message="\{err}",
                  )
              }
              Some(d)
            }
          }
          let recorded_at_ms : Int64? = match
            flags.singles.get("--recorded-at") {
            None => None
            Some(raw) => Some(parse_non_negative_int64("--recorded-at", raw))
          }
          let expires_at_ms : Int64? = match flags.singles.get("--expires-at") {
            None => None
            Some(raw) => Some(parse_non_negative_int64("--expires-at", raw))
          }
          {
            context,
            action: RecordException(
              change_id~,
              exception_id~,
              finding_id~,
              scope~,
              rationale~,
              evidence_ref~,
              authorized_by~,
              author_actor~,
              check_name~,
              input_digest~,
              recorded_at_ms~,
              expires_at_ms~,
            ),
          }
        }
        "invalidate-exception" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([
              "--exception-id", "--reason", "--new-digest", "--by", "--note", "--at",
            ]),
            [],
            [],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let exception_id = @factory.ExceptionId(
            require_single(flags, "--exception-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--exception-id",
                message="\{err}",
              )
          }
          let reason_raw = require_single(flags, "--reason")
          let reason : @factory.ExceptionInvalidationReason = match reason_raw {
            "expired" => {
              if flags.singles.get("--new-digest") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--new-digest",
                  message="--new-digest is only valid for --reason scope-changed",
                )
              }
              if flags.singles.get("--by") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--by",
                  message="--by is only valid for --reason revoked",
                )
              }
              if flags.singles.get("--note") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--note",
                  message="--note is only valid for --reason revoked",
                )
              }
              Expired
            }
            "scope-changed" => {
              if flags.singles.get("--by") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--by",
                  message="--by is only valid for --reason revoked",
                )
              }
              if flags.singles.get("--note") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--note",
                  message="--note is only valid for --reason revoked",
                )
              }
              let new_digest = @factory.InputDigest(
                require_single(flags, "--new-digest"),
              ) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--new-digest",
                    message="\{err}",
                  )
              }
              ScopeChanged(new_digest~)
            }
            "revoked" => {
              if flags.singles.get("--new-digest") is Some(_) {
                raise InvalidFactoryArgument(
                  field="--new-digest",
                  message="--new-digest is only valid for --reason scope-changed",
                )
              }
              let by = @factory.OwnerIdentity(require_single(flags, "--by")) catch {
                err =>
                  raise InvalidFactoryArgument(field="--by", message="\{err}")
              }
              let note = @factory.NonEmptyText(
                require_single(flags, "--note"),
                field="note",
              ) catch {
                err =>
                  raise InvalidFactoryArgument(field="--note", message="\{err}")
              }
              Revoked(by~, note~)
            }
            other =>
              raise InvalidFactoryArgument(
                field="--reason",
                message="expected expired, scope-changed, or revoked, found '\{other}'",
              )
          }
          let invalidated_at_ms : Int64? = match flags.singles.get("--at") {
            None => None
            Some(raw) => Some(parse_non_negative_int64("--at", raw))
          }
          {
            context,
            action: InvalidateException(
              change_id~,
              exception_id~,
              reason~,
              invalidated_at_ms~,
            ),
          }
        }
        "can-attempt" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--situation-id", "--input-digest"]),
            [],
            ["--json"],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let situation_id = @factory.SituationId(
            require_single(flags, "--situation-id"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--situation-id",
                message="\{err}",
              )
          }
          let input_digest : @factory.InputDigest? = match
            flags.singles.get("--input-digest") {
            None => None
            Some(raw) => {
              let d = @factory.InputDigest(raw) catch {
                err =>
                  raise InvalidFactoryArgument(
                    field="--input-digest",
                    message="\{err}",
                  )
              }
              Some(d)
            }
          }
          {
            context,
            action: CanAttempt(
              change_id~,
              situation_id~,
              input_digest~,
              format=flag_format(flags),
            ),
          }
        }
        "brief" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--now"]),
            ["--require-check", "--input-digest"],
            ["--json"],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let extra_required_checks = parse_required_checks(
            flags.multiples.get("--require-check").unwrap_or([]),
          )
          let input_overrides = parse_input_overrides(
            flags.multiples.get("--input-digest").unwrap_or([]),
          )
          let now_ms : Int64? = match flags.singles.get("--now") {
            None => None
            Some(raw) => Some(parse_non_negative_int64("--now", raw))
          }
          {
            context,
            action: Brief(
              change_id~,
              extra_required_checks~,
              input_overrides~,
              now_ms~,
              format=flag_format(flags),
            ),
          }
        }
        "summary" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--now"]),
            ["--require-check", "--input-digest"],
            ["--json"],
            1,
          )
          let context = parse_context(flags)
          let change_id = require_change_id(flags)
          let extra_required_checks = parse_required_checks(
            flags.multiples.get("--require-check").unwrap_or([]),
          )
          let input_overrides = parse_input_overrides(
            flags.multiples.get("--input-digest").unwrap_or([]),
          )
          let now_ms : Int64? = match flags.singles.get("--now") {
            None => None
            Some(raw) => Some(parse_non_negative_int64("--now", raw))
          }
          {
            context,
            action: Summary(
              change_id~,
              extra_required_checks~,
              input_overrides~,
              now_ms~,
              format=flag_format(flags),
            ),
          }
        }
        "health" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts([]),
            [],
            ["--json"],
            0,
          )
          let context = parse_context(flags)
          { context, action: Health(format=flag_format(flags)), }
        }
        "sync" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--remote"]),
            [],
            ["--json"],
            0,
          )
          let context = parse_context(flags)
          let remote = @factory.BranchName(
            flags.singles.get("--remote").unwrap_or("origin"),
          ) catch {
            err =>
              raise InvalidFactoryArgument(field="--remote", message="\{err}")
          }
          { context, action: Sync(remote~, format=flag_format(flags)), }
        }
        "migrate" => {
          let flags = parse_flag_set(
            rest,
            common_single_opts(["--from-branch", "--to-branch"]),
            [],
            ["--json"],
            0,
          )
          let context = parse_context(flags)
          let from_raw = flags.singles
            .get("--from-branch")
            .unwrap_or("factory-ledger")
          let to_raw = flags.singles
            .get("--to-branch")
            .unwrap_or("__mission-control__")
          let from_branch = @factory.BranchName(from_raw) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--from-branch",
                message="\{err}",
              )
          }
          validate_factory_journal_branch(to_raw) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--to-branch",
                message=err.message(),
              )
          }
          let to_branch = @factory.BranchName(to_raw) catch {
            err =>
              raise InvalidFactoryArgument(
                field="--to-branch",
                message="\{err}",
              )
          }
          {
            context,
            action: Migrate(from_branch~, to_branch~, format=flag_format(flags)),
          }
        }
        _ => raise UnknownCommand("factory \{sub}")
      }
  }
}
