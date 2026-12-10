///|
fn layer_name(layer : @packs.LayerOrigin?) -> String {
  match layer {
    None => "default"
    Some(PolicyRoot) => "config"
    Some(BundleLayer(label)) => "bundle \{label}"
    Some(CommandLine) => "command line"
  }
}

///|
fn rule_record(rule : @packs.PlannedRule) -> @output.RuleRecord {
  {
    name: rule.name,
    severity: rule.severity,
    default_severity: rule.default_severity,
    source: rule.source,
    layer: layer_name(rule.severity_layer),
    overridable: rule.overridable,
    replaces: rule.replaces,
    description: rule.description,
  }
}

///|
/// The rules of every plan, each one time: the active ones, or all of them.
fn planned_rules(
  prepared : Prepared,
  active_only~ : Bool,
) -> Array[@packs.PlannedRule] {
  let out : Array[@packs.PlannedRule] = []
  for group in prepared.groups {
    for rule in group.1.rules() {
      if active_only && !rule.active() {
        continue
      }
      let same = out
        .iter()
        .any(r => {
          r.name == rule.name &&
          r.source == rule.source &&
          r.severity == rule.severity &&
          r.severity_layer == rule.severity_layer
        })
      if !same {
        out.push(rule)
      }
    }
  }
  out
}

///|
/// `kb rules list`: each active rule for the targets and options.
async fn rules_list(host : Host, request : @request.ValidateRequest) -> Outcome {
  let out = Writer::new(request.format)
  let prepared = prepare(host, request) catch { stop => return out.stop(stop) }
  for rule in planned_rules(prepared, active_only=true) {
    out.record(
      Rule(rule_record(rule)),
      "\{rule.name}  \{rule.severity.to_string()}  \{rule.source}  (\{layer_name(rule.severity_layer)})",
    )
  }
  out.done(ExitCode::success())
}

///|
/// `kb rules show RULE`: one rule and what the layers did to it.
async fn rules_show(
  host : Host,
  name : @okf.RuleName,
  request : @request.ValidateRequest,
) -> Outcome {
  let out = Writer::new(request.format)
  let prepared = prepare(host, request) catch { stop => return out.stop(stop) }
  let found = planned_rules(prepared, active_only=false).filter(r => {
    r.name == name
  })
  if found.length() == 0 {
    return out.fail("no rule has the name '\{name}'")
  }
  for rule in found {
    let lines = [
      "\{rule.name}",
      "  description: \{rule.description.unwrap_or("-")}",
      "  severity: \{rule.severity.to_string()} (default \{rule.default_severity.to_string()}, set by \{layer_name(rule.severity_layer)})",
      "  source: \{rule.source}, defined by \{rule.defined_in.describe()}",
      "  overridable: \{rule.overridable}",
    ]
    if rule.replaces is Some(old) {
      lines.push("  replaces: \{old}")
    }
    if rule.replaced_by is Some(new) {
      lines.push("  replaced by: \{new}")
    }
    if rule.disabled_by is Some(layer) {
      lines.push("  turned off by: \{layer.describe()}")
    }
    out.record(Rule(rule_record(rule)), lines.join("\n"))
  }
  out.done(ExitCode::success())
}

///|
/// The packs that `kb rules check` and `kb rules test` read: the given paths,
/// or the packs of the configuration and of the bundles at or below the
/// working directory.
async fn pack_paths(
  host : Host,
  paths : ReadOnlyArray[String],
) -> Array[String] raise Stop {
  if paths.length() > 0 {
    return paths.iter().map(p => store_text(host.working_dir, p)).collect()
  }
  let config = load_config(host) catch {
    e => raise Failure("cannot read the configuration: \{e.message()}")
  }
  let (settings, _) = @settings.kb_settings_of_config(config)
  let base = config_base(config, host.working_dir)
  let out = []
  for u in settings.uses {
    if u is PackPath(text) {
      out.push(store_text("/" + base, text))
    }
  }
  // The bundle packs: the bundle that holds the working directory, or the
  // bundles below it.
  let cwd = store_text("/", host.working_dir)
  let roots = match enclosing_root(host.store, cwd) {
    Some(root) => [root]
    None => {
      let set = @provider.load_set(host.store, under=store_dir(cwd)) catch {
        e => raise Failure("cannot read '\{cwd}': \{@debug.to_string(e)}")
      }
      @okf.discover(set)
      .bundles()
      .iter()
      .map(b => b.root().to_string())
      .collect()
    }
  }
  for root in roots {
    let set = @provider.load_set(host.store, under=store_dir(root)) catch {
      e =>
        raise Failure(
          "cannot read the bundle at '\{root}': \{@debug.to_string(e)}",
        )
    }
    let dir = store_dir(root) catch { _ => continue }
    let bundle = @okf.load_bundle(set, root=dir)
    for u in @settings.KbSettings::of_bundle(bundle).0.uses {
      guard u is PackPath(text) else { continue }
      let path = @settings.bundle_pack_path(bundle, text) catch {
        _ => continue
      }
      let p = path.to_string()
      if !out.contains(p) {
        out.push(p)
      }
    }
  }
  out
}

