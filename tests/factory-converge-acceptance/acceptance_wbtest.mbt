// The scenarios of `features/convergence.feature` run against the pure core
// of `factory converge` (`moonrockz/mission-control-tools/converge`), on the
// text of `git log` that the world writes. The Git tests of the reader are in
// `git_wbtest.mbt`.

///|
/// The tool of the JSON form in the scenarios. The scenarios do not compare
/// the version.
fn scenario_tool() -> @extension.Tool raise {
  @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("0.0.0"),
  )
}

///|
/// The state of one scenario.
priv struct BranchWorld {
  /// The names of the commits, the oldest first.
  names : Array[String]
  commits : Map[String, Array[String]]
  files : Map[String, String]
  mut args : Array[String]
  mut options : @converge.Options?
  mut usage_error : Bool
  mut report : @converge.Report?
}

///|
/// The object name of the commit at `index`, which `git log` writes.
fn commit_id(index : Int32) -> String {
  let digits = index.to_string()
  "c0ffee" + "0".repeat(10 - digits.length()) + digits
}

///|
/// The output of `git log` with `log_args` for the commits of the world, the
/// newest commit first.
fn BranchWorld::log(self : BranchWorld) -> String {
  let text = StringBuilder()
  for i = self.names.length() - 1; i >= 0; i = i - 1 {
    let name = self.names[i]
    text.write_string("\{@converge.commit_marker}\{commit_id(i)}\n\n")
    for line in self.commits.get(name).unwrap_or([]) {
      text.write_string(line + "\n")
    }
  }
  text.to_string()
}

///|
fn BranchWorld::add(self : BranchWorld, name : String, line : String?) -> Unit {
  if !self.names.contains(name) {
    self.names.push(name)
    self.commits[name] = []
  }
  if line is Some(line) {
    self.commits.get(name).unwrap_or([]).push(line)
  }
}

///|
fn BranchWorld::measured(
  self : BranchWorld,
) -> (@converge.Report, @converge.Options) raise {
  guard self.report is Some(report) && self.options is Some(options) else {
    fail("the branch is not measured")
  }
  (report, options)
}

///|
fn BranchWorld::exceeded(self : BranchWorld) -> Array[String] raise {
  let (report, options) = self.measured()
  report.exceeded(options).map(@converge.Exceeded::describe)
}

///|
impl @moonspec.World for BranchWorld with fn configure(self, setup) {
  setup.given3("commit {string} adds {int} lines to {string}", fn(
    name : String,
    lines : Int32,
    path : String,
  ) {
    self.add(name, Some("\{lines}\t0\t\{path}"))
  })
  setup.given3("commit {string} removes {int} lines from {string}", fn(
    name : String,
    lines : Int32,
    path : String,
  ) {
    self.add(name, Some("0\t\{lines}\t\{path}"))
  })
  setup.given2("commit {string} changes the binary file {string}", fn(
    name : String,
    path : String,
  ) {
    self.add(name, Some("-\t-\t\{path}"))
  })
  setup.given1("commit {string} changes no file", fn(name : String) {
    self.add(name, None)
  })
  setup.given2("the file {string} at HEAD contains:", fn(
    path : String,
    doc : @moonspec.DocString,
  ) {
    self.files[path] = doc.content
  })
  setup.given1("the arguments {string}", fn(text : String) {
    self.args = text.split(" ").map(part => part.to_owned()).collect()
  })
  setup.when0("the arguments are parsed", fn() {
    self.options = Some(@converge.Options::parse(self.args[:])) catch {
      _ => {
        self.usage_error = true
        None
      }
    }
  })
  setup.when0("the branch is measured", fn() raise {
    let options = @converge.Options::parse(self.args[:])
    let commits = @converge.parse_log(self.log())
    let tasks = []
    for folder in @converge.change_folders(commits[:]) {
      if self.files.get(folder.tasks_file()) is Some(text) {
        tasks.push(@converge.TaskCount::of(folder, text))
      }
    }
    self.options = Some(options)
    self.report = Some(@converge.Report(commits[:], tasks))
  })
  setup.then2("the report has {int} {word} lines", fn(
    count : Int32,
    kind : String,
  ) raise {
    let (report, _) = self.measured()
    let actual = match kind {
      "requirement" => report.requirement_lines
      "delivery" => report.delivery_lines
      _ => fail("unknown kind of lines: \{kind}")
    }
    @expect.expect(actual, label=report.render()).to_equal(count)
  })
  setup.then1("the report has {int} commits", fn(count : Int32) raise {
    let (report, _) = self.measured()
    @expect.expect(report.commits, label=report.render()).to_equal(count)
  })
  setup.then1("the report has {int} commits after the last delivery commit", fn(
    count : Int32,
  ) raise {
    let (report, _) = self.measured()
    @expect.expect(report.commits_since_delivery, label=report.render()).to_equal(
      count,
    )
  })
  setup.then1(
    "the report has {int} requirement lines after the last delivery commit",
    fn(count : Int32) raise {
      let (report, _) = self.measured()
      @expect.expect(
        report.requirement_lines_since_delivery,
        label=report.render(),
      ).to_equal(count)
    },
  )
  setup.then3(
    "the report names {string} with {int} ticked tasks and {int} open tasks",
    fn(change : String, ticked : Int32, open : Int32) raise {
      let (report, _) = self.measured()
      @expect.expect(
        report.tasks
        .iter()
        .map(task => (task.change(), task.ticked, task.open))
        .collect(),
        label=report.render(),
      ).to_equal([(change, ticked, open)])
    },
  )
  setup.then1("the report names the changes {string}", fn(
    names : String,
  ) raise {
    let (report, _) = self.measured()
    @expect.expect(
      report.tasks.iter().map(task => task.change()).collect().join(", "),
      label=report.render(),
    ).to_equal(names)
  })
  setup.then0("the report names no change", fn() raise {
    let (report, _) = self.measured()
    @expect.expect(report.tasks.length(), label=report.render()).to_equal(0)
  })
  setup.then1("the check names the {word} budget", fn(budget : String) raise {
    let names = self.exceeded()
    @expect.expect(
      names.any(name => name.has_prefix("\{budget} budget exceeded")),
      label=names.join("\n"),
    ).to_equal(true)
  })
  setup.then1("the check does not name the {word} budget", fn(
    budget : String,
  ) raise {
    let names = self.exceeded()
    @expect.expect(
      names.any(name => name.has_prefix("\{budget} budget exceeded")),
      label=names.join("\n"),
    ).to_equal(false)
  })
  setup.then0("the check names no budget", fn() raise {
    @expect.expect(self.exceeded()).to_equal([])
  })
  setup.then0("the check gives a usage error", fn() raise {
    @expect.expect(self.usage_error).to_equal(true)
  })
  setup.then1("the JSON report is one line that contains:", fn(
    doc : @moonspec.DocString,
  ) raise {
    let (report, options) = self.measured()
    @expect.expect(options.form).to_equal(JsonForm)
    let line = @converge.report_json(report, options, scenario_tool()).stringify()
    @expect.expect_all(s => {
      s.expect(line.contains("\n"), label=line).to_equal(false)
      for part in doc.content.split("\n") {
        guard !part.is_empty() else { continue }
        s.expect(line.contains(part), label="\{part} in \{line}").to_equal(true)
      }
    })
  })
}

///|
async test "convergence feature" {
  @moonspec.run_or_fail(
    () => BranchWorld::{
      names: [],
      commits: {},
      files: {},
      args: [],
      options: None,
      usage_error: false,
      report: None,
    },
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "factory-converge-acceptance/features/convergence.feature",
      ),
    ]),
  )
  |> ignore
}
