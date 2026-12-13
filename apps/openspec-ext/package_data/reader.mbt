///|
/// The largest compressed artifact.
pub let max_package_bytes : Int32 = 16 * 1024 * 1024

///|
let max_expanded : Int32 = 32 * 1024 * 1024

///|
let max_entries : Int32 = 1024

///|
priv struct Contents {
  folders : Array[@standards.Path]
  files : Array[@standards.File]
}

///|
fn Contents::add(
  self : Contents,
  name : String,
  data : BytesView,
  directory~ : Bool,
) -> Unit raise @standards.Problem {
  guard self.folders.length() + self.files.length() < max_entries else {
    raise @standards.Invalid("too many package entries")
  }
  if directory {
    guard data.is_empty() else {
      raise @standards.Invalid("directory has data")
    }
    let path = if name.has_suffix("/") {
      name[:name.length() - 1].to_owned()
    } else {
      name
    }
    self.folders.push(@standards.Path(path))
  } else {
    self.files.push({ path: @standards.Path(name), bytes: data.to_owned(), })
  }
}

///|
fn Contents::select(
  self : Contents,
  root : @standards.Path,
) -> @standards.Snapshot raise @standards.Problem {
  @standards.check_tree(
    self.files.iter().map(f => f.path),
    directories=self.folders.iter(),
  )
  let prefix = root.text() + "/"
  let files = []
  for file in self.files {
    let name = file.path.text()
    if name.has_prefix(prefix) {
      let path = @standards.Path(name[prefix.length():].to_owned())
      files.push(@standards.File::{ path, bytes: file.bytes, })
    }
  }
  @standards.Snapshot(ReadOnlyArray::from_array(files))
}

///|
fn read_zip(
  bytes : Bytes,
  contents : Contents,
  limit~ : Int32 = max_expanded,
) -> Unit raise @standards.Problem {
  let limits = @zip.ReadLimits(
    max_package_bytes~,
    max_entries~,
    max_entry_uncompressed_bytes=limit,
    max_total_uncompressed_bytes=limit,
  )
  let archive = @zip.read_all(bytes, limits~) catch {
    e => raise @standards.Invalid("invalid ZIP: \{e}")
  }
  for entry in archive.entries() {
    let name = entry.name()
    let directory = name.has_suffix("/")
    let attributes = entry.external_attributes()
    let mode = (attributes >> 16) & 0o170000U
    // Reject reparse points and conflicts with a directory marker.
    guard (attributes & 0x400U) == 0U &&
      (directory || (attributes & 0x10U) == 0U) &&
      (
        mode == 0U ||
        (directory && mode == 0o040000U) ||
        (!directory && mode == 0o100000U)
      ) else {
      raise @standards.Invalid("refused ZIP link or special entry: \{name}")
    }
    contents.add(name, entry.data(), directory~)
  }
}

///|
fn read_gzip(
  bytes : Bytes,
  contents : Contents,
  limit~ : Int32 = max_expanded,
) -> Unit raise @standards.Problem {
  let tar = @gzip.decompress(bytes, max_output_bytes=limit) catch {
    e => raise @standards.Invalid("invalid gzip: \{e}")
  }
  read_tar(tar, contents)
}

///|
/// Verify the whole artifact before reading the selected bundle.
pub fn unpack(
  source : @standards.PackageSource,
  root : @standards.Path,
  bytes : Bytes,
) -> @standards.Snapshot raise @standards.Problem {
  guard bytes.length() <= max_package_bytes else {
    raise @standards.Invalid("package too large")
  }
  guard @managed.Digest::of(bytes) == source.checksum else {
    raise @standards.Invalid("package SHA-256 mismatch")
  }
  let contents : Contents = { folders: [], files: [], }
  match source.channel {
    Zip | Maven => read_zip(bytes, contents)
    GitHub if source.location.text().has_suffix(".zip") =>
      read_zip(bytes, contents)
    GitHub | TarGz | Npm => read_gzip(bytes, contents)
  }
  contents.select(root)
}
