///|
let decisions : Array[(String, String)] = [
  (
    "w/docs/index.md", "---\nokf_version: \"0.3\"\ntitle: Design\ndescription: Decisions\n---\n* [Use YAML](/decisions/0001.md) - Use YAML\n* [Use TOML](/decisions/0002.md) - Use TOML\n",
  ),
  (
    "w/docs/decisions/0001.md", "---\ntype: Decision\ntitle: Use YAML\ndescription: Use YAML\n---\nSee [the intent](/intents/0009.md) and [two](/decisions/0002.md).\n",
  ),
  (
    "w/docs/decisions/0002.md", "---\ntype: Decision\ntitle: Use TOML\ndescription: Use TOML\ntags: [platform]\n---\n",
  ),
]

///|
let owner_pack : String =
  #|pack: house
  #|vocabulary:
  #|  - key: owner
  #|rules:
  #|  - name: decision-needs-owner
  #|    severity: error
  #|    select: { type: Decision }
  #|    require: { fields: [owner] }
  #|

///|
/// The records of a JSONL run.
fn records(outcome : @command.Outcome) -> Array[@output.Record] {
  stdout(outcome).map(l => {
    @output.Line::parse(l).record() catch {
      _ => abort("not a line: \{l}")
    }
  })
}

///|
fn findings(outcome : @command.Outcome) -> Array[String] {
  records(outcome).filter_map(r => {
    match r {
      Finding(f) => {
        let place = match f.subject {
          Document(_, path) => path.to_string()
          Pack(p) => p
          Config => "config"
          _ => "?"
        }
        Some("\{f.rule} \{place}")
      }
      _ => None
    }
  })
}

///|
fn summary(outcome : @command.Outcome) -> @output.SummaryRecord {
  guard records(outcome).last() is Some(Summary(s)) else {
    abort("the last record is not a summary")
  }
  s
}

///|
async fn validate(
  args : Array[String],
  files~ : Array[(String, String)] = decisions,
  stdin~ : String = "",
) -> @command.Outcome {
  @command.execute(
    ["kb", "validate", "--format", "jsonl"] + args,
    host(files~, stdin~),
  )
}

///|
async test "a directory: every document, and the summary is last" {
  let outcome = validate(["docs"])
  assert_eq(findings(outcome), ["link-broken /decisions/0001.md"])
  let s = summary(outcome)
  assert_eq(
    (s.errors.to_int(), s.warnings.to_int(), s.fails, s.checked.to_int()),
    (0, 1, false, 3),
  )
  assert_eq(outcome.exit.to_int(), 0)
}

///|
async test "no target is the working directory" {
  let outcome = validate([])
  assert_eq(summary(outcome).checked.to_int(), 3)
}

///|
async test "a v0.2 concept without a type is an error" {
  let files = [
    ("w/kb/index.md", "---\nokf_version: \"0.2\"\n---\n"),
    ("w/kb/a.md", "---\ntype: \"\"\n---\n"),
  ]
  let outcome = validate(["kb"], files~)
  assert_true(findings(outcome).contains("concept-missing-type /a.md"))
  assert_eq(outcome.exit.to_int(), 1)
}

///|
async test "a file: only its findings, and a broken link it holds" {
  let one = validate(["docs/decisions/0001.md"])
  assert_eq(findings(one), ["link-broken /decisions/0001.md"])
  assert_eq(summary(one).checked.to_int(), 1)
  let two = validate(["docs/decisions/0002.md"])
  assert_eq(findings(two), [])
}

///|
async test "a target that does not exist is a usage error" {
  let outcome = validate(["nothing-here"])
  assert_eq(outcome.exit.to_int(), 2)
  assert_true(stderr(outcome)[0].contains("nothing-here"))
}

///|
async test "select keeps the documents that match every filter" {
  let outcome = validate(["docs", "--select", "tag=platform"])
  assert_eq(summary(outcome).checked.to_int(), 1)
  assert_eq(findings(outcome), [])
}

///|
async test "related documents in both directions" {
  // 0002 is linked from 0001 and from the index.
  let outcome = validate(["docs/decisions/0002.md", "--related"])
  assert_eq(summary(outcome).checked.to_int(), 3)
  assert_eq(findings(outcome), ["link-broken /decisions/0001.md"])
  let out = validate([
    "docs/decisions/0002.md", "--related", "--direction", "out",
  ])
  assert_eq(summary(out).checked.to_int(), 1)
}

