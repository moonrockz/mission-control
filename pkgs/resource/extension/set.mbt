// The set of extensions that a program has. Pure, zero-I/O, four-target.

///|
/// The reason why an extension that is declared has no call port.
///
/// Each reason except `NoHost` keeps a text with the detail, such as the path
/// of a file. That text is for a person who reads a finding. The detail of a
/// failed load is a message of the engine, which can have a name from the
/// module, so it has the limit of a `GuestMessage`.
#derive(Eq, Debug)
pub(all) enum UnavailableReason {
  /// The program has no host for an extension.
  NoHost
  /// The user did not permit the extensions of a project.
  NoPermit(String)
  /// The host refused the file of the extension.
  FileRefused(String)
  /// The digest of the file is different from the declared digest.
  DigestDifferent(String)
  /// The engine did not load the module.
  LoadFailed(GuestMessage)
}

///|
pub extend UnavailableReason with Eq::{equal, not_equal}

///|
pub extend UnavailableReason with @debug.Debug::{to_repr}

///|
/// The reason, as text for a person who reads a finding or a problem.
pub fn UnavailableReason::describe(self : UnavailableReason) -> String {
  match self {
    NoHost => "the program has no extension host"
    NoPermit(detail) | FileRefused(detail) | DigestDifferent(detail) => detail
    LoadFailed(detail) => "the module did not load: \{detail}"
  }
}

///|
/// The answer of a set of extensions for a name that is declared.
pub(all) enum ExtensionState {
  /// The extension is loaded, and this is its call port.
  Loaded(&ExtensionPort)
  /// The extension is declared, and this program or this machine cannot call
  /// it.
  Unavailable(UnavailableReason)
}

///|
/// The extensions that a program has, by name.
///
/// A set has a source: a function that gives the answer for a name, or `None`
/// when no extension has the name. The set asks the source the first time
/// that a caller asks for a name, and it keeps the answer. Thus a program
/// loads the module of an extension only when some code needs it, and one
/// time only.
///
/// The kept answers are a cache inside the set. A caller cannot change them.
pub struct ExtensionSet {
  priv source : (ExtensionName) -> ExtensionState?
  priv answers : Map[ExtensionName, ExtensionState?]
}

///|
/// Makes a set from its source.
pub fn ExtensionSet::ExtensionSet(
  source : (ExtensionName) -> ExtensionState?,
) -> ExtensionSet {
  { source, answers: Map([]), }
}

///|
/// A set without extensions: no extension has a name.
pub fn ExtensionSet::empty() -> ExtensionSet {
  ExtensionSet(_name => None)
}

///|
/// The set of a program that has no host: each declared name is unavailable
/// with the reason `NoHost`, and no other name is an extension.
pub fn ExtensionSet::without_host(
  declared : ArrayView[ExtensionName],
) -> ExtensionSet {
  let names = ReadOnlyArray::from_array(declared)
  ExtensionSet(name => {
    if names.contains(name) {
      Some(Unavailable(NoHost))
    } else {
      None
    }
  })
}

///|
/// The answer for `name`: the call port of a loaded extension, the reason of
/// an unavailable extension, or `None` when no extension has the name.
pub fn ExtensionSet::get(
  self : ExtensionSet,
  name : ExtensionName,
) -> ExtensionState? {
  match self.answers.get(name) {
    Some(answer) => answer
    None => {
      let answer = (self.source)(name)
      self.answers[name] = answer
      answer
    }
  }
}
