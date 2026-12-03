///|
fn int_json(n : Int32) -> Json {
  Json::number(n.to_double())
}

///|
fn severity_json(s : @okf.Severity) -> Json {
  Json::string(s.to_string())
}

///|
fn put_some(fields : Map[String, Json], key : String, value : Json?) -> Unit {
  if value is Some(v) {
    fields[key] = v
  }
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
      fields["address"] = Json::string(w.address)
      fields["link"] = Json::string(w.link)
      put_some(fields, "project", w.project.map(id => id.to_json()))
    }
    ServerStatus(s) => {
      fields["instance"] = s.instance.to_json()
      fields["version"] = s.version.to_json()
      fields["address"] = Json::string(s.address)
      fields["views"] = int_json(s.views.to_int())
    }
    ServerStopped(s) => {
      fields["instance"] = s.instance.to_json()
      fields["was_running"] = Json::boolean(s.was_running)
    }
    Error(e) => {
      fields["message"] = Json::string(e.message)
      put_some(fields, "path", e.path.map(Json::string))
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
