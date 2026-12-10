///|
/// The name of a tutorial page: a file name with the ending `.md` and no folder, such as
/// `validate-your-first-bundle.md`.
#derive(Eq, Hash, Debug)
pub struct TutorialName {
  priv text : String
}

///|
/// The fault of a text that is not a tutorial name.
#derive(Eq, Debug)
pub(all) suberror NameError {
  /// The text is not a file name with the ending `.md`.
  NotPageName(String)
}

///|
/// Reads a tutorial name. The name has the ending `.md`, a text before it, and no `/` or
/// `\`.
pub fn TutorialName::TutorialName(
  text : String,
) -> TutorialName raise NameError {
  guard text.has_suffix(".md") &&
    text.length() > 3 &&
    !text.contains("/") &&
    !text.contains("\\") else {
    raise NotPageName(text)
  }
  { text, }
}

///|
pub impl Show for TutorialName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// A relative path in a tutorial, with `/` between its names, such as `docs/index.md`. A
/// name `..` goes up one folder. A folder of the tutorial makes it a real path
/// (`Folder::join`).
#derive(Eq, Debug)
pub struct TutorialPath {
  priv names : Array[String]
}

///|
/// The fault of a text that is not a path of a tutorial.
#derive(Eq, Debug)
pub(all) suberror PathError {
  /// The text is empty.
  EmptyPath
  /// The path starts at the root, such as `/docs` or `C:/docs`.
  AbsolutePath(String)
  /// The path has `\`. A tutorial uses `/` on each system.
  BackslashPath(String)
}

///|
/// Reads a path of a tutorial. A name `.` and an empty name are the same folder.
pub fn TutorialPath::TutorialPath(
  text : String,
) -> TutorialPath raise PathError {
  guard !text.is_empty() else { raise EmptyPath }
  guard !text.contains("\\") else { raise BackslashPath(text) }
  guard !(text is (['/', ..] | ['A'..<='Z' | 'a'..<='z', ':', ..])) else {
    raise AbsolutePath(text)
  }
  let names = text
    .split("/")
    .filter(name => !name.is_empty() && name != ".")
    .map(name => name.to_owned())
    .collect()
  guard !names.is_empty() else { raise EmptyPath }
  { names, }
}

///|
/// The names of the path, in order.
pub fn TutorialPath::names(self : TutorialPath) -> ArrayView[String] {
  self.names[:]
}

///|
pub impl Show for TutorialPath with fn output(self, logger) {
  logger.write_string(self.names.join("/"))
}

///|
/// A folder below the folder of a tutorial chain. The root is the folder of the chain.
#derive(Eq, Debug)
pub struct Folder {
  priv names : Array[String]
}

///|
/// The fault of a path that leaves the folder of the chain.
#derive(Eq, Debug)
pub(all) suberror FolderError {
  /// The path goes above the folder of the chain.
  OutsideFolder(String)
}

///|
/// The folder of the chain.
pub fn Folder::root() -> Folder {
  { names: [], }
}

///|
/// The folder or the file of a path from this folder. A path that goes above the folder of
/// the chain is a fault.
pub fn Folder::join(
  self : Folder,
  path : TutorialPath,
) -> Folder raise FolderError {
  let names = self.names.copy()
  for name in path.names {
    if name == ".." {
      guard names.pop() is Some(_) else { raise OutsideFolder("\{path}") }
    } else {
      names.push(name)
    }
  }
  { names, }
}

///|
/// The folder above this folder, or `None` for the folder of the chain.
pub fn Folder::parent(self : Folder) -> Folder? {
  guard !self.names.is_empty() else { return None }
  Some({ names: self.names[:self.names.length() - 1].to_owned(), })
}

///|
/// The names of the folder below the folder of the chain, in order.
pub fn Folder::names(self : Folder) -> ArrayView[String] {
  self.names[:]
}

///|
/// The folder as a text with `/`, or `.` for the folder of the chain.
pub impl Show for Folder with fn output(self, logger) {
  logger.write_string(
    if self.names.is_empty() {
      "."
    } else {
      self.names.join("/")
    },
  )
}

///|
/// The exit code that the last command of a run block must give: 0 to 255.
#derive(Eq, Debug)
pub struct ExitCode {
  priv code : Int32
}

///|
/// The fault of a text that is not an exit code.
#derive(Eq, Debug)
pub(all) suberror ExitCodeError {
  /// The text is not a number from 0 to 255.
  NotExitCode(String)
}

///|
/// The exit code of a command that has success.
pub fn ExitCode::success() -> ExitCode {
  { code: 0, }
}

///|
/// Reads an exit code: a number from 0 to 255, with no sign.
pub fn ExitCode::ExitCode(text : String) -> ExitCode raise ExitCodeError {
  guard !text.is_empty() &&
    text.length() <= 3 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    raise NotExitCode(text)
  }
  let code = text
    .iter()
    .fold(init=0, (code, c) => code * 10 + (c.to_int() - '0'.to_int()))
  guard code <= 255 else { raise NotExitCode(text) }
  { code, }
}

