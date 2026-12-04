///|
/// Gets an archive from a source, checks it and writes it to a path. A source cannot skip
/// the check. An archive that is not the one of the list does not stay.
async fn get_archive(
  source : &@desktop.ReleaseSource,
  version : @contracts.Version,
  archive : @desktop.ArchiveFile,
  path : String,
  report : Report,
) -> Unit {
  let wrong = @desktop.ProviderError::WrongArchive(archive.name())
  report(ArchiveStarted(archive))
  let hash = @crypto.SHA256::new()
  let mut bytes = 0L
  let file = @fs.open(
    path,
    mode=WriteOnly,
    create_mode=CreateNew,
    permission=0o600,
  ) catch {
    error => raise StepError("\{path} cannot be made: \{error}")
  }
  // Windows deletes no open file, so this comes after the close.
  errdefer (@async.protect_from_cancel(() => @fs.remove(path)) catch {
    _ => ()
  })
  defer file.close()
  source.fetch(version, archive, write=chunk => {
    bytes += chunk.length().to_int64()
    guard bytes <= archive.size() else { raise wrong }
    hash.update(chunk)
    file.write(chunk) catch {
      error => raise StepError("\{path} cannot be written: \{error}")
    }
    report(ArchiveProgress(archive, bytes~))
  })
  guard bytes == archive.size() &&
    hex(hash.finalize()) == archive.sha256().to_string() else {
    raise wrong
  }
}

///|
/// The bytes as lower-case hexadecimal digits.
fn hex(bytes : FixedArray[Byte]) -> String {
  let text = StringBuilder()
  for byte in bytes {
    text.write_string(byte.to_hex().to_lower())
  }
  text.to_string()
}

///|
/// The folder of Windows itself.
fn system_root(env_vars : Map[String, String]) -> String {
  env_vars
  .iter()
  .find_first(entry => entry.0.to_upper() == "SYSTEMROOT")
  .map(entry => entry.1)
  .unwrap_or("C:\\Windows")
}

///|
/// The full path of the `tar` of the system.
async fn tar_program(
  platform : @core.Platform,
  env_vars : Map[String, String],
) -> String {
  let paths = match platform {
    Windows => ["\{system_root(env_vars)}\\System32\\tar.exe"]
    MacOs | Linux => ["/usr/bin/tar", "/bin/tar"]
  }
  for path in paths {
    if @fs.exists(path) {
      return path
    }
  }
  raise StepError(
    "The system has no tar at \{paths.join(" or ")}, which unpacks the app.",
  )
}

///|
/// Unpacks an archive into a new folder.
async fn unpack(tar : String, archive : String, folder : String) -> Unit {
  make_folder(folder)
  run_tool(tar, ["-xzf", archive, "-C", folder])
}

///|
/// The files and folders that only the engine has, as short as possible: a folder that the
/// app does not have is one entry.
async fn engine_roots(
  engine : String,
  app : String,
) -> Array[@desktop.EnginePath] {
  let roots = []
  async fn collect(prefix : String) -> Unit {
    let folder = if prefix == "" { engine } else { join(engine, prefix) }
    for name in @fs.readdir(folder, sort=true) {
      let path = if prefix == "" { name } else { "\{prefix}/\{name}" }
      let is_shared = kind_of(join(engine, path)) is Some(Directory) &&
        kind_of(join(app, path)) is Some(Directory)
      if is_shared {
        collect(path)
      } else {
        roots.push(
          @desktop.EnginePath(path) catch {
            _ =>
              raise StepError(
                "The engine has a file with the name '\{path}', which an app cannot have.",
              )
          },
        )
      }
    }
  }

  collect("")
  roots
}
