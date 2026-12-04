///|
/// Runs a test on Linux only, because only Linux has shared engines and a menu in files.
async fn on_linux(run : async (String) -> Unit) -> Unit {
  guard platform is Linux else { return }
  with_base(run)
}

///|
fn engine_in(base : String, id : String) -> String raise {
  site_in(base, "dev").engine_folder(@desktop.EngineId(id))
}

///|
async test "the apps share an engine" {
  on_linux(base => {
    install(base, "dev", build(base, "1.0.0")) |> ignore
    let engine = engine_in(base, "cef-1")
    assert_eq(@fs.realpath(join(base, "desktop/dev/engine")), engine)
    assert_eq(read(join(engine, "cef/bin/lib.bin")), "cef-1")
    // The second app gets the engine that is there.
    write(join(engine, "mark"), "")
    assert_eq(install(base, "review-42", build(base, "1.1.0")), [
      "keep cef-1", "app.tar.gz", "replace", "1.1.0",
    ])
    assert_eq(@fs.realpath(join(base, "desktop/review-42/engine")), engine)
    assert_eq(@fs.exists(join(engine, "mark")), true)
  })
}

///|
async test "an installation repairs a damaged engine for all apps" {
  on_linux(base => {
    let built = build(base, "1.0.0")
    install(base, "dev", built) |> ignore
    install(base, "review-42", built) |> ignore
    let engine = engine_in(base, "cef-1")
    let library = join(engine, "cef/bin/lib.bin")
    let link = join(engine, "cef/lib-link.bin")
    let damages : Array[async () -> Unit] = [
      () => @fs.remove(library),
      () => @fs.remove(link),
      () => @fs.write_file(library, "c", create_mode=CreateOrTruncate),
      () => @fs.remove(join(engine, engine_size_file)),
      () => remove_tree(engine),
    ]
    for damage in damages {
      damage()
      assert_eq(install(base, "dev", built), [
        "app.tar.gz", "engine.tar.gz", "replace", "1.0.0",
      ])
      assert_eq(read(library), "cef-1")
      assert_eq(read(link), "cef-1")
      assert_eq(@fs.realpath(join(base, "desktop/review-42/engine")), engine)
      assert_eq(@fs.exists("\{engine}.damaged"), false)
      // The engine is complete now.
      assert_eq(install(base, "review-42", built)[0], "keep cef-1")
    }
  })
}

///|
async test "an engine stays until no app uses it" {
  on_linux(base => {
    let old = engine_in(base, "cef-1")
    let new = engine_in(base, "cef-2")
    let first = build(base, "1.0.0")
    let second = build(base, "1.1.0", engine="cef-2")
    install(base, "dev", first) |> ignore
    install(base, "review-42", first) |> ignore
    install(base, "dev", second) |> ignore
    assert_eq(@fs.exists(old), true)
    // Another run makes an app with the old engine now.
    let next = site_in(base, "next")
    let stage = next.prepare(_ => ())
    let app = join(stage, app_name)
    assert_eq(next.link_engine(@desktop.EngineId("cef-1"), app), true)
    install(base, "review-42", second) |> ignore
    assert_eq(@fs.exists(old), true)
    remove(stage)
    next.remove_unused_engines(_ => ())
    assert_eq(@fs.exists(old), false)
    assert_eq(@fs.exists(new), true)
  })
}

///|
async test "a failed installation leaves no engine after the next one" {
  on_linux(base => {
    let wrong = build(base, "1.0.0", engine="cef-2", change_app=async fn(app) {
      @fs.remove(join(app, "bin/mission-control-desktop"))
    })
    guard failure_of(() => ignore(install(base, "dev", wrong)))
      is Some(Failed(_)) else {
      fail("no failure")
    }
    install(base, "dev", build(base, "1.1.0")) |> ignore
    assert_eq(@fs.exists(engine_in(base, "cef-2")), false)
    assert_eq(@fs.exists(engine_in(base, "cef-1")), true)
  })
}

