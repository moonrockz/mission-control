// Unit and boundary tests for the names, the call port and the set of
// extensions of `moonrockz/resource/extension`.

///|
fn repeat(text : String, count : Int32) -> String {
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_string(text)
  }
  buf.to_string()
}

///|
/// A text with one UTF-16 code unit that is a surrogate with no partner.
fn lone_surrogate(unit : Int32) -> String {
  let buf = StringBuilder()
  buf.write_char(unit.unsafe_to_char())
  buf.to_string()
}

///|
fn make_name(text : String) -> @extension.ExtensionName {
  @extension.ExtensionName(text) catch {
    _ => abort("valid test extension name: \{text}")
  }
}

///|
fn name_rule(text : String) -> @extension.ExtensionNameRule? {
  try {
    ignore(@extension.ExtensionName(text))
    None
  } catch {
    InvalidExtensionName(rule~, ..) => Some(rule)
  }
}

///|
fn export_rule(
  function : String,
  version : Int32,
) -> @extension.ExportNameRule? {
  try {
    ignore(@extension.ExportName(function~, version~))
    None
  } catch {
    InvalidExportName(rule~, ..) => Some(rule)
  }
}

///|
/// A call port that gives one fixed answer and counts its calls.
priv struct FixedPort {
  answer : Result[Bytes, @extension.ExtensionCallError]
  stopped : @extension.StopReason?
  calls : Ref[Int32]
}

///|
impl @extension.ExtensionPort for FixedPort with fn call(
  self,
  _export,
  _request,
) {
  self.calls.val += 1
  match self.answer {
    Ok(reply) => reply
    Err(error) => raise error
  }
}

///|
impl @extension.ExtensionPort for FixedPort with fn stop_reason(self) {
  self.stopped
}

///|
fn failing_port(error : @extension.ExtensionCallError) -> FixedPort {
  { answer: Err(error), stopped: None, calls: Ref(0), }
}

///|
fn call_error(
  port : &@extension.ExtensionPort,
) -> @extension.ExtensionCallError? {
  try {
    ignore(port.call(@extension.ExportName::outline(), b"{}"))
    None
  } catch {
    error => Some(error)
  }
}

///|
test "ExtensionName accepts a valid name" {
  let name = @extension.ExtensionName("team-notes")
  @expect.expect_all(s => {
    s.expect(name.as_str()).to_equal("team-notes")
    s.expect("\{name}").to_equal("team-notes")
    s.expect(name_rule("a")).to_equal(None)
    s.expect(name_rule("a1-b2")).to_equal(None)
    s.expect(name_rule(repeat("a", 64))).to_equal(None)
    s.expect(name == make_name("team-notes")).to_be_true()
    s.expect(name == make_name("team-score")).to_be_false()
  })
}

///|
test "ExtensionName refuses each text that breaks a rule" {
  @expect.expect_all(s => {
    s.expect(name_rule("Team")).to_equal(Some(InvalidCharacter))
    s.expect(name_rule("-notes")).to_equal(Some(FirstNotLetter))
    s.expect(name_rule("notes-")).to_equal(Some(LastIsHyphen))
    s.expect(name_rule("team--notes")).to_equal(Some(AdjacentHyphens))
    s.expect(name_rule("9notes")).to_equal(Some(FirstNotLetter))
    s.expect(name_rule("team_notes")).to_equal(Some(InvalidCharacter))
    s.expect(name_rule("")).to_equal(Some(Empty))
    s.expect(name_rule(repeat("a", 65))).to_equal(Some(TooLong))
    s.expect(name_rule("team notes")).to_equal(Some(InvalidCharacter))
    s.expect(name_rule("t\u{e9}am")).to_equal(Some(InvalidCharacter))
  })
}

///|
test "ExtensionName error names the text" {
  let error : @extension.ExtensionNameError? = try {
    ignore(@extension.ExtensionName("Team"))
    None
  } catch {
    error => Some(error)
  }
  @expect.expect(error).to_equal(
    Some(InvalidExtensionName(input="Team", rule=InvalidCharacter)),
  )
}

///|
test "ExportName is the function, the text _v and the version" {
  @expect.expect_all(s => {
    s.expect(@extension.ExportName::outline().as_str()).to_equal("outline_v1")
    s
    .expect(@extension.ExportName(function="outline", version=1))
    .to_equal(@extension.ExportName::outline())
    s
    .expect(@extension.ExportName(function="classify", version=2).as_str())
    .to_equal("classify_v2")
    s
    .expect("\{@extension.ExportName(function="check_all2", version=12)}")
    .to_equal("check_all2_v12")
    s.expect(export_rule(repeat("a", 32), 1)).to_equal(None)
  })
}

