///|
/// The base for relative links and relative path-valued fields.
#derive(Eq, Debug)
pub(all) enum LinkBase {
  /// The directory of the file that holds the link (OKF v0.3, section 6.2).
  FileDirectory
  /// The bundle root, as many OKF bundles write paths in practice.
  BundleRoot
}

///|
/// Which `log.md` files a bundle loads.
#derive(Eq, Debug)
pub(all) enum NestedLogs {
  /// A `log.md` at any depth (OKF v0.3, section 3.1).
  AllLevels
  /// Only the bundle-root `log.md`. Nested ones are reported as ignored.
  RootOnly
}

///|
/// The options for each known difference between the OKF specification and
/// existing tools. `Options::default()` follows OKF v0.3; `Options::v02()`
/// selects OKF v0.2 behavior.
#derive(Eq, Debug)
pub(all) struct Options {
  /// The base for relative links.
  link_base : LinkBase
  /// The status of a concept without `status`. OKF says `stable`.
  status_default : Status?
  /// Which `log.md` files load.
  nested_logs : NestedLogs
  /// Accept `YYYY-MM-DD` dates as the start of that day in UTC (true in v0.3).
  date_only_instants : Bool
  /// Exclude files and directories whose names start with `.` (true in v0.3).
  ignore_dotfiles : Bool
  /// Read the v0.1 forms `timestamp` (as `generated.at`) and a `# Citations`
  /// section (as sources).
  v01_fields : Bool
  /// Count links from `index.md` files as backlinks for orphan detection.
  index_links_count : Bool
}

///|
/// The OKF v0.3 behavior.
pub fn Options::default() -> Options {
  {
    link_base: FileDirectory,
    status_default: Some(Stable),
    nested_logs: AllLevels,
    date_only_instants: true,
    ignore_dotfiles: true,
    v01_fields: false,
    index_links_count: false,
  }
}

///|
/// The OKF v0.2 behavior.
pub fn Options::v02() -> Options {
  {
    link_base: FileDirectory,
    status_default: Some(Stable),
    nested_logs: AllLevels,
    date_only_instants: false,
    ignore_dotfiles: false,
    v01_fields: false,
    index_links_count: false,
  }
}

///|
/// A copy with the given options changed.
pub fn Options::update(
  self : Options,
  link_base? : LinkBase,
  status_default? : Status?,
  nested_logs? : NestedLogs,
  date_only_instants? : Bool,
  ignore_dotfiles? : Bool,
  v01_fields? : Bool,
  index_links_count? : Bool,
) -> Options {
  {
    link_base: link_base.unwrap_or(self.link_base),
    status_default: match status_default {
      Some(value) => value
      None => self.status_default
    },
    nested_logs: nested_logs.unwrap_or(self.nested_logs),
    date_only_instants: date_only_instants.unwrap_or(self.date_only_instants),
    ignore_dotfiles: ignore_dotfiles.unwrap_or(self.ignore_dotfiles),
    v01_fields: v01_fields.unwrap_or(self.v01_fields),
    index_links_count: index_links_count.unwrap_or(self.index_links_count),
  }
}

///|
pub extend LinkBase with Eq::{not_equal, equal}

///|
pub extend LinkBase with @debug.Debug::{to_repr}

///|
pub extend NestedLogs with Eq::{not_equal, equal}

///|
pub extend NestedLogs with @debug.Debug::{to_repr}

///|
pub extend Options with Eq::{not_equal, equal}

///|
pub extend Options with @debug.Debug::{to_repr}
