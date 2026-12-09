// The contract of an extension host: limits, digest and load.

///|
fn host_limit_error(
  make : () -> Unit raise @extension.HostLimitError,
) -> @extension.HostLimitError? {
  try {
    make()
    None
  } catch {
    error => Some(error)
  }
}

///|
fn digest_rule(text : String) -> @extension.Sha256DigestRule? {
  try {
    ignore(@extension.Sha256Digest(text))
    None
  } catch {
    InvalidSha256Digest(rule~, ..) => Some(rule)
  }
}

///|
/// A host that gives one fixed call port for each module and keeps the
/// modules that it got.
priv struct FixedHost {
  port : FixedPort
  loaded : Array[@extension.ExtensionModule]
}

///|
impl @extension.ExtensionHost for FixedHost with fn load(self, extension) {
  self.loaded.push(extension)
  Loaded(self.port)
}

///|
test "a declaration with one limit has the default for each other limit" {
  let limits = @extension.HostLimits(memory=@extension.MemoryCeiling(128))
  @expect.expect_all(s => {
    s.expect(limits.memory().mebibytes()).to_equal(128)
    s.expect(limits.memory().pages()).to_equal(2048)
    s.expect(limits.instructions().instructions()).to_equal(4000000000L)
    s.expect(limits.deadline().milliseconds()).to_equal(60000)
    s.expect(limits.total().milliseconds()).to_equal(120000)
  })
}

///|
test "the default limits are 64 MiB, 4000000000 instructions, 60000 ms and 120000 ms" {
  let limits = @extension.HostLimits::default()
  @expect.expect_all(s => {
    s.expect(limits.memory().mebibytes()).to_equal(64)
    s.expect(limits.instructions().instructions()).to_equal(4000000000L)
    s.expect(limits.deadline().milliseconds()).to_equal(60000)
    s.expect(limits.total().milliseconds()).to_equal(120000)
    s.expect(limits).to_equal(@extension.HostLimits())
    s.expect(@extension.DEFAULT_MEMORY_MIB).to_equal(64)
    s.expect(@extension.MAX_MODULE_BYTES).to_equal(64 * 1024 * 1024)
  })
}

///|
test "a limit outside its range raises an error that names the limit and the value" {
  @expect.expect_all(s => {
    s
    .expect(host_limit_error(() => ignore(@extension.MemoryCeiling(4096))))
    .to_equal(
      Some(InvalidHostLimit(limit=Memory, value=4096L, least=1L, most=1024L)),
    )
    s
    .expect(host_limit_error(() => ignore(@extension.CallDeadline(5))))
    .to_equal(
      Some(InvalidHostLimit(limit=Deadline, value=5L, least=100L, most=300000L)),
    )
    s
    .expect(host_limit_error(() => ignore(@extension.MemoryCeiling(0))))
    .to_equal(
      Some(InvalidHostLimit(limit=Memory, value=0L, least=1L, most=1024L)),
    )
    s
    .expect(
      host_limit_error(() => ignore(@extension.InstructionBudget(999999L))),
    )
    .to_equal(
      Some(
        InvalidHostLimit(
          limit=Instructions,
          value=999999L,
          least=1000000L,
          most=20000000000L,
        ),
      ),
    )
    s
    .expect(
      host_limit_error(() => ignore(@extension.InstructionBudget(20000000001L))),
    )
    .to_equal(
      Some(
        InvalidHostLimit(
          limit=Instructions,
          value=20000000001L,
          least=1000000L,
          most=20000000000L,
        ),
      ),
    )
    s
    .expect(host_limit_error(() => ignore(@extension.CallDeadline(300001))))
    .to_equal(
      Some(
        InvalidHostLimit(
          limit=Deadline,
          value=300001L,
          least=100L,
          most=300000L,
        ),
      ),
    )
  })
}

///|
test "each limit accepts the two ends of its range" {
  @expect.expect_all(s => {
    s.expect(@extension.MemoryCeiling(1).mebibytes()).to_equal(1)
    s.expect(@extension.MemoryCeiling(1024).pages()).to_equal(16384)
    s
    .expect(@extension.InstructionBudget(1000000L).instructions())
    .to_equal(1000000L)
    s
    .expect(@extension.InstructionBudget(20000000000L).instructions())
    .to_equal(20000000000L)
    s.expect(@extension.CallDeadline(100).milliseconds()).to_equal(100)
    s.expect(@extension.CallDeadline(300000).milliseconds()).to_equal(300000)
    s.expect(@extension.TotalCallTime(1000).milliseconds()).to_equal(1000)
    s.expect(@extension.TotalCallTime(3600000).milliseconds()).to_equal(3600000)
  })
}

