///|
priv struct DryWorld {
  mut report : Json
}

///|
fn dry_source(
  side : String,
  id : Int32,
  body : String,
  path~ : String = "",
  language~ : String = "moonbit",
  direction~ : String = "allow:moon.pkg:9",
  tag~ : String = "",
  targets~ : Array[String] = ["js"],
) -> Json {
  let name = if id == 0 { "shared" } else { "copy" }
  let tags : Map[String, String] = Map([])
  if !tag.is_empty() {
    tags[name] = tag
  }
  let edges : Map[String, String] = Map([])
  if !direction.is_empty() {
    edges["ui"] = direction
  }
  {
    "side": side,
    "repo": "trial",
    "revision": side,
    "path": if path.is_empty() {
      "f\{id}.mbt"
    } else {
      path
    },
    "id": "urn:mc:res:01jf2m0000000000000000000\{id}",
    "language": language,
    "package_name": if id == 0 {
      "ui"
    } else {
      "consumer"
    },
    "targets": targets,
    "text": body,
    "tags": tags,
    "dependencies": edges,
  }
}

///|
fn trial_report(example : String) -> Json raise {
  let shared = "pub fn shared() { 1 }"
  let copy = "fn copy() { 1 }"
  let original = dry_source("base", 0, shared)
  let candidate = dry_source("candidate", 0, shared, tag="component")
  let copy_file = dry_source("candidate", 1, copy)
  let existing = dry_source("base", 1, copy)
  let files = match example {
    "added" => [original, candidate, copy_file]
    "third" =>
      [
        original,
        existing,
        candidate,
        copy_file,
        dry_source("candidate", 2, "fn third() { 1 }"),
      ]
    "existing" =>
      [original, existing, candidate, dry_source("candidate", 1, "\n\n" + copy)]
    "expanded" =>
      [
        original,
        existing,
        dry_source("candidate", 0, "pub fn shared() { 1 + 2 }"),
        dry_source("candidate", 1, "fn copy() { 1 + 2 }"),
      ]
    "renamed" =>
      [
        original,
        existing,
        candidate,
        dry_source("candidate", 1, copy, path="new.mbt"),
      ]
    "relocated" =>
      [original, existing, dry_source("candidate", 0, shared + "\n" + copy)]
    "ambiguous" =>
      [
        original,
        existing,
        dry_source("candidate", 2, copy),
        dry_source("candidate", 3, shared),
      ]
    "split" =>
      [
        original,
        existing,
        dry_source("base", 2, "fn third() { 1 }"),
        dry_source("candidate", 0, "pub fn shared() { 1 + 2 }"),
        dry_source("candidate", 1, "fn copy() { 1 + 2 }"),
        dry_source("candidate", 2, "fn third() { 1 }"),
      ]
    "removed-first" => [original, existing, copy_file]
    "three-to-two" =>
      [
        original,
        existing,
        dry_source("base", 2, "fn third() { 1 }"),
        copy_file,
        dry_source("candidate", 2, "fn third() { 1 }"),
      ]
    "removed" => [original, existing, candidate]
    "forbidden" =>
      [
        original,
        candidate,
        dry_source("candidate", 1, copy, direction="deny:architecture"),
      ]
    "unknown" =>
      [original, candidate, dry_source("candidate", 1, copy, direction="")]
    "targets" =>
      [
        original,
        candidate,
        dry_source("candidate", 1, copy, targets=["js", "native"]),
      ]
    "parity" =>
      [
        dry_source("reference", 0, shared, tag="parity:one"),
        dry_source(
          "candidate",
          1,
          "def copy(): Int = 1",
          language="scala3",
          tag="parity:one",
          targets=["jvm"],
        ),
      ]
    "decision" =>
      [
        dry_source("candidate", 0, shared, tag="decision:one"),
        dry_source("candidate", 1, "fn copy() { 2 - 1 }", tag="decision:one"),
      ]
    "unsupported" =>
      [dry_source("candidate", 1, "function copy() {}", language="other")]
    _ => fail("unknown example")
  }
  let input : Json = { "format": 1, "files": files }
  @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
}

