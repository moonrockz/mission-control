// The steps of the scenarios of the capability `resource/extensions`.

///|
/// The state of one scenario.
priv struct ContractWorld {
  /// The name of each scenario that the runner started, for the whole run.
  ran : Array[String]
  /// The result of the making of an extension name: `accepted NAME` or
  /// `refused RULE`.
  mut name_outcome : String?
  /// The result of the making of each export name: the name, or
  /// `refused RULE`.
  export_outcomes : Array[String]
  /// The result of the making of the limits of a reply: `accepted`, or
  /// `refused LIMIT VALUE`.
  mut limits_outcome : String?
  /// The call ports of the scenario, and the error of a call of each port.
  ports : Array[ScriptedPort]
  call_errors : Array[@extension.ExtensionCallError?]
  /// The message that a guest reported, before the cut.
  mut reported_message : String
  mut outline_call : OutlineCall?
  /// The text of the resource, the limits of the reader, and the result of a
  /// read of a reply.
  mut text : String
  mut limits : @extension.ReplyLimits
  mut reply_bytes : Int32
  mut read : ReadResult?
  /// The requests that a caller wrote.
  requests : Array[Bytes]
  /// The set of extensions, the questions that its source got for each name,
  /// and the answers that a caller got.
  mut set : @extension.ExtensionSet
  questions : Map[String, Int32]
  answers : Array[String]
}

///|
fn ContractWorld::ContractWorld(ran : Array[String]) -> ContractWorld {
  {
    ran,
    name_outcome: None,
    export_outcomes: [],
    limits_outcome: None,
    ports: [],
    call_errors: [],
    reported_message: "",
    outline_call: None,
    text: example_text,
    limits: @extension.ReplyLimits::default(),
    reply_bytes: 0,
    read: None,
    requests: [],
    set: @extension.ExtensionSet::empty(),
    questions: Map([]),
    answers: [],
  }
}

///|
fn name_rule_text(rule : @extension.ExtensionNameRule) -> String {
  match rule {
    Empty => "Empty"
    TooLong => "TooLong"
    InvalidCharacter => "InvalidCharacter"
    FirstNotLetter => "FirstNotLetter"
    LastIsHyphen => "LastIsHyphen"
    AdjacentHyphens => "AdjacentHyphens"
  }
}

///|
fn ContractWorld::make_name(self : ContractWorld, text : String) -> Unit {
  self.name_outcome = Some(
    try @extension.ExtensionName(text) catch {
      InvalidExtensionName(input~, rule~) =>
        // The error names the text.
        if input == text {
          "refused \{name_rule_text(rule)}"
        } else {
          "refused with a different text: \{input}"
        }
    } noraise {
      name => "accepted \{name}"
    },
  )
}

///|
fn ContractWorld::the_port(self : ContractWorld) -> ScriptedPort raise {
  guard self.ports.get(0) is Some(port) else {
    fail("the scenario has no call port")
  }
  port
}

///|
fn ContractWorld::the_call_error(
  self : ContractWorld,
) -> @extension.ExtensionCallError raise {
  guard self.call_errors.get(0) is Some(Some(error)) else {
    fail("the call of the port gave no call error")
  }
  error
}

///|
fn ContractWorld::the_outline(self : ContractWorld) -> @view.Outline raise {
  match self.read {
    Some(Read(outline)) => outline
    Some(Refused(error)) => fail("the library refused the reply: \{error}")
    None => fail("the scenario read no reply")
  }
}

///|
fn ContractWorld::read_text(self : ContractWorld, reply : String) -> Unit {
  self.read_bytes(@utf8.encode(reply))
}

///|
fn ContractWorld::read_bytes(self : ContractWorld, reply : Bytes) -> Unit {
  self.reply_bytes = reply.length()
  self.read = Some(read_reply(reply, self.text, self.limits))
}

