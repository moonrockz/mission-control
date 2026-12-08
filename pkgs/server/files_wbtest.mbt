///|
/// The platform that runs the tests.
fn test_platform() -> @core.Platform {
  machine_platform()
}

///|
/// The path of a file or a folder in a folder, with the separator of the
/// platform.
fn below(folder : String, name : String) -> String {
  let separator = if @async.platform is Windows { "\\" } else { "/" }
  folder + separator + name
}

///|
/// Runs a test with a new folder, and removes the folder after it. The path is
/// canonical, because the folder for temporary files can be a link or a short
/// name.
async fn with_folder(prefix : String, run : async (String) -> Unit) -> Unit {
  let folder = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix~)),
    test_platform(),
  )
  // A test can make a Git repository in the folder, so `@fs.rmdir` is not
  // sufficient: see `remove_tree`.
  defer remove_tree(folder)
  run(folder.to_string())
}

///|
/// Runs Git in a folder. The test fails when Git fails.
async fn run_git(folder : String, args : Array[String]) -> Unit {
  let (code, _, err) = @process.collect_output(
    "git",
    args,
    cwd=folder,
    no_console_window=true,
  )
  assert_eq(code, 0, msg="git \{args.join(" ")}: \{err.text()}")
}

///|
/// Makes a Git repository with the branch `main` in a folder. The repository
/// has the settings of `@core.isolated_git_settings`, so the settings of the
/// machine do not change the test.
async fn init_repository(folder : String) -> Unit {
  run_git(folder, ["init", "--quiet", "--initial-branch=main"])
  for setting in @core.isolated_git_settings() {
    run_git(folder, ["config", setting.name, setting.value])
  }
}

///|
/// The names in a folder, in the order of `String`.
async fn names_in(folder : String) -> Array[String] {
  @fs.readdir(folder, sort=true)
}

///|
/// The text of the refusal of an action.
async fn refusal_of(run : async () -> Unit) -> String {
  run() catch {
    Refusal(text) => return text
    error => fail("not a refusal: \{error}")
  }
  fail("no refusal")
}

///|
/// The rights of a file or a folder, such as `600`. Only for Linux and macOS.
async fn mode_of(path : String) -> String {
  let args = if @async.platform is MacOS { ["-f", "%Lp"] } else { ["-c", "%a"] }
  let (_, output) = @process.collect_stdout("stat", [..args, path])
  output.text().trim().to_owned()
}

///|
async test "a private file has the new text and leaves no other file" {
  with_folder("mc-files-", async fn(folder) {
    let path = below(folder, "projects.json")
    write_private(path, "one é")
    assert_eq(@fs.read_file(path).text(), "one é")
    write_private(path, "two")
    assert_eq(@fs.read_file(path).text(), "two")
    assert_eq(names_in(folder), ["projects.json"])
  })
}

///|
async test "private files and folders are for the current user only" {
  // On Windows the rights of the parent folder apply.
  guard !(@async.platform is Windows) else { return }
  with_folder("mc-files-mode-", async fn(folder) {
    let private_folder = below(below(folder, "instances"), "dev")
    make_private_folder(private_folder)
    assert_eq(mode_of(private_folder), "700")
    let path = below(private_folder, "server.json")
    @fs.write_file(path, "old", permission=0o644)
    write_private(path, "new")
    assert_eq(mode_of(path), "600")
    let open_folder = below(folder, "open")
    @fs.mkdir(open_folder, permission=0o755)
    make_private_folder(open_folder)
    assert_eq(mode_of(open_folder), "700")
  })
}

///|
async test "a private folder can be there already, and a file there is a failure" {
  with_folder("mc-files-folder-", async fn(folder) {
    let private_folder = below(below(folder, "instances"), "dev")
    make_private_folder(private_folder)
    make_private_folder(private_folder)
    assert_true(@fs.kind(private_folder) is Directory)
    let file = below(folder, "file")
    @fs.write_file(file, "")
    let made = try make_private_folder(file) catch {
      _ => false
    } noraise {
      _ => true
    }
    assert_false(made)
  })
}

///|
async test "a write does not use a file that a crash left" {
  with_folder("mc-files-left-", async fn(folder) {
    let path = below(folder, "projects.json")
    @fs.write_file(path + ".new-1", "half of a fi")
    write_private(path, "complete")
    assert_eq(@fs.read_file(path).text(), "complete")
    assert_eq(@fs.read_file(path + ".new-1").text(), "half of a fi")
    assert_eq(names_in(folder), ["projects.json", "projects.json.new-1"])
  })
}

///|
async test "a write that fails raises and removes its new file" {
  with_folder("mc-files-fail-", async fn(folder) {
    // A folder at the path stops each try to replace it.
    let path = below(folder, "projects.json")
    @fs.mkdir(path)
    let written = try write_private(path, "text") catch {
      _ => false
    } noraise {
      _ => true
    }
    assert_false(written)
    assert_eq(names_in(folder), ["projects.json"])
  })
}

