// Pure four-target typed `ParamSchema` DSL, `ToolRequestAdapter`, JSON Schema
// (`StandardJsonSchema` and `StrictStructuredOutput`) and TypeScript `.d.ts`
// emitters, and bounded JSON input validator (design SCH-1).
//
// Zero RDF dependency and zero I/O; builds on wasm, wasm-gc, js, and native.

///|
/// Default maximum JSON nesting depth accepted by `validate_tool_input`.
pub let default_tool_max_depth : Int32 = 32

///|
/// Closed semantic string format enforced by `ParamSchema::String` and mirrored
/// in emitted JSON Schema descriptions/patterns.
#derive(Eq, Debug)
pub(all) enum ParamStringFormat {
  Plain
  NonEmpty
  TrimmedSingleLine
  ProjectUrn
  WorkspaceUrn
  SourceUrn
  CommentUrn
  ResourceUrn
  Semver
}

///|
pub extend ParamStringFormat with Eq::{equal, not_equal}

///|
pub extend ParamStringFormat with @debug.Debug::{to_repr}

///|
/// Presence and nullability rule for one object property in `ParamSchema`.
#derive(Eq, Debug)
pub(all) enum ParamFieldPresence {
  /// Property must be present and match `schema`.
  Required
  /// Property may be omitted or set to JSON `null`.
  OptionalNullable
  /// Property may be omitted, and when present must match `schema` (not `null`).
  OptionalOmitOnly
}

///|
pub extend ParamFieldPresence with Eq::{equal, not_equal}

///|
pub extend ParamFieldPresence with @debug.Debug::{to_repr}

///|
/// One named property inside a `ParamSchema::Object`.
#derive(Eq, Debug)
pub(all) struct ParamField {
  name : String
  schema : ParamSchema
  presence : ParamFieldPresence
}

///|
pub extend ParamField with Eq::{equal, not_equal}

///|
pub extend ParamField with @debug.Debug::{to_repr}

///|
/// Constructs a required `ParamField`.
pub fn ParamField::required(name : String, schema : ParamSchema) -> ParamField {
  { name, schema, presence: Required, }
}

///|
/// Constructs an optional `ParamField` that accepts both absence and `null`.
pub fn ParamField::optional(name : String, schema : ParamSchema) -> ParamField {
  { name, schema, presence: OptionalNullable, }
}

///|
/// Constructs an optional `ParamField` that accepts absence only (rejects `null`).
pub fn ParamField::optional_omit_only(
  name : String,
  schema : ParamSchema,
) -> ParamField {
  { name, schema, presence: OptionalOmitOnly, }
}

///|
/// One case of a constructor-wrapper `ParamSchema::TaggedUnion`.
#derive(Eq, Debug)
pub(all) enum UnionVariant {
  /// Payload-free variant encoded as a bare JSON string `"CaseName"`.
  Unit(name~ : String, description~ : String)
  /// Payload variant encoded as a single-key JSON object `{"CaseName": <payload>}`.
  Tagged(name~ : String, description~ : String, payload~ : ParamSchema)
}

///|
pub extend UnionVariant with Eq::{equal, not_equal}

///|
pub extend UnionVariant with @debug.Debug::{to_repr}

///|
/// Pure, immutable parameter schema AST modeling Mission Control wire JSON.
#derive(Eq, Debug)
pub(all) enum ParamSchema {
  /// String value with optional closed enum values, semantic format, and RDF IRI.
  String(
    description~ : String,
    format~ : ParamStringFormat,
    enum_values~ : ReadOnlyArray[String],
    rdf_term~ : String?,
  )
  /// 32-bit integral JSON number with optional bounds.
  Integer(
    description~ : String,
    min~ : Int32?,
    max~ : Int32?,
    rdf_term~ : String?,
  )
  /// 64-bit integer encoded as either a base-10 string (`"5"`) or integral JSON number.
  Int64String(
    description~ : String,
    min~ : Int64?,
    max~ : Int64?,
    rdf_term~ : String?,
  )
  /// JSON boolean.
  Boolean(description~ : String, rdf_term~ : String?)
  /// Homogeneous JSON array.
  Array(description~ : String, items~ : ParamSchema, rdf_term~ : String?)
  /// JSON object with named fields.
  Object(
    description~ : String,
    fields~ : ReadOnlyArray[ParamField],
    additional_properties~ : Bool,
    rdf_term~ : String?,
  )
  /// Constructor-wrapper discriminated union (`"Unit"` or `{"Tag": payload}`).
  TaggedUnion(
    description~ : String,
    variants~ : ReadOnlyArray[UnionVariant],
    rdf_term~ : String?,
  )
  /// Canonical `WorkspaceRef` (`{ project, workspace }`) either at root
  /// (`field_name = None`) or as a named property (`field_name = Some("workspace")`).
  WorkspaceContext(field_name~ : String?, description~ : String)
}

