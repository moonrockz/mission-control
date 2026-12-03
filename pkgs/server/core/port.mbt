///|
/// Raised when a number is not a port.
#derive(Eq, Debug)
pub(all) suberror PortError {
  /// The number is less than 1 or more than 65535.
  OutOfRange(Int32)
}

///|
/// A TCP port: a whole number from 1 to 65535.
#derive(Eq, Debug)
struct Port {
  value : Int32
}

///|
/// Makes a port from a number from 1 to 65535.
pub fn Port::Port(value : Int32) -> Port raise PortError {
  guard value >= 1 && value <= 65535 else { raise OutOfRange(value) }
  { value, }
}

///|
pub fn Port::to_int(self : Port) -> Int32 {
  self.value
}

///|
/// The address of a server on this port of the machine, such as
/// `http://127.0.0.1:3090`. It is also the origin of the UI.
pub fn Port::address(self : Port) -> String {
  "http://127.0.0.1:\{self.value}"
}

///|
/// How an instance finds its port.
#derive(Eq, Debug)
pub(all) enum PortChoice {
  /// The instance uses this port, and fails when it is not free.
  Fixed(Port)
  /// The instance tries this port first, and then uses a free port.
  Preferred(Port)
  /// The instance uses any free port.
  Free
}

///|
/// The port that an instance name has by convention, if it has one.
/// Each number is in range, so the value is valid by construction.
fn known_port(name : @app.InstanceName) -> Port? {
  match name.to_string() {
    "stable" => Some({ value: 3090, })
    "insiders" => Some({ value: 3091, })
    "nightly" => Some({ value: 3092, })
    "dev" => Some({ value: 3093, })
    _ => None
  }
}

///|
/// The port of a server that a command starts: `Fixed` for `stable`,
/// `insiders`, `nightly` and `dev`, and `Free` for each other instance.
pub fn PortChoice::for_command(name : @app.InstanceName) -> PortChoice {
  match known_port(name) {
    Some(port) => Fixed(port)
    None => Free
  }
}

///|
/// The port of a server that the desktop app starts: `Preferred` for `stable`,
/// `insiders`, `nightly` and `dev`, and `Free` for each other instance.
pub fn PortChoice::for_desktop(name : @app.InstanceName) -> PortChoice {
  match known_port(name) {
    Some(port) => Preferred(port)
    None => Free
  }
}

///|
pub extend Port with Eq::{not_equal, equal}

///|
pub extend Port with @debug.Debug::{to_repr}
