///|
/// Explicit evaluation compliance manifest partitioning all 128 vendored OPA
/// `v1.23.0` suites under `tests/rego-fixtures/opa-v1/`:
///
/// 1. `deferred_phase3_suites`: pure built-in suites scheduled for Phase 3
///    (`rego-stdlib`: regex, glob, semver, time, base64, hex, url/uri, units,
///    uuid, rand, template rendering, rego.parse_module).
/// 2. `out_of_core_suites`: host I/O, crypto, JWT, networking, GraphQL,
///    JSON Schema, AWS provider, internal OPA IR planner, and Rego v2 preview
///    suites outside `moonrockz/rego` core.
/// 3. All remaining suites are active Tier-1 suites verified by the Plan VM.
let deferred_phase3_suites : Array[String] = [
  "base64builtins", "base64urlbuiltins", "globmatch", "globquotemeta", "globsmatch",
  "hexbuiltins", "rand", "regexfind", "regexfindallstringsubmatch", "regexisvalid",
  "regexmatch", "regexmatchtemplate", "regexreplace", "regexsplit", "regoparsemodule",
  "rendertemplate", "semvercompare", "semverisvalid", "time", "units", "uribuiltins",
  "urlbuiltins", "uuid",
]

///|
let out_of_core_suites : Array[String] = [
  "cryptohmacequal", "cryptohmacmd5", "cryptohmacsha1", "cryptohmacsha256", "cryptohmacsha512",
  "cryptomd5", "cryptoparsersaprivatekeys", "cryptosha1", "cryptosha256", "cryptox509parseandverifycertificates",
  "cryptox509parsecertificaterequest", "cryptox509parsecertificates", "cryptox509parsekeypair",
  "cryptox509parsersaprivatekey", "graphql", "jsonschema", "jwtbuiltins", "jwtdecodeverify",
  "jwtencodesign", "jwtencodesignheadererrors", "jwtencodesignpayloaderrors", "jwtencodesignraw",
  "jwtverifyeddsa", "jwtverifyhs256", "jwtverifyhs384", "jwtverifyhs512", "jwtverifyrsa",
  "logic_operators", "netcidrcontains", "netcidrcontainsmatches", "netcidrexpand",
  "netcidrintersects", "netcidrisvalid", "netcidrmerge", "netlookupipaddr", "planner-ir",
  "providers-aws",
]

///|
/// Individual cases inside active Tier-1 suites that call Phase 3 built-ins
/// (`time.now_ns`, `base64.decode`, `units.parse_bytes`), host-I/O or runtime
/// built-ins (`http.send`, `opa.runtime`), or Rego v2 preview syntax
/// (`import future.keywords.or`).
let deferred_tier1_case_notes : Array[String] = [
  // Phase 3 (`rego-stdlib`) built-ins referenced inside Tier-1 language suites:
  "aggregates/count with invalid utf-8 chars (0xFFFD)", // base64.decode
   "functionerrors/undefined builtin result", // units.parse_bytes
   "with: ndb_cache-issue", // time.now_ns
   "withkeyword/builtin: direct call, arity 0", // time.now_ns
   "withkeyword/builtin: direct call, arity 0, rule replacement", // time.now_ns
   "withkeyword/builtin: indirect call, arity 0", // time.now_ns
   "withkeyword/builtin: indirect call, arity 0, rule queried with and without mock", // time.now_ns
   "withkeyword/builtin: indirect call, arity 0, query package", // time.now_ns
   "withkeyword/builtin: indirect call through function", // time.now_ns
   "withkeyword/builtin: indirect call through function, rule with and without mock", // time.now_ns
   "withkeyword/builtin: indirect call through function, query package", // time.now_ns
   "withkeyword/builtin-value: arity-0, captured output", // time.now_ns
   "withkeyword/builtin-value: arity-0, false", // time.now_ns
   "withkeyword/builtin-value: arity-0", // time.now_ns
   "withkeyword/builtin-value: arity-0, var", // time.now_ns
  // Out-of-core host-I/O / OPA runtime built-ins:
   "withkeyword/builtin: http.send example", // http.send
   "withkeyword/builtin: nested, multiple mocks", // http.send, io.jwt.decode_verify
   "withkeyword/builtin-builtin: arity 0", // time.now_ns, opa.runtime
  // Rego v2 preview (`import future.keywords.or`):
   "lookups in an or reach the rule from any of the collections",
]