///|
async fn read_pack(host : Host, path : String) -> @packs.PackLoad {
  let origin = @packs.PackOrigin(display_path(host.working_dir, path)) catch {
    _ => panic()
  }
  let text = Ok(host.store.read_text(@okf.StorePath::StorePath(path))) catch {
    e => Err(@debug.to_string(e))
  }
  match text {
    Ok(t) => @packs.PackLoad::read(origin, t)
    Err(why) => Invalid(origin, PackError(line=1, problem=Unreadable(why)))
  }
}

///|
/// `kb rules check`: each problem of each pack or `.rego` policy as a
/// `rule-pack-invalid` finding, loaded in `ADMIT-1` order through
/// `@packs.load_plan_sources` after containment/kind checks.
async fn rules_check(
  host : Host,
  paths : ReadOnlyArray[String],
  format : @request.OutputFormat,
) -> Outcome {
  let out = Writer::new(format)
  let root_cands : Array[@packs.CandidateSource] = []
  let bundle_cands : Array[
    (@okf.BundleLabel, ReadOnlyArray[@packs.CandidateSource]),
  ] = []
  let cli_cands : Array[@packs.CandidateSource] = []
  let mut slot = 0
  let mut total_checked = 0

  if paths.length() > 0 {
    for raw in paths {
      let path = store_text(host.working_dir, raw)
      let shown = display_path(host.working_dir, path)
      let origin = @packs.PackOrigin(shown) catch {
        _ => return out.stop(Stop("the rule pack path is empty"))
      }
      let kind : @packs.CandidateSourceKind = if is_rego_path(path) {
        StandaloneRego
      } else {
        YamlPack
      }
      let cand = prepare_cli_candidate(
        host,
        origin,
        path,
        raw,
        kind,
        false,
        None,
        slot,
      ) catch {
        stop => return out.stop(stop)
      }
      cli_cands.push(cand)
      slot += 1
      total_checked += 1
    }
  } else {
    let config = load_config(host) catch {
      e => return out.fail("cannot read the configuration: \{e.message()}")
    }
    let (settings, _) = @settings.kb_settings_of_config(config)
    let base = config_base(config, host.working_dir)
    let root_use_required_root = config_use_required_root(config, base)
    let seen : Array[String] = []
    for u in settings.uses {
      guard u is PackPath(text) else { continue }
      let path = store_text("/" + base, text)
      if seen.contains(path) {
        continue
      }
      seen.push(path)
      let shown = display_path(host.working_dir, path)
      let origin = @packs.PackOrigin(shown) catch { _ => continue }
      let kind : @packs.CandidateSourceKind = if is_rego_path(path) {
        StandaloneRego
      } else {
        YamlPack
      }
      let cand = prepare_cli_candidate(
        host, origin, path, text, kind, false, root_use_required_root, slot,
      ) catch {
        stop => return out.stop(stop)
      }
      root_cands.push(cand)
      slot += 1
      total_checked += 1
    }
    let cwd = store_text("/", host.working_dir)
    let roots = match enclosing_root(host.store, cwd) {
      Some(root) => [root]
      None => {
        let set = @provider.load_set(host.store, under=store_dir(cwd)) catch {
          e => return out.fail("cannot read '\{cwd}': \{@debug.to_string(e)}")
        }
        @okf.discover(set)
        .bundles()
        .iter()
        .map(b => b.root().to_string())
        .collect()
      }
    }
    for root in roots {
      let set = @provider.load_set(host.store, under=store_dir(root)) catch {
        e =>
          return out.fail(
            "cannot read the bundle at '\{root}': \{@debug.to_string(e)}",
          )
      }
      let dir = store_dir(root) catch { _ => continue }
      let bundle = @okf.load_bundle(set, root=dir)
      let b_cands : Array[@packs.CandidateSource] = []
      // Each bundle gets its own independent ADMIT-1 slot budget starting after PolicyRoot.
      let mut b_slot = root_cands.length()
      for u in @settings.KbSettings::of_bundle(bundle).0.uses {
        guard u is PackPath(text) else { continue }
        let path = @settings.bundle_pack_path(bundle, text) catch {
          _ => continue
        }
        let p = path.to_string()
        let shown = display_path(host.working_dir, p)
        let origin = @packs.PackOrigin(shown) catch { _ => continue }
        let kind : @packs.CandidateSourceKind = if is_rego_path(p) {
          StandaloneRego
        } else {
          YamlPack
        }
        let cand = prepare_cli_candidate(
          host,
          origin,
          p,
          text,
          kind,
          false,
          Some(root),
          b_slot,
        ) catch {
          stop => return out.stop(stop)
        }
        b_cands.push(cand)
        b_slot += 1
        total_checked += 1
      }
      if !b_cands.is_empty() {
        bundle_cands.push(
          (bundle.label(), ReadOnlyArray::from_array(b_cands[:])),
        )
      }
    }
  }

  let mut problems = 0
  let emit_error = (origin : @packs.PackOrigin, line : Int32?, message : String) => {
    problems += 1
    let text_line = match line {
      Some(l) =>
        "\{origin.to_string()}:\{l}: error rule-pack-invalid: \{message}"
      None => "\{origin.to_string()}: error rule-pack-invalid: \{message}"
    }
    out.record(
      Finding({
        severity: Error,
        rule: @packs.rule_pack_invalid(),
        subject: Pack(origin.to_string()),
        line,
        message,
        hint: None,
      }),
      text_line,
    )
  }
  let emit_refused = (refused : @packs.RefusedSource) => {
    match refused.refusal {
      PackOrRegoError(PackError(line~, problem~)) =>
        emit_error(refused.origin, Some(line), problem.message())
      ReadFailed(why) =>
        emit_error(
          refused.origin,
          Some(1),
          "the pack file cannot be read: \{why}",
        )
      _ => emit_error(refused.origin, None, refused.message())
    }
  }

  // Check PolicyRoot + CommandLine once, then each bundle plan independently
  // against PolicyRoot so independent bundles do not exhaust one another's
  // 256-source / 128-classifier ADMIT-1 budget.
  let root_and_cli = @packs.load_plan_rule_sources(
    @packs.PlanSourceCandidates(
      root=ReadOnlyArray::from_array(root_cands[:]),
      bundles=[],
      command_line=ReadOnlyArray::from_array(cli_cands[:]),
    ),
  )
  for refused in root_and_cli.refused {
    emit_refused(refused)
  }
  for b_entry in bundle_cands {
    let b_loaded = @packs.load_plan_rule_sources(
      @packs.PlanSourceCandidates(
        root=ReadOnlyArray::from_array(root_cands[:]),
        bundles=[b_entry],
        command_line=[],
      ),
    )
    for refused in b_loaded.refused {
      if refused.layer is BundleLayer(_) {
        emit_refused(refused)
      }
    }
  }
  out.message("\{total_checked} rule packs checked, \{problems} with problems")
  out.done(if problems > 0 { ExitCode::failure() } else { ExitCode::success() })
}

