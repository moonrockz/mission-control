// Unit and boundary tests for `moonrockz/resource`.

///|
fn res(text : String) -> @resource.ResourceId {
  @resource.ResourceId("urn:mc:res:" + text) catch {
    _ => abort("a valid test resource identifier")
  }
}

///|
fn comment_id(text : String) -> @resource.CommentId {
  @resource.CommentId("urn:mc:comment:" + text) catch {
    _ => abort("a valid test comment identifier")
  }
}

///|
fn event_id(text : String) -> @resource.EventId {
  @resource.EventId("urn:mc:event:" + text) catch {
    _ => abort("a valid test event identifier")
  }
}

///|
fn path(text : String) -> @resource.WorkspacePath {
  @resource.WorkspacePath(text) catch {
    _ => abort("a valid test path")
  }
}

///|
fn fp(text : String) -> @text.Fingerprint {
  @text.Fingerprint("fnv1a64:" + text) catch {
    _ => abort("a valid test fingerprint")
  }
}

///|
fn envelope(
  event : String,
  at~ : String = "2026-12-06T14:03:11.250Z",
  by~ : String = "human:ana@example.org",
) -> @resource.Envelope {
  @resource.Envelope(
    event=event_id(event),
    at=@resource.Timestamp(at) catch { _ => abort("a valid test time") },
    by=@resource.Actor(by) catch { _ => abort("a valid test actor") },
  )
}

///|
fn body(text : String) -> @resource.CommentBody {
  @resource.CommentBody(text) catch {
    _ => abort("a valid test body")
  }
}

///|
fn comment(
  event : String,
  comment : String,
  resource : String,
  text~ : String = "Is this floor too strict?",
) -> @resource.CommentEvent {
  CommentAdded(
    envelope(event),
    @resource.Comment(
      id=comment_id(comment),
      target=OnResource(res(resource)),
      body=body(text),
    ),
  )
}

///|
fn reply(
  event : String,
  comment : String,
  parent : String,
  by~ : String = "human:ben@example.org",
) -> @resource.CommentEvent {
  CommentAdded(
    envelope(event, by~),
    @resource.Comment(
      id=comment_id(comment),
      target=OnComment(comment_id(parent)),
      body=body("Let us lower it to 85."),
    ),
  )
}

///|
fn state(
  event : String,
  thread : String,
  value : @resource.ThreadState,
) -> @resource.CommentEvent {
  ThreadStateSet(
    envelope(event, by="human:ben@example.org"),
    thread=comment_id(thread),
    state=value,
  )
}

///|
fn range_selectors() -> @text.RangeSelectors {
  let text = @text.document_text(
    "The score of a proposal SHALL be at least 80 before the gate passes.",
  )
  @text.select(text, @text.TextRange(start=24, end=44)) catch {
    _ => abort("a valid test range")
  }
}

///|
fn binding(
  event : String,
  resource : String,
  at_path : String,
  fingerprint : String,
  excluded~ : Array[String] = [],
) -> @resource.ResourceBound {
  @resource.ResourceBound(
    envelope=envelope(event),
    resource=res(resource),
    location=InWorkspace(path(at_path)),
    fingerprint=fp(fingerprint),
    excluded=excluded.map(path),
  )
}

///|
fn id_rule(text : String) -> @resource.IdRule? {
  try {
    ignore(@resource.ResourceId(text))
    None
  } catch {
    InvalidId(rule~, ..) => Some(rule)
  }
}

///|
fn actor_rule(text : String) -> @resource.ActorRule? {
  try {
    ignore(@resource.Actor(text))
    None
  } catch {
    InvalidActor(rule~, ..) => Some(rule)
  }
}

///|
fn random(byte : Byte) -> @resource.RandomBits {
  @resource.RandomBits::of_bytes(Bytes::make(10, byte))
}

///|
test "identifiers parse lower-case ULID URNs and refuse the others" {
  @expect.expect_all(s => {
    s.expect(id_rule("urn:mc:res:01jf2k00000000000000000001")).to_equal(None)
    s.expect(id_rule("urn:mc:res:7zzzzzzzzzzzzzzzzzzzzzzzzz")).to_equal(None)
    s
    .expect(id_rule("urn:mc:res:80000000000000000000000000"))
    .to_equal(Some(InvalidUlid(TooLarge)))
    s
    .expect(id_rule("urn:mc:res:01JF2K00000000000000000001"))
    .to_equal(Some(InvalidUlid(InvalidCharacter)))
    s
    .expect(id_rule("urn:mc:res:openspec/changes/add-thing/proposal.md"))
    .to_equal(Some(InvalidUlid(WrongLength)))
    s
    .expect(id_rule("urn:mc:res:01jf2k0000000000000000000u"))
    .to_equal(Some(InvalidUlid(InvalidCharacter)))
    s
    .expect(id_rule("urn:mc:comment:01jf2k00000000000000000001"))
    .to_equal(Some(WrongPrefix))
    s
    .expect(res("01jf2k00000000000000000001").to_text())
    .to_equal("urn:mc:res:01jf2k00000000000000000001")
    s
    .expect(res("7zzzzzzzzzzzzzzzzzzzzzzzzz").to_text())
    .to_equal("urn:mc:res:7zzzzzzzzzzzzzzzzzzzzzzzzz")
    s
    .expect(
      comment_id("01jf2m00000000000000000003") <
      comment_id("01jf2m00000000000000000009"),
    )
    .to_equal(true)
  })
}

///|
test "next_ulid uses a later clock time and the random bits" {
  let first = @resource.next_ulid(
    last=None,
    now=1796565791250L,
    random=random(b'\x00'),
  )
  let later = @resource.next_ulid(
    last=Some(first),
    now=1796565791251L,
    random=random(b'\x01'),
  )
  @expect.expect_all(s => {
    s.expect(first.time()).to_equal(1796565791250L)
    s.expect(later.time()).to_equal(1796565791251L)
    s.expect(later > first).to_equal(true)
    s
    .expect(
      @resource.next_ulid(last=None, now=1796565791250L, random=random(b'\x00')),
    )
    .to_equal(first)
  })
}

///|
test "next_ulid keeps the time and adds one in the same or an earlier millisecond" {
  let first = @resource.next_ulid(
    last=None,
    now=1796479802004L,
    random=random(b'\x00'),
  )
  let same = @resource.next_ulid(
    last=Some(first),
    now=1796479802004L,
    random=random(b'\x00'),
  )
  let earlier = @resource.next_ulid(
    last=Some(same),
    now=1796479801000L,
    random=random(b'\xff'),
  )
  @expect.expect_all(s => {
    s.expect(same.time()).to_equal(first.time())
    s.expect(same.to_text() > first.to_text()).to_equal(true)
    s.expect(same.to_text().has_suffix("1")).to_equal(true)
    s.expect(earlier.time()).to_equal(first.time())
    s.expect(earlier > same).to_equal(true)
  })
}