///|
/// The number of the exit code.
pub fn ExitCode::code(self : ExitCode) -> Int32 {
  self.code
}

///|
/// A variable of the environment of one command, from a word `NAME=value`. The name has
/// letters, digits and `_`, and does not start with a digit. The value is free text.
#derive(Eq, Debug)
pub struct Variable {
  name : String
  value : String
}

///|
/// The start of a program with its variables and its arguments. The program is a name that
/// the suite finds on the `PATH`, or `mission-control`, the command under test.
#derive(Eq, Debug)
pub struct ProgramCall {
  variables : ReadOnlyArray[Variable]
  program : String
  args : ReadOnlyArray[String]
}

///|
/// One command of a run block.
#derive(Eq, Debug)
pub(all) enum Command {
  /// `cd <folder>`: the suite changes the current folder of the tutorial.
  ChangeFolder(TutorialPath)
  /// `mkdir <folder>`: the suite makes a new folder whose parent exists.
  MakeFolder(TutorialPath)
  /// A program that the suite starts without a shell.
  Start(ProgramCall)
}

///|
/// A command with its line in the page and its text.
#derive(Eq, Debug)
pub struct CommandLine {
  line : Int32
  text : String
  command : Command
}

///|
/// A block that the suite runs: its commands in order, and the exit code of the last one.
#derive(Eq, Debug)
pub struct RunBlock {
  commands : ReadOnlyArray[CommandLine]
  exit : ExitCode
}

///|
/// The output of a command that an expected output block compares.
#derive(Eq, Debug)
pub(all) enum Stream {
  Stdout
  Stderr
}

///|
pub impl Show for Stream with fn output(self, logger) {
  logger.write_string(
    match self {
      Stdout => "standard output"
      Stderr => "standard error"
    },
  )
}

///|
/// A part of an expected line: literal text, or `...`, which matches zero or more
/// characters.
#derive(Eq, Debug)
pub enum Piece {
  Literal(String)
  Any
}

///|
/// A line of an expected output.
#derive(Eq, Debug)
pub enum ExpectedLine {
  /// A line of literal text, with `...` as `Any` between the pieces.
  Text(ReadOnlyArray[Piece])
  /// A line that is only `...`. It matches zero or more lines.
  AnyLines
}

///|
/// A kit that a stand-in copies from the commit under test.
#derive(Eq, Debug)
pub(all) enum Kit {
  TypeScript
  Scala
}

///|
/// The folder of the kit in the repository, with `/`.
pub fn Kit::source(self : Kit) -> String {
  match self {
    TypeScript => "kits/typescript/kit"
    Scala => "kits/scala/kit"
  }
}

///|
/// The name of the stand-in of the kit in an info string.
pub fn Kit::stand_in_name(self : Kit) -> String {
  match self {
    TypeScript => "kit-typescript"
    Scala => "kit-scala"
  }
}

///|
/// What the suite does in place of a download block: it copies a kit into a folder of the
/// tutorial.
#derive(Eq, Debug)
pub struct StandIn {
  kit : Kit
  folder : TutorialPath
}

///|
/// The shell of a block that the suite shows only.
#derive(Eq, Debug)
pub(all) enum Shell {
  Posix
  PowerShell
}

///|
/// A fenced block of a tutorial, after the parse of its info string.
#derive(Eq, Debug)
pub(all) enum Block {
  /// A `shell` block that the suite runs.
  Run(RunBlock)
  /// The expected output of the command of the run block before it.
  Expected(Stream, ReadOnlyArray[ExpectedLine])
  /// A file that the suite writes, with LF line ends.
  File(TutorialPath, String)
  /// A `norun` block or a block with no word: the shell of a command block, if it is one,
  /// and its stand-in.
  Shown(Shell?, StandIn?)
}

///|
/// A block with the line of its opening fence in the page.
#derive(Eq, Debug)
pub struct Fence {
  line : Int32
  block : Block
}

///|
/// A tutorial after the parse: its name, the tutorial that it continues, and its blocks in
/// order.
#derive(Eq, Debug)
pub struct Tutorial {
  name : TutorialName
  continues : TutorialName?
  /// The line of the comment of the chain, for a fault of the chain.
  priv comment_line : Int32
  fences : ReadOnlyArray[Fence]
}

