///|
/// Strict Rego v1 exclusion manifest: upstream OPA v1.23.0 directories and
/// files that intentionally test Rego v2 preview syntax (`import rego.v2` or
/// `import future.keywords.{and,or,not}`).
let excluded_corpus_dirs : Array[String] = ["logic_operators"]

///|
let excluded_corpus_files : Array[String] = [
  "test-not-body.yaml", "test-not-body-rego-v2.yaml",
]

///|
fn collect_files(
  dir : String,
  suffix : String,
  out : Array[String],
) -> Unit raise {
  let entries = @fs.read_dir(dir).to_owned()
  entries.sort()
  for entry in entries {
    let path = "\{dir}/\{entry}"
    if @fs.is_dir(path) {
      if !excluded_corpus_dirs.contains(entry) {
        collect_files(path, suffix, out)
      }
    } else if entry.has_suffix(suffix) && !excluded_corpus_files.contains(entry) {
      out.push(path)
    }
  }
}

///|
test "OPA v1.23.0 vendored corpus parses cleanly and round-trips verbatim" {
  let yaml_files : Array[String] = []
  collect_files("rego-fixtures/opa-v1", ".yaml", yaml_files)
  assert_true(yaml_files.length() > 1000)

  let mut modules_checked = 0
  let mut queries_checked = 0
  let failures : Array[String] = []

  for i in 0..<yaml_files.length() {
    let file = yaml_files[i]
    let text = @fs.read_file_to_string(file)
    let docs = @yaml.Yaml::load_from_string(text[:]) catch {
      @yaml.YamlError(info~, ..) => {
        failures.push("YAML load failed for \{file}: \{info}")
        continue
      }
    }
    for doc in docs {
      guard doc is @yaml.Yaml::Map(root_map) else { continue }
      guard root_map.get("cases") is Some(@yaml.Yaml::Array(cases)) else {
        continue
      }
      for case_val in cases {
        guard case_val is @yaml.Yaml::Map(c) else { continue }
        let note = match c.get("note") {
          Some(@yaml.Yaml::String(s)) => s
          _ => "unnamed"
        }
        let expects_parse_err = match c.get("want_error_code") {
          Some(@yaml.Yaml::String(code)) => code == "rego_parse_error"
          _ => false
        }
        // Check every module in the test case
        if c.get("modules") is Some(@yaml.Yaml::Array(mods)) {
          for mod_val in mods {
            guard mod_val is @yaml.Yaml::String(src) else { continue }
            modules_checked += 1
            let parsed = @rego.parse_module_cst(src)
            if parsed.to_source() != src {
              failures.push("CST round-trip mismatch in \{file} (\{note})")
            }
            if !expects_parse_err {
              if parsed.has_errors() {
                let first = parsed.diagnostics()[0]
                failures.push(
                  "Module parse error in \{file} (\{note}): \{first}",
                )
              } else {
                let _ = @ast.lower_module(parsed) catch {
                  err => {
                    failures.push(
                      "Module lower error in \{file} (\{note}): \{err}",
                    )
                    continue
                  }
                }
              }
            }
          }
        }
        // Check the query in the test case
        if c.get("query") is Some(@yaml.Yaml::String(qsrc)) && !qsrc.is_empty() {
          queries_checked += 1
          let qparsed = @rego.parse_query_cst(qsrc)
          if qparsed.to_source() != qsrc {
            failures.push("Query CST round-trip mismatch in \{file} (\{note})")
          }
          if !expects_parse_err {
            if qparsed.has_errors() {
              let first = qparsed.diagnostics()[0]
              failures.push("Query parse error in \{file} (\{note}): \{first}")
            } else {
              let _ = @ast.lower_query(qparsed) catch {
                err => {
                  failures.push(
                    "Query lower error in \{file} (\{note}): \{err}",
                  )
                  continue
                }
              }
            }
          }
        }
      }
    }
  }

  assert_true(modules_checked > 500)
  assert_true(queries_checked > 1000)
  if !failures.is_empty() {
    let sample : Array[String] = []
    let limit = if failures.length() < 25 { failures.length() } else { 25 }
    for i in 0..<limit {
      sample.push(failures[i])
    }
    fail(
      "\{failures.length()} corpus failure(s) across \{modules_checked} modules and \{queries_checked} queries:\n" +
      sample.join("\n"),
    )
  }
}

///|
test "oracle-verified negative Rego v1 syntax fixtures fail parsing and round-trip verbatim" {
  let neg_files : Array[String] = []
  collect_files("rego-fixtures/negative", ".rego", neg_files)
  assert_true(neg_files.length() >= 10)
  for file in neg_files {
    let src = @fs.read_file_to_string(file)
    let parsed = @rego.parse_module_cst(src)
    assert_eq(parsed.to_source(), src, msg=file)
    assert_true(parsed.has_errors(), msg="expected parse error for \{file}")
    let mut lower_failed = false
    try {
      let _ = @ast.lower_module(parsed)
    } catch {
      @ast.SyntaxErrors(_) => lower_failed = true
      _ => fail("expected SyntaxErrors for \{file}")
    }
    assert_true(lower_failed, msg=file)
  }
}