///|
async test "on Windows a write waits while the old file is in use" {
  guard @async.platform is Windows else { return }
  with_folder("mc-files-wait-", async fn(folder) {
    // A folder at the path gives the same error as a program that reads the old
    // file and does not let others replace it.
    let path = below(folder, "projects.json")
    @fs.mkdir(path)
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        @async.sleep(150)
        @fs.rmdir(path)
      })
      write_private(path, "text")
    })
    assert_eq(@fs.read_file(path).text(), "text")
    assert_eq(names_in(folder), ["projects.json"])
  })
}

///|
async test "a reader sees a complete file during many writes" {
  with_folder("mc-files-read-", async fn(folder) {
    let path = below(folder, "projects.json")
    let texts = ["a".repeat(20_000), "b".repeat(30_000)]
    write_private(path, texts[0])
    let mut writing = true
    let mut reads = 0
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        while writing {
          let text = @fs.read_file(path).text()
          assert_true(texts.contains(text), msg="\{text.length()} characters")
          reads += 1
        }
      })
      for i in 0..<50 {
        write_private(path, texts[i % 2])
      }
      writing = false
    })
    assert_true(reads > 0)
  })
}

///|
async test "a folder gets its canonical path" {
  with_folder("mc-files-canonical-", async fn(folder) {
    let docs = below(folder, "Docs é #1")
    @fs.mkdir(docs)
    let link = below(folder, "link")
    // On Windows this is a junction, which needs no privilege.
    @fs.symlink(target=docs, link)
    let platform = test_platform()
    for text in [docs, docs + "/", docs + "/../Docs é #1/.", link] {
      assert_eq(canonical_folder(text).to_string(), docs)
    }
    if platform is Windows {
      for text in [docs.to_lower(), docs.replace_all(old="\\", new="/")] {
        assert_eq(canonical_folder(text).to_string(), docs)
      }
    }
  })
}

///|
async test "the real path of a folder is the one that the server saves" {
  with_folder("mc-files-real-", async fn(folder) {
    let docs = below(folder, "docs")
    @fs.mkdir(docs)
    @fs.mkdir(below(docs, "a"))
    let link = below(folder, "link")
    @fs.symlink(target=docs, link)
    @async.with_task_group(async fn(group) {
      let real = async fn(text : String) -> String {
        let path = @core.FolderPath(text, test_platform())
        real_folder(path, reads=group).to_string()
      }
      for text in [docs, link, below(link, "a")] {
        assert_eq(real(text), canonical_folder(text).to_string())
      }
      // A user can still remove a project whose folder is gone.
      assert_eq(real(below(link, "gone")), below(docs, "gone"))
      assert_eq(
        real(below(below(link, "gone"), "b")),
        below(below(docs, "gone"), "b"),
      )
      @fs.rmdir(below(docs, "a"))
      @fs.rmdir(docs)
      assert_eq(real(docs), docs)
    })
  })
}

///|
async test "real_folder_strict fails closed on missing path and timeout" {
  with_folder("mc-files-real-strict-", async fn(folder) {
    let docs = below(folder, "docs")
    @fs.mkdir(docs)
    let link = below(folder, "link")
    @fs.symlink(target=docs, link)
    @async.with_task_group(async fn(group) {
      let strict = async fn(text : String) -> String? {
        let path = @core.FolderPath(text, test_platform())
        real_folder_strict(path, reads=group).map(p => p.to_string())
      }
      assert_eq(strict(link), Some(canonical_folder(docs).to_string()))
      assert_eq(strict(below(folder, "missing")), None)
      let timeout_path = @core.FolderPath(docs, test_platform())
      let timed_out = limited_folder_strict(
        timeout_path,
        reads=group,
        limit=Duration(20),
        read=async fn(_) noraise {
          @async.sleep(200)
          Some(timeout_path)
        },
      )
      assert_eq(timed_out, None)
    })
  })
}

///|
async test "a folder that does not answer keeps its path" {
  @async.with_timeout(5000, () => {
    @async.with_task_group(async fn(group) {
      let path = @core.FolderPath(
        if test_platform() is Windows {
          "C:\\off"
        } else {
          "/off"
        },
        test_platform(),
      )
      let found = limited_folder(path, reads=group, limit=Duration(20), read=async fn(
        _,
      ) noraise {
        @async.sleep(60_000)
        path
      })
      assert_eq(found, path)
      group.return_immediately(())
    })
  })
}

