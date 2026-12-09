///|
/// A section with settings of the app. Only the system file, the user file and the variables
/// can set it. A file of a project cannot, because a repository of another person can have
/// one, and the command downloads and installs a program with these settings.
#derive(Eq, Debug)
pub(all) enum AppSection {
  DownloadSection
  DesktopSection
  LoggingSection
  /// The permit for the extensions of a project.
  ExtensionsSection
}

///|
let app_sections : ReadOnlyArray[AppSection] = [
  DownloadSection,
  DesktopSection,
  LoggingSection,
  ExtensionsSection,
]

///|
/// The key of the section.
pub fn AppSection::name(self : AppSection) -> String {
  match self {
    DownloadSection => "download"
    DesktopSection => "desktop"
    LoggingSection => "logging"
    ExtensionsSection => "extensions"
  }
}

///|
fn AppSection::keys(self : AppSection) -> ReadOnlyArray[String] {
  match self {
    DownloadSection => ["proxy", "no_proxy", "proxy_login", "ca_file"]
    DesktopSection => ["source", "version"]
    LoggingSection => ["level"]
    ExtensionsSection => ["project"]
  }
}

///|
/// The section of a key path, such as `download` for `download.proxy`.
pub fn AppSection::of_key(key : String) -> AppSection? {
  app_sections
  .iter()
  .find_first(section => {
    key == section.name() || key.has_prefix("\{section.name()}.")
  })
}

///|
/// The name of the variable that has the login for the proxy. The file has no password.
#derive(Eq, Debug)
struct LoginVariable {
  name : String
}

///|
pub fn LoginVariable::to_string(self : LoginVariable) -> String {
  self.name
}

///|
/// The section `download`: how the command connects to a server.
#derive(Eq, Debug)
pub(all) struct DownloadSettings {
  proxy : @desktop.ProxyChoice
  /// The hosts without the proxy. Without this setting, the variable `NO_PROXY` gives them.
  no_proxy : ReadOnlyArray[@desktop.HostRule]?
  proxy_login : LoginVariable?
  /// A file with the PEM certificates that the command trusts.
  ca_file : @core.FolderPath?
}

///|
/// The section `desktop`: where the app comes from.
#derive(Eq, Debug)
pub(all) struct DesktopSettings {
  /// A mirror of the releases. Without it, the app comes from GitHub.
  source : @desktop.SourceAddress?
  /// The version that the command uses as the newest release.
  version : @contracts.Version?
}

///|
fn log_level(text : String) -> @logging.Level? {
  match text {
    "trace" => Some(Trace)
    "debug" => Some(Debug)
    "information" => Some(Information)
    "warning" => Some(Warning)
    "error" => Some(Error)
    "critical" => Some(Critical)
    _ => None
  }
}

///|
/// The section `logging`.
#derive(Eq, Debug)
pub(all) struct LoggingSettings {
  /// The lowest level in the log file.
  level : @logging.Level
}

///|
/// A section after the check of its rules.
#derive(Eq, Debug)
pub(all) struct Checked[T] {
  /// The settings, or each known key with a wrong value.
  settings : Result[T, ReadOnlyArray[SettingProblem]]
  /// What the command ignores: a key that it does not know, and a setting of a project.
  warnings : ReadOnlyArray[SettingProblem]
}

///|
/// Raised when a variable of the shell gives no proxy. It does not have a login.
#derive(Eq, Debug)
pub(all) suberror ProxyRulesError {
  /// The variable of `download.proxy_login` is not set, or it is empty.
  LoginNotSet(LoginVariable)
  /// The variable of `download.proxy_login` has no user name with a password.
  WrongLogin(LoginVariable)
  WrongProxy(@desktop.ProxyVariableError)
}

///|
/// The problem, as text for people.
pub fn ProxyRulesError::message(self : ProxyRulesError) -> String {
  match self {
    LoginNotSet(variable) =>
      "The setting `download.proxy_login` needs the environment variable \{variable.name}, which is not set."
    WrongLogin(variable) =>
      "The environment variable \{variable.name} of `download.proxy_login` must have a user name and a password with ':' between them."
    WrongProxy(error) => error.message()
  }
}

