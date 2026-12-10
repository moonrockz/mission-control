// Pure four-target worker pipe framing, versioned Hello handshake, and
// single-key constructor JSON envelopes (IPC-1, P1-3, P3-3, P3-5). Performs no
// I/O.

///|
/// Validated directory walk limits forwarded from hub to worker (IPC-1, P1-3).
#derive(Eq, Debug)
pub struct WorkerSearchLimits {
  priv levels : Int32
  priv folders : Int32
  priv files : Int32
}

///|
/// Constructs validated `WorkerSearchLimits`, rejecting negative values.
pub fn WorkerSearchLimits::WorkerSearchLimits(
  levels~ : Int32 = 32,
  folders~ : Int32 = 8_192,
  files~ : Int32 = 4_096,
) -> WorkerSearchLimits raise WorkerConfigError {
  if levels < 0 {
    raise InvalidSearchLimit(field=Levels, value=levels)
  }
  if folders < 0 {
    raise InvalidSearchLimit(field=Folders, value=folders)
  }
  if files < 0 {
    raise InvalidSearchLimit(field=Files, value=files)
  }
  { levels, folders, files, }
}

///|
/// Default server search limits (32 levels, 8192 folders, 4096 files).
pub fn WorkerSearchLimits::default() -> WorkerSearchLimits {
  { levels: 32, folders: 8_192, files: 4_096, }
}

///|
/// Maximum directory depth allowed during workspace walks.
pub fn WorkerSearchLimits::levels(self : WorkerSearchLimits) -> Int32 {
  self.levels
}

///|
/// Maximum folder count allowed during workspace walks.
pub fn WorkerSearchLimits::folders(self : WorkerSearchLimits) -> Int32 {
  self.folders
}

///|
/// Maximum file count allowed during workspace walks.
pub fn WorkerSearchLimits::files(self : WorkerSearchLimits) -> Int32 {
  self.files
}

///|
/// Hub-resolved analysis call payload sent over the worker pipe (IPC-1, P1-3).
#derive(Eq, Debug)
pub(all) struct WorkerCallRequest {
  op : WorkerOp
  workspace_id : @app.WorkspaceId
  real_root : FolderPath
  host_env : HostEnv
  project_extensions : ProjectExtensions
  classifier_limits : @packs.RegoClassifierLimits
  rule_plan_limits : RulePlanLimits
  search_limits : WorkerSearchLimits
  generation : WorkerGeneration
  force_rehash : Bool
  payload : Json
}

///|
/// Framed hub-to-worker request envelope (`Hello` always carries wire `id = 0`;
/// `Call` carries a validated positive `CallId`).
#derive(Eq, Debug)
pub(all) enum WorkerRequestEnvelope {
  Hello(protocol_version~ : ProtocolVersion, app_version~ : String)
  Call(id~ : CallId, request~ : WorkerCallRequest)
}

///|
/// Reply payload for a worker analysis call (`Ok`, `Refusal`, or `Error`).
#derive(Eq, Debug)
pub(all) enum WorkerReply {
  Ok(Json)
  Refusal(String)
  Error(String)
}

///|
/// Framed worker-to-hub reply envelope (`HelloAck` always carries wire `id = 0`;
/// `Reply` carries the matching positive `CallId`).
#derive(Eq, Debug)
pub(all) enum WorkerReplyEnvelope {
  HelloAck(protocol_version~ : ProtocolVersion, app_version~ : String)
  Reply(id~ : CallId, reply~ : WorkerReply)
}

///|
/// Raised when encoding or decoding a length-prefixed pipe frame fails.
#derive(Eq, Debug)
pub(all) suberror WorkerFrameError {
  EmptyFrame
  FrameTooLarge(byte_length~ : Int32, limit~ : FrameByteLimit)
  TruncatedHeader(actual_bytes~ : Int32)
}

///|
/// Raised when encoding or decoding a worker JSON envelope fails.
#derive(Eq, Debug)
pub(all) suberror WorkerCodecError {
  InvalidUtf8(String)
  InvalidJson(String)
  InvalidEnvelope(String)
}