///|
async test "a refused folder has a message with the path and the problem" {
  with_folder("mc-files-refused-", async fn(folder) {
    let platform = test_platform()
    let refused = async fn(text : String) {
      refusal_of(async fn() { canonical_folder(text) |> ignore })
    }
    let nope = below(folder, "nope")
    let notes = below(folder, "notes.txt")
    @fs.write_file(notes, "notes")
    assert_eq(refused(nope), "\{nope} does not exist")
    assert_eq(refused(notes), "\{notes} is not a folder")
    assert_eq(refused(notes + "/"), "\{notes} is not a folder")
    let inside = below(notes, "a")
    assert_eq(refused(inside), "\{inside} does not exist")
    // Another program gets the same texts before it starts the desktop app.
    for text in [nope, notes] {
      let path = @core.FolderPath(text, platform)
      assert_eq(
        refusal_of(async fn() { existing_folder(path) |> ignore }),
        refused(text),
      )
    }
    let path = @core.FolderPath(folder, platform)
    assert_eq(existing_folder(path), canonical_folder(folder))
    assert_eq(refused("docs"), "Use a full path. docs is relative.")
    assert_eq(refused("../docs"), "Use a full path. ../docs is relative.")
    assert_eq(refused(""), "Use a full path. The path is empty.")
    if platform is Windows {
      for text in ["\\\\server", "//server", "\\\\.\\C:\\a"] {
        assert_eq(
          refused(text),
          "\{text} is not the path of a folder. Use a full path.",
        )
      }
    }
  })
}

///|
async test "the reason of a failure has the text of the system only" {
  with_folder("mc-files-reason-", async fn(folder) {
    let reason = try @fs.read_file(below(folder, "nope")) catch {
      error => reason_of(error)
    } noraise {
      _ => fail("the file is there")
    }
    assert_true(reason.length() > 5, msg=reason)
    for part in ["OSError", "nope", "\"", "@fs"] {
      assert_false(reason.contains(part), msg=reason)
    }
  })
}

///|
async test "on Windows a file that another program has open is removed later" {
  guard @async.platform is Windows else { return }
  with_folder("mc-files-remove-", async fn(folder) {
    let path = below(folder, "server.json.new-1")
    let ready = below(folder, "ready")
    @fs.write_file(path, "secret")
    // The program does not let others remove the file while it has it open.
    let script =
      $|$file = [IO.File]::Open('\{path}', 'Open', 'Read', 'Read')
      $|[IO.File]::WriteAllText('\{ready}', '')
      $|Start-Sleep -Milliseconds 300
      $|$file.Close()
    @async.with_task_group(async fn(group) {
      group.spawn_bg(async fn() {
        @process.run(
          "powershell.exe",
          ["-NoProfile", "-NonInteractive", "-Command", script],
          no_console_window=true,
        )
        |> ignore
      })
      @async.with_timeout(20_000, async fn() {
        while !@fs.exists(ready) {
          @async.sleep(5)
        }
      })
      let removed = try @fs.remove(path) catch {
        _ => false
      } noraise {
        _ => true
      }
      assert_false(removed)
      remove_made(path)
      assert_false(@fs.exists(path))
    })
  })
}

///|
async test "a file that cannot be removed does not stop the others" {
  with_folder("mc-files-stuck-", async fn(folder) {
    let home = { "MISSION_CONTROL_HOME": folder }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    let stuck = below(instance.path(), "server.json.new-1")
    // The function can remove an empty folder, but not this one.
    make_private_folder(below(stuck, "in"))
    for name in ["server.json.new-2", "projects.toml.new-3"] {
      @fs.write_file(below(instance.path(), name), name)
    }
    let logs = []
    remove_left_files(instance, text => logs.push(text))
    assert_eq(names_in(instance.path()), ["server.json.new-1"])
    assert_eq(logs.length(), 1)
    assert_true(logs[0].has_prefix("\{stuck} is not removed: "))
  })
}

///|
async test "the files that a crash left are removed, and no other file" {
  with_folder("mc-files-old-", async fn(folder) {
    let home = { "MISSION_CONTROL_HOME": folder }
    let instance = @core.BaseFolder::of_env(test_platform(), home).instance(
      @app.InstanceName::dev(),
    )
    make_private_folder(instance.path())
    let kept = [
      "projects.toml", "server.json", "server.json.new-", "server.json.new-1.txt",
      "server.json.new-a", "server.lock", "server.log.new-1",
    ]
    let left = [
      "projects.toml.new-2", "server.json.new-1", "server.json.new-12",
    ]
    for name in kept + left {
      @fs.write_file(below(instance.path(), name), name)
    }
    kept.sort()
    let logs = []
    remove_left_files(instance, text => logs.push(text))
    assert_eq(names_in(instance.path()), kept)
    remove_left_files(instance, text => logs.push(text))
    assert_eq(names_in(instance.path()), kept)
    assert_eq(logs, [])
  })
}
