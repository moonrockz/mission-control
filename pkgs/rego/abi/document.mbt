///|
/// The error code of `opa_value_add_path` and `opa_value_remove_path`.
#derive(Eq, Debug)
pub(all) enum DocumentStatus {
  Changed
  WrongType
  WrongPath
}

///|
/// The number that the ABI uses for the status.
pub fn DocumentStatus::to_int(self : DocumentStatus) -> Int32 {
  match self {
    Changed => 0
    WrongType => 2
    WrongPath => 3
  }
}

///|
/// The keys from the root of a document to a value. There is one key or more.
priv struct DocumentPath {
  first : String
  rest : ArrayView[String]
}

///|
/// The path of a value that is an array of strings.
fn DocumentPath::of(value : @value.Value) -> DocumentPath? {
  guard value is Array(parts) else { return None }
  let keys : Array[String] = []
  for part in parts {
    guard part is String(key) else { return None }
    keys.push(key)
  }
  match keys {
    [first, .. rest] => Some({ first, rest, })
    [] => None
  }
}

///|
/// A part of the path is in a value that is not an object.
priv suberror NotAnObject

///|
/// The document with the value at the path. Missing parents are new objects.
fn add_at(
  document : @value.Value,
  path : DocumentPath,
  value : @value.Value,
) -> @value.Value raise NotAnObject {
  guard document is Object(object) else { raise NotAnObject }
  let changed = match path.rest {
    [] => value
    [first, .. rest] =>
      add_at(
        object.get_string(path.first).unwrap_or(@value.Value::object([])),
        { first, rest, },
        value,
      )
  }
  Object(object.insert(String(path.first), changed))
}

///|
/// The document without the key at the path, or the same document when it has no
/// such key.
fn remove_at(document : @value.Value, path : DocumentPath) -> @value.Value {
  guard document is Object(object) else { return document }
  match path.rest {
    [] => Object(object.remove(String(path.first)))
    [first, .. rest] =>
      match object.get_string(path.first) {
        None => document
        Some(child) =>
          Object(
            object.insert(
              String(path.first),
              remove_at(child, { first, rest, }),
            ),
          )
      }
  }
}