///|
/// Raised when a worker `HelloAck` does not match the hub's protocol or app
/// version (IPC-1, P3-3).
#derive(Eq, Debug)
pub(all) suberror WorkerHandshakeError {
  UnexpectedReply(String)
  ProtocolVersionMismatch(
    expected~ : ProtocolVersion,
    actual~ : ProtocolVersion,
  )
  AppVersionMismatch(expected~ : String, actual~ : String)
}

///|
/// Open-closed codec trait for worker pipe request and reply payloads (IPC-1).
pub(open) trait WorkerCodec {
  fn encode_request(Self, WorkerRequestEnvelope) -> Bytes raise WorkerCodecError
  fn decode_request(Self, BytesView) -> WorkerRequestEnvelope raise WorkerCodecError
  fn encode_reply(Self, WorkerReplyEnvelope) -> Bytes raise WorkerCodecError
  fn decode_reply(Self, BytesView) -> WorkerReplyEnvelope raise WorkerCodecError
}

///|
/// Default UTF-8 JSON codec using single-key constructor wrappers.
pub struct JsonWorkerCodec {}

///|
/// Constructs a `JsonWorkerCodec`.
pub fn JsonWorkerCodec::JsonWorkerCodec() -> JsonWorkerCodec {
  JsonWorkerCodec::{ }
}

///|
/// Encodes a payload with a 4-byte big-endian unsigned length prefix, rejecting
/// empty frames or payloads exceeding `limit`.
pub fn encode_frame(
  payload : Bytes,
  limit : FrameByteLimit,
) -> Bytes raise WorkerFrameError {
  let len = payload.length()
  if len <= 0 {
    raise EmptyFrame
  }
  if len > limit.to_int() {
    raise FrameTooLarge(byte_length=len, limit~)
  }
  let buf = Buffer(capacity=4 + len)
  buf.write_byte(((len >> 24) & 0xff).to_byte())
  buf.write_byte(((len >> 16) & 0xff).to_byte())
  buf.write_byte(((len >> 8) & 0xff).to_byte())
  buf.write_byte((len & 0xff).to_byte())
  buf.write_bytesview(payload[:])
  buf.to_bytes()
}

///|
/// Decodes a 4-byte big-endian frame length header and validates it against
/// `limit`.
pub fn decode_frame_header(
  header : BytesView,
  limit : FrameByteLimit,
) -> Int32 raise WorkerFrameError {
  if header.length() < 4 {
    raise TruncatedHeader(actual_bytes=header.length())
  }
  let b0 = header[0].to_int().to_uint64()
  let b1 = header[1].to_int().to_uint64()
  let b2 = header[2].to_int().to_uint64()
  let b3 = header[3].to_int().to_uint64()
  let raw_len : UInt64 = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  if raw_len == 0UL {
    raise EmptyFrame
  }
  if raw_len > limit.to_int().to_uint64() {
    let clamped = if raw_len > 2_147_483_647UL {
      2_147_483_647
    } else {
      raw_len.to_int()
    }
    raise FrameTooLarge(byte_length=clamped, limit~)
  }
  raw_len.to_int()
}

///|
/// Extracts all complete length-prefixed frames from `buffer`, returning
/// `(frames, remaining_bytes)` so partial reads across arbitrary chunk
/// boundaries decode cleanly.
pub fn extract_frames(
  buffer : Bytes,
  limit : FrameByteLimit,
) -> (ReadOnlyArray[Bytes], Bytes) raise WorkerFrameError {
  let frames : Array[Bytes] = []
  let mut offset = 0
  let total = buffer.length()
  while total - offset >= 4 {
    let frame_len = decode_frame_header(buffer[offset:offset + 4], limit)
    if total - offset - 4 < frame_len {
      break
    }
    let start = offset + 4
    let end = start + frame_len
    frames.push(buffer[start:end].to_owned())
    offset = end
  }
  let rest = if offset == 0 {
    buffer
  } else if offset >= total {
    b""
  } else {
    buffer[offset:total].to_owned()
  }
  (ReadOnlyArray::from_array(frames), rest)
}