///|
fn ContractWorld::write_request(self : ContractWorld) -> Unit {
  self.requests.push(
    @extension.outline_request(
      team_notes_media_type(),
      @text.DocumentText::of_document_text(self.text),
    ),
  )
}

///|
fn ContractWorld::ask(self : ContractWorld, name : String) -> Unit raise {
  self.answers.push(state_text(self.set.get(extension_name(name))))
}

///|
/// A source that counts the questions about each name and has the two names
/// as unavailable.
fn ContractWorld::counting_set(
  self : ContractWorld,
  first : String,
  second : String,
) -> @extension.ExtensionSet {
  @extension.ExtensionSet(name => {
    let text = name.as_str()
    self.questions[text] = self.questions.get(text).unwrap_or(0) + 1
    if text == first || text == second {
      Some(Unavailable(LoadFailed(@extension.GuestMessage("no memory"))))
    } else {
      None
    }
  })
}

///|
fn configure_name_steps(world : ContractWorld, setup : @moonspec.Setup) -> Unit {
  setup.when1("a caller makes an extension name from the text {string}", (
    text : String,
  ) => world.make_name(text))
  setup.when1("a caller makes an extension name from a text of {int} letters", (
    count : Int32,
  ) => world.make_name(repeat("a", count)))
  setup.then1("the library accepts the text and writes the name as {string}", (
    name : String,
  ) => @expect.expect(world.name_outcome).to_equal(Some("accepted \{name}")))
  setup.then1(
    "the library raises a typed error with the rule {string} that names the text",
    (rule : String) => {
      @expect.expect(world.name_outcome).to_equal(Some("refused \{rule}"))
    },
  )
  setup.when2(
    "a caller makes the export name of the function {string} and the version {int}",
    (function : String, version : Int32) => {
      world.export_outcomes.push(
        try @extension.ExportName(function~, version~) catch {
          InvalidExportName(rule~, ..) =>
            "refused " +
            (match rule {
              EmptyFunction => "EmptyFunction"
              FunctionTooLong => "FunctionTooLong"
              InvalidCharacter => "InvalidCharacter"
              FirstNotLetter => "FirstNotLetter"
              VersionBelowOne => "VersionBelowOne"
            })
        } noraise {
          name => name.as_str()
        },
      )
    },
  )
  setup.then3(
    "the results for the export names are {string}, {string} and {string}",
    (first : String, second : String, third : String) => {
      @expect.expect(world.export_outcomes).to_equal([first, second, third])
    },
  )
  setup.when1("a caller makes the limits of a reply with {int} parts", (
    parts : Int32,
  ) => {
    world.limits_outcome = Some(
      try @extension.ReplyLimits(parts~) catch {
        InvalidReplyLimit(limit~, value~) =>
          "refused " +
          (match limit {
            Bytes => "Bytes"
            Parts => "Parts"
            Depth => "Depth"
          }) +
          " \{value}"
      } noraise {
        _ => "accepted"
      },
    )
  })
  setup.then2(
    "the library raises a typed error that names the limit {string} and the value {int}",
    (limit : String, value : Int32) => {
      @expect.expect(world.limits_outcome).to_equal(
        Some("refused \{limit} \{value}"),
      )
    },
  )
}

