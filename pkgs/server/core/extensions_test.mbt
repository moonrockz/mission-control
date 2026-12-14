// Tests for the steps of a used extension of a project that open no file, and for the
// declarations of the committed project configuration (the change `add-extension-host`).

///|
fn declaration_of(file : String) -> @packs.ExtensionDeclaration raise {
  @packs.ExtensionDeclaration(
    @extension.ExtensionName("team-notes"),
    @packs.ExtensionFile(file),
  )
}

///|
test "the host of the program comes before the permit, and the permit before the path" {
  let relative = declaration_of("extensions/team-notes.wasm")
  let absolute = declaration_of("/opt/ext/team-notes.wasm")
  let file = Some("mission-control.toml")
  // Without a host, the permit and the path make no difference.
  for permit in [@core.ProjectExtensions::Allow, Deny] {
    for declaration in [relative, absolute] {
      assert_eq(
        @core.project_extension_step(
          declaration,
          has_host=false,
          permit~,
          project_file=file,
        ),
        NoRead(NoHost),
      )
    }
  }
  // Without the permit, the path makes no difference.
  for declaration in [relative, absolute] {
    assert_eq(
      @core.project_extension_step(
        declaration,
        has_host=true,
        permit=Deny,
        project_file=file,
      ),
      NoRead(NoPermit(@core.extension_no_permit_reason(file))),
    )
  }
  assert_eq(
    @core.project_extension_step(
      absolute,
      has_host=true,
      permit=Allow,
      project_file=file,
    ),
    NoRead(
      FileRefused(
        @core.extension_absolute_file_reason("/opt/ext/team-notes.wasm"),
      ),
    ),
  )
  assert_eq(
    @core.project_extension_step(
      relative,
      has_host=true,
      permit=Allow,
      project_file=file,
    ),
    CheckFile,
  )
}

///|
test "the reason of a missing permit names the file of the declaration and the key" {
  inspect(
    @core.extension_no_permit_reason(Some("mission-control.toml")),
    content="the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = \"allow\"`",
  )
  inspect(
    @core.extension_no_permit_reason(None),
    content="a file of a project declares it, and the user configuration does not have the permit `extensions.project = \"allow\"`",
  )
}

///|
test "an absolute path of each system is absolute on each system" {
  for
    text in [
      "/opt/ext/a.wasm", "\\\\server\\share\\a.wasm", "C:/ext/a.wasm", "c:\\ext\\a.wasm",
      "C:a.wasm",
    ] {
    assert_true(@packs.ExtensionFile(text).is_absolute(), msg=text)
  }
  for
    text in [
      "extensions/a.wasm", "../shared/a.wasm", "a.wasm", "1:a.wasm", "ext\\a.wasm",
    ] {
    assert_false(@packs.ExtensionFile(text).is_absolute(), msg=text)
  }
}

///|
test "the sentence of a refused file names the path without leaking the host root" {
  let ext_outside = @core.extension_refused_file_reason(
    OutsideRoot(path="../a.wasm", root="/secret/host/w"),
  )
  inspect(
    ext_outside,
    content="the file `../a.wasm` is outside the project folder",
  )
  assert_false(ext_outside.contains("/secret/host/w"))
  inspect(
    @core.extension_refused_file_reason(
      NotRegularFile(path="ext", kind=Directory),
    ),
    content="the path `ext` is a folder, not a regular file",
  )
  inspect(
    @core.extension_refused_file_reason(
      TooLarge(path="a.wasm", size=67108865L, limit=67108864L),
    ),
    content="the file `a.wasm` has 67108865 bytes, and the limit is 67108864 bytes",
  )
  assert_eq(@core.max_extension_file_bytes, 67108864L)
  let policy_outside = @core.server_policy_file_error_reason(
    OutsideRoot(path="rules/escape.yaml", root="/secret/host/w"),
  )
  inspect(
    policy_outside,
    content="refused policy file `rules/escape.yaml`: real path escapes the workspace root",
  )
  assert_false(policy_outside.contains("/secret/host/w"))
}