///|
/// Verifies that a worker's `HelloAck` reply envelope matches the hub's
/// protocol version and application version (IPC-1, P3-3).
pub fn verify_hello_ack(
  expected_protocol : ProtocolVersion,
  expected_app_version : String,
  envelope : WorkerReplyEnvelope,
) -> Unit raise WorkerHandshakeError {
  match envelope {
    HelloAck(protocol_version~, app_version~) => {
      if protocol_version != expected_protocol {
        raise ProtocolVersionMismatch(
          expected=expected_protocol,
          actual=protocol_version,
        )
      }
      if app_version != expected_app_version {
        raise AppVersionMismatch(
          expected=expected_app_version,
          actual=app_version,
        )
      }
    }
    Reply(reply=Ok(_), ..) => raise UnexpectedReply("Ok")
    Reply(reply=Refusal(msg), ..) => raise UnexpectedReply("Refusal: \{msg}")
    Reply(reply=Error(msg), ..) => raise UnexpectedReply("Error: \{msg}")
  }
}

///|
fn platform_to_json(platform : Platform) -> Json {
  match platform {
    Linux => Json::string("Linux")
    MacOs => Json::string("MacOs")
    Windows => Json::string("Windows")
  }
}

///|
fn platform_from_json(json : Json) -> Platform raise WorkerCodecError {
  match json {
    String("Linux") => Linux
    String("MacOs") => MacOs
    String("Windows") => Windows
    _ => raise InvalidEnvelope("invalid platform value")
  }
}

///|
fn project_extensions_to_json(permit : ProjectExtensions) -> Json {
  match permit {
    Allow => Json::string("Allow")
    Deny => Json::string("Deny")
  }
}

///|
fn project_extensions_from_json(
  json : Json,
) -> ProjectExtensions raise WorkerCodecError {
  match json {
    String("Allow") => Allow
    String("Deny") => Deny
    _ => raise InvalidEnvelope("invalid project_extensions value")
  }
}

///|
fn host_env_to_json(env : HostEnv) -> Json {
  let vars : Array[Json] = []
  for pair in env.env_vars {
    vars.push(Json::array([Json::string(pair.0), Json::string(pair.1)]))
  }
  let map : Map[String, Json] = Map([
    ("platform", platform_to_json(env.platform)),
    (
      "system_config_dir",
      match env.system_config_dir {
        Some(p) => Json::string(p.to_string())
        None => Json::null()
      },
    ),
    (
      "user_config_dir",
      match env.user_config_dir {
        Some(p) => Json::string(p.to_string())
        None => Json::null()
      },
    ),
    ("env_vars", Json::array(vars)),
  ])
  Json::object(map)
}

///|
fn require_object(
  json : Json,
  context : String,
) -> Map[String, Json] raise WorkerCodecError {
  match json {
    Object(map) => map
    _ => raise InvalidEnvelope("expected object for \{context}")
  }
}

///|
fn require_field(
  map : Map[String, Json],
  key : String,
  context : String,
) -> Json raise WorkerCodecError {
  match map.get(key) {
    Some(value) => value
    None => raise InvalidEnvelope("missing field `\{key}` in \{context}")
  }
}

///|
fn require_json_string(
  map : Map[String, Json],
  key : String,
  context : String,
) -> String raise WorkerCodecError {
  match require_field(map, key, context) {
    String(s) => s
    _ => raise InvalidEnvelope("expected string for `\{key}` in \{context}")
  }
}

///|
fn require_bool(
  map : Map[String, Json],
  key : String,
  context : String,
) -> Bool raise WorkerCodecError {
  match require_field(map, key, context) {
    True => true
    False => false
    _ => raise InvalidEnvelope("expected bool for `\{key}` in \{context}")
  }
}

///|
fn require_int64(
  map : Map[String, Json],
  key : String,
  context : String,
) -> Int64 raise WorkerCodecError {
  match require_field(map, key, context) {
    Number(n, ..) => {
      let i = n.to_int64()
      if i.to_double() != n {
        raise InvalidEnvelope("expected integer for `\{key}` in \{context}")
      }
      i
    }
    _ => raise InvalidEnvelope("expected integer for `\{key}` in \{context}")
  }
}

