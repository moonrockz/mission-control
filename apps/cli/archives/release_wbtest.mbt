// The releases of the tests: small archives that the `tar` of the system makes.

///|
/// The platform of the machine that runs the test.
let platform : @core.Platform = match @async.platform {
  Windows => Windows
  MacOS => MacOs
  Linux => Linux
}

///|
/// The name of the processor for which each platform has an app.
let machine : @desktop.Machine = @desktop.Machine(
  platform,
  if platform is MacOs {
    "arm64"
  } else {
    "x86_64"
  },
)

///|
fn version(text : String) -> @contracts.Version raise {
  @contracts.Version::Version(text)
}

///|
fn instance(text : String) -> @app.InstanceName raise {
  @app.InstanceName::InstanceName(text)
}

///|
/// The folder of a trial, so no test changes a menu of this machine.
fn trial_env(base : String) -> Map[String, String] {
  { "MISSION_CONTROL_HOME": base }
}

///|
/// Runs a test in an empty base folder, without a link in its path.
async fn with_base(run : async (String) -> Unit) -> Unit {
  let base = @fs.realpath(@fs.tmpdir(prefix="mc-install-"))
  defer @async.protect_from_cancel(() => remove(base))
  run(base)
}

///|
/// Writes a file and the folders above it.
async fn write(path : String, text : String) -> Unit {
  @fs.mkdir(parent(path), recursive=true, allow_exist=true)
  @fs.write_file(path, text, create_mode=CreateOrTruncate)
}

///|
async fn read(path : String) -> String {
  @fs.read_file(path).text()
}

///|
fn place_in(base : String, name : String) -> @desktop.InstallPlace raise {
  @desktop.InstallPlace(
    instance(name),
    @core.BaseFolder::of_env(platform, trial_env(base)),
    platform,
  )
}

///|
/// The app without an entry in a menu.
fn site_in(base : String, name : String) -> Site raise {
  Site(place_in(base, name), NoEntry, platform)
}

///|
fn provider_of(
  base : String,
  source : &@desktop.ReleaseSource,
  env_vars~ : Map[String, String] = trial_env(base),
  logger~ : &@logging.Logger = @logging.null_logger(),
) -> ArchiveProvider raise {
  {
    source,
    base: @core.BaseFolder::of_env(platform, trial_env(base)),
    platform,
    machine,
    env_vars,
    signs: false,
    logger,
  }
}

///|
/// The files of a release on this platform. The text of the program is the version.
priv struct Built {
  /// The folder with the archives and their list.
  folder : String
  files : @desktop.ReleaseFiles
  version : @contracts.Version
}

///|
fn Built::release(self : Built) -> @desktop.DesktopRelease {
  @desktop.DesktopRelease::stable(self.version, files=Some(self.files))
}

///|
fn Built::source(self : Built) -> FolderSource raise {
  FolderSource(@core.FolderPath(self.folder, platform))
}

///|
/// The start of the paths in the app that the app and the engine share. On macOS the app is
/// a bundle.
fn content_of(base : String) -> String raise {
  guard platform is MacOs else { return "" }
  let place = place_in(base, "dev")
  place.app().name() + "/Contents/"
}

///|
/// Makes the archives of a release below `base`. `app` and `engine` change the folders
/// before they go into the archives.
async fn build(
  base : String,
  version_text : String,
  engine~ : String = "cef-1",
  change_app~ : async (String) -> Unit = _ => (),
) -> Built {
  let folder = join(base, "releases/\{version_text}-\{engine}")
  let place = place_in(base, "dev")
  let site = site_in(base, "dev")
  let content = content_of(base)
  let app = join(folder, "app")
  for path in [place.program(), place.binary()] {
    write(site.in_folder(app, path), version_text)
  }
  write(join(app, "\{content}Resources/app.txt"), version_text)
  for size in icon_sizes {
    write(join(app, "icons/\{size}.png"), "icon \{size}")
  }
  change_app(app)
  let engine_folder = join(folder, "engine")
  write(join(engine_folder, "\{content}Resources/engine.pak"), engine)
  write(join(engine_folder, "\{content}cef/bin/lib.bin"), engine)
  write(join(engine_folder, "\{content}cef/locales/en.pak"), "en")
  if platform is Linux {
    // The engine of a release also has links there.
    @fs.symlink(
      target="bin/lib.bin",
      join(engine_folder, "\{content}cef/lib-link.bin"),
    )
  }
  let files : @desktop.ReleaseFiles = {
    app: pack(app, "app.tar.gz"),
    engine_id: @desktop.EngineId(engine),
    engine: pack(engine_folder, "engine.tar.gz"),
  }
  let version = version(version_text)
  let built = { folder, files, version, }
  built.write_list()
  built
}