///|
fn configure_port_steps(world : ContractWorld, setup : @moonspec.Setup) -> Unit {
  setup.given0(
    "a call port in the test module that gives the reply of the example for each request",
    () => {
      world.ports.push(
        ScriptedPort::for_outline(Ok(@utf8.encode(example_reply))),
      )
    },
  )
  setup.given1("a call port whose guest reports the error {string}", (
    message : String,
  ) => {
    world.reported_message = message
    world.ports.push(
      ScriptedPort::for_outline(Err(Guest(@extension.GuestMessage(message)))),
    )
  })
  setup.given1(
    "a call port whose guest asks for {string}, and the host does not give it",
    (request : String) => {
      world.ports.push(
        ScriptedPort::for_outline(Err(Denied(@extension.GuestMessage(request)))),
      )
    },
  )
  setup.given1("a call port that reaches the limit of {string}", (
    limit : String,
  ) => {
    let error : @extension.ExtensionCallError = match limit {
      "instructions" => InstructionLimit
      "time" => TimeLimit
      "the memory of the guest" => MemoryLimit(GuestMemory)
      "the memory of the transfer" => MemoryLimit(TransferMemory)
      _ => fail("the scenario names a limit that the contract does not have")
    }
    world.ports.push(ScriptedPort::for_outline(Err(error)))
  })
  setup.given1(
    "a call port whose guest reports an error with a message of {int} letters",
    (count : Int32) => {
      world.reported_message = repeat("a", count)
      world.ports.push(
        ScriptedPort::for_outline(
          Err(Guest(@extension.GuestMessage(world.reported_message))),
        ),
      )
    },
  )
  setup.given3(
    "a call port whose guest reports an error with {int} times the letter {string}, then {string}",
    (count : Int32, letter : String, tail : String) => {
      world.reported_message = repeat(letter, count) + tail
      world.ports.push(
        ScriptedPort::for_outline(
          Err(Guest(@extension.GuestMessage(world.reported_message))),
        ),
      )
    },
  )
  setup.given3(
    "a call port whose guest reports an error with {string}, a line end, {string}, the character U+001B and {string}",
    (first : String, second : String, third : String) => {
      world.reported_message = "\{first}\n\{second}\u{1B}\{third}"
      world.ports.push(
        ScriptedPort::for_outline(
          Err(Guest(@extension.GuestMessage(world.reported_message))),
        ),
      )
    },
  )
  setup.given0("a call port that its host stopped for the failed calls", () => {
    world.ports.push(
      ScriptedPort(
        { "outline_v1": Ok(@utf8.encode(example_reply)) },
        stopped=FailedCalls,
      ),
    )
  })
  setup.given1(
    "a call port of an extension that has only the export {string}",
    (export_name : String) => {
      world.ports.push(
        ScriptedPort(Map([(export_name, Ok(@utf8.encode(example_reply)))])),
      )
    },
  )
  setup.when0("a caller calls each port", () => {
    for port in world.ports {
      let double : &@extension.ExtensionPort = port
      world.call_errors.push(
        try double.call(@extension.ExportName::outline(), b"{}") catch {
          error => Some(error)
        } noraise {
          _ => None
        },
      )
    }
  })
  setup.when0(
    "a caller asks the port for the outline of the text of the example",
    () => {
      world.outline_call = Some(outline_through(world.the_port(), example_text))
    },
  )
  setup.then1("the caller gets this outline:", (expected : @moonspec.DocString) => {
    match world.outline_call {
      Some(GotOutline(outline)) =>
        @expect.expect(outline_lines(outline).join("\n")).to_equal(
          expected.content,
        )
      Some(GotReplyError(error)) =>
        fail("the library refused the reply: \{error}")
      Some(GotCallError(error)) => fail("the call failed: \{cause_text(error)}")
      None => fail("the caller asked for no outline")
    }
  })
  setup.then1("the call error has the cause {string}", (cause : String) => {
    @expect.expect(cause_text(world.the_call_error())).to_equal(cause)
  })
  setup.then2(
    "the call error has the cause {string} and the message {string}",
    (cause : String, message : String) => {
      let error = world.the_call_error()
      @expect.expect_all(s => {
        s.expect(cause_text(error)).to_equal(cause)
        s.expect(message_text(error)).to_equal(Some(message))
      })
    },
  )
  setup.then2(
    "the two call errors have the causes {string} and {string}, and the causes are different",
    (first : String, second : String) => {
      guard world.call_errors is [Some(one), Some(two)] else {
        fail("the scenario needs two call errors")
      }
      @expect.expect_all(s => {
        s.expect(cause_text(one)).to_equal(first)
        s.expect(cause_text(two)).to_equal(second)
        s.expect(one == two).to_be_false()
      })
    },
  )
  setup.then1(
    "the message of the call error is the first {int} letters of that message",
    (count : Int32) => {
      let expected = world.reported_message.unsafe_substring(start=0, end=count)
      @expect.expect(message_text(world.the_call_error())).to_equal(
        Some(expected),
      )
    },
  )
  setup.then3(
    "the message of the call error is {int} times the letter {string}, then {string}",
    (count : Int32, letter : String, tail : String) => {
      @expect.expect(message_text(world.the_call_error())).to_equal(
        Some(repeat(letter, count) + tail),
      )
    },
  )
  setup.then3(
    "the message of the call error is {string}, the character U+FFFD, {string}, the character U+FFFD and {string}",
    (first : String, second : String, third : String) => {
      @expect.expect(message_text(world.the_call_error())).to_equal(
        Some("\{first}\u{FFFD}\{second}\u{FFFD}\{third}"),
      )
    },
  )
  setup.then0("the message of the call error has no control character", () => {
    guard message_text(world.the_call_error()) is Some(message) else {
      fail("the call error has no message")
    }
    let controls : Array[Int32] = []
    for char in message {
      let code = char.to_int()
      if code <= 0x1F || (code >= 0x7F && code <= 0x9F) {
        controls.push(code)
      }
    }
    @expect.expect(controls).to_equal([])
  })
  setup.then1("a program writes the message as UTF-8 in {int} bytes", (
    count : Int32,
  ) => {
    guard message_text(world.the_call_error()) is Some(message) else {
      fail("the call error has no message")
    }
    @expect.expect(@utf8.encode(message).length()).to_equal(count)
  })
  setup.then0("the port answers that it is stopped for the failed calls", () => {
    let double : &@extension.ExtensionPort = world.the_port()
    @expect.expect(double.stop_reason()).to_equal(Some(FailedCalls))
  })
  setup.then0("the port answers that it is not stopped", () => {
    let double : &@extension.ExtensionPort = world.the_port()
    @expect.expect(double.stop_reason()).to_equal(None)
  })
  setup.then1("the caller gets the call error that names the export {string}", (
    export_name : String,
  ) => {
    guard world.outline_call is Some(GotCallError(NoExport(named))) else {
      fail("the caller got no call error for an export")
    }
    @expect.expect(named.as_str()).to_equal(export_name)
  })
  setup.then1("the port got a call only for the export {string}", (
    export_name : String,
  ) => @expect.expect(world.the_port().asked).to_equal([export_name]))
}