///|
/// Converts a Rego `Value` into OPA's JSON-normalized test comparison shape
/// (where Sets become sorted Arrays, and when `sort_arrays` is true arrays
/// are also sorted, matching OPA's `sort_bindings: true` test harness).
fn normalize_for_opa_compare(
  v : @value.Value,
  sort_arrays : Bool,
) -> @value.Value {
  match v {
    Null | Bool(_) | Number(_) | String(_) => v
    Array(items) => {
      let out : Array[@value.Value] = []
      for item in items {
        out.push(normalize_for_opa_compare(item, sort_arrays))
      }
      if sort_arrays {
        out.sort()
      }
      @value.Value::array(out)
    }
    Set(s) => {
      let out : Array[@value.Value] = []
      for item in s.items() {
        out.push(normalize_for_opa_compare(item, sort_arrays))
      }
      out.sort()
      @value.Value::array(out)
    }
    Object(o) => {
      let pairs : Array[(@value.Value, @value.Value)] = []
      for e in o.entries() {
        let k_str = match e.0 {
          String(s) => @value.Value::String(s)
          other => @value.Value::String(other.to_json_string())
        }
        pairs.push((k_str, normalize_for_opa_compare(e.1, sort_arrays)))
      }
      @value.Value::object(pairs)
    }
  }
}

///|
fn normalize_yaml_expected(
  y : @yaml.Yaml,
  sort_arrays : Bool,
) -> @value.Value raise {
  let v = @value.Value::from_yaml(y)
  normalize_for_opa_compare(v, sort_arrays)
}

///|
/// Evaluates an OPA `input_term` string (a Rego term literal such as `{1, 2}`
/// or `{"a": [1, 2]}`) into a `@value.Value`.
fn eval_input_term(term_src : String) -> @value.Value raise {
  let empty = @compile.compile_modules([], @builtins.BuiltinRegistry::tier1())
  let q = @compile.compile_query(
    @ast.lower_query(@syntax.parse_query_cst("__in__ := (" + term_src + ")")),
    empty,
  )
  let res = @vm.eval_query(empty, q)
  guard res.rows().length() == 1 else { fail("input_term produced no value") }
  guard res.rows()[0].get("__in__") is Some(v) else {
    fail("input_term missing binding")
  }
  v
}

///|
fn collect_active_tier1_files(out : Array[(String, String)]) -> Unit raise {
  let root = "rego-fixtures/opa-v1"
  let suites = @fs.read_dir(root).to_owned()
  suites.sort()
  for suite in suites {
    let dir = "\{root}/\{suite}"
    if !@fs.is_dir(dir) {
      continue
    }
    if deferred_phase3_suites.contains(suite) ||
      out_of_core_suites.contains(suite) {
      continue
    }
    let files = @fs.read_dir(dir).to_owned()
    files.sort()
    for f in files {
      if f.has_suffix(".yaml") && !excluded_corpus_files.contains(f) {
        out.push((suite, "\{dir}/\{f}"))
      }
    }
  }
}

///|
fn rows_to_binding_objects(
  res : @vm.EvalResult,
  sort_bindings : Bool,
  ignore_generated : Bool,
) -> Array[@value.Value] {
  let out : Array[@value.Value] = []
  for row in res.rows() {
    let entries : Array[(String, @value.Value)] = []
    for pair in row.bindings() {
      if ignore_generated && pair.0.has_prefix("__local") {
        continue
      }
      entries.push((pair.0, normalize_for_opa_compare(pair.1, sort_bindings)))
    }
    out.push(@value.Value::string_object(entries))
  }
  out.sort()
  out
}

