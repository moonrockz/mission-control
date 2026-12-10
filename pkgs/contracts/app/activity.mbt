// Typed Activity Monitor wire contract: running Mission Control server
// instances, connected Desktop/Browser views, and stop-instance RPC types.

///|
/// Runtime reachability state of a discovered Mission Control server instance.
#derive(Eq, Debug)
pub(all) enum InstanceRuntimeState {
  /// The server answered `/control/status`.
  Running(
    version~ : @contracts.Version,
    address~ : String,
    total_views~ : ViewCount,
    browser_views~ : ViewCount,
    desktop_views~ : ViewCount,
  )
  /// A process holds the instance lock, but did not answer `/control/status`.
  Silent
  /// The instance uses a newer `server.json` format than this version knows.
  NewerFormat(Int32)
}

///|
pub impl ToJson for InstanceRuntimeState with fn to_json(self) {
  match self {
    Running(version~, address~, total_views~, browser_views~, desktop_views~) =>
      union_variant(
        "Running",
        Json::object({
          "version": version.to_json(),
          "address": Json::string(address),
          "total_views": total_views.to_json(),
          "browser_views": browser_views.to_json(),
          "desktop_views": desktop_views.to_json(),
        }),
      )
    Silent => Json::string("Silent")
    NewerFormat(format) => union_variant("NewerFormat", ToJson::to_json(format))
  }
}

///|
pub impl @json.FromJson for InstanceRuntimeState with fn from_json(json, path) {
  match json {
    String("Silent") => Silent
    String(other) => raise path.error("\"\{other}\" is not Silent")
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "Running" => {
          guard payload is Object(map) else {
            raise inner.error("expected Running payload object")
          }
          let version : @contracts.Version = match map.get("version") {
            Some(v) => @json.from_json(v, path=inner.add_key("version"))
            None => raise inner.error("missing running instance version")
          }
          let address : String = match map.get("address") {
            Some(v) => @json.from_json(v, path=inner.add_key("address"))
            None => raise inner.error("missing running instance address")
          }
          let total_views : ViewCount = match map.get("total_views") {
            Some(v) => @json.from_json(v, path=inner.add_key("total_views"))
            None => ViewCount::zero()
          }
          let browser_views : ViewCount = match map.get("browser_views") {
            Some(v) => @json.from_json(v, path=inner.add_key("browser_views"))
            None => ViewCount::zero()
          }
          let desktop_views : ViewCount = match map.get("desktop_views") {
            Some(v) => @json.from_json(v, path=inner.add_key("desktop_views"))
            None => ViewCount::zero()
          }
          Running(
            version~,
            address~,
            total_views~,
            browser_views~,
            desktop_views~,
          )
        }
        "NewerFormat" => NewerFormat(@json.from_json(payload, path=inner))
        other =>
          raise inner.error("\"\{other}\" is not one of: Running, NewerFormat")
      }
    }
    _ =>
      raise path.error(
        "expected an InstanceRuntimeState string or wrapper object",
      )
  }
}

///|
pub extend InstanceRuntimeState with Eq::{not_equal, equal}

///|
pub extend InstanceRuntimeState with @debug.Debug::{to_repr}

///|
pub extend InstanceRuntimeState with ToJson::{to_json}

///|
pub extend InstanceRuntimeState with @json.FromJson::{from_json}

///|
/// One Mission Control server instance discovered on this machine.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RunningInstanceEntry {
  instance : InstanceName
  is_current : Bool
  state : InstanceRuntimeState
}

///|
pub extend RunningInstanceEntry with Eq::{not_equal, equal}

///|
pub extend RunningInstanceEntry with @debug.Debug::{to_repr}

///|
pub extend RunningInstanceEntry with ToJson::{to_json}

///|
pub extend RunningInstanceEntry with @json.FromJson::{from_json}

///|
/// One live Desktop or Browser view connected to the current server instance.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ConnectedClientEntry {
  id : String
  surface : Surface
}

///|
pub extend ConnectedClientEntry with Eq::{not_equal, equal}

///|
pub extend ConnectedClientEntry with @debug.Debug::{to_repr}

///|
pub extend ConnectedClientEntry with ToJson::{to_json}

///|
pub extend ConnectedClientEntry with @json.FromJson::{from_json}

