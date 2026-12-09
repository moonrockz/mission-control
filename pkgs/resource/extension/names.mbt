// The name of an extension and the name of an export. Pure, zero-I/O,
// four-target.

///|
/// The most characters that an extension name can have.
const MAX_EXTENSION_NAME_LENGTH : Int32 = 64

///|
/// The most characters that the function part of an export name can have.
const MAX_EXPORT_FUNCTION_LENGTH : Int32 = 32

///|
fn is_lower_letter(unit : Int32) -> Bool {
  unit >= 'a'.to_int() && unit <= 'z'.to_int()
}

///|
fn is_digit(unit : Int32) -> Bool {
  unit >= '0'.to_int() && unit <= '9'.to_int()
}

///|
/// The rule that an extension name broke.
#derive(Eq, Debug)
pub(all) enum ExtensionNameRule {
  /// The text is empty.
  Empty
  /// The text has more than 64 characters.
  TooLong
  /// A character is not an ASCII lower-case letter, a digit or a hyphen.
  InvalidCharacter
  /// The first character is not a letter.
  FirstNotLetter
  /// The last character is a hyphen.
  LastIsHyphen
  /// Two hyphens are adjacent.
  AdjacentHyphens
}

///|
pub extend ExtensionNameRule with Eq::{equal, not_equal}

///|
pub extend ExtensionNameRule with @debug.Debug::{to_repr}

///|
/// Raised when a text is not an extension name. It names the text and the rule.
#derive(Eq, Debug)
pub(all) suberror ExtensionNameError {
  InvalidExtensionName(input~ : String, rule~ : ExtensionNameRule)
}

///|
pub extend ExtensionNameError with Eq::{equal, not_equal}

///|
pub extend ExtensionNameError with @debug.Debug::{to_repr}

///|
/// The name of an extension, such as `team-notes`.
///
/// It has from 1 to 64 characters. Each character is an ASCII lower-case
/// letter, a digit or a hyphen. The first character is a letter, the last
/// character is not a hyphen, and no two hyphens are adjacent.
///
/// Two names have the order of their characters from the first one, as in a
/// dictionary: `alpha-notes` is before `team-notes`. The order of a `String`
/// in MoonBit puts a shorter text first, so the name has its own order.
#derive(Eq, Hash, Debug)
pub struct ExtensionName {
  priv value : String
}

///|
pub extend ExtensionName with Eq::{equal, not_equal}

///|
pub impl Compare for ExtensionName with fn compare(self, other) {
  let shared = if self.value.length() < other.value.length() {
    self.value.length()
  } else {
    other.value.length()
  }
  for index in 0..<shared {
    let difference = self.value.code_unit_at(index).to_int() -
      other.value.code_unit_at(index).to_int()
    if difference != 0 {
      return difference
    }
  }
  self.value.length() - other.value.length()
}

///|
pub extend ExtensionName with Compare::{compare}

///|
pub extend ExtensionName with Hash::{hash_combine}

///|
pub extend ExtensionName with @debug.Debug::{to_repr}

///|
/// Parses an extension name, or raises an error that names the text and the
/// first rule that it broke.
pub fn ExtensionName::ExtensionName(
  text : String,
) -> ExtensionName raise ExtensionNameError {
  let length = text.length()
  if length == 0 {
    raise InvalidExtensionName(input=text, rule=Empty)
  }
  if length > MAX_EXTENSION_NAME_LENGTH {
    raise InvalidExtensionName(input=text, rule=TooLong)
  }
  let hyphen = '-'.to_int()
  for index in 0..<length {
    let unit = text.code_unit_at(index).to_int()
    let letter = is_lower_letter(unit)
    if !(letter || is_digit(unit) || unit == hyphen) {
      raise InvalidExtensionName(input=text, rule=InvalidCharacter)
    }
    if index == 0 && !letter {
      raise InvalidExtensionName(input=text, rule=FirstNotLetter)
    }
    if unit == hyphen {
      if index + 1 == length {
        raise InvalidExtensionName(input=text, rule=LastIsHyphen)
      }
      if text.code_unit_at(index + 1).to_int() == hyphen {
        raise InvalidExtensionName(input=text, rule=AdjacentHyphens)
      }
    }
  }
  { value: text, }
}

///|
/// The text of the name.
pub fn ExtensionName::as_str(self : ExtensionName) -> String {
  self.value
}

///|
pub impl Show for ExtensionName with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The rule that the parts of an export name broke.
#derive(Eq, Debug)
pub(all) enum ExportNameRule {
  /// The function name is empty.
  EmptyFunction
  /// The function name has more than 32 characters.
  FunctionTooLong
  /// A character of the function name is not an ASCII lower-case letter, a
  /// digit or an underscore.
  InvalidCharacter
  /// The first character of the function name is not a letter.
  FirstNotLetter
  /// The contract version is less than 1.
  VersionBelowOne
}

///|
pub extend ExportNameRule with Eq::{equal, not_equal}

///|
pub extend ExportNameRule with @debug.Debug::{to_repr}

///|
/// Raised when a function name and a contract version do not make an export
/// name. It names the two inputs and the rule.
#derive(Eq, Debug)
pub(all) suberror ExportNameError {
  InvalidExportName(
    function~ : String,
    version~ : Int32,
    rule~ : ExportNameRule,
  )
}

///|
pub extend ExportNameError with Eq::{equal, not_equal}

///|
pub extend ExportNameError with @debug.Debug::{to_repr}

///|
/// The name of an export of an extension, such as `outline_v1`.
///
/// It is the name of a function of the contract, the text `_v`, and the number
/// of the contract version. A later contract version has a different export
/// name, so an extension can have the exports of two versions.
#derive(Eq, Compare, Hash, Debug)
pub struct ExportName {
  priv value : String
}

///|
pub extend ExportName with Eq::{equal, not_equal}

///|
pub extend ExportName with Compare::{compare}

///|
pub extend ExportName with Hash::{hash_combine}

///|
pub extend ExportName with @debug.Debug::{to_repr}

///|
/// Makes the export name of the function `function` in the contract version
/// `version`.
///
/// The function name has from 1 to 32 characters. Each character is an ASCII
/// lower-case letter, a digit or an underscore, and the first character is a
/// letter. The version is 1 or more.
pub fn ExportName::ExportName(
  function~ : String,
  version~ : Int32,
) -> ExportName raise ExportNameError {
  let length = function.length()
  if length == 0 {
    raise InvalidExportName(function~, version~, rule=EmptyFunction)
  }
  if length > MAX_EXPORT_FUNCTION_LENGTH {
    raise InvalidExportName(function~, version~, rule=FunctionTooLong)
  }
  for index in 0..<length {
    let unit = function.code_unit_at(index).to_int()
    let letter = is_lower_letter(unit)
    if !(letter || is_digit(unit) || unit == '_'.to_int()) {
      raise InvalidExportName(function~, version~, rule=InvalidCharacter)
    }
    if index == 0 && !letter {
      raise InvalidExportName(function~, version~, rule=FirstNotLetter)
    }
  }
  if version < 1 {
    raise InvalidExportName(function~, version~, rule=VersionBelowOne)
  }
  { value: "\{function}_v\{version}", }
}

///|
/// The export that gives the outline of a resource in this contract version:
/// `outline_v1`.
pub fn ExportName::outline() -> ExportName {
  { value: "outline_v1", }
}

///|
/// The text of the name.
pub fn ExportName::as_str(self : ExportName) -> String {
  self.value
}

///|
pub impl Show for ExportName with fn output(self, logger) {
  logger.write_string(self.value)
}