///|
test "next_ulid carries into the upper random bits and fails at the maximum" {
  let low_full = @resource.EventId("urn:mc:event:01jf2m000000000000zzzzzzzz").ulid()
  let next = @resource.next_ulid(
    last=Some(low_full),
    now=0L,
    random=random(b'\x00'),
  )
  let max = @resource.EventId("urn:mc:event:01jf2mzzzzzzzzzzzzzzzzzzzz").ulid()
  @expect.expect_all(s => {
    s.expect(next > low_full).to_equal(true)
    s
    .expect(@resource.EventId::of_ulid(next).to_text())
    .to_equal("urn:mc:event:01jf2m00000000000100000000")
    s
    .expect(
      try {
        ignore(
          @resource.next_ulid(last=Some(max), now=0L, random=random(b'\x00')),
        )
        false
      } catch {
        RandomOverflow(..) => true
        _ => false
      },
    )
    .to_equal(true)
  })
}

///|
test "next_ulid refuses a clock time outside 48 bits" {
  let refused = (now : Int64) => {
    try {
      ignore(@resource.next_ulid(last=None, now~, random=random(b'\x00')))
      false
    } catch {
      ClockOutOfRange(..) => true
      _ => false
    }
  }
  @expect.expect_all(s => {
    s.expect(refused(-1L)).to_equal(true)
    s.expect(refused(281474976710656L)).to_equal(true)
    s.expect(refused(281474976710655L)).to_equal(false)
  })
}

///|
test "Actor needs a scheme, an identifier and a valid IRI" {
  @expect.expect_all(s => {
    s.expect(actor_rule("human:ana@example.org")).to_equal(None)
    s.expect(actor_rule("human:local")).to_equal(None)
    s.expect(actor_rule("human:")).to_equal(Some(EmptyId))
    s.expect(actor_rule("human:Ana <ana@example.org>")).to_equal(Some(NotAnIri))
    s.expect(actor_rule("human:bad^id")).to_equal(Some(NotAnIri))
    s.expect(actor_rule("ana@example.org")).to_equal(Some(MissingSeparator))
    s.expect(actor_rule(":ana")).to_equal(Some(InvalidScheme))
    s.expect(actor_rule("Human:ana")).to_equal(Some(InvalidScheme))
    s.expect(@resource.Actor::local_human().to_text()).to_equal("human:local")
  })
}

///|
test "Timestamp reads and writes the RFC 3339 form in UTC" {
  let time = @resource.Timestamp("2026-12-06T14:03:11.250Z")
  let refused = (text : String) => {
    try {
      ignore(@resource.Timestamp(text))
      false
    } catch {
      InvalidTimestamp(..) => true
    }
  }
  @expect.expect_all(s => {
    s.expect(time.to_text()).to_equal("2026-12-06T14:03:11.250Z")
    s.expect(time.unix_ms()).to_equal(1796565791250L)
    s
    .expect(@resource.Timestamp::of_unix_ms(0L).to_text())
    .to_equal("1970-01-01T00:00:00.000Z")
    s
    .expect(@resource.Timestamp("2024-02-29T23:59:59.999Z").to_text())
    .to_equal("2024-02-29T23:59:59.999Z")
    s.expect(refused("2026-02-29T00:00:00.000Z")).to_equal(true)
    s.expect(refused("2026-12-06T14:03:11Z")).to_equal(true)
    s.expect(refused("2026-12-06 14:03:11.250Z")).to_equal(true)
    s.expect(refused("2026-12-06T24:00:00.000Z")).to_equal(true)
    s
    .expect(@resource.Timestamp("2026-12-07T04:36:00.000Z").utc_day())
    .to_equal(@resource.day_of_date("2026-12-07").unwrap())
    s.expect(@resource.day_of_date("2026-13-01")).to_equal(None)
  })
}

///|
test "WorkspacePath refuses paths that leave the workspace or are not portable" {
  let rule = (text : String) => {
    try {
      ignore(@resource.WorkspacePath(text))
      None
    } catch {
      InvalidPath(rule~, ..) => Some(rule)
    }
  }
  @expect.expect_all(s => {
    s.expect(rule("openspec/changes/add-thing/proposal.md")).to_equal(None)
    s.expect(rule("")).to_equal(Some(EmptyPath))
    s.expect(rule("/etc/passwd")).to_equal(Some(EmptySegment))
    s.expect(rule("a//b")).to_equal(Some(EmptySegment))
    s.expect(rule("a/../b")).to_equal(Some(DotSegment))
    s.expect(rule("a\\b")).to_equal(Some(InvalidCharacter))
    s.expect(rule("C:/b")).to_equal(Some(InvalidCharacter))
    s.expect(path("docs/Guide.md").extension()).to_equal(".md")
    s.expect(path("docs/.hidden").extension()).to_equal("")
    s.expect(path("docs/Guide.MD").extension()).to_equal(".MD")
    s.expect(path("docs/Guide.MD").extension_key()).to_equal(".md")
    s.expect(path("docs/Guide.Ünï").extension_key()).to_equal(".Ünï")
    s.expect(path("docs/README").extension_key()).to_equal("")
  })
}

///|
test "CommentBody needs a character that is not white space and at most 16 KiB" {
  let rule = (text : String) => {
    try {
      ignore(@resource.CommentBody(text))
      None
    } catch {
      InvalidBody(rule~) => Some(rule)
    }
  }
  @expect.expect_all(s => {
    s.expect(rule("Is this floor too strict?")).to_equal(None)
    s.expect(rule("x".repeat(16384))).to_equal(None)
    s.expect(rule("é".repeat(8192))).to_equal(None)
    s.expect(rule("é".repeat(8192) + "x")).to_equal(Some(TooLarge))
    s.expect(rule("   \t\n ")).to_equal(Some(Blank))
    s.expect(rule("")).to_equal(Some(Blank))
  })
}

///|
test "a comment event has the union encoding with the W3C comment inside" {
  @expect.expect_all(s => {
    s
    .expect(
      comment(
        "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
      ).to_line(),
    )
    .to_equal(
      "{\"CommentAdded\":{\"event\":\"urn:mc:event:01jf2m00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"comment\":{\"type\":\"Annotation\",\"id\":\"urn:mc:comment:01jf2m00000000000000000003\",\"motivation\":\"commenting\",\"target\":\"urn:mc:res:01jf2k00000000000000000001\",\"body\":{\"type\":\"TextualBody\",\"format\":\"text/markdown\",\"value\":\"Is this floor too strict?\"}}}}",
    )
    s
    .expect(
      state(
        "01jf2n00000000000000000001",
        "01jf2m00000000000000000003",
        Resolved,
      ).to_line(),
    )
    .to_equal(
      "{\"ThreadStateSet\":{\"event\":\"urn:mc:event:01jf2n00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ben@example.org\",\"thread\":\"urn:mc:comment:01jf2m00000000000000000003\",\"state\":\"Resolved\"}}",
    )
  })
}