///|
fn require_int32(
  map : Map[String, Json],
  key : String,
  context : String,
) -> Int32 raise WorkerCodecError {
  let v = require_int64(map, key, context)
  if v < -2_147_483_648L || v > 2_147_483_647L {
    raise InvalidEnvelope(
      "integer out of Int32 range for `\{key}` in \{context}",
    )
  }
  v.to_int()
}

///|
fn optional_folder_from_json(
  json : Json,
  platform : Platform,
  field : String,
) -> FolderPath? raise WorkerCodecError {
  match json {
    Null => None
    String(path) => {
      let folder = FolderPath::FolderPath(path, platform) catch {
        _ => raise InvalidEnvelope("invalid FolderPath in `\{field}`")
      }
      Some(folder)
    }
    _ => raise InvalidEnvelope("expected string or null for `\{field}`")
  }
}

///|
fn host_env_from_json(json : Json) -> HostEnv raise WorkerCodecError {
  let map = require_object(json, "host_env")
  let platform = platform_from_json(require_field(map, "platform", "host_env"))
  let system_config_dir = optional_folder_from_json(
    require_field(map, "system_config_dir", "host_env"),
    platform,
    "system_config_dir",
  )
  let user_config_dir = optional_folder_from_json(
    require_field(map, "user_config_dir", "host_env"),
    platform,
    "user_config_dir",
  )
  let vars_json = match require_field(map, "env_vars", "host_env") {
    Array(items) => items
    _ => raise InvalidEnvelope("expected array for `env_vars` in host_env")
  }
  let vars : Array[(String, String)] = []
  for item in vars_json {
    match item {
      Array([String(k), String(v)]) => vars.push((k, v))
      _ =>
        raise InvalidEnvelope("expected [key, value] string pair in env_vars")
    }
  }
  {
    platform,
    system_config_dir,
    user_config_dir,
    env_vars: ReadOnlyArray::from_array(vars),
  }
}

///|
fn classifier_limits_to_json(limits : @packs.RegoClassifierLimits) -> Json {
  Json::object(
    Map([
      (
        "per_classifier_steps",
        Json::number(limits.per_classifier_steps().to_double()),
      ),
      ("total_view_steps", Json::number(limits.total_view_steps().to_double())),
      (
        "max_fact_objects_base",
        Json::number(limits.max_fact_objects_base().to_double()),
      ),
      (
        "max_code_points_base",
        Json::number(limits.max_code_points_base().to_double()),
      ),
    ]),
  )
}

///|
fn classifier_limits_from_json(
  json : Json,
) -> @packs.RegoClassifierLimits raise WorkerCodecError {
  let map = require_object(json, "classifier_limits")
  let per_classifier_steps = require_int32(
    map, "per_classifier_steps", "classifier_limits",
  )
  let total_view_steps = require_int64(
    map, "total_view_steps", "classifier_limits",
  )
  let max_fact_objects_base = require_int32(
    map, "max_fact_objects_base", "classifier_limits",
  )
  let max_code_points_base = require_int32(
    map, "max_code_points_base", "classifier_limits",
  )
  @packs.RegoClassifierLimits(
    per_classifier_steps~,
    total_view_steps~,
    max_fact_objects_base~,
    max_code_points_base~,
  ) catch {
    error => raise InvalidEnvelope("invalid classifier_limits: \{error}")
  }
}

///|
fn rule_plan_limits_to_json(limits : RulePlanLimits) -> Json {
  Json::object(
    Map([
      (
        "max_fixture_files",
        Json::number(limits.max_fixture_files().to_double()),
      ),
      (
        "max_fixture_bytes",
        Json::number(limits.max_fixture_bytes().to_double()),
      ),
      (
        "max_rego_test_steps",
        Json::number(limits.max_rego_test_steps().to_double()),
      ),
      ("max_reply_bytes", Json::number(limits.max_reply_bytes().to_double())),
      (
        "max_extension_loads",
        Json::number(limits.max_extension_loads().to_double()),
      ),
    ]),
  )
}

