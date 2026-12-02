///|
fn main {
  let result = run(program_args())
  match result {
    Text(text) => println(text)
    Unknown(command) => {
      eprintln("mission-control: unknown command '\{command}'")
      eprintln(usage())
      @env.exit(result.exit_code().to_int())
    }
    MissingVerb(text) => {
      eprintln(text)
      @env.exit(result.exit_code().to_int())
    }
    Pending(command) => {
      eprintln(
        "mission-control: '\{command.path_text()}' is not available in this version",
      )
      @env.exit(result.exit_code().to_int())
    }
  }
}
