///|
/// The JSON text of `opa_json_dump`: no spaces, a set as an array, and the JSON
/// text of a key that is not a string as the key.
fn json_text(value : @value.Value) -> String {
  let buf = StringBuilder()
  write_json(buf, value)
  buf.to_string()
}

///|
fn write_json(buf : StringBuilder, value : @value.Value) -> Unit {
  match value {
    Array(items) => write_items(buf, items)
    Set(items) => write_items(buf, items.items())
    Object(object) => {
      buf.write_char('{')
      for index, entry in object.entries() {
        if index > 0 {
          buf.write_char(',')
        }
        let (key, value) = entry
        match key {
          String(_) => write_json(buf, key)
          _ => write_json(buf, String(json_text(key)))
        }
        buf.write_char(':')
        write_json(buf, value)
      }
      buf.write_char('}')
    }
    Null | Bool(_) | Number(_) | String(_) =>
      buf.write_string(value.to_json_string())
  }
}

///|
fn write_items(
  buf : StringBuilder,
  items : ReadOnlyArray[@value.Value],
) -> Unit {
  buf.write_char('[')
  for index, item in items {
    if index > 0 {
      buf.write_char(',')
    }
    write_json(buf, item)
  }
  buf.write_char(']')
}