///|
fn rule_plan_limits_from_json(
  json : Json,
) -> RulePlanLimits raise WorkerCodecError {
  let map = require_object(json, "rule_plan_limits")
  let max_fixture_files = require_int32(
    map, "max_fixture_files", "rule_plan_limits",
  )
  let max_fixture_bytes = require_int64(
    map, "max_fixture_bytes", "rule_plan_limits",
  )
  let max_rego_test_steps = require_int64(
    map, "max_rego_test_steps", "rule_plan_limits",
  )
  let max_reply_bytes = require_int64(
    map, "max_reply_bytes", "rule_plan_limits",
  )
  let max_extension_loads = require_int32(
    map, "max_extension_loads", "rule_plan_limits",
  )
  RulePlanLimits(
    max_fixture_files~,
    max_fixture_bytes~,
    max_rego_test_steps~,
    max_reply_bytes~,
    max_extension_loads~,
  ) catch {
    error =>
      raise InvalidEnvelope(
        "invalid rule_plan_limits: \{@debug.to_string(error)}",
      )
  }
}

///|
fn search_limits_to_json(limits : WorkerSearchLimits) -> Json {
  Json::object(
    Map([
      ("levels", Json::number(limits.levels().to_double())),
      ("folders", Json::number(limits.folders().to_double())),
      ("files", Json::number(limits.files().to_double())),
    ]),
  )
}

///|
fn search_limits_from_json(
  json : Json,
) -> WorkerSearchLimits raise WorkerCodecError {
  let map = require_object(json, "search_limits")
  let levels = require_int32(map, "levels", "search_limits")
  let folders = require_int32(map, "folders", "search_limits")
  let files = require_int32(map, "files", "search_limits")
  WorkerSearchLimits(levels~, folders~, files~) catch {
    error =>
      raise InvalidEnvelope("invalid search_limits: \{@debug.to_string(error)}")
  }
}

///|
/// Encodes a `WorkerRequestEnvelope` as JSON using single-key constructor
/// wrappers (`{"Hello": {...}}`, `{"Call": {...}}`).
pub fn worker_request_to_json(envelope : WorkerRequestEnvelope) -> Json {
  let (id_val, msg_json) = match envelope {
    Hello(protocol_version~, app_version~) =>
      (
        0L,
        Json::object(
          Map([
            (
              "Hello",
              Json::object(
                Map([
                  (
                    "protocol_version",
                    Json::number(protocol_version.to_int().to_double()),
                  ),
                  ("app_version", Json::string(app_version)),
                ]),
              ),
            ),
          ]),
        ),
      )
    Call(id~, request=req) =>
      (
        id.to_int64(),
        Json::object(
          Map([
            (
              "Call",
              Json::object(
                Map([
                  ("op", Json::string(req.op.wire_name())),
                  (
                    "workspace_id",
                    Json::string(Show::to_string(req.workspace_id)),
                  ),
                  ("real_root", Json::string(req.real_root.to_string())),
                  ("host_env", host_env_to_json(req.host_env)),
                  (
                    "project_extensions",
                    project_extensions_to_json(req.project_extensions),
                  ),
                  (
                    "classifier_limits",
                    classifier_limits_to_json(req.classifier_limits),
                  ),
                  (
                    "rule_plan_limits",
                    rule_plan_limits_to_json(req.rule_plan_limits),
                  ),
                  ("search_limits", search_limits_to_json(req.search_limits)),
                  (
                    "generation",
                    Json::number(req.generation.to_int64().to_double()),
                  ),
                  ("force_rehash", Json::boolean(req.force_rehash)),
                  ("payload", req.payload),
                ]),
              ),
            ),
          ]),
        ),
      )
  }
  Json::object(
    Map([("id", Json::number(id_val.to_double())), ("message", msg_json)]),
  )
}

