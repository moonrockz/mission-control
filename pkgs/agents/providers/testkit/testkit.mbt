///|
/// The ID of a POSIX process, which a test script wrote to a file.
pub struct ProcessId {
  value : Int32
}

///|
/// The ID in `text`, such as `4711` with a line end. Raises when the text is not a positive number.
pub fn ProcessId::ProcessId(text : String) -> ProcessId raise {
  let trimmed = text.trim()
  let value = @string.parse_int(trimmed) catch {
    _ => fail("\{trimmed} is not a process ID")
  }
  guard value > 0 else { fail("\{trimmed} is not a process ID") }
  { value, }
}

///|
/// The ID that a test script wrote to the file at `path`. Raises when the file is missing, cannot be read, or has
/// no process ID, so a test cannot pass without its helper.
pub async fn ProcessId::read(path : String) -> ProcessId {
  let text = @fs.read_file(path).text() catch {
    error => fail("the process ID file \{path} cannot be read: \{error}")
  }
  ProcessId(text)
}

///|
pub fn ProcessId::to_string(self : ProcessId) -> String {
  self.value.to_string()
}

///|
/// Whether the process is gone within `limit_ms`. A killed process whose parent ended stays a zombie until the
/// init process collects it, and `kill -0` succeeds for a zombie, so one check at once after a kill can see a
/// process that already ended.
pub async fn ProcessId::ends_within(
  self : ProcessId,
  limit_ms~ : Int32 = 2000,
) -> Bool {
  let poll_ms = 40
  let mut waited = 0
  for ;; {
    let code = @process.run(
      "/bin/kill",
      ["-0", self.to_string()],
      inherit_env=false,
    )
    if code != 0 {
      return true
    }
    if waited >= limit_ms {
      return false
    }
    @async.sleep(poll_ms)
    waited = waited + poll_ms
  }
}

///|
/// Ends the process with `SIGKILL`, so a failed test leaves no process. An error is ignored.
pub async fn ProcessId::kill(self : ProcessId) -> Unit {
  ignore(
    @process.run("/bin/kill", ["-9", self.to_string()], inherit_env=false) catch {
      _ => 0
    },
  )
}
