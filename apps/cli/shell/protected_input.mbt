// A GitHub token from a native interactive terminal. The terminal does not show
// it. There is no other way in: a pipe, an argument, an environment variable and
// an ordinary line are never read as a token.

///|
/// The end of one entry.
// The Wasm build only has `Unavailable`.
#warnings("-unused_constructor")
priv enum TokenEntry {
  Entered(String)
  Cancelled
  /// A character that a token cannot have, or an input that is too long.
  Unusable
  /// The program cannot hide what the person types here.
  Unavailable
}

///|
#cfg(target="native")
#borrow(buffer)
extern "C" fn read_hidden(buffer : FixedArray[Byte], size : Int32) -> Int32 = "mc_read_github_token"

///|
/// Ask for a token and wait for the person.
#cfg(target="native")
fn TokenEntry::read() -> TokenEntry {
  let bytes : FixedArray[Byte] = FixedArray::make(2560, 0)
  defer (for i in 0..<bytes.length() {
    bytes[i] = 0
  })
  TokenEntry::of_native(read_hidden(bytes, bytes.length()), bytes)
}

///|
#cfg(target="wasm")
fn TokenEntry::read() -> TokenEntry {
  Unavailable
}

///|
/// Read the result of the terminal code. An empty entry is a cancelled one.
#cfg(target="native")
fn TokenEntry::of_native(
  result : Int32,
  bytes : FixedArray[Byte],
) -> TokenEntry {
  match result {
    0 | -2 => Cancelled
    -3 => Unusable
    n if n > 0 && n <= bytes.length() =>
      Entered(@utf8.decode(Bytes::makei(n, i => bytes[i]))) catch {
        _ => Unusable
      }
    _ => Unavailable
  }
}

///|
/// The token, or the reason that the command stops.
fn TokenEntry::token(self : TokenEntry) -> String raise @command.LaunchFailure {
  match self {
    Entered(value) => value
    Cancelled => raise Refused("Cancelled. Nothing was sent.")
    Unusable =>
      raise Refused(
        "The input has a character that is not permitted, or it is too long.",
      )
    Unavailable =>
      raise Refused(
        "This terminal cannot hide what you type. Use the native command in an interactive terminal, or open Account in your browser.",
      )
  }
}