///|
/// The rules for the proxy of each host, from the settings and the variables of the shell.
pub fn DownloadSettings::proxy_rules(
  self : DownloadSettings,
  place : SearchPlace,
) -> @desktop.ProxyRules raise ProxyRulesError {
  let login = match self.proxy_login {
    None => None
    Some(variable) => {
      guard place.variable(variable.name) is Some(text) && !text.is_empty() else {
        raise LoginNotSet(variable)
      }
      Some(@desktop.ProxyLogin::parse(text)) catch {
        InvalidProxyLogin => raise WrongLogin(variable)
      }
    }
  }
  let direct = self.no_proxy.map(rules => rules[:])
  @desktop.ProxyRules(self.proxy, place.env_vars, login?, direct?) catch {
    error => raise WrongProxy(error)
  }
}

///|
/// The configuration with the settings of the app.
struct AppConfig {
  place : SearchPlace
  config : @config.Config
  /// The settings of the app in a file of a project.
  ignored : ReadOnlyArray[SettingProblem]
}

///|
/// Reads the files of the machine and of the user. It also reads the files of the project, for
/// the warnings only.
pub async fn AppConfig::load(
  files : &ConfigFiles,
  place : SearchPlace,
) -> AppConfig raise @config.ConfigError {
  let config = load_config(files, place.own_files())
  // The command does not use these files, so a wrong one is not its problem.
  let project = Some(load_config(files, place.project_files())) catch {
    _ => None
  }
  let ignored = match project {
    Some(project) => ignored_settings(config, project, place)
    None => []
  }
  { place, config, ignored: ReadOnlyArray::from_array(ignored), }
}

///|
fn ignored_settings(
  own : @config.Config,
  project : @config.Config,
  place : SearchPlace,
) -> Array[SettingProblem] {
  let mut loaded_user : String? = None
  let mut fallback_user : String? = None
  let own_paths = []
  for report in own.reports() {
    if report.path is Some(path) {
      own_paths.push(path)
    }
    if report.kind is File(Global) {
      match (report.status, report.path) {
        (Loaded, Some(path)) => loaded_user = Some(path)
        _ =>
          if report.candidates.get(0) is Some(candidate) {
            fallback_user = Some(candidate)
          }
      }
    }
  }
  let advice = match loaded_user {
    Some(file) => " Put it into \{place.shown(file)}."
    None =>
      match fallback_user {
        Some(file) => " Put it into \{place.shown(file)}."
        None => ""
      }
  }
  let ignored = []
  for entry in project.provenance() {
    let (path, origins) = entry
    let key = path.to_string()
    // The search upward also finds the file of the user in the home folder.
    guard AppSection::of_key(key) is Some(_) &&
      origins.last() is Some({ location: Some(file), .. }) &&
      !own_paths.contains(file) else {
      continue
    }
    ignored.push(SettingProblem::{
      key,
      origin: Some(file),
      message: "`\{key}` has no effect in a file of a project.\{advice}",
    })
  }
  ignored
}

///|
/// A wrong value, with the sentence about its rule.
priv suberror BrokenRule {
  BrokenRule(String)
}

///|
/// The values of a section, and the problems in them.
priv struct Section {
  name : AppSection
  config : AppConfig
  values : Map[String, Raw]
  warnings : Array[SettingProblem]
  errors : Array[SettingProblem]
}

///|
fn AppConfig::section(self : AppConfig, name : AppSection) -> Section {
  let section = Section::{
    name,
    config: self,
    values: Map([]),
    warnings: self.ignored
    .iter()
    .filter(problem => AppSection::of_key(problem.key) == Some(name))
    .collect(),
    errors: [],
  }
  match section_json(self.config, name.name()).map(Raw::of_json) {
    None | Some(Other) => ()
    Some(Map(entries)) =>
      for entry in entries {
        let (key, value) = entry
        if name.keys().contains(key) {
          section.values[key] = value
        } else {
          let key = "\{name.name()}.\{key}"
          section.warnings.push({
            key,
            origin: origin_of(self.config, key),
            message: "`\{key}` is not a setting.",
          })
        }
      }
    Some(_) =>
      section.errors.push({
        key: name.name(),
        origin: origin_of(self.config, name.name()),
        message: "`\{name.name()}` must have keys with values.",
      })
  }
  section
}

