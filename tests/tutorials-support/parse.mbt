///|
/// The entry page of the tutorial group. It is not a tutorial, so the suite does not read
/// it.
pub let entry_page : String = "start-here.md"

///|
/// The heading of the first section of each tutorial.
let first_section : String = "Before you start"

///|
/// The systems that the first section of a tutorial names.
let systems : Array[String] = ["Linux", "macOS", "Windows"]

///|
/// The program of the command under test. The first section does not need to name it.
pub let command_under_test : String = "mission-control"

///|
/// A fenced block before the parse of its info string.
priv struct RawFence {
  line : Int32
  info : String
  lines : Array[String]
}

///|
/// The parts of a page that the parser reads before the blocks.
priv struct Page {
  fences : Array[RawFence]
  /// The line and the title of the first heading `## `, and the text of its section.
  first_heading : (Int32, String, String)?
  /// The tutorial that this tutorial continues, and the line of its comment.
  continues : (String, Int32)?
  problems : Array[(Int32, Problem)]
}

///|
/// The text of a line after at most three spaces, as CommonMark reads a fence.
fn unindent(line : String) -> StringView {
  let mut start = 0
  while start < 3 && start < line.length() && line[start] == ' ' {
    start += 1
  }
  line.clamped_view(start~)
}

///|
/// The character and the length of an opening fence, such as ``` or ~~~~.
fn fence_marker(line : String) -> (Char, Int32, String)? {
  let text = unindent(line)
  for c in ['`', '~'] {
    let mut count = 0
    for d in text {
      if d != c {
        break
      }
      count += 1
    }
    if count >= 3 {
      return Some((c, count, text.clamped_view(start=count).trim().to_owned()))
    }
  }
  None
}

///|
/// True when a line closes a fence of the character and the length.
fn closes_fence(line : String, marker : Char, length : Int32) -> Bool {
  let text = unindent(line).trim_end()
  text.length() >= length && text.iter().all(c => c == marker)
}

///|
/// Reads the fences, the first section and the comment of the suite of a page.
fn read_page(text : String) -> Page {
  let lines = text.replace_all(old="\r\n", new="\n").split("\n").collect()
  let fences = []
  let problems = []
  let mut first_heading : (Int32, String, StringBuilder)? = None
  let mut in_first_section = false
  let mut continues = None
  let mut open : (Char, Int32, RawFence)? = None
  let mut start = 0
  // The front matter.
  if lines.get(0).map(line => line.trim_end()) is Some("---") {
    for i in 1..<lines.length() {
      if lines[i].trim_end() == "---" {
        start = i + 1
        break
      }
    }
  }
  for i in start..<lines.length() {
    let line = lines[i].to_owned()
    let number = i + 1
    match open {
      Some((marker, length, fence)) => {
        if closes_fence(line, marker, length) {
          fences.push(fence)
          open = None
        } else {
          fence.lines.push(line)
        }
        if in_first_section && first_heading is Some((_, _, section)) {
          section.write_string(line + "\n")
        }
        continue
      }
      None => ()
    }
    if fence_marker(line) is Some((marker, length, info)) {
      open = Some((marker, length, { line: number, info, lines: [], }))
    } else if line.strip_prefix("## ") is Some(title) {
      match first_heading {
        None => {
          first_heading = Some(
            (number, title.trim().to_owned(), StringBuilder()),
          )
          in_first_section = true
        }
        Some(_) => in_first_section = false
      }
    } else if line.trim().has_prefix("<!-- tutorial-run:") {
      let comment = line.trim().to_owned()
      match
        comment
        .strip_prefix("<!-- tutorial-run: continues ")
        .bind(rest => rest.strip_suffix("-->")) {
        Some(name) if !name.trim().is_empty() && !name.trim().contains(" ") =>
          continues = Some((name.trim().to_owned(), number))
        _ => problems.push((number, UnknownComment(comment)))
      }
    }
    if in_first_section && first_heading is Some((_, _, section)) {
      section.write_string(line + "\n")
    }
  }
  if open is Some((_, _, fence)) {
    problems.push((fence.line, OpenFence))
  }
  {
    fences,
    first_heading: first_heading.map(heading => {
      (heading.0, heading.1, heading.2.to_string())
    }),
    continues,
    problems,
  }
}

