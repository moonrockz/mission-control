// StructureProvider open trait and immutable ProviderRegistry.

///|
/// Raised when a structure provider cannot produce a valid outline.
#derive(Eq, Debug)
pub(all) suberror StructureError {
  /// The provider failed to parse the text for `media_type`.
  ParseFailed(media_type~ : MediaType, message~ : String)
  /// The parts produced by the provider broke an outline invariant.
  InvalidOutline(OutlineError)
}

///|
pub extend StructureError with Eq::{equal, not_equal}

///|
pub extend StructureError with @debug.Debug::{to_repr}

///|
/// Finds the parts of resources of one media type.
pub(open) trait StructureProvider {
  fn media_type(Self) -> MediaType
  fn extensions(Self) -> ReadOnlyArray[String]
  fn outline(Self, @text.DocumentText) -> Outline raise StructureError
}

///|
/// Raised when adding a provider to a `ProviderRegistry` violates uniqueness
/// or extension rules.
#derive(Eq, Debug)
pub(all) suberror RegistryError {
  /// A provider for `media_type` is already registered.
  DuplicateMediaType(media_type~ : MediaType)
  /// Another provider (`existing`) already registered `extension` (in ASCII lower case).
  DuplicateExtension(
    extension~ : String,
    existing~ : MediaType,
    added~ : MediaType,
  )
  /// A provider declared an empty extension.
  EmptyExtension(media_type~ : MediaType)
}

///|
pub extend RegistryError with Eq::{equal, not_equal}

///|
pub extend RegistryError with @debug.Debug::{to_repr}

///|
/// Immutable registry mapping media types and ASCII lower-case file extensions
/// to structure providers.
pub struct ProviderRegistry {
  priv entries : ReadOnlyArray[
    (&StructureProvider, MediaType, ReadOnlyArray[String]),
  ]
}

///|
/// An empty provider registry.
pub fn ProviderRegistry::empty() -> ProviderRegistry {
  { entries: [], }
}

///|
fn normalize_extension(ext : String) -> String {
  let trimmed = if ext.has_prefix(".") {
    ext.unsafe_substring(start=1, end=ext.length())
  } else {
    ext
  }
  ascii_lower(trimmed)
}

///|
/// Returns a new registry with `provider` added, or raises `RegistryError`
/// leaving `self` unchanged.
pub fn ProviderRegistry::with_provider(
  self : ProviderRegistry,
  provider : &StructureProvider,
) -> ProviderRegistry raise RegistryError {
  let mt = provider.media_type()
  for entry in self.entries {
    if entry.1 == mt {
      raise DuplicateMediaType(media_type=mt)
    }
  }
  let normalized : Array[String] = []
  for raw in provider.extensions() {
    let ext = normalize_extension(raw)
    if ext.is_empty() {
      raise EmptyExtension(media_type=mt)
    }
    for entry in self.entries {
      if entry.2.contains(ext) {
        raise DuplicateExtension(extension=ext, existing=entry.1, added=mt)
      }
    }
    if !normalized.contains(ext) {
      normalized.push(ext)
    }
  }
  let next : Array[(&StructureProvider, MediaType, ReadOnlyArray[String])] = []
  for entry in self.entries {
    next.push(entry)
  }
  next.push((provider, mt, ReadOnlyArray::from_array(normalized[:])))
  { entries: ReadOnlyArray::from_array(next[:]), }
}

///|
/// Looks up the provider registered for `media_type`, if any.
pub fn ProviderRegistry::provider_for_media_type(
  self : ProviderRegistry,
  media_type : MediaType,
) -> &StructureProvider? {
  for entry in self.entries {
    if entry.1 == media_type {
      return Some(entry.0)
    }
  }
  None
}

///|
fn path_extension_lower(path : String) -> String {
  let last_slash = match path.rev_find("/") {
    Some(i) => i + 1
    None => 0
  }
  let last_backslash = match path.rev_find("\\") {
    Some(i) => i + 1
    None => 0
  }
  let name_start = if last_backslash > last_slash {
    last_backslash
  } else {
    last_slash
  }
  let name = path.unsafe_substring(start=name_start, end=path.length())
  match name.rev_find(".") {
    Some(dot) if dot > 0 && dot + 1 < name.length() =>
      ascii_lower(name.unsafe_substring(start=dot + 1, end=name.length()))
    _ => ""
  }
}

///|
/// Looks up the provider registered for the file extension of `path`, compared
/// in ASCII lower case.
pub fn ProviderRegistry::provider_for_path(
  self : ProviderRegistry,
  path : String,
) -> &StructureProvider? {
  let ext = path_extension_lower(path)
  if ext.is_empty() {
    return None
  }
  for entry in self.entries {
    if entry.2.contains(ext) {
      return Some(entry.0)
    }
  }
  None
}

///|
/// Looks up the provider registered for a `WorkspacePath`, using its typed
/// ASCII lower-case extension key.
pub fn ProviderRegistry::provider_for_workspace_path(
  self : ProviderRegistry,
  path : @resource.WorkspacePath,
) -> &StructureProvider? {
  let ext_key = path.extension_key()
  if !ext_key.has_prefix(".") || ext_key.length() <= 1 {
    return None
  }
  let ext = ext_key.unsafe_substring(start=1, end=ext_key.length())
  for entry in self.entries {
    if entry.2.contains(ext) {
      return Some(entry.0)
    }
  }
  None
}

///|
/// Computes the outline for `text` using the provider matching `path`, or an
/// empty outline with no error when no provider matches.
pub fn ProviderRegistry::outline_for_workspace_path(
  self : ProviderRegistry,
  path : @resource.WorkspacePath,
  text : @text.DocumentText,
) -> Outline raise StructureError {
  match self.provider_for_workspace_path(path) {
    Some(provider) => provider.outline(text)
    None => Outline::empty_for(text)
  }
}

///|
/// Computes the outline for `text` using the provider matching `path`, or an
/// empty outline with no error when no provider matches.
pub fn ProviderRegistry::outline_for_path(
  self : ProviderRegistry,
  path : String,
  text : @text.DocumentText,
) -> Outline raise StructureError {
  match self.provider_for_path(path) {
    Some(provider) => provider.outline(text)
    None => Outline::empty_for(text)
  }
}