///|
test "ExportName refuses each input that breaks a rule" {
  @expect.expect_all(s => {
    s.expect(export_rule("", 1)).to_equal(Some(EmptyFunction))
    s.expect(export_rule(repeat("a", 33), 1)).to_equal(Some(FunctionTooLong))
    s.expect(export_rule("Outline", 1)).to_equal(Some(InvalidCharacter))
    s.expect(export_rule("out-line", 1)).to_equal(Some(InvalidCharacter))
    s.expect(export_rule("1x", 1)).to_equal(Some(FirstNotLetter))
    s.expect(export_rule("_x", 1)).to_equal(Some(FirstNotLetter))
    s.expect(export_rule("outline", 0)).to_equal(Some(VersionBelowOne))
    s.expect(export_rule("outline", -1)).to_equal(Some(VersionBelowOne))
  })
}

///|
test "GuestMessage keeps the first 1024 code points of a long message" {
  let message = @extension.GuestMessage(repeat("a", 5000))
  @expect.expect_all(s => {
    s.expect(message.as_str()).to_equal(repeat("a", 1024))
    s
    .expect(@extension.GuestMessage(repeat("a", 1024)).as_str().length())
    .to_equal(1024)
    s
    .expect(@extension.GuestMessage("line 3: no heading").as_str())
    .to_equal("line 3: no heading")
    s.expect(@extension.GuestMessage("").as_str()).to_equal("")
  })
}

///|
test "GuestMessage cuts between two code points and is valid UTF-8" {
  // 1023 letters, then a character outside the Basic Multilingual Plane, then
  // one more letter. A cut at 1024 UTF-16 units keeps half of the pair, and
  // `@utf8.encode` then stops the program on native and wasm-gc.
  let message = @extension.GuestMessage(repeat("a", 1023) + "😀b")
  let bytes = @utf8.encode(message.as_str())
  @expect.expect_all(s => {
    s.expect(message.as_str()).to_equal(repeat("a", 1023) + "😀")
    s.expect(bytes.length()).to_equal(1023 + 4)
  })
}

///|
test "GuestMessage writes U+FFFD for a surrogate that is not in a pair" {
  let high = lone_surrogate(0xD83D)
  let low = lone_surrogate(0xDE00)
  @expect.expect_all(s => {
    s
    .expect(@extension.GuestMessage("a" + high + "b").as_str())
    .to_equal("a\u{FFFD}b")
    s
    .expect(@extension.GuestMessage("a" + low + "b").as_str())
    .to_equal("a\u{FFFD}b")
    s.expect(@extension.GuestMessage(high).as_str()).to_equal("\u{FFFD}")
    s
    .expect(@extension.GuestMessage(low + high).as_str())
    .to_equal("\u{FFFD}\u{FFFD}")
    s.expect(@extension.GuestMessage(high + low).as_str()).to_equal("😀")
    s
    .expect(
      @utf8.encode(@extension.GuestMessage(repeat("a", 1023) + high).as_str()).length(),
    )
    .to_equal(1023 + 3)
  })
}

///|
test "GuestMessage writes U+FFFD for a control character" {
  // A line end starts a new line of a report, and U+001B starts a command of
  // a terminal. A guest decides neither.
  let forged = "no heading\ndocs/a.md: error forged\u{1B}[2J"
  let message = @extension.GuestMessage(forged).as_str()
  let all_controls = StringBuilder()
  for code in 0..<0xA0 {
    if code <= 0x1F || code >= 0x7F {
      all_controls.write_char(code.unsafe_to_char())
    }
  }
  let replaced = @extension.GuestMessage(all_controls.to_string()).as_str()
  @expect.expect_all(s => {
    s
    .expect(message)
    .to_equal("no heading\u{FFFD}docs/a.md: error forged\u{FFFD}[2J")
    // 32 characters to U+001F, then U+007F, then 32 characters to U+009F.
    s.expect(replaced).to_equal(repeat("\u{FFFD}", 65))
    // The characters at the two sides of each range stay.
    s
    .expect(@extension.GuestMessage(" ~\u{A0}é").as_str())
    .to_equal(" ~\u{A0}é")
    // A replaced character counts as one code point of the limit.
    s
    .expect(@extension.GuestMessage(repeat("\n", 2000)).as_str())
    .to_equal(repeat("\u{FFFD}", 1024))
  })
}