///|
/// True for a name of a variable: letters, digits and `_`, not a digit first.
fn is_variable_name(name : StringView) -> Bool {
  name is ['A'..<='Z' | 'a'..<='z' | '_', .. rest] &&
  rest.iter().all(c => c is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '_'))
}

///|
/// The characters that only a shell reads. A run block has no shell, so they are markup
/// errors outside double quotes.
fn is_shell_character(c : Char) -> Bool {
  c is ('|' | '>' | '<' | ';' | '&' | '$' | '*' | '`' | '\\')
}

///|
/// The words of a command line. A word in double quotes can have spaces, and the quotes are
/// not part of the word.
fn words(text : String) -> Array[String] raise MarkupProblem {
  let out = []
  let word = StringBuilder()
  let mut quoted = false
  let mut started = false
  for c in text {
    match c {
      '"' => {
        quoted = !quoted
        started = true
      }
      ' ' | '\t' if !quoted =>
        if started {
          out.push(word.to_string())
          word.reset()
          started = false
        }
      c if !quoted && is_shell_character(c) =>
        raise MarkupProblem(ShellCharacter(c, text))
      c => {
        word.write_char(c)
        started = true
      }
    }
  }
  guard !quoted else { raise MarkupProblem(OpenQuote(text)) }
  if started {
    out.push(word.to_string())
  }
  out
}

///|
/// One problem of the markup, which the parser gives the line of its block.
priv suberror MarkupProblem {
  MarkupProblem(Problem)
}

///|
/// Reads a path of a block.
fn block_path(text : String) -> TutorialPath raise MarkupProblem {
  TutorialPath(text) catch {
    error => raise MarkupProblem(BadPath(error))
  }
}

///|
/// Reads one line of a run block. An empty line and a comment line give no command.
fn command_line(
  line : Int32,
  text : String,
) -> CommandLine? raise MarkupProblem {
  let text = text.trim().to_owned()
  guard !text.is_empty() && !text.has_prefix("#") else { return None }
  let all = words(text)
  let variables = []
  let mut first = 0
  while first < all.length() {
    match all[first].split_once("=") {
      Some((name, value)) if is_variable_name(name) => {
        variables.push({ name: name.to_owned(), value: value.to_owned(), })
        first += 1
      }
      _ => break
    }
  }
  guard first < all.length() else { raise MarkupProblem(NoProgram(text)) }
  let program = all[first]
  let args = all[first + 1:].to_owned()
  let command = match program {
    "cd" | "mkdir" => {
      guard variables.is_empty() else { raise MarkupProblem(NoProgram(text)) }
      guard args is [folder] && !folder.has_prefix("-") else {
        raise MarkupProblem(BadFolderCommand(text))
      }
      let folder = block_path(folder)
      if program == "cd" {
        ChangeFolder(folder)
      } else {
        MakeFolder(folder)
      }
    }
    _ =>
      Start({
        variables: ReadOnlyArray::from_array(variables[:]),
        program,
        args: ReadOnlyArray::from_array(args[:]),
      })
  }
  Some({ line, text, command, })
}

///|
/// Reads the commands of a run block.
fn run_block(fence : RawFence, exit : ExitCode) -> Block raise MarkupProblem {
  let commands = []
  for i, text in fence.lines {
    if command_line(fence.line + 1 + i, text) is Some(command) {
      commands.push(command)
    }
  }
  guard commands.last() is Some(last) else { raise MarkupProblem(NoCommand) }
  // The suite runs a folder command itself, so it has no exit code to compare.
  if exit != ExitCode::success() && !(last.command is Start(_)) {
    raise MarkupProblem(ExitOfFolderCommand(last.text))
  }
  Run({ commands: ReadOnlyArray::from_array(commands[:]), exit, })
}

///|
/// The shell of a language of a block that the suite shows only.
fn shell_of(language : String) -> Shell? {
  match language {
    "shell" | "bash" | "sh" | "console" => Some(Posix)
    "powershell" => Some(PowerShell)
    _ => None
  }
}

