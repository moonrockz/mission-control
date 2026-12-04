///|
test "the record of an installed app has its version and its engine" {
  let record : @desktop.AppRecord = {
    version: @contracts.Version::Version("0.6.0"),
    engine: @desktop.InstalledEngine(
      @desktop.EngineId("cef-1"),
      [@desktop.EnginePath("libcef.dll"), @desktop.EnginePath("locales/de.pak")],
      size=300UL,
    ),
  }
  json_inspect(record, content={
    "format": 1,
    "version": "0.6.0",
    "engine": {
      "id": "cef-1",
      "paths": ["libcef.dll", "locales/de.pak"],
      "size": 300,
    },
  })
  assert_eq(@desktop.AppRecord::parse(record.to_json().stringify()), record)
}

///|
/// The text of a record.
fn record(
  format : String,
  version : String,
  id : String,
  path : String,
  size~ : String = "1",
) -> String {
  "{\"format\":\{format},\"version\":\"\{version}\",\"engine\":{\"id\":\"\{id}\",\"paths\":[\{path}],\"size\":\{size}}}"
}

///|
test "a wrong record is an error" {
  ignore(@desktop.AppRecord::parse(record("1", "0.6.0", "cef-1", "\"a\"")))
  for
    text in [
      "",
      "{}",
      record("2", "0.6.0", "cef-1", ""),
      record("1", "0.6", "cef-1", ""),
      record("1", "0.6.0", "", ""),
      record("1", "0.6.0", "cef-1", "1"),
      record("1", "0.6.0", "cef-1", "\"../a\""),
      record("1", "0.6.0", "cef-1", "\"a\"", size="-1"),
      record("1", "0.6.0", "cef-1", "\"a\"", size="1.5"),
      record("1", "0.6.0", "cef-1", "\"a\"", size="\"1\""),
    ] {
    let parsed = Some(@desktop.AppRecord::parse(text)) catch { _ => None }
    assert_eq(parsed, None)
  }
}

///|
test "the path of an engine file stays in the folder of the app" {
  for text in ["a", "a/b c/d.e", "..a/b.."] {
    assert_eq(@desktop.EnginePath(text).to_string(), text)
  }
  for
    text in [
      "", "/a", "a/", "a//b", ".", "a/./b", "..", "a/../../b", "a\\b", "C:a", "a\u{0}",
    ] {
    let path = Some(@desktop.EnginePath(text)) catch { _ => None }
    assert_eq(path, None)
  }
}
