// The structure provider of an extension and the structure plan of a
// workspace (the change `add-structure-provider-extensions`). Pure, zero-I/O,
// four-target.

///|
/// The rule that a file extension of a structure declaration broke.
#derive(Eq, Debug)
pub(all) enum FileExtensionRule {
  /// The text is empty.
  Empty
  /// A character is not an ASCII letter or a digit. A dot is such a
  /// character: a declaration writes `tnote`, and not `.tnote`.
  InvalidCharacter
}

///|
pub extend FileExtensionRule with Eq::{equal, not_equal}

///|
pub extend FileExtensionRule with @debug.Debug::{to_repr}

///|
/// Raised when a text is not a file extension of a structure declaration.
#derive(Eq, Debug)
pub(all) suberror FileExtensionError {
  InvalidFileExtension(input~ : String, rule~ : FileExtensionRule)
}

///|
pub extend FileExtensionError with Eq::{equal, not_equal}

///|
pub extend FileExtensionError with @debug.Debug::{to_repr}

///|
/// A file extension that a structure declaration names, such as `tnote`.
///
/// It has one or more ASCII letters and digits and no dot, and it is kept in
/// ASCII lower case, so `TNOTE` and `tnote` are one file extension.
#derive(Eq, Debug)
pub struct FileExtension {
  priv text : String
}

///|
pub fn FileExtension::FileExtension(
  text : String,
) -> FileExtension raise FileExtensionError {
  guard !text.is_empty() else {
    raise InvalidFileExtension(input=text, rule=Empty)
  }
  let buf = StringBuilder()
  for ch in text {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else if (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') {
      buf.write_char(ch)
    } else {
      raise InvalidFileExtension(input=text, rule=InvalidCharacter)
    }
  }
  { text: buf.to_string(), }
}

///|
/// The file extension in ASCII lower case, with no dot.
pub fn FileExtension::as_str(self : FileExtension) -> String {
  self.text
}

///|
pub impl Show for FileExtension with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub extend FileExtension with Eq::{equal, not_equal}

///|
pub extend FileExtension with @debug.Debug::{to_repr}

///|
/// Raised when a structure declaration names no file extension.
#derive(Eq, Debug)
pub(all) suberror StructureDeclarationError {
  NoFileExtension
}

///|
pub extend StructureDeclarationError with Eq::{equal, not_equal}

///|
pub extend StructureDeclarationError with @debug.Debug::{to_repr}

///|
/// The structure declaration of one extension: the extension gives the
/// outline of the files of one media type, which have one of the file
/// extensions.
#derive(Eq, Debug)
pub struct StructureDeclaration {
  name : ExtensionName
  media_type : @view.MediaType
  /// One or more file extensions, each one time, in the order of the
  /// declaration.
  file_extensions : ReadOnlyArray[FileExtension]
}

///|
pub fn StructureDeclaration::StructureDeclaration(
  name : ExtensionName,
  media_type : @view.MediaType,
  file_extensions : ArrayView[FileExtension],
) -> StructureDeclaration raise StructureDeclarationError {
  let kept : Array[FileExtension] = []
  for file_extension in file_extensions {
    if !kept.contains(file_extension) {
      kept.push(file_extension)
    }
  }
  guard !kept.is_empty() else { raise NoFileExtension }
  { name, media_type, file_extensions: ReadOnlyArray::from_array(kept[:]), }
}

///|
/// True when the declaration names the file extension.
pub fn StructureDeclaration::has_file_extension(
  self : StructureDeclaration,
  file_extension : FileExtension,
) -> Bool {
  self.file_extensions.contains(file_extension)
}

///|
pub extend StructureDeclaration with Eq::{equal, not_equal}

///|
pub extend StructureDeclaration with @debug.Debug::{to_repr}

///|
/// The structure provider of an extension.
///
/// It asks its set for the extension at the first outline, and not when a
/// caller makes it, so a request that asks no outline loads no module.
///
/// The provider gives the extension equal requests for equal texts, and equal
/// outlines for equal replies. The replies are from a guest: a guest that
/// keeps state between two calls of one call port can give two replies for
/// one text.
pub struct ExtensionStructureProvider {
  priv declaration : StructureDeclaration
  priv set : ExtensionSet
  priv limits : ReplyLimits
}

///|
pub fn ExtensionStructureProvider::ExtensionStructureProvider(
  declaration : StructureDeclaration,
  set : ExtensionSet,
  limits~ : ReplyLimits = ReplyLimits::default(),
) -> ExtensionStructureProvider {
  { declaration, set, limits, }
}