///|
/// The extensions of the test cases of a run of `kb rules test`. The command loads them one
/// time for the run, with the declarations, the permit and the limits of `kb validate`.
priv enum TestExtensions {
  /// The source of the extensions that the packs of the run name.
  Loaded(@packs.ExtensionSource)
  /// The configuration did not load: the message of the fault of each test case of a pack
  /// that names an extension.
  NotLoaded(String)
}

///|
/// Loads the extensions that the packs of a run name, one time for the run, and prints the
/// warnings of the permit as `kb validate` does. Only a pack with a test case uses its
/// extensions, so a run whose tested packs name no extension reads no configuration here.
async fn test_extensions(
  host : Host,
  out : Writer,
  packs : ArrayView[@packs.PackLoad],
) -> TestExtensions {
  let names : Array[@extension.ExtensionName] = []
  for load in packs {
    guard load is Loaded(pack) && !pack.tests().is_empty() else { continue }
    for name in pack.extension_names() {
      if !names.contains(name) {
        names.push(name)
      }
    }
  }
  guard !names.is_empty() else { return Loaded(@packs.ExtensionSource::none()) }
  let run = load_extensions(host, names[:]) catch {
    e => return NotLoaded("cannot read the configuration: \{e.message()}")
  }
  out.warn(run.warnings, host.search_place())
  Loaded(run.source())
}