///|
test "without_control_characters writes U+FFFD for each control character and keeps each other code point" {
  let high = Int32::unsafe_to_char(0xD83D).to_string()
  @expect.expect_all(s => {
    // Each side of the three limits of the range.
    s
    .expect(@extension.without_control_characters("a\u{1F}\u{20}b"))
    .to_equal("a\u{FFFD} b")
    s
    .expect(@extension.without_control_characters("a\u{7E}\u{7F}b"))
    .to_equal("a~\u{FFFD}b")
    s
    .expect(@extension.without_control_characters("a\u{9F}\u{A0}b"))
    .to_equal("a\u{FFFD}\u{A0}b")
    s
    .expect(
      @extension.without_control_characters("x\nerror fake /a.md\u{1B}[2J"),
    )
    .to_equal("x\u{FFFD}error fake /a.md\u{FFFD}[2J")
    // A pair stays, and a surrogate that is not in a pair does not.
    s.expect(@extension.without_control_characters("a😀b")).to_equal("a😀b")
    s
    .expect(@extension.without_control_characters("a" + high + "b"))
    .to_equal("a\u{FFFD}b")
    // It does not cut the text.
    s
    .expect(@extension.without_control_characters(repeat("a", 5000)).length())
    .to_equal(5000)
    s.expect(@extension.without_control_characters("")).to_equal("")
  })
}

///|
test "a call error has the cause of its failure" {
  let guest = failing_port(Guest(@extension.GuestMessage("line 3: no heading")))
  let denied = failing_port(
    Denied(@extension.GuestMessage("http request to example.org")),
  )
  let instructions = failing_port(InstructionLimit)
  let memory = failing_port(MemoryLimit(GuestMemory))
  let transfer = failing_port(MemoryLimit(TransferMemory))
  @expect.expect_all(s => {
    s
    .expect(call_error(guest))
    .to_equal(Some(Guest(@extension.GuestMessage("line 3: no heading"))))
    s
    .expect(
      call_error(denied) is Some(Denied(message)) &&
      message.as_str().contains("http request"),
    )
    .to_be_true()
    s.expect(call_error(instructions)).to_equal(Some(InstructionLimit))
    s.expect(call_error(memory)).to_equal(Some(MemoryLimit(GuestMemory)))
    s.expect(call_error(instructions) == call_error(memory)).to_be_false()
    s.expect(call_error(transfer)).to_equal(Some(MemoryLimit(TransferMemory)))
    s.expect(call_error(transfer) == call_error(memory)).to_be_false()
    s.expect(call_error(failing_port(TimeLimit))).to_equal(Some(TimeLimit))
    s
    .expect(
      call_error(failing_port(Engine(@extension.GuestMessage("unreachable")))),
    )
    .to_equal(Some(Engine(@extension.GuestMessage("unreachable"))))
  })
}

///|
test "a stopped call port answers with the reason of the stop" {
  let stopped : FixedPort = {
    answer: Err(Stopped(FailedCalls)),
    stopped: Some(FailedCalls),
    calls: Ref(0),
  }
  let failed_once = failing_port(Guest(@extension.GuestMessage("no heading")))
  let port : &@extension.ExtensionPort = stopped
  let other : &@extension.ExtensionPort = failed_once
  @expect.expect_all(s => {
    s.expect(call_error(port)).to_equal(Some(Stopped(FailedCalls)))
    s.expect(port.stop_reason()).to_equal(Some(FailedCalls))
    s.expect(call_error(other) is Some(Guest(_))).to_be_true()
    s.expect(other.stop_reason()).to_equal(None)
    // The stop for the total time is a different reason.
    let timed : FixedPort = {
      answer: Err(Stopped(TotalTime)),
      stopped: Some(TotalTime),
      calls: Ref(0),
    }
    let late : &@extension.ExtensionPort = timed
    s.expect(call_error(late)).to_equal(Some(Stopped(TotalTime)))
    s.expect(late.stop_reason()).to_equal(Some(TotalTime))
    s.expect(call_error(late) == call_error(port)).to_be_false()
  })
}

///|
test "an extension without the export gives the error that names the export" {
  // The extension has `outline_v2` only. The caller asks for `outline_v1`.
  let port = failing_port(NoExport(@extension.ExportName::outline()))
  @expect.expect_all(s => {
    s
    .expect(call_error(port))
    .to_equal(Some(NoExport(@extension.ExportName::outline())))
    s.expect(port.calls.val).to_equal(1)
  })
}