///|
pub extend ParamSchema with Eq::{equal, not_equal}

///|
pub extend ParamSchema with @debug.Debug::{to_repr}

///|
/// Helper constructing a plain `ParamSchema::String`.
pub fn param_string(
  description : String,
  format~ : ParamStringFormat = Plain,
  enum_values~ : ReadOnlyArray[String] = [],
  rdf_term~ : String? = None,
) -> ParamSchema {
  String(description~, format~, enum_values~, rdf_term~)
}

///|
/// Helper constructing a `ParamSchema::Integer`.
pub fn param_int(
  description : String,
  min~ : Int32? = None,
  max~ : Int32? = None,
  rdf_term~ : String? = None,
) -> ParamSchema {
  Integer(description~, min~, max~, rdf_term~)
}

///|
/// Helper constructing a `ParamSchema::Int64String`.
pub fn param_int64_string(
  description : String,
  min~ : Int64? = None,
  max~ : Int64? = None,
  rdf_term~ : String? = None,
) -> ParamSchema {
  Int64String(description~, min~, max~, rdf_term~)
}

///|
/// Helper constructing a `ParamSchema::Boolean`.
pub fn param_bool(
  description : String,
  rdf_term~ : String? = None,
) -> ParamSchema {
  Boolean(description~, rdf_term~)
}

///|
/// Helper constructing a `ParamSchema::Array`.
pub fn param_array(
  description : String,
  items : ParamSchema,
  rdf_term~ : String? = None,
) -> ParamSchema {
  Array(description~, items~, rdf_term~)
}

///|
/// Helper constructing a closed `ParamSchema::Object`.
pub fn param_object(
  description : String,
  fields : ReadOnlyArray[ParamField],
  additional_properties~ : Bool = false,
  rdf_term~ : String? = None,
) -> ParamSchema {
  Object(description~, fields~, additional_properties~, rdf_term~)
}

///|
/// Helper constructing a `ParamSchema::TaggedUnion`.
pub fn param_union(
  description : String,
  variants : ReadOnlyArray[UnionVariant],
  rdf_term~ : String? = None,
) -> ParamSchema {
  TaggedUnion(description~, variants~, rdf_term~)
}

///|
fn append_enriched_description(base : String, extra : String) -> String {
  let clean_extra = extra.trim().to_owned()
  if clean_extra.is_empty() {
    return base
  }
  let clean_base = base.trim().to_owned()
  if clean_base.is_empty() {
    clean_extra
  } else {
    "\{clean_base} \{clean_extra}"
  }
}