///|
pub impl @view.StructureProvider for ExtensionStructureProvider with fn media_type(
  self,
) {
  self.declaration.media_type
}

///|
pub impl @view.StructureProvider for ExtensionStructureProvider with fn extensions(
  self,
) {
  ReadOnlyArray::from_iter(
    self.declaration.file_extensions.iter().map(e => e.as_str()),
  )
}

///|
/// The outline of a text from the extension. Each failure is `ParseFailed`
/// with a message that names the extension and the cause: a reply of a guest
/// is input, and not an error of a provider of the product.
pub impl @view.StructureProvider for ExtensionStructureProvider with fn outline(
  self,
  text,
) {
  let name = self.declaration.name
  let media_type = self.declaration.media_type
  let port = match self.set.get(name) {
    Some(Loaded(port)) => port
    Some(Unavailable(reason)) =>
      raise ParseFailed(
        media_type~,
        message="the extension `\{name}` is unavailable: \{reason.describe()}",
      )
    None =>
      raise ParseFailed(
        media_type~,
        message="no extension has the name `\{name}`",
      )
  }
  request_outline(port, media_type, text, limits=self.limits) catch {
    CallFailed(error) =>
      raise ParseFailed(
        media_type~,
        message="the extension `\{name}` gave no outline: \{describe_call_error(error)}",
      )
    ReplyRefused(error) =>
      raise ParseFailed(
        media_type~,
        message="the extension `\{name}` gave a reply that is not an outline: \{describe_outline_reply_error(error)}",
      )
  }
}

///|
/// What a structure declaration names that an earlier provider has.
#derive(Eq, Debug)
pub(all) enum StructureClaim {
  MediaTypeClaim(@view.MediaType)
  FileExtensionClaim(FileExtension)
}

///|
pub extend StructureClaim with Eq::{equal, not_equal}

///|
pub extend StructureClaim with @debug.Debug::{to_repr}

///|
/// The provider that has a media type or a file extension before a
/// declaration.
#derive(Eq, Debug)
pub(all) enum StructureHolder {
  /// A built-in provider, with its media type.
  BuiltInProvider(@view.MediaType)
  /// The provider of an extension with an earlier name.
  EarlierExtension(ExtensionName)
}

///|
pub extend StructureHolder with Eq::{equal, not_equal}

///|
pub extend StructureHolder with @debug.Debug::{to_repr}

///|
/// The reason why the structure declaration of an extension gets no provider:
/// it names a media type or a file extension that an earlier provider has.
/// The extension stays declared. Only its structure provider is not
/// registered.
#derive(Eq, Debug)
pub struct StructureProblem {
  extension : ExtensionName
  claim : StructureClaim
  holder : StructureHolder
}

///|
/// The holder, as text for a person.
fn StructureHolder::describe(self : StructureHolder) -> String {
  match self {
    BuiltInProvider(media_type) =>
      if media_type == @view.MediaType::markdown() {
        "the Markdown provider"
      } else {
        "the built-in provider of `\{media_type.as_str()}`"
      }
    EarlierExtension(name) => "the extension `\{name}`"
  }
}

///|
/// The problem, as text for a person who reads a finding.
pub fn StructureProblem::message(self : StructureProblem) -> String {
  let claim = match self.claim {
    MediaTypeClaim(media_type) => "the media type `\{media_type.as_str()}`"
    FileExtensionClaim(file_extension) =>
      "the file extension `\{file_extension}`"
  }
  "the extension `\{self.extension}` is not a structure provider: \{self.holder.describe()} has \{claim}"
}

///|
pub extend StructureProblem with Eq::{equal, not_equal}

///|
pub extend StructureProblem with @debug.Debug::{to_repr}

///|
/// The structure providers of a workspace: the built-in providers first, then
/// the provider of each structure declaration in the order of the extension
/// names. A declaration that names a media type or a file extension of an
/// earlier provider gets no provider, and the plan has a problem for it.
///
/// The plan is a value. It needs no set of extensions, so a caller learns from
/// it which extension a path needs before it reads a module.
pub struct StructurePlan {
  priv built_in : @view.ProviderRegistry
  priv accepted : ReadOnlyArray[StructureDeclaration]
  priv refused : ReadOnlyArray[(StructureDeclaration, StructureProblem)]
}

