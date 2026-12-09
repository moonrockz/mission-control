// The declarations of the extensions: the tables `kb.extensions.<name>` of the
// configuration (CFG-1 of the change `add-extension-host`). Only the
// configuration declares an extension. A bundle cannot.

///|
/// Raised when the file of a declaration is an empty text.
#derive(Eq, Debug)
pub(all) suberror ExtensionFileError {
  EmptyExtensionFile
}

///|
/// The path of the module of an extension, from a configuration file. It is
/// not empty, and it has `/` as its separator on each system: a file that
/// writes `ext\a.wasm` names the same module in each program and on each
/// system. The program that reads the file resolves the path.
#derive(Eq, Debug)
pub struct ExtensionFile {
  priv text : String
}

///|
pub fn ExtensionFile::ExtensionFile(
  text : String,
) -> ExtensionFile raise ExtensionFileError {
  guard !text.is_empty() else { raise EmptyExtensionFile }
  { text: text.replace_all(old="\\", new="/"), }
}

///|
/// The path with `/` as its separator.
pub fn ExtensionFile::as_str(self : ExtensionFile) -> String {
  self.text
}

///|
/// True when the path is absolute on one of the systems: it starts at a root,
/// or it has a drive of Windows, as in `C:/ext/a.wasm` and in `C:a.wasm`. A
/// declaration of a project has no such path, whatever the system of the run
/// is.
pub fn ExtensionFile::is_absolute(self : ExtensionFile) -> Bool {
  guard !self.text.has_prefix("/") else { return true }
  guard self.text.length() >= 2 && self.text.code_unit_at(1) == 58 else {
    return false
  }
  let drive = self.text.code_unit_at(0)
  (drive >= 65 && drive <= 90) || (drive >= 97 && drive <= 122)
}

///|
pub impl Show for ExtensionFile with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The declaration of one extension. A declaration with a wrong key or a wrong
/// value is no declaration: half of a declaration must not load with the
/// defaults.
#derive(Eq, Debug)
pub struct ExtensionDeclaration {
  name : @extension.ExtensionName
  file : ExtensionFile
  /// The digest that the module must have, when the declaration pins it.
  digest : @extension.Sha256Digest?
  limits : @extension.HostLimits
}

///|
pub fn ExtensionDeclaration::ExtensionDeclaration(
  name : @extension.ExtensionName,
  file : ExtensionFile,
  digest? : @extension.Sha256Digest,
  limits~ : @extension.HostLimits = @extension.HostLimits::default(),
) -> ExtensionDeclaration {
  { name, file, digest, limits, }
}

///|
/// The keys of a declaration, in the order of the specification.
let extension_keys : ReadOnlyArray[String] = [
  "file", "sha256", "memory_mib", "instructions", "deadline_ms", "total_ms",
]

///|
/// The setting key of one key of a declaration, such as
/// `kb.extensions.team-notes.file`.
pub fn extension_setting_key(
  name : @extension.ExtensionName,
  key : String,
) -> String {
  "kb.extensions.\{name}.\{key}"
}

///|
/// The setting keys that a declaration can have.
pub fn extension_setting_keys(
  name : @extension.ExtensionName,
) -> ReadOnlyArray[String] {
  ReadOnlyArray::from_iter(
    extension_keys.iter().map(key => extension_setting_key(name, key)),
  )
}

///|
/// The whole number of a setting. A configuration file can write it as a
/// number or as a text of digits.
fn whole_number(value : RawSetting) -> Int64? {
  match value {
    Num(d) => {
      guard d == d.floor() && d.abs() < 9007199254740992.0 else { return None }
      Some(d.to_int64())
    }
    Text(text) => {
      guard !text.is_empty() && text.length() <= 18 else { return None }
      let mut out = 0L
      for unit in text {
        let code = unit.to_int()
        guard code >= 48 && code <= 57 else { return None }
        out = out * 10L + (code - 48).to_int64()
      }
      Some(out)
    }
    _ => None
  }
}

///|
/// A number that fits the 32 bits of a limit. A larger one is out of each range.
fn limit_number(value : Int64) -> Int32 {
  if value > 2147483647L {
    2147483647
  } else if value < -2147483648L {
    -2147483648
  } else {
    value.to_int()
  }
}

///|
fn limit_rule(error : @extension.HostLimitError) -> String {
  let InvalidHostLimit(least~, most~, ..) = error
  "must be a whole number from \{least} to \{most}"
}

