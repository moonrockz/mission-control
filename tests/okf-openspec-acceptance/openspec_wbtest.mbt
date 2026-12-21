///|
/// Reads the files under `dir` (relative to the tests module) into a document
/// set, with paths that start with `prefix`.
fn read_tree(dir : String, prefix : String) -> @okf.DocumentSet raise {
  let entries = []
  fn walk(rel : String) raise {
    let full = if rel == "" { dir } else { dir + "/" + rel }
    let names = @fs.read_dir(full).to_owned()
    names.sort()
    for name in names {
      let child = if rel == "" { name } else { rel + "/" + name }
      if @fs.is_dir(dir + "/" + child) {
        walk(child)
      } else {
        entries.push(@okf.FileEntry::{
          path: @okf.StorePath(prefix + "/" + child),
          content: @okf.FileContent::Text(
            @fs.read_file_to_string(dir + "/" + child),
          ),
        })
      }
    }
  }
  walk("")
  @okf.DocumentSet(entries)
}

///|
/// Share only immutable fixtures for the real tree within this test process.
/// Each test can load its inputs first, including when run by name.
fn[T] fixture_once(cache : Ref[T?], load : () -> T raise) -> T raise {
  match cache.val {
    Some(value) => value
    None => {
      let value = load()
      cache.val = Some(value)
      value
    }
  }
}

///|
let cached_repository_tree : Ref[@okf.DocumentSet?] = { val: None, }

///|
fn repository_tree() -> @okf.DocumentSet raise {
  fixture_once(cached_repository_tree, () => {
    read_tree("../openspec", "openspec")
  })
}

///|
fn profiles() -> Array[&@knowledge.Profile] raise {
  [
    @openspec.OpenSpecProfile::of_tree(
      repository_tree(),
      @okf.StoreDir("openspec"),
    ),
  ]
}

///|
let cached_repository_bundle : Ref[@okf.Bundle?] = { val: None, }

///|
fn repository_bundle() -> @okf.Bundle raise {
  fixture_once(cached_repository_bundle, () => {
    @knowledge.load_bundle(
      repository_tree(),
      root=@okf.StoreDir("openspec"),
      profiles=profiles(),
    )
  })
}

///|
let cached_repository_view : Ref[@openspec.OpenSpecView?] = { val: None, }

///|
fn repository_view() -> @openspec.OpenSpecView raise {
  fixture_once(cached_repository_view, () => @openspec.view(repository_bundle()))
}

///|
test "this repository's OpenSpec tree loads as a bundle" {
  let v = repository_view()
  // The OKF change is archived under a dated name.
  guard v.changes
    .iter()
    .find_first(c => c.name.to_string().has_suffix("add-okf-module"))
    is Some(change) else {
    fail("no add-okf-module change")
  }
  assert_eq(change.state, Archived)
  let deltas = change.deltas.iter().map(d => d.capability.to_string()).collect()
  assert_true(deltas.contains("okf/documents"))
  assert_true(deltas.contains("okf/openspec"))
  assert_true(change.task_groups.length() >= 10)
  let providers = @openspec.CapabilityPath("okf/providers")
  guard v.specs.iter().find_first(s => s.capability == providers) is Some(p) else {
    fail("no providers spec")
  }
  assert_true(p.requirements.length() >= 13)
}

///|
test "the OpenSpec checks report nothing for this repository's tree" {
  let report = @knowledge.validate(
    @okf.Knowledge([repository_bundle()]),
    [@knowledge.okf_v02_conformance()],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=profiles(),
  )
  let lines = report
    .findings()
    .map(f => {
      f.rule.to_string() +
      " " +
      f.subject.path_text().unwrap_or("") +
      ":" +
      f.line.map(l => l.to_string()).unwrap_or("") +
      " " +
      f.message
    })
    .iter()
    .collect()
  assert_eq(lines, [], msg=lines.join("\n"))
}

///|
test "importing and exporting this repository's tree keeps every file" {
  let original = repository_tree()
  let imported = @openspec.import_openspec(
    original,
    @okf.StoreDir("openspec"),
    @okf.StoreDir("kb"),
    @okf.LogDate("2026-10-23"),
  ).apply_to(@okf.DocumentSet([]))
  let native = @okf.load_bundle(imported, root=@okf.StoreDir("kb"))
  // The imported bundle is independent of the original repository fixture.
  assert_eq(
    @openspec.view(native).without_lines(),
    repository_view().without_lines(),
  )
  let exported = @openspec.export_openspec(
    imported,
    @okf.StoreDir("kb"),
    @okf.StoreDir("openspec"),
  ).apply_to(@okf.DocumentSet([]))
  let keep = (set : @okf.DocumentSet) => {
    set
    .entries()
    .iter()
    .filter(e => !e.path.name().has_prefix("."))
    .map(e => (e.path.to_string(), e.content.text()))
    .collect()
  }
  assert_eq(keep(exported), keep(original))
}