///|
fn configure_text_steps(world : ContractWorld, setup : @moonspec.Setup) -> Unit {
  setup.given0("the text of the example", () => world.text = example_text)
  setup.given1("the text {string}", (text : String) => world.text = text)
  setup.given1("a text of {int} letters", (count : Int32) => {
    world.text = repeat("a", count)
  })
  setup.given1(
    "a text of a high surrogate with no low surrogate, then {string}",
    (tail : String) => world.text = lone_surrogate(0xD83D) + tail,
  )
  setup.given1(
    "a text of a low surrogate with no high surrogate before it, then {string}",
    (tail : String) => world.text = lone_surrogate(0xDE00) + tail,
  )
  setup.given1("the limit of {int} bytes for a reply", (bytes : Int32) => {
    world.limits = @extension.ReplyLimits(bytes~) catch {
      _ => fail("the scenario needs a valid limit")
    }
  })
  setup.when0("a caller writes the request for the outline of the text", () => {
    world.write_request()
  })
  setup.when1(
    "a caller writes the request for the outline of the text {int} times",
    (count : Int32) => {
      for _ in 0..<count {
        world.write_request()
      }
    },
  )
  setup.then0("the requests have equal bytes", () => {
    guard world.requests is [first, second, ..] else {
      fail("the scenario needs two requests")
    }
    @expect.expect_all(s => {
      s.expect(first == second).to_be_true()
      s
      .expect(world.requests.iter().all(request => request == first))
      .to_be_true()
    })
  })
  setup.then1("the request is this JSON document:", (
    expected : @moonspec.DocString,
  ) => {
    guard world.requests.get(0) is Some(request) else {
      fail("the scenario wrote no request")
    }
    // The comparison of the texts shows the difference, and the comparison
    // of the bytes is the requirement.
    let text = @utf8.decode(request) catch {
      _ => fail("the request is not valid UTF-8")
    }
    @expect.expect_all(s => {
      s.expect(text).to_equal(expected.content)
      s.expect(request == @utf8.encode(expected.content)).to_be_true()
    })
  })
}