///|
async test "standard input: finding records name their documents" {
  let first = validate(["docs"])
  let piped = stdout(first).filter(l => l.contains("\"finding\"")).join("\n")
  let outcome = validate(["--stdin"], stdin=piped)
  assert_eq(summary(outcome).checked.to_int(), 1)
  assert_eq(findings(outcome), ["link-broken /decisions/0001.md"])
  let bad = validate(["--stdin"], stdin="{\"v\":\"0.1.0\",\"summary\":{}}\n")
  assert_eq(bad.exit.to_int(), 2)
  assert_true(stderr(bad)[0].contains("line 1"))
}

///|
async test "a pack on the command line, and a missing one" {
  let files = decisions + [("w/rules/house.yaml", owner_pack)]
  let outcome = validate(["docs", "--use", "rules/house.yaml"], files~)
  assert_true(
    findings(outcome).contains("decision-needs-owner /decisions/0001.md"),
  )
  assert_eq(outcome.exit.to_int(), 1)
  let missing = validate(["docs", "--use", "rules/none.yaml"], files~)
  assert_eq(missing.exit.to_int(), 2)
  assert_true(stderr(missing)[0].contains("rules/none.yaml"))
}

///|
async test "strict mode fails for a warning" {
  assert_eq(validate(["docs"]).exit.to_int(), 0)
  assert_eq(validate(["docs", "--strict"]).exit.to_int(), 1)
}

///|
async test "configuration packs and the bundle layer policy" {
  let index = "---\nokf_version: \"0.3\"\ntitle: Design\ndescription: Decisions\nx-mission-control:\n  disable: [decision-needs-owner]\n---\n* [Use YAML](/decisions/0001.md) - Use YAML\n* [Use TOML](/decisions/0002.md) - Use TOML\n"
  let files = [
    (
      "w/.config/mission-control/config.yaml", "kb:\n  use: [./rules/house.yaml]\n",
    ),
    ("w/rules/house.yaml", owner_pack),
    ("w/docs/index.md", index),
    decisions[1],
    decisions[2],
  ]
  let outcome = validate(["docs/decisions/0001.md"], files~)
  let found = findings(outcome)
  // The bundle cannot turn off a rule that the configuration does not mark
  // as overridable, and the refusal is reported whatever the target set is.
  assert_true(found.contains("decision-needs-owner /decisions/0001.md"))
  assert_true(found.contains("rule-override-refused config"))
  // With the rule marked overridable, the bundle turns it off.
  let allowed = files.copy()
  allowed[0] = (
    "w/.config/mission-control/config.yaml", "kb:\n  use: [./rules/house.yaml]\n  overridable: [decision-needs-owner]\n",
  )
  let off = findings(validate(["docs/decisions/0001.md"], files=allowed))
  assert_false(off.contains("decision-needs-owner /decisions/0001.md"))
  assert_true(off.contains("rule-disabled config"))
}

///|
async test "an unreadable configuration pack is a rule-pack-invalid finding" {
  let files = decisions +
    [
      (
        "w/mission-control.yaml", "kb:\n  use: [./rules/none.yaml]\n  sevrity: {}\n",
      ),
    ]
  let found = findings(validate(["docs"], files~))
  assert_true(found.contains("rule-pack-invalid rules/none.yaml"))
  assert_true(found.contains("config-invalid config"))
}

///|
async test "text output: findings and a summary line" {
  let outcome = @command.execute(
    ["kb", "validate", "docs"],
    host(files=decisions),
  )
  assert_eq(stdout(outcome), [
    "docs/decisions/0001.md:6: warn link-broken: the link to `/intents/0009.md` does not resolve",
    "0 errors, 1 warnings, 0 info in 3 documents: the check passes",
  ])
}