///|
/// Returns a fresh copy of `self` with bounded attributed RDF descriptions
/// appended on nodes carrying `rdf_term=Some(iri)` where `resolve(iri)` yields
/// `Some(text)` (`RDF-1`). Walks objects, arrays, patches, and union cases
/// recursively while leaving validation rules, types, enum values, required
/// fields, and the original `ParamSchema` completely unchanged.
pub fn ParamSchema::enrich_descriptions(
  self : ParamSchema,
  resolve : (String) -> String?,
) -> ParamSchema {
  let enrich_desc = (desc : String, term : String?) => {
    match term {
      Some(iri) =>
        match resolve(iri) {
          Some(extra) => append_enriched_description(desc, extra)
          None => desc
        }
      None => desc
    }
  }
  match self {
    String(description~, format~, enum_values~, rdf_term~) =>
      String(
        description=enrich_desc(description, rdf_term),
        format~,
        enum_values~,
        rdf_term~,
      )
    Integer(description~, min~, max~, rdf_term~) =>
      Integer(
        description=enrich_desc(description, rdf_term),
        min~,
        max~,
        rdf_term~,
      )
    Int64String(description~, min~, max~, rdf_term~) =>
      Int64String(
        description=enrich_desc(description, rdf_term),
        min~,
        max~,
        rdf_term~,
      )
    Boolean(description~, rdf_term~) =>
      Boolean(description=enrich_desc(description, rdf_term), rdf_term~)
    Array(description~, items~, rdf_term~) =>
      Array(
        description=enrich_desc(description, rdf_term),
        items=items.enrich_descriptions(resolve),
        rdf_term~,
      )
    Object(description~, fields~, additional_properties~, rdf_term~) => {
      let next_fields : Array[ParamField] = []
      for f in fields {
        next_fields.push({ ..f, schema: f.schema.enrich_descriptions(resolve), })
      }
      Object(
        description=enrich_desc(description, rdf_term),
        fields=ReadOnlyArray::from_array(next_fields),
        additional_properties~,
        rdf_term~,
      )
    }
    TaggedUnion(description~, variants~, rdf_term~) => {
      let next_variants : Array[UnionVariant] = []
      for v in variants {
        match v {
          Unit(..) => next_variants.push(v)
          Tagged(name~, description=vd, payload~) =>
            next_variants.push(
              Tagged(
                name~,
                description=vd,
                payload=payload.enrich_descriptions(resolve),
              ),
            )
        }
      }
      TaggedUnion(
        description=enrich_desc(description, rdf_term),
        variants=ReadOnlyArray::from_array(next_variants),
        rdf_term~,
      )
    }
    WorkspaceContext(..) => self
  }
}

///|
/// Returns a copy of `ToolSpec` with only its `input_schema` descriptions
/// enriched via `resolve` (`RDF-1`). Never mutates the shared registry and
/// preserves effect, scope, exposure, tags, and request adapter verbatim.
pub fn ToolSpec::with_enriched_descriptions(
  self : ToolSpec,
  resolve : (String) -> String?,
) -> ToolSpec {
  { ..self, input_schema: self.input_schema.enrich_descriptions(resolve), }
}

///|
/// Helper constructing the canonical `WorkspaceRef` object schema.
pub fn workspace_ref_schema(description : String) -> ParamSchema {
  param_object(description, [
    ParamField::required(
      "project",
      param_string(
        "Registered project URN (`urn:mc:proj:...`).",
        format=ProjectUrn,
      ),
    ),
    ParamField::required(
      "workspace",
      param_string(
        "Registered peer workspace URN (`urn:mc:ws:...`).",
        format=WorkspaceUrn,
      ),
    ),
  ])
}

///|
/// Adapter translating between a command's native contract request JSON and its
/// object-root tool invocation JSON.
#derive(Eq, Debug)
pub(all) enum ToolRequestAdapter {
  /// Tool JSON and contract request JSON have identical structure.
  Identity
  /// Contract request is a bare JSON scalar wrapped under `{ "<field>": <scalar> }`.
  ScalarField(name~ : String)
}

///|
pub extend ToolRequestAdapter with Eq::{equal, not_equal}

///|
pub extend ToolRequestAdapter with @debug.Debug::{to_repr}

///|
/// Wraps a contract wire request JSON into object-root tool JSON.
pub fn ToolRequestAdapter::wrap(
  self : ToolRequestAdapter,
  wire_json : Json,
) -> Json {
  match self {
    Identity => wire_json
    ScalarField(name~) => {
      let obj : Map[String, Json] = Map([])
      obj[name] = wire_json
      Json::object(obj)
    }
  }
}

///|
/// Unwraps an object-root tool JSON into the contract command's native request JSON.
pub fn ToolRequestAdapter::unwrap(
  self : ToolRequestAdapter,
  tool_json : Json,
) -> Result[Json, ToolValidationError] {
  match self {
    Identity => Ok(tool_json)
    ScalarField(name~) =>
      match tool_json {
        Object(obj) =>
          match obj.get(name) {
            Some(v) => Ok(v)
            None =>
              Err({
                path: name,
                message: "Missing required scalar wrapper field '\{name}'.",
              })
          }
        _ =>
          Err({
            path: "",
            message: "Expected JSON object carrying field '\{name}'.",
          })
      }
  }
}

