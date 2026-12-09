// The extensions of a project in the two programs that load them (the change
// `add-extension-host`): the permit of the machine, the steps of the diagram "From a
// declaration to a state" that open no file, and the sentences of a refused file. The
// command and the server use the same sentences, so the two programs say the same thing.

///|
/// The permit of a machine for the extensions that a file of a project declares. The engine of
/// an extension runs in the process of the program, so a repository of another person does
/// not give this permit to itself. A program reads it from the configuration of the machine,
/// and the server gets it from the program that starts it.
#derive(Eq, Debug)
pub(all) enum ProjectExtensions {
  /// The machine loads the extensions that a project declares.
  Allow
  /// The machine loads no extension that a project declares. It is the default.
  Deny
}

///|
/// The largest file of an extension that a program reads.
pub let max_extension_file_bytes : Int64 = @extension.MAX_MODULE_BYTES.to_int64()

///|
/// True when the text is an absolute path on one of the systems. A declaration of a project
/// has no such path, whatever the system of the run is.
pub fn is_absolute_extension_file(text : String) -> Bool {
  let slash = text.replace_all(old="\\", new="/")
  guard !slash.has_prefix("/") else { return true }
  // A drive of Windows, as in `C:/ext/a.wasm` and in `C:a.wasm`.
  guard slash.length() >= 2 && slash.code_unit_at(1) == 58 else { return false }
  let drive = slash.code_unit_at(0)
  (drive >= 65 && drive <= 90) || (drive >= 97 && drive <= 122)
}

///|
/// The reason of an extension of a project on a machine without the permit. `project_file`
/// is the file of the declaration, as the program shows it.
pub fn extension_no_permit_reason(project_file : String?) -> String {
  let declared = match project_file {
    Some(file) => "the file `\{file}` of a project declares it"
    None => "a file of a project declares it"
  }
  "\{declared}, and the user configuration does not have the permit `extensions.project = \"allow\"`"
}

///|
/// The reason of a declaration of a project whose file has an absolute path.
pub fn extension_absolute_file_reason(file : String) -> String {
  "the file `\{file}` has an absolute path, and the file of an extension that a project declares must be inside the project"
}

///|
/// The reason of a file that is not there.
pub fn extension_absent_file_reason(file : String) -> String {
  "the file `\{file}` is absent"
}

///|
/// The reason of a refused file, from the check of a rule pack file.
pub fn extension_refused_file_reason(error : @packs.PolicyFileError) -> String {
  match error {
    OutsideRoot(path~, root~) =>
      "the file `\{path}` is outside the project folder `\{root}`"
    NotRegularFile(path~, kind=Directory) =>
      "the path `\{path}` is a folder, not a regular file"
    NotRegularFile(path~, kind=SymLink) =>
      "the path `\{path}` is a symbolic link, not a regular file"
    NotRegularFile(path~, ..) => "the path `\{path}` is not a regular file"
    TooLarge(path~, size~, limit~) =>
      "the file `\{path}` has \{size} bytes, and the limit is \{limit} bytes"
  }
}

///|
/// What a program does for one used extension that a project declares, before it opens a
/// file.
#derive(Eq, Debug)
pub(all) enum ProjectExtensionStep {
  /// The extension is unavailable, and the program reads no file for it.
  NoRead(@extension.UnavailableReason)
  /// The program checks the file of the declaration and reads its bytes.
  CheckFile
}

///|
/// The steps of a used extension of a project that open no file, in the order of the design:
/// the host of the program, then the permit of the machine, then the form of the path.
/// `project_file` is the file of the declaration, as the program shows it.
pub fn project_extension_step(
  declaration : @packs.ExtensionDeclaration,
  has_host~ : Bool,
  permit~ : ProjectExtensions,
  project_file~ : String?,
) -> ProjectExtensionStep {
  guard has_host else { return NoRead(NoHost) }
  guard permit is Allow else {
    return NoRead(NoPermit(extension_no_permit_reason(project_file)))
  }
  let file = declaration.file.as_str()
  guard !is_absolute_extension_file(file) else {
    return NoRead(FileRefused(extension_absolute_file_reason(file)))
  }
  CheckFile
}

///|
pub extend ProjectExtensions with Eq::{not_equal, equal}

///|
pub extend ProjectExtensions with @debug.Debug::{to_repr}

///|
pub extend ProjectExtensionStep with Eq::{not_equal, equal}

///|
pub extend ProjectExtensionStep with @debug.Debug::{to_repr}
