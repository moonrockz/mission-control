///|
/// A server that runs, as another program or the server itself knows it.
// Only tests read `secret` until the functions that send control requests exist
// (OpenSpec 3.5). Remove the attribute then.
#warnings("-unused_field")
pub struct RunningServer {
  priv instance : @app.InstanceName
  priv version : @contracts.Version
  priv port : @core.Port
  /// Each control request needs it. Debug text never shows it.
  priv secret : @core.Secret
}

///|
/// The instance of the server.
pub fn RunningServer::instance(self : RunningServer) -> @app.InstanceName {
  self.instance
}

///|
/// The version of the server. It can be another version than this program has.
pub fn RunningServer::version(self : RunningServer) -> @contracts.Version {
  self.version
}

///|
/// The port of `127.0.0.1` on which the server listens.
pub fn RunningServer::port(self : RunningServer) -> @core.Port {
  self.port
}

///|
/// The address of the server, such as `http://127.0.0.1:3090`.
pub fn RunningServer::address(self : RunningServer) -> String {
  address_of(self.port)
}

///|
/// The address of the server on a port. It is also the origin of the UI.
fn address_of(port : @core.Port) -> String {
  "http://127.0.0.1:\{port.to_int()}"
}
