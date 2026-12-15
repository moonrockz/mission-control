///|
/// Local storage only. Reject symlinks at every level and never create
/// metadata, a lock file or a missing stream while answering work show.
async fn read_factory_stream(
  root : @core.FolderPath,
  stream : String,
) -> @factory.ChangeState {
  let id = @factory.ChangeId(stream)
  let mut folder = root
  for part in [".dev", "factory", "changes", id.as_string()] {
    folder = folder.child(part)
    guard @fs.kind(folder.to_string(), follow_symlink=false) is Directory else {
      fail("Expected local factory directory.")
    }
  }
  for part in ["manifest.json", "store.lock", "events.jsonl"] {
    guard @fs.kind(folder.child(part).to_string(), follow_symlink=false)
      is Regular else {
      fail("Expected local factory files.")
    }
  }
  let lock = @fs.open(
    folder.child("store.lock").to_string(),
    mode=ReadOnly,
    create_mode=OpenExisting,
  )
  defer lock.close()
  if !lock.try_lock(Shared) {
    fail("Factory stream busy.")
  }
  defer lock.unlock()
  let manifest = @fs.read_file(folder.child("manifest.json").to_string()).binary()
  guard @factory_reader.validate_manifest_bytes(manifest) is Ok(_) else {
    fail("Invalid factory manifest.")
  }
  let raw = @fs.read_file(folder.child("events.jsonl").to_string()).binary()
  guard @factory_reader.decode_jsonl_bytes_to_identified(id, raw) is Ok(events) else {
    fail("Invalid factory log.")
  }
  let owner_policy = @factory_reader.load_owner_policy(root.to_string())
  guard @factory.validate_change_stream(events, owner_policy~) is Ok(state) else {
    fail("Invalid factory stream.")
  }
  state
}

///|
async fn clean_at_merge(
  root : @core.FolderPath,
  merge : String,
  program : String,
  env : Map[String, String],
) -> Bool {
  let path = root.to_string()
  for
    (args, expected) in [
      (["rev-parse", "--show-toplevel"], @fs.realpath(path)),
      (["rev-parse", "--verify", "HEAD^{commit}"], merge),
      (
        [
          "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none",
          "--", ".", ":(literal,exclude).dev/factory",
        ],
        "",
      ),
    ] {
    let (code, out, _) = @process.collect_output(
      program,
      ["--no-optional-locks", "-C", path, "-c", "core.fsmonitor=false", ..args],
      inherit_env=false,
      extra_env=env,
    )
    let actual = out.text().trim().to_owned()
    if code != 0 {
      return false
    }
    if args.contains("--show-toplevel") {
      if !@core.FolderPath(actual, root.platform()).same_folder(
          @core.FolderPath(expected, root.platform()),
        ) {
        return false
      }
    } else if actual != expected {
      return false
    }
  }
  true
}

///|
async fn current_factory_inputs(
  root : @core.FolderPath,
  state : @factory.ChangeState,
  merge : String,
) -> @factory.CurrentInputs {
  // Only a complete, immutable Git object name can match HEAD.
  if !(merge.length() is (40 | 64)) ||
    !merge.iter().all(c => c is ('a'..<='f' | '0'..<='9')) {
    return @factory.CurrentInputs::empty()
  }
  let inherited = @env.get_env_vars()
  guard @openspec_host.resolve_executable(
      @openspec_host.ProgramName("git"),
      env=inherited,
    )
    is Some(git) else {
    fail("Git unavailable.")
  }
  let env : Map[String, String] = Map([])
  for key, value in inherited {
    if !key.to_upper().has_prefix("GIT_") {
      env[key] = value
    }
  }
  env["GIT_OPTIONAL_LOCKS"] = "0"
  env["GIT_NO_LAZY_FETCH"] = "1"
  env["GIT_NO_REPLACE_OBJECTS"] = "1"
  guard clean_at_merge(root, merge, git.text(), env) else {
    return @factory.CurrentInputs::empty()
  }
  let digest = @factory_reader.compute_repo_input_digest(
    root.to_string(),
    env,
    git.text(),
    exclude_rel_path=Some(".dev/factory"),
  )
  guard clean_at_merge(root, merge, git.text(), env) else {
    return @factory.CurrentInputs::empty()
  }
  @factory_reader.resolve_current_inputs(
    state,
    @factory.RequiredCheckSet::empty(),
    digest,
    @factory.CurrentInputs::empty(),
  )
}

///|
fn project_work_evidence(
  view : @app.DeliveryView,
  state : @factory.ChangeState,
  inputs : @factory.CurrentInputs,
) -> @app.DeliveryView {
  let active = match state {
    Unopened => return view
    Open(a) | Closed(a, _) => a
  }
  guard active.change_id().as_string() == view.stream &&
    active.openspec_change() is Some(slug) &&
    slug.as_string() == view.slug &&
    !view.checks.is_empty() &&
    active.required_checks().checks().length() == view.checks.length() &&
    view.checks
    .iter()
    .all(c => {
      active.required_checks().checks().iter().any(n => n.as_string() == c.name)
    }) else {
    return view
  }
  let merge = match state {
    Closed(_, Merged(commit~, ..)) => commit.as_string()
    Closed(_, Abandoned(..)) => return { ..view, outcome: "abandoned", }
    _ => return { ..view, outcome: "open", }
  }
  let checks = view.checks.map(check => {
    let name = @factory.CheckName(check.name) catch { _ => return check }
    let mut latest = None
    for ev in active.evidences() {
      if ev.check_name() == name {
        latest = Some(ev)
      }
    }
    guard latest is Some(ev) else { return check }
    let revision = ev.revision().as_string()
    let result = if revision != merge || inputs.entries().is_empty() {
      "unknown"
    } else {
      match @factory.evaluate_check(state, name, inputs) {
        Fresh(..) => "fresh"
        Failed(..) if inputs
          .entries()
          .iter()
          .any(pair => pair.0 == name && pair.1 == ev.input_digest()) =>
          "failed"
        Stale(..) => "stale"
        _ => "unknown"
      }
    }
    {
      ..check,
      result,
      revision: Some(revision),
      evidence: Some(ev.evidence_id().as_string()),
    }
  })
  let verification = if checks.iter().all(c => c.result == "fresh") {
    "verified"
  } else if checks.iter().any(c => c.result == "failed") {
    "failed"
  } else {
    "unknown"
  }
  { ..view, checks, merge: Some(merge), outcome: "merged", verification, }
}

///|
async fn read_factory_evidence(
  root : @core.FolderPath,
  view : @app.DeliveryView,
) -> @app.DeliveryView noraise {
  let state = read_factory_stream(root, view.stream) catch { _ => return view }
  let inputs = match state {
    Closed(_, Merged(commit~, ..)) =>
      current_factory_inputs(root, state, commit.as_string()) catch {
        _ => @factory.CurrentInputs::empty()
      }
    _ => @factory.CurrentInputs::empty()
  }
  project_work_evidence(view, state, inputs)
}
