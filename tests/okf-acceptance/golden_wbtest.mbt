///|
test "discovery matches morphir kb list" {
  let knowledge = morphir_knowledge()
  let golden = read_golden("list.json")
  guard golden is { "bundles": Array(bundles), .. } else { fail("bad golden") }
  let expected = bundles.map(b => {
    guard b
      is {
        "label": String(label),
        "group": String(group),
        "okfVersion": String(version),
        "concepts": Number(concepts, ..),
        "subIndexes": Number(sub, ..),
        "hasLog": hasLog,
        ..
      } else {
      fail("bad bundle")
    }
    (
      label,
      group,
      version,
      concepts.to_int(),
      sub.to_int(),
      hasLog == Json::boolean(true),
    )
  })
  let actual = knowledge
    .bundles()
    .map(b => {
      (
        b.label().to_string(),
        b.group().join("/"),
        b.okf_version().map(v => v.to_string()).unwrap_or(""),
        b.concepts().length(),
        b.indexes().filter(d => d.kind() is SubIndex).length(),
        b.root_log() is Some(_),
      )
    })
    .iter()
    .collect()
  assert_eq(actual, expected)
  assert_eq(knowledge.strays().length(), 0)
}

///|
/// The golden findings of `morphir kb check` for the given checks, as
/// (severity, check, path, line).
fn golden_findings(
  checks : Array[String],
) -> Array[(String, String, String, Int32)] raise {
  guard read_golden("check.json") is { "findings": Array(findings), .. } else {
    fail("bad golden")
  }
  let out = []
  for f in findings {
    guard f
      is {
        "severity": String(severity),
        "check": String(check),
        "path": String(path),
        "line": line,
        ..
      } else {
      fail("bad finding")
    }
    if checks.contains(check) {
      let line = match line {
        Number(n, ..) => n.to_int()
        _ => 0
      }
      out.push((severity, check, path, line))
    }
  }
  out.sort()
  out
}

///|
/// The path of a finding subject in the form that `morphir kb check` prints.
fn morphir_path(subject : @knowledge.FindingSubject) -> String {
  match subject {
    InBundle(label, path) =>
      "kb/bundles/" + label.to_string() + path.to_string()
    Stray(path) => "kb/" + path.to_string()
    ProfileSubject(name) => "profile:" + name
    PackSubject(path) => "pack:" + path
    ConfigSubject => "config"
  }
}

///|
fn as_morphir_rows(
  report : @knowledge.Report,
  checks : Array[String],
) -> Array[(String, String, String, Int32)] {
  let out = []
  for f in report.findings() {
    if checks.contains(f.rule.to_string()) {
      out.push(
        (
          f.severity.to_string(),
          f.rule.to_string(),
          morphir_path(f.subject),
          f.line.unwrap_or(0),
        ),
      )
    }
  }
  out.sort()
  out
}

///|
test "broken links and drift match morphir kb check" {
  let knowledge = morphir_knowledge()
  let checks = ["link-broken", "index-description-drift"]
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v02_conformance(), @knowledge.advisory()],
    @okf.FixedClock::at("2026-10-23T00:00:00Z"),
    config=@knowledge.ValidationConfig(overrides=[
      (@knowledge.RuleName("link-broken"), Error),
    ]),
  )
  assert_eq(as_morphir_rows(report, checks), golden_findings(checks))
  assert_eq(report.count(Error), 32)
}

///|

///|
fn read_sample_golden(name : String) -> Json raise {
  let set = load_fixture("okf-fixtures/okf-samples/golden")
  guard set.get(@okf.StorePath(name)) is Some(entry) else {
    fail("missing golden \{name}")
  }
  @json.parse(entry.content.text())
}

///|
test "the OKF v0.3 sample bundles match upstream validate and scan golden snapshots" {
  let now_text = "2026-10-23T00:00:00Z"
  let clock = @okf.FixedClock::at(now_text)
  for name in ["acme_retail", "ga4", "crypto_bitcoin", "stackoverflow"] {
    let set = load_fixture("okf-fixtures/okf-samples/" + name)
    let bundle = @okf.load_bundle(set, label=@okf.BundleLabel(name))
    let knowledge = @okf.Knowledge([bundle])

    // 1. Validate conformance against upstream validate.py golden snapshot.
    let val_golden = read_sample_golden(name + ".validate.json")
    guard val_golden is { "errors": Number(expected_errors, ..), .. } else {
      fail("bad validate golden for \{name}")
    }
    let report = @knowledge.validate(
      knowledge,
      [@knowledge.okf_v03_conformance()],
      clock,
    )
    assert_eq(report.count(Error), expected_errors.to_int(), msg=name)

    // 2. Compare bundle metadata, concepts, trust tiers, status, freshness, and
    //    superseded_by replacements against upstream scan.py golden snapshot.
    let scan_golden = read_sample_golden(name + ".scan.json")
    guard scan_golden
      is {
        "okf_version": String(expected_version),
        "bundle": { "title": expected_title, "description": expected_desc, .. },
        "concepts": Array(expected_concepts),
        ..
      } else {
      fail("bad scan golden for \{name}")
    }
    assert_eq(
      bundle.okf_version().map(v => v.to_string()),
      Some(expected_version),
      msg=name,
    )
    let json_opt_str = (j : Json) => {
      match j {
        String(s) => Some(s)
        _ => None
      }
    }
    assert_eq(bundle.title(), json_opt_str(expected_title), msg=name)
    assert_eq(bundle.description(), json_opt_str(expected_desc), msg=name)

    let expected_rows = expected_concepts.map(c => {
      guard c
        is {
          "id": String(id),
          "type": String(concept_type),
          "trust": String(trust),
          "status": String(status),
          "current": current,
          "stale": stale,
          "replacement_id": replacement,
          ..
        } else {
        fail("bad concept in \{name}")
      }
      (
        id,
        concept_type,
        trust,
        status,
        current == Json::boolean(true),
        stale == Json::boolean(true),
        json_opt_str(replacement).unwrap_or(""),
      )
    })
    expected_rows.sort()

    let actual_rows = bundle
      .concepts()
      .map(doc => {
        let meta = doc.metadata()
        let id = doc.concept_id().map(c => c.to_string()).unwrap_or("")
        let concept_type = doc
          .concept_type()
          .map(t => t.to_string())
          .unwrap_or("")
        let trust = tier_name(meta.trust_tier(options=bundle.options()))
        let eff = meta.effective_status(options=bundle.options())
        let status = eff.map(s => s.to_string()).unwrap_or("")
        let current = eff.map(s => s.is_current()).unwrap_or(false)
        let stale = meta.is_stale(clock.instant, options=bundle.options())
        let replacement = bundle
          .replacement_of(doc)
          .bind(r => r.concept_id())
          .map(c => c.to_string())
          .unwrap_or("")
        (id, concept_type, trust, status, current, stale, replacement)
      })
    actual_rows.sort()
    assert_eq(actual_rows, expected_rows, msg=name)
  }
}
