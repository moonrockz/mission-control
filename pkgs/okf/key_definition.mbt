///|
/// A frontmatter key and its allowed values.
#derive(Eq, Debug)
pub(all) struct KeyDefinition {
  key : FieldKey
  /// The allowed values, or empty for any value.
  values : ReadOnlyArray[String]
  description : String
}

///|
pub fn KeyDefinition::KeyDefinition(
  key : FieldKey,
  values~ : ArrayView[String] = [],
  description~ : String = "",
) -> KeyDefinition {
  { key, values: ReadOnlyArray::from_array(values.to_owned()), description, }
}

///|
pub extend KeyDefinition with Eq::{not_equal, equal}

///|
pub extend KeyDefinition with @debug.Debug::{to_repr}
