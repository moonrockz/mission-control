///|
/// The permit of a machine for the extensions that a file of a project declares. The server
/// gets it from the command that starts it, so the type is in the core of the server.
pub using @core {type ProjectExtensions}

///|
/// The section `extensions`.
#derive(Eq, Debug)
pub(all) struct ExtensionSettings {
  /// The permit for an extension that a file of a project declares.
  project : ProjectExtensions
}

///|
/// The permit of a value of `extensions.project`, or `None` for a wrong value.
fn project_permit(raw : Raw) -> ProjectExtensions? {
  match raw {
    Text("allow") => Some(Allow)
    Text("deny") => Some(Deny)
    _ => None
  }
}

///|
/// The key of the permit.
let permit_key : String = "extensions.project"

///|
/// The section `extensions`. Without the key, the permit is `Deny`. A wrong value is a
/// warning and the permit is `Deny`: a command that uses no extension must not stop for it.
pub fn AppConfig::extensions(self : AppConfig) -> Checked[ExtensionSettings] {
  let section = self.section(ExtensionsSection)
  // A section that is not a table sets no permit.
  section.warnings.append(section.errors)
  let project : ProjectExtensions = match section.values.get("project") {
    None | Some(Other) => Deny
    Some(raw) =>
      match project_permit(raw) {
        Some(permit) => permit
        None => {
          section.warnings.push({
            key: permit_key,
            origin: origin_of(self.config, permit_key),
            message: "`\{permit_key}` has a wrong value. It must be allow or deny. The command uses deny.",
          })
          Deny
        }
      }
  }
  {
    settings: Ok({ project, }),
    warnings: ReadOnlyArray::from_array(section.warnings),
  }
}

///|
/// True when the value of the permit is not `allow` or `deny`.
fn AppConfig::permit_is_wrong(self : AppConfig) -> Bool {
  match self.section(ExtensionsSection).values.get("project") {
    None | Some(Other) => false
    Some(raw) => project_permit(raw) is None
  }
}

///|
/// The place that set a key of the configuration, for the trust of a declaration.
#derive(Eq, Debug)
pub(all) enum KeyPlace {
  /// The file of the machine.
  SystemFile
  /// The file of the user.
  UserFile
  /// A file that a repository has: the project file, the file of a member, or a file for an
  /// environment or a profile next to it.
  ProjectFile
  /// An override file in the folder of a project. A repository can commit a file with that
  /// name.
  LocalOverrideFile
  /// A place that is not a file of the configuration search.
  OtherPlace
}

///|
/// The place of an origin. `machine_files` has the system file and the user file that the
/// search of the machine loaded: the search upward for a project file can find the same file
/// of the user again, and it is then still the file of the user.
pub fn KeyPlace::of_origin(
  origin : @config.Origin,
  machine_files~ : ArrayView[String] = [],
) -> KeyPlace {
  if origin.location is Some(file) &&
    origin.kind is File(_) &&
    machine_files.contains(file) {
    return if origin.kind is File(System) { SystemFile } else { UserFile }
  }
  match origin.kind {
    File(System) => SystemFile
    File(Global) => UserFile
    File(Workspace | Member | Legacy | EnvironmentFile | ProfileFile(_)) =>
      ProjectFile
    File(LocalOverride | UserOverride) => LocalOverrideFile
    File(Explicit) | Defaults | InMemory | Environment | Overrides => OtherPlace
  }
}

///|
/// True for the two places that only the owner of the machine writes.
pub fn KeyPlace::is_of_machine(self : KeyPlace) -> Bool {
  self is (SystemFile | UserFile)
}

///|
/// If the command trusts the declaration of an extension without the permit of the machine.
#derive(Eq, Debug)
pub(all) enum DeclarationTrust {
  /// Only the system file and the user file set keys of the declaration.
  Trusted
  /// A file of a project, or a place that the command does not know, set one or more keys.
  OfProject
}

