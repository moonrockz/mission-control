///|
fn int_json(n : Int32) -> Json {
  Json::number(n.to_double())
}

///|
/// The container of a bundle in a record: `workspace`, or the URN of the mount.
fn container_json(container : @app.BundleContainer) -> Json {
  match container {
    Workspace => Json::string("workspace")
    Mount(id) => Json::string(id.to_string())
  }
}

///|
fn severity_json(s : @knowledge.Severity) -> Json {
  Json::string(s.to_string())
}

///|
fn put_some(fields : Map[String, Json], key : String, value : Json?) -> Unit {
  if value is Some(v) {
    fields[key] = v
  }
}

///|
fn put_object_fields(fields : Map[String, Json], value : Json) -> Unit {
  if value is Object(map) {
    for k, v in map {
      fields[k] = v
    }
  }
}

///|
/// The fields of an item of `planning list`.
fn[T : ToJson] put_planning(
  fields : Map[String, Json],
  record : PlanningRecord[T],
) -> Unit {
  fields["project"] = record.workspace.project.to_json()
  fields["workspace"] = Json::string(record.workspace.workspace.to_string())
  fields["scope"] = record.scope.to_json()
  put_object_fields(fields, ToJson::to_json(record.item))
}

///|
/// The subject fields of a finding: `subject`, then the fields of that kind.
fn put_subject(fields : Map[String, Json], subject : Subject) -> Unit {
  match subject {
    Document(label, path) => {
      fields["subject"] = Json::string("document")
      fields["bundle"] = Json::string(label.to_string())
      fields["path"] = Json::string(path.to_string())
    }
    Stray(path) => {
      fields["subject"] = Json::string("stray")
      fields["path"] = Json::string(path.to_string())
    }
    Profile(name) => {
      fields["subject"] = Json::string("profile")
      fields["profile"] = Json::string(name)
    }
    Pack(path) => {
      fields["subject"] = Json::string("pack")
      fields["pack"] = Json::string(path)
    }
    Config => fields["subject"] = Json::string("config")
  }
}

///|
fn expected_json(e : ExpectedFinding) -> Json {
  let fields : Map[String, Json] = Map([])
  fields["rule"] = Json::string(e.rule.to_string())
  fields["path"] = Json::string(e.path.to_string())
  put_some(fields, "line", e.line.map(int_json))
  Json::object(fields)
}

///|
/// A time as RFC 3339 text in UTC, such as `2026-12-03T10:11:12.345Z`.
pub fn time_text(time : @app.UnixMillis) -> String {
  let millis = time.to_int64()
  let in_day = (millis % 86400000L).to_int()
  let pad = (n : Int32, width : Int32) => n.to_string().pad_start(width, '0')
  let date = @okf.Instant::of_millis(millis).date_text()
  let hour = pad(in_day / 3600000, 2)
  let minute = pad(in_day / 60000 % 60, 2)
  let second = pad(in_day / 1000 % 60, 2)
  "\{date}T\{hour}:\{minute}:\{second}.\{pad(in_day % 1000, 3)}Z"
}

///|
/// A component of a product. The versioning strategy and the lifecycle use the
/// JSON of the contracts (design REC-7).
fn component_summary_json(comp : ProductComponentSummary) -> Json {
  let obj : Map[String, Json] = Map([
    ("title", Json::string(comp.title)),
    ("description", Json::string(comp.description)),
    ("bundle_label", Json::string(comp.bundle_label)),
    ("document_path", Json::string(comp.document_path)),
    ("problem_count", int_json(comp.problem_count.to_int())),
  ])
  put_some(obj, "kind", comp.kind.map(Json::string))
  put_some(obj, "version", comp.version.map(Json::string))
  put_some(
    obj,
    "versioning_strategy",
    comp.versioning_strategy.map(v => v.to_json()),
  )
  put_some(obj, "lifecycle", comp.lifecycle.map(l => l.to_json()))
  put_some(obj, "owner", comp.owner.map(Json::string))
  if !comp.attributes.is_empty() {
    obj["attributes"] = Json::array(
      comp.attributes.iter().map(a => a.to_json()).collect(),
    )
  }
  if !comp.source_paths.is_empty() {
    obj["source_paths"] = Json::array(
      comp.source_paths.iter().map(Json::string).collect(),
    )
  }
  put_some(obj, "policy_summary", comp.policy_summary.map(p => p.to_json()))
  put_some(obj, "declared_type", comp.declared_type.map(t => t.to_json()))
  Json::object(obj)
}

///|
/// The name of the kind of a term in a `dictionary.term` record.
fn term_kind_name(kind : @app.DictionaryTermKind) -> String {
  match kind {
    Concept => "Concept"
    Class => "Class"
    Property => "Property"
  }
}

///|
/// The name of the origin of a term in a `dictionary.term` record.
fn graph_origin_name(origin : @app.DictionaryGraphOrigin) -> String {
  match origin {
    Local => "Local"
    Mount => "Mount"
    Bundle => "Bundle"
    Intrinsic => "Intrinsic"
  }
}

///|
/// The name of the kind of a finding in a `dictionary.finding` record.
fn occurrence_kind_name(kind : @core.TermOccurrenceKind) -> String {
  match kind {
    Deprecated => "Deprecated"
    NonPreferred => "NonPreferred"
  }
}

