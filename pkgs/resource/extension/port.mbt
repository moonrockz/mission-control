// The call port of an extension and the causes of a call error. Pure,
// zero-I/O, four-target.

///|
/// The most code points that a guest message keeps.
pub const MAX_GUEST_MESSAGE_CODE_POINTS : Int32 = 1024

///|
/// Writes the code point that starts at the UTF-16 unit `index` of `text`, and
/// returns the number of units that it uses. A surrogate that is not in a pair
/// becomes U+FFFD, because no UTF-8 text can hold it.
fn write_code_point_at(
  buf : StringBuilder,
  text : String,
  index : Int32,
) -> Int32 {
  let unit = text.code_unit_at(index).to_int()
  if unit < 0xD800 || unit > 0xDFFF {
    buf.write_char(unit.unsafe_to_char())
    return 1
  }
  if unit <= 0xDBFF && index + 1 < text.length() {
    let next = text.code_unit_at(index + 1).to_int()
    if next >= 0xDC00 && next <= 0xDFFF {
      let code = 0x10000 + ((unit - 0xD800) << 10) + (next - 0xDC00)
      buf.write_char(code.unsafe_to_char())
      return 2
    }
  }
  buf.write_char('\u{FFFD}')
  1
}

///|
/// Whether a UTF-16 unit is a control character: U+0000 to U+001F, U+007F,
/// and U+0080 to U+009F. This is the one definition of the range for a text
/// that goes into a finding.
pub fn is_control_unit(unit : Int32) -> Bool {
  unit <= 0x1F || (unit >= 0x7F && unit <= 0x9F)
}

///|
/// The text with U+FFFD in the place of each control character and of each
/// surrogate that is not in a pair. It keeps each other code point, so it does
/// not cut the text as `GuestMessage` does.
///
/// A text that a guest decides, such as the value of a fact or the title of a
/// part, goes through this function before it is a part of the message of a
/// finding. A guest thus cannot start a new line of a report or give a command
/// to a terminal with it.
pub fn without_control_characters(text : String) -> String {
  let length = text.length()
  let buf = StringBuilder()
  for index = 0; index < length; {
    let width = if is_control_unit(text.code_unit_at(index).to_int()) {
      buf.write_char('\u{FFFD}')
      1
    } else {
      write_code_point_at(buf, text, index)
    }
    continue index + width
  }
  buf.to_string()
}

///|
/// A message of a guest or of the engine that is safe to put into a finding.
///
/// It has at most 1024 code points, it has no surrogate that is not in a
/// pair, and it has no control character. Thus a guest does not decide the
/// size of a finding, a program can write the message as UTF-8, and a guest
/// cannot start a new line of a report or give a command to a terminal.
#derive(Eq, Debug)
pub struct GuestMessage {
  priv value : String
}

///|
pub extend GuestMessage with Eq::{equal, not_equal}

///|
pub extend GuestMessage with @debug.Debug::{to_repr}

///|
/// Makes a message from a text that a guest or the engine gave.
///
/// It keeps the first 1024 code points and cuts between two code points. It
/// writes U+FFFD in the place of each surrogate that is not in a pair and of
/// each control character. Each text gives a message, so this constructor
/// raises no error.
pub fn GuestMessage::GuestMessage(text : String) -> GuestMessage {
  let length = text.length()
  let buf = StringBuilder()
  for index = 0, count = 0; index < length &&
     count < MAX_GUEST_MESSAGE_CODE_POINTS; {
    let width = if is_control_unit(text.code_unit_at(index).to_int()) {
      buf.write_char('\u{FFFD}')
      1
    } else {
      write_code_point_at(buf, text, index)
    }
    continue index + width, count + 1
  }
  { value: buf.to_string(), }
}

///|
/// The text of the message.
pub fn GuestMessage::as_str(self : GuestMessage) -> String {
  self.value
}

///|
pub impl Show for GuestMessage with fn output(self, logger) {
  logger.write_string(self.value)
}

///|
/// The memory whose limit a call reached.
#derive(Eq, Debug)
pub(all) enum MemoryKind {
  /// The memory of the guest. The person who sets the limits of the
  /// declaration can raise it.
  GuestMemory
  /// The memory that the host uses to give a request to the guest and to get
  /// its reply. It is a fixed limit of the host.
  TransferMemory
}

///|
pub extend MemoryKind with Eq::{equal, not_equal}

///|
pub extend MemoryKind with @debug.Debug::{to_repr}

///|
/// The reason why a host stopped a call port.
#derive(Eq, Debug)
pub(all) enum StopReason {
  /// Too many calls of the port ended with a failure.
  FailedCalls
  /// The calls of the port used the total time of the port.
  TotalTime
}

///|
pub extend StopReason with Eq::{equal, not_equal}

///|
/// The reason, as the end of a sentence for a person, such as `four of its
/// calls failed`. Each message about a stopped call port uses this text.
pub fn StopReason::describe(self : StopReason) -> String {
  match self {
    FailedCalls => "four of its calls failed"
    TotalTime => "its calls reached the limit for their total time"
  }
}

///|
pub extend StopReason with @debug.Debug::{to_repr}

///|
/// The cause of a call that gave no reply.
#derive(Eq, Debug)
pub(all) suberror ExtensionCallError {
  /// The extension does not have the export. It is for a different contract
  /// version.
  NoExport(ExportName)
  /// The guest reported an error on purpose. The message is for the author of
  /// the document.
  Guest(GuestMessage)
  /// The guest asked for a capability that the host does not give. The
  /// message names the capability.
  Denied(GuestMessage)
  /// The call reached a limit of memory.
  MemoryLimit(MemoryKind)
  /// The call reached the limit of instructions.
  InstructionLimit
  /// The call reached the limit of time.
  TimeLimit
  /// A trap, or a different failure of the engine.
  Engine(GuestMessage)
  /// The host stopped the call port and made no call.
  Stopped(StopReason)
}

///|
pub extend ExtensionCallError with Eq::{equal, not_equal}

///|
pub extend ExtensionCallError with @debug.Debug::{to_repr}

///|
/// The cause of a call that gave no reply, as text for a person who reads a
/// finding or a problem.
pub fn describe_call_error(error : ExtensionCallError) -> String {
  match error {
    NoExport(name) => "it has no export `\{name}`"
    Guest(message) => "it reported the error: \{message}"
    Denied(message) =>
      "it asked for a capability that the host does not give: \{message}"
    MemoryLimit(GuestMemory) => "the call reached the memory limit"
    MemoryLimit(TransferMemory) =>
      "the call reached the fixed memory limit for a request and a reply"
    InstructionLimit => "the call reached the instruction limit"
    TimeLimit => "the call reached the time limit"
    Engine(message) => "the call failed in the engine: \{message}"
    Stopped(reason) =>
      "the host stopped the extension, because \{reason.describe()}"
  }
}

///|
/// The call of one extension.
///
/// A host of a WebAssembly engine implements it, and a test implements it with
/// a value that gives fixed replies. The port does not read a request or a
/// reply: the codec of each export does that.
pub(open) trait ExtensionPort {
  /// Calls the export with the bytes of a request, and gives the bytes of the
  /// reply.
  fn call(Self, ExportName, BytesView) -> Bytes raise ExtensionCallError
  /// The reason of the stop of this port, or `None` when its host did not
  /// stop it. A caller reports the stop of a port one time, and not one time
  /// for each call that ends with `Stopped`.
  fn stop_reason(Self) -> StopReason?
}
