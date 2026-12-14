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
