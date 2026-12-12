///|
fn parse_single_char(s : String) -> Char? {
  let mut found : Char? = None
  for ch in s {
    if found is Some(_) {
      return None
    }
    found = Some(ch)
  }
  found
}

///|
fn register_glob_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "glob.match", 3, fn(args, _) {
    guard args[0] is String(pattern) else {
      return Err(
        EvalFailure(name="glob.match", message="operand 1 must be string"),
      )
    }
    // Delimiters:
    // - Null => no delimiters
    // - Empty array => default delimiter ['.']
    // - Non-empty array of single-character strings => those delimiters
    let delims : Array[Char] = match args[1] {
      Null => []
      Array(items) =>
        if items.is_empty() {
          ['.']
        } else {
          let ds : Array[Char] = []
          for it in items {
            guard it is String(ds_str) else {
              return Err(
                EvalFailure(
                  name="glob.match",
                  message="operand 2 elements must be strings",
                ),
              )
            }
            guard parse_single_char(ds_str) is Some(ch) else {
              return Err(
                EvalFailure(
                  name="glob.match",
                  message="delimiter must be a single character",
                ),
              )
            }
            ds.push(ch)
          }
          ds
        }
      _ =>
        return Err(
          EvalFailure(
            name="glob.match",
            message="operand 2 must be array or null",
          ),
        )
    }
    guard args[2] is String(target) else {
      return Err(
        EvalFailure(name="glob.match", message="operand 3 must be string"),
      )
    }
    let compiled = @pattern.GlobPattern::compile(
      pattern,
      delimiters=ReadOnlyArray::from_array(delims),
    ) catch {
      err => return Err(EvalFailure(name="glob.match", message="\{err}"))
    }
    Ok(Some(@value.Value::Bool(compiled.matches(target))))
  })

  add_fn(list, "glob.quote_meta", 1, fn(args, _) {
    guard args[0] is String(s) else {
      return Err(
        EvalFailure(name="glob.quote_meta", message="operand 1 must be string"),
      )
    }
    Ok(Some(@value.Value::String(@pattern.glob_quote_meta(s))))
  })
}
