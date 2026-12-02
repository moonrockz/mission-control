///|
/// Runs one invocation. `args` does not include the program name.
pub async fn execute(args : ArrayView[String], host : Host) -> Outcome {
  let (command, rest) = @contracts.Command::parse(args) catch {
    UnknownCommand(words) =>
      return {
        lines: [
          Stderr("mission-control: unknown command '\{words}'"),
          Stderr(usage()),
        ],
        exit: ExitCode::usage(),
      }
    MissingVerb(noun) =>
      return { lines: [Stderr(noun_usage(noun))], exit: ExitCode::usage(), }
  }
  let request = @request.Request::parse(command, rest) catch {
    e =>
      return {
        lines: [
          Stderr("mission-control: \{e.message()}"),
          Stderr(
            "Run 'mission-control \{command.path_text()} --help' for help.",
          ),
        ],
        exit: ExitCode::usage(),
      }
  }
  // The kb and config commands read paths with `/` between names only.
  if host.platform is Some(Windows) &&
    !(request is (Help | Version | CommandHelp(_))) {
    return {
      lines: [
        Stderr(
          "mission-control: '\{command.path_text()}' does not support Windows yet",
        ),
      ],
      exit: ExitCode::failure(),
    }
  }
  match request {
    Help => { lines: [Stdout(usage())], exit: ExitCode::success(), }
    CommandHelp(c) =>
      { lines: [Stdout(command_usage(c))], exit: ExitCode::success(), }
    Version =>
      {
        lines: [Stdout("mission-control " + @contracts.version().to_string())],
        exit: ExitCode::success(),
      }
    ConfigShow(format) => config_show(host, format)
    Validate(r) => kb_validate(host, r)
    RulesList(r) => rules_list(host, r)
    RulesShow(name, r) => rules_show(host, name, r)
    RulesCheck(paths, format) => rules_check(host, paths, format)
    RulesTest(paths, format) => rules_test(host, paths, format)
    ProfilesList(format) => profiles_list(format)
    ProfilesShow(name, format) => profiles_show(name, format)
  }
}
