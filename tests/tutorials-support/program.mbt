///|
/// Where the suite finds a program of a run block.
#derive(Eq, Debug)
pub enum ProgramFile {
  /// The system starts this file.
  Found(String)
  /// A file without a file extension, which Windows does not start. The suite runs a copy
  /// with the ending `.exe`.
  NeedsCopy(String)
  /// No folder of the `PATH` has the program.
  Absent
}

///|
/// The folders of a `PATH`. A folder that is not absolute is for the working folder, and a
/// program there is not the one that the reader means. On Windows `/a` is for the drive of
/// the working folder, so it is not absolute either.
pub fn path_folders(
  text : String,
  platform : @core.Platform,
) -> ReadOnlyArray[@core.FolderPath] {
  let separator = if platform is Windows { ";" } else { ":" }
  ReadOnlyArray::from_iter(
    text
    .split(separator)
    .filter_map(folder => {
      try @core.FolderPath(folder.to_owned(), platform) catch {
        _ => None
      } noraise {
        path => Some(path)
      }
    }),
  )
}

///|
/// The path of a file with the name `name` in a folder.
fn file_in(folder : @core.FolderPath, name : String) -> String {
  let text = folder.to_string()
  if text.has_suffix(folder.separator()) {
    text + name
  } else {
    text + folder.separator() + name
  }
}

///|
/// The files of a folder that can be a program, in the order of the search. On Windows the
/// file with the ending `.exe` comes first, and then the file without a file extension, as
/// the release of `extism-js` for Windows has.
pub fn program_files(
  folder : @core.FolderPath,
  program : String,
) -> ReadOnlyArray[String] {
  match folder.platform() {
    Windows => [file_in(folder, "\{program}.exe"), file_in(folder, program)]
    MacOs | Linux => [file_in(folder, program)]
  }
}

///|
/// Finds a program in the folders of the `PATH`, in order. `present` has the files of
/// `program_files` that exist and that the system can start or copy.
pub fn find_program(
  program : String,
  folders : ArrayView[@core.FolderPath],
  present : ArrayView[String],
) -> ProgramFile {
  for folder in folders {
    for i, file in program_files(folder, program) {
      if present.contains(file) {
        return if folder.platform() is Windows && i == 1 {
          NeedsCopy(file)
        } else {
          Found(file)
        }
      }
    }
  }
  Absent
}
