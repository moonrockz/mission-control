///|
/// The operating system and the processor of this machine.
pub async fn this_machine(
  platform : @core.Platform,
  env_vars : Map[String, String],
) -> @desktop.Machine noraise {
  let processor = match platform {
    Windows => {
      let variable = name => {
        env_vars
        .iter()
        .find_first(entry => entry.0.to_upper() == name && entry.1 != "")
        .map(entry => entry.1)
      }
      // A process with another architecture than the machine has the first one.
      match variable("PROCESSOR_ARCHITEW6432") {
        Some(processor) => processor
        None => variable("PROCESSOR_ARCHITECTURE").unwrap_or("")
      }
    }
    // A command for Intel that runs on an Apple processor gets `x86_64` from `uname`.
    MacOs =>
      if output_of("/usr/sbin/sysctl", ["-in", "hw.optional.arm64"]) == "1" {
        "arm64"
      } else {
        output_of("/usr/bin/uname", ["-m"])
      }
    Linux =>
      match output_of("/usr/bin/uname", ["-m"]) {
        "" => output_of("/bin/uname", ["-m"])
        text => text
      }
  }
  @desktop.Machine(platform, processor)
}

///|
/// The output of a tool of the system, or no text.
async fn output_of(program : String, args : Array[String]) -> String noraise {
  let (code, out) = @process.collect_stdout(program, args) catch {
    _ => return ""
  }
  guard code == 0 else { return "" }
  out.text().trim().to_owned() catch {
    _ => ""
  }
}