///|
/// The trust of a declaration from the place of each key of its table. The configuration
/// keeps the last place that set a key, and no place of the machine comes after a file of a
/// project, so a key that a file of a project sets has the place of that file. A declaration
/// without a place is not trusted.
pub fn declaration_trust(places : ArrayView[KeyPlace]) -> DeclarationTrust {
  if !places.is_empty() && places.iter().all(place => place.is_of_machine()) {
    Trusted
  } else {
    OfProject
  }
}

///|
/// A declared extension with what the command needs to find its file and to trust it.
pub struct DeclaredExtension {
  declaration : @packs.ExtensionDeclaration
  trust : DeclarationTrust
  /// The configuration file that set the key `file`. A relative `file` starts from the folder
  /// from which a rule pack of that configuration file starts.
  file_origin : String?
  /// For a declaration of a project, a file of the project that set one of its keys. The file
  /// of the extension stays inside the project of this file.
  project_origin : String?
}

///|
/// The system file and the user file that a search of the machine loaded. `own` is the
/// configuration without the files of a project.
pub fn machine_files(own : @config.Config) -> Array[String] {
  let files = []
  for report in own.reports() {
    if report.kind is File(System | Global) &&
      report.status is Loaded &&
      report.path is Some(path) {
      files.push(path)
    }
  }
  files
}

///|
/// Each valid declaration of `settings` with its trust. `config` is the merged configuration
/// that gave the settings, and `machine_files` has the files that only the owner of the
/// machine writes.
pub fn declared_extensions(
  config : @config.Config,
  settings : KbSettings,
  machine_files~ : ArrayView[String],
) -> ReadOnlyArray[DeclaredExtension] {
  let provenance = config.provenance()
  ReadOnlyArray::from_iter(
    settings.extensions
    .iter()
    .map(declaration => {
      let table = ["kb", "extensions", "\{declaration.name}"]
      let places = []
      let mut file_origin : String? = None
      let mut project_origin : String? = None
      for entry in provenance {
        let (path, origins) = entry
        let names = path.names()
        guard names.length() >= table.length() &&
          names[:table.length()].iter().zip(table.iter()).all(p => p.0 == p.1) else {
          continue
        }
        for origin in origins {
          let place = KeyPlace::of_origin(origin, machine_files~)
          places.push(place)
          if !place.is_of_machine() &&
            project_origin is None &&
            origin.location is Some(file) {
            project_origin = Some(file)
          }
        }
        if names.length() == table.length() + 1 &&
          names[table.length()] == "file" &&
          origins.last() is Some(last) {
          file_origin = last.location
        }
      }
      {
        declaration,
        trust: declaration_trust(places),
        file_origin,
        project_origin,
      }
    }),
  )
}

///|
/// Each valid declaration of `settings` with its trust, for the merged configuration that
/// gave the settings.
pub fn AppConfig::declared_extensions(
  self : AppConfig,
  config : @config.Config,
  settings : KbSettings,
) -> ReadOnlyArray[DeclaredExtension] {
  declared_extensions(
    config,
    settings,
    machine_files=machine_files(self.config),
  )
}

///|
/// The `kb` settings of the merged configuration `config`, with the place of the key
/// `structure` of each declaration from the files of the machine of this value.
pub fn AppConfig::kb_settings(
  self : AppConfig,
  config : @config.Config,
) -> (KbSettings, Array[SettingProblem]) {
  kb_settings_of_config(config, machine_files=machine_files(self.config))
}

///|
pub extend ExtensionSettings with Eq::{not_equal, equal}

///|
pub extend ExtensionSettings with @debug.Debug::{to_repr}

///|
pub extend KeyPlace with Eq::{not_equal, equal}

///|
pub extend KeyPlace with @debug.Debug::{to_repr}

///|
pub extend DeclarationTrust with Eq::{not_equal, equal}

///|
pub extend DeclarationTrust with @debug.Debug::{to_repr}
