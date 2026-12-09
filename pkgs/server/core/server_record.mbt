///|
/// The reason why a server did not start.
#derive(Eq, Debug)
pub(all) enum StartFailure {
  /// Another program uses the port.
  PortInUse(Port)
  /// The server cannot use the project file. The path and the message are text
  /// to show, and have no rules here.
  BadProjectFile(path~ : String, message~ : String)
  /// Another reason, as text to show.
  Other(String)
}

///|
/// The content of `server.json`: how to reach the server of an instance, or why
/// it did not start.
#derive(Eq, Debug)
pub(all) enum ServerRecord {
  /// The server listens on the port. A control request needs the secret.
  Running(port~ : Port, version~ : @contracts.Version, secret~ : Secret)
  /// The start failed at this time.
  Failed(at~ : @app.UnixMillis, failure~ : StartFailure)
}

///|
/// What is wrong in a damaged record. It never has a value of the record,
/// because the value can be the secret.
#derive(Eq, Debug)
pub(all) enum RecordDamage {
  /// The text is not complete and valid JSON.
  NotJson
  /// The JSON value is not an object.
  NotObject
  /// The field with this name is absent, or its value breaks a rule.
  BadField(String)
}

///|
/// Raised when a text is not a server record that this version can read.
#derive(Eq, Debug)
pub(all) suberror ServerRecordError {
  /// The text is not a record of format 1 or 2.
  Damaged(RecordDamage)
  /// The record has a format that is newer than this version knows. A format
  /// above 2147483647 has the value 2147483647 here.
  NewerFormat(Int32)
}

///|
/// The format that `to_text` writes. Format 2 puts the record in the wrapper
/// form: `{"format":2,"record":{"Running":{...}}}`.
let record_format : Int32 = 2

///|
/// The format that older versions wrote: a `"state"` field and flat fields.
/// `of_text` still reads it, so that this version can find and stop a server
/// that an older version started.
let flat_record_format : Int32 = 1

///|
/// The JSON text of the record. The text of a server that runs has its secret,
/// so it must only go to the private file.
pub fn ServerRecord::to_text(self : ServerRecord) -> String {
  let record : Json = match self {
    Running(port~, version~, secret~) =>
      Json::object(
        Map([
          (
            "Running",
            {
              "port": ToJson::to_json(port.to_int()),
              "version": version.to_json(),
              "secret": Json::string(secret.to_text()),
            },
          ),
        ]),
      )
    Failed(at~, failure~) => {
      let failure_json : Json = match failure {
        PortInUse(port) =>
          Json::object(Map([("PortInUse", ToJson::to_json(port.to_int()))]))
        BadProjectFile(path~, message~) =>
          Json::object(
            Map([
              (
                "BadProjectFile",
                { "path": Json::string(path), "message": Json::string(message) },
              ),
            ]),
          )
        Other(message) => Json::object(Map([("Other", Json::string(message))]))
      }
      Json::object(
        Map([("Failed", { "at": at.to_json(), "failure": failure_json })]),
      )
    }
  }
  let fields : Map[String, Json] = {
    "format": ToJson::to_json(record_format),
    "record": record,
  }
  Json::object(fields).stringify()
}

///|
/// Reads a field of a record. The error of the JSON decoder is left out, because
/// it can have the value.
fn[T : @json.FromJson] record_field(
  fields : Map[String, Json],
  key : String,
) -> T raise ServerRecordError {
  guard fields.get(key) is Some(json) else { raise Damaged(BadField(key)) }
  @json.from_json(json) catch {
    _ => raise Damaged(BadField(key))
  }
}

///|
fn record_port_json(json : Json) -> Port raise ServerRecordError {
  let value : Int32 = @json.from_json(json) catch {
    _ => raise Damaged(BadField("port"))
  }
  Port::Port(value) catch {
    _ => raise Damaged(BadField("port"))
  }
}

///|
fn record_port(fields : Map[String, Json]) -> Port raise ServerRecordError {
  guard fields.get("port") is Some(json) else {
    raise Damaged(BadField("port"))
  }
  record_port_json(json)
}

