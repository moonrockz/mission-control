// The extensions of a workspace in the server (the change `add-extension-host`): what the
// server gets from the program that starts it, the bounded read of the file of a used
// extension inside the workspace, and the source that each rule plan asks.

///|
/// What a server gets for the extensions of its workspaces from the program that starts it:
/// the permit that the program read from the configuration of the machine, and the extension
/// host of the program. The server reads no permit, and a file of a workspace cannot give it.
pub struct ServerExtensions {
  permit : @core.ProjectExtensions
  host : &@extension.ExtensionHost?
}

///|
/// The defaults are the permit `deny` and no host.
pub fn ServerExtensions::ServerExtensions(
  permit~ : @core.ProjectExtensions = Deny,
  host? : &@extension.ExtensionHost,
) -> ServerExtensions {
  { permit, host, }
}

///|
/// The module of a used extension, or the reason that the server read no byte of its file.
priv enum FoundExtension {
  Module(@extension.ExtensionModule)
  Refused(@extension.UnavailableReason)
}

///|
/// The extensions of one request for a workspace. A read of a file is asynchronous and the
/// merge of a rule plan is not, so the server reads the file of each used extension one time
/// for a request, before the merge. Each rule plan then asks the host again, and so each
/// rule plan has its own call ports.
priv struct WorkspaceExtensions {
  server : ServerExtensions
  /// The declarations of the committed project configuration. Each one is a declaration of
  /// a project.
  declarations : ReadOnlyArray[@packs.ExtensionDeclaration]
  /// The committed file of each declaration.
  files : ReadOnlyArray[(@extension.ExtensionName, String)]
  /// The answer for each used name that has a declaration. Only `read_used` adds to it.
  found : Map[@extension.ExtensionName, FoundExtension]
}

///|
fn WorkspaceExtensions::WorkspaceExtensions(
  server : ServerExtensions,
  declarations : ReadOnlyArray[@packs.ExtensionDeclaration],
  files : ReadOnlyArray[(@extension.ExtensionName, String)],
) -> WorkspaceExtensions {
  { server, declarations, files, found: Map([]), }
}

///|
/// The state of one extension for one new set of extensions. A name without a declaration
/// has no answer.
fn WorkspaceExtensions::state(
  self : WorkspaceExtensions,
  name : @extension.ExtensionName,
) -> @extension.ExtensionState? {
  match self.found.get(name) {
    Some(Refused(reason)) => Some(Unavailable(reason))
    Some(Module(module_)) =>
      match self.server.host {
        Some(host) => Some(host.load(module_))
        None => Some(Unavailable(NoHost))
      }
    None =>
      // A declared name that no caller gave to `read_used`: the server read no file for it.
      if self.declarations.iter().any(declaration => declaration.name == name) {
        Some(
          Unavailable(
            FileRefused("the server did not read the file of the extension"),
          ),
        )
      } else {
        None
      }
  }
}

///|
/// The source that a rule plan asks. Each set that it opens loads a used extension again
/// from the bytes of the request.
fn WorkspaceExtensions::source(
  self : WorkspaceExtensions,
) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => @extension.ExtensionSet(name => self.state(name)))
}

///|
/// Reads the bytes of the file of a declaration with a bounded read inside the workspace. It
/// checks the real path, the kind and the size before it reads content, and it does not
/// decode the bytes as text.
async fn read_extension_file(
  paths : CommentsPaths,
  declaration : @packs.ExtensionDeclaration,
  on_file_read : ((String) -> Unit)?,
  limit : Int64,
) -> FoundExtension noraise {
  let display = declaration.file.as_str()
  let refused = (reason : String) => {
    FoundExtension::Refused(FileRefused(reason))
  }
  let no_look = (reason : String) => {
    refused("the server cannot inspect the file `\{display}`: \{reason}")
  }
  guard resolve_candidate_path(paths.root, display) is Some(target) else {
    return refused("the file `\{display}` is not a path of the workspace")
  }
  let style = server_policy_path_style()
  let root = paths.real_root.to_string()
  let real = match
    resolve_contained_path(target, paths.root, paths.real_root, style) {
    PathMissing => return refused(@core.extension_absent_file_reason(display))
    PathOutsideRoot =>
      return refused(
        @core.extension_refused_file_reason(OutsideRoot(path=display, root~)),
      )
    PathError(reason) => return no_look(reason)
    PathContained(real~) => real.to_string()
  }
  let kind : @packs.PolicyFileKind = match
    (@fs.kind(real, follow_symlink=true) catch {
      error => return no_look(reason_of(error))
    }) {
    Regular => Regular
    Directory => Directory
    SymLink => SymLink
    _ => Other
  }
  let size : Int64 = if kind is Regular {
    try {
      let file = @fs.open(real, mode=ReadOnly)
      defer file.close()
      file.size()
    } catch {
      error => return no_look(reason_of(error))
    }
  } else {
    0L
  }
  if @packs.check_policy_file(
      display_path=display,
      real_path=real,
      required_root=Some(root),
      kind~,
      size~,
      limit~,
      style=Some(style),
    )
    is Err(error) {
    return refused(@core.extension_refused_file_reason(error))
  }
  if on_file_read is Some(hook) {
    hook(display)
  }
  let read = read_limited(real, limit) catch {
    error =>
      return refused(
        "the server cannot read the file `\{display}`: \{reason_of(error)}",
      )
  }
  match read {
    NoFile => refused(@core.extension_absent_file_reason(display))
    // The file grew after the check of its size.
    OverLimit =>
      refused(
        "the file `\{display}` has more bytes than the limit of \{limit} bytes",
      )
    Content(bytes) =>
      Module(
        @extension.ExtensionModule(
          declaration.name,
          bytes,
          digest?=declaration.digest,
          limits=declaration.limits,
        ),
      )
  }
}

///|
/// Prepares each used extension that this request did not prepare before, with the steps of
/// the design in their order: a name without a declaration reads nothing; then the host of
/// the program and the permit that the program gave, which read no file; then the checks of
/// the file and one read of its bytes. `on_file_read` runs before the server reads content.
/// `limit` is the largest file that the server reads, and only a test gives a different one.
async fn WorkspaceExtensions::read_used(
  self : WorkspaceExtensions,
  paths : CommentsPaths,
  uses : ArrayView[@packs.ExtensionUse],
  on_file_read? : (String) -> Unit,
  limit~ : Int64 = @core.max_extension_file_bytes,
) -> Unit noraise {
  for use_ in uses {
    let name = use_.name
    guard !self.found.contains(name) &&
      self.declarations
      .iter()
      .find_first(declaration => declaration.name == name)
      is Some(declaration) else {
      continue
    }
    let project_file = self.files
      .iter()
      .find_first(pair => pair.0 == name)
      .map(pair => pair.1)
    self.found[name] = match
      @core.project_extension_step(
        declaration,
        has_host=self.server.host is Some(_),
        permit=self.server.permit,
        project_file~,
      ) {
      NoRead(reason) => Refused(reason)
      CheckFile => read_extension_file(paths, declaration, on_file_read, limit)
    }
  }
}
