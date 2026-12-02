///|
/// The semantic version of one record type, such as `0.1.0`. It is independent
/// of the version of the command.
#derive(Eq, Compare, Debug)
struct RecordVersion {
  value : @contracts.Version
}

///|
/// Parses `MAJOR.MINOR.PATCH`, with the rules of `@contracts.Version`.
pub fn RecordVersion::RecordVersion(
  text : String,
) -> RecordVersion raise @contracts.VersionError {
  { value: @contracts.Version::Version(text), }
}

///|
/// The first version of every record type.
pub fn RecordVersion::initial() -> RecordVersion {
  { value: @contracts.Version::Version("0.1.0") catch { _ => panic() }, }
}

///|
pub fn RecordVersion::to_string(self : RecordVersion) -> String {
  self.value.to_string()
}

///|
pub impl Show for RecordVersion with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// Whether a reader can read a record version.
#derive(Eq, Debug)
pub(all) enum Compatibility {
  /// The reader reads the record and ignores the fields it does not know.
  Compatible
  /// The record has changes that the reader does not know.
  Incompatible
}

///|
/// The part of a version that a breaking change raises: the major part, and
/// while the major part is 0, the major and the minor part.
fn RecordVersion::line(self : RecordVersion) -> (Int32, Int32) {
  if self.value.major() == 0 {
    (0, self.value.minor())
  } else {
    (self.value.major(), 0)
  }
}

///|
/// Whether a reader that supports `self` can read a record of version `read`.
/// The two versions must be on the same compatibility line: the same major
/// part and, before `1.0.0`, the same minor part.
pub fn RecordVersion::reads(
  self : RecordVersion,
  read : RecordVersion,
) -> Compatibility {
  if self.line() == read.line() {
    Compatible
  } else {
    Incompatible
  }
}

///|
/// The name of the compatibility line, such as `0.1` or `1`. Schemas use it.
pub fn RecordVersion::line_name(self : RecordVersion) -> String {
  match self.line() {
    (0, minor) => "0.\{minor}"
    (major, _) => "\{major}"
  }
}

///|
pub extend RecordVersion with Eq::{not_equal, equal}

///|
pub extend RecordVersion with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RecordVersion with @debug.Debug::{to_repr}

///|
pub extend RecordVersion with Show::{output}

///|
pub extend Compatibility with Eq::{not_equal, equal}

///|
pub extend Compatibility with @debug.Debug::{to_repr}