///|
/// Point-in-time Activity Monitor snapshot returned by `list_activity`.
#derive(Eq, Debug)
pub(all) struct ActivityMonitorSnapshot {
  current_instance : InstanceName
  servers : ReadOnlyArray[RunningInstanceEntry]
  clients : ReadOnlyArray[ConnectedClientEntry]
}

///|
pub impl ToJson for ActivityMonitorSnapshot with fn to_json(self) {
  {
    "current_instance": self.current_instance.to_json(),
    "servers": Json::array(self.servers.iter().map(ToJson::to_json).to_array()),
    "clients": Json::array(self.clients.iter().map(ToJson::to_json).to_array()),
  }
}

///|
pub impl @json.FromJson for ActivityMonitorSnapshot with fn from_json(
  json,
  path,
) {
  match json {
    Object(map) => {
      let current_instance : InstanceName = match map.get("current_instance") {
        Some(v) => @json.from_json(v, path=path.add_key("current_instance"))
        None => raise path.error("missing current_instance")
      }
      let servers_arr : Array[RunningInstanceEntry] = match map.get("servers") {
        Some(v) => @json.from_json(v, path=path.add_key("servers"))
        None => []
      }
      let clients_arr : Array[ConnectedClientEntry] = match map.get("clients") {
        Some(v) => @json.from_json(v, path=path.add_key("clients"))
        None => []
      }
      {
        current_instance,
        servers: ReadOnlyArray::from_array(servers_arr),
        clients: ReadOnlyArray::from_array(clients_arr),
      }
    }
    _ => raise path.error("expected ActivityMonitorSnapshot object")
  }
}

///|
pub extend ActivityMonitorSnapshot with Eq::{not_equal, equal}

///|
pub extend ActivityMonitorSnapshot with @debug.Debug::{to_repr}

///|
pub extend ActivityMonitorSnapshot with ToJson::{to_json}

///|
pub extend ActivityMonitorSnapshot with @json.FromJson::{from_json}

///|
/// Request to gracefully stop a running Mission Control server instance.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct StopInstanceRequest {
  instance : InstanceName
}

///|
pub extend StopInstanceRequest with Eq::{not_equal, equal}

///|
pub extend StopInstanceRequest with @debug.Debug::{to_repr}

///|
pub extend StopInstanceRequest with ToJson::{to_json}

///|
pub extend StopInstanceRequest with @json.FromJson::{from_json}

///|
/// Result of stopping a Mission Control server instance.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct StopInstanceResult {
  instance : InstanceName
  stopped : Bool
  message : String
}

///|
pub extend StopInstanceResult with Eq::{not_equal, equal}

///|
pub extend StopInstanceResult with @debug.Debug::{to_repr}

///|
pub extend StopInstanceResult with ToJson::{to_json}

///|
pub extend StopInstanceResult with @json.FromJson::{from_json}

///|
/// Request to mint a short-lived authenticated browser launch URL for a running
/// Mission Control server instance.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LaunchInstanceLinkRequest {
  instance : InstanceName
}

///|
pub extend LaunchInstanceLinkRequest with Eq::{not_equal, equal}

///|
pub extend LaunchInstanceLinkRequest with @debug.Debug::{to_repr}

///|
pub extend LaunchInstanceLinkRequest with ToJson::{to_json}

///|
pub extend LaunchInstanceLinkRequest with @json.FromJson::{from_json}

///|
/// Short-lived authenticated browser launch URL returned by `instance_launch_link`.
/// Debug output intentionally redacts `url` so single-use access tokens never appear
/// in logs or test failure diffs.
#derive(Eq, ToJson, FromJson)
pub(all) struct LaunchInstanceLinkResult {
  instance : InstanceName
  url : String
}

///|
pub impl @debug.Debug for LaunchInstanceLinkResult with fn to_repr(self) {
  @debug.Repr::record({
    "instance": @debug.Repr(self.instance),
    "url": @debug.Repr::string("<redacted>"),
  })
}

///|
pub extend LaunchInstanceLinkResult with Eq::{not_equal, equal}

///|
pub extend LaunchInstanceLinkResult with @debug.Debug::{to_repr}

///|
pub extend LaunchInstanceLinkResult with ToJson::{to_json}

///|
pub extend LaunchInstanceLinkResult with @json.FromJson::{from_json}
