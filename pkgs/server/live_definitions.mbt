///|
/// The versioned resolver archive includes nested definitions, built-ins,
/// original paths, layer order and workspace settings. No path is reopened.
#derive(ToJson, FromJson)
priv struct DefinitionArchive {
  project : @app.ProjectId
  run : @app.LiveRunId
  name : @app.WireWorkflowName
  digest : @app.WorkflowDigest
  builtins : Array[String]
  settings : String?
  policy : ArchivedPolicy
  policy_packs : Array[@core.WorkflowPackFile]
  workspace : Array[@core.WorkflowPackFile]
  count : Int32?
}

///|
#derive(ToJson, FromJson)
priv enum ArchivedPolicy {
  Loaded(
    @core.CommittedPreset,
    Array[String],
    Array[@core.WorkflowSectionProblem],
  )
  Unreadable(
    String,
    @core.WorkflowSectionProblem,
    @core.WorkflowUnreadableCause,
  )
}

///|
fn DefinitionArchive::files(self : DefinitionArchive) -> @core.WorkflowFiles {
  {
    settings_text: self.settings,
    policy: match self.policy {
      Loaded(preset, uses, problems) =>
        Loaded(
          preset~,
          uses=ReadOnlyArray::from_array(uses),
          problems=ReadOnlyArray::from_array(problems),
        )
      Unreadable(file, problem, cause) => NotReadable(file~, problem~, cause~)
    },
    policy_packs: ReadOnlyArray::from_array(self.policy_packs),
    workspace_packs: ReadOnlyArray::from_array(self.workspace),
    folder_file_count: self.count,
  }
}

///|
fn DefinitionArchive::resolve(
  self : DefinitionArchive,
) -> @workflows.EffectiveWorkflow raise Refusal {
  let builtins = if self.builtins ==
    @workflows.builtin_pack_texts().iter().collect() {
    @workflows.builtin_definitions()
  } else {
    let definitions = []
    for text in self.builtins {
      let parsed = @workflows.WorkflowPack::parse(text) catch {
        _ => raise missing_definition()
      }
      guard parsed is Defines(definition) else { raise missing_definition() }
      definitions.push(definition)
    }
    ReadOnlyArray::from_array(definitions)
  }
  let wf = resolve_named_effective_workflow(self.files(), self.name, builtins~) catch {
    _ => raise missing_definition()
  }
  guard @runs.workflow_digest(wf) == self.digest else {
    raise missing_definition()
  }
  wf
}

///|
fn missing_definition() -> Refusal {
  Refusal(
    "WorkflowDigestMismatch: restore the original workflow packs and settings or recover the verified definition from the private project backup.",
  )
}

///|
fn definition_archive(
  project : @app.ProjectId,
  run : @app.LiveRunId,
  name : @app.WireWorkflowName,
  digest : @app.WorkflowDigest,
  files : @core.WorkflowFiles,
) -> DefinitionArchive {
  {
    project,
    run,
    name,
    digest,
    builtins: @workflows.builtin_pack_texts().iter().collect(),
    settings: files.settings_text,
    policy: match files.policy {
      Loaded(preset~, uses~, problems~) =>
        Loaded(preset, uses.iter().collect(), problems.iter().collect())
      NotReadable(file~, problem~, cause~) => Unreadable(file, problem, cause)
    },
    policy_packs: files.policy_packs.iter().collect(),
    workspace: files.workspace_packs.iter().collect(),
    count: files.folder_file_count,
  }
}

///|
/// Reconstruct the previous lifecycle only for a legacy pin. A custom pack
/// with an unrelated change must still reproduce the complete recorded digest.
fn DefinitionArchive::legacy(self : DefinitionArchive) -> DefinitionArchive {
  let strip = (text : String) => {
    text
    .replace(old="    workflows: [improvement-v1]\r\n", new="")
    .replace(old="    workflows: [improvement-v1]\n", new="")
  }
  let prior = (file : @core.WorkflowPackFile) => {
    match file {
      PackText(path~, text~) if text.contains("workflow: product-lifecycle\n") ||
        text.contains("workflow: product-lifecycle\r\n") =>
        @core.WorkflowPackFile::PackText(path~, text=strip(text))
      _ => file
    }
  }
  {
    ..self,
    builtins: self.builtins
    .filter(t => t != @workflows.improvement_v1_text)
    .map(strip),
    policy_packs: self.policy_packs.map(prior),
    workspace: self.workspace.map(prior),
  }
}

///|
fn DefinitionArchive::payload(self : DefinitionArchive) -> Json {
  let value = ToJson::to_json(self)
  let hash = @runs.sha256_hex(@utf8.encode(value.stringify()))
  { "v1": value, "sha256": hash }
}

///|
async fn LiveRunService::retain(
  self : LiveRunService,
  archive : DefinitionArchive,
) -> Unit raise Refusal {
  let archive_json = archive.payload()
  let stored = self.store.val.definition(
    archive.project,
    archive.run,
    archive.digest,
    Some(archive_json),
  ) catch {
    err => raise Refusal(err.message())
  }
  if stored != Some(archive_json) {
    // An interrupted start may have retained a copy before its run existed.
    // Irrelevant input changes must not strand that request.
    guard stored is Some(saved) &&
      verified_archive(
        saved,
        archive.project,
        archive.run,
        archive.name,
        archive.digest,
      ) ==
      archive.resolve() else {
      raise missing_definition()
    }
  }
}