///|
fn configure_reply_steps(
  world : ContractWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.when0("the library reads the reply of the example", () => {
    world.read_text(example_reply)
  })
  setup.when1("the library reads this reply:", (reply : @moonspec.DocString) => {
    world.read_text(reply.content)
  })
  setup.when0("the library reads a reply with the bytes 0xFF 0xFE", () => {
    world.read_bytes(b"\xFF\xFE")
  })
  setup.when1(
    "the library reads a reply with the bytes 0xEF 0xBB 0xBF and then this JSON document:",
    (document : @moonspec.DocString) => {
      world.read_bytes(b"\xEF\xBB\xBF" + @utf8.encode(document.content))
    },
  )
  setup.when1(
    "the library reads a reply of {int} arrays, each inside the one before it",
    (count : Int32) => world.read_text(repeat("[", count) + repeat("]", count)),
  )
  setup.when1(
    "the library reads a reply with sections that are nested {int} deep",
    (depth : Int32) => world.read_text(nested_sections(depth)),
  )
  setup.when1("the library reads a reply of {int} paragraphs", (count : Int32) => {
    let buf = StringBuilder()
    buf.write_string("{\"parts\":[")
    for index in 0..<count {
      if index > 0 {
        buf.write_char(',')
      }
      buf.write_string(
        "{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":\{index},\"end\":\{index + 1}}}}",
      )
    }
    buf.write_string("]}")
    world.read_text(buf.to_string())
  })
  setup.when1(
    "the library reads a reply of {int} bytes that is not a JSON document",
    (count : Int32) => world.read_text(repeat("x", count)),
  )
  setup.then1("the reply has {int} bytes", (count : Int32) => {
    @expect.expect(world.reply_bytes).to_equal(count)
  })
  setup.then1("the outline is:", (expected : @moonspec.DocString) => {
    @expect.expect(outline_lines(world.the_outline()).join("\n")).to_equal(
      expected.content,
    )
  })
  setup.then1("the outline has {int} parts", (count : Int32) => {
    @expect.expect(world.the_outline().all_parts().length()).to_equal(count)
  })
  setup.then2("the part {string} has the text {string}", (
    key : String,
    expected : String,
  ) => {
    let part_key = @view.PartKey(key) catch {
      _ => fail("the scenario needs a valid part key")
    }
    guard world.the_outline().part(part_key) is Some(part) else {
      fail("the outline has no part \{key}")
    }
    guard part.selector() is TextSpan(range) else {
      fail("the part \{key} has no range")
    }
    let text = @text.DocumentText::of_document_text(world.text).slice(range) catch {
      _ => fail("the range of the part \{key} is not in the text")
    }
    @expect.expect(text).to_equal(expected)
  })
  setup.then1(
    "the library gives no outline and refuses the reply with the error {string}",
    (error : String) => {
      match world.read {
        Some(Refused(found)) => @expect.expect(found).to_equal(error)
        Some(Read(_)) => fail("the library gave an outline")
        None => fail("the scenario read no reply")
      }
    },
  )
  // The error of a depth names the place of the parts, which is a long text
  // for a deep reply. The scenario states the name and the limit.
  setup.then2(
    "the library gives no outline and refuses the reply with the error {string} for the limit {int}",
    (name : String, limit : Int32) => {
      match world.read {
        Some(Refused(found)) =>
          @expect.expect_all(s => {
            s.expect(found.has_prefix("\{name} $.parts[0]")).to_be_true()
            s.expect(found.has_suffix(" \{limit}")).to_be_true()
          })
        Some(Read(_)) => fail("the library gave an outline")
        None => fail("the scenario read no reply")
      }
    },
  )
}