///|
test "the total time of a call port is from 1000 to 3600000 milliseconds" {
  @expect.expect_all(s => {
    s
    .expect(host_limit_error(() => ignore(@extension.TotalCallTime(999))))
    .to_equal(
      Some(
        InvalidHostLimit(
          limit=TotalTime,
          value=999L,
          least=1000L,
          most=3600000L,
        ),
      ),
    )
    s
    .expect(host_limit_error(() => ignore(@extension.TotalCallTime(3600001))))
    .to_equal(
      Some(
        InvalidHostLimit(
          limit=TotalTime,
          value=3600001L,
          least=1000L,
          most=3600000L,
        ),
      ),
    )
    s
    .expect(@extension.TotalCallTime::default().milliseconds())
    .to_equal(@extension.DEFAULT_TOTAL_MS)
  })
}

///|
test "Sha256Digest accepts 64 lower-case hexadecimal digits" {
  let text = "9f2c" + repeat("0", 56) + "ab1e"
  let digest = @extension.Sha256Digest(text)
  @expect.expect_all(s => {
    s.expect(digest.as_str()).to_equal(text)
    s.expect("\{digest}").to_equal(text)
    s.expect(digest_rule(repeat("a", 64))).to_equal(None)
    s.expect(digest_rule(repeat("0", 64))).to_equal(None)
  })
}

///|
test "Sha256Digest refuses each text that breaks a rule" {
  @expect.expect_all(s => {
    s.expect(digest_rule("")).to_equal(Some(WrongLength))
    s.expect(digest_rule(repeat("a", 63))).to_equal(Some(WrongLength))
    s.expect(digest_rule(repeat("a", 65))).to_equal(Some(WrongLength))
    s
    .expect(digest_rule(repeat("a", 63) + "A"))
    .to_equal(Some(InvalidCharacter))
    s
    .expect(digest_rule(repeat("a", 63) + "g"))
    .to_equal(Some(InvalidCharacter))
    s
    .expect(digest_rule("sha256:" + repeat("a", 57)))
    .to_equal(Some(InvalidCharacter))
    s
    .expect(digest_rule(repeat("a", 63) + " "))
    .to_equal(Some(InvalidCharacter))
  })
}

///|
test "Sha256Digest of a hash is the text of its 32 bytes" {
  let hash = Bytes::makei(32, index => index.to_byte())
  let digest = @extension.Sha256Digest::of_hash(hash)
  let short : @extension.Sha256DigestRule? = try {
    ignore(@extension.Sha256Digest::of_hash(b"\x01\x02"))
    None
  } catch {
    InvalidSha256Digest(rule~, ..) => Some(rule)
  }
  @expect.expect_all(s => {
    s
    .expect(digest.as_str())
    .to_equal(
      "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f",
    )
    s.expect(digest).to_equal(@extension.Sha256Digest(digest.as_str()))
    s.expect(short).to_equal(Some(WrongLength))
  })
}

///|
test "a host in a different package gives a loaded extension through the contract" {
  let port : FixedPort = {
    answer: Ok(b"{\"parts\":[]}"),
    stopped: None,
    calls: Ref(0),
  }
  let fixed : FixedHost = { port, loaded: [], }
  let host : &@extension.ExtensionHost = fixed
  let digest = @extension.Sha256Digest(repeat("a", 64))
  let limits = @extension.HostLimits(deadline=@extension.CallDeadline(200))
  let state = host.load(
    @extension.ExtensionModule(
      make_name("team-notes"),
      b"\x00asm",
      digest~,
      limits~,
    ),
  )
  let plain = @extension.ExtensionModule(make_name("team-score"), b"")
  let reply = match state {
    Loaded(loaded) =>
      try loaded.call(@extension.ExportName::outline(), b"{}") catch {
        _ => b"error"
      } noraise {
        bytes => bytes
      }
    Unavailable(_) => b"unavailable"
  }
  @expect.expect_all(s => {
    s.expect(state_text(Some(state))).to_equal("loaded")
    s.expect(reply == b"{\"parts\":[]}").to_be_true()
    s.expect(port.calls.val).to_equal(1)
    s.expect(fixed.loaded.length()).to_equal(1)
    s.expect(fixed.loaded[0].name.as_str()).to_equal("team-notes")
    s.expect(fixed.loaded[0].bytes == b"\x00asm").to_be_true()
    s.expect(fixed.loaded[0].digest).to_equal(Some(digest))
    s.expect(fixed.loaded[0].limits).to_equal(limits)
    s.expect(plain.digest).to_equal(None)
    s.expect(plain.limits).to_equal(@extension.HostLimits::default())
  })
}

///|
test "a program without a host has two declarations as unavailable" {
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