///|
/// JSON Schema output dialect emitted by `ParamSchema::to_json_schema`.
#derive(Eq, Debug)
pub(all) enum JsonSchemaDialect {
  /// Standard Draft 2020-12 JSON Schema for CLI `describe` and MCP `inputSchema`.
  StandardJsonSchema
  /// Strict structured-output subset (`anyOf`, `additionalProperties: false`,
  /// all properties required with nullable optionals) for provider `--json-schema`
  /// and `--output-schema`.
  StrictStructuredOutput
}

///|
pub extend JsonSchemaDialect with Eq::{equal, not_equal}

///|
pub extend JsonSchemaDialect with @debug.Debug::{to_repr}

///|
/// Structured field-path error returned by `validate_tool_input`.
#derive(Eq, Debug)
pub(all) struct ToolValidationError {
  path : String
  message : String
}

///|
pub extend ToolValidationError with Eq::{equal, not_equal}

///|
pub extend ToolValidationError with @debug.Debug::{to_repr}

///|
fn join_field_path(prefix : String, segment : String) -> String {
  if prefix.is_empty() {
    segment
  } else {
    "\{prefix}.\{segment}"
  }
}

///|
fn join_index_path(prefix : String, index : Int32) -> String {
  if prefix.is_empty() {
    "[\{index}]"
  } else {
    "\{prefix}[\{index}]"
  }
}

