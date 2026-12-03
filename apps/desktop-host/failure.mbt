///|
/// Raised when the app cannot do its work. The text is for people.
priv suberror AppFailure {
  AppFailure(String)
}

///|
/// The title of a message box. The instance can be unknown.
let box_title : String = "Mission Control"

///|
/// Shows the text in a message box of the system, and waits until the user closes it. A
/// Linux system without a display has no box, so the error output has the text also.
///
/// The box does not need a window, and it blocks this process. The server is another
/// process.
async fn show_failure(text : String) -> Unit noraise {
  write_line(text)
  system_box(@utf8.encode(box_title), @utf8.encode(text))
}

///|
#borrow(title, text)
extern "C" fn system_box(title : Bytes, text : Bytes) = "mission_control_show_failure"

///|
/// Writes a line to the error output at once. `find_or_start` sends it to the log of the
/// server.
async fn write_line(text : String) -> Unit noraise {
  @stdio.stderr.write("\{text}\n") catch {
    _ => ()
  }
}

///|
/// The text for a server that did not start.
fn start_failure(error : @server.StartError) -> AppFailure {
  let text = match error {
    PortInUse(port) =>
      "Mission Control did not start. Another program uses port \{port.to_int()}."
    Failed(reason~, log_tail=[], log~) =>
      "Mission Control did not start. \{reason}\n\nThe log is \{log}."
    Failed(reason~, log_tail~, log~) =>
      "Mission Control did not start. \{reason}\n\nThe last lines of \{log}:\n\{log_tail.iter().join("\n")}"
  }
  AppFailure(text)
}

///|
/// The text for a request that the server did not do.
fn call_text(error : @server.ServerCallError) -> String {
  let Refused(text) | NotReachable(text) | BadReply(text) = error
  text
}

///|
fn call_failure(error : @server.ServerCallError) -> AppFailure {
  AppFailure(call_text(error))
}

///|
/// The text for a base folder that the environment does not give.
fn base_failure(error : @core.BaseFolderError) -> AppFailure {
  let text = match error {
    MissingVariable(variable) =>
      "The environment variable \{variable} is not set."
    NotAbsolute(variable~, value~) =>
      "The environment variable \{variable} has the value '\{value}', which is not a complete path."
  }
  AppFailure(text)
}
