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
///
/// The structure declaration has the name of the declaration. The reader of
/// the settings is the one place that makes both, and it gives them one name.
#derive(Eq, Debug)
pub struct ExtensionDeclaration {
  name : @extension.ExtensionName
  file : ExtensionFile
  /// The digest that the module must have, when the declaration pins it.
  digest : @extension.Sha256Digest?
  limits : @extension.HostLimits
  /// The structure declaration, when a project file makes the extension the
  /// structure provider of a media type.
  structure : @extension.StructureDeclaration?
}

///|
pub fn ExtensionDeclaration::ExtensionDeclaration(
  name : @extension.ExtensionName,
  file : ExtensionFile,
  digest? : @extension.Sha256Digest,
  limits~ : @extension.HostLimits = @extension.HostLimits::default(),
  structure? : @extension.StructureDeclaration,
) -> ExtensionDeclaration {
  { name, file, digest, limits, structure, }
}

///|
/// The place of the key `structure` of a declaration. Only a project file
/// makes an extension a structure provider: the server reads only the
/// committed project files, so the key has no effect in each other place.
#derive(Eq, Debug)
pub(all) enum StructurePlace {
  /// A project file. The key has its effect.
  InProjectFile
  /// The system file, the user file, the local override file or a different
  /// place, with its file when the caller knows it.
  NotInProjectFile(String?)
  /// A project file has the key, and no file of a project has the key `file`
  /// of the same declaration: the system file, the user file or a different
  /// place has it, with its file when the caller knows it. The server reads
  /// only the project files, so it has no declaration of the extension.
  FileNotInProjectFile(String?)
}

///|
pub extend StructurePlace with Eq::{not_equal, equal}

///|
pub extend StructurePlace with @debug.Debug::{to_repr}

///|
/// The keys of a declaration, in the order of the specification.
let extension_keys : ReadOnlyArray[String] = [
  "file", "sha256", "memory_mib", "instructions", "deadline_ms", "total_ms", "structure",
]

///|
/// The rule of the key `media_type` of a structure declaration.
let media_type_rule : String = "must be one media type, such as `text/x-team-notes`"

///|
/// The rule of the key `file_extensions` of a structure declaration.
let file_extensions_rule : String = "must be a list of one or more file extensions of ASCII letters and digits, with no dot, such as `[\"tnote\"]`"

