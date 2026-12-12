///|
fn is_model_family_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '-' ||
  ch == '_' ||
  ch == '.'
}

///|
fn validate_model_family(input : String) -> String raise IdentifierError {
  if input.is_empty() {
    raise Empty(field="model_family")
  }
  if input.trim().length() != input.length() {
    raise SurroundingWhitespace(field="model_family", input~)
  }
  if has_control_char(input) {
    raise ControlCharacter(field="model_family", input~)
  }
  if input.length() > 64 {
    raise TooLong(
      field="model_family",
      max_length=64,
      actual_length=input.length(),
    )
  }
  for ch in input {
    if !is_model_family_char(ch) {
      raise InvalidCharacter(field="model_family", input~)
    }
  }
  input
}

///|
/// Validated model family identifier (lowercase ASCII letters, digits, `-`,
/// `_`, `.`, length 1..=64).
#derive(Compare, Eq, Hash, Debug)
pub struct ModelFamily {
  priv value : String
}

///|
/// Parses a `ModelFamily`, rejecting empty, uppercase, whitespace, control,
/// non-ASCII, or overly long inputs.
pub fn ModelFamily::ModelFamily(
  input : String,
) -> ModelFamily raise IdentifierError {
  { value: validate_model_family(input), }
}

///|
/// Returns the canonical model family text.
pub fn ModelFamily::as_string(self : ModelFamily) -> String {
  self.value
}