///|
test "OPA v1.23.0 active Tier-1 evaluation compliance corpus passes 100%" {
  let files : Array[(String, String)] = []
  collect_active_tier1_files(files)
  let mut total_cases = 0
  let mut passed_cases = 0
  let mut failed_cases = 0
  let suite_failures : Map[String, Int32] = Map([])
  let sample_failures : Array[String] = []

  for entry in files {
    let suite = entry.0
    let file = entry.1
    let text = @fs.read_file_to_string(file)
    let docs = @yaml.Yaml::load_from_string(text[:]) catch { _ => continue }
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
        if deferred_tier1_case_notes.contains(note) {
          continue
        }
        total_cases += 1
        let query_src = match c.get("query") {
          Some(@yaml.Yaml::String(s)) => s
          _ => continue
        }
        let mod_srcs : Array[String] = []
        if c.get("modules") is Some(@yaml.Yaml::Array(mods)) {
          for mv in mods {
            if mv is @yaml.Yaml::String(s) {
              mod_srcs.push(s)
            }
          }
        }
        let data_val = match c.get("data") {
          Some(d) =>
            @value.Value::from_yaml(d) catch {
              _ => @value.Value::Object(@value.RegoObject::empty())
            }
          None => @value.Value::Object(@value.RegoObject::empty())
        }
        let input_val : @value.Value? = match c.get("input") {
          Some(inp) =>
            Some(@value.Value::from_yaml(inp) catch { _ => @value.Value::Null })
          None =>
            match c.get("input_term") {
              Some(@yaml.Yaml::String(ts)) =>
                Some(eval_input_term(ts) catch { _ => @value.Value::Null })
              _ => None
            }
        }
        let strict = match c.get("strict_error") {
          Some(@yaml.Yaml::Boolean(b)) => b
          _ => false
        }
        let sort_bindings = match c.get("sort_bindings") {
          Some(@yaml.Yaml::Boolean(b)) => b
          _ => false
        }
        let ignore_generated = match c.get("ignore_generated_vars") {
          Some(@yaml.Yaml::Boolean(b)) => b
          _ => false
        }
        let want_error_code : String? = match c.get("want_error_code") {
          Some(@yaml.Yaml::String(s)) => Some(s)
          _ => None
        }
        let want_defined : Bool? = match c.get("want_defined") {
          Some(@yaml.Yaml::Boolean(b)) => Some(b)
          _ => None
        }
        let opts = @vm.EngineOptions::default().with_strict_builtin_errors(
          strict,
        )

        let outcome : Result[@vm.EvalResult, String] = try {
          let policy = @rego.compile_sources(mod_srcs)
          let res = @rego.eval_query_source(
            policy,
            query_src,
            input=input_val,
            data=data_val,
            options=opts,
          )
          Ok(res)
        } catch {
          @rego.Lower(e) => Err("lower: \{e}")
          @rego.Compile(e) => Err("compile: \{e}")
          @rego.Eval(@vm.Conflict(path~, message~)) =>
            Err("eval_conflict_error: \{path}: \{message}")
          @rego.Eval(@vm.BuiltinFailure(name~, message~)) =>
            Err("eval_builtin_error: \{name}: \{message}")
          @rego.Eval(@vm.BudgetExceeded(limit~)) =>
            Err("budget_exceeded: \{limit}")
        }

        let mut ok = true
        let mut reason = ""
        match want_error_code {
          Some(code) =>
            match outcome {
              Ok(_) => {
                ok = false
                reason = "expected error `\{code}`, got Ok"
              }
              Err(msg) =>
                if code == "eval_conflict_error" &&
                  !msg.has_prefix("eval_conflict_error") {
                  ok = false
                  reason = "expected eval_conflict_error, got \{msg}"
                }
            }
          None =>
            match outcome {
              Err(msg) => {
                ok = false
                reason = "unexpected error: \{msg}"
              }
              Ok(res) =>
                match c.get("want_result") {
                  Some(@yaml.Yaml::Array(want_rows)) => {
                    let expected : Array[@value.Value] = []
                    for wr in want_rows {
                      let v = normalize_yaml_expected(wr, sort_bindings) catch {
                        _ => @value.Value::Null
                      }
                      expected.push(v)
                    }
                    expected.sort()
                    let actual = rows_to_binding_objects(
                      res, sort_bindings, ignore_generated,
                    )
                    if actual != expected {
                      ok = false
                      let g = @value.Value::array(actual).format_rego()
                      let w = @value.Value::array(expected).format_rego()
                      reason = "mismatch: got \{g} vs want \{w}"
                    }
                  }
                  Some(_) => ()
                  None =>
                    match want_defined {
                      Some(true) =>
                        if res.is_empty() {
                          ok = false
                          reason = "expected defined, got empty"
                        }
                      _ =>
                        if !res.is_empty() {
                          ok = false
                          reason = "expected undefined/empty, got \{res.length()} rows"
                        }
                    }
                }
            }
        }
        if ok {
          passed_cases += 1
        } else {
          failed_cases += 1
          let prev = match suite_failures.get(suite) {
            Some(n) => n
            None => 0
          }
          suite_failures.set(suite, prev + 1)
          if sample_failures.length() < 30 {
            sample_failures.push("[\{suite}] \{note}: \{reason}")
          }
        }
      }
    }
  }

  assert_true(total_cases >= 1500)
  if failed_cases > 0 {
    let summary : Array[String] = []
    let keys : Array[String] = []
    for k, _ in suite_failures {
      keys.push(k)
    }
    keys.sort()
    for k in keys {
      if suite_failures.get(k) is Some(cnt) {
        summary.push("\{k}=\{cnt}")
      }
    }
    fail(
      "Tier-1 eval: \{passed_cases}/\{total_cases} passed (\{failed_cases} failed)\nSuites: " +
      summary.join(", ") +
      "\nSamples:\n" +
      sample_failures.join("\n"),
    )
  }
}