///|
test "a range comment writes SpecificResource and both selectors" {
  let event : @resource.CommentEvent = CommentAdded(
    envelope("01jf2m00000000000000000001"),
    @resource.Comment(
      id=comment_id("01jf2m00000000000000000003"),
      target=OnRange(
        source=res("01jf2k00000000000000000001"),
        selectors=range_selectors(),
      ),
      body=body("Is this floor too strict?"),
    ),
  )
  let line = event.to_line()
  @expect.expect_all(s => {
    s
    .expect(
      line.contains(
        "\"target\":{\"type\":\"SpecificResource\",\"source\":\"urn:mc:res:01jf2k00000000000000000001\",\"selector\":[{\"type\":\"TextQuoteSelector\",\"exact\":\"SHALL be at least 80\",\"prefix\":\"The score of a proposal \",\"suffix\":\" before the gate passes.\"},{\"type\":\"TextPositionSelector\",\"start\":24,\"end\":44}]}",
      ),
    )
    .to_equal(true)
    s.expect(@resource.read_comment_log(line + "\n").events()).to_equal([event])
  })
}

///|
test "the reader accepts CRLF, any order and duplicate lines" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let ben = state(
    "01jf2n00000000000000000001",
    "01jf2m00000000000000000003",
    Resolved,
  )
  let text = ben.to_line() +
    "\r\n" +
    ana.to_line() +
    "\r\n" +
    ana.to_line() +
    "\r\n"
  let read = @resource.read_comment_log(text)
  @expect.expect_all(s => {
    s.expect(read.events()).to_equal([ana, ben])
    s.expect(read.problems()).to_equal([])
  })
}

///|
test "equal events with other white space and key order are one event" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let reordered = "{ \"CommentAdded\" : {\"v\":1, \"event\":\"urn:mc:event:01jf2m00000000000000000001\",\"by\":\"human:ana@example.org\",\"at\":\"2026-12-06T14:03:11.250Z\",\"comment\":{\"id\":\"urn:mc:comment:01jf2m00000000000000000003\",\"type\":\"Annotation\",\"motivation\":\"commenting\",\"target\":\"urn:mc:res:01jf2k00000000000000000001\",\"body\":{\"value\":\"Is this floor too strict?\",\"type\":\"TextualBody\",\"format\":\"text/markdown\"}}}}"
  let read = @resource.read_comment_log(ana.to_line() + "\n" + reordered + "\n")
  @expect.expect_all(s => {
    s.expect(read.events()).to_equal([ana])
    s.expect(read.problems()).to_equal([])
  })
}

///|
test "unequal events with one identifier keep the first canonical encoding" {
  let a = comment(
    "01jf2m00000000000000000001",
    "01jf2m00000000000000000003",
    "01jf2k00000000000000000001",
    text="A longer comment",
  )
  let b = comment(
    "01jf2m00000000000000000001",
    "01jf2m00000000000000000003",
    "01jf2k00000000000000000001",
    text="B",
  )
  let read = @resource.read_comment_log(b.to_line() + "\n" + a.to_line() + "\n")
  @expect.expect_all(s => {
    s.expect(read.events()).to_equal([a])
    s
    .expect(read.problems())
    .to_equal([ConflictingEvent(event=event_id("01jf2m00000000000000000001"))])
  })
}

///|
test "the reader skips lines it cannot read, with a problem for each" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let newer = ana.to_line().replace(old="\"v\":1", new="\"v\":2")
  let blank = comment(
      "01jf2m00000000000000000005", "01jf2m00000000000000000006", "01jf2k00000000000000000001",
    )
    .to_line()
    .replace(old="Is this floor too strict?", new="   ")
  let text = [
    ana.to_line(),
    "{\"CommentPinned\":{\"event\":\"urn:mc:event:01jf2q00000000000000000009\",\"v\":1,\"at\":\"2026-12-06T16:00:00.000Z\",\"by\":\"human:ana@example.org\"}}",
    newer,
    "not json",
    blank,
    "{\"ThreadStateSet\":{\"event\":\"urn:mc:event:01jf2n",
  ].join("\n")
  let read = @resource.read_comment_log(text)
  let faults = read
    .problems()
    .iter()
    .map(problem => {
      match problem {
        UnreadableLine(line~, fault~, ..) => (line, fault)
        _ => (0, @resource.LineFault::InvalidJson)
      }
    })
    .collect()
  @expect.expect_all(s => {
    s.expect(read.events()).to_equal([ana])
    s
    .expect(faults)
    .to_equal([
      (2, UnknownEvent("CommentPinned")),
      (3, NewerVersion(2)),
      (4, InvalidJson),
      (5, RuleBroken("the value of body is not valid")),
      (6, IncompleteLine),
    ])
  })
}

///|
test "the readers skip one byte order mark at the start of a log" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let bound = binding(
    "01jf2p00000000000000000001", "01jf2k00000000000000000001", "docs/guide.md",
    "9f3c0a17b2d44e01",
  )
  let comments = @resource.read_comment_log("\u{FEFF}" + ana.to_line() + "\r\n")
  let bindings = @resource.read_binding_log("\u{FEFF}" + bound.to_line() + "\n")
  // A second mark is text of the line, not a mark of the log.
  let twice = @resource.read_comment_log(
    "\u{FEFF}\u{FEFF}" + ana.to_line() + "\n",
  )
  @expect.expect_all(s => {
    s.expect(comments.events()).to_equal([ana])
    s.expect(comments.problems()).to_equal([])
    s.expect(bindings.events()).to_equal([bound])
    s.expect(bindings.problems()).to_equal([])
    s.expect(twice.events()).to_equal([])
    s
    .expect(twice.problems())
    .to_equal([UnreadableLine(log=CommentLog, line=1, fault=InvalidJson)])
  })
}

///|
test "the reader skips a comment whose body is not of format text/markdown" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let format = "\"format\":\"text/markdown\","
  let plain = ana
    .to_line()
    .replace(old=format, new="\"format\":\"text/plain\",")
  let missing = ana.to_line().replace(old=format, new="")
  let text = [ana.to_line(), plain, missing, ""].join("\n")
  let read = @resource.read_comment_log(text)
  let rule = @resource.LineFault::RuleBroken(
    "the body is not of format text/markdown",
  )
  @expect.expect_all(s => {
    s.expect(plain == ana.to_line()).to_equal(false)
    s.expect(missing == ana.to_line()).to_equal(false)
    s.expect(read.events()).to_equal([ana])
    s
    .expect(read.problems())
    .to_equal([
      UnreadableLine(log=CommentLog, line=2, fault=rule),
      UnreadableLine(log=CommentLog, line=3, fault=rule),
    ])
  })
}

