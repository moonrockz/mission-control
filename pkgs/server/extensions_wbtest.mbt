// White-box tests for the extensions of a workspace in the server (the change
// `add-extension-host`): the permit of the program that starts the server, the bounded read
// of the file of a used extension, and a new load for each rule plan. No rule source names
// an extension yet, so each test states the uses of its rule plans.

///|
/// A call port whose guest counts its calls in its memory: it replies with the number of
/// its earlier calls.
priv struct CountingPort {
  mut calls : Int32
}

///|
impl @extension.ExtensionPort for CountingPort with fn call(self, _, _) {
  let earlier = self.calls
  self.calls += 1
  Bytes::makei(1, _ => earlier.to_byte())
}

///|
impl @extension.ExtensionPort for CountingPort with fn stop_reason(_) {
  None
}

///|
/// A host that keeps each module that it gets, with its bytes, and loads each one.
priv struct KeepingHost {
  modules : Array[@extension.ExtensionModule]
}

///|
impl @extension.ExtensionHost for KeepingHost with fn load(self, module_) {
  self.modules.push(module_)
  Loaded(CountingPort::{ calls: 0, })
}

///|
/// The bytes of a module file. They are not valid UTF-8, as each WebAssembly module is not.
let module_bytes : Bytes = b"\x00asm\x01\x00\x00\x00\xff\xfe\x80\xc3"

///|
let team_notes_file : String = "extensions/team-notes.wasm"

///|
fn team_notes() -> @extension.ExtensionName {
  @extension.ExtensionName("team-notes") catch {
    _ => abort("team-notes is a valid name")
  }
}

///|
/// The committed configuration of a workspace that declares `team-notes` with `file`.
fn declaring(file : String) -> String {
  "[kb.extensions.team-notes]\nfile = \"\{file}\"\n"
}

///|
async fn write_text(path : String, text : String) -> Unit {
  @fs.write_file(path, @utf8.encode(text), create_mode=CreateOrTruncate)
}

///|
/// What a workspace gives for one use of `team-notes`.
priv struct UseOutcome {
  /// The file of each read of content.
  reads : Array[String]
  host : KeepingHost
  extensions : WorkspaceExtensions
}

///|
/// The rule plan of a policy root that uses `team-notes`.
fn UseOutcome::plan(self : UseOutcome) -> @packs.RulePlan {
  @packs.RulePlan::merge(
    [],
    @packs.PolicyLayer(),
    [],
    extensions=self.extensions.source(),
    extension_uses=[@packs.ExtensionUse(team_notes(), PolicyRoot)],
  )
}

///|
/// The problems of the rule plan, as the replies of the server have them: the name of the
/// extension as the path, and the reason.
fn UseOutcome::problems(self : UseOutcome) -> Array[String] {
  self
  .plan()
  .plan_problems()
  .iter()
  .map(problem => "\{problem.file}: \{problem.reason}")
  .collect()
}

///|
/// Prepares the extensions of the workspace `folder` for a request whose rule plan uses
/// `team-notes`, as `load_workspace_rule_plans` does for a rule source that names it.
async fn use_team_notes(
  folder : String,
  permit~ : @core.ProjectExtensions = Allow,
  has_host~ : Bool = true,
  limit~ : Int64 = @core.max_extension_file_bytes,
) -> UseOutcome {
  let paths = CommentsPaths(
    @core.FolderPath::FolderPath(folder, test_platform()),
  )
  let host = KeepingHost::{ modules: [], }
  let server = if has_host {
    ServerExtensions(permit~, host=host as &@extension.ExtensionHost)
  } else {
    ServerExtensions(permit~)
  }
  let extensions = match load_committed_project_config(paths) {
    Loaded(settings~, extension_files~, ..) =>
      WorkspaceExtensions(server, settings.extensions, extension_files)
    Failed(file~, reason~) => fail("\{file}: \{reason}")
  }
  let reads = []
  extensions.read_used(
    paths,
    [@packs.ExtensionUse(team_notes(), PolicyRoot)],
    on_file_read=path => reads.push(path),
    limit~,
  )
  { reads, host, extensions, }
}