///|
/// Decodes a `WorkerRequestEnvelope` from JSON.
pub fn worker_request_from_json(
  json : Json,
) -> WorkerRequestEnvelope raise WorkerCodecError {
  let root = require_object(json, "request envelope")
  let id_val = require_int64(root, "id", "request envelope")
  let msg_obj = require_object(
    require_field(root, "message", "request envelope"),
    "request message union",
  )
  guard msg_obj.length() == 1 else {
    raise InvalidEnvelope("expected single-key constructor wrapper in message")
  }
  if msg_obj.get("Hello") is Some(body) {
    if id_val != 0L {
      raise InvalidEnvelope("Hello envelope must carry id 0")
    }
    let m = require_object(body, "Hello")
    let raw_ver = require_int32(m, "protocol_version", "Hello")
    let protocol_version = ProtocolVersion(raw_ver) catch {
      _ => raise InvalidEnvelope("invalid protocol_version in Hello")
    }
    let app_version = require_json_string(m, "app_version", "Hello")
    Hello(protocol_version~, app_version~)
  } else if msg_obj.get("Call") is Some(body) {
    let id = CallId(id_val) catch {
      _ => raise InvalidEnvelope("Call envelope id must be >= 1")
    }
    let m = require_object(body, "Call")
    let op_name = require_json_string(m, "op", "Call")
    let op = match WorkerOp::parse(op_name) {
      Some(v) => v
      None => raise InvalidEnvelope("unknown worker op `\{op_name}`")
    }
    let raw_ws_id = require_json_string(m, "workspace_id", "Call")
    let workspace_id = @app.WorkspaceId(raw_ws_id) catch {
      err =>
        raise InvalidEnvelope(
          "invalid workspace_id in Call: \{@debug.to_string(err)}",
        )
    }
    let host_env = host_env_from_json(require_field(m, "host_env", "Call"))
    let raw_real_root = require_json_string(m, "real_root", "Call")
    let real_root = FolderPath(raw_real_root, host_env.platform) catch {
      err =>
        raise InvalidEnvelope(
          "invalid real_root in Call: \{@debug.to_string(err)}",
        )
    }
    let project_extensions = project_extensions_from_json(
      require_field(m, "project_extensions", "Call"),
    )
    let classifier_limits = classifier_limits_from_json(
      require_field(m, "classifier_limits", "Call"),
    )
    let rule_plan_limits = rule_plan_limits_from_json(
      require_field(m, "rule_plan_limits", "Call"),
    )
    let search_limits = search_limits_from_json(
      require_field(m, "search_limits", "Call"),
    )
    let raw_gen = require_int64(m, "generation", "Call")
    let generation = WorkerGeneration(raw_gen) catch {
      _ => raise InvalidEnvelope("invalid generation in Call")
    }
    let force_rehash = require_bool(m, "force_rehash", "Call")
    let payload = require_field(m, "payload", "Call")
    Call(id~, request={
      op,
      workspace_id,
      real_root,
      host_env,
      project_extensions,
      classifier_limits,
      rule_plan_limits,
      search_limits,
      generation,
      force_rehash,
      payload,
    })
  } else {
    raise InvalidEnvelope("unknown request message constructor")
  }
}

///|
/// Encodes a `WorkerReplyEnvelope` as JSON using single-key constructor
/// wrappers (`{"HelloAck": {...}}`, `{"Ok": ...}`, `{"Refusal": "..."}`,
/// `{"Error": "..."}`).
pub fn worker_reply_to_json(envelope : WorkerReplyEnvelope) -> Json {
  let (id_val, reply_json) = match envelope {
    HelloAck(protocol_version~, app_version~) =>
      (
        0L,
        Json::object(
          Map([
            (
              "HelloAck",
              Json::object(
                Map([
                  (
                    "protocol_version",
                    Json::number(protocol_version.to_int().to_double()),
                  ),
                  ("app_version", Json::string(app_version)),
                ]),
              ),
            ),
          ]),
        ),
      )
    Reply(id~, reply~) => {
      let body = match reply {
        Ok(payload) => Json::object(Map([("Ok", payload)]))
        Refusal(msg) => Json::object(Map([("Refusal", Json::string(msg))]))
        Error(msg) => Json::object(Map([("Error", Json::string(msg))]))
      }
      (id.to_int64(), body)
    }
  }
  Json::object(
    Map([("id", Json::number(id_val.to_double())), ("reply", reply_json)]),
  )
}