///|
/// Decodes one table `kb.extensions.<name>`. Each problem goes to `problem`
/// with the key that has it, and then the table gives no declaration.
fn decode_extension(
  name_text : String,
  value : RawSetting,
  key : String,
  problem : (String, String) -> Unit,
) -> ExtensionDeclaration? {
  let mut valid = true
  let refuse = (at : String, message : String) => {
    problem(at, message)
    valid = false
  }
  let name = Some(@extension.ExtensionName(name_text)) catch {
    _ => {
      refuse(
        key,
        "`\{name_text}` is not an extension name: lower-case letters, digits and single hyphens, with a letter first",
      )
      None
    }
  }
  let entries = match value {
    Map(entries) => entries
    _ => {
      refuse(key, "`\{key}` must be a table with the key `file`")
      []
    }
  }
  let mut file : ExtensionFile? = None
  let mut digest : @extension.Sha256Digest? = None
  let mut memory : @extension.MemoryCeiling? = None
  let mut instructions : @extension.InstructionBudget? = None
  let mut deadline : @extension.CallDeadline? = None
  let mut total : @extension.TotalCallTime? = None
  for entry in entries {
    let (field, raw) = entry
    let at = "\{key}.\{field}"
    match field {
      "file" =>
        match raw {
          Text(text) =>
            file = Some(ExtensionFile(text)) catch {
              EmptyExtensionFile => {
                refuse(at, "`\{at}` must be the path of a file")
                None
              }
            }
          _ => refuse(at, "`\{at}` must be the path of a file")
        }
      "sha256" =>
        match raw {
          Text(text) =>
            digest = Some(@extension.Sha256Digest(text)) catch {
              _ => {
                refuse(
                  at,
                  "`\{at}` must be a SHA-256 digest of 64 lower-case hexadecimal digits",
                )
                None
              }
            }
          _ =>
            refuse(
              at,
              "`\{at}` must be a SHA-256 digest of 64 lower-case hexadecimal digits",
            )
        }
      "memory_mib" | "instructions" | "deadline_ms" | "total_ms" => {
        guard whole_number(raw) is Some(number) else {
          refuse(at, "`\{at}` must be a whole number")
          continue
        }
        try {
          match field {
            "memory_mib" =>
              memory = Some(@extension.MemoryCeiling(limit_number(number)))
            "instructions" =>
              instructions = Some(@extension.InstructionBudget(number))
            "deadline_ms" =>
              deadline = Some(@extension.CallDeadline(limit_number(number)))
            _ => total = Some(@extension.TotalCallTime(limit_number(number)))
          }
        } catch {
          error => refuse(at, "`\{at}` \{limit_rule(error)}")
        }
      }
      _ => refuse(at, "`\{at}` is not a setting")
    }
  }
  if file is None && value is Map(_) && !entries.iter().any(e => e.0 == "file") {
    refuse("\{key}.file", "`\{key}` must have the key `file`")
  }
  guard valid && name is Some(name) && file is Some(file) else { return None }
  Some(
    ExtensionDeclaration(
      name,
      file,
      digest?,
      limits=@extension.HostLimits(memory?, instructions?, deadline?, total?),
    ),
  )
}

///|
/// Decodes the table `kb.extensions`: the valid declarations in the order of
/// their names, and the setting keys that each of them has.
fn decode_extensions(
  value : RawSetting,
  key : String,
  problem : (String, String) -> Unit,
) -> Array[(ExtensionDeclaration, Array[String])] {
  let tables = match value {
    Map(tables) => tables
    Other => []
    _ => {
      problem(key, "`\{key}` must have a table for each extension")
      []
    }
  }
  let out : Array[(ExtensionDeclaration, Array[String])] = []
  for table in tables {
    let (name_text, raw) = table
    let table_key = "\{key}.\{name_text}"
    guard decode_extension(name_text, raw, table_key, problem)
      is Some(declaration) else {
      continue
    }
    let keys = match raw {
      Map(entries) => entries.map(entry => "\{table_key}.\{entry.0}")
      _ => []
    }
    out.push((declaration, keys))
  }
  out.sort_by((a, b) => a.0.name.compare(b.0.name))
  out
}

///|
pub extend ExtensionFileError with Eq::{not_equal, equal}

///|
pub extend ExtensionFileError with @debug.Debug::{to_repr}

///|
pub extend ExtensionFile with Eq::{not_equal, equal}

///|
pub extend ExtensionFile with @debug.Debug::{to_repr}

///|
pub extend ExtensionDeclaration with Eq::{not_equal, equal}

///|
pub extend ExtensionDeclaration with @debug.Debug::{to_repr}