///|
/// The knowledge of a fixture directory.
async fn fixture_knowledge(
  host : Host,
  dir : String,
) -> @okf.Knowledge raise Stop {
  let set = @provider.load_set(host.store, under=store_dir(dir)) catch {
    e => raise Stop("cannot read the fixture '\{dir}': \{@debug.to_string(e)}")
  }
  let under = store_dir(dir) catch {
    _ => raise Stop("the fixture path '\{dir}' is not valid")
  }
  let knowledge = @okf.discover(set, under~)
  if knowledge.bundles().length() == 0 {
    raise Stop("the fixture '\{dir}' has no OKF bundle")
  }
  knowledge
}

///|
/// Runs a test case of a pack on its fixture directory: the outcome and the message of each
/// extension fault. A pack that names an extension runs alone with the extensions of the run,
/// and a test case of such a pack fails when the configuration did not load.
async fn run_fixture(
  host : Host,
  pack : @packs.RulePack,
  test_case : @packs.PackTest,
  dir : String,
  extensions : TestExtensions,
) -> (@packs.TestOutcome, Array[String]) raise Stop {
  let source = match extensions {
    Loaded(source) => source
    NotLoaded(message) => {
      if !pack.extension_names().is_empty() {
        return ({ missing: test_case.expect(), unexpected: [], }, [message])
      }
      @packs.ExtensionSource::none()
    }
  }
  let knowledge = fixture_knowledge(host, dir)
  let run = test_case.run(pack, knowledge, host.clock, extensions=source)
  (run.outcome, run.fault_messages())
}

///|
fn expected_text(e : @packs.ExpectedFinding) -> String {
  match e.line {
    Some(line) => "\{e.rule} \{e.path}:\{line}"
    None => "\{e.rule} \{e.path}"
  }
}

///|
fn companion_rego_path(path : String) -> String? {
  if path.has_suffix("_test.rego") {
    let stem = path.unsafe_substring(start=0, end=path.length() - 10)
    Some("\{stem}.rego")
  } else if path.has_suffix(".rego") {
    let stem = path.unsafe_substring(start=0, end=path.length() - 5)
    Some("\{stem}_test.rego")
  } else {
    None
  }
}

///|
/// `kb rules test`: runs each fixture test case of each YAML pack and each
/// Rego `test_*` / `todo_test_*` rule of each `.rego` policy file.
async fn rules_test(
  host : Host,
  paths : ReadOnlyArray[String],
  format : @request.OutputFormat,
) -> Outcome {
  let out = Writer::new(format)
  let mut failed = 0
  let mut cases = 0
  let packs = pack_paths(host, paths) catch { stop => return out.stop(stop) }
  // The command reads the packs first, so that it loads the extensions that they name one
  // time for the run.
  let loads : Map[String, @packs.PackLoad] = Map([])
  for path in packs {
    if !is_rego_path(path) && !loads.contains(path) {
      loads[path] = read_pack(host, path)
    }
  }
  let extensions = test_extensions(host, out, loads.values().collect()[:])
  for path in packs {
    if is_rego_path(path) {
      let display = display_path(host.working_dir, path)
      let main_res = Ok(host.store.read_text(@okf.StorePath::StorePath(path))) catch {
        e => Err(@debug.to_string(e))
      }
      let main_src = match main_res {
        Ok(s) => s
        Err(why) => {
          failed += 1
          out.message("\{display}:1: cannot read Rego file: \{why}")
          continue
        }
      }
      let sources : Array[String] = [main_src]
      if companion_rego_path(path) is Some(sib) {
        let sib_res = Ok(host.store.read_text(@okf.StorePath::StorePath(sib))) catch {
          _ => Err(())
        }
        if sib_res is Ok(sib_src) {
          sources.push(sib_src)
        }
      }
      let compiled = @rego.compile_sources(sources) catch {
        err => {
          failed += 1
          out.message("\{display}:1: \{err}")
          continue
        }
      }
      let opts = @vm.EngineOptions::default().with_clock(
        @builtins.Clock::from_unix_nanos(host.clock.now().millis() * 1_000_000L),
      )
      let report = @rego.run_tests(compiled, options=opts)
      for tc in report.results() {
        cases += 1
        let (status_label, err_opt) : (String, String?) = match tc.status() {
          Pass => ("pass", None)
          Skip => ("skip", None)
          Fail => ("fail", Some("test rule evaluated to false or undefined"))
          Error(err) => ("fail", Some("\{err}"))
        }
        let record : @output.TestRecord = {
          pack: display,
          fixture: tc.qualified_name(),
          missing: ReadOnlyArray::from_array([]),
          unexpected: ReadOnlyArray::from_array([]),
          error: err_opt,
        }
        let lines = ["\{status_label} \{display} \{tc.qualified_name()}"]
        if err_opt is Some(msg) {
          failed += 1
          lines.push("  error: \{msg}")
        }
        out.record(Test(record), lines.join("\n"))
      }
      continue
    }
    guard loads.get(path) is Some(load) else { continue }
    let pack = match load {
      Loaded(pack) => pack
      Invalid(origin, PackError(line~, problem~)) => {
        failed += 1
        out.message("\{origin.to_string()}:\{line}: \{problem.message()}")
        continue
      }
    }
    for test_case in pack.tests() {
      cases += 1
      let dir = store_text("/" + parent_text(path), test_case.fixture())
      // A fixture that cannot be read fails the test case, whatever it expects.
      // An extension fault fails the test case, whatever its findings are.
      let (outcome, faults, error) : (
        @packs.TestOutcome,
        Array[String],
        String?,
      ) = try {
        let (outcome, faults) = run_fixture(
          host, pack, test_case, dir, extensions,
        )
        let error = if faults.is_empty() {
          None
        } else {
          Some(faults.join("; "))
        }
        (outcome, faults, error)
      } catch {
        Stop(message) | Failure(message) => {
          out.message(message)
          ({ missing: test_case.expect(), unexpected: [], }, [], Some(message))
        }
      }
      let convert = (e : @packs.ExpectedFinding) => @output.ExpectedFinding::{
        rule: e.rule,
        path: e.path,
        line: e.line,
      }
      let record : @output.TestRecord = {
        pack: pack.origin().to_string(),
        fixture: test_case.fixture(),
        missing: ReadOnlyArray::from_array(
          outcome.missing.iter().map(convert).collect(),
        ),
        unexpected: ReadOnlyArray::from_array(
          outcome.unexpected.iter().map(convert).collect(),
        ),
        error,
      }
      let lines = [
        "\{if record.passed() { "pass" } else { "fail" }} \{record.pack} \{record.fixture}",
      ]
      for e in outcome.missing {
        lines.push("  missing: \{expected_text(e)}")
      }
      for e in outcome.unexpected {
        lines.push("  unexpected: \{expected_text(e)}")
      }
      for fault in faults {
        lines.push("  error: \{fault}")
      }
      if !record.passed() {
        failed += 1
      }
      out.record(Test(record), lines.join("\n"))
    }
  }
  out.message("\{cases} test cases, \{failed} failed")
  out.done(if failed > 0 { ExitCode::failure() } else { ExitCode::success() })
}