///|
fn record_failure(
  fields : Map[String, Json],
) -> StartFailure raise ServerRecordError {
  guard fields.get("failure") is Some(Object(wrapper)) && wrapper.length() == 1 else {
    raise Damaged(BadField("failure"))
  }
  if wrapper.get("PortInUse") is Some(port_json) {
    PortInUse(record_port_json(port_json))
  } else if wrapper.get("BadProjectFile") is Some(Object(bad)) {
    BadProjectFile(
      path=record_field(bad, "path"),
      message=record_field(bad, "message"),
    )
  } else if wrapper.get("Other") is Some(String(message)) {
    Other(message)
  } else {
    raise Damaged(BadField("failure"))
  }
}

///|
/// Reads the failure of a record of format 1.
fn flat_record_failure(
  fields : Map[String, Json],
) -> StartFailure raise ServerRecordError {
  let failure : String = record_field(fields, "failure")
  match failure {
    "port_in_use" => PortInUse(record_port(fields))
    "bad_project_file" =>
      BadProjectFile(
        path=record_field(fields, "path"),
        message=record_field(fields, "message"),
      )
    "other" => Other(record_field(fields, "message"))
    _ => raise Damaged(BadField("failure"))
  }
}

///|
/// Reads a record of format 1, where a `"state"` field names the case and the
/// other fields are beside it.
fn flat_record(
  fields : Map[String, Json],
) -> ServerRecord raise ServerRecordError {
  let state : String = record_field(fields, "state")
  match state {
    "running" => {
      let port = record_port(fields)
      let version : @contracts.Version = record_field(fields, "version")
      guard Secret::of_text(record_field(fields, "secret")) is Some(secret) else {
        raise Damaged(BadField("secret"))
      }
      Running(port~, version~, secret~)
    }
    "failed" => {
      let at : @app.UnixMillis = record_field(fields, "at")
      Failed(at~, failure=flat_record_failure(fields))
    }
    _ => raise Damaged(BadField("state"))
  }
}

///|
/// Reads a record of format 2, where the case is a wrapper object.
fn wrapped_record(
  fields : Map[String, Json],
) -> ServerRecord raise ServerRecordError {
  guard fields.get("record") is Some(Object(wrapper)) && wrapper.length() == 1 else {
    raise Damaged(BadField("record"))
  }
  if wrapper.get("Running") is Some(Object(running)) {
    let port = record_port(running)
    let version : @contracts.Version = record_field(running, "version")
    guard Secret::of_text(record_field(running, "secret")) is Some(secret) else {
      raise Damaged(BadField("secret"))
    }
    Running(port~, version~, secret~)
  } else if wrapper.get("Failed") is Some(Object(failed)) {
    let at : @app.UnixMillis = record_field(failed, "at")
    Failed(at~, failure=record_failure(failed))
  } else {
    raise Damaged(BadField("record"))
  }
}

///|
/// Reads the text that `to_text` gives, or a record of format 1 that an older
/// version wrote. Unknown fields are ignored.
///
/// The format number is read first: a whole number above 2 raises `NewerFormat`,
/// whatever the other fields are. Each other fault raises `Damaged`. Format 1
/// needs the `"state"` field and format 2 needs the `"record"` field; neither
/// reads the field of the other.
pub fn ServerRecord::of_text(
  text : String,
) -> ServerRecord raise ServerRecordError {
  let json = @json.parse(text) catch { _ => raise Damaged(NotJson) }
  guard json is Object(fields) else { raise Damaged(NotObject) }
  let { format, } : SavedFormat = @json.from_json(json) catch {
    _ => raise Damaged(BadField("format"))
  }
  guard format <= record_format else { raise NewerFormat(format) }
  if format == flat_record_format {
    flat_record(fields)
  } else {
    wrapped_record(fields)
  }
}

///|
pub extend StartFailure with Eq::{not_equal, equal}

///|
pub extend StartFailure with @debug.Debug::{to_repr}

///|
pub extend ServerRecord with Eq::{not_equal, equal}

///|
pub extend ServerRecord with @debug.Debug::{to_repr}

///|
pub extend RecordDamage with Eq::{not_equal, equal}

///|
pub extend RecordDamage with @debug.Debug::{to_repr}

///|
pub extend ServerRecordError with Eq::{not_equal, equal}

///|
pub extend ServerRecordError with @debug.Debug::{to_repr}