///|
test "the range reader treats a missing prefix as empty and ignores unknown selectors" {
  let line = "{\"CommentAdded\":{\"event\":\"urn:mc:event:01jf2m00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"comment\":{\"type\":\"Annotation\",\"id\":\"urn:mc:comment:01jf2m00000000000000000003\",\"motivation\":\"commenting\",\"target\":{\"type\":\"SpecificResource\",\"source\":\"urn:mc:res:01jf2k00000000000000000001\",\"selector\":[{\"type\":\"FragmentSelector\",\"value\":\"x\"},{\"type\":\"TextQuoteSelector\",\"exact\":\"SHALL\"}]},\"body\":{\"type\":\"TextualBody\",\"format\":\"text/markdown\",\"value\":\"Q\"}}}}"
  let events = @resource.read_comment_log(line + "\n").events()
  guard events is [CommentAdded(_, comment)] else {
    fail("expected one comment")
  }
  guard comment.target() is OnRange(selectors~, ..) else {
    fail("expected a range")
  }
  @expect.expect_all(s => {
    s.expect(selectors.quote().exact()).to_equal("SHALL")
    s.expect(selectors.quote().prefix()).to_equal("")
    s.expect(selectors.quote().suffix()).to_equal("")
    s.expect(selectors.position()).to_equal(None)
  })
}

///|
test "the range reader refuses a target without SpecificResource and bad limits" {
  let base = "{\"CommentAdded\":{\"event\":\"urn:mc:event:01jf2m00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"comment\":{\"type\":\"Annotation\",\"id\":\"urn:mc:comment:01jf2m00000000000000000003\",\"motivation\":\"commenting\",\"target\":TARGET,\"body\":{\"type\":\"TextualBody\",\"format\":\"text/markdown\",\"value\":\"Q\"}}}}"
  let skipped = (target : String) => {
    @resource.read_comment_log(base.replace(old="TARGET", new=target) + "\n")
    .events()
    .is_empty()
  }
  let selector = "{\"type\":\"TextQuoteSelector\",\"exact\":\"EXACT\",\"prefix\":\"PREFIX\"}"
  let specific = (exact : String, prefix : String) => {
    "{\"type\":\"SpecificResource\",\"source\":\"urn:mc:res:01jf2k00000000000000000001\",\"selector\":[" +
    selector.replace(old="EXACT", new=exact).replace(old="PREFIX", new=prefix) +
    "]}"
  }
  @expect.expect_all(s => {
    s.expect(skipped(specific("ok", ""))).to_equal(false)
    s
    .expect(
      skipped(
        "{\"source\":\"urn:mc:res:01jf2k00000000000000000001\",\"selector\":[]}",
      ),
    )
    .to_equal(true)
    s
    .expect(
      skipped(
        "{\"type\":\"OtherTarget\",\"source\":\"urn:mc:res:01jf2k00000000000000000001\",\"selector\":[]}",
      ),
    )
    .to_equal(true)
    s.expect(skipped(specific("", ""))).to_equal(true)
    s.expect(skipped(specific("x".repeat(4097), ""))).to_equal(true)
    s.expect(skipped(specific("ok", "p".repeat(33)))).to_equal(true)
  })
}

///|
test "a binding event has the union encoding and an optional excluded list" {
  let event = binding(
    "01jf2p00000000000000000001",
    "01jf2k00000000000000000001",
    "openspec/changes/add-thing/proposal.md",
    "9f3c0a17b2d44e01",
    excluded=["openspec/changes/archive/2026-12-06-add-thing/proposal.md"],
  )
  let plain = binding(
    "01jf2p00000000000000000002", "01jf2k00000000000000000001", "a.md", "9f3c0a17b2d44e01",
  )
  @expect.expect_all(s => {
    s
    .expect(event.to_line())
    .to_equal(
      "{\"ResourceBound\":{\"event\":\"urn:mc:event:01jf2p00000000000000000001\",\"v\":1,\"at\":\"2026-12-06T14:03:11.250Z\",\"by\":\"human:ana@example.org\",\"resource\":\"urn:mc:res:01jf2k00000000000000000001\",\"location\":{\"InWorkspace\":{\"path\":\"openspec/changes/add-thing/proposal.md\"}},\"fingerprint\":\"fnv1a64:9f3c0a17b2d44e01\",\"excluded\":[\"openspec/changes/archive/2026-12-06-add-thing/proposal.md\"]}}",
    )
    s.expect(plain.to_line().contains("excluded")).to_equal(false)
    s
    .expect(
      @resource.read_binding_log(
        event.to_line() + "\n" + plain.to_line() + "\n",
      ).events(),
    )
    .to_equal([event, plain])
  })
}

///|
test "append_text adds a line feed first when the log does not end with one" {
  @expect.expect_all(s => {
    s.expect(@resource.append_text(last_byte=None, ["a"])).to_equal("a\n")
    s
    .expect(@resource.append_text(last_byte=Some(b'\n'), ["a", "b"]))
    .to_equal("a\nb\n")
    s
    .expect(@resource.append_text(last_byte=Some(b'}'), ["a"]))
    .to_equal("\na\n")
  })
}

///|
test "fold_threads makes threads with nested replies and states" {
  let events = [
    comment(
      "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
    ),
    reply(
      "01jf2m00000000000000000002", "01jf2m00000000000000000004", "01jf2m00000000000000000003",
    ),
    reply(
      "01jf2m00000000000000000005",
      "01jf2m00000000000000000006",
      "01jf2m00000000000000000004",
      by="human:ana@example.org",
    ),
    state("01jf2n00000000000000000001", "01jf2m00000000000000000003", Resolved),
  ]
  let forward = @resource.fold_threads(events)
  let backward = @resource.fold_threads(events.rev())
  let doubled = @resource.fold_threads(events + [events[1]])
  guard forward.threads() is [thread] else { fail("expected one thread") }
  @expect.expect_all(s => {
    s.expect(thread.id()).to_equal(comment_id("01jf2m00000000000000000003"))
    s.expect(thread.state()).to_equal(Resolved)
    s
    .expect(thread.replies().iter().map(r => r.comment().id()).collect())
    .to_equal([
      comment_id("01jf2m00000000000000000004"),
      comment_id("01jf2m00000000000000000006"),
    ])
    s.expect(thread.resource()).to_equal(res("01jf2k00000000000000000001"))
    s.expect(forward.problems()).to_equal([])
    s.expect(backward).to_equal(forward)
    s.expect(doubled).to_equal(forward)
  })
}