///|
fn configure_set_steps(world : ContractWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2(
    "a set with {string} as loaded and {string} as unavailable because the program has no host",
    (loaded : String, unavailable : String) => {
      let port = ScriptedPort::for_outline(Ok(@utf8.encode(example_reply)))
      world.set = @extension.ExtensionSet(name => {
        let text = name.as_str()
        if text == loaded {
          Some(Loaded(port))
        } else if text == unavailable {
          Some(Unavailable(NoHost))
        } else {
          None
        }
      })
    },
  )
  setup.given2(
    "a set with {string} as unavailable because its load failed with a message of {int} letters",
    (failed : String, count : Int32) => {
      world.reported_message = repeat("a", count)
      let message = @extension.GuestMessage(world.reported_message)
      world.set = @extension.ExtensionSet(name => {
        if name.as_str() == failed {
          Some(Unavailable(LoadFailed(message)))
        } else {
          None
        }
      })
    },
  )
  setup.then1(
    "the answer is a failed load with the first {int} letters of that message",
    (count : Int32) => {
      let detail = world.reported_message.unsafe_substring(start=0, end=count)
      @expect.expect(world.answers).to_equal([
        "unavailable: load failed: \{detail}",
      ])
    },
  )
  setup.given0("a set without extensions", () => {
    world.set = @extension.ExtensionSet::empty()
  })
  setup.given2(
    "a set with a source that counts its questions and has {string} and {string}",
    (first : String, second : String) => {
      world.set = world.counting_set(first, second)
    },
  )
  setup.when1("a caller asks the set for {string}", (name : String) => {
    world.ask(name)
  })
  setup.when3("a caller asks the set for {string}, {string} and {string}", (
    first : String,
    second : String,
    third : String,
  ) => {
    world.ask(first)
    world.ask(second)
    world.ask(third)
  })
  setup.when2("a caller asks the set for {string} {int} times", (
    name : String,
    count : Int32,
  ) => {
    for _ in 0..<count {
      world.ask(name)
    }
  })
  setup.then1("the answer is {string}", (answer : String) => {
    @expect.expect(world.answers).to_equal([answer])
  })
  setup.then3("the answers are {string}, {string} and {string}", (
    first : String,
    second : String,
    third : String,
  ) => @expect.expect(world.answers).to_equal([first, second, third]))
  setup.then1(
    "the caller gets the outline of the example through the call port of {string}",
    (name : String) => {
      guard world.set.get(extension_name(name)) is Some(Loaded(port)) else {
        fail("the set has no call port for \{name}")
      }
      guard outline_through(port, example_text) is GotOutline(outline) else {
        fail("the call port of \{name} gave no outline")
      }
      @expect.expect(outline_lines(outline)).to_equal([
        "0 Section 1 0-24 \"Fixes\"", "0.0 Paragraph 6-24",
      ])
    },
  )
  setup.then2("the source counts {int} questions about {string}", (
    count : Int32,
    name : String,
  ) => @expect.expect(world.questions.get(name).unwrap_or(0)).to_equal(count))
  setup.then2("the caller gets the answer {string} {int} times", (
    answer : String,
    count : Int32,
  ) => @expect.expect(world.answers).to_equal(Array::make(count, answer)))
}

///|
impl @moonspec.World for ContractWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  configure_name_steps(self, setup)
  configure_port_steps(self, setup)
  configure_text_steps(self, setup)
  configure_reply_steps(self, setup)
  configure_set_steps(self, setup)
}
