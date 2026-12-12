///|
fn register_regex_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "regex.is_valid", 1, fn(args, _) {
    match args[0] {
      String(pat) => {
        let valid = try {
          let _ = @pattern.RegexPattern::compile(pat)
          true
        } catch {
          _ => false
        }
        Ok(Some(@value.Value::Bool(valid)))
      }
      _ => Ok(Some(@value.Value::Bool(false)))
    }
  })

  add_fn(list, "regex.match", 2, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.match", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.match", message="operand 2 must be string"),
      )
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err => return Err(EvalFailure(name="regex.match", message="\{err}"))
    }
    Ok(Some(@value.Value::Bool(compiled.is_match(val))))
  })

  add_fn(list, "regex.find_n", 3, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 2 must be string"),
      )
    }
    guard args[2] is Number(n_dec) && n_dec.to_int() is Some(limit) else {
      return Err(
        EvalFailure(name="regex.find_n", message="operand 3 must be integer"),
      )
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err => return Err(EvalFailure(name="regex.find_n", message="\{err}"))
    }
    let matches = compiled.find_n(val, limit)
    let out : Array[@value.Value] = []
    for item in matches {
      out.push(@value.Value::String(item))
    }
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.find_all_string_submatch_n", 3, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 2 must be string",
        ),
      )
    }
    guard args[2] is Number(n_dec) && n_dec.to_int() is Some(limit) else {
      return Err(
        EvalFailure(
          name="regex.find_all_string_submatch_n",
          message="operand 3 must be integer",
        ),
      )
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err =>
        return Err(
          EvalFailure(name="regex.find_all_string_submatch_n", message="\{err}"),
        )
    }
    let matches = compiled.find_all_submatch_n(val, limit)
    let out : Array[@value.Value] = []
    for row in matches {
      let vals : Array[@value.Value] = []
      for item in row {
        vals.push(@value.Value::String(item))
      }
      out.push(@value.Value::array(vals))
    }
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.replace", 3, fn(args, _) {
    guard args[0] is String(val) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(pat) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 2 must be string"),
      )
    }
    guard args[2] is String(repl) else {
      return Err(
        EvalFailure(name="regex.replace", message="operand 3 must be string"),
      )
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err => return Err(EvalFailure(name="regex.replace", message="\{err}"))
    }
    Ok(Some(@value.Value::String(compiled.replace_all(val, repl))))
  })

  add_fn(list, "regex.split", 2, fn(args, _) {
    guard args[0] is String(pat) else {
      return Err(
        EvalFailure(name="regex.split", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(name="regex.split", message="operand 2 must be string"),
      )
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err => return Err(EvalFailure(name="regex.split", message="\{err}"))
    }
    let parts = compiled.split(val)
    let out : Array[@value.Value] = []
    for part in parts {
      out.push(@value.Value::String(part))
    }
    Ok(Some(@value.Value::array(out)))
  })

  add_fn(list, "regex.template_match", 4, fn(args, _) {
    guard args[0] is String(tmpl) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(val) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 2 must be string",
        ),
      )
    }
    guard args[2] is String(d_start) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 3 must be string",
        ),
      )
    }
    guard args[3] is String(d_end) else {
      return Err(
        EvalFailure(
          name="regex.template_match",
          message="operand 4 must be string",
        ),
      )
    }
    let pat = @pattern.regex_template_to_pattern(tmpl, d_start, d_end) catch {
      err =>
        return Err(EvalFailure(name="regex.template_match", message="\{err}"))
    }
    let compiled = @pattern.RegexPattern::compile(pat) catch {
      err =>
        return Err(EvalFailure(name="regex.template_match", message="\{err}"))
    }
    Ok(Some(@value.Value::Bool(compiled.is_match_at_start(val))))
  })

  add_fn(list, "regex.globs_match", 2, fn(args, _) {
    guard args[0] is String(p1) else {
      return Err(
        EvalFailure(
          name="regex.globs_match",
          message="operand 1 must be string",
        ),
      )
    }
    guard args[1] is String(p2) else {
      return Err(
        EvalFailure(
          name="regex.globs_match",
          message="operand 2 must be string",
        ),
      )
    }
    let re1 = @pattern.RegexPattern::compile(p1, reject_bare_rbracket=true) catch {
      err => return Err(EvalFailure(name="regex.globs_match", message="\{err}"))
    }
    let re2 = @pattern.RegexPattern::compile(p2, reject_bare_rbracket=true) catch {
      err => return Err(EvalFailure(name="regex.globs_match", message="\{err}"))
    }
    Ok(Some(@value.Value::Bool(re1.intersects(re2))))
  })
}
