///|
/// A review is read-only unless the person supplies the digest or confirms
/// the displayed review in the same session.
#derive(Eq, Debug)
pub(all) enum ReviewMode {
  Preview
  Interactive
  Confirm(String)
}

///|
fn parse_setup(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut status = false
  let mut instance = None
  let mut folder = None
  let mut selected : (String, String)? = None
  let mut workspace = None
  let mut copy = false
  let mut options : @app.RepositoryOptions = {
    product: true,
    knowledge: true,
    workflow: false,
  }
  let mut mode : ReviewMode = Preview
  let mut modifier = None
  while r.next() is Some((arg, inline)) {
    match arg {
      "--status" if inline is None => status = true
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      "--starter"
      | "--demo"
      | "--existing"
      | "--project"
      | "--reset-demo"
      | "--exit-demo" => {
        if selected is Some((first, _)) {
          raise Conflict(first, arg)
        }
        let value = r.value(arg, inline)
        guard !value.trim().is_empty() else { raise MissingValue(arg) }
        selected = Some((arg, value))
      }
      "--workspace" => {
        if workspace is Some(_) {
          raise UnexpectedArgument(arg)
        }
        let value = r.value(arg, inline)
        workspace = Some(
          @app.WorkspaceId(value) catch {
            _ => raise InvalidValue(arg, value, "use a workspace URN")
          },
        )
      }
      "--demo-copy" if inline is None => copy = true
      "--no-product" | "--no-knowledge" | "--workflow" if inline is None => {
        modifier = Some(arg)
        options = match arg {
          "--no-product" => { ..options, product: false, }
          "--no-knowledge" => { ..options, knowledge: false, }
          _ => { ..options, workflow: true, }
        }
      }
      "--interactive" if inline is None => {
        guard mode is Preview else { raise UnexpectedArgument(arg) }
        mode = Interactive
      }
      "--confirm" => {
        guard mode is Preview else { raise UnexpectedArgument(arg) }
        let digest = r.value(arg, inline)
        guard !digest.trim().is_empty() else { raise MissingValue(arg) }
        mode = Confirm(digest)
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if folder is None => folder = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  let request : InstanceRequest = { instance, format: Text, }
  if workspace is Some(_) && !(selected is Some(("--project", _))) {
    raise Needs("--workspace", "--project")
  }
  if copy && !(selected is Some(("--project" | "--existing", _))) {
    raise Needs("--demo-copy", "--project or --existing")
  }
  guard selected is Some((flag, value)) else {
    if modifier is Some(_) || !(mode is Preview) {
      raise MissingArgument("repository option")
    }
    return Setup(folder, status, request)
  }
  if status {
    raise Conflict(flag, "--status")
  }
  if folder is Some(path) {
    raise Conflict(flag, path)
  }
  let target : @app.RepositoryTarget = match flag {
    "--starter" => Starter(value)
    "--demo" => Demo(value)
    "--existing" => if copy { CopyPath(value) } else { Existing(value) }
    _ => {
      let id = @app.ProjectId(value) catch {
        _ => raise InvalidValue(flag, value, "use a project URN")
      }
      match flag {
        "--reset-demo" => ResetDemo(id)
        "--exit-demo" => ExitDemo(id)
        _ =>
          if copy {
            DemoCopy(id, workspace)
          } else {
            Registered(id, workspace)
          }
      }
    }
  }
  if modifier is Some(option) &&
    !(target is (Starter(_) | Existing(_) | Registered(_, _))) {
    raise Conflict(if copy { "--demo-copy" } else { flag }, option)
  }
  RepositorySetup(target, options, mode, request)
}
