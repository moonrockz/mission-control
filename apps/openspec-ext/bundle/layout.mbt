///|
/// The key of a lock that names its bundle.
priv enum NameKey {
  /// `extension`, as in the OpenSpec lock.
  Extension
  /// `bundle`, as in the factory lock.
  BundleKey
}

///|
/// The key text in the lock.
fn NameKey::text(self : NameKey) -> String {
  match self {
    Extension => "extension"
    BundleKey => "bundle"
  }
}

///|
/// The files that a snapshot check compares.
priv enum SnapshotFiles {
  /// The fixed file set of the bundle, whatever the lock records. The lock must have one digest
  /// for each file of the bundle.
  FixedSet
  /// Each file that the lock records, in path order. A key, a value or a path that this tool
  /// version does not know is accepted.
  LockedFiles
}

///|
/// The cardinality of one key of a selection.
priv enum SelectionArity {
  /// One or more values.
  OneOrMore
  /// Exactly one value.
  Single
}

///|
/// One key of a selection and the values that this tool version knows for it, in their order.
pub struct SelectionRule {
  priv key : String
  priv values : Array[String]
  priv arity : SelectionArity
  priv required_at_same_version : Bool
}

///|
/// A selection key and its known values.
pub fn SelectionRule::SelectionRule(
  key : String,
  values : Array[String],
) -> SelectionRule {
  {
    key,
    values: values.copy(),
    arity: OneOrMore,
    required_at_same_version: false,
  }
}

///|
/// A single-valued selection key and its known values. When `required_at_same_version` is true
/// (the default), a lock written by the same tool version must carry this key with one value,
/// while older-version locks that predate the key stay readable for snapshot and cross-version
/// checks.
pub fn SelectionRule::single(
  key : String,
  values : Array[String],
  required_at_same_version~ : Bool = true,
) -> SelectionRule {
  { key, values: values.copy(), arity: Single, required_at_same_version, }
}

///|
/// The layout of a lock: data with no message text. The lock path, the format number, the key
/// that names the bundle, the bundle names that the lock can name, the selection keys that this
/// tool version knows (or `None` for a lock without a `selection` object), the required selection
/// keys that must be present and non-empty, the files of a snapshot check, and whether format 1
/// of the bundled script is still read.
pub struct LockLayout {
  priv path : ManagedPath
  priv format : Int32
  priv name_key : NameKey
  priv names : Array[BundleName]
  priv selection : Array[SelectionRule]?
  priv required_keys : Array[String]
  priv snapshot : SnapshotFiles
  priv legacy : Bool
}

///|
/// The OpenSpec lock `openspec/extensions.lock.json`: format 2 with `extension`, the fixed file
/// set, and format 1 of the bundled script for `html-design`.
pub fn openspec_layout() -> LockLayout {
  {
    path: ManagedPath("openspec/extensions.lock.json") catch {
      _ => abort("invalid built-in lock path")
    },
    format: 2,
    name_key: Extension,
    names: [HtmlDesign, MoonrockzDesign],
    selection: None,
    required_keys: [],
    snapshot: FixedSet,
    legacy: true,
  }
}

///|
/// The factory lock `.config/factory.lock.json`: format 1 with `bundle` and a `selection` object
/// with the keys of `rules` (requiring a non-empty `agents` list of unique non-empty ids). A
/// snapshot check reads the files that the lock records.
pub fn factory_layout(rules : Array[SelectionRule]) -> LockLayout {
  {
    path: ManagedPath(".config/factory.lock.json") catch {
      _ => abort("invalid built-in lock path")
    },
    format: 1,
    name_key: BundleKey,
    names: [Factory],
    selection: Some(rules.copy()),
    required_keys: ["agents"],
    snapshot: LockedFiles,
    legacy: false,
  }
}

///|
/// The repository-relative path of the lock.
pub fn LockLayout::path(self : LockLayout) -> ManagedPath {
  self.path
}

///|
/// Why a layout, bundle and selection do not form a valid lock target.
pub suberror TargetError {
  /// The bundle name is not one of the names that the layout allows.
  WrongBundle(BundleName)
  /// A layout without a selection was given a non-empty selection.
  UnexpectedSelection
  /// The selection omits a required key, gives an empty list for a required key, gives zero or
  /// more than one value for a single-valued key, or contains an empty or repeated value.
  InvalidTargetSelection
  /// The selection names a key or a value that the layout does not know.
  UnknownTargetChoice(UnknownChoice)
}

///|
/// A message that names the rule.
pub fn TargetError::message(self : TargetError) -> String {
  match self {
    WrongBundle(name) => "the bundle \{name} does not match the lock layout"
    UnexpectedSelection => "the lock layout takes no selection"
    InvalidTargetSelection =>
      "the selection is missing a required non-empty key, has the wrong cardinality for a single-valued key, or has an empty or repeated value"
    UnknownTargetChoice(Key(key)) =>
      "the selection key \{key.escape()} is not known to the lock layout"
    UnknownTargetChoice(Value(key~, value~)) =>
      "the selection value \{value.escape()} for \{key.escape()} is not known to the lock layout"
  }
}

///|
pub impl Show for TargetError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// Whether every value in `values` is non-empty and unique.
fn valid_selection_values(values : Array[String]) -> Bool {
  let seen : Set[String] = Set([])
  for value in values {
    if value.is_empty() || seen.contains(value) {
      return false
    }
    seen.insert(value)
  }
  true
}

///|
/// A validated combination of a lock layout, a bundle whose name that layout allows, and a
/// selection whose keys and values satisfy the layout's selection rules. Any lock written from a
/// `LockTarget` parses back under the same layout with no unknown choices.
pub struct LockTarget {
  priv layout : LockLayout
  priv bundle : Bundle
  priv selection : Selection
}

///|
/// Whether `selection` satisfies the arity and same-version presence rules of `self`.
fn LockLayout::selection_valid_at_same_version(
  self : LockLayout,
  selection : Selection,
) -> Bool {
  match self.selection {
    None => true
    Some(rules) => {
      for rule in rules {
        match selection.get(rule.key) {
          None => if rule.required_at_same_version { return false }
          Some(values) =>
            match rule.arity {
              Single => if values.length() != 1 { return false }
              OneOrMore => ()
            }
        }
      }
      true
    }
  }
}

///|
/// Validate that `bundle` and `selection` agree with `layout`, including that every selection key
/// and value is known to `layout`.
pub fn LockTarget::LockTarget(
  layout : LockLayout,
  bundle : Bundle,
  selection : Selection,
) -> LockTarget raise TargetError {
  guard layout.names.contains(bundle.name) else {
    raise WrongBundle(bundle.name)
  }
  match layout.selection {
    None => {
      guard selection.entries.is_empty() else { raise UnexpectedSelection }
    }
    Some(rules) => {
      for entry in selection.entries {
        guard valid_selection_values(entry.1) else {
          raise InvalidTargetSelection
        }
        match rules.iter().find_first(rule => rule.key == entry.0) {
          None => raise UnknownTargetChoice(Key(entry.0))
          Some(rule) =>
            for value in entry.1 {
              guard rule.values.contains(value) else {
                raise UnknownTargetChoice(Value(key=entry.0, value~))
              }
            }
        }
      }
      for required in layout.required_keys {
        match selection.get(required) {
          Some(values) if !values.is_empty() => ()
          _ => raise InvalidTargetSelection
        }
      }
      guard layout.selection_valid_at_same_version(selection) else {
        raise InvalidTargetSelection
      }
    }
  }
  { layout, bundle, selection, }
}
