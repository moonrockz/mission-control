///|
/// Where the suite finds a program of a run block.
#derive(Eq, Debug)
pub(all) enum ProgramFile {
  /// The system starts this file.
  Found(String)
  /// A file without a file extension, which Windows does not start. The suite runs a copy
  /// with the ending `.exe`.
  NeedsCopy(String)
  /// No folder of the `PATH` has the program.
  Absent
}

///|
/// True for the absolute path of a folder: `/a`, `C:\a` or `\\server\share`.
fn is_absolute(path : String) -> Bool {
  path
  is (['/', ..]
  | ['\\', '\\', ..]
  | ['A'..<='Z' | 'a'..<='z', ':', '\\' | '/', ..])
}

///|
/// The folders of a `PATH`. A folder that is not absolute is for the working folder, and a
/// program there is not the one that the reader means.
pub fn path_folders(
  text : String,
  platform : @core.Platform,
) -> ReadOnlyArray[String] {
  let separator = if platform is Windows { ";" } else { ":" }
  ReadOnlyArray::from_iter(
    text
    .split(separator)
    .map(folder => folder.trim(chars="\"").to_owned())
    // On Windows `/a` is for the drive of the working folder.
    .filter(folder => {
      is_absolute(folder) && (folder is ['/', ..]) != (platform is Windows)
    }),
  )
}

///|
/// The files of a folder that can be a program, in the order of the search. On Windows the
/// file with the ending `.exe` comes first, and then the file without a file extension, as
/// the release of `extism-js` for Windows has.
pub fn program_files(
  folder : String,
  program : String,
  platform : @core.Platform,
) -> ReadOnlyArray[String] {
  match platform {
    Windows => ["\{folder}/\{program}.exe", "\{folder}/\{program}"]
    MacOs | Linux => ["\{folder}/\{program}"]
  }
}

///|
/// Finds a program in the folders of the `PATH`, in order. `present` has the files of
/// `program_files` that exist and that the system can start or copy.
pub fn find_program(
  program : String,
  folders : ArrayView[String],
  platform : @core.Platform,
  present : ArrayView[String],
) -> ProgramFile {
  for folder in folders {
    for i, file in program_files(folder, program, platform) {
      if present.contains(file) {
        return if platform is Windows && i == 1 {
          NeedsCopy(file)
        } else {
          Found(file)
        }
      }
    }
  }
  Absent
}
