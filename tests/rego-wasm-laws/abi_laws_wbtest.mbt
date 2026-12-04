///|
/// A module with the policy of the laws and one entrypoint.
fn law_session(entrypoint : String) -> @host.Session raise {
  @host.Session(
    @policy.ModuleDefinition(sources=[law_policy], entrypoints=[
      @policy.Entrypoint(entrypoint),
    ]),
  )
}

///|
fn load(session : @host.Session, value : @value.Value) -> @abi.Address raise {
  session.load_value(@utf8.encode(value.format_rego()))
}

///|
/// What the module must know about the values that the host loaded.
priv struct Loaded {
  /// The address and the Rego text of each value, in the order of the addresses.
  mut values : Array[(@abi.Address, String)]
  /// Each address that had a value at some time.
  seen : Array[@abi.Address]
}

///|
test "law: the module has the values of a simple model after each operation" {
  @expect.for_all(count=80, max_size=60, max_shrinks=80, seed=20261203, (
    choices : Choices,
  ) => {
    let chooser = choices.chooser()
    let session = law_session("demo/echo")
    let start = session.heap()
    let model : Loaded = { values: [], seen: [], }
    for _ in 0..<(chooser.below(16) + 1) {
      match chooser.below(5) {
        0 | 1 => {
          let value = chooser.value(depth=1)
          let address = load(session, value)
          model.values.push((address, value.format_rego()))
          model.seen.push(address)
        }
        2 => session.malloc(chooser.below(40).reinterpret_as_uint()) |> ignore
        3 => {
          let index = chooser.below(model.seen.length() + 1)
          let mark = if index == 0 { start } else { model.seen[index - 1] }
          session.reset(mark)
          model.values = model.values.filter(entry => entry.0 < mark)
        }
        _ =>
          if !model.seen.is_empty() {
            let freed = model.seen[chooser.below(model.seen.length())]
            session.free(freed)
            model.values = model.values.filter(entry => entry.0 != freed)
          }
      }
    }
    // A dump takes memory, so compare after the last operation only.
    let heap = session.heap()
    @expect.expect_all(s => {
      for address in model.seen {
        let expected = model.values
          .iter()
          .find_first(entry => entry.0 == address)
          .map(entry => entry.1)
        let actual = try session.rego(address) catch {
          @host.HostAbort(_) => None
          error => raise error
        } noraise {
          text => Some(text)
        }
        s.expect(actual).to_equal(expected)
        session.reset(heap)
      }
    })
  })
}

///|
test "law: each value is equal after a dump and a parse" {
  let session = law_session("demo/echo")
  let heap = session.heap()
  @expect.for_all(count=200, max_size=30, max_shrinks=80, seed=20261204, (
    choices : Choices,
  ) => {
    session.reset(heap)
    let value = choices.chooser().value()
    let json = choices.chooser().json()
    let from_rego = load(session, value)
    let from_json = session.load_json(json.to_json_string())
    let again = session.load_value(@utf8.encode(session.rego(from_rego)))
    let json_again = session.load_json(session.json(from_json))
    @expect.expect_all(s => {
      s.expect(from_rego.is_null()).to_equal(false)
      s.expect(from_json.is_null()).to_equal(false)
      s.expect(session.rego(again)).to_equal(value.format_rego())
      s.expect(session.rego(json_again)).to_equal(json.format_rego())
      // The parser of the module and the parser of the engine agree on JSON.
      s.expect(session.rego(load(session, json))).to_equal(json.format_rego())
      s
      .expect(@value.Value::from_json_string(session.json(from_json)))
      .to_equal(json)
    })
  })
}

///|
test "law: the module gives the result of the prepared policy for both calls" {
  @expect.for_all(count=100, max_size=24, max_shrinks=60, seed=20261205, (
    choices : Choices,
  ) => {
    let chooser = choices.chooser()
    let path = law_paths[chooser.below(law_paths.length())]
    let input = if chooser.below(4) == 0 { None } else { Some(chooser.json()) }
    let data = chooser.json_object()
    let prepared = @policy.ModuleDefinition(sources=[law_policy], entrypoints=[
      @policy.Entrypoint(path),
    ]).prepare(_ => _ => None)
    guard prepared.entrypoint_at(0) is Some(id) else { fail("no ID 0") }
    let expected = try prepared.evaluate(id, input?, data~) catch {
      error => Err("\{error}")
    } noraise {
      None => Ok("set()")
      Some(value) => Ok("{{\"result\": \{value.format_rego()}}}")
    }
    let session = law_session(path)
    let data = session.load_json(@value.Value::Object(data).to_json_string())
    let heap = session.heap()
    let outcome = (action : () -> String raise) => {
      try action() catch {
        @host.HostAbort(message) => Err(message)
        error => raise error
      } noraise {
        text => Ok(text)
      }
    }
    let with_context = () => {
      outcome(() => {
        session.reset(heap)
        let context = session.new_context()
        let input = match input {
          None => @abi.Address::null()
          Some(input) => session.load_json(input.to_json_string())
        }
        session.set_context(context, input~, data~, entrypoint=0)
        session.eval(context) |> ignore
        session.rego(session.result(context))
      })
    }
    let with_one_call = () => {
      outcome(() => {
        session.opa_eval(
          0,
          data,
          heap,
          input?=input.map(input => @utf8.encode(input.to_json_string())),
          format=1,
        )
      })
    }
    // Both calls use the same memory, so each one runs over the other one.
    let expected = expected.map_err(message => ascii_message(message))
    @expect.expect_all(s => {
      for _ in 0..<2 {
        s.expect(with_context()).to_equal(expected)
        s.expect(with_one_call()).to_equal(expected)
      }
    })
  })
}

///|
/// The message as the module writes it for a host.
fn ascii_message(message : String) -> String {
  let buf = StringBuilder()
  for char in message {
    if char is ('\u{20}'..<='\u{7e}') {
      buf.write_char(char)
    } else {
      buf.write_string("\\u{\{char.to_int().to_string(radix=16)}}")
    }
  }
  let text = buf.to_string()
  if text.length() > 1000 {
    text[:1000].to_owned()
  } else {
    text
  }
}

///|
test "law: an add and a remove of a new key give the same document" {
  @expect.for_all(count=120, max_size=24, max_shrinks=60, seed=20261206, (
    choices : Choices,
  ) => {
    let chooser = choices.chooser()
    let session = law_session("demo/echo")
    let document = chooser.json_object()
    let value = chooser.value()
    // No generated key starts with `new`.
    let key = "new\{chooser.string()}"
    let parents = document
      .entries()
      .iter()
      .filter_map(entry => {
        if entry is (String(name), Object(_)) {
          Some(name)
        } else {
          None
        }
      })
      .collect()
    let path = if parents.is_empty() || chooser.below(2) == 0 {
      [key]
    } else {
      [parents[chooser.below(parents.length())], key]
    }
    let address = load(session, Object(document))
    let path = load(
      session,
      @value.Value::array(path.map(part => @value.Value::String(part))),
    )
    let before = session.rego(address)
    @expect.expect_all(s => {
      s
      .expect(session.add_path(address, path, load(session, value)))
      .to_equal(0)
      s.expect(session.rego(address) == before).to_equal(false)
      s.expect(session.remove_path(address, path)).to_equal(0)
      s.expect(session.rego(address)).to_equal(before)
    })
  })
}
