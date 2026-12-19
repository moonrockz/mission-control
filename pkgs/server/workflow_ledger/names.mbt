// The names in a stored record: the cases of its unions and its labels.
//
// A name that this version does not know is not the same fault as a wrong
// value (`repair-ledger-records` FND-1). A newer version possibly wrote it, so
// the record is possibly good, and nobody may remove it without a question.

///|
/// The fault of a name that is not one of the known ones. The name can also
/// have a damaged letter. Nobody can know this, so each name is possibly one of
/// a newer version. Only an empty text is no name.
fn unknown_name(what : String, name : String) -> LedgerCodecError {
  if name.is_empty() {
    MalformedEnvelope(reason="empty \{what}")
  } else {
    UnknownName(what~, name~)
  }
}

///|
/// Refuses an unknown name in a value that is a label or a union. A value of a
/// different shape passes, because the decoder of the value gives its fault.
fn check_known_name(
  json : Json,
  what : String,
  known : ArrayView[String],
) -> Unit raise LedgerCodecError {
  let name = match json {
    String(name) => name
    Object(fields) if fields.length() == 1 => fields.keys().collect()[0]
    _ => return
  }
  guard known.contains(name) else { raise unknown_name(what, name) }
}

///|
/// Refuses an unknown name in a field. A missing field passes.
fn check_known_field(
  fields : Map[String, Json],
  key : String,
  what : String,
  known : ArrayView[String],
) -> Unit raise LedgerCodecError {
  if fields.get(key) is Some(value) {
    check_known_name(value, what, known)
  }
}

///|
/// Refuses an unknown name in an item of a list. A missing list passes.
fn check_known_items(
  fields : Map[String, Json],
  key : String,
  what : String,
  known : ArrayView[String],
) -> Unit raise LedgerCodecError {
  if fields.get(key) is Some(Array(items)) {
    for item in items {
      check_known_name(item, what, known)
    }
  }
}

///|
/// Reads a union. It looks at the name before the content, because the content
/// of an unknown case can have any shape.
fn expect_known_wrapper(
  json : Json,
  what : String,
  known : ArrayView[String],
) -> (String, Map[String, Json]) raise LedgerCodecError {
  check_known_name(json, what, known)
  expect_single_wrapper(json, what)
}

///|
/// Refuses a version that this program cannot read. Versions start at 1, so a
/// lower number is damage and not a newer version.
fn check_schema_version(
  found : Int32,
  supported : Int32,
) -> Unit raise LedgerCodecError {
  if found > supported {
    raise UnsupportedSchemaVersion(found~, supported~)
  }
  if found < 1 {
    raise MalformedEnvelope(reason="schema_version \{found} is not a version")
  }
}