///|
fn state_text(state : @extension.ExtensionState?) -> String {
  match state {
    None => "no extension"
    Some(Loaded(_)) => "loaded"
    Some(Unavailable(NoHost)) => "unavailable: no host"
    Some(Unavailable(NoPermit(detail))) => "unavailable: no permit: \{detail}"
    Some(Unavailable(FileRefused(detail))) =>
      "unavailable: file refused: \{detail}"
    Some(Unavailable(DigestDifferent(detail))) =>
      "unavailable: digest different: \{detail}"
    Some(Unavailable(LoadFailed(detail))) =>
      "unavailable: load failed: \{detail}"
  }
}

///|
test "a set of extensions has three answers for a name" {
  let reply = b"{\"parts\":[]}"
  let port : FixedPort = { answer: Ok(reply), stopped: None, calls: Ref(0), }
  let set = @extension.ExtensionSet(name => {
    match name.as_str() {
      "team-notes" => Some(Loaded(port))
      "team-score" => Some(Unavailable(NoHost))
      "team-files" => Some(Unavailable(FileRefused("extensions/files.wasm")))
      _ => None
    }
  })
  let loaded_reply = match set.get(make_name("team-notes")) {
    Some(Loaded(found)) =>
      Some(found.call(@extension.ExportName::outline(), b"{}"))
    _ => None
  }
  @expect.expect_all(s => {
    s.expect(loaded_reply == Some(reply)).to_be_true()
    s
    .expect(state_text(set.get(make_name("team-score"))))
    .to_equal("unavailable: no host")
    s
    .expect(state_text(set.get(make_name("team-files"))))
    .to_equal("unavailable: file refused: extensions/files.wasm")
    s
    .expect(state_text(set.get(make_name("team-links"))))
    .to_equal("no extension")
  })
}

///|
test "a set without extensions has no extension for a name" {
  let set = @extension.ExtensionSet::empty()
  @expect.expect(state_text(set.get(make_name("team-notes")))).to_equal(
    "no extension",
  )
}

///|
test "a set asks its source one time for a name" {
  let questions : Map[String, Int32] = Map([])
  let set = @extension.ExtensionSet(name => {
    questions[name.as_str()] = questions.get(name.as_str()).unwrap_or(0) + 1
    match name.as_str() {
      "team-notes" | "team-score" =>
        Some(Unavailable(LoadFailed(@extension.GuestMessage("no memory"))))
      _ => None
    }
  })
  let answers = [
    state_text(set.get(make_name("team-notes"))),
    state_text(set.get(make_name("team-notes"))),
    state_text(set.get(make_name("team-notes"))),
  ]
  let absent = [
    state_text(set.get(make_name("team-links"))),
    state_text(set.get(make_name("team-links"))),
  ]
  @expect.expect_all(s => {
    s.expect(questions.get("team-notes")).to_equal(Some(1))
    s
    .expect(answers)
    .to_equal([
      "unavailable: load failed: no memory", "unavailable: load failed: no memory",
      "unavailable: load failed: no memory",
    ])
    // No caller asked for `team-score`, so the source got no question.
    s.expect(questions.get("team-score")).to_equal(None)
    // The answer that no extension has a name is also kept.
    s.expect(questions.get("team-links")).to_equal(Some(1))
    s.expect(absent).to_equal(["no extension", "no extension"])
  })
}

///|
test "a program without a host has each declared name as unavailable" {
  let set = @extension.ExtensionSet::without_host([
    make_name("team-notes"),
    make_name("team-score"),
  ])
  @expect.expect_all(s => {
    s
    .expect(state_text(set.get(make_name("team-notes"))))
    .to_equal("unavailable: no host")
    s
    .expect(state_text(set.get(make_name("team-score"))))
    .to_equal("unavailable: no host")
    s
    .expect(state_text(set.get(make_name("team-links"))))
    .to_equal("no extension")
  })
}

///|
test "extension names have the order of their characters, and not of their lengths" {
  let names = ["team-notes", "alpha-notes", "b", "alpha", "team-notes-2"].map(text => {
    @extension.ExtensionName(text)
  })
  names.sort()
  @expect.expect(names.map(name => name.as_str())).to_equal([
    "alpha", "alpha-notes", "b", "team-notes", "team-notes-2",
  ])
}
