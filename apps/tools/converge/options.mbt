///|
/// The pure core of `mission-control-tools factory converge`: the options, the
/// parser of `git log --numstat`, the report of a branch and its JSON form.
/// This package has no I/O. The package `converge/git` reads Git.

///|
/// Why the arguments of `factory converge` are not correct. The parser raises
/// this error before Git starts.
#derive(Eq, Debug)
pub suberror ConvergeUsageError {
  /// An option that the command does not know, such as `--head`.
  UnknownOption(String)
  /// An argument that is not an option.
  UnexpectedArgument(String)
  /// An option that needs a value and has none.
  MissingValue(String)
  /// An option that comes two times.
  RepeatedOption(String)
  /// A budget that is not a whole number above zero. The text is the value.
  InvalidBudget(String)
  /// A base reference that is empty, starts with `-`, or has a space or a
  /// control character. The text is the value.
  InvalidBase(String)
}

///|
/// The reason of the usage error, for a person.
pub fn ConvergeUsageError::message(self : ConvergeUsageError) -> String {
  match self {
    UnknownOption(name) => "unknown option '\{name}'"
    UnexpectedArgument(text) => "unexpected argument '\{text}'"
    MissingValue(name) => "option '\{name}' requires a value"
    RepeatedOption(name) => "option '\{name}' is given more than one time"
    InvalidBudget(text) => "a budget must be a whole number above zero: \{text}"
    InvalidBase(text) => "not a base reference: \{text}"
  }
}

///|
/// A budget: a whole number above zero.
#derive(Eq, Debug)
pub struct Budget {
  priv value : Int32
}

///|
/// Parses a budget from its decimal text: one to nine digits, above zero.
pub fn Budget::Budget(text : String) -> Budget raise ConvergeUsageError {
  guard !text.is_empty() &&
    text.length() <= 9 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    raise InvalidBudget(text)
  }
  let value = text
    .iter()
    .fold(init=0, (sum, c) => sum * 10 + (c.to_int() - '0'))
  guard value > 0 else { raise InvalidBudget(text) }
  { value, }
}

///|
/// The line budget when the caller gives none: 2,000 requirement lines.
pub fn Budget::default_lines() -> Budget {
  { value: 2000, }
}

///|
/// The commit budget when the caller gives none: 5 commits.
pub fn Budget::default_commits() -> Budget {
  { value: 5, }
}

///|
/// The number of the budget.
pub fn Budget::value(self : Budget) -> Int32 {
  self.value
}

///|
/// A reference that Git reads as a commit. It cannot start with `-`, so Git
/// cannot read it as an option.
#derive(Eq, Debug)
pub struct BaseRef {
  priv text : String
}

///|
/// Parses a base reference: not empty, no `-` at the start, and no space or
/// control character.
pub fn BaseRef::BaseRef(text : String) -> BaseRef raise ConvergeUsageError {
  guard !text.is_empty() &&
    !text.has_prefix("-") &&
    text.iter().all(c => c > ' ' && c != '\u{7f}') else {
    raise InvalidBase(text)
  }
  { text, }
}

///|
/// The base reference when the caller gives none: `origin/main`.
pub fn BaseRef::default() -> BaseRef {
  { text: "origin/main", }
}

///|
/// The reference as the caller gave it.
pub fn BaseRef::text(self : BaseRef) -> String {
  self.text
}

///|
/// The form of the output of the command.
#derive(Eq, Debug)
pub(all) enum ReportForm {
  /// The report lines on standard output, and one line on standard error for
  /// each exceeded budget.
  TextForm
  /// One compact JSON object on one line of standard output.
  JsonForm
}

///|
/// The parsed arguments of `factory converge`.
#derive(Eq, Debug)
pub struct Options {
  base : BaseRef
  max_lines : Budget
  max_commits : Budget
  form : ReportForm
}

///|
/// Parses the arguments after `factory converge`: `--base <ref>`,
/// `--max-lines <n>`, `--max-commits <n>` and `--json`, in any order, each at
/// most one time.
pub fn Options::parse(
  args : ArrayView[String],
) -> Options raise ConvergeUsageError {
  let mut base : BaseRef? = None
  let mut max_lines : Budget? = None
  let mut max_commits : Budget? = None
  let mut form : ReportForm? = None
  let mut rest = args
  while rest is [name, .. tail] {
    match name {
      "--json" => {
        guard form is None else { raise RepeatedOption(name) }
        form = Some(JsonForm)
        rest = tail
      }
      "--base" | "--max-lines" | "--max-commits" => {
        guard tail is [value, .. after] else { raise MissingValue(name) }
        match name {
          "--base" => {
            guard base is None else { raise RepeatedOption(name) }
            base = Some(BaseRef(value))
          }
          "--max-lines" => {
            guard max_lines is None else { raise RepeatedOption(name) }
            max_lines = Some(Budget(value))
          }
          _ => {
            guard max_commits is None else { raise RepeatedOption(name) }
            max_commits = Some(Budget(value))
          }
        }
        rest = after
      }
      _ =>
        if name.has_prefix("-") {
          raise UnknownOption(name)
        } else {
          raise UnexpectedArgument(name)
        }
    }
  }
  {
    base: base.unwrap_or(BaseRef::default()),
    max_lines: max_lines.unwrap_or(Budget::default_lines()),
    max_commits: max_commits.unwrap_or(Budget::default_commits()),
    form: form.unwrap_or(TextForm),
  }
}