///|
async test "the instance with the name engine is not an engine" {
  on_linux(base => {
    // The lock of the instance and the lock of the engines are different files, so this
    // ends.
    @async.with_timeout(30_000, () => {
      ignore(install(base, "engine", build(base, "1.0.0")))
    })
    let site = site_in(base, "engine")
    let new_folder = site.new_folder(1L)
    write(join(new_folder, "mark"), "")
    write(join(site.old_folder(), "mark"), "")
    site_in(base, "dev").remove_unused_engines(_ => ())
    assert_eq(@fs.exists(join(new_folder, "mark")), true)
    assert_eq(@fs.exists(join(site.old_folder(), "mark")), true)
    assert_eq(
      @fs.realpath(join(site.folder, "engine")),
      engine_in(base, "cef-1"),
    )
  })
}

///|
async test "an app moves only while no run looks for unused engines" {
  on_linux(base => {
    let site = site_in(base, "dev")
    install(base, "dev", build(base, "1.0.0")) |> ignore
    // Runs a step while another run has the engines. The app must not be there before that
    // run ends.
    let other = site_in(base, "other").lock_engines()
    @fs.rename(site.folder, site.old_folder(), replace=false)
    @async.with_task_group(group => {
      // The old app comes back after a run that did not end.
      group.spawn_bg(() => ignore(site.prepare(_ => ())))
      @async.sleep(300)
      let early = @fs.exists(site.folder)
      other.close()
      assert_eq(early, false)
    })
    assert_eq(installed_version(base, "dev"), "1.0.0")
    // The new app comes to its place.
    let second = build(base, "1.1.0")
    let other = site_in(base, "other").lock_engines()
    @async.with_task_group(group => {
      group.spawn_bg(() => ignore(install(base, "dev", second)))
      @async.sleep(500)
      let early = read(site.place.program().to_string())
      other.close()
      assert_eq(early, "1.0.0")
    })
    assert_eq(installed_version(base, "dev"), "1.1.0")
  })
}

///|
async test "the menu entry and its icons replace the old ones" {
  on_linux(base => {
    let built = build(base, "1.0.0")
    let env_vars = { "HOME": base, "XDG_DATA_HOME": join(base, "data") }
    let applications = join(base, "data/applications")
    let provider = provider_of(base, built.source(), env_vars~)
    let steps = []
    for _ in 0..<2 {
      provider.install(instance("dev"), built.release(), report=event => {
        add_step(steps, event)
      })
      |> ignore
      assert_eq(@fs.readdir(applications), [
        "dev.moonrockz.mission-control.dev.desktop",
      ])
      let file = join(applications, "dev.moonrockz.mission-control.dev.desktop")
      let text = read(file)
      assert_true(text.contains("Name=Mission Control (dev)"))
      assert_true(text.contains(place_in(base, "dev").program().to_string()))
      for size in icon_sizes {
        assert_eq(
          read(
            join(
              base,
              "data/icons/hicolor/\{size}x\{size}/apps/dev.moonrockz.mission-control.dev.png",
            ),
          ),
          "icon \{size}",
        )
      }
      // A link does not lead the next run to another file.
      let mine = join(base, "mine.desktop")
      write(mine, "mine")
      @fs.remove(file)
      @fs.symlink(target=mine, file)
      assert_eq(read(mine), "mine")
    }
    assert_eq(read(join(base, "mine.desktop")), "mine")
    assert_eq(
      steps,
      [
        ..complete_steps("1.0.0"),
        "keep cef-1",
        "app.tar.gz",
        "replace",
        "1.0.0",
      ],
    )
    // A menu that cannot change is no failure of the installation.
    remove(applications)
    write(applications, "a file")
    steps.clear()
    provider.install(instance("dev"), built.release(), report=event => {
      add_step(steps, event)
    })
    |> ignore
    guard steps is [.., entry, "1.0.0"] &&
      entry.has_prefix("The entry in the application menu is not complete.") else {
      fail(steps.join("; "))
    }
  })
}

///|
async test "the check of the programs goes on when a process ends" {
  on_linux(base => {
    let site = site_in(base, "dev")
    @async.with_task_group(group => {
      for _ in 0..<4 {
        group.spawn_bg(no_wait=true, () => {
          for ;; {
            ignore(@process.run("/bin/true", []))
          }
        })
      }
      for _ in 0..<50 {
        assert_eq(site.runs(), false)
      }
    })
  })
}