///|
impl @moonspec.World for DryWorld with fn configure(self, setup) {
  setup.when1("the engineer compares the {string} example", (example : String) => {
    self.report = trial_report(example)
  })
  setup.then3("the result is {string} with {string} and score {string}", (
    status : String,
    action : String,
    score : String,
  ) => {
    guard self.report is { "findings": [finding], "change_score": points, .. } else {
      fail(self.report.stringify())
    }
    guard finding is { "status": String(actual), "action": String(advice), .. } else {
      fail("missing explanation")
    }
    @expect.expect(actual).to_equal(status)
    @expect.expect(advice).to_equal(action)
    @expect.expect(points.stringify()).to_equal(score)
  })
  setup.then0("the removal points to the missing helper", () => {
    guard self.report
      is {
        "findings": [
          {
            "status": "removed",
            "focus": { "file": 0, "name": "shared", .. },
            ..
          },
        ],
        "change_score": 100,
        ..
      } else {
      fail(self.report.stringify())
    }
  })
  setup.then0("the report has a coverage gap and no score", () => {
    guard self.report is { "missing": [_, ..], "change_score": Null, .. } else {
      fail(self.report.stringify())
    }
  })
  setup.when0("the base has no complete reference lookup", () => {
    let files = ["base", "candidate"]
      .iter()
      .flat_map(side => {
        [
          dry_source(side, 0, "pub fn a() { 1 }"),
          dry_source(side, 1, "fn b() { 1 }\nfn c() { b() }"),
        ].iter()
      })
      .to_array()
    let input : Json = { "format": 1, "files": files, "provider": "probe@1" }
    let data = @analysis.Collection::parse(@utf8.encode(input.stringify()))
    guard @json.parse(@utf8.decode(data.request()))
      is { "scope": String(scope), .. } else {
      fail("missing scope")
    }
    let reply : Json = {
      "format": 1,
      "provider": "probe@1",
      "scope": scope,
      "definitions": [
        {
          "file": 3,
          "name": "b",
          "start": 3,
          "body": 7,
          "end": 12,
          "visible": false,
          "complete": true,
          "uses": [{ "file": 3, "start": 22, "end": 23 }],
        },
      ],
    }
    self.report = data.assess(
      provider=@analysis.Adapter(_ => @utf8.encode(reply.stringify())),
    )
  })
  setup.then0("the caller gain stays unknown and the pair costs nothing", () => {
    guard self.report
      is {
        "change_score": 100,
        "diagnostic": Null,
        "findings": [
          { "status": "unchanged", "gained_uses": Null, "debit": 0, .. },
        ],
        ..
      } else {
      fail(self.report.stringify())
    }
  })
}

///|
async test "DRY assessment before enforcement" {
  let feature =
    #|Feature: Score only attributable duplication
    #|  Scenario Outline: Evidence before advice
    #|    When the engineer compares the "<case>" example
    #|    Then the result is "<status>" with "<advice>" and score "<score>"
    #|    Examples:
    #|      | case       | status    | advice                      | score |
    #|      | added      | new       | consider reuse              | 90    |
    #|      | third      | new       | consider reuse              | 90    |
    #|      | existing   | unchanged | consider reuse              | 100   |
    #|      | split      | expanded  | consider reuse              | 90    |
    #|      | expanded   | expanded  | consider reuse              | 90    |
    #|      | renamed    | moved     | consider reuse              | 100   |
    #|      | relocated  | moved     | consider reuse              | 100   |
    #|      | ambiguous  | uncertain | resolve ambiguous move      | null  |
    #|      | removed    | removed   | no action                   | 100   |
    #|      | forbidden  | new       | review differences          | 90    |
    #|      | unknown    | new       | review differences          | 90    |
    #|      | targets    | new       | review differences          | 90    |
    #|      | decision   | new       | review differences          | 90    |
    #|      | parity     | new       | preserve intentional parity | 100   |
    #|  Scenario Outline: Removing a member
    #|    When the engineer compares the "<case>" example
    #|    Then the removal points to the missing helper
    #|    Examples:
    #|      | case          |
    #|      | removed-first |
    #|      | three-to-two  |
    #|  Scenario: Missing evidence
    #|    When the engineer compares the "unsupported" example
    #|    Then the report has a coverage gap and no score
    #|  Scenario: One-sided references
    #|    When the base has no complete reference lookup
    #|    Then the caller gain stays unknown and the pair costs nothing
  @moonspec.run_or_fail(
    () => DryWorld::{ report: Json::null(), },
    @moonspec.RunOptions([@moonspec.FeatureSource::Text("dry.feature", feature)]),
  )
}