///|
/// A workspace whose committed configuration declares `team-notes`, with its module file.
async fn workspace_with_module(folder : String, config : String) -> Unit {
  write_text(below(folder, "mission-control.toml"), config)
  @fs.mkdir(below(folder, "extensions"))
  @fs.write_file(
    below(below(folder, "extensions"), "team-notes.wasm"),
    module_bytes,
    create_mode=CreateOrTruncate,
  )
}

///|
/// The one problem of the outcome, which must name `team-notes`.
fn UseOutcome::one_problem(self : UseOutcome) -> String raise {
  guard self.problems() is [problem] else {
    fail("the rule plan has the problems \{self.problems().join(" | ")}")
  }
  assert_true(problem.has_prefix("extension team-notes: "), msg=problem)
  problem
}

///|
async test "a workspace does not give the permit to itself" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(
      folder,
      "[extensions]\nproject = \"allow\"\n\n" + declaring(team_notes_file),
    )
    let outcome = use_team_notes(folder, permit=Deny)
    let problem = outcome.one_problem()
    assert_true(
      problem.contains(
        "the user configuration does not have the permit `extensions.project",
      ),
      msg=problem,
    )
    assert_true(problem.contains("`mission-control.toml`"), msg=problem)
    assert_eq(outcome.reads, [])
    assert_eq(outcome.host.modules.length(), 0)
  })
}

///|
async test "the server without the permit refuses before it looks at the file" {
  with_folder("mc-ext-", async fn(folder) {
    // The file is absent, and the reason is still the permit.
    write_text(
      below(folder, "mission-control.toml"),
      declaring(team_notes_file),
    )
    let outcome = use_team_notes(folder, permit=Deny)
    assert_true(outcome.one_problem().contains("does not have the permit"))
  })
}

///|
async test "with the permit the host gets the bytes of the file, which are not text" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, declaring(team_notes_file))
    let outcome = use_team_notes(folder)
    assert_eq(outcome.problems(), [])
    // The server reads the file for the request, one time.
    assert_eq(outcome.reads, [team_notes_file])
    guard outcome.host.modules is [module_] else {
      fail("the host got \{outcome.host.modules.length()} modules")
    }
    // A read that decodes the bytes as text changes the bytes that are not UTF-8.
    assert_eq(module_.bytes, module_bytes)
    assert_eq(module_.name, team_notes())
  })
}

///|
async test "the declaration gives the host its digest and its limits" {
  with_folder("mc-ext-", async fn(folder) {
    let digest = String::make(64, 'a')
    workspace_with_module(
      folder,
      declaring(team_notes_file) +
      "sha256 = \"\{digest}\"\nmemory_mib = 16\ndeadline_ms = 2000\n",
    )
    let outcome = use_team_notes(folder)
    ignore(outcome.plan())
    guard outcome.host.modules is [module_, ..] else {
      fail("the host got no module")
    }
    assert_eq(module_.digest.map(found => found.as_str()), Some(digest))
    assert_eq(module_.limits.memory().mebibytes(), 16)
    assert_eq(module_.limits.deadline().milliseconds(), 2000)
  })
}

///|
async test "each rule plan loads the extension again, and its guest counts from zero" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, declaring(team_notes_file))
    let outcome = use_team_notes(folder)
    let bundle = @okf.BundleLabel::BundleLabel("notes")
    let call = (plan : @packs.RulePlan) => {
      match
        plan.call_extension(
          team_notes(),
          PolicyRoot,
          bundle,
          @extension.ExportName::outline(),
          b"",
        ) {
        Replied(reply) => reply[0].to_int()
        _ => -1
      }
    }
    let first = outcome.plan()
    assert_eq([call(first), call(first), call(first)], [0, 1, 2])
    // The second rule plan of the workspace has a new call port.
    let second = outcome.plan()
    assert_eq(call(second), 0)
    assert_eq(call(first), 3)
    assert_eq(outcome.host.modules.length(), 2)
    // The two rule plans are of one request, which read the file one time.
    assert_eq(outcome.reads, [team_notes_file])
  })
}

///|
async test "a server without a host reads no file" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, declaring(team_notes_file))
    let outcome = use_team_notes(folder, has_host=false)
    let problem = outcome.one_problem()
    assert_true(
      problem.contains("the program has no extension host"),
      msg=problem,
    )
    assert_eq(outcome.reads, [])
  })
}