///|
/// Writes the list with the archives of `files`.
async fn Built::write_list(self : Built) -> Unit {
  guard machine.app() is Some(app_platform) else { fail("no platform") }
  let list = @desktop.ReleaseList(
    self.version,
    Map([(app_platform, self.files)]),
  )
  write(
    join(self.folder, @desktop.release_list_file),
    list.to_json().stringify(),
  )
}

///|
/// Packs a folder into an archive next to it.
async fn pack(folder : String, name : String) -> @desktop.ArchiveFile {
  let path = join(parent(folder), name)
  let env_vars = @env.get_env_vars()
  run_tool(tar_program(platform, env_vars), ["-czf", path, "-C", folder, "."])
  let bytes = @fs.read_file(path).binary()
  let hash = @crypto.SHA256::new()
  hash.update(bytes)
  @desktop.ArchiveFile(
    @desktop.FileName(name),
    bytes.length().to_double(),
    @desktop.Sha256(hex(hash.finalize())),
  )
}

///|
/// Installs a release for an instance, and gives the steps without the progress.
async fn install(
  base : String,
  name : String,
  built : Built,
  source~ : &@desktop.ReleaseSource = built.source(),
) -> Array[String] {
  let steps = []
  let installed = provider_of(base, source).install(
    instance(name),
    built.release(),
    report=event => add_step(steps, event),
  )
  assert_eq(installed, {
    instance: instance(name),
    version: Some(built.version),
    build: None,
    program: place_in(base, name).program(),
  })
  steps
}

///|
fn add_step(steps : Array[String], event : @desktop.InstallEvent) -> Unit {
  match event {
    ArchiveStarted(archive) => steps.push(archive.name().to_string())
    ArchiveProgress(_) => ()
    EngineKept(id) => steps.push("keep \{id.to_string()}")
    Replacing => steps.push("replace")
    Incomplete(text) => steps.push(text)
    Installed(version) => steps.push(version.to_string())
  }
}

///|
/// The steps of an installation that gets both archives.
fn complete_steps(version : String) -> Array[String] {
  ["app.tar.gz", "engine.tar.gz", "replace", version]
}

///|
/// The failure of an action.
async fn failure_of(action : async () -> Unit) -> @desktop.ProviderError? {
  action() catch {
    error => return Some(failure(error))
  }
  None
}

///|
/// The names in the folder of the apps. The lock and the engines are there only on Linux, so
/// they do not count.
async fn app_names(base : String) -> Array[String] {
  @fs.readdir(join(base, "desktop"), sort=true).filter(name => {
    !name.has_prefix(engine_prefix)
  })
}

///|
/// The path of a file of the app in `desktop/<instance>`.
fn file_in(base : String, name : String, path : String) -> String raise {
  let content = content_of(base)
  join(base, "desktop/\{name}/\{content}\{path}")
}

///|
/// The version of the app in its place, also in its record.
async fn installed_version(base : String, name : String) -> String {
  let program = read(place_in(base, name).program().to_string())
  let record = site_in(base, name).record()
  guard record is Some({ version, .. }) && version.to_string() == program else {
    fail("The record in \{base} is not the one of the app.")
  }
  program
}
