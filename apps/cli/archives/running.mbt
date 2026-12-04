///|
/// How long the installation waits for the end of an app that runs, in milliseconds. The
/// process of a server can end a moment after `mission-control stop`.
let stop_limit : Int64 = 5_000

///|
/// Raises an error when the app runs and does not end in a short time.
async fn Site::check_stopped(self : Site) -> Unit {
  let end = @async.now() + stop_limit
  while self.runs() {
    guard @async.now() < end else {
      raise @desktop.ProviderError::AppRuns(folder=self.place.folder())
    }
    @async.sleep(200)
  }
}

///|
/// True when the app runs. Its server is a process of the same program, and it continues
/// after the window closes.
async fn Site::runs(self : Site) -> Bool {
  let binary = self.place.binary().to_string()
  match self.platform {
    // Windows opens no program for writing while it runs.
    Windows =>
      try @fs.open(binary, mode=ReadWrite).close() catch {
        @os_error.OSError(_) as error if error.is_ENOENT() => false
        // ERROR_SHARING_VIOLATION
        @os_error.OSError(32, ..) => true
        error => raise StepError("\{binary} cannot be changed: \{error}")
      } noraise {
        _ => false
      }
    MacOs => {
      // `-ww` gives complete lines. A path that `ps` cut would not match.
      let (code, out) = @process.collect_stdout("/bin/ps", [
        "-A", "-ww", "-o", "comm=",
      ])
      guard code == 0 else {
        raise StepError("/bin/ps failed with exit code \{code}.")
      }
      self.runs_in(
        out.text().split("\n").map(line => line.trim_end().to_owned()).collect(),
      )
    }
    // Each process has a link to its program. The link of another user cannot be read, and
    // a process can end during the check.
    Linux => {
      let programs = []
      for name in @fs.readdir("/proc") {
        if name.iter().all(c => c is ('0'..<='9')) {
          programs.push(
            @fs.realpath("/proc/\{name}/exe") catch {
              _ => continue
            },
          )
        }
      }
      self.runs_in(programs)
    }
  }
}

///|
/// True when the app is in a list with the programs that run. The app starts its server with
/// its real path, and the base folder can have a link in its path. So the function compares
/// the real paths.
async fn Site::runs_in(self : Site, programs : Array[String]) -> Bool {
  let binary = self.place.binary().to_string()
  // Without the file, only the text can match.
  let real = @fs.realpath(binary) catch { _ => binary }
  for program in programs {
    if program == binary || program == real {
      return true
    }
    let is_absolute = program
      is (['/', ..]
      | ['\\', '\\', ..]
      | ['A'..<='Z' | 'a'..<='z', ':', '\\', ..])
    if is_absolute && (@fs.realpath(program) catch { _ => "" }) == real {
      return true
    }
  }
  false
}