///|
/// The value of a key. `None` when the key is not there or its value is wrong.
fn[T] Section::get(
  self : Section,
  key : String,
  parse : (Raw) -> T raise BrokenRule,
) -> T? {
  match self.values.get(key) {
    None | Some(Other) => None
    Some(raw) =>
      Some(parse(raw)) catch {
        BrokenRule(rule) => {
          let key = "\{self.name.name()}.\{key}"
          self.errors.push({
            key,
            origin: origin_of(self.config.config, key),
            message: "`\{key}` has a wrong value. \{rule}",
          })
          None
        }
      }
  }
}

///|
fn[T] Section::checked(self : Section, settings : T) -> Checked[T] {
  {
    settings: if self.errors.is_empty() {
      Ok(settings)
    } else {
      Err(ReadOnlyArray::from_array(self.errors))
    },
    warnings: ReadOnlyArray::from_array(self.warnings),
  }
}

///|
fn Raw::text(self : Raw, rule : String) -> String raise BrokenRule {
  match self {
    Text(text) => text
    _ => raise BrokenRule(rule)
  }
}

///|
/// The section `download`.
pub fn AppConfig::download(self : AppConfig) -> Checked[DownloadSettings] {
  let section = self.section(DownloadSection)
  let proxy = section.get("proxy", raw => {
    let text = raw.text("It must be the address of a proxy, or 'none'.")
    @desktop.ProxyChoice::parse(text) catch {
      LoginInAddress as error =>
        raise BrokenRule(
          "\{error.message()} Put them into a variable, and give its name in `download.proxy_login`.",
        )
      error => raise BrokenRule(error.message())
    }
  })
  let no_proxy = section.get("no_proxy", host_rules)
  let proxy_login = section.get("proxy_login", raw => {
    match raw {
      Map([("env", Text(name))]) if !name.is_empty() && !name.contains("=") =>
        LoginVariable::{ name, }
      // The value can be a password, so the message does not have it.
      _ =>
        raise BrokenRule(
          "It must name an environment variable, such as { env: MY_PROXY_LOGIN }.",
        )
    }
  })
  let ca_file = section.get("ca_file", raw => {
    let rule = "It must be the absolute path of a file with PEM certificates."
    @core.FolderPath(raw.text(rule), self.place.path_platform()) catch {
      BrokenRule(rule) => raise BrokenRule(rule)
      _ => raise BrokenRule(rule)
    }
  })
  section.checked(DownloadSettings::{
    proxy: proxy.unwrap_or(FromVariables),
    no_proxy,
    proxy_login,
    ca_file,
  })
}

///|
/// A list of host names. A variable can have a text with commas, as `NO_PROXY`.
fn host_rules(raw : Raw) -> ReadOnlyArray[@desktop.HostRule] raise BrokenRule {
  let rule = "It must be a list of host names."
  let names = match raw {
    Text(text) =>
      text
      .split(",")
      .map(name => name.trim().to_owned())
      .filter(name => !name.is_empty())
      .collect()
    List(items) => {
      let names = []
      for item in items {
        names.push(item.text(rule))
      }
      names
    }
    _ => raise BrokenRule(rule)
  }
  let rules = []
  for name in names {
    rules.push(
      @desktop.HostRule::parse(name) catch {
        InvalidHostName(name) =>
          raise BrokenRule("'\{name}' is not a host name, such as example.com.")
      },
    )
  }
  ReadOnlyArray::from_array(rules)
}