///|
test "the committed configuration gives the declarations of a workspace and their files" {
  let cfg = @core.parse_committed_project_kb_settings([
    (
      "mission-control.yaml", "kb:\n  extensions:\n    team-notes:\n      file: extensions/team-notes.wasm\n",
    ),
    (
      ".config/mission-control/config.toml", "[kb.extensions.checks]\nfile = \"extensions/checks.wasm\"\n",
    ),
  ])
  guard cfg is Loaded(settings~, problems~, extension_files~, ..) else {
    fail("the configuration did not load")
  }
  assert_eq(problems.length(), 0)
  assert_eq(
    settings.extensions.map(declaration => {
      ("\{declaration.name}", declaration.file.as_str())
    }),
    [
      ("checks", "extensions/checks.wasm"),
      ("team-notes", "extensions/team-notes.wasm"),
    ],
  )
  assert_eq(extension_files.map(pair => ("\{pair.0}", pair.1)), [
    ("checks", ".config/mission-control/config.toml"),
    ("team-notes", "mission-control.yaml"),
  ])
}

///|
test "the server reads no declaration from a local override file" {
  // The server gives `parse_committed_project_kb_settings` only these files.
  for file in @core.committed_project_config_files {
    assert_false(file.contains("local"), msg=file)
    assert_false(file.contains("user"), msg=file)
  }
}

///|
test "the permit in a committed file is no setting of the rule plan" {
  let cfg = @core.parse_committed_project_kb_settings([
    (
      "mission-control.toml", "[extensions]\nproject = \"allow\"\n\n[kb.extensions.team-notes]\nfile = \"a.wasm\"\n",
    ),
  ])
  guard cfg is Loaded(settings~, problems~, ..) else {
    fail("the configuration did not load")
  }
  // The section `extensions` is not a part of `kb`: the result has no permit.
  assert_eq(problems.length(), 0)
  assert_eq(settings.extensions.length(), 1)
}

///|
/// An extension set whose one name is unavailable with the reason.
fn unavailable_source(
  name : @extension.ExtensionName,
  reason : @extension.UnavailableReason,
) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => {
    @extension.ExtensionSet(asked => {
      if asked == name {
        Some(Unavailable(reason))
      } else {
        None
      }
    })
  })
}

///|
test "the rule plan reply has a problem for each used extension that is unavailable" {
  let workspace = @app.WorkspaceId("urn:mc:ws:rules-11223344")
  let name = @extension.ExtensionName("team-notes")
  let policy = @core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec=@openspec.OpenSpecProfile(),
    dictionary=@core.DictionaryProfile(findings=[], audited_paths=[]),
  )
  let reason = @core.extension_no_permit_reason(Some("mission-control.toml"))
  let plan_of = (source : @packs.ExtensionSource) => {
    @packs.RulePlan::merge(
      [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
      policy,
      [],
      extensions=source,
      extension_uses=[@packs.ExtensionUse(name, PolicyRoot)],
    )
  }
  let problems_of = (plan : @packs.RulePlan) => {
    guard @core.build_workspace_rule_plan(
        workspace~,
        scope=PolicyRoot,
        root=@core.RulePlanRootInput(plan~),
        bundles=[],
        gates=@core.wire_gate_policy_of(Err("no gates")),
      )
      is Plan(reply) else {
      fail("the reply is not a rule plan")
    }
    reply.problems
  }
  // Without the permit: the problem names the extension, the file and the key.
  assert_eq(problems_of(plan_of(unavailable_source(name, NoPermit(reason)))), [
    File(path="extension team-notes", reason~),
  ])
  // Without a declaration.
  assert_eq(problems_of(plan_of(@packs.ExtensionSource::none())), [
    File(path="extension team-notes", reason="no declaration names it"),
  ])
  // A plan that uses no extension has no such problem.
  assert_eq(
    problems_of(
      @packs.RulePlan::merge(
        [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
        policy,
        [],
      ),
    ),
    [],
  )
}
