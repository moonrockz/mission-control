// The differential law of design TST-1 (task 2.3): for generated html-design states, the check of
// the install engine gives the messages of the 0.2.0 oracle, in the same order. No state has a
// CRLF-only difference.

///|
let versions : ReadOnlyArray[String] = ["0.1.0", "0.2.0", "0.3.0"]

///|
let configs : ReadOnlyArray[String?] = [
  Some("schema: html-design\ncontext: x\n"),
  Some("schema: spec-driven\n"),
  None,
  Some("schema: [broken"),
]

///|
fn html_tool(version : String) -> @extension.Tool {
  @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version::Version(version),
  ) catch {
    error => abort("tool: \{error}")
  }
}

///|
/// Edit the `files` object of a lock text.
fn edit_files(lock : String, edit : (Map[String, Json]) -> Unit) -> String {
  let parsed : Json? = Some(@json.parse(lock)) catch { _ => None }
  guard parsed is Some(Object(fields)) &&
    fields.get("files") is Some(Object(files)) else {
    abort("the lock has no files object")
  }
  edit(files)
  Json::object(fields).stringify(indent=2) + "\n"
}

///|
test "law: the engine gives the html-design messages of tools 0.2.0 in the same order" {
  @expect.for_all(
    (s : Seeds) => {
      let all = @extension.files()
      let lock_version = versions[pick(s.a, versions.length())]
      let check_version = versions[pick(s.a >> 4, versions.length())]
      let mut lock = Some(@extension.lock_text(html_tool(lock_version)))
      let disk : Map[String, String] = Map([])
      for i, file in all {
        match pick(s.b >> (2 * i), 4) {
          0 | 1 => disk.set(file.path(), file.content())
          2 => disk.set(file.path(), "Local edit \{i}")
          _ => ()
        }
      }
      // Edits of the lock entries, from the bits of `c`.
      for i, file in all {
        match pick(s.c >> (3 * i), 8) {
          0 =>
            lock = lock.map(text => {
              edit_files(text, files => files.remove(file.path()))
            })
          1 =>
            lock = lock.map(text => {
              edit_files(text, files => {
                files.set(
                  file.path(),
                  Json::string(@extension.digest("Local edit \{i}").text()),
                )
              })
            })
          _ => ()
        }
      }
      match pick(s.d, 8) {
        0 => lock = None
        1 =>
          lock = lock.map(text => {
            edit_files(text, files => {
              files.set(
                "scripts/openspec-ext.mbtx",
                Json::string("0".repeat(64)),
              )
            })
          })
        2 => lock = Some("{}")
        3 =>
          lock = Some(
            "{\"format\": 1, \"extension\": \"html-design\", \"module\": \"moonrockz/openspec-ext\", \"version\": \"0.1.0\", \"files\": {}}",
          )
        _ => ()
      }
      let config = configs[pick(s.d >> 4, configs.length())]
      let bundle_level = bit(s.d, 8)
      let level : @extension.CheckLevel = if bundle_level {
        Bundle(html_tool(check_version))
      } else {
        Snapshot
      }
      let file = (f : @extension.BundleFile) => disk.get(f.path())
      let engine = @extension.check_snapshot(lock~, config~, file~, level~).map(p => {
          p.message()
        },
      )
      let oracle = oracle_check(
        lock~,
        config~,
        file~,
        bundle=if bundle_level {
          Some(("moonrockz/mission-control-tools", check_version))
        } else {
          None
        },
      )
      @expect.expect(engine).to_equal(oracle)
    },
    count=400U,
    max_size=20U,
    seed=0xB0D1_0008UL,
  )
}
