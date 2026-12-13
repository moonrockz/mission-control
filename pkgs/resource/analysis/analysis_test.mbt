///|
fn trial(
  text : String,
  file~ : String = "a.mbt",
  targets~ : Array[String] = ["js"],
) -> Json {
  {
    "side": "candidate",
    "repo": "example",
    "revision": "b",
    "id": "urn:mc:res:01jf2m00000000000000000000",
    "path": file,
    "language": "moonbit",
    "package_name": "demo",
    "targets": targets,
    "text": text,
  }
}

///|
fn refused(input : Json) -> Bool {
  ignore(
    @analysis.Collection::parse(@utf8.encode(input.stringify())) catch {
      _ => return true
    },
  )
  false
}

///|
test "reject inconsistent or unbounded snapshots" {
  let file = trial("fn a() {}")
  for
    bad in [
      Json::object({ "format": 2, "files": [file] }),
      { "format": 1, "files": [] },
      { "format": 1, "files": [file, file] },
      { "format": 1, "files": [trial("", file="../a.mbt")] },
      { "format": 1, "files": [trial("", targets=[])] },
      { "format": 1, "files": [trial("", targets=Array::make(33, "js"))] },
      { "format": 1, "files": [file], "withheld": -1 },
      { "format": 1, "files": [file], "provider": "" },
      {
        "format": 1,
        "files": [file],
        "rubric": {
          "version": "trial",
          "body": 90,
          "signature": 11,
          "visibility": 30,
          "dependency": 30,
          "targets": 20,
          "compatible": 20,
          "debit": 10,
          "require_references": false,
        },
      },
    ] {
    @expect.expect(refused(bad)).to_equal(true)
  }
  let too_long = Bytes::make(@analysis.MAX_INPUT + 1, b' ')
  let rejected = try {
    ignore(@analysis.Collection::parse(too_long))
    false
  } catch {
    _ => true
  }
  @expect.expect(rejected).to_equal(true)
}

///|
test "a comment cannot invent a call or merge different string literals" {
  let text =
    #|fn a() -> String { "a b" } // b()
    #|fn b() -> String { "ab" }
    #|fn c() -> String { "a()" /* a() */ }
  let input : Json = { "format": 1, "files": [trial(text)] }
  let report = @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
  guard report
    is {
      "symbols": [{ "uses": [], .. }, { "uses": [], .. }, { "uses": [], .. }],
      "findings": [],
      "change_score": 100,
      ..
    } else {
    fail(report.stringify())
  }
}

///|
fn scala_report(text : String) -> Json raise {
  let file : Json = {
    "side": "candidate",
    "repo": "example",
    "revision": "b",
    "id": "urn:mc:res:01jf2m00000000000000000000",
    "path": "a.scala",
    "language": "scala3",
    "package_name": "demo",
    "targets": ["jvm"],
    "text": text,
  }
  let input : Json = { "format": 1, "files": [file] }
  @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
}

///|
test "Scala scopes do not follow resource identity" {
  let src =
    #|class First:
    #|  private def a(n: Int): Int = n + 1
    #|class Second:
    #|  private def b(n: Int): Int = n + 1
  let answer = scala_report(src)
  guard answer
    is {
      "findings": [
        {
          "action": "review differences",
          "evidence": { "visible": false, .. },
          ..
        },
      ],
      ..
    } else {
    fail(answer.stringify())
  }
}

///|
test "Scala indentation and adjacent symbolic operators can change behavior" {
  let src =
    #|def a(x: Int): Int =
    #|  if x > 0 then 1
    #|  else
    #|    x + 1
    #|  x * 2
    #|def b(x: Int): Int =
    #|  if x > 0 then 1
    #|  else
    #|    x + 1
    #|    x * 2
    #|def c(x: A, y: A) = x ++ y
    #|def d(x: A, y: A) = x + +y
  let answer = scala_report(src)
  guard answer is { "findings": [], "change_score": 100, .. } else {
    fail(answer.stringify())
  }
}

///|
test "an explicit same-package denial wins over package membership" {
  let file : Json = {
    "side": "candidate",
    "repo": "example",
    "revision": "b",
    "id": "urn:mc:res:01jf2m00000000000000000000",
    "path": "a.mbt",
    "language": "moonbit",
    "package_name": "demo",
    "targets": ["js"],
    "text": "pub fn a() { 1 }\nfn b() { 1 }",
    "dependencies": { "demo": "deny:rules" },
  }
  let input : Json = { "format": 1, "files": [file] }
  let report = @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
  guard report
    is {
      "findings": [
        {
          "action": "review differences",
          "evidence": { "dependency": "forbidden", .. },
          ..
        },
      ],
      ..
    } else {
    fail(report.stringify())
  }
}

