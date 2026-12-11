// The extensions of a project in the two programs that load them (the change
// `add-extension-host`): the permit of the machine, the steps of the diagram "From a
// declaration to a state" that open no file, and the sentences of a refused file. The
// command and the server use the same sentences, so the two programs say the same thing.

///|
/// The permit of a machine for the extensions that a file of a project declares. The engine of
/// an extension runs in the process of the program, so a repository of another person does
/// not give this permit to itself. A program reads it from the configuration of the machine,
/// and the server gets it from the program that starts it.
#derive(Eq, Hash, Debug)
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
/// The reason of a refused file, from the check of a rule pack file. Omits the
/// host project root path so server replies never leak absolute host paths.
pub fn extension_refused_file_reason(error : @packs.PolicyFileError) -> String {
  match error {
    OutsideRoot(path~, ..) => "the file `\{path}` is outside the project folder"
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
/// Server-safe refusal reason for a policy or fixture file check that never
/// embeds the absolute host workspace root path.
pub fn server_policy_file_error_reason(
  error : @packs.PolicyFileError,
) -> String {
  match error {
    OutsideRoot(path~, ..) =>
      "refused policy file `\{path}`: real path escapes the workspace root"
    other => other.message()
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
  guard !declaration.file.is_absolute() else {
    return NoRead(
      FileRefused(extension_absolute_file_reason(declaration.file.as_str())),
    )
  }
  CheckFile
}

///|
pub extend ProjectExtensions with Eq::{not_equal, equal}

///|
pub extend ProjectExtensions with Hash::{hash, hash_combine}

///|
pub extend ProjectExtensions with @debug.Debug::{to_repr}

///|
pub extend ProjectExtensionStep with Eq::{not_equal, equal}

///|
pub extend ProjectExtensionStep with @debug.Debug::{to_repr}
