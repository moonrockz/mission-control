///|
/// What a person sees during an installation. In a terminal, each archive has one line that
/// changes. A file gets one line for each archive, because a script cannot use the other ones.
priv enum Progress {
  /// The steps of the log are on standard error, and they say the same.
  InSteps
  InFile
  /// The text of the line that is not complete.
  InTerminal(String?)
}

///|
/// A size for people. 1 MB is 1,000,000 bytes, as the pages of a release show it.
fn size_text(bytes : Int64) -> String {
  "\{number_of(bytes, size=bytes)} \{unit_of(bytes)}"
}

///|
fn unit_of(size : Int64) -> String {
  if size < 1_000_000L {
    "kB"
  } else {
    "MB"
  }
}

///|
/// The bytes in the unit of the size.
fn number_of(bytes : Int64, size~ : Int64) -> Int64 {
  if size < 1_000_000L {
    (bytes + 999L) / 1000L
  } else {
    (bytes + 500_000L) / 1_000_000L
  }
}

///|
fn part_text(part : @desktop.ReceivedPart) -> String {
  let archive = part.archive()
  let size = archive.size()
  "Getting \{archive.name().to_string()}: \{number_of(part.bytes(), size~)} of \{size_text(size)}"
}

///|
/// Ends a line that is not complete, such as before an error.
fn Progress::end(self : Progress) -> (Progress, Array[Out]) {
  match self {
    InTerminal(Some(_)) => (InTerminal(None), [StderrText("\n")])
    InSteps | InFile | InTerminal(None) => (self, [])
  }
}

///|
/// The output for the next step.
fn Progress::next(
  self : Progress,
  event : @desktop.InstallEvent,
) -> (Progress, Array[Out]) {
  match (self, event) {
    (InSteps, _) => (self, [])
    (InFile, ArchiveStarted(archive)) =>
      (
        self,
        [
          Stderr(
            "Getting \{archive.name().to_string()} (\{size_text(archive.size())})...",
          ),
        ],
      )
    (InTerminal(_), ArchiveStarted(archive)) => {
      let (_, out) = self.end()
      let text = part_text(@desktop.ReceivedPart(archive))
      (InTerminal(Some(text)), [..out, StderrText(text)])
    }
    (InTerminal(Some(old)), ArchiveProgress(part)) => {
      let text = part_text(part)
      guard text != old || part.is_complete() else { return (self, []) }
      // The text of an archive never becomes shorter, so it covers the old one.
      if part.is_complete() {
        (InTerminal(None), [StderrText("\r\{text}\n")])
      } else {
        (InTerminal(Some(text)), [StderrText("\r\{text}")])
      }
    }
    (_, Incomplete(text)) => {
      let (next, out) = self.end()
      (next, [..out, Stderr(text)])
    }
    (_, ArchiveProgress(_) | EngineKept(_) | Replacing | Installed(_)) =>
      (self, [])
  }
}