///|
test "fold_threads reports damaged logs and keeps going" {
  let events = [
    comment(
      "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
    ),
    comment(
      "01jf2m00000000000000000009",
      "01jf2m00000000000000000003",
      "01jf2k00000000000000000001",
      text="again",
    ),
    reply(
      "01jf2m0000000000000000000a", "01jf2m0000000000000000000b", "01jf2m00000000000000000099",
    ),
    reply(
      "01jf2m0000000000000000000c", "01jf2m0000000000000000000d", "01jf2m0000000000000000000e",
    ),
    reply(
      "01jf2m0000000000000000000f", "01jf2m0000000000000000000e", "01jf2m0000000000000000000d",
    ),
    reply(
      "01jf2m0000000000000000000g", "01jf2m0000000000000000000h", "01jf2m00000000000000000003",
    ),
    state("01jf2n00000000000000000001", "01jf2m0000000000000000000h", Resolved),
  ]
  let result = @resource.fold_threads(events)
  guard result.threads() is [thread] else { fail("expected one thread") }
  @expect.expect_all(s => {
    s.expect(thread.state()).to_equal(Open)
    s
    .expect(thread.root().comment().body().to_text())
    .to_equal("Is this floor too strict?")
    s.expect(thread.replies().length()).to_equal(1)
    s
    .expect(result.problems())
    .to_equal(
      @resource.problem_set([
        DuplicateComment(
          comment=comment_id("01jf2m00000000000000000003"),
          event=event_id("01jf2m00000000000000000009"),
        ),
        ReplyWithoutThread(comment=comment_id("01jf2m0000000000000000000b")),
        ReplyWithoutThread(comment=comment_id("01jf2m0000000000000000000d")),
        ReplyWithoutThread(comment=comment_id("01jf2m0000000000000000000e")),
        StateOfNonRoot(
          event=event_id("01jf2n00000000000000000001"),
          thread=comment_id("01jf2m0000000000000000000h"),
        ),
      ]),
    )
  })
}

///|
test "merge_logs is order-independent and keeps the smallest store" {
  let team = @resource.StoreId("team")
  let workspace = @resource.StoreId::workspace()
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let log_w = @resource.MergedLog::of_store(
    workspace,
    @resource.LogRead(events=[ana]),
  )
  let log_t = @resource.MergedLog::of_store(
    team,
    @resource.LogRead(events=[ana]),
  )
  let a = @resource.merge_logs([log_w, log_t])
  let b = @resource.merge_logs([log_t, log_w])
  @expect.expect_all(s => {
    s.expect(a).to_equal(b)
    s.expect(a.events().iter().map(e => e.store()).collect()).to_equal([team])
    s.expect(a.merge(a)).to_equal(a)
    s.expect(a.merge(@resource.MergedLog::empty())).to_equal(a)
  })
}

///|
test "merge_logs keeps the other stores when one fails" {
  let ana = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
  )
  let extra = @resource.StoreId("extra")
  let merged = @resource.merge_logs([
    @resource.MergedLog::of_store(
      @resource.StoreId::workspace(),
      @resource.LogRead(events=[ana]),
    ),
    @resource.MergedLog::of_failed_store(extra, "disk error"),
  ])
  @expect.expect_all(s => {
    s.expect(merged.comment_events()).to_equal([ana])
    s
    .expect(merged.problems())
    .to_equal([StoreFailed(store=extra, message="disk error")])
  })
}

///|
test "merge_logs resolves a conflict across stores with one problem" {
  let id = "01jf2m00000000000000000001"
  let late = comment(
    id,
    "01jf2m00000000000000000003",
    "01jf2k00000000000000000001",
    text="Z",
  )
  let early = comment(
    id,
    "01jf2m00000000000000000003",
    "01jf2k00000000000000000001",
    text="A longer comment",
  )
  let of = (store : String, event : @resource.CommentEvent) => {
    @resource.MergedLog::of_store(
      @resource.StoreId(store) catch {
        _ => abort("a valid store")
      },
      @resource.LogRead(events=[event]),
    )
  }
  let logs = [of("alpha", late), of("gamma", early), of("beta-local", early)]
  let one = @resource.merge_logs(logs)
  let two = @resource.merge_logs(logs.rev())
  @expect.expect_all(s => {
    s.expect(one).to_equal(two)
    s.expect(one.comment_events()).to_equal([early])
    s
    .expect(one.events().iter().map(e => e.store().to_text()).collect())
    .to_equal(["beta-local"])
    s.expect(one.problems()).to_equal([ConflictingEvent(event=event_id(id))])
  })
}

///|
test "select_store follows the store of the first comment when it is writable" {
  let team = @resource.StoreId("team")
  let archive = @resource.StoreId("archive")
  let workspace = @resource.StoreId::workspace()
  let registry = @resource.StoreRegistry(
    [(workspace, true), (team, true), (archive, false)],
    default_store=workspace,
  )
  let in_team = @resource.MergedLog::of_store(
    team,
    @resource.LogRead(events=[
      comment(
        "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
      ),
    ]),
  )
  let in_archive = @resource.MergedLog::of_store(
    archive,
    @resource.LogRead(events=[
      comment(
        "01jf2m00000000000000000001", "01jf2m00000000000000000003", "01jf2k00000000000000000001",
      ),
    ]),
  )
  let thread = comment_id("01jf2m00000000000000000003")
  @expect.expect_all(s => {
    s.expect(@resource.select_store(registry, in_team, thread~)).to_equal(team)
    s
    .expect(@resource.select_store(registry, in_archive, thread~))
    .to_equal(workspace)
    s.expect(@resource.select_store(registry, in_team)).to_equal(workspace)
  })
}

///|
test "StoreRegistry refuses duplicate stores and a default that is not writable" {
  let workspace = @resource.StoreId::workspace()
  let refused = (stores : Array[(@resource.StoreId, Bool)]) => {
    try {
      ignore(@resource.StoreRegistry(stores, default_store=workspace))
      false
    } catch {
      _ => true
    }
  }
  @expect.expect_all(s => {
    s.expect(refused([(workspace, true)])).to_equal(false)
    s.expect(refused([(workspace, true), (workspace, false)])).to_equal(true)
    s.expect(refused([(workspace, false)])).to_equal(true)
    s.expect(refused([])).to_equal(true)
  })
}

///|
let proposal : String = "openspec/changes/add-thing/proposal.md"

///|
let archived : String = "openspec/changes/archive/2026-12-06-add-thing/proposal.md"

///|
fn resolve_one(
  bindings : Array[@resource.ResourceBound],
  files~ : Array[(String, @resource.FileState)],
  relocated~ : Array[(String, @resource.FileState)] = [],
  search? : @resource.SearchResult,
) -> @resource.Resolutions {
  let current = @resource.current_bindings(bindings)
  let file_map : Map[@resource.WorkspacePath, @resource.FileState] = Map([])
  for file in files {
    file_map[path(file.0)] = file.1
  }
  let moved = ReadOnlyArray::from_array(
    relocated.map(file => (path(file.0), file.1)),
  )
  let relocated_map : Map[
    @resource.ResourceId,
    ReadOnlyArray[(@resource.WorkspacePath, @resource.FileState)],
  ] = Map([])
  for entry in current {
    relocated_map[entry.0] = moved
  }
  @resource.resolve_bindings(
    current,
    @resource.BindingFacts(files=file_map, relocated=relocated_map, search?),
  )
}

