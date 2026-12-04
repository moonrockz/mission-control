///|
/// The version of the format that this package writes and reads.
let payload_version : UInt32 = 1

///|
/// The number of bytes before the body: the version and the length of the body.
pub let payload_header_length : Int32 = 8

///|
/// The address of the payload in the memory of a policy module. The module uses
/// the bytes before it for abort messages.
pub let payload_address : UInt32 = 1024

///|
/// Raised when bytes are not the payload of a policy module.
#derive(Eq, Debug)
pub(all) suberror PayloadError {
  /// The bytes end before the payload ends.
  ShortPayload(length~ : Int32)
  /// Bytes follow the last field.
  LongPayload(length~ : Int32)
  /// The format has another version.
  UnknownPayloadVersion(UInt32)
  /// A text is not UTF-8.
  InvalidPayloadText
  /// A field breaks the rules of its type.
  InvalidPayloadField(message~ : String)
}

///|
pub impl Show for PayloadError with fn output(self, logger) {
  match self {
    ShortPayload(length~) =>
      logger.write_string("the payload is not complete: it has \{length} bytes")
    LongPayload(length~) =>
      logger.write_string(
        "the payload has more than its fields: \{length} bytes",
      )
    UnknownPayloadVersion(version) =>
      logger.write_string(
        "the payload has version \{version}, and not \{payload_version}",
      )
    InvalidPayloadText =>
      logger.write_string("a text of the payload is not UTF-8")
    InvalidPayloadField(message~) =>
      logger.write_string("a field of the payload is not valid: \{message}")
  }
}

///|
/// The definition as bytes. Each number has 4 bytes, with the lowest one first,
/// and each list and each text starts with its length.
///
/// ```text
/// version, length of the body
/// body: sources, entrypoints, host builtins (arguments and name), step budget
/// ```
pub fn encode_payload(definition : @policy.ModuleDefinition) -> Bytes {
  let body = @buffer.Buffer()
  let write_length = (length : Int32) => {
    body.write_uint_le(length.reinterpret_as_uint())
  }
  let write_text = (text : String) => {
    let bytes = @utf8.encode(text)
    write_length(bytes.length())
    body.write_bytesview(bytes)
  }
  write_length(definition.sources().length())
  for source in definition.sources() {
    write_text(source)
  }
  write_length(definition.entrypoints().length())
  for entrypoint in definition.entrypoints() {
    write_text(entrypoint.to_string())
  }
  write_length(definition.host_builtins().length())
  for signature in definition.host_builtins() {
    write_length(signature.arity().to_int())
    write_text(signature.name().to_string())
  }
  write_length(definition.step_budget().limit())
  let body = body.to_bytes()
  let payload = @buffer.Buffer(capacity=payload_header_length + body.length())
  payload.write_uint_le(payload_version)
  payload.write_uint_le(body.length().reinterpret_as_uint())
  payload.write_bytesview(body)
  payload.to_bytes()
}

///|
/// The number of bytes of the payload that starts with this header.
pub fn payload_length(header : BytesView) -> Int32 raise PayloadError {
  let fields : PayloadFields = { bytes: header, next: 0, }
  let version = fields.number()
  guard version == payload_version else { raise UnknownPayloadVersion(version) }
  let body = fields.length()
  if body > @int.MAX_VALUE - payload_header_length {
    raise ShortPayload(length=header.length())
  }
  payload_header_length + body
}

///|
/// The definition of these bytes, which are one payload.
pub fn decode_payload(
  payload : BytesView,
) -> @policy.ModuleDefinition raise PayloadError {
  let length = payload_length(payload)
  if length > payload.length() {
    raise ShortPayload(length=payload.length())
  }
  if length < payload.length() {
    raise LongPayload(length=payload.length())
  }
  let fields : PayloadFields = { bytes: payload, next: payload_header_length, }
  let sources = fields.list(() => fields.text())
  let entrypoints = fields.list(() => {
    let text = fields.text()
    @policy.Entrypoint(text) catch {
      error => raise InvalidPayloadField(message="\{error}")
    }
  })
  let host_builtins = fields.list(() => {
    let count = fields.number().reinterpret_as_int()
    let name = fields.text()
    let arity = @policy.HostArity(count) catch {
      error => raise InvalidPayloadField(message="\{error}")
    }
    let name = @builtins.BuiltinName(name) catch {
      error => raise InvalidPayloadField(message="\{error}")
    }
    @policy.HostSignature(name, arity)
  })
  let limit = fields.number().reinterpret_as_int()
  let step_budget = @vm.StepBudget(limit) catch {
    error => raise InvalidPayloadField(message="\{error}")
  }
  if fields.next < payload.length() {
    raise LongPayload(length=payload.length())
  }
  @policy.ModuleDefinition(sources~, entrypoints~, host_builtins~, step_budget~)
}

///|
/// Reads the fields from the start to the end.
priv struct PayloadFields {
  bytes : BytesView
  mut next : Int32
}

///|
fn PayloadFields::take(
  self : PayloadFields,
  length : Int32,
) -> BytesView raise PayloadError {
  // A length that is too large for an `Int32` is negative.
  guard length >= 0 && length <= self.bytes.length() - self.next else {
    raise ShortPayload(length=self.bytes.length())
  }
  let start = self.next
  self.next += length
  self.bytes[start:self.next]
}

///|
fn PayloadFields::number(self : PayloadFields) -> UInt32 raise PayloadError {
  guard self.take(4) is [u32le(number), ..] else {
    raise ShortPayload(length=self.bytes.length())
  }
  number
}

///|
/// A number that an `Int32` can have.
fn PayloadFields::length(self : PayloadFields) -> Int32 raise PayloadError {
  let length = self.number().reinterpret_as_int()
  guard length >= 0 else { raise ShortPayload(length=self.bytes.length()) }
  length
}

///|
fn PayloadFields::text(self : PayloadFields) -> String raise PayloadError {
  let bytes = self.take(self.length())
  @utf8.decode(bytes) catch {
    _ => raise InvalidPayloadText
  }
}

///|
fn[T] PayloadFields::list(
  self : PayloadFields,
  item : () -> T raise PayloadError,
) -> Array[T] raise PayloadError {
  let items : Array[T] = []
  for _ in 0..<self.length() {
    items.push(item())
  }
  items
}
