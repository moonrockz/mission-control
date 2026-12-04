///|
fn rego_text(text : String) -> String? {
  parse_value(text).map(value => value.format_rego())
}

///|
test "a value text has JSON, sets and keys of each type" {
  let cases = [
    (" {\"a\": [1, null, true]} ", "{\"a\": [1, null, true]}"),
    ("{1, \"a\"}", "{1, \"a\"}"),
    ("{ 1 , 1 }", "{1}"),
    ("set()", "set()"),
    ("[set(), {}, []]", "[set(), {}, []]"),
    ("{[1]: {2}, {3}: set()}", "{[1]: {2}, {3}: set()}"),
    ("{\"a\": 1, \"a\": 2}", "{\"a\": 2}"),
    ("\"\\\"\\\\\\u00e9\\ud83d\\ude00é😀\"", "\"\\\"\\\\é😀é😀\""),
    ("-1.50e2", "-150"),
  ]
  for item in cases {
    assert_eq(rego_text(item.0), Some(item.1), msg=item.0)
  }
}

///|
test "other texts have no value" {
  let cases = [
    "", " ", "x", "f(1)", "# a\n1", "`raw`", "1 2", "[1,]", "{1,}", "{\"a\":1,}",
    "{\"a\":1, 2}", "{1, \"a\":2}", "[1", "{1", "{\"a\":", "\"a", "\"a\\", "set(1)",
    "set", "{,}", "[,1]", ".5", "01", "+1", "nul", "tru e", "\u{feff}1", "1\u{0}",
    "\"\n\"",
  ]
  for text in cases {
    assert_eq(rego_text(text), None, msg=text)
  }
}

///|
test "the JSON text has no spaces, and each key is a string" {
  let cases = [
    ("{\"b\", \"a\"}", "[\"a\",\"b\"]"),
    ("{[1, 2]: 3}", "{\"[1,2]\":3}"),
    ("{{\"a\"}: 1}", "{\"[\\\"a\\\"]\":1}"),
    ("{1: null, true: 2, null: 3}", "{\"null\":3,\"true\":2,\"1\":null}"),
    ("[1.0, 1e3, -0]", "[1,1000,0]"),
    ("\"a😀b\\n\"", "\"a😀b\\n\""),
    ("set()", "[]"),
  ]
  for item in cases {
    guard parse_value(item.0) is Some(value) else { fail(item.0) }
    assert_eq(json_text(value), item.1)
  }
}

///|
fn path_text(text : String) -> Array[String]? {
  guard parse_value(text) is Some(value) else { return None }
  DocumentPath::of(value).map(path => [path.first, ..path.rest])
}

///|
test "a document path is an array of strings with one part or more" {
  assert_eq(path_text("[\"a\"]"), Some(["a"]))
  assert_eq(path_text("[\"a\", \"\"]"), Some(["a", ""]))
  for text in ["[]", "\"a\"", "[1, \"b\"]", "[\"a\", 1]", "{\"a\"}", "{}"] {
    assert_eq(path_text(text), None, msg=text)
  }
}