///|
/// The section `desktop`.
pub fn AppConfig::desktop(self : AppConfig) -> Checked[DesktopSettings] {
  let section = self.section(DesktopSection)
  let source = section.get("source", raw => {
    let text = raw.text("It must be the address of a mirror.")
    @desktop.SourceAddress::parse(text) catch {
      error => raise BrokenRule(error.message())
    }
  })
  let version = section.get("version", raw => {
    let rule = "It must be a version, such as 0.6.0."
    let text = raw.text(rule)
    @contracts.Version::Version(text) catch {
      _ => raise BrokenRule("'\{text}' is not a version, such as 0.6.0.")
    }
  })
  section.checked(DesktopSettings::{ source, version, })
}

///|
/// The section `logging`.
pub fn AppConfig::logging(self : AppConfig) -> Checked[LoggingSettings] {
  let section = self.section(LoggingSection)
  let level = section.get("level", raw => {
    let rule = "It must be trace, debug, information, warning, error or critical."
    guard log_level(raw.text(rule)) is Some(level) else {
      raise BrokenRule(rule)
    }
    level
  })
  section.checked(LoggingSettings::{ level: level.unwrap_or(Information), })
}

///|
/// The settings of the app that the command uses, with the file or the variable of each one.
/// It has no wrong value, because such a value can have a password.
pub fn AppConfig::settings(
  self : AppConfig,
) -> ReadOnlyArray[(String, Json, String)] {
  let wrong = self.problems().0.iter().map(problem => problem.key).collect()
  if self.permit_is_wrong() {
    wrong.push(permit_key)
  }
  ReadOnlyArray::from_iter(
    shown_settings(self.config)
    .iter()
    .filter(setting => {
      let key = setting.0
      AppSection::of_key(key) is Some(section) &&
      section
      .keys()
      .iter()
      .any(name => {
        let known = "\{section.name()}.\{name}"
        (key == known || key.has_prefix("\{known}.")) && !wrong.contains(known)
      })
    }),
  )
}

///|
/// The wrong values of all sections, and then the warnings.
pub fn AppConfig::problems(
  self : AppConfig,
) -> (ReadOnlyArray[SettingProblem], ReadOnlyArray[SettingProblem]) {
  let errors = []
  let warnings = []
  fn add(
    result : Result[Unit, ReadOnlyArray[SettingProblem]],
    ignored : ReadOnlyArray[SettingProblem],
  ) {
    if result is Err(problems) {
      errors.append(problems.iter().collect())
    }
    warnings.append(ignored.iter().collect())
  }
  let download = self.download()
  add(download.settings.map(_ => ()), download.warnings)
  let desktop = self.desktop()
  add(desktop.settings.map(_ => ()), desktop.warnings)
  let logging = self.logging()
  add(logging.settings.map(_ => ()), logging.warnings)
  let extensions = self.extensions()
  add(extensions.settings.map(_ => ()), extensions.warnings)
  (ReadOnlyArray::from_array(errors), ReadOnlyArray::from_array(warnings))
}

///|
/// Formats a setting problem with its file or variable, as text for people.
pub fn SearchPlace::format_problem(
  self : SearchPlace,
  problem : SettingProblem,
) -> String {
  match problem.origin {
    Some(origin) => "\{problem.message} (\{self.shown(origin)})"
    None => problem.message
  }
}

///|
pub extend AppSection with Eq::{not_equal, equal}

///|
pub extend AppSection with @debug.Debug::{to_repr}

///|
pub extend LoginVariable with Eq::{not_equal, equal}

///|
pub extend LoginVariable with @debug.Debug::{to_repr}

///|
pub extend ProxyRulesError with Eq::{not_equal, equal}

///|
pub extend ProxyRulesError with @debug.Debug::{to_repr}

///|
pub extend DownloadSettings with Eq::{not_equal, equal}

///|
pub extend DownloadSettings with @debug.Debug::{to_repr}

///|
pub extend DesktopSettings with Eq::{not_equal, equal}

///|
pub extend DesktopSettings with @debug.Debug::{to_repr}

///|
pub extend LoggingSettings with Eq::{not_equal, equal}

///|
pub extend LoggingSettings with @debug.Debug::{to_repr}

///|
pub extend Checked with Eq::{not_equal, equal}

///|
pub extend Checked with @debug.Debug::{to_repr}