///|
fn external_report(source : String, definition : Json) -> Json raise {
  provider_report(source, [definition])
}

///|
fn provider_report(source : String, definitions : Array[Json]) -> Json raise {
  let input : Json = {
    "format": 1,
    "files": [trial(source)],
    "provider": "trial@1",
  }
  let collection = @analysis.Collection::parse(@utf8.encode(input.stringify()))
  guard @json.parse(@utf8.decode(collection.request()))
    is { "scope": String(scope), .. } else {
    fail("scope")
  }
  let reply : Json = {
    "format": 1,
    "scope": scope,
    "provider": "trial@1",
    "definitions": definitions,
  }
  collection.assess(
    provider=@analysis.Adapter(_ => @utf8.encode(reply.stringify())),
  )
}

///|
test "MoonBit qualified declarations do not count as calls or invalidate sibling evidence" {
  let source =
    #|pub fn Foo::value(self : Foo) -> Int { 1 }
    #|fn read(x : Foo) -> Int { Foo::value(x) }
  let qualified : Json = {
    "file": 0,
    "name": "value",
    "start": 12,
    "body": 37,
    "end": 42,
    "visible": true,
    "complete": true,
    "uses": [{ "file": 0, "start": 74, "end": 79 }],
  }
  let reader : Json = {
    "file": 0,
    "name": "read",
    "start": 46,
    "body": 67,
    "end": 84,
    "visible": false,
    "complete": true,
    "uses": [],
  }
  let report = provider_report(source, [qualified, reader])
  guard report
    is {
      "diagnostic": Null,
      "coverage": "complete",
      "symbols": [
        {
          "provider": "trial@1",
          "caller_count": 1,
          "uses": [{ "start": 74, .. }],
          ..
        },
        { "provider": "trial@1", "caller_count": 0, .. },
      ],
      ..
    } else {
    fail(report.stringify())
  }
}

///|
test "a public async MoonBit helper is visible to both scanners" {
  let source =
    #|pub async fn shared() -> Int { 1 }
    #|async fn copy() -> Int { 1 }
  let helper : Json = {
    "file": 0,
    "name": "shared",
    "start": 13,
    "body": 29,
    "end": 34,
    "visible": true,
    "complete": true,
    "uses": [],
  }
  let input : Json = { "format": 1, "files": [trial(source)] }
  let lexical = @analysis.Collection::parse(@utf8.encode(input.stringify())).assess()
  for report in [lexical, external_report(source, helper)] {
    guard report
      is {
        "diagnostic": Null,
        "symbols": [{ "visible": true, .. }, { "visible": false, .. }],
        "findings": [
          { "action": "consider reuse", "target": { "name": "shared", .. }, .. },
        ],
        ..
      } else {
      fail(report.stringify())
    }
  }
  let sync_copy = source.replace_all(old="async fn copy", new="fn copy")
  let mixed = external_report(sync_copy, helper)
  guard mixed
    is {
      "diagnostic": Null,
      "findings": [
        {
          "action": "review differences",
          "evidence": { "equal_signature": false, .. },
          ..
        },
      ],
      ..
    } else {
    fail(mixed.stringify())
  }
}

///|
test "a comment-only provider body and a reference inside a literal cannot replace the lexical evidence" {
  let bad_body : Json = {
    "file": 0,
    "name": "a",
    "start": 3,
    "body": 9,
    "end": 19,
    "visible": false,
    "complete": true,
    "uses": [],
  }
  let bad_reference : Json = {
    "file": 0,
    "name": "a",
    "start": 3,
    "body": 7,
    "end": 14,
    "visible": false,
    "complete": true,
    "uses": [{ "file": 0, "start": 10, "end": 11 }],
  }
  for
    report in [
      external_report("fn a() { /* note */ }", bad_body),
      external_report("fn a() { \"a\" }", bad_reference),
    ] {
    guard report
      is {
        "diagnostic": String(_),
        "symbols": [
          { "provider": "moonbit/lexical@1", "caller_count": Null, .. },
        ],
        ..
      } else {
      fail(report.stringify())
    }
  }
}

///|
test "a complete caller list does not establish coverage of the file" {
  let reply : Json = {
    "file": 0,
    "name": "a",
    "start": 3,
    "body": 7,
    "end": 12,
    "visible": false,
    "complete": true,
    "uses": [],
  }
  let report = external_report("fn a() { 1 }\nfn b()", reply)
  guard report
    is {
      "change_score": Null,
      "coverage": "partial",
      "missing": [{ "file": 0, .. }],
      "symbols": [{ "caller_count": 0, .. }],
      ..
    } else {
    fail(report.stringify())
  }
}
