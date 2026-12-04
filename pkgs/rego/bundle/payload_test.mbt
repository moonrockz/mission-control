///|
fn definition() -> @policy.ModuleDefinition raise {
  @policy.ModuleDefinition(
    sources=["package demo\nr := h(1)", "package other\n# é😀"],
    entrypoints=[@policy.Entrypoint("demo/r"), @policy.Entrypoint("demo")],
    host_builtins=[
      @policy.HostSignature(@builtins.BuiltinName("h"), @policy.HostArity(1)),
    ],
    step_budget=@vm.StepBudget(2147483647),
  )
}

///|
/// The text of the error of a decode, or the text `no error`.
fn decode_error(payload : BytesView) -> String {
  try @bundle.decode_payload(payload) catch {
    error => "\{error}"
  } noraise {
    _ => "no error"
  }
}

///|
/// The bytes with one byte changed.
fn changed(bytes : Bytes, index : Int32, byte : Byte) -> Bytes {
  Bytes::makei(bytes.length(), at => if at == index { byte } else { bytes[at] })
}

///|
test "a payload gives the same definition back" {
  let payload = @bundle.encode_payload(definition())
  assert_eq(@bundle.decode_payload(payload), definition())
  assert_eq(
    @bundle.payload_length(payload[:@bundle.payload_header_length]),
    payload.length(),
  )
}

///|
test "each shorter payload is an error" {
  let payload = @bundle.encode_payload(definition())
  for length in 0..<payload.length() {
    assert_eq(
      decode_error(payload[:length]),
      "the payload is not complete: it has \{length} bytes",
    )
  }
}

///|
test "bytes after the payload are an error" {
  let payload = @bundle.encode_payload(definition())
  let longer = payload + b"\x00"
  assert_eq(
    decode_error(longer),
    "the payload has more than its fields: \{longer.length()} bytes",
  )
  // The header has the new length, and the fields end before it.
  let length = (longer.length() - 8).to_byte()
  assert_eq(
    decode_error(changed(longer, 4, length)),
    "the payload has more than its fields: \{longer.length()} bytes",
  )
}

///|
test "another version is an error" {
  let payload = @bundle.encode_payload(definition())
  assert_eq(
    decode_error(changed(payload, 0, 2)),
    "the payload has version 2, and not 1",
  )
}

///|
test "a field must be valid for its type" {
  let empty = @policy.ModuleDefinition(sources=["\u{0}"], entrypoints=[])
  let payload = @bundle.encode_payload(empty)
  // The source is the byte after the header, the count and its length.
  assert_eq(
    decode_error(changed(payload, 16, 0xff)),
    "a text of the payload is not UTF-8",
  )
  // The last 4 bytes are the budget.
  let no_budget = [0, 1, 2, 3].fold(init=payload, (bytes, index) => {
    changed(bytes, payload.length() - 1 - index, 0)
  })
  assert_eq(
    decode_error(no_budget),
    "a field of the payload is not valid: step budget must be positive, got 0",
  )
}
