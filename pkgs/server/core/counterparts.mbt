// The port for the platforms that have an equivalent of a milestone
// (`map-github-milestones`, design SRC-1). The rules of the plan use only this
// port. A platform adds one implementation and changes no rule.

///|
/// The address of a counterpart in the standard form of its platform. Two
/// addresses of one counterpart are equal.
#derive(Eq, Hash, Debug)
pub struct CounterpartAddress {
  priv text : String
}

///|
/// The standard form that a platform gives. Only an implementation of
/// `CounterpartSource` calls this function, because only the platform knows its
/// standard form.
pub fn CounterpartAddress::standard(
  address : @planning.MappedAddress,
) -> CounterpartAddress {
  { text: address.to_string(), }
}

///|
pub fn CounterpartAddress::to_string(self : CounterpartAddress) -> String {
  self.text
}

///|
/// The address as a document can have it.
pub fn CounterpartAddress::mapped(
  self : CounterpartAddress,
) -> @planning.MappedAddress {
  match @planning.MappedAddress::parse(self.text) {
    Some(address) => address
    None => abort("a standard address comes from a mapped address")
  }
}

///|
/// The permanent identifier that a platform gives to a work item.
#derive(Eq, Hash, Debug)
pub struct OutsideWorkItem {
  priv id : String
}

///|
/// Reads an identifier: 1 to 256 characters with no space and no control
/// character.
pub fn OutsideWorkItem::parse(id : String) -> OutsideWorkItem? {
  guard !id.is_empty() &&
    id.length() <= 256 &&
    !id
    .iter()
    .any(c => c.is_whitespace() || c.to_int() < 33 || c.to_int() == 127) else {
    return None
  }
  Some({ id, })
}

///|
pub fn OutsideWorkItem::to_string(self : OutsideWorkItem) -> String {
  self.id
}

///|
/// One item of a counterpart.
#derive(Eq, Debug)
pub(all) enum CounterpartItem {
  /// Optional display facts, separate from identity.
  Described(CounterpartItem, @app.AttachedWork)
  WorkItem(OutsideWorkItem)
  PullRequest(
    forge~ : @app.WireForgeHost,
    repository~ : @app.WireRepositorySlug,
    number~ : @app.WirePullRequestNumber,
    merged~ : Bool,
  )
}

///|
/// The greatest number of work items, and of pull requests, that one read gives.
pub let counterpart_item_limit : Int32 = 1000

///|
/// The items of a counterpart.
#derive(Eq, Debug)
pub(all) enum CounterpartItems {
  /// Each item.
  All(ReadOnlyArray[CounterpartItem])
  /// The counterpart has more than `counterpart_item_limit`. A part of the items
  /// would give counts that look complete.
  TooMany
}

///|
/// What one complete read says about a counterpart.
#derive(Eq, Debug)
pub(all) struct CounterpartSnapshot {
  title : String
  /// The current address, which can be different from the one of the read.
  address : CounterpartAddress
  state : @app.CounterpartState
  totals : @app.CounterpartTotals
  items : CounterpartItems
}

///|
/// Why a platform gave no answer, as one or two sentences for a person. The
/// platform writes them, because only it knows what the person can do.
#derive(Eq, Debug)
pub(all) struct CounterpartFailure {
  reason : String
}

///|
/// The open counterparts of one place of a platform.
#derive(Eq, Debug)
pub(all) struct CounterpartList {
  /// The place, such as a repository.
  place : String
  choices : ReadOnlyArray[@app.CounterpartChoice]
  /// True when the place has more open counterparts.
  more : Bool
}

///|
/// A platform with an equivalent of a milestone. Each function describes its
/// reads as pure `Inquiry` values, and the shell runs them. No function writes
/// to the platform.
pub(open) trait CounterpartSource {
  /// The word of the platform for its concept, such as `GitHub milestone`.
  fn label(Self) -> String
  /// The standard form of an address, or `None` when the address is not of this
  /// platform.
  fn address(Self, @planning.MappedAddress) -> CounterpartAddress?
  /// Reads one counterpart. The tool of the platform runs in the folder.
  fn read(Self, FolderPath, CounterpartAddress) -> Inquiry[
    Result[CounterpartSnapshot, CounterpartFailure],
  ]
  /// The open counterparts of a place of the platform, or of the project in the
  /// folder when there is no place.
  fn choices(Self, FolderPath, String?) -> Inquiry[
    Result[CounterpartList, CounterpartFailure],
  ]
  /// The work item that the ledger has when a person tracks the item in the
  /// workspace.
  fn work_item(Self, @app.WorkspaceRef, OutsideWorkItem) -> @app.WorkItemRef?
}

///|
/// The platforms that this server can read.
pub struct CounterpartSources {
  priv sources : ReadOnlyArray[&CounterpartSource]
}

///|
pub fn CounterpartSources::CounterpartSources(
  sources : ReadOnlyArray[&CounterpartSource],
) -> CounterpartSources {
  { sources, }
}

///|
/// The platforms of Mission Control.
pub fn CounterpartSources::standard() -> CounterpartSources {
  CounterpartSources([GitHubMilestones()])
}

///|
/// Each platform, in the order in which a person sees them.
pub fn CounterpartSources::all(
  self : CounterpartSources,
) -> ReadOnlyArray[&CounterpartSource] {
  self.sources
}

///|
/// The platform of an address with the standard form of the address.
pub fn CounterpartSources::of(
  self : CounterpartSources,
  address : @planning.MappedAddress,
) -> (&CounterpartSource, CounterpartAddress)? {
  for source in self.sources {
    if source.address(address) is Some(standard) {
      return Some((source, standard))
    }
  }
  None
}

///|
/// The text by which two addresses are one counterpart: the standard form of the
/// platform, or the text itself for an address of no known platform.
pub fn CounterpartSources::key(
  self : CounterpartSources,
  address : @planning.MappedAddress,
) -> String {
  match self.of(address) {
    Some((_, standard)) => standard.to_string()
    None => address.to_string()
  }
}

///|
pub extend CounterpartAddress with Eq::{equal, not_equal}

///|
pub extend CounterpartAddress with Hash::{hash_combine}

///|
pub extend CounterpartAddress with @debug.Debug::{to_repr}

///|
pub extend OutsideWorkItem with Eq::{equal, not_equal}

///|
pub extend OutsideWorkItem with Hash::{hash_combine}

///|
pub extend OutsideWorkItem with @debug.Debug::{to_repr}

///|
pub extend CounterpartItem with Eq::{equal, not_equal}

///|
pub extend CounterpartItem with @debug.Debug::{to_repr}

///|
pub extend CounterpartItems with Eq::{equal, not_equal}

///|
pub extend CounterpartItems with @debug.Debug::{to_repr}

///|
pub extend CounterpartSnapshot with Eq::{equal, not_equal}

///|
pub extend CounterpartSnapshot with @debug.Debug::{to_repr}

///|
pub extend CounterpartFailure with Eq::{equal, not_equal}

///|
pub extend CounterpartFailure with @debug.Debug::{to_repr}

///|
pub extend CounterpartList with Eq::{equal, not_equal}

///|
pub extend CounterpartList with @debug.Debug::{to_repr}