///|
/// Checks that the server refuses the file `file` of a new workspace `name` below `base`
/// with a reason that has `text`, and that it reads no content. `arrange` gets the folder
/// of the workspace and a folder outside it, which has a module file.
async fn refuses_file(
  base : String,
  name : String,
  file : String,
  text : String,
  arrange : async (String, String) -> Unit,
  limit~ : Int64 = @core.max_extension_file_bytes,
) -> Unit {
  let folder = below(base, name)
  let outside = below(base, name + "-outside")
  @fs.mkdir(folder)
  @fs.mkdir(outside)
  @fs.write_file(
    below(outside, "team-notes.wasm"),
    module_bytes,
    create_mode=CreateOrTruncate,
  )
  write_text(below(folder, "mission-control.toml"), declaring(file))
  arrange(folder, outside)
  let outcome = use_team_notes(folder, limit~)
  let problem = outcome.one_problem()
  let real_folder = @fs.realpath(folder) catch { _ => folder }
  let real_outside = @fs.realpath(outside) catch { _ => outside }
  assert_true(problem.contains(text), msg="\{name}: \{problem}")
  // The problem names the path of the declaration and never leaks host paths.
  assert_true(problem.contains("`\{file}`"), msg="\{name}: \{problem}")
  assert_false(problem.contains(base), msg="\{name} leaked base: \{problem}")
  assert_false(
    problem.contains(folder),
    msg="\{name} leaked folder: \{problem}",
  )
  assert_false(
    problem.contains(real_folder),
    msg="\{name} leaked real_folder: \{problem}",
  )
  assert_false(
    problem.contains(outside),
    msg="\{name} leaked outside: \{problem}",
  )
  assert_false(
    problem.contains(real_outside),
    msg="\{name} leaked real_outside: \{problem}",
  )
  assert_eq(outcome.reads, [], msg=name)
  assert_eq(outcome.host.modules.length(), 0, msg=name)
}

///|
async test "a file of an extension that the server refuses" {
  with_folder("mc-ext-", async fn(base) {
    refuses_file(base, "absent", team_notes_file, "is absent", (_, _) => ())
    refuses_file(
      base,
      "folder",
      "extensions",
      "is a folder, not a regular file",
      (folder, _) => @fs.mkdir(below(folder, "extensions")),
    )
    refuses_file(
      base,
      "parent",
      "../parent-outside/team-notes.wasm",
      "is outside the project folder",
      (_, _) => (),
    )
    refuses_file(
      base,
      "absolute",
      "/opt/ext/team-notes.wasm",
      "has an absolute path",
      (_, _) => (),
    )
    refuses_file(
      base,
      "drive",
      "C:/ext/team-notes.wasm",
      "has an absolute path",
      (_, _) => (),
    )
    // A link of a folder is a junction on Windows, which needs no privilege.
    refuses_file(
      base,
      "link",
      team_notes_file,
      "is outside the project folder",
      (folder, outside) => {
        @fs.symlink(target=outside, below(folder, "extensions"))
      },
    )
    refuses_file(
      base,
      "large",
      team_notes_file,
      "has \{module_bytes.length()} bytes, and the limit is 4 bytes",
      (folder, _) => {
        @fs.mkdir(below(folder, "extensions"))
        @fs.write_file(
          below(below(folder, "extensions"), "team-notes.wasm"),
          module_bytes,
          create_mode=CreateOrTruncate,
        )
      },
      limit=4L,
    )
  })
}

///|
async test "a file of an extension that is a link to a file outside the project" {
  with_folder("mc-ext-", async fn(base) {
    // The system must be able to make a link to a file. `file_link` names the skip when
    // Windows refuses the privilege.
    write_text(below(base, "probe"), "")
    guard file_link(below(base, "probe"), below(base, "probe-link")) else {
      return
    }
    refuses_file(
      base,
      "file-link",
      team_notes_file,
      "is outside the project folder",
      (folder, outside) => {
        @fs.mkdir(below(folder, "extensions"))
        assert_true(
          file_link(
            below(outside, "team-notes.wasm"),
            below(below(folder, "extensions"), "team-notes.wasm"),
          ),
        )
      },
    )
  })
}

///|
async test "a file with the size of the limit loads" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, declaring(team_notes_file))
    let outcome = use_team_notes(folder, limit=module_bytes.length().to_int64())
    assert_eq(outcome.problems(), [])
    assert_eq(outcome.reads, [team_notes_file])
  })
}