///|
fn verified_archive(
  payload : Json,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  name : @app.WireWorkflowName,
  digest : @app.WorkflowDigest,
) -> @workflows.EffectiveWorkflow raise Refusal {
  read_archive(payload, project, run, name, digest).resolve()
}

///|
fn read_archive(
  payload : Json,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  name : @app.WireWorkflowName,
  digest : @app.WorkflowDigest,
) -> DefinitionArchive raise Refusal {
  guard payload is { "v1": value, "sha256": String(hash), .. } &&
    @runs.sha256_hex(@utf8.encode(value.stringify())) == hash else {
    raise missing_definition()
  }
  let archive : DefinitionArchive = @json.from_json(value) catch {
    _ => raise missing_definition()
  }
  guard archive.project == project &&
    archive.run == run &&
    archive.digest == digest &&
    archive.name == name else {
    raise missing_definition()
  }
  archive
}

///|
async fn LiveRunService::pinned(
  self : LiveRunService,
  project : @app.ProjectId,
  run : @app.LiveRunId,
  state : @runs.LiveRunState,
  files : @core.WorkflowFiles,
  name : @app.WireWorkflowName,
) -> @workflows.EffectiveWorkflow raise Refusal {
  guard state.workflow_digest() is Some(digest) else {
    raise missing_definition()
  }
  let stored = self.store.val.definition(project, run, digest, None) catch {
    err => raise Refusal(err.message())
  }
  if stored is Some(payload) {
    return verified_archive(payload, project, run, name, digest)
  }
  let current = definition_archive(project, run, name, digest, files)
  for archive in [current, current.legacy()] {
    let wf = archive.resolve() catch { _ => continue }
    self.retain(archive)
    return wf
  }
  raise missing_definition()
}

///|
/// On upgrade, copy any still-reproducible legacy pin before starting the
/// observers. A missing source must not prevent another project starting.
async fn App::capture_legacy_pins(self : App) -> Unit noraise {
  let runs = self.live_runs
  for entry in self.projects.entries() {
    if self.is_demo(entry.id) {
      continue
    }
    let project = entry.id
    let report = () => {
      self.record_diagnostic(
        source=ServerLifecycle,
        severity=Warn,
        name="workflow_pin_unavailable",
        summary="Restore the original workflow packs or the private project backup before advancing the affected run.",
        ok=false,
      )
    }
    guard runs.list_project_summaries(project) is Known(summaries) else {
      report()
      continue
    }
    let mut inputs = None
    for summary in summaries {
      guard summary.status is (Active | Blocked) else { continue }
      let run = summary.run_id
      runs.run_locked(project, "capture-workflow", () => {
        let saved = runs.store.val.definition(
          project,
          run,
          summary.workflow_digest,
          None,
        ) catch {
          err => raise Refusal(err.message())
        }
        if saved is Some(_) {
          return
        }
        let loaded = runs.load_run_cached(project, run) catch {
          err => raise Refusal(err.message())
        }
        guard loaded is Some(cached) &&
          cached.state.status() is (Active | Blocked) else {
          return
        }
        if inputs is None {
          inputs = Some(read_project_workflow_files(entry.folder()))
        }
        if inputs is Some(files) {
          ignore(
            runs.pinned(project, run, cached.state, files, summary.workflow),
          )
        }
      }) catch {
        _ => report()
      }
    }
  }
}

///|
pub impl LiveRunStore for InMemoryLiveRunStore with fn definition(
  self,
  project,
  run,
  digest,
  value,
) {
  let key = (project, run, digest)
  if !self.pins.contains(key) && value is Some(payload) {
    self.pins[key] = payload
  }
  self.pins.get(key)
}

///|
pub impl LiveRunStore for JsonlLiveRunStore with fn definition(
  self,
  project,
  run,
  digest,
  value,
) {
  guard self.open_project_store(project, create_if_missing=true) is Some(store) else {
    raise IoError(operation="pin", reason="Project unavailable")
  }
  try {
    let key = @runs.sha256_hex(
      @utf8.encode(ToJson::to_json((project, run, digest)).stringify()),
    )
    let sid = @eventing.StreamId("definition-\{key}")
    let log = store.event_store()
    let rows = log.read_stream(sid)
    if !rows.is_empty() {
      guard rows.length() == 1 &&
        rows[0].schema_version().to_int() == 1 &&
        rows[0].data() is Json(payload) else {
        raise missing_definition()
      }
      return Some(payload)
    }
    if value is Some(payload) {
      let event = @eventing.ProposedEvent(
        event_id=@eventing.EventId("pin-\{key}"),
        event_type=@eventing.EventType("WorkflowDefinition"),
        schema_version=@eventing.SchemaVersion::first(),
        payload=Json(payload),
      )
      ignore(log.append(sid, NoStream, [event]))
    }
    value
  } catch {
    _ =>
      raise IoError(
        operation="pin",
        reason="Recover the verified workflow definition from the project backup.",
      )
  }
}
