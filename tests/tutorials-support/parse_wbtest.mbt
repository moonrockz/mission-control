///|
/// A page with a front matter and a first section that names the three systems, then the
/// body. The first line of the body is line 11.
fn page(body : String, programs~ : String = "") -> String {
  [
    "---",
    "title: Example",
    "---",
    "",
    "## Before you start",
    "",
    "You need Linux, macOS or Windows\{programs}.",
    "",
    "## Steps",
    "",
  ].join("\n") +
  "\n" +
  body
}

///|
/// A fenced block with its info string and its lines.
fn fence(info : String, lines : Array[String]) -> String {
  "```\{info}\n" + lines.map(line => line + "\n").join("") + "```\n"
}

///|
fn parse(text : String) -> Tutorial raise {
  Tutorial::parse(TutorialName("example.md"), text)
}

///|
fn blocks(text : String) -> Array[Block] raise {
  parse(text).fences.iter().map(fence => fence.block).collect()
}

///|
/// The line and the problem of each markup error of a page, or no error.
fn problems(text : String) -> Array[(Int32, Problem)] raise {
  try parse(text) catch {
    MarkupErrors(errors) =>
      errors.iter().map(error => (error.line, error.problem)).collect()
    error => raise error
  } noraise {
    _ => []
  }
}

///|
fn path(text : String) -> TutorialPath raise {
  TutorialPath(text)
}

///|
fn start(program : String, args : ReadOnlyArray[String]) -> Command {
  Start({ variables: [], program, args, })
}

///|
/// The permit for one command, and its PowerShell form.
let permit_line : String = "MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs"

///|
let permit_powershell : Array[String] = [
  "$env:MISSION_CONTROL__EXTENSIONS__PROJECT = \"allow\"", "mission-control kb validate docs",
  "Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT",
]

///|
test "a shell block is a run block of commands" {
  let fences = parse(page(fence("shell", ["mission-control version"]))).fences
  @expect.expect(fences.iter().collect()).to_equal([
    {
      line: 11,
      block: Run({
        commands: [
          {
            line: 12,
            text: "mission-control version",
            command: start("mission-control", ["version"]),
          },
        ],
        exit: ExitCode::success(),
      }),
    },
  ])
}

///|
test "the kinds of blocks of a tutorial" {
  let shown = blocks(
    page(
      fence("shell norun", ["git clone x"]) +
      fence("shell norun stand-in=kit-typescript:extension/kit", ["git clone x"]) +
      fence("powershell norun", ["Copy-Item x"]) +
      fence("text", ["a note"]) +
      fence("", ["no language"]),
    ),
  )
  let exit = blocks(page(fence("shell exit=1", ["mission-control version"])))
  let files = blocks(
    page(
      fence("markdown file=docs/index.md", ["---", "title: Design", "---"]) +
      fence("shell file=run.sh", ["echo"]),
    ),
  )
  let outputs = blocks(
    page(
      fence("shell", ["mission-control version"]) +
      fence("text stdout", ["mission-control ..."]) +
      fence("text stderr", ["warn: x"]),
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(shown)
    .to_equal([
      Shown(Some(Posix), None),
      Shown(
        Some(Posix),
        Some({ kit: TypeScript, folder: path("extension/kit"), }),
      ),
      Shown(Some(PowerShell), None),
      Shown(None, None),
      Shown(None, None),
    ])
    s
    .expect(exit)
    .to_equal([
      Run({
        commands: [
          {
            line: 12,
            text: "mission-control version",
            command: start("mission-control", ["version"]),
          },
        ],
        exit: ExitCode("1"),
      }),
    ])
    s
    .expect(files)
    .to_equal([
      File(path("docs/index.md"), "---\ntitle: Design\n---\n"),
      File(path("run.sh"), "echo\n"),
    ])
    s
    .expect(outputs.iter().drop(1).collect())
    .to_equal([
      Expected(Stdout, [Text([Literal("mission-control "), Any])]),
      Expected(Stderr, [Text([Literal("warn: x")])]),
    ])
  })
}

///|
test "the first section names the systems and the programs" {
  let without_section = [
    "---",
    "title: Example",
    "---",
    "",
    "## Steps",
    "",
    fence("shell", ["mission-control version"]),
  ].join("\n")
  let without_windows = page(fence("shell", ["mission-control version"])).replace(
    old="Linux, macOS or Windows",
    new="Linux or macOS",
  )
  let bun = fence("shell", ["bun build extension/src/index.ts"])
  @expect.expect_all(s => {
    s.expect(problems(without_section)).to_equal([(5, NoFirstSection)])
    s
    .expect(problems(without_windows))
    .to_equal([(5, SystemNotNamed("Windows"))])
    s.expect(problems(page(bun))).to_equal([(5, ProgramNotNamed("bun"))])
    s.expect(problems(page(bun, programs=", and `bun`"))).to_equal([])
  })
}