///|
let resource_a : String = "01jf2k00000000000000000001"

///|
test "resolve_bindings keeps an unchanged file and an edit at the last path" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let unchanged = resolve_one(log, files=[
    (proposal, Present(fp("9f3c0a17b2d44e01"))),
  ])
  let edited = resolve_one(log, files=[
    (proposal, Present(fp("0000000000000002"))),
  ])
  @expect.expect_all(s => {
    s
    .expect(unchanged.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=false,
        ),
      ),
    )
    s
    .expect(edited.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("0000000000000002"),
          pending=true,
        ),
      ),
    )
  })
}

///|
test "resolve_bindings detaches when a relocator finds the old document at a new path" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let result = resolve_one(
    log,
    files=[(proposal, Present(fp("0000000000000002")))],
    relocated=[(archived, Present(fp("0000000000000003")))],
  )
  let too_large = resolve_one(
    log,
    files=[(proposal, Present(fp("0000000000000002")))],
    relocated=[(archived, TooLarge)],
  )
  let missing = resolve_one(
    log,
    files=[(proposal, Present(fp("0000000000000002")))],
    relocated=[(archived, Missing)],
  )
  @expect.expect_all(s => {
    s
    .expect(result.get(res(resource_a)))
    .to_equal(
      Some(
        Detached(last=Some(path(proposal)), candidates=[
          path(proposal),
          path(archived),
        ]),
      ),
    )
    s
    .expect(too_large.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("0000000000000002"),
          pending=true,
        ),
      ),
    )
    s
    .expect(missing.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("0000000000000002"),
          pending=true,
        ),
      ),
    )
  })
}

///|
test "resolve_bindings does not detach for an excluded relocator file" {
  let log = [
    binding(
      "01jf2p00000000000000000001",
      resource_a,
      proposal,
      "9f3c0a17b2d44e01",
      excluded=[archived],
    ),
  ]
  let result = resolve_one(
    log,
    files=[(proposal, Present(fp("0000000000000002")))],
    relocated=[(archived, Present(fp("0000000000000003")))],
  )
  @expect.expect(result.get(res(resource_a))).to_equal(
    Some(
      Bound(
        path=path(proposal),
        fingerprint=fp("0000000000000002"),
        pending=true,
      ),
    ),
  )
}

///|
test "resolve_bindings keeps a too large file bound with a problem" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let result = resolve_one(log, files=[(proposal, TooLarge)], relocated=[
    (archived, Present(fp("9f3c0a17b2d44e01"))),
  ])
  @expect.expect_all(s => {
    s
    .expect(result.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=false,
        ),
      ),
    )
    s
    .expect(result.problems())
    .to_equal([DocumentTooLarge(resource=res(resource_a), path=path(proposal))])
  })
}

///|
test "resolve_bindings moves a missing file to exactly one candidate" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let by_both = resolve_one(
    log,
    files=[],
    relocated=[(archived, Present(fp("9f3c0a17b2d44e01")))],
    search=@resource.SearchResult(
      [(path(archived), fp("9f3c0a17b2d44e01"))],
      complete=true,
    ),
  )
  let edited_then_archived = resolve_one(
    log,
    files=[],
    relocated=[(archived, Present(fp("0000000000000007")))],
    search=@resource.SearchResult([], complete=true),
  )
  let case_only = resolve_one(
    [
      binding(
        "01jf2p00000000000000000001", resource_a, "docs/Guide.md", "9f3c0a17b2d44e01",
      ),
    ],
    files=[],
    search=@resource.SearchResult(
      [(path("docs/guide.md"), fp("9f3c0a17b2d44e01"))],
      complete=true,
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(by_both.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(archived),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=true,
        ),
      ),
    )
    s
    .expect(edited_then_archived.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path(archived),
          fingerprint=fp("0000000000000007"),
          pending=true,
        ),
      ),
    )
    s
    .expect(case_only.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path("docs/guide.md"),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=true,
        ),
      ),
    )
  })
}

///|
test "resolve_bindings detaches a missing file with zero, two or partial candidates" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let none = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult([], complete=true),
  )
  let two = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult(
      [
        (path("a.md"), fp("9f3c0a17b2d44e01")),
        (path("b.md"), fp("9f3c0a17b2d44e01")),
      ],
      complete=true,
    ),
  )
  let partial = resolve_one(
    log,
    files=[],
    relocated=[(archived, Present(fp("0000000000000007")))],
    search=@resource.SearchResult(
      [(path("docs/copy.md"), fp("9f3c0a17b2d44e01"))],
      complete=false,
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(none.get(res(resource_a)))
    .to_equal(Some(Detached(last=Some(path(proposal)), candidates=[])))
    s
    .expect(two.get(res(resource_a)))
    .to_equal(
      Some(
        Detached(last=Some(path(proposal)), candidates=[
          path("a.md"),
          path("b.md"),
        ]),
      ),
    )
    s
    .expect(partial.get(res(resource_a)))
    .to_equal(
      Some(
        Detached(last=Some(path(proposal)), candidates=[
          path("docs/copy.md"),
          path(archived),
        ]),
      ),
    )
    s
    .expect(partial.problems())
    .to_equal([SearchIncomplete(resource=res(resource_a))])
  })
}

///|
test "LogRead keeps the largest identifier of a record that the removal of duplicates dropped" {
  let event = "01jf2m00000000000000000001"
  // One event identifier: the line with the larger comment identifier sorts later
  // and is dropped, and the binding with the larger resource too.
  let kept = comment(event, "01jf2m00000000000000000003", resource_a)
  let dropped = comment(event, "01jf2z00000000000000000003", resource_a)
  let comments = @resource.read_comment_log(
    dropped.to_line() + "\n" + kept.to_line() + "\n",
  )
  let bound = binding(event, resource_a, proposal, "9f3c0a17b2d44e01")
  let larger = binding(
    event, "01jf2y00000000000000000001", proposal, "9f3c0a17b2d44e01",
  )
  let bindings = @resource.read_binding_log(
    bound.to_line() + "\n" + larger.to_line() + "\n",
  )
  let merged = @resource.dedupe_comment_events([kept, dropped])
  @expect.expect_all(s => {
    s.expect(comments.events()).to_equal([kept])
    s
    .expect(comments.largest_id())
    .to_equal(Some(comment_id("01jf2z00000000000000000003").ulid()))
    s.expect(bindings.events()).to_equal([bound])
    s
    .expect(bindings.largest_id())
    .to_equal(Some(res("01jf2y00000000000000000001").ulid()))
    s.expect(merged.events()).to_equal([kept])
    s
    .expect(merged.largest_id())
    .to_equal(Some(comment_id("01jf2z00000000000000000003").ulid()))
    s.expect(@resource.read_comment_log("").largest_id()).to_equal(None)
  })
}

