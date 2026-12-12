///|
/// Canonical text and JSON renderers for `PortReport`.

///|
/// Render `report` as human-readable text for standard output.
/// Problem lines are emitted separately on standard error by the CLI shell.
pub fn render_text(report : PortReport) -> String {
  let lines : Array[String] = []
  lines.push("\{report.command().as_str()}: \{report.manifest_path().text()}")
  let src = report.source()
  let tag_part = match src.tag() {
    Some(tag) => " (tag \{tag.text()})"
    None => ""
  }
  lines.push(
    "source: \{src.repository().text()} @ \{src.commit().text()}\{tag_part}",
  )
  if report.compare() is Some(cmp) {
    lines.push("compare: \{cmp.rev().text()} (\{cmp.commit().text()})")
    if cmp.equals_pin() {
      lines.push(
        "note: compared commit equals pinned commit; pass an upstream branch ref (for example origin/main after fetching) to detect newer specs",
      )
    }
  }
  let counts = report.counts()
  lines.push("total: \{counts.total()}")
  lines.push("ported: \{counts.ported()}")
  lines.push("partial: \{counts.partial()}")
  lines.push("in_progress: \{counts.in_progress()}")
  lines.push("not_started: \{counts.not_started()}")
  lines.push("out_of_scope: \{counts.out_of_scope()}")
  if !report.drift().is_empty() {
    lines.push("drift:")
    for item in report.drift() {
      lines.push("  \{item.capability().text()}: \{item.change().as_str()}")
    }
  }
  lines.join("\n")
}

///|
fn whole(value : Int32) -> Json {
  Json::number(value.to_double())
}

///|
fn optional_string_json(value : String?) -> Json {
  match value {
    Some(text) => Json::string(text)
    None => Json::null()
  }
}

///|
fn source_json(pin : SourcePin) -> Json {
  {
    "repository": Json::string(pin.repository().text()),
    "tag": optional_string_json(pin.tag().map(t => t.text())),
    "commit": Json::string(pin.commit().text()),
  }
}

///|
fn compare_json(compare : CompareInfo?) -> Json {
  match compare {
    None => Json::null()
    Some(info) =>
      {
        "ref": Json::string(info.rev().text()),
        "commit": Json::string(info.commit().text()),
        "equals_pin": Json::boolean(info.equals_pin()),
      }
  }
}

///|
fn counts_json(counts : ParityCounts) -> Json {
  {
    "total": whole(counts.total()),
    "ported": whole(counts.ported()),
    "partial": whole(counts.partial()),
    "in_progress": whole(counts.in_progress()),
    "not_started": whole(counts.not_started()),
    "out_of_scope": whole(counts.out_of_scope()),
  }
}

///|
fn capability_json(entry : ParityEntry) -> Json {
  {
    "source": Json::string(entry.source().text()),
    "target": optional_string_json(entry.status().target().map(c => c.text())),
    "status": Json::string(entry.status().name()),
    "wave": optional_string_json(entry.wave().map(w => w.text())),
    "modules": Json::array(
      entry.modules().iter().map(m => Json::string(m.text())).collect(),
    ),
    "note": optional_string_json(entry.status().note_text()),
  }
}

///|
fn drift_json(entry : DriftEntry) -> Json {
  {
    "capability": Json::string(entry.capability().text()),
    "change": Json::string(entry.change().as_str()),
  }
}

///|
fn problem_json(problem : PortProblem) -> Json {
  {
    "code": Json::string(problem.code()),
    "capability": Json::string(problem.capability().text()),
    "message": Json::string(problem.message()),
  }
}

///|
/// Render `report` as one compact JSON object with keys in exact contract order:
/// `tool`, `version`, `command`, `repository`, `manifest`, `ok`, `source`, `compare`,
/// `counts`, `capabilities`, `drift`, `problems`.
pub fn render_json(report : PortReport, tool : @extension.Tool) -> Json {
  {
    "tool": Json::string(tool.name()),
    "version": Json::string(tool.version().to_string()),
    "command": Json::string(report.command().as_str()),
    "repository": Json::string(report.repository()),
    "manifest": Json::string(report.manifest_path().text()),
    "ok": Json::boolean(report.ok()),
    "source": source_json(report.source()),
    "compare": compare_json(report.compare()),
    "counts": counts_json(report.counts()),
    "capabilities": Json::array(
      report.capabilities().iter().map(capability_json).collect(),
    ),
    "drift": Json::array(report.drift().iter().map(drift_json).collect()),
    "problems": Json::array(
      report.problems().iter().map(problem_json).collect(),
    ),
  }
}