///|
/// Decodes a `WorkerReplyEnvelope` from JSON.
pub fn worker_reply_from_json(
  json : Json,
) -> WorkerReplyEnvelope raise WorkerCodecError {
  let root = require_object(json, "reply envelope")
  let id_val = require_int64(root, "id", "reply envelope")
  let reply_obj = require_object(
    require_field(root, "reply", "reply envelope"),
    "reply union",
  )
  guard reply_obj.length() == 1 else {
    raise InvalidEnvelope("expected single-key constructor wrapper in reply")
  }
  if reply_obj.get("HelloAck") is Some(body) {
    if id_val != 0L {
      raise InvalidEnvelope("HelloAck envelope must carry id 0")
    }
    let m = require_object(body, "HelloAck")
    let raw_ver = require_int32(m, "protocol_version", "HelloAck")
    let protocol_version = ProtocolVersion(raw_ver) catch {
      _ => raise InvalidEnvelope("invalid protocol_version in HelloAck")
    }
    let app_version = require_json_string(m, "app_version", "HelloAck")
    HelloAck(protocol_version~, app_version~)
  } else {
    let id = CallId(id_val) catch {
      _ => raise InvalidEnvelope("reply envelope id must be >= 1")
    }
    let reply : WorkerReply = if reply_obj.get("Ok") is Some(payload) {
      Ok(payload)
    } else if reply_obj.get("Refusal") is Some(String(msg)) {
      Refusal(msg)
    } else if reply_obj.get("Error") is Some(String(msg)) {
      Error(msg)
    } else {
      raise InvalidEnvelope("unknown reply constructor or invalid payload")
    }
    Reply(id~, reply~)
  }
}

///|
fn decode_json_bytes(bytes : BytesView) -> Json raise WorkerCodecError {
  let text = @utf8.decode(bytes) catch {
    error => raise InvalidUtf8(@debug.to_string(error))
  }
  @json.parse(text) catch {
    error => raise InvalidJson("\{error}")
  }
}

///|
pub impl WorkerCodec for JsonWorkerCodec with fn encode_request(_, envelope) {
  @utf8.encode(worker_request_to_json(envelope).stringify())
}

///|
pub impl WorkerCodec for JsonWorkerCodec with fn decode_request(_, bytes) {
  worker_request_from_json(decode_json_bytes(bytes))
}

///|
pub impl WorkerCodec for JsonWorkerCodec with fn encode_reply(_, envelope) {
  @utf8.encode(worker_reply_to_json(envelope).stringify())
}

///|
pub impl WorkerCodec for JsonWorkerCodec with fn decode_reply(_, bytes) {
  worker_reply_from_json(decode_json_bytes(bytes))
}

///|
pub extend JsonWorkerCodec with WorkerCodec::{
  encode_request,
  decode_request,
  encode_reply,
  decode_reply,
}

///|
pub extend WorkerSearchLimits with Eq::{not_equal, equal}

///|
pub extend WorkerSearchLimits with @debug.Debug::{to_repr}

///|
pub extend WorkerCallRequest with Eq::{not_equal, equal}

///|
pub extend WorkerCallRequest with @debug.Debug::{to_repr}

///|
pub extend WorkerRequestEnvelope with Eq::{not_equal, equal}

///|
pub extend WorkerRequestEnvelope with @debug.Debug::{to_repr}

///|
pub extend WorkerReply with Eq::{not_equal, equal}

///|
pub extend WorkerReply with @debug.Debug::{to_repr}

///|
pub extend WorkerReplyEnvelope with Eq::{not_equal, equal}

///|
pub extend WorkerReplyEnvelope with @debug.Debug::{to_repr}

///|
pub extend WorkerFrameError with Eq::{not_equal, equal}

///|
pub extend WorkerFrameError with @debug.Debug::{to_repr}

///|
pub extend WorkerCodecError with Eq::{not_equal, equal}

///|
pub extend WorkerCodecError with @debug.Debug::{to_repr}

///|
pub extend WorkerHandshakeError with Eq::{not_equal, equal}

///|
pub extend WorkerHandshakeError with @debug.Debug::{to_repr}