///|
test "LogRead keeps the largest identifier of a valid last line without a line feed" {
  let first = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000002", resource_a,
  )
  let last = comment(
    "01jf2z00000000000000000001", "01jf2z00000000000000000002", resource_a,
  )
  let comments = @resource.read_comment_log(
    first.to_line() + "\n" + last.to_line(),
  )
  let bound = binding(
    "01jf2m00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
  )
  let later = binding(
    "01jf2y00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
  )
  let bindings = @resource.read_binding_log(
    bound.to_line() + "\n" + later.to_line(),
  )
  @expect.expect_all(s => {
    s.expect(comments.events()).to_equal([first])
    s
    .expect(comments.largest_id())
    .to_equal(Some(comment_id("01jf2z00000000000000000002").ulid()))
    s.expect(bindings.events()).to_equal([bound])
    s
    .expect(bindings.largest_id())
    .to_equal(Some(event_id("01jf2y00000000000000000001").ulid()))
  })
}

///|
test "resolve_bindings takes a search candidate only with the extension of the last path" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let other_extension = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult(
      [(path("notes/proposal.txt"), fp("9f3c0a17b2d44e01"))],
      complete=true,
    ),
  )
  let mixed = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult(
      [
        (path("notes/proposal.txt"), fp("9f3c0a17b2d44e01")),
        (path("notes/proposal.markdown"), fp("9f3c0a17b2d44e01")),
        (path("moved/proposal.md"), fp("9f3c0a17b2d44e01")),
      ],
      complete=true,
    ),
  )
  // The extension compares in ASCII lower case: a change of only the case of
  // the extension is a move.
  let other_case = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult(
      [
        (path("notes/proposal.txt"), fp("9f3c0a17b2d44e01")),
        (path("openspec/changes/add-thing/proposal.MD"), fp("9f3c0a17b2d44e01")),
      ],
      complete=true,
    ),
  )
  let two_cases = resolve_one(
    log,
    files=[],
    search=@resource.SearchResult(
      [
        (path("notes/proposal.Md"), fp("9f3c0a17b2d44e01")),
        (path("moved/proposal.md"), fp("9f3c0a17b2d44e01")),
      ],
      complete=true,
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(other_case.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path("openspec/changes/add-thing/proposal.MD"),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=true,
        ),
      ),
    )
    s
    .expect(two_cases.get(res(resource_a)))
    .to_equal(
      Some(
        Detached(last=Some(path(proposal)), candidates=[
          path("moved/proposal.md"),
          path("notes/proposal.Md"),
        ]),
      ),
    )
    s
    .expect(other_extension.get(res(resource_a)))
    .to_equal(Some(Detached(last=Some(path(proposal)), candidates=[])))
    s
    .expect(mixed.get(res(resource_a)))
    .to_equal(
      Some(
        Bound(
          path=path("moved/proposal.md"),
          fingerprint=fp("9f3c0a17b2d44e01"),
          pending=true,
        ),
      ),
    )
  })
}

///|
test "BindingFacts and Resolutions do not share their maps with the caller" {
  let current = @resource.current_bindings([
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ])
  let files : Map[@resource.WorkspacePath, @resource.FileState] = Map([
    (path(proposal), Present(fp("0000000000000002"))),
  ])
  let relocated : Map[
    @resource.ResourceId,
    ReadOnlyArray[(@resource.WorkspacePath, @resource.FileState)],
  ] = Map([])
  let facts = @resource.BindingFacts(files~, relocated~)
  // Changes of the caller after the construction do not reach the facts.
  files[path(proposal)] = Missing
  relocated[res(resource_a)] = [
    (path(archived), Present(fp("0000000000000003"))),
  ]
  let result = @resource.resolve_bindings(current, facts)
  let expected : @resource.Resolution = Bound(
    path=path(proposal),
    fingerprint=fp("0000000000000002"),
    pending=true,
  )
  let given = result.resolutions()
  given[res(resource_a)] = Detached(last=None, candidates=[])
  @expect.expect_all(s => {
    s.expect(result.get(res(resource_a))).to_equal(Some(expected))
    s.expect(result.resolutions().get(res(resource_a))).to_equal(Some(expected))
  })
}