///|
pub impl Show for ModelFamily with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Validated model version token (non-empty, no surrounding whitespace or
/// control characters, length 1..=64).
#derive(Compare, Eq, Hash, Debug)
pub struct ModelVersion {
  priv value : String
}

///|
/// Parses a `ModelVersion`, rejecting empty, whitespace-padded, control, or
/// overly long inputs.
pub fn ModelVersion::ModelVersion(
  input : String,
) -> ModelVersion raise IdentifierError {
  { value: validate_non_empty_token("model_version", input, 64), }
}

///|
/// Returns the canonical model version text.
pub fn ModelVersion::as_string(self : ModelVersion) -> String {
  self.value
}

///|
pub impl Show for ModelVersion with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// Immutable structured model descriptor carrying a provider identifier,
/// optional cataloged family and version metadata, and raw model identifier.
#derive(Compare, Eq, Hash, Debug)
pub struct ModelDescriptor {
  priv provider : ProviderId
  priv family : ModelFamily?
  priv version : ModelVersion?
  priv id : ModelName
}

///|
/// Constructs a `ModelDescriptor` with explicit provider, model identifier,
/// and optional family and version metadata.
pub fn ModelDescriptor::ModelDescriptor(
  provider~ : ProviderId,
  id~ : ModelName,
  family? : ModelFamily,
  version? : ModelVersion,
) -> ModelDescriptor {
  { provider, family, version, id, }
}

///|
/// Constructs a raw-identifier `ModelDescriptor` for an uncataloged or custom
/// model without synthesizing family or version metadata (`family = None`,
/// `version = None`).
pub fn ModelDescriptor::from_raw(
  provider~ : ProviderId,
  id~ : ModelName,
) -> ModelDescriptor {
  { provider, family: None, version: None, id, }
}

///|
/// Returns the model's provider identifier.
pub fn ModelDescriptor::provider(self : ModelDescriptor) -> ProviderId {
  self.provider
}

///|
/// Returns the model's cataloged family, or `None` for raw-identifier models.
pub fn ModelDescriptor::family(self : ModelDescriptor) -> ModelFamily? {
  self.family
}

///|
/// Returns the model's cataloged version, or `None` for raw-identifier models.
pub fn ModelDescriptor::version(self : ModelDescriptor) -> ModelVersion? {
  self.version
}

///|
/// Returns the model's identifier.
pub fn ModelDescriptor::id(self : ModelDescriptor) -> ModelName {
  self.id
}

///|
/// Raised when decoding a versioned `ModelDescriptor` JSON payload fails.
#derive(Eq, Debug)
pub(all) suberror ModelDescriptorCodecError {
  /// The JSON text could not be parsed.
  InvalidJson(reason~ : String)
  /// The `schema_version` field was missing or unsupported.
  UnsupportedSchemaVersion(version~ : Int32)
  /// A required field was missing or had an unexpected JSON type.
  MalformedPayload(reason~ : String)
  /// A string field failed domain identifier validation.
  InvalidField(field~ : String, cause~ : IdentifierError)
}

///|
pub impl Show for ModelDescriptorCodecError with fn output(self, logger) {
  match self {
    InvalidJson(reason~) =>
      logger.write_string("invalid model descriptor JSON: \{reason}")
    UnsupportedSchemaVersion(version~) =>
      logger.write_string(
        "unsupported model descriptor schema_version: \{version}",
      )
    MalformedPayload(reason~) =>
      logger.write_string("malformed model descriptor payload: \{reason}")
    InvalidField(field~, cause~) =>
      logger.write_string(
        "invalid model descriptor field `\{field}`: \{Repr(cause)}",
      )
  }
}

///|
/// Current schema version for `ModelDescriptor` JSON DTOs.
pub let model_descriptor_schema_version : Int32 = 1

///|
/// Encodes a `ModelDescriptor` into its versioned (`schema_version = 1`) JSON
/// DTO representation.
pub fn encode_model_descriptor_json(descriptor : ModelDescriptor) -> @json.Json {
  let obj : Map[String, @json.Json] = {
    "schema_version": @json.Json::number(
      model_descriptor_schema_version.to_double(),
    ),
    "provider": @json.Json::string(descriptor.provider.as_string()),
    "family": match descriptor.family {
      Some(f) => @json.Json::string(f.as_string())
      None => @json.Json::null()
    },
    "version": match descriptor.version {
      Some(v) => @json.Json::string(v.as_string())
      None => @json.Json::null()
    },
    "id": @json.Json::string(descriptor.id.as_string()),
  }
  @json.Json::object(obj)
}

///|
/// Encodes a `ModelDescriptor` into a deterministic JSON string.
pub fn encode_model_descriptor_string(descriptor : ModelDescriptor) -> String {
  encode_model_descriptor_json(descriptor).stringify()
}

///|
/// Decodes a versioned (`schema_version = 1`) `ModelDescriptor` JSON DTO into
/// an immutable `ModelDescriptor`.
pub fn decode_model_descriptor_json(
  json : @json.Json,
) -> ModelDescriptor raise ModelDescriptorCodecError {
  guard json is Object(obj) else {
    raise MalformedPayload(reason="expected JSON object")
  }
  match obj.get("schema_version") {
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        raise MalformedPayload(reason="schema_version must be an integer")
      } else {
        let ver = n.to_int()
        if ver != model_descriptor_schema_version {
          raise UnsupportedSchemaVersion(version=ver)
        }
      }
    _ => raise MalformedPayload(reason="missing integer schema_version")
  }
  let provider_raw = match obj.get("provider") {
    Some(String(s)) => s
    _ => raise MalformedPayload(reason="missing string field `provider`")
  }
  let id_raw = match obj.get("id") {
    Some(String(s)) => s
    _ => raise MalformedPayload(reason="missing string field `id`")
  }
  let family_raw : String? = match obj.get("family") {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ =>
      raise MalformedPayload(
        reason="expected string or null for field `family`",
      )
  }
  let version_raw : String? = match obj.get("version") {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ =>
      raise MalformedPayload(
        reason="expected string or null for field `version`",
      )
  }
  let provider = ProviderId(provider_raw) catch {
    cause => raise InvalidField(field="provider", cause~)
  }
  let id = ModelName(id_raw) catch {
    cause => raise InvalidField(field="id", cause~)
  }
  let family : ModelFamily? = match family_raw {
    None => None
    Some(s) =>
      Some(
        ModelFamily(s) catch {
          cause => raise InvalidField(field="family", cause~)
        },
      )
  }
  let version : ModelVersion? = match version_raw {
    None => None
    Some(s) =>
      Some(
        ModelVersion(s) catch {
          cause => raise InvalidField(field="version", cause~)
        },
      )
  }
  { provider, family, version, id, }
}

///|
/// Parses a JSON string and decodes a versioned `ModelDescriptor` DTO.
pub fn decode_model_descriptor_string(
  text : String,
) -> ModelDescriptor raise ModelDescriptorCodecError {
  let json = @json.parse(text[:]) catch {
    err => raise InvalidJson(reason="\{err}")
  }
  decode_model_descriptor_json(json)
}
