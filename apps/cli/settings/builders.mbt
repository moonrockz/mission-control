///|
/// What each search for configuration files needs. The working directory is a folder of the
/// platform.
#derive(Debug)
struct SearchPlace {
  /// Without it, the search finds no files of a project.
  working_dir : @core.FolderPath?
  env_vars : Map[String, String]
  platform : @config.Platform?
}

///|
/// A place without a working directory. Without a platform, the paths have the rules of
/// Linux.
pub fn SearchPlace::SearchPlace(
  env_vars~ : Map[String, String],
  platform~ : @config.Platform?,
) -> SearchPlace {
  { working_dir: None, env_vars: env_vars.copy(), platform, }
}

///|
/// The same place with this working directory, which is an absolute path of the platform.
pub fn SearchPlace::in_folder(
  self : SearchPlace,
  working_dir : String,
) -> SearchPlace raise @core.FolderPathError {
  let folder = @core.FolderPath(working_dir, self.path_platform())
  { ..self, working_dir: Some(folder), }
}

///|
/// The name of the application in the names of the files.
let app_name : String = "mission-control"

///|
/// Format precedence at each location: YAML (`.yaml`, `.yml`) first, then TOML (`.toml`)
/// so TOML overrides YAML at the same directory without cross-format ambiguity.
let config_format_layers : @conventions.FormatLayers = try {
  let yaml = @conventions.Extension::parse("yaml")
  let yml = @conventions.Extension::parse("yml")
  let toml = @conventions.Extension::parse("toml")
  @conventions.FormatLayers::new([
    @conventions.FormatGroup::new([yaml, yml]),
    @conventions.FormatGroup::new([toml]),
  ])
} catch {
  _ => abort("invalid built-in config format layers")
}

///|
fn SearchPlace::builder(
  self : SearchPlace,
  conventions : @conventions.Conventions,
) -> @config.ConfigBuilder {
  // The names of variables have no case on Windows, and the search looks for upper case.
  let env_vars = if self.platform is Some(Windows) {
    Map::from_iter(
      self.env_vars.iter().map(entry => (entry.0.to_upper(), entry.1)),
    )
  } else {
    self.env_vars
  }
  let builder = @config.builder()
    |> @config.secret_syntax(@config.SecretSyntax::none())
    |> @config.format(@config_toml.format())
    |> @config.format(@config_yaml.format())
    |> @config.env_vars(env_vars)
    |> @conventions.add(
      conventions |> @conventions.format_layers(config_format_layers),
    )
  let builder = match self.working_dir {
    Some(folder) => builder |> @config.working_dir(folder.to_string())
    None => builder
  }
  match self.platform {
    Some(platform) => builder |> @config.platform(platform)
    None => builder
  }
}

///|
/// The table of the extension declarations. Only a file declares an extension.
let extension_declarations : @config.KeyPath = @config.KeyPath::from_names([
  "kb", "extensions",
]) catch {
  _ => abort("invalid built-in key path")
}

///|
/// The variables that set a key: `MISSION_CONTROL__KB__USE` sets `kb.use`. A variable does not
/// declare an extension: a script that the user did not read can set a variable for a child
/// process, and a declaration names code that the command runs.
fn with_variables(builder : @config.ConfigBuilder) -> @config.ConfigBuilder {
  @config.add(
    builder,
    @config.ConfigSource::env(prefix="MISSION_CONTROL_").exclude(
      [extension_declarations],
      warn=false,
    ),
  )
}

///|
/// The configuration of `mission-control`: the standard system, user and project files for the
/// application name, TOML and YAML with TOML overriding YAML, and the environment variables
/// that start with `MISSION_CONTROL__`.
pub fn SearchPlace::all_files(self : SearchPlace) -> @config.ConfigBuilder {
  // Sources go in priority order: the files, then the environment.
  self.builder(@conventions.app_dirs(app_name)) |> with_variables
}

///|
/// The configuration without the files of a project. A repository of another person can have
/// such a file.
pub fn SearchPlace::own_files(self : SearchPlace) -> @config.ConfigBuilder {
  self.builder(
    @conventions.base(app_name)
    |> @conventions.system_dir
    |> @conventions.user_config_dir
    |> @conventions.app_home,
  )
  |> with_variables
}

///|
/// Only the files of a project.
pub fn SearchPlace::project_files(self : SearchPlace) -> @config.ConfigBuilder {
  self.builder(
    @conventions.app_dirs(app_name)
    |> @conventions.without(SystemDir)
    |> @conventions.without(UserConfigDir)
    |> @conventions.without(AppHome),
  )
}

///|
/// The path of a file, or the name of a variable, as the platform writes it.
pub fn SearchPlace::shown(self : SearchPlace, location : String) -> String {
  guard self.platform is Some(Windows) && location.contains("/") else {
    return location
  }
  @config.FileTreePath::parse(location).to_native(Windows) catch {
    _ => location
  }
}

///|
/// The value of a variable. The names have no case on Windows.
fn SearchPlace::variable(self : SearchPlace, name : String) -> String? {
  match self.env_vars.get(name) {
    Some(value) => Some(value)
    None if self.platform is Some(Windows) => {
      let name = name.to_upper()
      for key, value in self.env_vars {
        if key.to_upper() == name {
          return Some(value)
        }
      }
      None
    }
    None => None
  }
}

///|
/// The rules for the paths in a setting.
fn SearchPlace::path_platform(self : SearchPlace) -> @core.Platform {
  match self.platform {
    Some(Windows) => Windows
    Some(MacOs) => MacOs
    Some(Linux) | None => Linux
  }
}

///|
pub extend SearchPlace with @debug.Debug::{to_repr}