///|
/// Reads a stand-in word: `<name>:<folder>`.
fn stand_in(text : String) -> StandIn raise MarkupProblem {
  let (name, folder) = match text.split_once(":") {
    Some((name, folder)) => (name.to_owned(), folder.to_owned())
    None => (text, "")
  }
  let kit = match name {
    "kit-typescript" => TypeScript
    "kit-scala" => Scala
    _ => raise MarkupProblem(UnknownStandIn(name))
  }
  { kit, folder: block_path(folder), }
}

///|
/// Reads the info string and the lines of a fence into a block.
fn block(fence : RawFence) -> Block raise MarkupProblem {
  let words = fence.info.split(" ").filter(word => !word.is_empty()).collect()
  let language = words.get(0).map(word => word.to_owned()).unwrap_or("")
  let mut norun = None
  let mut stream = None
  let mut exit = None
  let mut file = None
  let mut stand = None
  // The word that decides the kind of the block, for a conflict.
  let mut kind_word : String? = None
  let kind = fn(word : String) raise MarkupProblem {
    match kind_word {
      Some(other) => raise MarkupProblem(WordsInConflict(other, word))
      None => kind_word = Some(word)
    }
  }
  for word in words[1:] {
    let word = word.to_owned()
    if word == "norun" {
      kind(word)
      norun = Some(word)
    } else if word == "stdout" || word == "stderr" {
      kind(word)
      stream = Some(if word == "stdout" { Stdout } else { Stderr })
    } else if word.strip_prefix("file=") is Some(path) {
      kind(word)
      file = Some(block_path(path.to_owned()))
    } else if word.strip_prefix("exit=") is Some(code) {
      if exit is Some((other, _)) {
        raise MarkupProblem(WordsInConflict(other, word))
      }
      exit = Some(
        (
          word,
          ExitCode(code.to_owned()) catch {
            _ => raise MarkupProblem(BadExitCode(word))
          },
        ),
      )
    } else if word.strip_prefix("stand-in=") is Some(text) {
      if stand is Some((other, _)) {
        raise MarkupProblem(WordsInConflict(other, word))
      }
      stand = Some((word, stand_in(text.to_owned())))
    } else {
      raise MarkupProblem(UnknownWord(word))
    }
  }
  if exit is Some((word, _)) && (kind_word is Some(_) || language != "shell") {
    raise MarkupProblem(WordsInConflict(kind_word.unwrap_or(language), word))
  }
  if stand is Some((word, _)) && norun is None {
    raise MarkupProblem(WordsInConflict(kind_word.unwrap_or(language), word))
  }
  let text = fence.lines.map(line => line + "\n").join("")
  match (file, stream, norun) {
    (Some(path), _, _) => File(path, text)
    (_, Some(stream), _) => Expected(stream, expected_lines(text))
    (_, _, Some(_)) => Shown(shell_of(language), stand.map(pair => pair.1))
    _ =>
      match language {
        "shell" =>
          run_block(
            fence,
            exit.map(pair => pair.1).unwrap_or(ExitCode::success()),
          )
        "bash" | "sh" | "console" | "powershell" =>
          raise MarkupProblem(NeedsNorun(language))
        _ => Shown(None, None)
      }
  }
}

///|
/// A word of a command for a reader: in double quotes when it has a space.
fn shown_word(word : String) -> String {
  if word.contains(" ") || word.is_empty() {
    "\"\{word}\""
  } else {
    word
  }
}

///|
/// The lines of the PowerShell form of a run block that sets a variable for one command.
fn powershell_form(run : RunBlock) -> Array[String] {
  let lines = []
  for command in run.commands {
    match command.command {
      Start(call) if !call.variables.is_empty() => {
        for variable in call.variables {
          lines.push("$env:\{variable.name} = \"\{variable.value}\"")
        }
        lines.push(
          [call.program, ..call.args.iter().map(shown_word).collect()].join(" "),
        )
        for variable in call.variables {
          lines.push("Remove-Item Env:\{variable.name}")
        }
      }
      _ => lines.push(command.text)
    }
  }
  lines
}

///|
/// The first command of a run block that sets a variable.
fn command_with_variable(run : RunBlock) -> CommandLine? {
  run.commands
  .iter()
  .find_first(command => {
    command.command is Start(call) && !call.variables.is_empty()
  })
}

