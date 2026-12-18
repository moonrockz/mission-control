// Argument parsers for `mission-control ledger` commands (`discover`, `revise`,
// `defer`, `withdraw`, `handoff`, `show`, `list`).

///|
fn parse_ledger_discovery_id(
  option : String,
  text : String,
) -> @app.WireDiscoveryId raise UsageError {
  @app.WireDiscoveryId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_title(
  option : String,
  text : String,
) -> @app.WireDiscoveryTitle raise UsageError {
  @app.WireDiscoveryTitle(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_producer(
  option : String,
  text : String,
) -> @app.WireProducerRef raise UsageError {
  @app.WireProducerRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_source(
  option : String,
  text : String,
) -> @app.WireSourceRef raise UsageError {
  @app.WireSourceRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_rationale(
  option : String,
  text : String,
) -> @app.WireRationale raise UsageError {
  @app.WireRationale(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_digest(
  option : String,
  text : String,
) -> @app.WireSourceDigest raise UsageError {
  @app.WireSourceDigest(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_uri(
  option : String,
  text : String,
) -> @app.WirePortableIntentUri raise UsageError {
  @app.WirePortableIntentUri(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_evidence(
  option : String,
  text : String,
) -> @app.WireEvidenceRef raise UsageError {
  @app.WireEvidenceRef(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_status(
  option : String,
  text : String,
) -> @app.WireRevisionStatus raise UsageError {
  match text.to_lower() {
    "draft" => Draft
    "ready" => Ready
    _ => raise InvalidValue(option, text, "use draft or ready")
  }
}

///|
fn parse_ledger_revision_number(
  option : String,
  text : String,
) -> @app.WireRevisionNumber raise UsageError {
  let rule = "revision number must be a whole number >= 1"
  guard text.length() > 0 &&
    text.length() <= 9 &&
    text.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, text, rule)
  }
  let mut n = 0
  for c in text {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  @app.WireRevisionNumber(n) catch {
    _ => raise InvalidValue(option, text, rule)
  }
}

///|
fn parse_ledger_discover(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut project : String? = None
  let mut title : @app.WireDiscoveryTitle? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source_ref : @app.WireSourceRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--title" => title = Some(parse_ledger_title(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source_ref = Some(parse_ledger_source(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if discovery_id is None =>
        discovery_id = Some(parse_ledger_discovery_id("DISCOVERY_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard discovery_id is Some(id) else { raise MissingArgument("DISCOVERY_ID") }
  guard title is Some(t) else { raise MissingArgument("--title") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard source_ref is Some(s) else { raise MissingArgument("--source") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerDiscover({
    discovery_id: id,
    project,
    title: t,
    producer: p,
    source_ref: s,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_revise(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut project : String? = None
  let mut workspace : String? = None
  let mut source_ref : @app.WireSourceRef? = None
  let mut source_digest : @app.WireSourceDigest? = None
  let mut intent_uri : @app.WirePortableIntentUri? = None
  let mut status : @app.WireRevisionStatus? = None
  let mut producer : @app.WireProducerRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--source" =>
        source_ref = Some(parse_ledger_source(arg, r.value(arg, inline)))
      "--source-digest" =>
        source_digest = Some(parse_ledger_digest(arg, r.value(arg, inline)))
      "--intent-uri" =>
        intent_uri = Some(parse_ledger_uri(arg, r.value(arg, inline)))
      "--status" =>
        status = Some(parse_ledger_status(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if discovery_id is None =>
        discovery_id = Some(parse_ledger_discovery_id("DISCOVERY_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard discovery_id is Some(id) else { raise MissingArgument("DISCOVERY_ID") }
  guard source_ref is Some(s) else { raise MissingArgument("--source") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerRevise({
    discovery_id: id,
    project,
    workspace,
    source_ref: s,
    source_digest,
    intent_uri,
    status,
    producer: p,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_disposition(
  args : ArrayView[String],
  withdraw~ : Bool,
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut project : String? = None
  let mut producer : @app.WireProducerRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if discovery_id is None =>
        discovery_id = Some(parse_ledger_discovery_id("DISCOVERY_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard discovery_id is Some(id) else { raise MissingArgument("DISCOVERY_ID") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  let req : LedgerDispositionRequest = {
    discovery_id: id,
    project,
    producer: p,
    rationale: rat,
    instance: { instance, format, },
  }
  if withdraw {
    LedgerWithdraw(req)
  } else {
    LedgerDefer(req)
  }
}

///|
fn parse_ledger_handoff(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut project : String? = None
  let mut workspace : String? = None
  let mut revision : @app.WireRevisionNumber? = None
  let mut expected_source_digest : @app.WireSourceDigest? = None
  let evidence_refs : Array[@app.WireEvidenceRef] = []
  let mut producer : @app.WireProducerRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--revision" =>
        revision = Some(parse_ledger_revision_number(arg, r.value(arg, inline)))
      "--expected-source-digest" =>
        expected_source_digest = Some(
          parse_ledger_digest(arg, r.value(arg, inline)),
        )
      "--evidence" =>
        evidence_refs.push(parse_ledger_evidence(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if discovery_id is None =>
        discovery_id = Some(parse_ledger_discovery_id("DISCOVERY_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard discovery_id is Some(id) else { raise MissingArgument("DISCOVERY_ID") }
  guard revision is Some(rev) else { raise MissingArgument("--revision") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerHandoff({
    discovery_id: id,
    project,
    workspace,
    revision: rev,
    expected_source_digest,
    evidence_refs: ReadOnlyArray::from_array(evidence_refs),
    producer: p,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_show(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut project : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if discovery_id is None =>
        discovery_id = Some(parse_ledger_discovery_id("DISCOVERY_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard discovery_id is Some(id) else { raise MissingArgument("DISCOVERY_ID") }
  LedgerShow({ discovery_id: id, project, instance: { instance, format, }, })
}

///|
fn parse_ledger_list(args : ArrayView[String]) -> Request raise UsageError {
  let (project, instance) = parse_single_argument(args)
  LedgerList(project, instance)
}

///|
fn parse_ledger_check(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerCheck({ project, instance: { instance, format, }, })
}

///|
fn default_repair_producer() -> @app.WireProducerRef {
  @app.WireProducerRef("user") catch {
    _ => abort("user is a valid producer ref")
  }
}

///|
fn default_repair_reason_wire() -> @app.WireRationale {
  @app.WireRationale("Damaged private ledger record") catch {
    _ => abort("default repair rationale is valid")
  }
}

///|
fn parse_positive_int32(
  option : String,
  raw : String,
  full : String,
) -> Int32 raise UsageError {
  let rule = "must be a whole number >= 1"
  guard raw.length() > 0 &&
    raw.length() <= 9 &&
    raw.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, full, rule)
  }
  let mut n = 0
  for c in raw {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  guard n >= 1 else { raise InvalidValue(option, full, rule) }
  n
}

///|
fn parse_positive_position(
  option : String,
  raw : String,
  full : String,
) -> @app.WireStreamPosition raise UsageError {
  let rule = "position must be a whole number >= 1"
  guard raw.length() > 0 &&
    raw.length() <= 18 &&
    raw.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, full, rule)
  }
  let mut n : Int64 = 0L
  for c in raw {
    n = n * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  guard n >= 1L else { raise InvalidValue(option, full, rule) }
  @app.WireStreamPosition(n) catch {
    _ => raise InvalidValue(option, full, rule)
  }
}

///|
/// Parses a per-record repair choice option of the form `<TARGET>=<ACTION>`:
/// - Target: `<file>:<line>` (stream line), `<file>@<pos>` (missing position),
///   or `<file>` (whole file such as `manifest.json` or `publication_receipts.json`)
/// - Action: `restore`, `set-aside`, `set-discovery-aside`, `keep:<line>`,
///   `remove-line`, `correct-line`, `rebuild`, `leave`, `force-restore`,
///   `force-set-aside`, `force-set-discovery-aside`.
fn parse_ledger_repair_choice(
  option : String,
  text : String,
  default_reason : @app.WireRationale,
) -> @app.WireRepairSelection raise UsageError {
  guard split_once_char(text, '=') is Some((target_raw, action_raw)) else {
    raise InvalidValue(
      option, text, "expected <target>=<action>, e.g. g_links.jsonl:12=set-aside",
    )
  }
  let target_str = target_raw.trim().to_owned()
  let action_str = action_raw.trim().to_owned()
  guard !target_str.is_empty() else {
    raise InvalidValue(option, text, "target before '=' must not be empty")
  }
  let target : @app.WireRepairTarget = match split_last_char(target_str, ':') {
    Some((file, line_s)) => {
      guard !file.is_empty() else {
        raise InvalidValue(
          option, text, "file name before ':' must not be empty",
        )
      }
      let line = parse_positive_int32(option, line_s, text)
      StreamLine(file~, line~)
    }
    None =>
      match split_last_char(target_str, '@') {
        Some((file, pos_s)) => {
          guard !file.is_empty() else {
            raise InvalidValue(
              option, text, "file name before '@' must not be empty",
            )
          }
          let position = parse_positive_position(option, pos_s, text)
          MissingPosition(file~, position~)
        }
        None => LedgerFile(file=target_str)
      }
  }
  let lower = action_str.to_lower()
  let (decision, treat_newer_as_damaged) : (@app.WireRepairDecision, Bool) = match
    lower {
    "restore" => (Restore, false)
    "force-restore" => (Restore, true)
    "set-aside" => (SetAside(reason=default_reason), false)
    "force-set-aside" => (SetAside(reason=default_reason), true)
    "set-discovery-aside" => (SetDiscoveryAside(reason=default_reason), false)
    "force-set-discovery-aside" =>
      (SetDiscoveryAside(reason=default_reason), true)
    "remove-line" => (RemoveLine, false)
    "correct-line" => (CorrectLine, false)
    "rebuild" => (Rebuild, false)
    "leave" => (LeaveUnchanged, false)
    _ if lower.has_prefix("keep:") => {
      let chars = lower.to_array()
      let line_s = String::from_array(chars[5:])
      let line = parse_positive_int32(option, line_s, text)
      (KeepLine(line~), false)
    }
    _ =>
      raise InvalidValue(
        option,
        text,
        "unknown repair choice action '\{action_str}'; use restore, set-aside, set-discovery-aside, keep:<line>, remove-line, correct-line, rebuild, leave, force-restore, force-set-aside, or force-set-discovery-aside",
      )
  }
  { target, decision, treat_newer_as_damaged, }
}

///|
fn parse_ledger_repair_id(
  option : String,
  text : String,
) -> @app.WireRepairId raise UsageError {
  @app.WireRepairId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_repair_preview(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let raw_choices : Array[String] = []
  let mut producer : @app.WireProducerRef = default_repair_producer()
  let mut default_reason : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--choice" => raw_choices.push(r.value(arg, inline))
      "--producer" =>
        producer = parse_ledger_producer(arg, r.value(arg, inline))
      "--reason" =>
        default_reason = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let effective_reason = default_reason.unwrap_or(default_repair_reason_wire())
  let choices : Array[@app.WireRepairSelection] = []
  for spec in raw_choices {
    choices.push(parse_ledger_repair_choice("--choice", spec, effective_reason))
  }
  LedgerRepairPreview({
    project,
    workspace,
    choices: ReadOnlyArray::from_array(choices),
    choice_specs: ReadOnlyArray::from_array(raw_choices),
    producer,
    default_reason,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_repair_confirm(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let raw_choices : Array[String] = []
  let mut expected_digest : @app.WirePreviewDigest? = None
  let mut producer : @app.WireProducerRef = default_repair_producer()
  let mut default_reason : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--digest" =>
        expected_digest = Some(
          parse_ledger_preview_digest(arg, r.value(arg, inline)),
        )
      "--choice" => raw_choices.push(r.value(arg, inline))
      "--producer" =>
        producer = parse_ledger_producer(arg, r.value(arg, inline))
      "--reason" =>
        default_reason = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard expected_digest is Some(dig) else { raise MissingArgument("--digest") }
  let effective_reason = default_reason.unwrap_or(default_repair_reason_wire())
  let choices : Array[@app.WireRepairSelection] = []
  for spec in raw_choices {
    choices.push(parse_ledger_repair_choice("--choice", spec, effective_reason))
  }
  LedgerRepairConfirm({
    project,
    workspace,
    choices: ReadOnlyArray::from_array(choices),
    expected_digest: dig,
    producer,
    default_reason,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_repair_undo(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut repair_id : @app.WireRepairId? = None
  let mut project : String? = None
  let mut producer : @app.WireProducerRef = default_repair_producer()
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--producer" =>
        producer = parse_ledger_producer(arg, r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if repair_id is None =>
        repair_id = Some(parse_ledger_repair_id("REPAIR_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard repair_id is Some(rid) else { raise MissingArgument("REPAIR_ID") }
  LedgerRepairUndo({
    repair_id: rid,
    project,
    producer,
    instance: { instance, format, },
  })
}

///|
fn default_source_authority() -> @app.WireSourceAuthorityId {
  @app.WireSourceAuthorityId("mission-control") catch {
    _ => abort("mission-control is valid source authority")
  }
}

///|
fn default_source_revision() -> @app.WireSourceRevision {
  @app.WireSourceRevision("local") catch {
    _ => abort("local is valid source revision")
  }
}

///|
fn parse_ledger_effort_id(
  option : String,
  text : String,
) -> @app.WireEffortId raise UsageError {
  @app.WireEffortId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
/// Reads a kind of effort. The command does not read the dictionary of the
/// project, so it sends another name or an IRI as it is and the server resolves
/// it.
fn parse_ledger_effort_kind(
  option : String,
  text : String,
) -> @app.WireEffortKind raise UsageError {
  let text = text.trim().to_owned()
  match text.to_lower() {
    "epic" => Epic
    "sprint" => Sprint
    "spree" => Spree
    "feature-push" | "feature_push" | "featurepush" => FeaturePush
    "campaign" => Campaign
    "workstream" => Workstream
    _ =>
      @app.WireEffortKind::of_text(text) catch {
        err => raise InvalidValue(option, text, err.message())
      }
  }
}

///|
fn parse_ledger_link_id(
  option : String,
  text : String,
) -> @app.WireLinkId raise UsageError {
  @app.WireLinkId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_fact_id(
  option : String,
  text : String,
) -> @app.WireFactId raise UsageError {
  @app.WireFactId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_source_authority(
  option : String,
  text : String,
) -> @app.WireSourceAuthorityId raise UsageError {
  @app.WireSourceAuthorityId(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_source_revision(
  option : String,
  text : String,
) -> @app.WireSourceRevision raise UsageError {
  @app.WireSourceRevision(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_project_id_opt(
  option : String,
  text : String,
) -> @app.ProjectId raise UsageError {
  @app.ProjectId(text) catch {
    _ => raise InvalidValue(option, text, "must be a valid project URN")
  }
}

///|
fn parse_ledger_relation(
  option : String,
  text : String,
) -> @app.WireLinkRelation raise UsageError {
  match text.to_lower() {
    "contributes-to" | "contributes_to" | "contributesto" => ContributesTo
    "delivers-revision" | "delivers_revision" | "deliversrevision" =>
      DeliversRevision
    "executes-for" | "executes_for" | "executesfor" => ExecutesFor
    "produces-artifact" | "produces_artifact" | "producesartifact" =>
      ProducesArtifact
    "feedback-from" | "feedback_from" | "feedbackfrom" => FeedbackFrom
    "corrects" => Corrects
    _ =>
      raise InvalidValue(
        option, text, "use contributes-to, delivers-revision, executes-for, produces-artifact, feedback-from, or corrects",
      )
  }
}

///|
fn parse_ledger_pr_number(
  option : String,
  text : String,
) -> @app.WirePullRequestNumber raise UsageError {
  let rule = "PR number must be a whole number >= 1"
  guard text.length() > 0 &&
    text.length() <= 9 &&
    text.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, text, rule)
  }
  let mut n = 0
  for c in text {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  @app.WirePullRequestNumber(n) catch {
    _ => raise InvalidValue(option, text, rule)
  }
}

///|
fn split_once_char(text : String, delim : Char) -> (String, String)? {
  let chars = text.to_array()
  for i, ch in chars {
    if ch == delim {
      let left = String::from_array(chars[:i])
      let right = String::from_array(chars[i + 1:])
      return Some((left, right))
    }
  }
  None
}

///|
fn split_last_char(text : String, delim : Char) -> (String, String)? {
  let chars = text.to_array()
  let mut idx = -1
  for i, ch in chars {
    if ch == delim {
      idx = i
    }
  }
  if idx < 0 {
    return None
  }
  let left = String::from_array(chars[:idx])
  let right = String::from_array(chars[idx + 1:])
  Some((left, right))
}

///|
/// Parses a qualified ledger entity specification:
/// - `effort:<kind>:<id>`, where the last colon divides the kind and the
///   identifier, because the IRI of a kind has colons
/// - `discovery:<id>@r<n>`
/// - `work:<key>`
/// - `run:<run_id>`
/// - `pr:<forge>/<owner>/<repo>#<n>`
/// - `release:<forge>/<owner>/<repo>@<tag>`
/// - `artifact:<source>:<source_ref>`
/// - `milestone:<id>`
pub fn parse_ledger_entity_spec(
  option : String,
  text : String,
) -> LedgerEntitySpec raise UsageError {
  guard split_once_char(text, ':') is Some((prefix, rest)) else {
    raise InvalidValue(
      option, text, "expected effort:<kind>:<id>, discovery:<id>@r<n>, work:<key>, run:<id>, pr:<forge>/<owner>/<repo>#<n>, release:<forge>/<owner>/<repo>@<tag>, artifact:<source>:<ref>, or milestone:<id>",
    )
  }
  match prefix.to_lower() {
    "effort" => {
      guard split_last_char(rest, ':') is Some((kind_s, id_s)) else {
        raise InvalidValue(option, text, "expected effort:<kind>:<id>")
      }
      let effort_kind = parse_ledger_effort_kind(option, kind_s)
      let effort_id = parse_ledger_effort_id(option, id_s)
      Effort(effort_id~, effort_kind~)
    }
    "discovery" => {
      guard split_last_char(rest, '@') is Some((id_s, rev_s)) else {
        raise InvalidValue(option, text, "expected discovery:<id>@r<n>")
      }
      let rev_digits = if rev_s.has_prefix("r") || rev_s.has_prefix("R") {
        let arr = rev_s.to_array()
        String::from_array(arr[1:])
      } else {
        rev_s
      }
      let discovery_id = parse_ledger_discovery_id(option, id_s)
      let revision = parse_ledger_revision_number(option, rev_digits)
      DiscoveryRevision(discovery_id~, revision~)
    }
    "work" => {
      let work_item_id = @app.WireWorkItemKey(rest) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      WorkItem(work_item_id~)
    }
    "run" => {
      let run_id = @app.LiveRunId(rest) catch {
        _ => raise InvalidValue(option, text, "invalid live run id")
      }
      LiveRun(run_id~)
    }
    "pr" => {
      guard split_last_char(rest, '#') is Some((host_repo, num_s)) else {
        raise InvalidValue(
          option, text, "expected pr:<forge>/<owner>/<repo>#<number>",
        )
      }
      guard split_once_char(host_repo, '/') is Some((forge_s, repo_s)) else {
        raise InvalidValue(
          option, text, "expected pr:<forge>/<owner>/<repo>#<number>",
        )
      }
      let forge = @app.WireForgeHost(forge_s) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      let repository = @app.WireRepositorySlug(repo_s) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      let number = parse_ledger_pr_number(option, num_s)
      PullRequest(forge~, repository~, number~)
    }
    "release" => {
      guard split_last_char(rest, '@') is Some((host_repo, tag_s)) else {
        raise InvalidValue(
          option, text, "expected release:<forge>/<owner>/<repo>@<tag>",
        )
      }
      guard split_once_char(host_repo, '/') is Some((forge_s, repo_s)) else {
        raise InvalidValue(
          option, text, "expected release:<forge>/<owner>/<repo>@<tag>",
        )
      }
      let forge = @app.WireForgeHost(forge_s) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      let repository = @app.WireRepositorySlug(repo_s) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      let tag = @app.WireReleaseTag(tag_s) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      Release(forge~, repository~, tag~)
    }
    "artifact" => {
      // Support `artifact:<source>::<ref>` when `<source>` itself contains `:`
      // (such as `forge:github.com/acme/search-lib`), falling back to single `:`.
      let chars = rest.to_array()
      let mut double_colon = -1
      for i in 0..<(chars.length() - 1) {
        if chars[i] == ':' && chars[i + 1] == ':' {
          double_colon = i
          break
        }
      }
      let (src_s, ref_s) = if double_colon >= 0 {
        (
          String::from_array(chars[:double_colon]),
          String::from_array(chars[double_colon + 2:]),
        )
      } else {
        guard split_once_char(rest, ':') is Some(pair) else {
          raise InvalidValue(
            option, text, "expected artifact:<source>:<ref> or artifact:<source>::<ref>",
          )
        }
        pair
      }
      let source = parse_ledger_source_authority(option, src_s)
      let source_ref = parse_ledger_source(option, ref_s)
      Artifact(source~, source_ref~)
    }
    "milestone" => {
      let milestone_id = @app.WireMilestoneId(rest) catch {
        err => raise InvalidValue(option, text, err.message())
      }
      Milestone(milestone_id~)
    }
    _ =>
      raise InvalidValue(
        option,
        text,
        "unknown entity prefix '\{prefix}'; use effort, discovery, work, run, pr, release, artifact, or milestone",
      )
  }
}

///|
fn parse_ledger_effort(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut effort_id : @app.WireEffortId? = None
  let mut project : String? = None
  let mut effort_kind : @app.WireEffortKind? = None
  let mut title : @app.WireDiscoveryTitle? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source : @app.WireSourceAuthorityId = default_source_authority()
  let mut source_revision : @app.WireSourceRevision = default_source_revision()
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--effort-kind" =>
        effort_kind = Some(parse_ledger_effort_kind(arg, r.value(arg, inline)))
      "--title" => title = Some(parse_ledger_title(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source = parse_ledger_source_authority(arg, r.value(arg, inline))
      "--source-revision" =>
        source_revision = parse_ledger_source_revision(
          arg,
          r.value(arg, inline),
        )
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if effort_id is None =>
        effort_id = Some(parse_ledger_effort_id("EFFORT_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard effort_id is Some(eid) else { raise MissingArgument("EFFORT_ID") }
  guard effort_kind is Some(ek) else { raise MissingArgument("--effort-kind") }
  guard title is Some(t) else { raise MissingArgument("--title") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerEffort({
    effort_id: eid,
    project,
    effort_kind: ek,
    title: t,
    producer: p,
    source,
    source_revision,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_link(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut link_id : @app.WireLinkId? = None
  let mut project : String? = None
  let mut from_entity : LedgerEntitySpec? = None
  let mut from_project : @app.ProjectId? = None
  let mut to_entity : LedgerEntitySpec? = None
  let mut to_project : @app.ProjectId? = None
  let mut relation : @app.WireLinkRelation? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source : @app.WireSourceAuthorityId = default_source_authority()
  let mut source_revision : @app.WireSourceRevision = default_source_revision()
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--from" =>
        from_entity = Some(parse_ledger_entity_spec(arg, r.value(arg, inline)))
      "--from-project" =>
        from_project = Some(
          parse_ledger_project_id_opt(arg, r.value(arg, inline)),
        )
      "--to" =>
        to_entity = Some(parse_ledger_entity_spec(arg, r.value(arg, inline)))
      "--to-project" =>
        to_project = Some(
          parse_ledger_project_id_opt(arg, r.value(arg, inline)),
        )
      "--relation" =>
        relation = Some(parse_ledger_relation(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source = parse_ledger_source_authority(arg, r.value(arg, inline))
      "--source-revision" =>
        source_revision = parse_ledger_source_revision(
          arg,
          r.value(arg, inline),
        )
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if link_id is None =>
        link_id = Some(parse_ledger_link_id("LINK_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard link_id is Some(lid) else { raise MissingArgument("LINK_ID") }
  guard from_entity is Some(f) else { raise MissingArgument("--from") }
  guard to_entity is Some(t) else { raise MissingArgument("--to") }
  guard relation is Some(rel) else { raise MissingArgument("--relation") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerLink({
    link_id: lid,
    project,
    from_entity: f,
    from_project,
    to_entity: t,
    to_project,
    relation: rel,
    producer: p,
    source,
    source_revision,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_unlink(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut link_id : @app.WireLinkId? = None
  let mut project : String? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source : @app.WireSourceAuthorityId = default_source_authority()
  let mut source_revision : @app.WireSourceRevision = default_source_revision()
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source = parse_ledger_source_authority(arg, r.value(arg, inline))
      "--source-revision" =>
        source_revision = parse_ledger_source_revision(
          arg,
          r.value(arg, inline),
        )
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if link_id is None =>
        link_id = Some(parse_ledger_link_id("LINK_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard link_id is Some(lid) else { raise MissingArgument("LINK_ID") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerUnlink({
    link_id: lid,
    project,
    producer: p,
    source,
    source_revision,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_observe(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut obs_mode : String? = None
  let mut pr_spec : LedgerEntitySpec? = None
  let mut release_spec : LedgerEntitySpec? = None
  let mut delivered_spec : LedgerEntitySpec? = None
  let mut subject_spec : LedgerEntitySpec? = None
  let mut subject_project : @app.ProjectId? = None
  let mut run_id : @app.LiveRunId? = None
  let mut state_raw : String? = None
  let mut status_raw : String? = None
  let mut authoritative = true
  let mut origin_discovery : @app.WireDiscoveryId? = None
  let mut origin_revision : @app.WireRevisionNumber? = None
  let mut followup_discovery : @app.WireDiscoveryId? = None
  let mut summary : @app.WireRationale? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source : @app.WireSourceAuthorityId = default_source_authority()
  let mut source_revision : @app.WireSourceRevision = default_source_revision()
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--observation" => obs_mode = Some(r.value(arg, inline).to_lower())
      "--pr" =>
        pr_spec = Some(parse_ledger_entity_spec(arg, r.value(arg, inline)))
      "--release" =>
        release_spec = Some(parse_ledger_entity_spec(arg, r.value(arg, inline)))
      "--delivered" =>
        delivered_spec = Some(
          parse_ledger_entity_spec(arg, r.value(arg, inline)),
        )
      "--subject" =>
        subject_spec = Some(parse_ledger_entity_spec(arg, r.value(arg, inline)))
      "--subject-project" =>
        subject_project = Some(
          parse_ledger_project_id_opt(arg, r.value(arg, inline)),
        )
      "--run" => {
        let raw = r.value(arg, inline)
        run_id = Some(
          @app.LiveRunId(raw) catch {
            _ => raise InvalidValue(arg, raw, "invalid live run id")
          },
        )
      }
      "--state" => state_raw = Some(r.value(arg, inline).to_lower())
      "--status" => status_raw = Some(r.value(arg, inline).to_lower())
      "--authoritative" => {
        if inline is Some(val) {
          raise UnexpectedArgument("\{arg}=\{val}")
        }
        authoritative = true
      }
      "--claim" => {
        if inline is Some(val) {
          raise UnexpectedArgument("\{arg}=\{val}")
        }
        authoritative = false
      }
      "--origin-discovery" =>
        origin_discovery = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--origin-revision" =>
        origin_revision = Some(
          parse_ledger_revision_number(arg, r.value(arg, inline)),
        )
      "--followup-discovery" =>
        followup_discovery = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--summary" =>
        summary = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source = parse_ledger_source_authority(arg, r.value(arg, inline))
      "--source-revision" =>
        source_revision = parse_ledger_source_revision(
          arg,
          r.value(arg, inline),
        )
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard obs_mode is Some(mode) else { raise MissingArgument("--observation") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  let observation : LedgerObservationSpec = match mode {
    "pr" => {
      guard pr_spec is Some(pr) else { raise MissingArgument("--pr") }
      guard pr is PullRequest(forge~, repository~, number~) else {
        raise InvalidValue(
          "--pr", "non-pr", "expected pr:<forge>/<owner>/<repo>#<n>",
        )
      }
      guard state_raw is Some(st_s) else { raise MissingArgument("--state") }
      let st : @app.WirePullRequestObservedState = match st_s {
        "open" => Open
        "merged" => Merged
        "closed-unmerged" | "closed_unmerged" => ClosedUnmerged
        _ =>
          raise InvalidValue(
            "--state", st_s, "use open, merged, or closed-unmerged",
          )
      }
      PullRequestState(forge~, repository~, number~, state=st, authoritative~)
    }
    "run" => {
      guard run_id is Some(rid) else { raise MissingArgument("--run") }
      guard state_raw is Some(st_s) else { raise MissingArgument("--state") }
      let outcome : @app.WireRunObservedOutcome = match st_s {
        "running" => Running
        "succeeded" => Succeeded
        "failed" => Failed
        "cancelled" => Cancelled
        "unknown" => Unknown
        _ =>
          raise InvalidValue(
            "--state", st_s, "use running, succeeded, failed, cancelled, or unknown",
          )
      }
      RunOutcome(run_id=rid, outcome~)
    }
    "release" => {
      guard release_spec is Some(rel) else {
        raise MissingArgument("--release")
      }
      guard rel is Release(forge~, repository~, tag~) else {
        raise InvalidValue(
          "--release", "non-release", "expected release:<forge>/<owner>/<repo>@<tag>",
        )
      }
      let delivered_revision : (@app.WireDiscoveryId, @app.WireRevisionNumber)? = match
        delivered_spec {
        None => None
        Some(DiscoveryRevision(discovery_id~, revision~)) =>
          Some((discovery_id, revision))
        Some(_) =>
          raise InvalidValue(
            "--delivered", "non-discovery-revision", "expected discovery:<id>@r<n>",
          )
      }
      ReleasePublished(forge~, repository~, tag~, delivered_revision~)
    }
    "outcome" => {
      guard subject_spec is Some(sub) else {
        raise MissingArgument("--subject")
      }
      guard status_raw is Some(st_s) else { raise MissingArgument("--status") }
      let status : @app.WireGoalOutcomeStatus = match st_s {
        "unknown" => Unknown
        "achieved" => Achieved
        "partially-achieved" | "partially_achieved" => PartiallyAchieved
        "not-achieved" | "not_achieved" => NotAchieved
        _ =>
          raise InvalidValue(
            "--status", st_s, "use unknown, achieved, partially-achieved, or not-achieved",
          )
      }
      guard summary is Some(sum) else { raise MissingArgument("--summary") }
      OutcomeAssessed(subject=sub, status~, summary=sum)
    }
    "feedback" => {
      guard release_spec is Some(rel) else {
        raise MissingArgument("--release")
      }
      guard rel is Release(forge~, repository~, tag~) else {
        raise InvalidValue(
          "--release", "non-release", "expected release:<forge>/<owner>/<repo>@<tag>",
        )
      }
      guard origin_discovery is Some(od) else {
        raise MissingArgument("--origin-discovery")
      }
      guard origin_revision is Some(orv) else {
        raise MissingArgument("--origin-revision")
      }
      guard followup_discovery is Some(fd) else {
        raise MissingArgument("--followup-discovery")
      }
      guard summary is Some(sum) else { raise MissingArgument("--summary") }
      ReleaseFeedback(
        forge~,
        repository~,
        tag~,
        origin_discovery=od,
        origin_revision=orv,
        followup_discovery=fd,
        summary=sum,
      )
    }
    other =>
      raise InvalidValue(
        "--observation", other, "use pr, run, release, outcome, or feedback",
      )
  }
  LedgerObserve({
    project,
    observation,
    subject_project,
    producer: p,
    source,
    source_revision,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_correct(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut corrects_fact : @app.WireFactId? = None
  let mut project : String? = None
  let mut res_mode : String? = None
  let mut auth_fact : @app.WireFactId? = None
  let mut producer : @app.WireProducerRef? = None
  let mut source : @app.WireSourceAuthorityId = default_source_authority()
  let mut source_revision : @app.WireSourceRevision = default_source_revision()
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--resolution" => res_mode = Some(r.value(arg, inline).to_lower())
      "--authoritative-fact" =>
        auth_fact = Some(parse_ledger_fact_id(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--source" =>
        source = parse_ledger_source_authority(arg, r.value(arg, inline))
      "--source-revision" =>
        source_revision = parse_ledger_source_revision(
          arg,
          r.value(arg, inline),
        )
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if corrects_fact is None =>
        corrects_fact = Some(parse_ledger_fact_id("FACT_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard corrects_fact is Some(fid) else { raise MissingArgument("FACT_ID") }
  guard res_mode is Some(mode) else { raise MissingArgument("--resolution") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  let resolution : @app.WireCorrectionResolution = match mode {
    "superseded" => Superseded
    "retracted" => Retracted
    "disputed" => Disputed(authoritative_fact=auth_fact)
    other =>
      raise InvalidValue(
        "--resolution", other, "use superseded, retracted, or disputed",
      )
  }
  LedgerCorrect({
    corrects_fact: fid,
    project,
    resolution,
    producer: p,
    source,
    source_revision,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_links(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--project" => project = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerLinks({ project, effort_id, instance: { instance, format, }, })
}

///|
fn parse_ledger_branch(
  option : String,
  text : String,
) -> @app.WireJournalBranchName raise UsageError {
  @app.WireJournalBranchName(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_preview_digest(
  option : String,
  text : String,
) -> @app.WirePreviewDigest raise UsageError {
  @app.WirePreviewDigest(text) catch {
    err => raise InvalidValue(option, text, err.message())
  }
}

///|
fn parse_ledger_sync_attempts(
  option : String,
  text : String,
) -> @app.WireSyncAttempts raise UsageError {
  let rule = "attempts must be a whole number from 1 to 16"
  guard text.length() > 0 &&
    text.length() <= 2 &&
    text.iter().all(c => c >= '0' && c <= '9') else {
    raise InvalidValue(option, text, rule)
  }
  let mut n = 0
  for c in text {
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  @app.WireSyncAttempts(n) catch {
    _ => raise InvalidValue(option, text, rule)
  }
}

///|
fn resolve_publication_selection(
  scope : String?,
  discoveries : Array[@app.WireDiscoveryId],
  facts : Array[@app.WireFactId],
) -> @app.WirePublicationSelection raise UsageError {
  if !discoveries.is_empty() && !facts.is_empty() {
    raise InvalidValue(
      "--discovery",
      discoveries[0].to_string(),
      "cannot combine --discovery with --fact in one publication selection",
    )
  }
  if scope is Some(s) && (!discoveries.is_empty() || !facts.is_empty()) {
    raise InvalidValue(
      "--scope", s, "cannot combine --scope with --discovery or --fact",
    )
  }
  if !discoveries.is_empty() {
    let wrapped = @app.WireNonEmptyDiscoveryIds(discoveries[:]) catch {
      err => raise InvalidValue("--discovery", "", err.message())
    }
    return Discoveries(discovery_ids=wrapped)
  }
  if !facts.is_empty() {
    let wrapped = @app.WireNonEmptyFactIds(facts[:]) catch {
      err => raise InvalidValue("--fact", "", err.message())
    }
    return Facts(fact_ids=wrapped)
  }
  match scope {
    None | Some("all") => AllEligible
    Some("links") => LinksOnly
    Some(other) => raise InvalidValue("--scope", other, "use all or links")
  }
}

///|
fn parse_ledger_publish_preview(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : String? = None
  let discoveries : Array[@app.WireDiscoveryId] = []
  let facts : Array[@app.WireFactId] = []
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = Some(r.value(arg, inline).to_lower())
      "--discovery" =>
        discoveries.push(parse_ledger_discovery_id(arg, r.value(arg, inline)))
      "--fact" => facts.push(parse_ledger_fact_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let selection = resolve_publication_selection(scope, discoveries, facts)
  LedgerPublishPreview({
    project,
    workspace,
    selection,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_publish_confirm(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut branch = @app.WireJournalBranchName::default_branch()
  let mut expected_digest : @app.WirePreviewDigest? = None
  let mut queue_only = false
  let mut attempts : @app.WireSyncAttempts? = None
  let mut scope : String? = None
  let discoveries : Array[@app.WireDiscoveryId] = []
  let facts : Array[@app.WireFactId] = []
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--branch" => branch = parse_ledger_branch(arg, r.value(arg, inline))
      "--digest" =>
        expected_digest = Some(
          parse_ledger_preview_digest(arg, r.value(arg, inline)),
        )
      "--queue-only" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        queue_only = true
      }
      "--attempts" =>
        attempts = Some(parse_ledger_sync_attempts(arg, r.value(arg, inline)))
      "--scope" => scope = Some(r.value(arg, inline).to_lower())
      "--discovery" =>
        discoveries.push(parse_ledger_discovery_id(arg, r.value(arg, inline)))
      "--fact" => facts.push(parse_ledger_fact_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard expected_digest is Some(dig) else { raise MissingArgument("--digest") }
  let selection = resolve_publication_selection(scope, discoveries, facts)
  LedgerPublishConfirm({
    project,
    workspace,
    branch,
    selection,
    expected_digest: dig,
    queue_only,
    attempts,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_publish_sync(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut attempts : @app.WireSyncAttempts? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--attempts" =>
        attempts = Some(parse_ledger_sync_attempts(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerPublishSync({
    project,
    workspace,
    attempts,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_publish_status(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerPublishStatus({ project, workspace, instance: { instance, format, }, })
}

///|
fn parse_ledger_report_scope(
  option : String,
  text : String,
) -> @app.WireReportScope raise UsageError {
  match text.to_lower() {
    "private" => Private
    "published" => Published
    _ => raise InvalidValue(option, text, "use private or published")
  }
}

///|
fn parse_ledger_report_handoffs(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerReportHandoffs({
    project,
    workspace,
    scope,
    discovery_id,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_report_progress(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut effort_id : @app.WireEffortId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerReportProgress({
    project,
    workspace,
    scope,
    effort_id,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_report_outcomes(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut release : @app.WireReleaseFilter? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--release" => {
        let raw = r.value(arg, inline)
        let parsed = @app.WireReleaseFilter(raw) catch {
          err => raise InvalidValue(arg, raw, err.message())
        }
        release = Some(parsed)
      }
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerReportOutcomes({
    project,
    workspace,
    scope,
    release,
    effort_id,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_report_history(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerReportHistory({
    project,
    workspace,
    scope,
    discovery_id,
    effort_id,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_report_rebuild_index(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  LedgerReportRebuildIndex({
    project,
    workspace,
    scope,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_disposition(
  flag : String,
  raw : String,
) -> @app.WireDisposition raise UsageError {
  match raw.trim().to_lower() {
    "delivered" => Delivered
    "withdrawn" => Withdrawn
    "deferred" => Deferred
    "cancelled" => Cancelled
    "superseded" => Superseded
    _ =>
      raise InvalidValue(
        flag, raw, "use delivered, withdrawn, deferred, cancelled, or superseded",
      )
  }
}

///|
fn parse_ledger_detail_class(
  flag : String,
  raw : String,
) -> @app.WireRetentionDetailClass raise UsageError {
  match raw.trim().to_lower() {
    "summary-only" | "summaryonly" => SummaryOnly
    "local-attempt-detail" | "localattemptdetail" => LocalAttemptDetail
    "local-detail-mirror" | "localdetailmirror" => LocalDetailMirror
    _ =>
      raise InvalidValue(
        flag, raw, "use summary-only, local-attempt-detail, or local-detail-mirror",
      )
  }
}

///|
fn parse_ledger_archive_id(
  flag : String,
  raw : String,
) -> @app.WireArchiveId raise UsageError {
  @app.WireArchiveId(raw) catch {
    err => raise InvalidValue(flag, raw, err.message())
  }
}

///|
fn parse_ledger_hold_id(
  flag : String,
  raw : String,
) -> @app.WireRetentionHoldId raise UsageError {
  @app.WireRetentionHoldId(raw) catch {
    err => raise InvalidValue(flag, raw, err.message())
  }
}

///|
fn parse_ledger_archive_complete(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut disposition : @app.WireDisposition? = None
  let mut producer : @app.WireProducerRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--disposition" =>
        disposition = Some(
          parse_ledger_archive_disposition(arg, r.value(arg, inline)),
        )
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let subject : @app.WireRetentionSubject = match (discovery_id, effort_id) {
    (Some(d), None) => Discovery(discovery_id=d)
    (None, Some(e)) => Effort(effort_id=e)
    (Some(_), Some(_)) => raise Conflict("--discovery", "--effort")
    (None, None) => raise MissingArgument("--discovery or --effort")
  }
  guard disposition is Some(disp) else {
    raise MissingArgument("--disposition")
  }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerArchiveComplete({
    project,
    subject,
    disposition: disp,
    producer: p,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_hold_action_opt(raw : String) -> @app.WireRetentionHoldAction? {
  match raw.trim().to_lower() {
    "place" | "add" => Some(Place)
    "release" | "remove" => Some(Release)
    _ => None
  }
}

///|
fn parse_ledger_archive_hold(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut action : @app.WireRetentionHoldAction? = None
  let mut hold_id : @app.WireRetentionHoldId? = None
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut producer : @app.WireProducerRef? = None
  let mut rationale : @app.WireRationale? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--action" => {
        let raw = r.value(arg, inline)
        action = match parse_hold_action_opt(raw) {
          Some(act) => Some(act)
          None => raise InvalidValue(arg, raw, "use place or release")
        }
      }
      "--hold-id" =>
        hold_id = Some(parse_ledger_hold_id(arg, r.value(arg, inline)))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--producer" =>
        producer = Some(parse_ledger_producer(arg, r.value(arg, inline)))
      "--rationale" =>
        rationale = Some(parse_ledger_rationale(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if action is None && parse_hold_action_opt(arg) is Some(act) =>
        action = Some(act)
      _ if hold_id is None =>
        hold_id = Some(parse_ledger_hold_id("HOLD_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let subject : @app.WireRetentionSubject = match (discovery_id, effort_id) {
    (Some(d), None) => Discovery(discovery_id=d)
    (None, Some(e)) => Effort(effort_id=e)
    (Some(_), Some(_)) => raise Conflict("--discovery", "--effort")
    (None, None) => raise MissingArgument("--discovery or --effort")
  }
  guard action is Some(act) else { raise MissingArgument("--action") }
  guard hold_id is Some(hid) else { raise MissingArgument("--hold-id") }
  guard producer is Some(p) else { raise MissingArgument("--producer") }
  guard rationale is Some(rat) else { raise MissingArgument("--rationale") }
  LedgerArchiveHold({
    project,
    action: act,
    hold_id: hid,
    subject,
    producer: p,
    rationale: rat,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_preview(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut detail_class : @app.WireRetentionDetailClass = SummaryOnly
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--detail-class" =>
        detail_class = parse_ledger_detail_class(arg, r.value(arg, inline))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let subject : @app.WireRetentionSubject? = match (discovery_id, effort_id) {
    (Some(d), None) => Some(Discovery(discovery_id=d))
    (None, Some(e)) => Some(Effort(effort_id=e))
    (Some(_), Some(_)) => raise Conflict("--discovery", "--effort")
    (None, None) => None
  }
  LedgerArchivePreview({
    project,
    workspace,
    scope,
    detail_class,
    subject,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_confirm(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut expected_digest : @app.WirePreviewDigest? = None
  let mut retain_snapshot = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--expected-digest" =>
        expected_digest = Some(
          parse_ledger_preview_digest(arg, r.value(arg, inline)),
        )
      "--retain-snapshot" => retain_snapshot = true
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let subject : @app.WireRetentionSubject = match (discovery_id, effort_id) {
    (Some(d), None) => Discovery(discovery_id=d)
    (None, Some(e)) => Effort(effort_id=e)
    (Some(_), Some(_)) => raise Conflict("--discovery", "--effort")
    (None, None) => raise MissingArgument("--discovery or --effort")
  }
  guard expected_digest is Some(dig) else {
    raise MissingArgument("--expected-digest")
  }
  LedgerArchiveConfirm({
    project,
    workspace,
    scope,
    subject,
    expected_digest: dig,
    retain_snapshot,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_compact(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut scope : @app.WireReportScope = Private
  let mut archive_id : @app.WireArchiveId? = None
  let mut detail_class : @app.WireRetentionDetailClass = LocalAttemptDetail
  let mut expected_digest : @app.WirePreviewDigest? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--scope" => scope = parse_ledger_report_scope(arg, r.value(arg, inline))
      "--archive-id" =>
        archive_id = Some(parse_ledger_archive_id(arg, r.value(arg, inline)))
      "--detail-class" =>
        detail_class = parse_ledger_detail_class(arg, r.value(arg, inline))
      "--expected-digest" =>
        expected_digest = Some(
          parse_ledger_preview_digest(arg, r.value(arg, inline)),
        )
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if archive_id is None =>
        archive_id = Some(parse_ledger_archive_id("ARCHIVE_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard archive_id is Some(aid) else { raise MissingArgument("--archive-id") }
  guard expected_digest is Some(dig) else {
    raise MissingArgument("--expected-digest")
  }
  LedgerArchiveCompact({
    project,
    workspace,
    scope,
    archive_id: aid,
    detail_class,
    expected_digest: dig,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_show(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut archive_id : @app.WireArchiveId? = None
  let mut discovery_id : @app.WireDiscoveryId? = None
  let mut effort_id : @app.WireEffortId? = None
  let mut include_attempts = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--archive-id" =>
        archive_id = Some(parse_ledger_archive_id(arg, r.value(arg, inline)))
      "--discovery" =>
        discovery_id = Some(
          parse_ledger_discovery_id(arg, r.value(arg, inline)),
        )
      "--effort" =>
        effort_id = Some(parse_ledger_effort_id(arg, r.value(arg, inline)))
      "--include-attempts" => include_attempts = true
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if archive_id is None && discovery_id is None && effort_id is None =>
        archive_id = Some(parse_ledger_archive_id("ARCHIVE_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let subject : @app.WireRetentionSubject? = match (discovery_id, effort_id) {
    (Some(d), None) => Some(Discovery(discovery_id=d))
    (None, Some(e)) => Some(Effort(effort_id=e))
    (Some(_), Some(_)) => raise Conflict("--discovery", "--effort")
    (None, None) => None
  }
  LedgerArchiveShow({
    project,
    archive_id,
    subject,
    include_attempts,
    instance: { instance, format, },
  })
}

///|
fn parse_ledger_archive_restore(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut workspace : String? = None
  let mut archive_id : @app.WireArchiveId? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--project" => project = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--archive-id" =>
        archive_id = Some(parse_ledger_archive_id(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if archive_id is None =>
        archive_id = Some(parse_ledger_archive_id("ARCHIVE_ID", arg))
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard archive_id is Some(aid) else { raise MissingArgument("--archive-id") }
  LedgerArchiveRestore({
    project,
    workspace,
    archive_id: aid,
    instance: { instance, format, },
  })
}