///|
test "the words of a command line" {
  let commands = blocks(
    page(
      fence("shell", [
        "# Make a folder for the tutorial.", "", "mkdir notes", "cd notes", "mission-control kb validate \"my docs\"",
      ]),
    ),
  )
  let permit = blocks(
    page(
      fence("shell", [permit_line]) +
      fence("powershell norun", permit_powershell),
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(commands)
    .to_equal([
      Run({
        commands: [
          { line: 14, text: "mkdir notes", command: MakeFolder(path("notes")), },
          { line: 15, text: "cd notes", command: ChangeFolder(path("notes")), },
          {
            line: 16,
            text: "mission-control kb validate \"my docs\"",
            command: start("mission-control", ["kb", "validate", "my docs"]),
          },
        ],
        exit: ExitCode::success(),
      }),
    ])
    s
    .expect(permit.get(0))
    .to_equal(
      Some(
        Run({
          commands: [
            {
              line: 12,
              text: permit_line,
              command: Start({
                variables: [
                  {
                    name: "MISSION_CONTROL__EXTENSIONS__PROJECT",
                    value: "allow",
                  },
                ],
                program: "mission-control",
                args: ["kb", "validate", "docs"],
              }),
            },
          ],
          exit: ExitCode::success(),
        }),
      ),
    )
  })
}

///|
test "the PowerShell form of a variable for one command" {
  let run = fence("shell", [permit_line])
  let other_command = permit_powershell.copy()
  other_command[1] = "mission-control kb validate"
  let other_value = permit_powershell.copy()
  other_value[0] = "$env:MISSION_CONTROL__EXTENSIONS__PROJECT = \"deny\""
  @expect.expect_all(s => {
    s
    .expect(problems(page(run + fence("powershell norun", permit_powershell))))
    .to_equal([])
    s
    .expect(problems(page(run + fence("text", ["no PowerShell"]))))
    .to_equal([(11, NoPowerShellForm(permit_line))])
    s
    .expect(problems(page(run + fence("powershell norun", other_command))))
    .to_equal([
      (
        14,
        PowerShellDiffers(
          permit_powershell.join("\n"),
          other_command.join("\n"),
        ),
      ),
    ])
    s
    .expect(problems(page(run + fence("powershell norun", other_value))))
    .to_equal([
      (
        14,
        PowerShellDiffers(permit_powershell.join("\n"), other_value.join("\n")),
      ),
    ])
  })
}

///|
test "each markup error names the line of its block" {
  let line = (text : String) => problems(page(fence("shell", [text])))
  @expect.expect_all(s => {
    let pipe = "mission-control kb validate docs --format jsonl | jq ."
    s.expect(line(pipe)).to_equal([(11, ShellCharacter('|', pipe))])
    let redirect = "mission-control version > version.txt"
    s.expect(line(redirect)).to_equal([(11, ShellCharacter('>', redirect))])
    let variable = "mission-control kb validate $HOME"
    s.expect(line(variable)).to_equal([(11, ShellCharacter('$', variable))])
    let star = "mission-control kb validate docs/*.md"
    s.expect(line(star)).to_equal([(11, ShellCharacter('*', star))])
    let semicolon = "mission-control version; mission-control version"
    s.expect(line(semicolon)).to_equal([(11, ShellCharacter(';', semicolon))])
    let and_and = "mission-control version && mission-control version"
    s.expect(line(and_and)).to_equal([(11, ShellCharacter('&', and_and))])
    let backslash = "mission-control kb validate docs\\decisions"
    s.expect(line(backslash)).to_equal([(11, ShellCharacter('\\', backslash))])
    s.expect(line("mission-control kb validate \"a|b\"")).to_equal([])
    s
    .expect(line("mkdir -p build"))
    .to_equal([(11, BadFolderCommand("mkdir -p build"))])
    s
    .expect(
      problems(page(fence("shell exit=1 sdtout", ["mission-control version"]))),
    )
    .to_equal([(11, UnknownWord("sdtout"))])
    s
    .expect(
      problems(
        page(
          fence("shell", ["mkdir notes", "cd notes"]) +
          fence("text stdout", ["x"]),
        ),
      ),
    )
    .to_equal([(15, OutputOfManyCommands(2))])
    s
    .expect(problems(page(fence("bash", ["ls"]))))
    .to_equal([(11, NeedsNorun("bash"))])
    s
    .expect(problems(page(fence("markdown file=/etc/notes.md", ["x"]))))
    .to_equal([(11, BadPath(AbsolutePath("/etc/notes.md")))])
    s
    .expect(
      problems(
        page(
          fence("shell norun stand-in=kit-rust:extension/kit", ["git clone x"]),
        ),
      ),
    )
    .to_equal([(11, UnknownStandIn("kit-rust"))])
  })
}

///|
test "a repeated word and an exit code of a folder command are markup errors" {
  @expect.expect_all(s => {
    s
    .expect(
      problems(page(fence("shell exit=1 exit=0", ["mission-control version"]))),
    )
    .to_equal([(11, WordsInConflict("exit=1", "exit=0"))])
    let twice = "shell norun stand-in=kit-scala:a stand-in=kit-typescript:b"
    s
    .expect(problems(page(fence(twice, ["git clone x"]))))
    .to_equal([
      (11, WordsInConflict("stand-in=kit-scala:a", "stand-in=kit-typescript:b")),
    ])
    s
    .expect(
      problems(
        page(fence("shell exit=1", ["mission-control version", "mkdir notes"])),
      ),
    )
    .to_equal([(11, ExitOfFolderCommand("mkdir notes"))])
    s
    .expect(problems(page(fence("shell exit=0", ["mkdir notes"]))))
    .to_equal([])
  })
}

///|
test "a markup error names the file and the line" {
  let error = MarkupError::{
    file: TutorialName("example.md"),
    line: 11,
    problem: UnknownWord("sdtout"),
  }
  @expect.expect("\{error}").to_equal(
    "example.md:11: the word `sdtout` after the language is not known",
  )
}
