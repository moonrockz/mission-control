///|
/// The native form of the command, with the host that runs the module of an extension.
async fn main {
  @shell.run(extension_host=@extism_host.ExtismHost())
}