///|
fn check_string_format(text : String, format : ParamStringFormat) -> String? {
  match format {
    Plain => None
    NonEmpty =>
      if text.trim().is_empty() {
        Some("Expected a non-empty string.")
      } else {
        None
      }
    TrimmedSingleLine =>
      if is_valid_policy_key_text(text) {
        None
      } else {
        Some(
          "Expected a non-empty single-line string without leading/trailing whitespace or control characters.",
        )
      }
    ProjectUrn =>
      match (Some(ProjectId(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a valid project URN (urn:mc:proj:...).")
      }
    WorkspaceUrn =>
      match (Some(WorkspaceId(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a valid workspace URN (urn:mc:ws:...).")
      }
    SourceUrn =>
      match (Some(SourceId(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a valid source URN (urn:mc:src:...).")
      }
    CommentUrn =>
      match (Some(CommentId(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a valid comment URN (urn:mc:comment:...).")
      }
    ResourceUrn =>
      match (Some(ResourceId(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a valid resource URN (urn:mc:res:...).")
      }
    Semver =>
      match (Some(@contracts.Version::Version(text)) catch { _ => None }) {
        Some(_) => None
        None => Some("Expected a semantic version (major.minor.patch).")
      }
  }
}

///|
fn check_json_depth(
  json : Json,
  remaining : Int32,
  path : String,
) -> ToolValidationError? {
  if remaining < 0 {
    return Some({
      path,
      message: "JSON nesting depth exceeded maximum allowed limit.",
    })
  }
  match json {
    Array(items) => {
      for i = 0; i < items.length(); i = i + 1 {
        if check_json_depth(items[i], remaining - 1, join_index_path(path, i))
          is Some(err) {
          return Some(err)
        }
      }
      None
    }
    Object(obj) => {
      for k, v in obj {
        if check_json_depth(v, remaining - 1, join_field_path(path, k))
          is Some(err) {
          return Some(err)
        }
      }
      None
    }
    _ => None
  }
}

///|
fn validate_schema_at(
  schema : ParamSchema,
  json : Json,
  path : String,
  omit_bound_workspace : Bool,
) -> Result[Unit, ToolValidationError] {
  match schema {
    String(format~, enum_values~, ..) =>
      match json {
        String(s) => {
          if !enum_values.is_empty() && !enum_values.contains(s) {
            return Err({
              path,
              message: "Value '\{s}' is not one of the allowed values.",
            })
          }
          match check_string_format(s, format) {
            Some(msg) => Err({ path, message: msg, })
            None => Ok(())
          }
        }
        _ => Err({ path, message: "Expected a JSON string.", })
      }
    Integer(min~, max~, ..) =>
      match json {
        Number(n, ..) => {
          if n.is_nan() || n.is_inf() || n.floor() != n {
            return Err({ path, message: "Expected an integer number.", })
          }
          if n < -2147483648.0 || n > 2147483647.0 {
            return Err({ path, message: "Integer is outside 32-bit range.", })
          }
          let v = n.to_int()
          if min is Some(lo) && v < lo {
            return Err({
              path,
              message: "Integer \{v} is below minimum \{lo}.",
            })
          }
          if max is Some(hi) && v > hi {
            return Err({ path, message: "Integer \{v} exceeds maximum \{hi}.", })
          }
          Ok(())
        }
        _ => Err({ path, message: "Expected a JSON integer.", })
      }
    Int64String(min~, max~, ..) => {
      let parsed : Int64 = match json {
        String(s) =>
          @string.parse_int64(s) catch {
            _ =>
              return Err({
                path,
                message: "Expected a base-10 64-bit integer string or integer number.",
              })
          }
        Number(n, ..) => {
          if n.is_nan() ||
            n.is_inf() ||
            n.floor() != n ||
            n < -9007199254740991.0 ||
            n > 9007199254740991.0 {
            return Err({
              path,
              message: "Expected a safe integral number for 64-bit integer.",
            })
          }
          n.to_int64()
        }
        _ =>
          return Err({
            path,
            message: "Expected a 64-bit integer string or integer number.",
          })
      }
      if min is Some(lo) && parsed < lo {
        return Err({
          path,
          message: "Integer \{parsed} is below minimum \{lo}.",
        })
      }
      if max is Some(hi) && parsed > hi {
        return Err({
          path,
          message: "Integer \{parsed} exceeds maximum \{hi}.",
        })
      }
      Ok(())
    }
    Boolean(..) =>
      match json {
        True | False => Ok(())
        _ => Err({ path, message: "Expected a JSON boolean.", })
      }
    Array(items~, ..) =>
      match json {
        Array(arr) => {
          for i = 0; i < arr.length(); i = i + 1 {
            match
              validate_schema_at(
                items,
                arr[i],
                join_index_path(path, i),
                omit_bound_workspace,
              ) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
          Ok(())
        }
        _ => Err({ path, message: "Expected a JSON array.", })
      }
    WorkspaceContext(field_name~, description~) =>
      if omit_bound_workspace {
        match json {
          Object(obj) =>
            match field_name {
              None =>
                if obj.is_empty() {
                  Ok(())
                } else {
                  Err({
                    path,
                    message: "Session-bound workspace tool takes no explicit workspace fields.",
                  })
                }
              Some(name) =>
                if obj.contains(name) {
                  Err({
                    path: join_field_path(path, name),
                    message: "Bound workspace field '\{name}' is supplied by the session.",
                  })
                } else {
                  Ok(())
                }
            }
          _ => Err({ path, message: "Expected a JSON object.", })
        }
      } else {
        match field_name {
          None =>
            validate_schema_at(
              workspace_ref_schema(description),
              json,
              path,
              false,
            )
          Some(_) =>
            validate_schema_at(
              workspace_ref_schema(description),
              json,
              path,
              false,
            )
        }
      }
    Object(fields~, additional_properties~, ..) =>
      match json {
        Object(obj) => {
          let allowed_keys : Map[String, Bool] = Map([])
          for field in fields {
            if omit_bound_workspace && field.schema is WorkspaceContext(..) {
              continue
            }
            allowed_keys[field.name] = true
            let field_path = join_field_path(path, field.name)
            match obj.get(field.name) {
              None =>
                if field.presence is Required {
                  return Err({
                    path: field_path,
                    message: "Missing required field '\{field.name}'.",
                  })
                }
              Some(Null) =>
                match field.presence {
                  OptionalNullable => ()
                  Required =>
                    return Err({
                      path: field_path,
                      message: "Required field '\{field.name}' cannot be null.",
                    })
                  OptionalOmitOnly =>
                    return Err({
                      path: field_path,
                      message: "Optional field '\{field.name}' may be omitted but cannot be null.",
                    })
                }
              Some(val) =>
                match
                  validate_schema_at(
                    field.schema,
                    val,
                    field_path,
                    omit_bound_workspace,
                  ) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
            }
          }
          if !additional_properties {
            for k, _ in obj {
              if !allowed_keys.contains(k) {
                return Err({
                  path: join_field_path(path, k),
                  message: "Unexpected additional property '\{k}'.",
                })
              }
            }
          }
          Ok(())
        }
        _ => Err({ path, message: "Expected a JSON object.", })
      }
    TaggedUnion(variants~, ..) =>
      match json {
        String(tag) => {
          for v in variants {
            if v is Unit(name~, ..) && name == tag {
              return Ok(())
            }
          }
          Err({ path, message: "Unknown union variant '\{tag}'.", })
        }
        Object(cases) => {
          if cases.length() != 1 {
            return Err({
              path,
              message: "Expected a single-key JSON object for tagged union.",
            })
          }
          guard cases.iter().head() is Some((tag, payload_json)) else {
            return Err({
              path,
              message: "Expected a single-key JSON object for tagged union.",
            })
          }
          for v in variants {
            if v is Tagged(name~, payload~, ..) && name == tag {
              return validate_schema_at(
                payload,
                payload_json,
                join_field_path(path, tag),
                omit_bound_workspace,
              )
            }
          }
          Err({ path, message: "Unknown union variant '\{tag}'.", })
        }
        _ =>
          Err({
            path,
            message: "Expected a variant name string or single-key JSON object.",
          })
      }
  }
}

///|
/// Validates `json` against `schema` with bounded JSON nesting depth.
///
/// When `omit_bound_workspace` is `true`, `WorkspaceContext` fields are omitted
/// from the expected schema (matching hosted session-bound projections).
pub fn validate_tool_input(
  schema : ParamSchema,
  json : Json,
  max_depth~ : Int32 = default_tool_max_depth,
  omit_bound_workspace~ : Bool = false,
) -> Result[Unit, ToolValidationError] {
  if max_depth < 0 {
    return Err({ path: "", message: "Invalid negative max_depth.", })
  }
  if check_json_depth(json, max_depth, "") is Some(err) {
    return Err(err)
  }
  validate_schema_at(schema, json, "", omit_bound_workspace)
}

///|
fn string_format_pattern(format : ParamStringFormat) -> String? {
  match format {
    Plain => None
    NonEmpty => Some("\\S")
    TrimmedSingleLine =>
      Some(
        "^[^\\s\\x00-\\x1f\\x7f](?:[^\\x00-\\x1f\\x7f]*[^\\s\\x00-\\x1f\\x7f])?$",
      )
    ProjectUrn => Some("^urn:mc:proj:[a-z0-9][a-z0-9-]*$")
    WorkspaceUrn => Some("^urn:mc:ws:[a-z0-9][a-z0-9-]*$")
    SourceUrn => Some("^urn:mc:src:[a-z0-9][a-z0-9-]*$")
    CommentUrn => Some("^urn:mc:comment:[a-z0-9][a-z0-9-]*$")
    ResourceUrn => Some("^urn:mc:res:[a-z0-9][a-z0-9-]*$")
    Semver => Some("^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$")
  }
}

///|
fn make_nullable_json_schema(inner : Json) -> Json {
  match inner {
    Object(obj) =>
      match obj.get("type") {
        Some(String(t)) => {
          let copy : Map[String, Json] = Map([])
          for k, v in obj {
            copy[k] = v
          }
          copy["type"] = Json::array([Json::string(t), Json::string("null")])
          Json::object(copy)
        }
        _ => Json::object({ "anyOf": Json::array([inner, { "type": "null" }]) })
      }
    _ => Json::object({ "anyOf": Json::array([inner, { "type": "null" }]) })
  }
}

///|
fn emit_param_json_schema(
  schema : ParamSchema,
  dialect : JsonSchemaDialect,
  omit_bound_workspace : Bool,
) -> Json {
  match schema {
    String(description~, format~, enum_values~, ..) => {
      let obj : Map[String, Json] = { "type": Json::string("string") }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      if !enum_values.is_empty() {
        obj["enum"] = Json::array(
          enum_values.iter().map(v => Json::string(v)).collect(),
        )
      }
      if dialect is StandardJsonSchema {
        if string_format_pattern(format) is Some(pat) {
          obj["pattern"] = Json::string(pat)
        }
        if format is (NonEmpty | TrimmedSingleLine) {
          obj["minLength"] = Json::number(1.0)
        }
      }
      Json::object(obj)
    }
    Integer(description~, min~, max~, ..) => {
      let obj : Map[String, Json] = { "type": Json::string("integer") }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      if dialect is StandardJsonSchema {
        if min is Some(lo) {
          obj["minimum"] = Json::number(lo.to_double())
        }
        if max is Some(hi) {
          obj["maximum"] = Json::number(hi.to_double())
        }
      }
      Json::object(obj)
    }
    Int64String(description~, ..) => {
      let obj : Map[String, Json] = {
        "anyOf": Json::array([
          Json::object({
            "type": Json::string("string"),
            "pattern": Json::string("^-?[0-9]+$"),
          }),
          Json::object({ "type": Json::string("integer") }),
        ]),
      }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      Json::object(obj)
    }
    Boolean(description~, ..) => {
      let obj : Map[String, Json] = { "type": Json::string("boolean") }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      Json::object(obj)
    }
    Array(description~, items~, ..) => {
      let obj : Map[String, Json] = {
        "type": Json::string("array"),
        "items": emit_param_json_schema(items, dialect, omit_bound_workspace),
      }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      Json::object(obj)
    }
    WorkspaceContext(description~, ..) =>
      if omit_bound_workspace {
        Json::object({
          "type": Json::string("object"),
          "properties": Json::object({}),
          "required": Json::array([]),
          "additionalProperties": Json::boolean(false),
        })
      } else {
        emit_param_json_schema(
          workspace_ref_schema(description),
          dialect,
          false,
        )
      }
    Object(description~, fields~, additional_properties~, ..) => {
      let props : Map[String, Json] = Map([])
      let req : Array[Json] = []
      for field in fields {
        if omit_bound_workspace && field.schema is WorkspaceContext(..) {
          continue
        }
        let base_schema = emit_param_json_schema(
          field.schema,
          dialect,
          omit_bound_workspace,
        )
        let prop_schema = match (dialect, field.presence) {
          (_, OptionalNullable) => make_nullable_json_schema(base_schema)
          (StrictStructuredOutput, OptionalOmitOnly) =>
            make_nullable_json_schema(base_schema)
          _ => base_schema
        }
        props[field.name] = prop_schema
        match dialect {
          StrictStructuredOutput => req.push(Json::string(field.name))
          StandardJsonSchema =>
            if field.presence is Required {
              req.push(Json::string(field.name))
            }
        }
      }
      let obj : Map[String, Json] = {
        "type": Json::string("object"),
        "properties": Json::object(props),
        "required": Json::array(req),
        "additionalProperties": Json::boolean(
          match dialect {
            StrictStructuredOutput => false
            StandardJsonSchema => additional_properties
          },
        ),
      }
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      Json::object(obj)
    }
    TaggedUnion(description~, variants~, ..) => {
      let alts : Array[Json] = []
      for v in variants {
        match v {
          Unit(name~, description=vdesc) => {
            let entry : Map[String, Json] = {
              "type": Json::string("string"),
              "const": Json::string(name),
            }
            if !vdesc.is_empty() {
              entry["description"] = Json::string(vdesc)
            }
            alts.push(Json::object(entry))
          }
          Tagged(name~, description=vdesc, payload~) => {
            let payload_schema = emit_param_json_schema(
              payload, dialect, omit_bound_workspace,
            )
            let tagged_props : Map[String, Json] = Map([])
            tagged_props[name] = payload_schema
            let entry : Map[String, Json] = {
              "type": Json::string("object"),
              "properties": Json::object(tagged_props),
              "required": Json::array([Json::string(name)]),
              "additionalProperties": Json::boolean(false),
            }
            if !vdesc.is_empty() {
              entry["description"] = Json::string(vdesc)
            }
            alts.push(Json::object(entry))
          }
        }
      }
      let union_key = match dialect {
        StandardJsonSchema => "oneOf"
        StrictStructuredOutput => "anyOf"
      }
      let obj : Map[String, Json] = Map([])
      obj[union_key] = Json::array(alts)
      if !description.is_empty() {
        obj["description"] = Json::string(description)
      }
      Json::object(obj)
    }
  }
}

///|
/// Emits a JSON Schema object for `self` in the requested `dialect`.
///
/// When `omit_bound_workspace` is `true`, `WorkspaceContext` fields are omitted
/// for session-pinned hosted agent projections.
pub fn ParamSchema::to_json_schema(
  self : ParamSchema,
  dialect~ : JsonSchemaDialect = StandardJsonSchema,
  omit_bound_workspace~ : Bool = false,
) -> Json {
  emit_param_json_schema(self, dialect, omit_bound_workspace)
}

///|
fn ts_quote(s : String) -> String {
  Json::string(s).stringify()
}

///|
fn ts_type_of(schema : ParamSchema, omit_bound_workspace : Bool) -> String {
  match schema {
    String(enum_values~, ..) =>
      if enum_values.is_empty() {
        "string"
      } else {
        enum_values.iter().map(ts_quote).collect().join(" | ")
      }
    Integer(..) => "number"
    Int64String(..) => "string | number"
    Boolean(..) => "boolean"
    Array(items~, ..) => "Array<\{ts_type_of(items, omit_bound_workspace)}>"
    WorkspaceContext(..) =>
      if omit_bound_workspace {
        "Record<string, never>"
      } else {
        "{ project: string; workspace: string }"
      }
    Object(fields~, ..) => {
      let parts : Array[String] = []
      for field in fields {
        if omit_bound_workspace && field.schema is WorkspaceContext(..) {
          continue
        }
        let base = ts_type_of(field.schema, omit_bound_workspace)
        match field.presence {
          Required => parts.push("\{field.name}: \{base}")
          OptionalNullable => parts.push("\{field.name}?: \{base} | null")
          OptionalOmitOnly => parts.push("\{field.name}?: \{base}")
        }
      }
      if parts.is_empty() {
        "Record<string, never>"
      } else {
        "{ \{parts.join("; ")} }"
      }
    }
    TaggedUnion(variants~, ..) => {
      let parts : Array[String] = []
      for v in variants {
        match v {
          Unit(name~, ..) => parts.push(ts_quote(name))
          Tagged(name~, payload~, ..) =>
            parts.push(
              "{ \{name}: \{ts_type_of(payload, omit_bound_workspace)} }",
            )
        }
      }
      parts.join(" | ")
    }
  }
}

///|
fn camel_case_tool_name(id : String) -> String {
  let sb = StringBuilder()
  let mut upper_next = false
  for ch in id {
    if ch == '_' || ch == '-' || ch == '.' {
      upper_next = true
    } else if upper_next && ch >= 'a' && ch <= 'z' {
      sb.write_char((ch.to_int() - 32).unsafe_to_char())
      upper_next = false
    } else {
      sb.write_char(ch)
      upper_next = false
    }
  }
  sb.to_string()
}

///|
/// Scans raw JSON text in linear time before `@json.parse` to reject container
/// nesting deeper than `max_depth` without allocating a deep AST (SRV-1, BRG-1).
pub fn json_text_exceeds_depth(raw : String, max_depth : Int32) -> Bool {
  let mut depth = 0
  let mut in_string = false
  let mut escaped = false
  for ch in raw {
    if in_string {
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        in_string = false
      }
      continue
    }
    match ch {
      '"' => in_string = true
      '{' | '[' => {
        depth += 1
        if depth > max_depth {
          return true
        }
      }
      '}' | ']' => if depth > 0 { depth -= 1 }
      _ => ()
    }
  }
  false
}

///|
/// Emits a deterministic TypeScript function declaration for one tool inside the
/// `mc` namespace, suitable for external Code Mode wrappers.
pub fn emit_tool_typescript_decl(
  tool_id~ : String,
  description~ : String,
  input_schema~ : ParamSchema,
  output_schema~ : ParamSchema? = None,
  omit_bound_workspace~ : Bool = false,
) -> String {
  let fn_name = camel_case_tool_name(tool_id)
  let input_ts = ts_type_of(input_schema, omit_bound_workspace)
  let output_ts = match output_schema {
    Some(out) => ts_type_of(out, false)
    None => "unknown"
  }
  let clean_desc = description.replace_all(old="*/", new="* /")
  "/** \{clean_desc} (tool: \{tool_id}) */\nexport function \{fn_name}(input: \{input_ts}): Promise<\{output_ts}>;"
}