///|
test "resolve_bindings gives each resource at a shared path its own relocated files" {
  let resource_b = "01jf2m00000000000000000009"
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
    binding(
      "01jf2p00000000000000000002", resource_b, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let current = @resource.current_bindings(log)
  // Only the binding of `resource_a` is old enough for the archive.
  let facts = @resource.BindingFacts(
    files=Map([(path(proposal), Present(fp("0000000000000002")))]),
    relocated=Map([
      (res(resource_a), [(path(archived), Present(fp("0000000000000003")))]),
      (res(resource_b), []),
    ]),
  )
  let result = @resource.resolve_bindings(current, facts)
  @expect.expect_all(s => {
    s
    .expect(result.get(res(resource_a)))
    .to_equal(
      Some(
        Detached(last=Some(path(proposal)), candidates=[
          path(proposal),
          path(archived),
        ]),
      ),
    )
    s
    .expect(result.get(res(resource_b)))
    .to_equal(
      Some(
        Bound(
          path=path(proposal),
          fingerprint=fp("0000000000000002"),
          pending=true,
        ),
      ),
    )
  })
}

///|
test "current_bindings folds the excluded paths in event order" {
  let current = @resource.current_bindings([
    binding(
      "01jf2q00000000000000000001",
      resource_a,
      archived,
      "9f3c0a17b2d44e01",
      excluded=[proposal],
    ),
    binding(
      "01jf2p00000000000000000001",
      resource_a,
      proposal,
      "9f3c0a17b2d44e01",
      excluded=[archived],
    ),
  ])
  let entry = current.get(res(resource_a)).unwrap()
  @expect.expect_all(s => {
    s
    .expect(entry.last().event_id())
    .to_equal(event_id("01jf2q00000000000000000001"))
    s.expect(entry.excluded()).to_equal([path(proposal)])
  })
}

///|
test "workspace_view groups threads and shows threads without a binding" {
  let resource_b = "01jf2m00000000000000000009"
  let resource_c = "01jf2r00000000000000000001"
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
    binding(
      "01jf2p00000000000000000002", resource_b, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let resolutions = resolve_one(log, files=[
    (proposal, Present(fp("9f3c0a17b2d44e01"))),
  ])
  let threads = @resource.fold_threads([
    comment(
      "01jf2m00000000000000000001", "01jf2m00000000000000000003", resource_a,
    ),
    comment(
      "01jf2m00000000000000000002", "01jf2m00000000000000000004", resource_b,
    ),
    comment(
      "01jf2m00000000000000000005", "01jf2m00000000000000000006", resource_c,
    ),
  ])
  let view = @resource.workspace_view(resolutions, threads)
  guard view.documents() is [document] else { fail("expected one document") }
  guard view.detached() is [detached] else { fail("expected one detached") }
  @expect.expect_all(s => {
    s.expect(document.path()).to_equal(path(proposal))
    s.expect(document.resources()).to_equal([res(resource_a), res(resource_b)])
    s.expect(document.threads().length()).to_equal(2)
    s.expect(detached.resource()).to_equal(res(resource_c))
    s.expect(detached.last()).to_equal(None)
    s
    .expect(view.problems())
    .to_equal([ResourceWithoutBinding(resource=res(resource_c))])
    s
    .expect(@resource.resource_at(resolutions, path(proposal)))
    .to_equal(Some(res(resource_a)))
    s
    .expect(@resource.resource_at(resolutions, path("other.md")))
    .to_equal(None)
  })
}

///|
test "pending_bindings lists the bound resources that moved or changed" {
  let log = [
    binding(
      "01jf2p00000000000000000001", resource_a, proposal, "9f3c0a17b2d44e01",
    ),
  ]
  let edited = resolve_one(log, files=[
    (proposal, Present(fp("0000000000000002"))),
  ])
  let unchanged = resolve_one(log, files=[
    (proposal, Present(fp("9f3c0a17b2d44e01"))),
  ])
  @expect.expect_all(s => {
    s
    .expect(@resource.pending_bindings(edited))
    .to_equal([
      {
        resource: res(resource_a),
        path: path(proposal),
        fingerprint: fp("0000000000000002"),
      },
    ])
    s.expect(@resource.pending_bindings(unchanged)).to_equal([])
  })
}

///|
/// The statements that the JSON-LD reader gives for the `comment` value, with each
/// blank node changed to the IRI of its node.
fn jsonld_quads(comment : @resource.Comment) -> Array[@rdf.Quad] raise {
  let parsed = @rdf.parse_jsonld_full(
    @resource.comment_json(comment).stringify(),
    DefaultGraph,
    None,
    @rdf.ContextDocuments::empty(),
    expand_context=@resource.web_annotation_context,
  )
  let oa = "http://www.w3.org/ns/oa#"
  let names : Map[String, String] = Map([])
  for quad in parsed.quads() {
    guard quad.object() is BlankObject(blank) else { continue }
    let predicate = quad.predicate().as_str()
    if predicate == oa + "hasBody" {
      names[blank.as_str()] = "body"
    } else if predicate == oa + "hasTarget" {
      names[blank.as_str()] = "target"
    }
  }
  for quad in parsed.quads() {
    guard quad.subject() is BlankSubject(blank) &&
      quad.predicate() == @rdf.Iri::rdf_type() &&
      quad.object() is IriObject(kind) else {
      continue
    }
    if kind.as_str() == oa + "TextQuoteSelector" {
      names[blank.as_str()] = "selector-1"
    } else if kind.as_str() == oa + "TextPositionSelector" {
      names[blank.as_str()] = "selector-2"
    }
  }
  let rename = (blank : @rdf.BlankNodeId) => {
    @rdf.Iri(
      comment.id().to_text() +
      "#" +
      names.get(blank.as_str()).unwrap_or("unknown"),
    ) catch {
      _ => abort("a valid IRI")
    }
  }
  parsed
  .quads()
  .iter()
  .map(quad => {
    let subject : @rdf.Subject = match quad.subject() {
      BlankSubject(blank) => IriSubject(rename(blank))
      other => other
    }
    let object : @rdf.ObjectTerm = match quad.object() {
      BlankObject(blank) => IriObject(rename(blank))
      other => other
    }
    @rdf.Quad(subject~, predicate=quad.predicate(), object~)
  })
  .collect()
}

///|
fn sorted_quads(quads : ArrayView[@rdf.Quad]) -> Array[@rdf.Quad] {
  let result = quads.to_owned()
  result.sort()
  result
}

///|
test "comment_dataset agrees with the JSON-LD form and has no blank node" {
  let range_comment = @resource.Comment(
    id=comment_id("01jf2m00000000000000000003"),
    target=OnRange(source=res(resource_a), selectors=range_selectors()),
    body=body("Is this floor too strict?"),
  )
  let start_comment = @resource.Comment(
    id=comment_id("01jf2m00000000000000000004"),
    target=OnRange(
      source=res(resource_a),
      selectors=@text.select(
        @text.document_text("Hello world"),
        @text.TextRange(start=0, end=5),
      ),
    ),
    body=body("Start"),
  )
  let reply_comment = @resource.Comment(
    id=comment_id("01jf2m00000000000000000005"),
    target=OnComment(comment_id("01jf2m00000000000000000003")),
    body=body("Reply"),
  )
  let has_blank = (dataset : @rdf.Dataset) => {
    dataset
    .quads()
    .any(quad => {
      quad.subject() is BlankSubject(_) || quad.object() is BlankObject(_)
    })
  }
  @expect.expect_all(s => {
    for comment in [range_comment, start_comment, reply_comment] {
      let projected = @resource.comment_dataset(comment)
      s.expect(has_blank(projected)).to_equal(false)
      s
      .expect(sorted_quads(projected.quads().iter().collect()))
      .to_equal(sorted_quads(jsonld_quads(comment)))
    }
  })
}

///|
test "to_dataset adds the creator as an IRI and the creation time" {
  let event = comment(
    "01jf2m00000000000000000001", "01jf2m00000000000000000003", resource_a,
  )
  let dataset = @resource.to_dataset(event)
  let dcterms = "http://purl.org/dc/terms/"
  let objects = (name : String) => {
    dataset
    .quads()
    .iter()
    .filter(quad => quad.predicate().as_str() == dcterms + name)
    .map(quad => quad.object())
    .collect()
  }
  @expect.expect_all(s => {
    s
    .expect(objects("creator"))
    .to_equal([IriObject(@rdf.Iri("human:ana@example.org"))])
    s
    .expect(objects("created"))
    .to_equal([
      LiteralObject(
        Typed(
          value="2026-12-06T14:03:11.250Z",
          datatype=@rdf.Iri("http://www.w3.org/2001/XMLSchema#dateTime"),
        ),
      ),
    ])
  })
}

///|
test "workspace paths sort in lexicographic order" {
  let paths = [
    @resource.WorkspacePath("bb.md"),
    @resource.WorkspacePath("b/a.md"),
    @resource.WorkspacePath("a/longer/name.md"),
  ]
  paths.sort()
  @expect.expect_all(s => {
    s
    .expect(paths.map(path => path.to_text()))
    .to_equal(["a/longer/name.md", "b/a.md", "bb.md"])
  })
}