///|
/// A fault of the markup of a tutorial.
#derive(Eq, Debug)
pub(all) enum Problem {
  /// The first section of the page does not have the heading `Before you start`.
  NoFirstSection
  /// The section `Before you start` does not name a system.
  SystemNotNamed(String)
  /// The section `Before you start` does not name, in backticks, a program of a run block.
  ProgramNotNamed(String)
  /// A word of the info string that the suite does not know.
  UnknownWord(String)
  /// Two words of the info string that do not go together.
  WordsInConflict(String, String)
  /// A block of a shell other than `shell` without `norun`.
  NeedsNorun(String)
  /// The word `exit=` with a text that is not an exit code.
  BadExitCode(String)
  /// A path that is not a path of a tutorial.
  BadPath(PathError)
  /// A stand-in that the suite does not know.
  UnknownStandIn(String)
  /// A character that only a shell reads, outside double quotes.
  ShellCharacter(Char, String)
  /// A double quote that has no end.
  OpenQuote(String)
  /// A folder command with a flag, or without one folder.
  BadFolderCommand(String)
  /// A variable before a folder command, or variables without a program.
  NoProgram(String)
  /// A run block without a command.
  NoCommand
  /// An expected output with no run block before it.
  OutputWithoutRun
  /// An expected output after a run block of more than one command.
  OutputOfManyCommands(Int32)
  /// No `powershell norun` block after a run block that sets a variable.
  NoPowerShellForm(String)
  /// The `powershell norun` block does not agree with the run block.
  PowerShellDiffers(String, String)
  /// A fence that has no end.
  OpenFence
  /// A comment `tutorial-run:` that the suite does not know.
  UnknownComment(String)
  /// A tutorial continues a tutorial that does not exist.
  NoSuchTutorial(String)
  /// A tutorial continues a tutorial that has a markup error.
  BrokenTutorial(String)
  /// A loop of tutorials that continue each other.
  Loop(String)
  /// A run block with `exit=` whose last command is a folder command of the suite.
  ExitOfFolderCommand(String)
}

///|
/// The text of the problem for a person.
pub fn Problem::message(self : Problem) -> String {
  match self {
    NoFirstSection =>
      "the first section of the page is not `## Before you start`"
    SystemNotNamed(system) =>
      "the section `Before you start` does not name the system \{system}"
    ProgramNotNamed(program) =>
      "the section `Before you start` does not name the program `\{program}` in backticks"
    UnknownWord(word) => "the word `\{word}` after the language is not known"
    WordsInConflict(first, second) =>
      "the words `\{first}` and `\{second}` of the info string do not go together"
    NeedsNorun(language) =>
      "a `\{language}` block needs the word `norun`; a block that the suite runs has the language `shell`"
    BadExitCode(word) => "`\{word}` does not give an exit code from 0 to 255"
    BadPath(EmptyPath) => "a path is empty"
    BadPath(AbsolutePath(path)) =>
      "the path `\{path}` is absolute; a tutorial uses a path relative to its folder"
    BadPath(BackslashPath(path)) =>
      "the path `\{path}` has `\\`; a tutorial uses `/` on each system"
    UnknownStandIn(name) =>
      "the stand-in `\{name}` is not known; the stand-ins are `kit-typescript` and `kit-scala`"
    ShellCharacter(c, line) =>
      "the command `\{line}` has `\{c}`, which only a shell reads; the suite runs a command without a shell"
    OpenQuote(line) => "the command `\{line}` has a double quote with no end"
    BadFolderCommand(line) =>
      "the folder command `\{line}` must have one folder and no flag"
    NoProgram(line) =>
      "the command `\{line}` has no program, or sets a variable for a folder command"
    NoCommand => "the run block has no command"
    OutputWithoutRun =>
      "the expected output has no run block before it, or a file block is between them"
    OutputOfManyCommands(count) =>
      "the expected output comes after a run block of \{count} commands; such a block must have one command"
    NoPowerShellForm(line) =>
      "the command `\{line}` sets a variable, and no `powershell norun` block after it gives its PowerShell form"
    PowerShellDiffers(expected, actual) =>
      "the `powershell norun` block does not agree with the run block before it\n  expected: \{expected.replace_all(old="\n", new=" | ")}\n  actual:   \{actual.replace_all(old="\n", new=" | ")}"
    OpenFence => "the fence has no end"
    UnknownComment(comment) =>
      "the comment `\{comment}` is not known; the suite knows `<!-- tutorial-run: continues <file> -->`"
    NoSuchTutorial(name) =>
      "the tutorial continues `\{name}`, which is not a tutorial of the folder"
    BrokenTutorial(name) =>
      "the tutorial continues `\{name}`, which has a markup error"
    Loop(names) => "the tutorials \{names} continue each other in a loop"
    ExitOfFolderCommand(line) =>
      "the block has `exit=`, and its last command `\{line}` is a folder command, which has no exit code"
  }
}

///|
/// A fault of the markup of a tutorial, with the file and the line of its block.
#derive(Eq, Debug)
pub struct MarkupError {
  file : TutorialName
  line : Int32
  problem : Problem
}

///|
/// `file:line: message`.
pub impl Show for MarkupError with fn output(self, logger) {
  logger.write_string("\{self.file}:\{self.line}: \{self.problem.message()}")
}

///|
/// The faults of the markup of one tutorial or of a set of tutorials.
#derive(Debug)
pub(all) suberror MarkupErrors {
  MarkupErrors(ReadOnlyArray[MarkupError])
}