///|
async test "an OpenSpec tree is discovered automatically without --use openspec" {
  let bad_spec = "# demo Specification\n\n## Purpose\nShow the demo.\n\n## Requirements\n\n### Requirement: Demo\nFoo SHALL work.\n\n#### Scenario: Works\n- **WHEN** a user runs it\n- **THEN** it works\n"
  let files = [
    ("w/openspec/config.yaml", "schema: spec-driven\n"),
    ("w/openspec/specs/demo/spec.md", bad_spec),
  ]
  for args in [["openspec"], ["."], ["openspec/specs/demo/spec.md"]] {
    let outcome = validate(args, files~)
    assert_eq(outcome.exit.to_int(), 0, msg=args.join(" "))
    assert_true(summary(outcome).checked.to_int() >= 1, msg=args.join(" "))
    assert_true(
      findings(outcome)
      .iter()
      .any(f => f.has_prefix("openspec-requirement-not-ears ")),
      msg=args.join(" "),
    )
  }
  let with_profile = validate(["openspec", "--use", "openspec"], files~)
  assert_eq(with_profile.exit.to_int(), 0)
  assert_true(summary(with_profile).checked.to_int() >= 1)
}

///|
async test "a non-openspec ancestor with specs and config is not treated as an OpenSpec tree" {
  let files = [
    ("anc/config.yaml", "schema: spec-driven\n"),
    ("anc/specs/demo/spec.md", "# Demo\n"),
    ("anc/repo/README.md", "# Empty repo\n"),
  ]
  let outcome = @command.execute(["kb", "validate", "/anc/repo"], host(files~))
  assert_eq(outcome.exit.to_int(), 2)
  assert_true(stderr(outcome)[0].contains("no OKF bundle"))
}

///|
async test "mixed workspace validates both OKF bundles and openspec automatically" {
  let files = [
    ("w/kb/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    (
      "w/kb/note.md", "---\ntype: Note\ntitle: Note\ndescription: A note\n---\nSee [x](/missing.md).\n",
    ),
    ("w/openspec/config.yaml", "schema: spec-driven\n"),
    (
      "w/openspec/specs/demo/spec.md", "# demo Specification\n\n## Purpose\nShow the demo.\n\n## Requirements\n\n### Requirement: Demo\nFoo SHALL work.\n\n#### Scenario: Works\n- **WHEN** a user runs it\n- **THEN** it works\n",
    ),
  ]
  let outcome = validate(["."], files~)
  assert_eq(outcome.exit.to_int(), 0)
  let found = findings(outcome)
  assert_true(found.iter().any(f => f.has_prefix("link-broken ")))
  assert_true(
    found.iter().any(f => f.has_prefix("openspec-requirement-not-ears ")),
  )
}

