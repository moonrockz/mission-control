///|
/// Runs a test on macOS only, with the app of the instance `dev` in a folder `Applications`.
async fn on_macos(
  run : async (String, Site, String, Map[String, String]) -> Unit,
) -> Unit {
  guard platform is MacOs else { return }
  with_base(base => {
    let env_vars = { "HOME": join(base, "home") }
    let place = place_in(base, "dev")
    let site = Site(
      place,
      @desktop.AppEntry::of_env(place, platform, env_vars),
      platform,
    )
    run(
      base,
      site,
      join(base, "home/Applications/Mission Control (dev).app"),
      env_vars,
    )
  })
}

///|
async fn install_bundle(
  base : String,
  built : Built,
  env_vars : Map[String, String],
) -> Unit {
  provider_of(base, built.source(), env_vars~).install(
    instance("dev"),
    built.release(),
    report=_ => (),
  )
  |> ignore
}

///|
async test "the bundle is in the folder Applications, and the instance has a link to it" {
  on_macos((base, site, bundle, env_vars) => {
    install_bundle(base, build(base, "1.0.0"), env_vars)
    assert_eq(kind_of(site.place.app().to_string()), Some(SymLink))
    assert_eq(kind_of(bundle), Some(Directory))
    assert_eq(installed_version(base, "dev"), "1.0.0")
    // The second one copies the engine through the link.
    let second = build(base, "1.1.0")
    @fs.remove(join(second.folder, "engine.tar.gz"))
    install_bundle(base, second, env_vars)
    assert_eq(installed_version(base, "dev"), "1.1.0")
    assert_eq(read(join(bundle, "Contents/cef/bin/lib.bin")), "cef-1")
    assert_eq(read(join(bundle, "Contents/Resources/engine.pak")), "cef-1")
    assert_eq(@fs.readdir(parent(bundle)), ["Mission Control (dev).app"])
    assert_eq(app_names(base), ["dev", "dev.lock"])
  })
}

///|
async test "another app with the same name stays" {
  on_macos((base, _, bundle, env_vars) => {
    let mine = join(bundle, "Contents/mine.txt")
    write(mine, "mine")
    assert_eq(
      failure_of(() => install_bundle(base, build(base, "1.0.0"), env_vars)),
      Some(
        Failed(
          "\{bundle} is another app. Move it or give it another name, and run the command again.",
        ),
      ),
    )
    assert_eq(read(mine), "mine")
    assert_eq(app_names(base), ["dev.lock"])
  })
}

///|
async test "another app stays when an old link has its path" {
  on_macos((base, _, bundle, env_vars) => {
    install_bundle(base, build(base, "1.0.0"), env_vars)
    // The user removes our app, and puts another one with this name there.
    remove(bundle)
    let mine = join(bundle, "Contents/mine.txt")
    write(mine, "mine")
    guard failure_of(() => install_bundle(base, build(base, "1.1.0"), env_vars))
      is Some(Failed(_)) else {
      fail("no failure")
    }
    assert_eq(read(mine), "mine")
  })
}

///|
async test "an app with its bundle in the folder of the instance moves" {
  on_macos((base, _, bundle, env_vars) => {
    install(base, "dev", build(base, "1.0.0")) |> ignore
    install_bundle(base, build(base, "1.1.0"), env_vars)
    assert_eq(installed_version(base, "dev"), "1.1.0")
    assert_eq(kind_of(bundle), Some(Directory))
    // A trial folder has no link to the folder of the user.
    install(base, "dev", build(base, "1.2.0")) |> ignore
    assert_eq(kind_of(place_in(base, "dev").app().to_string()), Some(Directory))
  })
}

///|
async test "each step of an exchange that ended early gives the old bundle back" {
  on_macos((base, site, bundle, env_vars) => {
    install_bundle(base, build(base, "1.0.0"), env_vars)
    let link = site.place.app().to_string()
    async fn comes_back() -> Unit {
      remove(site.prepare(_ => ()))
      assert_eq(installed_version(base, "dev"), "1.0.0")
      assert_eq(kind_of(bundle), Some(Directory))
      assert_eq(app_names(base), ["dev", "dev.lock"])
    }
    // After the first move.
    @fs.rename(site.folder, site.old_folder())
    comes_back()
    // After the second one.
    @fs.rename(site.folder, site.old_folder())
    @fs.rename(bundle, site.old_bundle())
    comes_back()
    // After the third one, the link of the new app has no bundle.
    @fs.rename(site.folder, site.old_folder())
    @fs.rename(bundle, site.old_bundle())
    @fs.mkdir(site.folder)
    @fs.symlink(target=bundle, link)
    comes_back()
    // After the last one, the new app is there.
    @fs.rename(site.folder, site.old_folder())
    @fs.rename(bundle, site.old_bundle())
    @fs.mkdir(site.folder)
    @fs.symlink(target=bundle, link)
    write(site.place.program().to_string(), "1.1.0") catch {
      _ => {
        @fs.mkdir(join(bundle, "Contents/MacOS"), recursive=true)
        write(site.place.program().to_string(), "1.1.0")
      }
    }
    remove(site.prepare(_ => ()))
    assert_eq(read(site.place.program().to_string()), "1.1.0")
    assert_eq(app_names(base), ["dev", "dev.lock"])
  })
}
