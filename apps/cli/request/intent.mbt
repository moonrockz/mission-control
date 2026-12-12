// Argument parsers for `mission-control intent` commands (`status`, `adopt`,
// `materialize`, `reconcile`) (design CLI-1).

///|
fn parse_intent_framework(
  option : String,
  value : String,
) -> @app.AdapterId raise UsageError {
  @app.AdapterId::AdapterId(value) catch {
    _ =>
      raise InvalidValue(
        option, value, "use a lowercase framework identifier such as openspec or superpowers",
      )
  }
}

///|
fn parse_intent_resolve(
  option : String,
  value : String,
) -> @app.WireConflictResolution raise UsageError {
  match value {
    "keep-product" => KeepProductScope
    "keep-framework" => KeepFramework
    _ => raise InvalidValue(option, value, "use keep-product or keep-framework")
  }
}

///|
fn parse_intent_status(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut item : String? = None
  let mut workspace : String? = None
  let mut check = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--check" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        check = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if item is None => item = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  IntentStatus({ item, workspace, check, instance: { instance, format, }, })
}

///|
fn parse_intent_adopt(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut framework_path : String? = None
  let mut bundle : String? = None
  let mut framework : @app.AdapterId? = None
  let mut workspace : String? = None
  let mut source_workspace : String? = None
  let mut intent_id : String? = None
  let mut dry_run = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--bundle" => bundle = Some(r.value(arg, inline))
      "--framework" =>
        framework = Some(parse_intent_framework(arg, r.value(arg, inline)))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--source-workspace" => source_workspace = Some(r.value(arg, inline))
      "--intent-id" => intent_id = Some(r.value(arg, inline))
      "--dry-run" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        dry_run = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if framework_path is None => framework_path = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard framework_path is Some(fp) else {
    raise MissingArgument("FRAMEWORK_PATH")
  }
  guard bundle is Some(b) else { raise MissingArgument("--bundle") }
  IntentAdopt({
    framework_path: fp,
    bundle: b,
    framework,
    workspace,
    source_workspace,
    intent_id,
    dry_run,
    instance: { instance, format, },
  })
}

///|
fn parse_intent_materialize(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut product_intent : String? = None
  let mut framework : @app.AdapterId? = None
  let mut slug : String? = None
  let mut workspace : String? = None
  let mut target_workspace : String? = None
  let mut capability : String? = None
  let mut date : String? = None
  let mut dry_run = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--framework" =>
        framework = Some(parse_intent_framework(arg, r.value(arg, inline)))
      "--slug" => slug = Some(r.value(arg, inline))
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--target-workspace" => target_workspace = Some(r.value(arg, inline))
      "--capability" => capability = Some(r.value(arg, inline))
      "--date" => date = Some(r.value(arg, inline))
      "--dry-run" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        dry_run = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if product_intent is None => product_intent = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard product_intent is Some(pi) else {
    raise MissingArgument("PRODUCT_INTENT")
  }
  guard framework is Some(fw) else { raise MissingArgument("--framework") }
  guard slug is Some(s) else { raise MissingArgument("--slug") }
  IntentMaterialize({
    product_intent: pi,
    framework: fw,
    slug: s,
    workspace,
    target_workspace,
    capability,
    date,
    dry_run,
    instance: { instance, format, },
  })
}

///|
fn parse_intent_reconcile(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut product_intent : String? = None
  let mut workspace : String? = None
  let mut resolve : @app.WireConflictResolution? = None
  let mut approve = false
  let mut draft_digest : String? = None
  let mut expected_product_digest : String? = None
  let mut expected_framework_digest : String? = None
  let mut check = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--workspace" => workspace = Some(r.value(arg, inline))
      "--resolve" =>
        resolve = Some(parse_intent_resolve(arg, r.value(arg, inline)))
      "--approve" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        approve = true
      }
      "--draft-digest" => draft_digest = Some(r.value(arg, inline))
      "--expected-product-digest" =>
        expected_product_digest = Some(r.value(arg, inline))
      "--expected-framework-digest" =>
        expected_framework_digest = Some(r.value(arg, inline))
      "--check" => {
        if inline is Some(v) {
          raise UnexpectedArgument("\{arg}=\{v}")
        }
        check = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if product_intent is None => product_intent = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard product_intent is Some(pi) else {
    raise MissingArgument("PRODUCT_INTENT")
  }
  if approve {
    guard draft_digest is Some(_) else {
      raise Needs("--approve", "--draft-digest")
    }
    guard expected_product_digest is Some(_) else {
      raise Needs("--approve", "--expected-product-digest")
    }
    guard expected_framework_digest is Some(_) else {
      raise Needs("--approve", "--expected-framework-digest")
    }
  }
  IntentReconcile({
    product_intent: pi,
    workspace,
    resolve,
    approve,
    draft_digest,
    expected_product_digest,
    expected_framework_digest,
    check,
    instance: { instance, format, },
  })
}