///|
async test "a bundle inside a bundle belongs to the outer bundle" {
  let files = [
    ("w/docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("w/docs/sub/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("w/docs/sub/a.md", "---\ntype: Note\n---\nSee [x](/sub/b.md).\n"),
    ("w/docs/sub/b.md", "---\ntype: Note\n---\n"),
  ]
  // The link is written for the outer bundle, so it resolves for every target.
  for target in ["docs", "docs/sub", "docs/sub/a.md"] {
    let outcome = validate([target], files~)
    assert_false(
      findings(outcome).iter().any(f => f.has_prefix("link-broken")),
      msg=target,
    )
  }
}

///|
async test "a record label from a run outside the working directory resolves" {
  let files = [
    ("srv/kb/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("srv/kb/a.md", "---\ntype: Note\n---\nSee [x](/gone.md).\n"),
  ]
  let first = validate(["/srv/kb"], files~)
  let piped = stdout(first).filter(l => l.contains("\"finding\"")).join("\n")
  assert_true(piped.contains("\"bundle\":\"srv/kb\""))
  let again = validate(["--stdin"], files~, stdin=piped)
  assert_eq(again.exit.to_int(), 0)
  assert_true(findings(again).contains("link-broken /a.md"))
}

///|
async test "a piped label still finds its document when this run names the bundle differently" {
  let files = decisions +
    [
      ("srv/kb/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("srv/kb/a.md", "---\ntype: Note\n---\n"),
    ]
  // With a bundle outside /w, the first run labels the docs bundle `w/docs`.
  let first = validate(["docs", "/srv/kb"], files~)
  let piped = stdout(first)
    .filter(l => {
      l.contains("\"finding\"") && l.contains("\"bundle\":\"w/docs\"")
    })
    .join("\n")
  assert_true(piped.length() > 0)
  // The second run loads only /w/docs and labels it `docs`.
  let again = validate(["--stdin"], files~, stdin=piped)
  assert_eq(summary(again).checked.to_int(), 1)
  assert_eq(findings(again), ["link-broken /decisions/0001.md"])
}

///|
async test "a bundle that turns on the OpenSpec profile loads with it" {
  let files = [
    (
      "w/kb/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [openspec]\n---\n",
    ),
    (
      "w/kb/specs/demo/spec.md", "# demo Specification\n\n## Purpose\nShow the demo.\n\n## Requirements\n\n### Requirement: Demo\nThe demo works well.\n\n#### Scenario: Works\n- **WHEN** a user runs it\n- **THEN** it works\n",
    ),
  ]
  let outcome = validate(["kb"], files~)
  assert_true(
    findings(outcome)
    .iter()
    .any(f => f.has_prefix("openspec-requirement-not-ears")),
    msg=findings(outcome).join("; "),
  )
}

///|
let sample_rego_policy : String =
  #|# METADATA
  #|# scope: package
  #|# custom:
  #|#   okf:
  #|#     vocabulary:
  #|#       - key: owner
  #|#         description: Team owning the decision
  #|package okf.decisions
  #|
  #|# METADATA
  #|# title: Decision needs owner
  #|# custom:
  #|#   okf:
  #|#     rule: decision-needs-owner
  #|#     severity: error
  #|deny contains finding if {
  #|  some doc in input.documents
  #|  doc.type == "Decision"
  #|  not doc.fields.owner
  #|  finding := {
  #|    "bundle": doc.bundle,
  #|    "path": doc.path,
  #|    "message": "decision has no owner",
  #|  }
  #|}
  #|

///|
async test "validate supports standalone .rego policy via --use and config" {
  let files = decisions + [("w/rules/decisions.rego", sample_rego_policy)]
  let outcome = validate(["docs", "--use", "rules/decisions.rego"], files~)
  assert_eq(outcome.exit.to_int(), 1)
  assert_true(
    findings(outcome).contains("decision-needs-owner /decisions/0001.md"),
  )
  assert_true(
    findings(outcome).contains("decision-needs-owner /decisions/0002.md"),
  )

  // Missing .rego file on --use exits with usage code 2.
  let missing = validate(["docs", "--use", "rules/missing.rego"], files~)
  assert_eq(missing.exit.to_int(), 2)
  assert_true(stderr(missing)[0].contains("rules/missing.rego"))

  // Invalid .rego file in configuration produces rule-pack-invalid finding.
  let bad_cfg_files = decisions +
    [
      ("w/mission-control.yaml", "kb:\n  use: [rules/broken.rego]\n"),
      ("w/rules/broken.rego", "package broken\ndeny if {\n"),
    ]
  let bad_cfg = validate(["docs"], files=bad_cfg_files)
  assert_eq(bad_cfg.exit.to_int(), 1)
  assert_true(findings(bad_cfg).contains("rule-pack-invalid rules/broken.rego"))
}

///|
/// Counting DocumentStore wrapper to verify `ADMIT-1` pre-read guards in CLI.
struct CountingStore {
  inner : @memory.MemoryStore
  reads : Ref[Array[String]]
}

///|
impl @provider.DocumentStore for CountingStore with fn list(self, dir) {
  self.inner.list(dir)
}

///|
impl @provider.DocumentStore for CountingStore with fn read_bytes(self, path) {
  self.inner.read_bytes(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn read_text(self, path) {
  self.reads.val.push(path.to_string())
  self.inner.read_text(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn write_text(
  self,
  path,
  text,
) {
  self.inner.write_text(path, text)
}

///|
impl @provider.DocumentStore for CountingStore with fn write_bytes(
  self,
  path,
  bytes,
) {
  self.inner.write_bytes(path, bytes)
}

///|
impl @provider.DocumentStore for CountingStore with fn modified(self, path) {
  self.inner.modified(path)
}

///|
impl @provider.DocumentStore for CountingStore with fn delete(self, path) {
  self.inner.delete(path)
}

///|
struct ProbedConfigFiles {
  inner : @settings.StoreFiles
  sizes : Map[String, Int64]
}

///|
impl @settings.ConfigFiles for ProbedConfigFiles with fn read(self, path) {
  self.inner.read(path)
}

///|
impl @settings.ConfigFiles for ProbedConfigFiles with fn list(self, path) {
  self.inner.list(path)
}

///|
impl @settings.ConfigFiles for ProbedConfigFiles with fn probe(self, path) {
  let key = path.names().join("/")
  match self.sizes.get(key) {
    Some(sz) => Some((@packs.PolicyFileKind::Regular, sz))
    None => self.inner.probe(path)
  }
}

///|
async test "ADMIT-1 Task 2.9: CLI kb validate and kb rules check enforce plan order and pre-read limits" {
  // 1. Check-only 262,145-byte pack is refused BEFORE reading in both kb validate and kb rules check.
  let big_store = @memory.MemoryStore()
  let base_pack = "pack: big-only\nrules:\n  - name: big-check\n    section: Missing\n#"
  let big_text = base_pack + String::make(262145 - base_pack.length(), 'a')
  for pair in decisions {
    big_store.put(@okf.StorePath(pair.0) catch { _ => panic() }, pair.1)
  }
  big_store.put(
    @okf.StorePath("w/mission-control.yaml") catch {
      _ => panic()
    },
    "kb:\n  use: [./rules/big.yaml]\n",
  )
  big_store.put(
    @okf.StorePath("w/rules/big.yaml") catch {
      _ => panic()
    },
    big_text,
  )
  let big_reads : Ref[Array[String]] = { val: [], }
  let big_host : @command.Host = {
    ..host(),
    store: CountingStore::{ inner: big_store, reads: big_reads, },
    config_files: ProbedConfigFiles::{
      inner: @settings.StoreFiles(big_store),
      sizes: Map([("w/rules/big.yaml", 262145L)]),
    },
  }
  let val_big = @command.execute(
    ["kb", "validate", "--format", "jsonl", "docs"],
    big_host,
  )
  let chk_big = @command.execute(
    ["kb", "rules", "check", "--format", "jsonl", "rules/big.yaml"],
    big_host,
  )
  assert_eq(val_big.exit.to_int(), 1)
  assert_eq(chk_big.exit.to_int(), 1)
  assert_false(big_reads.val.contains("w/rules/big.yaml"))
  assert_true(findings(val_big).contains("rule-pack-invalid rules/big.yaml"))
  assert_true(findings(chk_big).contains("rule-pack-invalid rules/big.yaml"))
  // Ensure `big-check` did NOT run.
  assert_false(findings(val_big).iter().any(f => f.has_prefix("big-check")))

  // 2. Plan order: 255 policy-root packs + 1 bundle pack + 1 CLI pack ->
  //    255 root + 1 bundle admitted, CLI pack at slot 256 is NOT opened or read!
  let ord_store = @memory.MemoryStore()
  let root_uses : Array[String] = []
  for i in 0..<255 {
    let rel = "./rules/r-\{i}.yaml"
    root_uses.push(rel)
    ord_store.put(
      @okf.StorePath("w/rules/r-\{i}.yaml") catch {
        _ => panic()
      },
      "pack: r-\{i}\nrules:\n  - name: rr-\{i}\n    section: Missing\n",
    )
  }
  ord_store.put(
    @okf.StorePath("w/mission-control.yaml") catch {
      _ => panic()
    },
    "kb:\n  use: [\{root_uses.join(", ")}]\n",
  )
  ord_store.put(
    @okf.StorePath("w/docs/index.md") catch {
      _ => panic()
    },
    "---\nokf_version: \"0.3\"\nx-mission-control:\n  use: [.rules/bundle.yaml]\n---\n",
  )
  ord_store.put(
    @okf.StorePath("w/docs/.rules/bundle.yaml") catch {
      _ => panic()
    },
    "pack: bundle-pack\nrules:\n  - name: bundle-rule\n    section: Missing\n",
  )
  ord_store.put(
    @okf.StorePath("w/docs/a.md") catch {
      _ => panic()
    },
    "---\ntype: Note\n---\n# A\n",
  )
  ord_store.put(
    @okf.StorePath("w/rules/cli-extra.yaml") catch {
      _ => panic()
    },
    "pack: cli-extra\nrules:\n  - name: cli-rule\n    section: Missing\n",
  )
  let ord_reads : Ref[Array[String]] = { val: [], }
  let ord_host : @command.Host = {
    ..host(),
    store: CountingStore::{ inner: ord_store, reads: ord_reads, },
    config_files: @settings.StoreFiles(ord_store),
  }
  let ord_out = @command.execute(
    [
      "kb", "validate", "--format", "jsonl", "docs", "--use", "rules/cli-extra.yaml",
    ],
    ord_host,
  )
  let ord_f = findings(ord_out)
  // CLI file at slot 256 was NEVER read, refused with `rule-pack-invalid`,
  // while the bundle pack at slot 255 WAS admitted and ran!
  assert_false(ord_reads.val.contains("w/rules/cli-extra.yaml"))
  assert_true(ord_f.contains("bundle-rule /a.md"))
  assert_false(ord_f.contains("cli-rule /a.md"))
  assert_true(ord_f.contains("rule-pack-invalid rules/cli-extra.yaml"))
}

///|
async test "adversarial fixes: .local.-named ancestor enforces workspace containment and real_folder_strict fails closed" {
  // Finding #1: workspace under a folder containing `.local.` still treats
  // workspace `mission-control.yaml` as committed project config (`File(Workspace)`).
  let files = [
    (
      "tmp.local.work/repo/mission-control.yaml", "kb:\n  use: [../escape.yaml]\n",
    ),
    ("tmp.local.work/escape.yaml", owner_pack),
    ("tmp.local.work/repo/docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("tmp.local.work/repo/docs/a.md", "---\ntype: Decision\n---\n# A\n"),
  ]
  let base_host : @command.Host = {
    ..host(files~),
    working_dir: "/tmp.local.work/repo",
  }
  let escaped_out = @command.execute(
    ["kb", "validate", "--format", "jsonl", "docs"],
    base_host,
  )
  let escaped_f = findings(escaped_out)
  assert_true(escaped_f.iter().any(f => f.has_prefix("rule-pack-invalid ")))
  assert_false(escaped_f.contains("decision-needs-owner /a.md"))

  // Finding #2: when `real_folder_strict` returns None under a required root,
  // containment fails closed without probing or reading the pack.
  let strict_files = [
    ("w/mission-control.yaml", "kb:\n  use: [./rules/house.yaml]\n"),
    ("w/rules/house.yaml", owner_pack),
    ("w/docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("w/docs/a.md", "---\ntype: Decision\n---\n# A\n"),
  ]
  let fail_closed_host : @command.Host = {
    ..host(files=strict_files),
    real_folder_strict: fn(_) noraise { None },
  }
  let fc_out = @command.execute(
    ["kb", "validate", "--format", "jsonl", "docs"],
    fail_closed_host,
  )
  let fc_f = findings(fc_out)
  assert_true(fc_f.iter().any(f => f.has_prefix("rule-pack-invalid ")))
  assert_false(fc_f.contains("decision-needs-owner /a.md"))
}

///|
async test "review fix: broken policy-root pack with 128 pre-counted Rego classifiers charges 0 to budget" {
  let broken_cls : Array[String] = []
  for i in 1..<=128 {
    broken_cls.push(
      "  - name: broken-\{i}\n    rego: \"package b\{i}\\nfacts := [\"\n",
    )
  }
  let broken_yaml = "pack: broken-128\nclassify:\n" + broken_cls.join("")
  let good_yaml =
    #|pack: good-1
    #|classify:
    #|  - name: good-tag
    #|    rego: |
    #|      package goodtag
    #|      facts := [{"part": "0", "key": "good-tag", "value": "yes"}]
    #|rules:
    #|  - name: check-good-tag
    #|    select: { part: { good-tag: yes } }
    #|    parts: { of: { type: NeverPresent }, min: 1 }
    #|
  let files = [
    (
      "w/mission-control.yaml", "kb:\n  use: [./rules/broken.yaml, ./rules/good.yaml]\n",
    ),
    ("w/rules/broken.yaml", broken_yaml),
    ("w/rules/good.yaml", good_yaml),
    ("w/docs/index.md", "---\nokf_version: \"0.3\"\n---\n"),
    ("w/docs/a.md", "---\ntype: Note\n---\n# A\n"),
  ]
  let out = validate(["docs"], files~)
  let f = findings(out)
  assert_true(f.contains("rule-pack-invalid rules/broken.yaml"))
  assert_true(f.contains("check-good-tag /a.md"))
}

///|
async test "Task 5.1: kb validate --use product catches missing charter and allows standalone component without --strict" {
  let missing_charter_files = [
    (
      "w/kb/billing/index.md", "---\nokf_version: \"0.3\"\ntitle: Billing\n---\n* [Billing](/product.md) - Billing product\n",
    ),
    (
      "w/kb/billing/product.md", "---\ntype: Product\ntitle: Billing\ndescription: Billing product\n---\n# Billing\n",
    ),
  ]
  let fail_outcome = run(
    ["kb", "validate", "kb/billing", "--use", "product", "--format", "jsonl"],
    files=missing_charter_files,
  )
  assert_eq(fail_outcome.exit.to_int(), 1)
  assert_true(
    records(fail_outcome)
    .iter()
    .any(r => {
      r is Finding({ rule, severity: Error, .. }) &&
      rule.to_string() == "product-missing-charter"
    }),
  )
  let standalone_files = [
    (
      "w/kb/payments-api/index.md", "---\nokf_version: \"0.3\"\ntitle: Payments API\n---\n* [API](/component.md) - API\n",
    ),
    (
      "w/kb/payments-api/component.md", "---\ntype: Component\ntitle: API\ndescription: API\n---\n## Charter\n\nHandles payments.\n",
    ),
  ]
  let pass_outcome = run(
    [
      "kb", "validate", "kb/payments-api", "--use", "product", "--format", "jsonl",
    ],
    files=standalone_files,
  )
  assert_eq(pass_outcome.exit.to_int(), 0)
  assert_true(
    records(pass_outcome)
    .iter()
    .any(r => {
      r is Finding({ rule, severity: Warning, .. }) &&
      rule.to_string() == "component-missing-product"
    }),
  )
}

///|
async test "KB-1: kb validate walks upward inside openspec and prefers direct child openspec over enclosing ancestor" {
  let spec_text =
    #|# Events
    #|
    #|## Requirements
    #|
    #|### Requirement: Publish
    #|Event bus SHALL publish events.
    #|
    #|#### Scenario: Basic
    #|- **WHEN** an event arrives
    #|- **THEN** it is published
    #|
  // 1. Upward walk from a nested directory inside openspec/specs/events discovers enclosing openspec/.
  let nested_files = [
    ("w/openspec/specs/events/spec.md", spec_text),
    ("w/openspec/specs/other/spec.md", spec_text),
  ]
  let upward = validate(["openspec/specs/events"], files=nested_files)
  assert_eq(upward.exit.to_int(), 0)
  let upward_findings = findings(upward)
  assert_true(
    upward_findings.contains(
      "openspec-requirement-not-ears /specs/events/spec.md",
    ),
  )
  assert_false(
    upward_findings.contains(
      "openspec-requirement-not-ears /specs/other/spec.md",
    ),
  )

  // 2. Direct child openspec/ wins over an enclosing openspec/ ancestor.
  let nested_child_files = [
    ("w/openspec/specs/outer/spec.md", spec_text),
    ("w/openspec/sub/openspec/specs/inner/spec.md", spec_text),
  ]
  let child_wins = validate(["openspec/sub"], files=nested_child_files)
  assert_eq(child_wins.exit.to_int(), 0)
  let child_findings = findings(child_wins)
  assert_true(
    child_findings.contains(
      "openspec-requirement-not-ears /specs/inner/spec.md",
    ),
  )
  assert_false(
    child_findings.contains(
      "openspec-requirement-not-ears /specs/outer/spec.md",
    ),
  )

  // 3. Mixed-case OpenSpec folder target still matches case-insensitively.
  let mixed_case = validate(["OpenSpec"], files=[
    ("w/OpenSpec/specs/events/spec.md", spec_text),
  ])
  assert_eq(mixed_case.exit.to_int(), 0)
  assert_true(
    findings(mixed_case).contains(
      "openspec-requirement-not-ears /specs/events/spec.md",
    ),
  )
}

///|
async test "kb validate intersects per-rule selection with explicit CLI targets" {
  let files = decisions +
    [
      (
        "w/mission-control.toml", "[kb]\nuse = [\"owner.yaml\"]\n[kb.scope.decision-needs-owner]\ntargets = [\"tree:docs/decisions\"]\nexclude = [\"path:**/0002.md\"]\n",
      ),
      ("w/owner.yaml", owner_pack),
    ]
  let result = run(["kb", "validate", "docs", "--format", "jsonl"], files~)
  let rows = findings(result).filter(row => {
    row.has_prefix("decision-needs-owner ")
  })
  assert_eq(rows, ["decision-needs-owner /decisions/0001.md"])
  let single = run(
    ["kb", "validate", "docs/decisions/0002.md", "--format", "jsonl"],
    files~,
  )
  assert_false(
    findings(single).any(row => row.has_prefix("decision-needs-owner ")),
  )
}

///|
async test "invalid scope in a local file preserves project restrictions" {
  let files = decisions +
    [
      (
        "w/mission-control.toml", "[kb]\nuse = [\"owner.yaml\"]\n[kb.scope.decision-needs-owner]\ntargets = [\"path:docs/decisions/0001.md\"]\n",
      ),
      (
        "w/mission-control.local.toml", "[kb.scope.decision-needs-owner]\ntargets = [\"tree:../other\"]\n",
      ),
      ("w/owner.yaml", owner_pack),
    ]
  let result = validate(["docs"], files~)
  assert_eq(
    findings(result).filter(row => row.has_prefix("decision-needs-owner ")),
    ["decision-needs-owner /decisions/0001.md"],
  )
  assert_true(
    stdout(result).any(row => {
      row.contains("kb.scope.decision-needs-owner.targets") &&
      row.contains("mission-control.local.toml")
    }),
  )
}

///|
async test "bundle targets use the project folder even when validating from the bundle" {
  let files = [
    ("w/mission-control.toml", "[kb]\noverridable = [\"link-broken\"]\n"),
    (
      "w/docs/index.md", "---\nokf_version: \"0.3\"\nx-mission-control:\n  scope:\n    link-broken:\n      targets: ['tree:docs']\n---\n",
    ),
    decisions[1],
    decisions[2],
  ]
  let outside = validate(["docs"], files~)
  let inside = @command.execute(["kb", "validate", "--format", "jsonl"], {
    ..host(files~),
    working_dir: "/w/docs",
  })
  let broken = "link-broken /decisions/0001.md"
  assert_true(findings(outside).contains(broken))
  assert_true(findings(inside).contains(broken))
}

///|
async test "directory validation checks scoped stray files once outside bundle layers" {
  let files = decisions +
    [
      (
        "w/mission-control.toml", "[kb.scope.stray-markdown]\ntargets = [\"tree:kb\"]\nexclude = [\"tree:kb/generated\"]\n",
      ),
      ("w/kb/notes.md", "# Governed"),
      ("w/kb/generated/notes.md", "# Generated"),
      ("w/AGENTS.md", "# Outside"),
    ]
  let rows = stdout(validate(["."], files~)).filter(row => {
    row.contains("stray-markdown")
  })
  assert_eq(rows.length(), 1)
  assert_true(rows[0].contains("kb/notes.md"))
  assert_false(
    stdout(validate(["docs"], files~)).any(row => row.contains("stray-markdown")),
  )
}

///|
async test "directory validation applies config and CLI severity overrides to stray-markdown" {
  let files = decisions +
    [
      (
        "w/mission-control.toml", "[kb.severity]\nstray-markdown = \"error\"\n[kb.scope.stray-markdown]\ntargets = [\"tree:kb\"]\n",
      ),
      ("w/kb/notes.md", "# Governed"),
    ]
  let from_config = validate(["."], files~)
  assert_eq(from_config.exit.to_int(), 1)
  assert_true(
    stdout(from_config).any(row => {
      row.contains("\"rule\":\"stray-markdown\"") &&
      row.contains("\"severity\":\"error\"")
    }),
  )
  let warn_files = decisions +
    [
      (
        "w/mission-control.toml", "[kb.scope.stray-markdown]\ntargets = [\"tree:kb\"]\n",
      ),
      ("w/kb/notes.md", "# Governed"),
    ]
  let from_cli = validate(
    [".", "--severity", "stray-markdown=error"],
    files=warn_files,
  )
  assert_eq(from_cli.exit.to_int(), 1)
  assert_true(
    stdout(from_cli).any(row => {
      row.contains("\"rule\":\"stray-markdown\"") &&
      row.contains("\"severity\":\"error\"")
    }),
  )
}
