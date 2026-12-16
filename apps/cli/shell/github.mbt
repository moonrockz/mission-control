///|
#cfg(target="native")
#borrow(buffer)
extern "C" fn read_hidden(buffer : FixedArray[Byte], size : Int32) -> Int32 = "mc_read_github_token"

///|
#cfg(target="native")
fn protected_input() -> String? {
  let bytes : FixedArray[Byte] = FixedArray::make(2560, 0)
  defer (for i in 0..<bytes.length() {
    bytes[i] = 0
  })
  let n = read_hidden(bytes, bytes.length())
  guard n > 0 && n <= bytes.length() else { return None }
  let text = StringBuilder()
  for i in 0..<n {
    text.write_char(bytes[i].to_int().unsafe_to_char())
  }
  Some(text.to_string())
}

///|
#cfg(target="wasm")
fn protected_input() -> String? {
  None
}

///|
#cfg(target="native")
fn interactive_account() -> Bool {
  is_terminal(0) != 0 && is_terminal(1) != 0 && is_terminal(2) != 0
}

///|
#cfg(target="wasm")
fn interactive_account() -> Bool {
  false
}

///|
#cfg(target="native")
#borrow(code)
extern "C" fn console_prompt(
  code : Bytes,
  length : Int32,
  remaining : Int32,
) -> Int32 = "mc_github_prompt"

///|
#cfg(target="native")
fn device_prompt(
  code : @app.GitHubUserCode,
  remaining : Int32,
) -> @command.DevicePromptAction {
  let bytes = @utf8.encode(code.display())
  match console_prompt(bytes, bytes.length(), remaining) {
    1 => Poll
    2 => Copy
    3 => CopyAndOpen
    _ => Cancel
  }
}

///|
#cfg(target="wasm")
fn device_prompt(
  _code : @app.GitHubUserCode,
  _remaining : Int32,
) -> @command.DevicePromptAction {
  Cancel
}

///|
impl @command.Launcher for MachineLauncher with fn github(self, info) {
  let server = self.server_of(info)
  let session = server.github_review() catch {
    _ => raise Refused("Cannot open a private GitHub review.")
  }
  {
    prompt: device_prompt,
    send: async fn(action) raise @command.LaunchFailure {
      guard !(action
        is (Device | Token | PrepareReads({ credential: Pat | Device, .. }))) ||
        interactive_account() else {
        raise Refused(
          "Use the native CLI in an interactive terminal or open Account in your browser.",
        )
      }
      let token = if action is (Token | PrepareReads({ credential: Pat, .. })) {
        guard protected_input() is Some(value) else {
          raise Refused("Protected input cancelled or unavailable.")
        }
        Some(value)
      } else {
        None
      }
      session.send(action, token?) catch {
        _ =>
          raise Refused(
            "GitHub verification expired or was refused. Check Account for the current link.",
          )
      }
    },
  }
}
