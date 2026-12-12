///|
/// Run one command and give its outcome. The host does the I/O; the core renders the result.
async fn execute(command : Command) -> Outcome {
  match command {
    Help => help_outcome()
    FactoryHelp => factory_help_outcome()
    PortHelp => port_help_outcome()
    Version(format) => version_outcome(format)
    InspectStandards(dir) => {
      let snapshot = @host.inspect_standards(dir)
      let stdout = [
        "Directory  \{dir.text()}",
        "SHA-256  \{snapshot.digest.text()}",
        snapshot.manifest.text(),
      ]
      { stdout, stderr: [], exit_code: Success, }
    }
    Standards(action, repo) => {
      let lock = @host.standards(repo, action)
      let stdout = []
      for node in lock.nodes {
        let pin = node.pin
        stdout.push(
          "\{pin.id.text()}  \{pin.directory.text()}  \{pin.digest.text()}",
        )
        for dependency in node.dependencies() {
          stdout.push("  requires \{dependency.text()}")
        }
      }
      { stdout, stderr: [], exit_code: Success, }
    }
    OpenSpec(Check(scope, format), repository) => {
      let report = @host.check_schema(repository, check_level(scope)) catch {
        error =>
          return check_error_outcome(
            repository.text(),
            check_error_text(error),
            scope,
            format,
          )
      }
      check_outcome(
        report.root(),
        report.schema(),
        report.problems(),
        scope,
        format,
      )
    }
    OpenSpec(Install(schema), repository) =>
      install_outcome(@host.install_schema(repository, tool(), schema))
    OpenSpec(Setup, repository) => setup_outcome(@host.setup_schema(repository))
    FactoryBundle(FactoryInstall(agents, profile), repository) =>
      install_factory(repository, agents, profile)
    FactoryBundle(FactoryCheck(scope, format), repository) =>
      check_factory(repository, scope, format)
    FactoryConverge(options) => {
      let reader = @converge_git.GitReader(
        @extension.RepositoryPath::RepositoryPath("."),
      )
      execute_converge(options, base => reader.read_report(base))
    }
    Factory(factory_cmd) =>
      execute_factory(factory_cmd) catch {
        err => factory_failure_outcome(["\{err}"])
      }
    Port(port_cmd) => {
      let reader = @port_git.PortReader()
      execute_port(port_cmd, cmd => {
        match cmd {
          PortStatus(opts) => reader.read_status(opts)
          PortCheck(opts) => reader.read_check(opts)
        }
      })
    }
  }
}

///|
async fn main {
  let parsed : Result[Command, UsageError] = Ok(parse(@env.args()[1:])) catch {
    error => Err(error)
  }
  let outcome = match parsed {
    Err(error) => usage_outcome(error)
    Ok(command) =>
      execute(command) catch {
        @host.CheckFailed(problems) =>
          failure_outcome(problems.map(p => p.message()))
        @host.SchemaCheckFailed(problems) =>
          failure_outcome(problems.map(p => p.message()))
        error => failure_outcome(["\{error}"])
      }
  }
  for line in outcome.stdout {
    println(line)
  }
  for line in outcome.stderr {
    eprintln(line)
  }
  if outcome.exit_code != Success {
    @env.exit(outcome.exit_code.to_int())
  }
}