///|
fn profile_of(profile : @request.BuiltinProfile) -> &@okf.Profile {
  match profile {
    OpenSpec => @openspec.OpenSpecProfile::OpenSpecProfile() as &@okf.Profile
    Product => @product.ProductProfile::ProductProfile() as &@okf.Profile
  }
}

///|
fn profile_description(profile : @request.BuiltinProfile) -> String {
  match profile {
    OpenSpec =>
      "OpenSpec trees: specs, changes, requirements and the EARS check"
    Product =>
      "Products, product suites, components, charters, requirements and connections"
  }
}

///|
fn profile_record(profile : @request.BuiltinProfile) -> @output.ProfileRecord {
  let p = profile_of(profile)
  let keys = (p.vocabulary() catch { _ => [] }).map(k => k.key.to_string())
  let rules = []
  let sets = p.rule_sets() catch { _ => [] }
  for set in sets {
    for rule in set.rules() {
      rules.push(rule.name())
    }
  }
  {
    name: profile.name(),
    description: profile_description(profile),
    keys: ReadOnlyArray::from_array(keys),
    rules: ReadOnlyArray::from_array(rules),
  }
}

///|
/// `kb profiles list`.
fn profiles_list(format : @request.OutputFormat) -> Outcome {
  let out = Writer::new(format)
  for profile in @request.builtin_profiles {
    let record = profile_record(profile)
    out.record(Profile(record), "\{record.name}  \{record.description}")
  }
  out.done(ExitCode::success())
}

///|
/// `kb profiles show NAME`.
fn profiles_show(name : String, format : @request.OutputFormat) -> Outcome {
  let out = Writer::new(format)
  guard @request.builtin_profiles.iter().find_first(p => p.name() == name)
    is Some(profile) else {
    return out.fail("no built-in profile has the name '\{name}'")
  }
  let record = profile_record(profile)
  let text = [
    record.name,
    "  \{record.description}",
    "  keys: \{record.keys.iter().collect().join(", ")}",
    "  rules: \{record.rules.iter().map(r => r.to_string()).collect().join(", ")}",
  ].join("\n")
  out.record(Profile(record), text)
  out.done(ExitCode::success())
}
