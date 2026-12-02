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
    e => raise Failure("cannot read the configuration: \{@debug.to_string(e)}")
  }
  let (settings, _) = @settings.KbSettings::of_config(config)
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
async fn read_rego_policy(host : Host, path : String) -> @packs.RegoPolicyLoad {
  let origin = @packs.PackOrigin(display_path(host.working_dir, path)) catch {
    _ => panic()
  }
  let text = Ok(host.store.read_text(@okf.StorePath::StorePath(path))) catch {
    e => Err(@debug.to_string(e))
  }
  match text {
    Ok(t) => @packs.RegoPolicyLoad::read(origin, t)
    Err(why) => Invalid(origin, PackError(line=1, problem=Unreadable(why)))
  }
}

///|
/// `kb rules check`: each problem of each pack or `.rego` policy as a
/// `rule-pack-invalid` finding.
async fn rules_check(
  host : Host,
  paths : ReadOnlyArray[String],
  format : @request.OutputFormat,
) -> Outcome {
  let out = Writer::new(format)
  let packs = pack_paths(host, paths) catch { stop => return out.stop(stop) }
  let mut problems = 0
  for path in packs {
    let err_opt : (@packs.PackOrigin, @packs.PackError)? = if is_rego_path(path) {
      match read_rego_policy(host, path) {
        Loaded(_) => None
        Invalid(origin, err) => Some((origin, err))
      }
    } else {
      match read_pack(host, path) {
        Loaded(_) => None
        Invalid(origin, err) => Some((origin, err))
      }
    }
    if err_opt is Some((origin, PackError(line~, problem~))) {
      problems += 1
      out.record(
        Finding({
          severity: Error,
          rule: @packs.rule_pack_invalid(),
          subject: Pack(origin.to_string()),
          line: Some(line),
          message: problem.message(),
          hint: None,
        }),
        "\{origin.to_string()}:\{line}: error rule-pack-invalid: \{problem.message()}",
      )
    }
  }
  out.message("\{packs.length()} rule packs checked, \{problems} with problems")
  out.done(if problems > 0 { ExitCode::failure() } else { ExitCode::success() })
}

///|
/// The findings of a pack's rules on a fixture directory.
async fn run_fixture(
  host : Host,
  pack : @packs.RulePack,
  dir : String,
) -> Array[@okf.Finding] raise Stop {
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
  @okf.validate(knowledge, [], host.clock, profiles=[pack.profile()])
  .findings()
  .iter()
  .collect()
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
    let pack = match read_pack(host, path) {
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
      let (outcome, error) : (@packs.TestOutcome, String?) = (
        test_case.compare(pack, run_fixture(host, pack, dir)),
        None,
      ) catch {
        Stop(message) | Failure(message) => {
          out.message(message)
          ({ missing: test_case.expect(), unexpected: [], }, Some(message))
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
    OpenSpec => @openspec.OpenSpecProfile::OpenSpecProfile()
  }
}

///|
fn profile_description(profile : @request.BuiltinProfile) -> String {
  match profile {
    OpenSpec =>
      "OpenSpec trees: specs, changes, requirements and the EARS check"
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
