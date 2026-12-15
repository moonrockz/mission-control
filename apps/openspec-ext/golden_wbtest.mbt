///|
/// The lock of `tests/openspec-ext-fixtures/openspec/extensions.lock.json`, which tools 0.2.0
/// wrote before the journey prompts changed the schema and four templates.
let lock_of_tools_0_2_0 : String =
  #|{
  #|  "format": 2,
  #|  "extension": "html-design",
  #|  "tool": "moonrockz/mission-control-tools",
  #|  "version": "0.2.0",
  #|  "files": {
  #|    "openspec/schemas/html-design/schema.yaml": "ca194b4af35b063eb7063fdadde06aaa2ecca08c5027b938a781612e8ab495f4",
  #|    "openspec/schemas/html-design/templates/proposal.md": "c2ffdfe074a0df4bddeddaba8243884d0a23806cd5913ad85e4b6dc881efd0ae",
  #|    "openspec/schemas/html-design/templates/spec.md": "275ca1d702ba642f4e0f91f7495d4bd47706c1b0207e92aaea6adc1e6b83dabd",
  #|    "openspec/schemas/html-design/templates/design.html": "fbd2fbfa002eb2cd79a08441952e614d371cf05052399b3292ab05f3a362f265",
  #|    "openspec/schemas/html-design/templates/tasks.md": "5849d2f13f59526d201f227208db76ea9cf0e2abdb353f2e3c58a5ac6dfafb1c",
  #|    "openspec/schemas/html-design/NOTICE": "d119910b35bfb38ab3a4482478150f7bac3442fd8f84348b014f92fa5c18e980",
  #|    "openspec/schemas/html-design/LICENSE": "c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4"
  #|  }
  #|}
  #|

///|
test "journey guidance changes exactly the five owned content digests" {
  let historical = parse_lock(lock_of_tools_0_2_0).files()
  let current = parse_lock(lock_text(tool("0.6.0"))).files()
  assert_eq(historical.length(), 7)
  assert_eq(current.length(), 7)
  let mut expected = lock_of_tools_0_2_0
  for file in files() {
    let path = file.path()
    let previous = historical.get(path).unwrap()
    let actual = current.get(path).unwrap()
    assert_eq(actual.text(), digest(file.content()).text())
    match file {
      Notice | License => assert_eq(actual.text(), previous.text())
      Schema | Proposal | Spec | Design | Tasks =>
        assert_true(actual != previous)
    }
    expected = expected.replace(old=previous.text(), new=actual.text())
  }
  assert_eq(lock_text(tool("0.2.0")), expected)
  assert_eq(
    lock_text(tool("0.3.0")),
    lock_text(tool("0.2.0")).replace(
      old="\"version\": \"0.2.0\"",
      new="\"version\": \"0.3.0\"",
    ),
  )
}

///|
test "two edited html-design files report schema.yaml before LICENSE, as tools 0.2.0" {
  let lock = lock_text(tool("0.2.0"))
  let problems = check_snapshot(
    lock=Some(lock),
    config=Some("schema: html-design\n"),
    file=file => {
      match file {
        Schema | License => Some("local edit")
        _ => Some(file.content())
      }
    },
    level=Snapshot,
  )
  assert_eq(problems.map(p => p.message()), [
    "Extension drift: openspec/schemas/html-design/schema.yaml", "Extension drift: openspec/schemas/html-design/LICENSE",
  ])
}

///|
test "a CRLF copy of a template is a line-endings problem" {
  let lock = lock_text(tool("0.2.0"))
  let problems = check_snapshot(
    lock=Some(lock),
    config=Some("schema: html-design\n"),
    file=file => {
      match file {
        Tasks => Some(file.content().replace_all(old="\n", new="\r\n"))
        _ => Some(file.content())
      }
    },
    level=Snapshot,
  )
  assert_eq(problems.map(p => p.code()), ["line-endings"])
  assert_eq(problems.map(p => p.message()), [
    "Line endings: openspec/schemas/html-design/templates/tasks.md has CRLF in place of LF. Add \"openspec/schemas/html-design/templates/tasks.md text eol=lf\" to .gitattributes and check the file out again.",
  ])
}

///|
test "configure and the initial config take the schema name" {
  let source = "# Project policy\nschema: spec-driven\ncontext: x\n"
  assert_eq(
    configure_schema(source, MoonrockzDesign),
    "# Project policy\nschema: moonrockz-design\ncontext: x\n",
  )
  assert_eq(configure_schema(source, HtmlDesign), configure(source))
  assert_eq(
    configure_schema("---\ncontext: hello\n", MoonrockzDesign),
    "---\nschema: moonrockz-design\ncontext: hello\n",
  )
  assert_true(
    schema_config(MoonrockzDesign).has_prefix("schema: moonrockz-design\n"),
  )
  assert_eq(schema_config(HtmlDesign), initial_config())
}

///|
test "the moonrockz-design bundle has seven files sorted by path with no CR" {
  let bundle = schema_bundle(MoonrockzDesign)
  let paths = bundle.files().map(file => file.path().text())
  assert_eq(paths, [
    "openspec/schemas/moonrockz-design/LICENSE", "openspec/schemas/moonrockz-design/NOTICE",
    "openspec/schemas/moonrockz-design/schema.yaml", "openspec/schemas/moonrockz-design/templates/design.md",
    "openspec/schemas/moonrockz-design/templates/proposal.md", "openspec/schemas/moonrockz-design/templates/spec.md",
    "openspec/schemas/moonrockz-design/templates/tasks.md",
  ])
  for file in bundle.files() {
    assert_false(
      file.content().iter().any(b => b == b'\r'),
      msg=file.path().text(),
    )
  }
}

///|
test "the schema of a check comes from the lock, then a bundled schema of the config" {
  let moonrockz = "{\"format\": 2, \"extension\": \"moonrockz-design\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.3.0\", \"files\": {}}"
  assert_eq(checked_schema(lock=Some(moonrockz), config=None), MoonrockzDesign)
  assert_eq(
    checked_schema(lock=Some("{}"), config=Some("schema: moonrockz-design\n")),
    MoonrockzDesign,
  )
  assert_eq(
    checked_schema(lock=None, config=Some("schema: spec-driven\n")),
    HtmlDesign,
  )
  assert_eq(checked_schema(lock=None, config=None), HtmlDesign)
}

///|
test "the schema of an install comes from the option, the lock, then the config" {
  let layout = @bundle.openspec_layout()
  let moonrockz = @bundle.read_lock(
    layout,
    Some(
      "{\"format\": 2, \"extension\": \"moonrockz-design\", \"tool\": \"moonrockz/mission-control-tools\", \"version\": \"0.3.0\", \"files\": {}}",
    ),
  )
  let config = Some("schema: moonrockz-design\n")
  assert_eq(
    installed_schema(option=Some(HtmlDesign), previous=moonrockz, config~),
    HtmlDesign,
  )
  assert_eq(
    installed_schema(option=None, previous=moonrockz, config=None),
    MoonrockzDesign,
  )
  assert_eq(
    installed_schema(
      option=None,
      previous=@bundle.read_lock(layout, None),
      config~,
    ),
    MoonrockzDesign,
  )
  assert_eq(
    installed_schema(
      option=None,
      previous=@bundle.read_lock(layout, None),
      config=Some("schema: spec-driven\n"),
    ),
    HtmlDesign,
  )
}
