// Secrets from a native interactive terminal. The terminal does not show them.
// There is no other way in: a pipe, an argument, an environment variable and an
// ordinary line are never read as a secret.

///|
/// What a person enters.
// Password sign-in is not a command yet. Task 5.1 adds it.
#warnings("-unused_constructor")
priv enum Secret {
  GitHubToken
  Password
}

///|
#cfg(target="native")
fn Secret::prompt(self : Secret) -> String {
  match self {
    GitHubToken => "GitHub personal access token"
    Password => "Password"
  }
}

///|
/// The end of one entry.
// The Wasm build only has `Unavailable`.
#warnings("-unused_constructor")
priv enum SecretEntry {
  Entered(String)
  Cancelled
  /// A character that the secret cannot have, or an input that is too long.
  Unusable
  /// The program cannot hide what the person types here.
  Unavailable
}

///|
#cfg(target="native")
#borrow(prompt, buffer)
extern "C" fn read_hidden(
  prompt : Bytes,
  prompt_length : Int32,
  text : Int32,
  buffer : FixedArray[Byte],
  size : Int32,
) -> Int32 = "mc_read_secret"

///|
/// Ask for a secret and wait for the person.
#cfg(target="native")
fn Secret::read(self : Secret) -> SecretEntry {
  let bytes : FixedArray[Byte] = FixedArray::make(2560, 0)
  defer (for i in 0..<bytes.length() {
    bytes[i] = 0
  })
  let prompt = @utf8.encode(self.prompt())
  let text = if self is Password { 1 } else { 0 }
  SecretEntry::of_native(
    read_hidden(prompt, prompt.length(), text, bytes, bytes.length()),
    bytes,
  )
}

///|
#cfg(target="wasm")
fn Secret::read(_ : Secret) -> SecretEntry {
  Unavailable
}

///|
/// Read the result of the terminal code. An empty entry is a cancelled one.
#cfg(target="native")
fn SecretEntry::of_native(
  result : Int32,
  bytes : FixedArray[Byte],
) -> SecretEntry {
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
/// The secret, or the reason that the command stops.
fn SecretEntry::secret(
  self : SecretEntry,
) -> String raise @command.LaunchFailure {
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