///|
/// Checks the blocks against each other: the run block of each expected output, and the
/// PowerShell form of each run block that sets a variable.
fn check_order(
  fences : Array[Fence],
  raw : Map[Int32, RawFence],
  problems : Array[(Int32, Problem)],
) -> Unit {
  let mut last_run : RunBlock? = None
  for i, fence in fences {
    match fence.block {
      Run(run) => {
        last_run = Some(run)
        guard command_with_variable(run) is Some(command) else { continue }
        let mut form : Fence? = None
        for later in fences[i + 1:] {
          match later.block {
            Run(_) | File(_, _) => break
            Shown(Some(PowerShell), None) => {
              form = Some(later)
              break
            }
            _ => ()
          }
        }
        match form {
          None => problems.push((fence.line, NoPowerShellForm(command.text)))
          Some(form) => {
            let expected = powershell_form(run)
            let actual = raw
              .get(form.line)
              .map(raw => {
                raw.lines
                .map(line => line.trim().to_owned())
                .filter(line => !line.is_empty() && !line.has_prefix("#"))
              })
              .unwrap_or([])
            if expected != actual {
              problems.push(
                (
                  form.line,
                  PowerShellDiffers(expected.join("\n"), actual.join("\n")),
                ),
              )
            }
          }
        }
      }
      File(_, _) => last_run = None
      Expected(_, _) =>
        match last_run {
          None => problems.push((fence.line, OutputWithoutRun))
          Some(run) if run.commands.length() != 1 =>
            problems.push(
              (fence.line, OutputOfManyCommands(run.commands.length())),
            )
          Some(_) => ()
        }
      Shown(_, _) => ()
    }
  }
}

///|
/// The programs that the run blocks start, other than the command under test, in the order
/// of their first use.
fn programs(fences : Array[Fence]) -> Array[String] {
  let out = []
  for fence in fences {
    guard fence.block is Run(run) else { continue }
    for command in run.commands {
      if command.command is Start(call) &&
        call.program != command_under_test &&
        !out.contains(call.program) {
        out.push(call.program)
      }
    }
  }
  out
}

///|
/// Checks the first section: its heading, the systems, and the programs of the run blocks.
fn check_first_section(
  heading : (Int32, String, String)?,
  fences : Array[Fence],
  problems : Array[(Int32, Problem)],
) -> Unit {
  guard heading is Some((line, title, section)) && title == first_section else {
    problems.push((heading.map(h => h.0).unwrap_or(1), NoFirstSection))
    return
  }
  for system in systems {
    if !section.contains(system) {
      problems.push((line, SystemNotNamed(system)))
    }
  }
  for program in programs(fences) {
    if !section.contains("`\{program}`") {
      problems.push((line, ProgramNotNamed(program)))
    }
  }
}

///|
/// Reads a tutorial page into its blocks, and checks its markup: the info string of each
/// block (MARK-1), the command lines and the PowerShell forms (MARK-2), the expected
/// outputs (MARK-3), the comment of a chain (MARK-5), and the first section. Raises each
/// markup error of the page, in the order of the lines.
pub fn Tutorial::parse(
  name : TutorialName,
  text : String,
) -> Tutorial raise MarkupErrors {
  let page = read_page(text)
  let problems = page.problems.copy()
  let fences = []
  let raw = Map([])
  for fence in page.fences {
    raw[fence.line] = fence
    let parsed = block(fence) catch {
      MarkupProblem(problem) => {
        problems.push((fence.line, problem))
        continue
      }
    }
    fences.push({ line: fence.line, block: parsed, })
  }
  check_order(fences, raw, problems)
  check_first_section(page.first_heading, fences, problems)
  let continues = match page.continues {
    Some((text, line)) =>
      try TutorialName(text) catch {
        _ => {
          problems.push((line, NoSuchTutorial(text)))
          None
        }
      } noraise {
        other => Some(other)
      }
    None => None
  }
  guard problems.is_empty() else {
    problems.sort_by((a, b) => a.0.compare(b.0))
    raise MarkupErrors(
      ReadOnlyArray::from_array(
        problems.map(pair => { file: name, line: pair.0, problem: pair.1, })[:],
      ),
    )
  }
  {
    name,
    continues,
    comment_line: page.continues.map(pair => pair.1).unwrap_or(1),
    fences: ReadOnlyArray::from_array(fences[:]),
  }
}
