///|
/// The files of a workspace on this machine, for the dictionary commands. The
/// reads have the time limit of the machine of the server, so a network share
/// that is off cannot stop a command.
priv struct MachineWorkspaceFiles {
  machine : @server.RealMachine
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn look(self, path) {
  @server.Machine::look(self.machine, path)
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn names(self, path) {
  @server.Machine::names(self.machine, path)
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn read_file(
  self,
  path,
  limit,
) {
  @server.Machine::read_file(self.machine, path, limit)
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn real_path(
  self,
  path,
) {
  @server.Machine::real_path(self.machine, path)
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn make_folder(
  _,
  path,
) {
  try @server.make_shared_folder(path) catch {
    @server.Refusal(reason) => Failed(reason)
  } noraise {
    _ => Changed
  }
}

///|
impl @command.WorkspaceFiles for MachineWorkspaceFiles with fn write_file(
  _,
  path,
  text,
) {
  try @server.write_shared_file(path, text) catch {
    @server.Refusal(reason) => Failed(reason)
  } noraise {
    _ => Changed
  }
}