///|
test "mockup handoffs stay with the HTML through import, export and archive" {
  for name in ["setup", "archive/2026-12-13-setup"] {
    let base = "changes/" + name + "/mockups/"
    let handoff = "[Open](./onboarding.html)\n"
    let html = "<!doctype html>\n<h1>Home</h1>\n"
    let original = @okf.DocumentSet([
      @okf.FileEntry::{
        path: @okf.StorePath("openspec/" + base + "handoff.md"),
        content: Text(handoff),
      },
      @okf.FileEntry::{
        path: @okf.StorePath("openspec/" + base + "onboarding.html"),
        content: Text(html),
      },
    ])
    let imported = @openspec.import_openspec(
      original,
      @okf.StoreDir("openspec"),
      @okf.StoreDir("kb"),
      @okf.LogDate("2026-12-13"),
    ).apply_to(@okf.DocumentSet([]))
    let exported = @openspec.export_openspec(
      imported,
      @okf.StoreDir("kb"),
      @okf.StoreDir("out"),
    ).apply_to(@okf.DocumentSet([]))
    for entry in ["handoff.md", "onboarding.html"] {
      let file = exported.get(@okf.StorePath("out/" + base + entry))
      assert_eq(
        file.map(e => e.content.text()),
        Some(if entry == "handoff.md" { handoff } else { html }),
      )
    }
  }
}

///|
test "custom Markdown schema templates remain assets through import and export" {
  let template = "---\nnot: a concept\n---\n# Template\n"
  let definition = "name: html-design\nversion: 1\n"
  let original = @okf.DocumentSet([
    @okf.FileEntry::{
      path: @okf.StorePath("openspec/schemas/html-design/templates/proposal.md"),
      content: Text(template),
    },
    @okf.FileEntry::{
      path: @okf.StorePath("openspec/schemas/html-design/schema.yaml"),
      content: Text(definition),
    },
  ])
  let profile : &@knowledge.Profile = @openspec.OpenSpecProfile()
  let bundle = @knowledge.load_bundle(
    original,
    root=@okf.StoreDir("openspec"),
    profiles=[profile],
  )
  assert_eq(bundle.documents().length(), 0)
  assert_eq(bundle.assets().length(), 2)
  let imported = @openspec.import_openspec(
    original,
    @okf.StoreDir("openspec"),
    @okf.StoreDir("kb"),
    @okf.LogDate("2026-10-28"),
  ).apply_to(@okf.DocumentSet([]))
  let exported = @openspec.export_openspec(
    imported,
    @okf.StoreDir("kb"),
    @okf.StoreDir("out"),
  ).apply_to(@okf.DocumentSet([]))
  assert_eq(
    exported
    .get(@okf.StorePath("out/schemas/html-design/templates/proposal.md"))
    .map(e => e.content.text()),
    Some(template),
  )
  assert_eq(
    exported
    .get(@okf.StorePath("out/schemas/html-design/schema.yaml"))
    .map(e => e.content.text()),
    Some(definition),
  )
}

///|
test "a standalone or alternative HTML design survives an OpenSpec round trip" {
  let page = b"<!doctype html>\r\n<h1>Review</h1>\r\n"
  for markdown in [false, true] {
    let entries = [
      @okf.FileEntry::{
        path: @okf.StorePath("openspec/changes/example/design.html"),
        content: Bytes(page),
      },
    ]
    if markdown {
      entries.push({
        path: @okf.StorePath("openspec/changes/example/design.md"),
        content: Text("# Alternative\n"),
      })
    }
    let imported = @openspec.import_openspec(
      @okf.DocumentSet(entries),
      @okf.StoreDir("openspec"),
      @okf.StoreDir("kb"),
      @okf.LogDate("2026-12-12"),
    ).apply_to(@okf.DocumentSet([]))
    let exported = @openspec.export_openspec(
      imported,
      @okf.StoreDir("kb"),
      @okf.StoreDir("out"),
    ).apply_to(@okf.DocumentSet([]))
    for entry in entries {
      let relative = entry.path.to_string().strip_prefix("openspec/").unwrap()
      assert_eq(
        exported
        .get(@okf.StorePath("out/" + relative.to_owned()))
        .map(e => e.content),
        Some(entry.content),
      )
    }
    assert_eq(
      exported.get(@okf.StorePath("out/changes/example/design.md")) is Some(_),
      markdown,
    )
  }
}

///|
test "the HTML review proposal and design refer to one local page and the same seven captures" {
  let tree = repository_tree()
  let bundle = @knowledge.load_bundle(tree, root=@okf.StoreDir("openspec"), profiles=[
    @openspec.OpenSpecProfile(),
  ])
  let examples = bundle
    .documents()
    .iter()
    .filter(doc => {
      let path = doc.path().to_string()
      path.has_suffix("review-html-designs/proposal.md") ||
      path.has_suffix("review-html-designs/design.md")
    })
    .collect()
  assert_eq(examples.length(), 2)
  let expected = [
    "mockups/approval.png", "mockups/capability.png", "mockups/compare.png", "mockups/finding.png",
    "mockups/index.html", "mockups/reviews.png", "mockups/rules.png", "mockups/today.png",
  ]
  for document in examples {
    let found = []
    for link in document.linked_files() {
      let name = link.path_part()
      if name.has_prefix("mockups/") {
        guard @okf.resolve_link(bundle, document, link)
          is StoreTarget(path~, escapes=false, ..) else {
          fail("The example must be a local file")
        }
        assert_true(tree.get(path) is Some(_))
        found.push(name)
      }
    }
    found.sort_by((a, b) => a.lexical_compare(b))
    assert_eq(found, expected)
  }
}
