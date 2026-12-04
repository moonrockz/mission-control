///|
/// The reason why a call of the module cannot give a result.
#derive(Eq, Debug)
pub(all) enum ModuleFault {
  /// The address has no value at this time.
  UnknownValue(function~ : String, address~ : Address)
  /// A part of the bytes is after the end of the memory.
  OutsideMemory(function~ : String, address~ : Address, length~ : UInt32)
  /// A text has 2 GiB or more.
  TextTooLong(function~ : String, length~ : UInt32)
  /// The bytes of a text are not UTF-8.
  InvalidUtf8
  /// The first argument of `opa_eval` is not 0.
  InvalidReservedArgument
  /// The policy has no entrypoint with this ID.
  UnknownEntrypoint(id~ : Int32)
  /// The memory is full and cannot grow.
  OutOfMemory
  /// The evaluation ended with an error.
  EvaluationFailed(@policy.EvaluateError)
}

///|
/// The texts of OPA are the same where a module of OPA has the fault too.
pub impl Show for ModuleFault with fn output(self, logger) {
  match self {
    UnknownValue(function~, address~) =>
      logger.write_string("\{function}: no value at address \{address}")
    OutsideMemory(function~, address~, length~) =>
      logger.write_string(
        "\{function}: \{length} bytes at address \{address} are not in the memory",
      )
    TextTooLong(function~, length~) =>
      logger.write_string("\{function}: a text of \{length} bytes is too long")
    InvalidUtf8 => logger.write_string("illegal utf-8")
    InvalidReservedArgument => logger.write_string("invalid reserved argument")
    UnknownEntrypoint(_) =>
      logger.write_string("internal: illegal entrypoint id")
    OutOfMemory => logger.write_string("opa_malloc: failed")
    EvaluationFailed(cause) => Show::output(cause, logger)
  }
}

///|
/// Ends a call of the host before the module reported the fault.
priv suberror Fault {
  Fault(ModuleFault)
}

///|
/// Raised by a function of the module after it called `abort` of the host.
#derive(Eq, Debug)
pub(all) suberror Aborted {
  Aborted(ModuleFault)
}

///|
pub impl Show for Aborted with fn output(self, logger) {
  let Aborted(fault) = self
  Show::output(fault, logger)
}

///|
/// The text with only ASCII characters, because a host can read the bytes of an
/// abort message as characters.
fn ascii(text : String) -> String {
  let buf = StringBuilder()
  for char in text {
    if char is ('\u{20}'..<='\u{7e}') {
      buf.write_char(char)
    } else {
      buf.write_string("\\u{\{char.to_int().to_string(radix=16)}}")
    }
  }
  buf.to_string()
}