///|
/// The change of a `dictionary.write` record, as a union in the wrapper form:
/// an object with the name of the case as its one key.
fn dictionary_change_json(change : @core.DictionaryChange) -> Json {
  let payload : Map[String, Json] = Map([])
  let name = match change {
    Add(iri~, label~) => {
      payload["iri"] = Json::string(iri)
      payload["label"] = Json::string(label)
      "Add"
    }
    Alias(iri~, label~, alt_label~) => {
      payload["iri"] = Json::string(iri)
      payload["label"] = Json::string(label)
      payload["alt_label"] = Json::string(alt_label)
      "Alias"
    }
    Deprecate(iri~, label~, replaced_by~) => {
      payload["iri"] = Json::string(iri)
      payload["label"] = Json::string(label)
      put_some(payload, "replaced_by", replaced_by.map(Json::string))
      "Deprecate"
    }
    Format(canonical~) => {
      payload["canonical"] = Json::boolean(canonical)
      "Format"
    }
  }
  let wrapper : Map[String, Json] = Map([])
  wrapper[name] = Json::object(payload)
  Json::object(wrapper)
}

///|
/// The fields of the record, as the object under its key.
pub fn Record::payload(self : Record) -> Json {
  let fields : Map[String, Json] = Map([])
  match self {
    Finding(f) => {
      fields["severity"] = severity_json(f.severity)
      fields["rule"] = Json::string(f.rule.to_string())
      put_subject(fields, f.subject)
      put_some(fields, "line", f.line.map(int_json))
      fields["message"] = Json::string(f.message)
      put_some(fields, "hint", f.hint.map(Json::string))
    }
    Summary(s) => {
      fields["errors"] = int_json(s.errors.to_int())
      fields["warnings"] = int_json(s.warnings.to_int())
      fields["info"] = int_json(s.info.to_int())
      fields["fails"] = Json::boolean(s.fails)
      fields["checked"] = int_json(s.checked.to_int())
    }
    Rule(r) => {
      fields["name"] = Json::string(r.name.to_string())
      fields["severity"] = severity_json(r.severity)
      fields["default_severity"] = severity_json(r.default_severity)
      fields["source"] = Json::string(r.source)
      fields["layer"] = Json::string(r.layer)
      fields["overridable"] = Json::boolean(r.overridable)
      put_some(
        fields,
        "replaces",
        r.replaces.map(n => Json::string(n.to_string())),
      )
      put_some(fields, "description", r.description.map(Json::string))
    }
    Profile(p) => {
      fields["name"] = Json::string(p.name)
      fields["description"] = Json::string(p.description)
      fields["keys"] = Json::array(p.keys.iter().map(Json::string).collect())
      fields["rules"] = Json::array(
        p.rules.iter().map(n => Json::string(n.to_string())).collect(),
      )
    }
    Test(t) => {
      fields["pack"] = Json::string(t.pack)
      fields["fixture"] = Json::string(t.fixture)
      fields["passed"] = Json::boolean(t.passed())
      fields["missing"] = Json::array(
        t.missing.iter().map(expected_json).collect(),
      )
      fields["unexpected"] = Json::array(
        t.unexpected.iter().map(expected_json).collect(),
      )
      put_some(fields, "error", t.error.map(Json::string))
    }
    Setting(s) => {
      fields["key"] = Json::string(s.key)
      fields["value"] = s.value
      fields["origin"] = Json::string(s.origin)
    }
    WebReady(w) => {
      fields["instance"] = w.instance.to_json()
      fields["version"] = w.version.to_json()
      fields["address"] = Json::string(w.address.to_string())
      fields["link"] = Json::string(w.link)
      put_some(fields, "project", w.project.map(id => id.to_json()))
    }
    TokenIssued(t) => {
      fields["instance"] = t.instance.to_json()
      fields["version"] = t.version.to_json()
      fields["address"] = Json::string(t.address.to_string())
      fields["code"] = Json::string(t.code.to_text())
      fields["expires_in_seconds"] = int_json(t.expires_in_seconds.to_int())
      fields["copied"] = Json::boolean(t.copied)
    }
    DesktopStarted(d) => {
      fields["instance"] = d.instance.to_json()
      fields["version"] = d.version.to_json()
      fields["address"] = Json::string(d.address.to_string())
      put_some(fields, "project", d.project.map(id => id.to_json()))
    }
    DesktopInstalled(d) => {
      fields["instance"] = d.instance.to_json()
      put_some(fields, "version", d.version.map(version => version.to_json()))
      fields["program"] = Json::string(d.program)
      fields["changed"] = Json::boolean(d.changed)
      put_some(fields, "replaced", d.replaced.map(version => version.to_json()))
    }
    ServerStatus(s) => {
      fields["instance"] = s.instance.to_json()
      fields["version"] = s.version.to_json()
      fields["address"] = Json::string(s.address.to_string())
      fields["views"] = int_json(s.views.to_int())
    }
    ServerStopped(s) => {
      fields["instance"] = s.instance.to_json()
      fields["was_running"] = Json::boolean(s.was_running)
    }
    Project(p) => {
      fields["id"] = p.id.to_json()
      fields["title"] = p.title.to_json()
      put_some(fields, "caption", p.caption.map(c => c.to_json()))
      fields["name"] = Json::string(p.name)
      fields["backend"] = p.backend.to_json()
      fields["path"] = Json::string(p.path)
      fields["folder"] = p.folder.to_json()
      fields["added"] = Json::string(time_text(p.added))
      put_some(
        fields,
        "opened",
        p.opened.map(time => Json::string(time_text(time))),
      )
    }
    ProjectRemoved(p) => {
      fields["id"] = p.id.to_json()
      fields["name"] = Json::string(p.name)
      fields["path"] = Json::string(p.path)
    }
    Workspace(w) => {
      fields["id"] = w.id.to_json()
      fields["project"] = w.project.to_json()
      fields["name"] = w.name.to_json()
      fields["backend"] = w.backend.to_json()
      fields["folder"] = w.folder.to_json()
      fields["position"] = w.position.to_json()
      fields["path"] = Json::string(w.path)
      put_some(
        fields,
        "opened",
        w.opened.map(time => Json::string(time_text(time))),
      )
      fields["default"] = Json::boolean(w.is_default)
    }
    WorkspaceSource(ws) => {
      fields["workspace"] = Json::string(ws.workspace.to_string())
      match ws.source {
        InTree(src) => {
          fields["id"] = Json::string(src.id.to_string())
          fields["name"] = Json::string(src.name.to_string())
          fields["origin_kind"] = Json::string("in_tree")
          fields["role"] = src.role.to_json()
          fields["adapter"] = Json::string(src.adapter.to_string())
          fields["location"] = src.location.to_json()
          fields["access"] = src.access.to_json()
          fields["path"] = Json::string(src.path)
          match src.status {
            Available => fields["status"] = Json::string("available")
            EscapesWorkspace =>
              fields["status"] = Json::string("escapes_workspace")
            Unavailable(reason) => {
              fields["status"] = Json::string("unavailable")
              fields["reason"] = Json::string(reason)
            }
          }
        }
        Mounted(Resolved(m)) => {
          fields["id"] = Json::string(m.id.to_string())
          fields["name"] = Json::string(m.name.to_string())
          fields["origin_kind"] = Json::string("mounted")
          fields["role"] = m.role.to_json()
          fields["mount_kind"] = Json::string(m.kind.to_string())
          fields["trust"] = m.trust.to_json()
          fields["origin"] = Json::string(m.origin.to_string())
          fields["access"] = m.access.to_json()
          fields["target"] = Json::string(m.target)
          fields["path"] = Json::string(m.resolved_path)
          match m.status {
            Available => fields["status"] = Json::string("available")
            Missing => fields["status"] = Json::string("missing")
            Unavailable(reason) => {
              fields["status"] = Json::string("unavailable")
              fields["reason"] = Json::string(reason)
            }
          }
        }
        Mounted(Refused(m)) => {
          fields["id"] = Json::string(m.id.to_string())
          fields["name"] = Json::string(m.name.to_string())
          fields["origin_kind"] = Json::string("mounted")
          put_some(fields, "role", m.role.map(r => r.to_json()))
          put_some(
            fields,
            "mount_kind",
            m.kind.map(k => Json::string(k.to_string())),
          )
          fields["trust"] = m.trust.to_json()
          fields["origin"] = Json::string(m.origin.to_string())
          put_some(fields, "target", m.target.map(Json::string))
          fields["status"] = Json::string("refused")
          fields["reason"] = Json::string(@core.mount_refusal_summary(m.reason))
          fields["refusal"] = m.reason.to_json()
        }
        Bundle(b) => {
          fields["id"] = Json::string(b.id.to_string())
          fields["name"] = Json::string(b.name.to_string())
          fields["origin_kind"] = Json::string("bundle")
          match b.kind {
            Okf(version~) => {
              fields["bundle_kind"] = Json::string("okf")
              fields["okf_version"] = Json::string(version)
            }
            Folder => fields["bundle_kind"] = Json::string("folder")
          }
          fields["container"] = container_json(b.container)
          fields["location"] = b.location.to_json()
          fields["found_by"] = Json::array(
            b.found_by.iter().map(id => Json::string(id.to_string())).collect(),
          )
          fields["access"] = b.access.to_json()
          fields["path"] = Json::string(b.path)
          match b.status {
            Available => fields["status"] = Json::string("available")
            EscapesContainer =>
              fields["status"] = Json::string("escapes_container")
            Unavailable(reason) => {
              fields["status"] = Json::string("unavailable")
              fields["reason"] = Json::string(reason)
            }
          }
        }
      }
    }
    WorkspaceSourceProblem(wp) => {
      fields["workspace"] = Json::string(wp.workspace.to_string())
      fields["problem"] = wp.problem.to_json()
    }
    DoctorCheck(d) => {
      fields["id"] = Json::string(d.id)
      fields["category"] = Json::string(d.category)
      fields["status"] = Json::string(d.status.wire_name())
      fields["summary"] = Json::string(d.summary)
      put_some(fields, "remediation", d.remediation.map(Json::string))
    }
    DoctorSummary(s) => {
      fields["passed"] = int_json(s.passed.to_int())
      fields["warned"] = int_json(s.warned.to_int())
      fields["failed"] = int_json(s.failed.to_int())
      fields["ok"] = Json::boolean(s.ok)
    }
    DeliveryRun(d) => {
      let run = d.run
      fields["project"] = d.project.to_json()
      fields["name"] = run.name.to_json()
      fields["kind"] = run.kind.to_json()
      fields["health"] = run.health.to_json()
      put_some(fields, "branch", run.branch.map(b => b.to_json()))
      fields["tasks"] = Json::array(
        run.changes.iter().map(c => c.to_json()).collect(),
      )
      put_some(fields, "size", run.size.map(s => s.to_json()))
      fields["last_commit_at"] = Json::string(time_text(run.last_commit_at))
      fields["pull_request"] = RunPullRequest::of_record(d).to_json()
      put_some(fields, "live", run.live.map(l => l.to_json()))
    }
    DeliveryParkedRun(d) => {
      let parked = d.parked
      fields["project"] = d.project.to_json()
      fields["name"] = parked.name().to_json()
      put_some(fields, "branch", parked.branch().map(b => b.to_json()))
      fields["last_commit_at"] = Json::string(time_text(parked.last_commit_at))
      fields["reason"] = parked.reason.to_json()
    }
    DeliveryLiveRun(d) => {
      let s = d.summary
      fields["project"] = d.project.to_json()
      fields["run_id"] = s.run_id.to_json()
      fields["binding"] = s.binding.to_json()
      fields["workflow"] = s.workflow.to_json()
      fields["workflow_digest"] = s.workflow_digest.to_json()
      fields["stage"] = s.stage.to_json()
      put_some(fields, "step", s.step.map(v => v.to_json()))
      fields["status"] = s.status.to_json()
      fields["version"] = Json::number(
        s.version.to_double(),
        repr=s.version.to_string(),
      )
      fields["open_blocked_count"] = int_json(s.open_blocked_count)
      fields["audit_count"] = int_json(s.audit_count)
      put_some(
        fields,
        "last_model_audit",
        s.last_model_audit.map(a => a.to_json()),
      )
      fields["created_at"] = Json::string(time_text(s.created_at))
      fields["updated_at"] = Json::string(time_text(s.updated_at))
      put_some(fields, "policy", d.policy.map(p => p.to_json()))
      if !d.open_blocked_items.is_empty() {
        fields["open_blocked_items"] = Json::array(
          d.open_blocked_items.iter().map(i => i.to_json()).collect(),
        )
      }
      if !d.resolved_blocked_items.is_empty() {
        fields["resolved_blocked_items"] = Json::array(
          d.resolved_blocked_items.iter().map(i => i.to_json()).collect(),
        )
      }
      if !d.children.is_empty() {
        fields["children"] = Json::array(
          d.children.iter().map(c => c.to_json()).collect(),
        )
      }
      if d.workflow_drifted {
        fields["workflow_drifted"] = Json::boolean(true)
      }
    }
    TriggerEdit(edit) => fields["edit"] = ToJson::to_json(edit)
    TriggerEntry(entry) => fields["entry"] = ToJson::to_json(entry)
    Improvement(report) => fields["report"] = ToJson::to_json(report)
    TriggerReceipt(receipt) => fields["receipt"] = ToJson::to_json(receipt)
    DeliveryRunAudit(d) => {
      fields["project"] = d.project.to_json()
      fields["run_id"] = d.run_id.to_json()
      fields["sequence"] = Json::number(
        d.entry.sequence.to_double(),
        repr=d.entry.sequence.to_string(),
      )
      fields["recorded_at"] = Json::string(time_text(d.entry.recorded_at))
      fields["detail"] = d.entry.detail.to_json()
    }
    Product(p) => {
      fields["project"] = p.project.to_json()
      fields["workspace"] = Json::string(p.workspace.to_string())
      // Each union uses the JSON of its type (design REC-7).
      fields["kind"] = p.kind().to_json()
      fields["title"] = Json::string(p.title)
      fields["description"] = Json::string(p.description)
      fields["bundle_label"] = Json::string(p.bundle_label)
      fields["document_path"] = Json::string(p.document_path)
      put_some(fields, "version", p.version.map(Json::string))
      put_some(
        fields,
        "versioning_strategy",
        p.versioning_strategy.map(v => v.to_json()),
      )
      put_some(fields, "lifecycle", p.lifecycle.map(l => l.to_json()))
      put_some(fields, "owner", p.owner.map(Json::string))
      match p.shape {
        Declared(suite~, member_products~, ..) => {
          put_some(fields, "suite", suite.map(s => s.to_json()))
          fields["member_products"] = Json::array(
            member_products.iter().map(m => m.to_json()).collect(),
          )
        }
        StandaloneComponent => fields["member_products"] = Json::array([])
      }
      fields["attributes"] = Json::array(
        p.attributes.iter().map(a => a.to_json()).collect(),
      )
      fields["charter"] = p.charter.to_json()
      fields["requirements"] = Json::array(
        p.requirements.iter().map(r => r.to_json()).collect(),
      )
      fields["connections"] = Json::array(
        p.connections.iter().map(c => c.to_json()).collect(),
      )
      fields["components"] = Json::array(
        p.components().iter().map(component_summary_json).collect(),
      )
      fields["problem_count"] = int_json(p.problem_count.to_int())
      if !p.shared_components.is_empty() {
        fields["shared_components"] = Json::array(
          p.shared_components.iter().map(r => r.to_json()).collect(),
        )
      }
      if !p.source_paths.is_empty() {
        fields["source_paths"] = Json::array(
          p.source_paths.iter().map(Json::string).collect(),
        )
      }
      put_some(
        fields,
        "policy_summary",
        p.policy_summary.map(ps => ps.to_json()),
      )
      if p.archived {
        fields["archived"] = Json::boolean(true)
      }
      put_some(fields, "archived_at", p.archived_at.map(Json::string))
      put_some(fields, "archived_note", p.archived_note.map(Json::string))
      put_some(fields, "declared_type", p.declared_type.map(t => t.to_json()))
    }
    ProductCapability(c) => {
      fields["project"] = c.project.to_json()
      fields["workspace"] = Json::string(c.workspace.to_string())
      fields["title"] = Json::string(c.title)
      fields["description"] = Json::string(c.description)
      fields["bundle_label"] = Json::string(c.bundle_label)
      fields["document_path"] = Json::string(c.document_path)
      put_some(fields, "availability", c.availability.map(a => a.to_json()))
      fields["components"] = Json::array(
        c.components.iter().map(r => r.to_json()).collect(),
      )
      fields["source_paths"] = Json::array(
        c.source_paths.iter().map(Json::string).collect(),
      )
      fields["linked_documents"] = Json::array(
        c.linked_documents.iter().map(r => r.to_json()).collect(),
      )
      fields["attributes"] = Json::array(
        c.attributes.iter().map(a => a.to_json()).collect(),
      )
      put_some(
        fields,
        "policy_summary",
        c.policy_summary.map(ps => ps.to_json()),
      )
      fields["problem_count"] = int_json(c.problem_count.to_int())
      if c.archived {
        fields["archived"] = Json::boolean(true)
      }
      put_some(fields, "archived_at", c.archived_at.map(Json::string))
      put_some(fields, "archived_note", c.archived_note.map(Json::string))
      put_some(fields, "declared_type", c.declared_type.map(t => t.to_json()))
    }
    ProductPolicyBaseline(b) => {
      fields["project"] = b.project.to_json()
      fields["workspace"] = Json::string(b.workspace.to_string())
      fields["policy_summary"] = b.policy_summary.to_json()
    }
    ProductMutation(m) => {
      fields["project"] = m.project.to_json()
      fields["workspace"] = Json::string(m.workspace.to_string())
      fields["action"] = Json::string(m.action.wire_name())
      put_some(fields, "bundle_label", m.bundle_label.map(Json::string))
      put_some(fields, "document_path", m.document_path.map(Json::string))
      put_some(fields, "trash_id", m.trash_id.map(Json::string))
      fields["written_files"] = Json::array(
        m.written_files.iter().map(Json::string).collect(),
      )
    }
    PlanningRoadmap(r) => put_planning(fields, r)
    PlanningMilestone(m) => put_planning(fields, m)
    PlanningWorkstream(w) => put_planning(fields, w)
    ProductTrash(t) => {
      let e = t.entry
      fields["project"] = t.project.to_json()
      fields["workspace"] = Json::string(t.workspace.to_string())
      fields["id"] = Json::string(e.id)
      fields["kind"] = Json::string(
        match e.kind {
          Product => "product"
          Suite => "suite"
          Component => "component"
        },
      )
      fields["title"] = Json::string(e.title)
      fields["bundle_label"] = Json::string(e.bundle_label)
      fields["document_path"] = Json::string(e.document_path)
      fields["was_archived"] = Json::boolean(e.was_archived)
      fields["trashed_at"] = Json::string(e.trashed_at)
      fields["files"] = Json::array(
        e.files
        .iter()
        .map(f => {
          Json::object(
            Map([
              ("original_path", Json::string(f.original_path)),
              ("fingerprint", Json::string(f.fingerprint)),
            ]),
          )
        })
        .collect(),
      )
    }
    WorkflowPack(w) => {
      fields["workspace"] = Json::string(w.workspace.to_string())
      fields["name"] = Json::string(w.name.to_string())
      fields["title"] = Json::string(w.title)
      put_some(fields, "description", w.description.map(Json::string))
      fields["kind"] = Json::string(w.kind.label())
      put_some(
        fields,
        "extends",
        w.extends.map(e => Json::string(e.to_string())),
      )
      fields["layer"] = Json::string(w.layer.label())
      fields["source"] = w.source.to_json()
      fields["active"] = Json::boolean(w.active)
      match w.shape {
        Summary(stage_count~, nested_count~) => {
          fields["stage_count"] = int_json(stage_count.to_int())
          fields["nested_count"] = int_json(nested_count.to_int())
        }
        Detail(score_floor~, initial~, stages~, transitions~) => {
          let mut nested_total = 0
          for s in stages {
            nested_total = nested_total + s.nested_workflows.length()
          }
          fields["stage_count"] = int_json(stages.length())
          fields["nested_count"] = int_json(nested_total)
          put_some(fields, "score_floor", score_floor.map(sf => sf.to_json()))
          put_some(fields, "initial", initial.map(id => id.to_json()))
          fields["stages"] = Json::array(
            stages.iter().map(s => s.to_json()).collect(),
          )
          fields["transitions"] = Json::array(
            transitions.iter().map(t => t.to_json()).collect(),
          )
        }
      }
    }
    WorkflowEffective(e) => {
      let wf = e.workflow
      fields["workspace"] = Json::string(e.workspace.to_string())
      fields["name"] = wf.name.to_json()
      fields["title"] = Json::string(wf.title)
      fields["score_floor"] = wf.score_floor.to_json()
      fields["stages"] = Json::array(
        wf.stages.iter().map(s => s.to_json()).collect(),
      )
      fields["transitions"] = Json::array(
        wf.transitions.iter().map(t => t.to_json()).collect(),
      )
      fields["children"] = Json::array(
        wf.children.iter().map(c => c.to_json()).collect(),
      )
      fields["gates"] = Json::array(
        wf.gates.iter().map(g => g.to_json()).collect(),
      )
      fields["problems"] = Json::array(
        wf.problems.iter().map(p => p.to_json()).collect(),
      )
      fields["applied"] = Json::array(
        e.applied.iter().map(a => a.to_json()).collect(),
      )
    }
    WorkflowFinding(wf) => {
      put_some(fields, "pack", wf.pack.map(Json::string))
      put_some(fields, "stage", wf.stage.map(Json::string))
      fields["code"] = Json::string(wf.code)
      fields["message"] = Json::string(wf.message)
      put_some(fields, "source", wf.source.map(s => s.to_json()))
    }
    WorkflowValidation(v) => {
      fields["workspace"] = Json::string(v.workspace.to_string())
      fields["packs_checked"] = int_json(v.packs_checked.to_int())
      fields["findings"] = int_json(v.findings.to_int())
      fields["valid"] = Json::boolean(v.valid)
    }
    IntentSyncStatus(s) => {
      fields["workspace"] = Json::string(s.workspace.to_string())
      fields["link"] = s.item.link.to_json()
      fields["drift"] = s.item.drift.to_json()
      put_some(
        fields,
        "current_product_fingerprint",
        s.item.current_product_fingerprint.map(Json::string),
      )
      put_some(
        fields,
        "current_framework_fingerprint",
        s.item.current_framework_fingerprint.map(Json::string),
      )
      put_some(
        fields,
        "product_exact_digest",
        s.item.product_exact_digest.map(Json::string),
      )
      put_some(
        fields,
        "framework_exact_digest",
        s.item.framework_exact_digest.map(Json::string),
      )
      put_some(
        fields,
        "relocated_product_path",
        s.item.relocated_product_path.map(Json::string),
      )
      put_some(
        fields,
        "relocation_candidate",
        s.item.relocation_candidate.map(Json::string),
      )
    }
    IntentSyncPlan(p) => {
      fields["workspace"] = Json::string(p.workspace.to_string())
      fields["operation"] = Json::string(p.operation)
      fields["link"] = p.link.to_json()
      put_some(fields, "drift", p.drift.map(d => d.to_json()))
      put_some(fields, "draft_digest", p.draft_digest.map(Json::string))
      put_some(
        fields,
        "product_exact_digest",
        p.product_exact_digest.map(Json::string),
      )
      put_some(
        fields,
        "framework_exact_digest",
        p.framework_exact_digest.map(Json::string),
      )
      fields["writes"] = Json::array(
        p.writes.iter().map(w => w.to_json()).collect(),
      )
      fields["expected_tokens"] = Json::array(
        p.expected_tokens.iter().map(t => t.to_json()).collect(),
      )
      fields["approval_required"] = Json::boolean(p.approval_required)
      fields["dry_run"] = Json::boolean(p.dry_run)
    }
    IntentSyncConflict(c) => {
      fields["workspace"] = Json::string(c.workspace.to_string())
      fields["product_path"] = Json::string(c.product_path)
      fields["section"] = c.conflict.section.to_json()
      fields["summary"] = Json::string(c.conflict.summary)
      fields["product_excerpt"] = Json::string(c.conflict.product_excerpt)
      fields["framework_excerpt"] = Json::string(c.conflict.framework_excerpt)
    }
    IntentSyncResult(r) => {
      fields["workspace"] = Json::string(r.workspace.to_string())
      fields["operation"] = Json::string(r.operation)
      fields["link"] = r.link.to_json()
      fields["written_files"] = Json::array(
        r.written_files.iter().map(Json::string).collect(),
      )
      put_some(fields, "draft_digest", r.draft_digest.map(Json::string))
    }
    DictionaryTerm(t) => {
      fields["iri"] = Json::string(t.iri)
      fields["label"] = Json::string(t.label)
      fields["kind"] = Json::string(term_kind_name(t.kind))
      fields["deprecated"] = Json::boolean(t.deprecated)
      fields["alt_labels"] = Json::array(
        t.alt_labels.iter().map(Json::string).collect(),
      )
      fields["origin"] = Json::string(graph_origin_name(t.origin))
      fields["graph"] = Json::string(t.graph)
      put_some(fields, "definition", t.definition.map(Json::string))
      if !t.replaced_by.is_empty() {
        fields["replaced_by"] = Json::array(
          t.replaced_by.iter().map(Json::string).collect(),
        )
      }
      put_some(fields, "file", t.file.map(Json::string))
    }
    DictionaryWrite(w) => {
      fields["file"] = Json::string(w.file)
      fields["changed"] = Json::boolean(w.changed)
      fields["change"] = dictionary_change_json(w.change)
    }
    DictionaryFinding(f) => {
      fields["file"] = Json::string(f.file)
      fields["line"] = int_json(f.line.to_int())
      fields["label"] = Json::string(f.label)
      fields["kind"] = Json::string(occurrence_kind_name(f.kind))
      fields["iri"] = Json::string(f.iri)
      fields["excerpt"] = Json::string(f.excerpt)
      if f.preferred is Some(preferred) {
        fields["preferred"] = Json::string(preferred.label)
        fields["preferred_iri"] = Json::string(preferred.iri)
      }
    }
    DictionaryAudit(a) => {
      fields["files"] = int_json(a.files.to_int())
      fields["findings"] = int_json(a.findings.to_int())
    }
    DictionaryProblem(p) => fields["message"] = Json::string(p.message)
    ToolSummary(s) =>
      match s.to_json() {
        Object(obj) =>
          for k, v in obj {
            fields[k] = v
          }
        _ => ()
      }
    ToolDescription(d) =>
      match d.to_json() {
        Object(obj) =>
          for k, v in obj {
            fields[k] = v
          }
        _ => ()
      }
    DryReport(report) => fields["assessment"] = report
    DecisionReplay(d) => {
      put_some(fields, "item_slug", d.item_slug.map(Json::string))
      fields["policy_id"] = Json::string(d.evidence.policy_id)
      fields["policy_digest"] = Json::string(d.evidence.policy_digest)
      fields["input_digest"] = Json::string(d.evidence.input_digest)
      fields["canonical_input_json"] = Json::string(
        d.evidence.canonical_input_json,
      )
      fields["allow"] = Json::boolean(d.evidence.allow)
      fields["advisory_only_dry"] = Json::boolean(d.evidence.advisory_only_dry)
      fields["verification"] = d.verification.to_json()
      fields["mandatory_checks"] = Json::array(
        d.evidence.mandatory_checks.iter().map(c => c.to_json()).collect(),
      )
      fields["advisory_checks"] = Json::array(
        d.evidence.advisory_checks.iter().map(c => c.to_json()).collect(),
      )
      fields["blocking_reasons"] = Json::array(
        d.evidence.blocking_reasons.iter().map(Json::string).collect(),
      )
      fields["advisory_reasons"] = Json::array(
        d.evidence.advisory_reasons.iter().map(Json::string).collect(),
      )
      fields["reviews_summary"] = d.evidence.reviews_summary.to_json()
    }
    WorkProject(item) => fields["item"] = ToJson::to_json(item)
    WorkDiscussion(item) => fields["item"] = ToJson::to_json(item)
    WorkActions(item) => fields["item"] = ToJson::to_json(item)
    WorkItem(item) => fields["item"] = item.to_json()
    WorkflowLedgerDiscovery(d) => {
      fields["project"] = d.project.to_json()
      fields["discovery_id"] = d.discovery_id.to_json()
      fields["title"] = d.title.to_json()
      fields["lifecycle"] = d.lifecycle.to_json()
      put_some(
        fields,
        "current_revision",
        d.current_revision.map(r => r.to_json()),
      )
      put_some(
        fields,
        "latest_handoff_revision",
        d.latest_handoff_revision.map(r => r.to_json()),
      )
      fields["revision_count"] = int_json(d.revision_count.to_int())
      fields["handoff_count"] = int_json(d.handoff_count.to_int())
      fields["freshness"] = d.freshness.to_json()
      fields["created_at"] = Json::string(time_text(d.created_at))
      fields["updated_at"] = Json::string(time_text(d.updated_at))
      put_some(fields, "producer", d.producer.map(p => p.to_json()))
      put_some(fields, "source_ref", d.source_ref.map(s => s.to_json()))
      put_some(fields, "rationale", d.rationale.map(r => r.to_json()))
      if !d.revisions.is_empty() {
        fields["revisions"] = Json::array(
          d.revisions.iter().map(r => r.to_json()).collect(),
        )
      }
      if !d.handoffs.is_empty() {
        fields["handoffs"] = Json::array(
          d.handoffs.iter().map(h => h.to_json()).collect(),
        )
      }
      if !d.decisions.is_empty() {
        fields["decisions"] = Json::array(
          d.decisions.iter().map(e => e.to_json()).collect(),
        )
      }
    }
    WorkflowLedgerLinks(l) => {
      fields["project"] = l.project.to_json()
      fields["effort_count"] = int_json(l.effort_count.to_int())
      fields["active_link_count"] = int_json(l.active_link_count.to_int())
      fields["discrepancy_count"] = int_json(l.discrepancy_count.to_int())
      fields["freshness"] = l.freshness.to_json()
      fields["efforts"] = Json::array(
        l.efforts.iter().map(e => e.to_json()).collect(),
      )
      fields["links"] = Json::array(
        l.links.iter().map(e => e.to_json()).collect(),
      )
      fields["observations"] = Json::array(
        l.observations.iter().map(e => e.to_json()).collect(),
      )
      fields["discrepancies"] = Json::array(
        l.discrepancies.iter().map(e => e.to_json()).collect(),
      )
      fields["corrections"] = Json::array(
        l.corrections.iter().map(e => e.to_json()).collect(),
      )
      fields["releases"] = Json::array(
        l.releases.iter().map(e => e.to_json()).collect(),
      )
    }
    WorkflowLedgerPublicationPreview(p) => {
      fields["project"] = p.project.to_json()
      fields["branch"] = p.branch.to_json()
      fields["workspace"] = p.workspace.to_json()
      fields["selection"] = p.selection.to_json()
      fields["selection_digest"] = p.selection_digest.to_json()
      fields["batch_count"] = int_json(p.batch_count.to_int())
      fields["excluded_count"] = int_json(p.excluded_count.to_int())
      fields["already_published_count"] = int_json(
        p.already_published_count.to_int(),
      )
      fields["already_pending_count"] = int_json(
        p.already_pending_count.to_int(),
      )
      fields["batches"] = Json::array(
        p.batches.iter().map(b => b.to_json()).collect(),
      )
      fields["excluded"] = Json::array(
        p.excluded.iter().map(e => e.to_json()).collect(),
      )
      fields["verified_at"] = p.verified_at.to_json()
    }
    WorkflowLedgerPublicationStatus(s) => {
      fields["project"] = s.project.to_json()
      fields["journal_configured"] = Json::boolean(s.journal_configured)
      put_some(fields, "branch", s.branch.map(b => b.to_json()))
      fields["adapter_available"] = Json::boolean(s.adapter_available)
      put_some(
        fields,
        "adapter_unavailable_reason",
        s.adapter_unavailable_reason.map(Json::string),
      )
      fields["publication_state"] = s.publication_state.to_json()
      put_some(
        fields,
        "published_commit_id",
        s.published_commit_id.map(c => c.to_json()),
      )
      fields["published_stream_count"] = int_json(
        s.published_stream_count.to_int(),
      )
      fields["published_fact_count"] = int_json(s.published_fact_count.to_int())
      fields["pending_export_ids"] = Json::array(
        s.pending_export_ids.iter().map(id => id.to_json()).collect(),
      )
      fields["conflicts"] = Json::array(
        s.conflicts.iter().map(c => c.to_json()).collect(),
      )
      fields["receipts"] = Json::array(
        s.receipts.iter().map(r => r.to_json()).collect(),
      )
      fields["verified_at"] = s.verified_at.to_json()
    }
    WorkflowLedgerReportHandoffs(r) => put_object_fields(fields, r.to_json())
    WorkflowLedgerReportProgress(r) => put_object_fields(fields, r.to_json())
    WorkflowLedgerReportOutcomes(r) => put_object_fields(fields, r.to_json())
    WorkflowLedgerReportHistory(r) => put_object_fields(fields, r.to_json())
    WorkflowLedgerCheck(c) => put_object_fields(fields, c.to_json())
    WorkflowLedgerRepairPreview(p) => put_object_fields(fields, p.to_json())
    WorkflowLedgerRepairConfirm(c) => put_object_fields(fields, c.to_json())
    WorkflowLedgerRepairUndo(u) => put_object_fields(fields, u.to_json())
    WorkflowLedgerReportIndex(s) => put_object_fields(fields, s.to_json())
    WorkflowLedgerArchiveCompletion(c) => put_object_fields(fields, c.to_json())
    WorkflowLedgerArchiveHold(h) => put_object_fields(fields, h.to_json())
    WorkflowLedgerArchivePreview(p) => put_object_fields(fields, p.to_json())
    WorkflowLedgerArchiveSummary(s) => put_object_fields(fields, s.to_json())
    WorkflowLedgerArchiveCompaction(c) => put_object_fields(fields, c.to_json())
    WorkflowLedgerArchiveDetail(d) => put_object_fields(fields, d.to_json())
    WorkflowLedgerArchiveRestoration(r) =>
      put_object_fields(fields, r.to_json())
    AttestationRecord(a) => put_object_fields(fields, a.to_json())
    AttestationVerification(v) => put_object_fields(fields, v.to_json())
    AttestationPublish(p) => put_object_fields(fields, p.to_json())
    ReleaseStatus(s) => put_object_fields(fields, s.to_json())
    ReleaseChannels(c) => put_object_fields(fields, c.to_json())
    ReleaseVersion(v) => put_object_fields(fields, v.to_json())
    FlagRecord(f) => put_object_fields(fields, f.to_json())
    FlagEvaluation(e) => put_object_fields(fields, e.to_json())
    FlagPublish(p) => put_object_fields(fields, p.to_json())
    ToolResult(r) => {
      fields["tool"] = Json::string(r.tool)
      fields["result"] = r.result
    }
    Error(e) => {
      fields["message"] = Json::string(e.message)
      put_some(fields, "path", e.path.map(Json::string))
      put_some(
        fields,
        "partial_sync_failure",
        e.partial_sync_failure.map(p => p.to_json()),
      )
    }
  }
  Json::object(fields)
}

///|
/// The line as a JSON object: `v` first, then the record type key.
pub fn Line::to_json(self : Line) -> Json {
  let fields : Map[String, Json] = Map([])
  fields["v"] = Json::string(self.version.to_string())
  fields[self.record.record_type().key()] = self.record.payload()
  Json::object(fields)
}

///|
/// The line as JSONL text, without the line break.
pub fn Line::to_text(self : Line) -> String {
  self.to_json().stringify()
}