///|
/// The first media type or file extension of `declaration` that the built-in
/// providers or an accepted declaration have.
fn first_taken(
  built_in : @view.ProviderRegistry,
  accepted : Array[StructureDeclaration],
  declaration : StructureDeclaration,
) -> StructureProblem? {
  let problem = (claim : StructureClaim, holder : StructureHolder) => {
    Some(StructureProblem::{ extension: declaration.name, claim, holder, })
  }
  if built_in.provider_for_media_type(declaration.media_type) is Some(provider) {
    return problem(
      MediaTypeClaim(declaration.media_type),
      BuiltInProvider(provider.media_type()),
    )
  }
  for earlier in accepted {
    if earlier.media_type == declaration.media_type {
      return problem(
        MediaTypeClaim(declaration.media_type),
        EarlierExtension(earlier.name),
      )
    }
  }
  for file_extension in declaration.file_extensions {
    if built_in.provider_for_path("file.\{file_extension}") is Some(provider) {
      return problem(
        FileExtensionClaim(file_extension),
        BuiltInProvider(provider.media_type()),
      )
    }
    for earlier in accepted {
      if earlier.has_file_extension(file_extension) {
        return problem(
          FileExtensionClaim(file_extension),
          EarlierExtension(earlier.name),
        )
      }
    }
  }
  None
}

///|
/// Makes the plan from the built-in providers and the structure declarations
/// of a workspace. Each declaration has a different extension name, as the
/// tables of a configuration have, and the result then does not depend on the
/// order of the declarations. Of two declarations with one name, the first one
/// of the list is the earlier one.
pub fn StructurePlan::StructurePlan(
  built_in : @view.ProviderRegistry,
  declarations : ArrayView[StructureDeclaration],
) -> StructurePlan {
  let sorted : Array[StructureDeclaration] = []
  for declaration in declarations {
    sorted.push(declaration)
  }
  sorted.sort_by((a, b) => a.name.compare(b.name))
  let accepted : Array[StructureDeclaration] = []
  let refused : Array[(StructureDeclaration, StructureProblem)] = []
  for declaration in sorted {
    match first_taken(built_in, accepted, declaration) {
      Some(problem) => refused.push((declaration, problem))
      None => accepted.push(declaration)
    }
  }
  {
    built_in,
    accepted: ReadOnlyArray::from_array(accepted[:]),
    refused: ReadOnlyArray::from_array(refused[:]),
  }
}

///|
/// The problem of each refused declaration, in the order of the extension
/// names.
pub fn StructurePlan::problems(
  self : StructurePlan,
) -> ReadOnlyArray[StructureProblem] {
  ReadOnlyArray::from_iter(self.refused.iter().map(pair => pair.1))
}

///|
/// The file extension of a path as a declaration names it, or `None` when the
/// path has no file extension that a declaration can name.
fn declared_extension_of(path : @resource.WorkspacePath) -> FileExtension? {
  let key = path.extension_key()
  guard key.length() > 1 else { return None }
  Some(FileExtension(key.unsafe_substring(start=1, end=key.length()))) catch {
    _ => None
  }
}

///|
/// The extension whose provider the registry of this plan has for the file
/// extension of `path`. It asks no set of extensions.
pub fn StructurePlan::extension_for(
  self : StructurePlan,
  path : @resource.WorkspacePath,
) -> ExtensionName? {
  guard self.built_in.provider_for_workspace_path(path) is None else {
    return None
  }
  guard declared_extension_of(path) is Some(file_extension) else { return None }
  for declaration in self.accepted {
    if declaration.has_file_extension(file_extension) {
      return Some(declaration.name)
    }
  }
  None
}

///|
/// The problem of a refused declaration that names the file extension of
/// `path`, when no provider of the registry has that file extension.
pub fn StructurePlan::refusal_for(
  self : StructurePlan,
  path : @resource.WorkspacePath,
) -> StructureProblem? {
  guard self.built_in.provider_for_workspace_path(path) is None else {
    return None
  }
  guard declared_extension_of(path) is Some(file_extension) else { return None }
  for declaration in self.accepted {
    if declaration.has_file_extension(file_extension) {
      return None
    }
  }
  for pair in self.refused {
    if pair.0.has_file_extension(file_extension) {
      return Some(pair.1)
    }
  }
  None
}

///|
/// The provider registry of the plan: the built-in providers, and the
/// provider of each accepted declaration, which asks `set` at its first
/// outline.
pub fn StructurePlan::registry(
  self : StructurePlan,
  set : ExtensionSet,
  limits~ : ReplyLimits = ReplyLimits::default(),
) -> @view.ProviderRegistry {
  let mut registry = self.built_in
  for declaration in self.accepted {
    // The plan refused each declaration that the registry refuses, so this
    // adds each provider.
    registry = registry.with_provider(
      ExtensionStructureProvider(declaration, set, limits~),
    ) catch {
      _ => registry
    }
  }
  registry
}