///|
/// Decodes the value of the key `structure` of the declaration `name`. Each
/// problem goes to `refuse` with the key that has it.
fn decode_structure(
  name : @extension.ExtensionName,
  raw : RawSetting,
  at : String,
  refuse : (String, String) -> Unit,
) -> @extension.StructureDeclaration? {
  guard raw is Map(entries) else {
    refuse(
      at,
      "`\{at}` must be a table with the keys `media_type` and `file_extensions`",
    )
    return None
  }
  let mut media_type : @view.MediaType? = None
  let mut file_extensions : Array[@extension.FileExtension]? = None
  let mut has_media_type = false
  let mut has_file_extensions = false
  for entry in entries {
    let (field, value) = entry
    let key = "\{at}.\{field}"
    match field {
      "media_type" => {
        has_media_type = true
        match value {
          Text(text) =>
            media_type = Some(@view.MediaType(text)) catch {
              _ => {
                refuse(key, "`\{key}` \{media_type_rule}")
                None
              }
            }
          _ => refuse(key, "`\{key}` \{media_type_rule}")
        }
      }
      "file_extensions" => {
        has_file_extensions = true
        guard value is List(items) && !items.is_empty() else {
          refuse(key, "`\{key}` \{file_extensions_rule}")
          continue
        }
        let parsed : Array[@extension.FileExtension] = []
        let mut all_valid = true
        for item in items {
          guard item is Text(text) else {
            all_valid = false
            continue
          }
          try @extension.FileExtension(text) catch {
            _ => all_valid = false
          } noraise {
            file_extension => parsed.push(file_extension)
          }
        }
        if all_valid {
          file_extensions = Some(parsed)
        } else {
          refuse(key, "`\{key}` \{file_extensions_rule}")
        }
      }
      _ => refuse(key, "`\{key}` is not a setting")
    }
  }
  if !has_media_type {
    refuse("\{at}.media_type", "`\{at}` must have the key `media_type`")
  }
  if !has_file_extensions {
    refuse(
      "\{at}.file_extensions",
      "`\{at}` must have the key `file_extensions`",
    )
  }
  guard media_type is Some(media_type) &&
    file_extensions is Some(file_extensions) else {
    return None
  }
  Some(@extension.StructureDeclaration(name, media_type, file_extensions[:])) catch {
    _ => {
      refuse(
        "\{at}.file_extensions",
        "`\{at}.file_extensions` \{file_extensions_rule}",
      )
      None
    }
  }
}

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
///
/// The key `structure` has its effect only in a project file. In each other
/// place it gives a problem with that place, and the declaration stays, with
/// no structure declaration.
fn decode_extension(
  name_text : String,
  value : RawSetting,
  key : String,
  problem : (String, String) -> Unit,
  structure_place : (String) -> StructurePlace,
  place_problem : (String, String?, String) -> Unit,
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
  let mut structure : @extension.StructureDeclaration? = None
  for entry in entries {
    let (field, raw) = entry
    let at = "\{key}.\{field}"
    match field {
      "structure" =>
        match structure_place(at) {
          NotInProjectFile(file) =>
            place_problem(
              at,
              file,
              "`\{at}` has an effect only in a project file, so the extension is not a structure provider",
            )
          FileNotInProjectFile(file) =>
            place_problem(
              at,
              file,
              "`\{at}` has an effect only when a file of the project has the key `file` of the same declaration, so the extension is not a structure provider",
            )
          InProjectFile =>
            // A name that is not valid has its own problem, and its table
            // gives no declaration.
            if name is Some(name) {
              structure = decode_structure(name, raw, at, refuse)
            }
        }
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
      structure?,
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
  structure_place : (String) -> StructurePlace,
  place_problem : (String, String?, String) -> Unit,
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
    guard decode_extension(
        name_text, raw, table_key, problem, structure_place, place_problem,
      )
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

///|
/// The structure plan of the declarations of a workspace: the Markdown
/// provider first, then the provider of each structure declaration in the
/// order of the extension names. The command and the server make their plan
/// with this function, so they give each file extension to the same provider.
pub fn structure_plan(
  declarations : ArrayView[ExtensionDeclaration],
) -> @extension.StructurePlan {
  let structures = []
  for declaration in declarations {
    if declaration.structure is Some(structure) {
      structures.push(structure)
    }
  }
  @extension.StructurePlan(@markdown.default_registry(), structures[:])
}

///|
/// The setting key that names the media type or the file extension of a
/// refused structure declaration.
fn structure_claim_key(
  prefix : String,
  problem : @extension.StructureProblem,
) -> String {
  let key = match problem.claim {
    MediaTypeClaim(_) => "media_type"
    FileExtensionClaim(_) => "file_extensions"
  }
  "\{prefix}.extensions.\{problem.extension}.structure.\{key}"
}

///|
/// The problem of each structure declaration of the settings that the
/// structure plan refuses, because it names a media type or a file extension
/// of an earlier provider. The extension stays declared, and only its
/// structure provider is not registered.
///
/// `KbSettings::of_json` does not give these problems, because they are not
/// problems of each document: the settings are read in full, and only a
/// document with a file extension of the refused declaration gets no outline.
/// The command adds them to the findings of the configuration. The server
/// shows them with the configuration, and gives the view of such a document
/// the problem of `StructurePlan::refusal_for`.
pub fn KbSettings::structure_problems(
  self : KbSettings,
  prefix~ : String = "kb",
  origin~ : (String) -> String? = _ => None,
) -> Array[SettingProblem] {
  let problems = []
  for refused in structure_plan(self.extensions[:]).problems() {
    let key = structure_claim_key(prefix, refused)
    problems.push({
      key,
      origin: origin(key),
      message: "`\{key}`: \{refused.message()}",
    })
  }
  problems
}