///|
async test "a declaration in a local override file of a workspace is no declaration" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, "")
    write_text(
      below(folder, "mission-control.local.toml"),
      declaring(team_notes_file),
    )
    let outcome = use_team_notes(folder)
    assert_eq(outcome.extensions.declarations.length(), 0)
    let problem = outcome.one_problem()
    assert_true(problem.contains("no declaration names it"), msg=problem)
    assert_eq(outcome.reads, [])
  })
}

///|
async test "the server reads no file for a declared extension that no rule plan uses" {
  with_folder("mc-ext-", async fn(folder) {
    workspace_with_module(folder, declaring(team_notes_file))
    let paths = CommentsPaths(
      @core.FolderPath::FolderPath(folder, test_platform()),
    )
    let host = KeepingHost::{ modules: [], }
    let reads = []
    let dictionary = @core.DictionaryProfile(findings=[], audited_paths=[])
    let loaded = load_workspace_rule_plans(
      paths,
      Listings(paths),
      dictionary~,
      on_policy_file_read=path => reads.push(path),
      extensions=ServerExtensions(
        permit=Allow,
        host=host as &@extension.ExtensionHost,
      ),
    )
    // The request knows the declaration, and it prepared nothing for it.
    assert_eq(loaded.extensions.declarations.map(d => d.name), [team_notes()])
    assert_eq(loaded.extensions.found.length(), 0)
    for
      plan in [
        loaded.root_plan,
        loaded.with_dictionary(dictionary, types=@types.TypeIndex::empty()).root_plan,
      ] {
      assert_eq(plan.extensions().length(), 0)
      assert_eq(plan.plan_problems().length(), 0)
    }
    assert_eq(reads, [])
    assert_eq(host.modules.length(), 0)
  })
}

///|
async test "the rule plan of the policy root has no scope, and the rule plan of a bundle has its bundle" {
  with_folder("mc-ext-", async fn(folder) {
    write_text(below(folder, "mission-control.toml"), "")
    @fs.mkdir(below(folder, "notes"))
    write_text(
      below(below(folder, "notes"), "index.md"),
      "---\nokf_version: \"0.3\"\ntitle: Notes\n---\n\n# Notes\n",
    )
    let paths = CommentsPaths(
      @core.FolderPath::FolderPath(folder, test_platform()),
    )
    let dictionary = @core.DictionaryProfile(findings=[], audited_paths=[])
    let loaded = load_workspace_rule_plans(paths, Listings(paths), dictionary~)
    assert_true(loaded.root_plan.scope() is None)
    let scopes = (plans : LoadedWorkspaceRulePlans) => {
      plans.bundles.map(bundle => {
        (
          bundle.root_rel,
          bundle.plan
          .scope()
          .map(labels => labels.map(label => label.to_string())),
        )
      })
    }
    assert_eq(scopes(loaded), [("notes", Some(["notes"]))])
    // A rule plan that the server makes again has the same scope.
    assert_eq(
      scopes(
        loaded.with_dictionary(dictionary, types=@types.TypeIndex::empty()),
      ),
      [("notes", Some(["notes"]))],
    )
  })
}

///|
async test "reason_of strips host paths from OS errors and non-OS errors" {
  with_folder("mc-reason-no-leak-", async fn(base) {
    let missing = below(base, "secret-sub/missing-extension.wasm")
    let os_reason : String? = try {
      let f = @fs.open(missing, mode=ReadOnly)
      f.close()
      None
    } catch {
      err => Some(reason_of(err))
    }
    guard os_reason is Some(text) else {
      fail("expected opening missing file to fail")
    }
    assert_false(text.is_empty())
    assert_false(text.contains(base), msg="OSError leaked host path: \{text}")
    assert_false(
      text.contains("secret-sub"),
      msg="OSError leaked path segment: \{text}",
    )
    assert_false(
      text.contains("missing-extension.wasm"),
      msg="OSError leaked filename: \{text}",
    )
    let non_os : String = fail("cannot read \{missing}: internal details") catch {
      err => reason_of(err)
    }
    assert_eq(non_os, "I/O error")
    assert_false(non_os.contains(base))
  })
}
