// The requests of the command group `mission-control dictionary`.

///|
/// The options that each dictionary command has.
#derive(Eq, Debug)
pub(all) struct DictionaryScope {
  /// `--root FOLDER`: the workspace root. No root is the working directory.
  root : TargetPath?
  format : OutputFormat
}

///|
/// `dictionary show [TERM]`.
#derive(Eq, Debug)
pub(all) struct DictionaryShowRequest {
  /// The IRI or a label of a term. No term is the list of the terms.
  term : @core.DictionaryText?
  /// `--intrinsic`: also the terms of the intrinsic vocabulary.
  intrinsic : Bool
  scope : DictionaryScope
}

///|
/// `dictionary add LABEL --definition TEXT`.
#derive(Eq, Debug)
pub(all) struct DictionaryAddRequest {
  label : @core.DictionaryText
  definition : @core.DictionaryText
  /// Each `--alt LABEL`.
  alt_labels : ReadOnlyArray[@core.DictionaryText]
  /// `--file PATH`, or `local.ttl`.
  file : @core.DictionaryFilePath
  /// `--iri IRI`.
  iri : @core.DictionaryText?
  scope : DictionaryScope
}

///|
/// `dictionary alias TERM LABEL`.
#derive(Eq, Debug)
pub(all) struct DictionaryAliasRequest {
  term : @core.DictionaryText
  label : @core.DictionaryText
  scope : DictionaryScope
}

///|
/// `dictionary deprecate TERM`.
#derive(Eq, Debug)
pub(all) struct DictionaryDeprecateRequest {
  term : @core.DictionaryText
  /// `--replaced-by OTHER`.
  replaced_by : @core.DictionaryText?
  scope : DictionaryScope
}

///|
/// `dictionary audit PATH...`.
#derive(Eq, Debug)
pub(all) struct DictionaryAuditRequest {
  /// One or more paths, as the user gave them.
  paths : ReadOnlyArray[String]
  scope : DictionaryScope
}

///|
/// `dictionary format [FILE...]`.
#derive(Eq, Debug)
pub(all) struct DictionaryFormatRequest {
  /// No file is each Turtle file of the local dictionary folder.
  files : ReadOnlyArray[@core.DictionaryFilePath]
  /// `--check`: write no file.
  check : Bool
  scope : DictionaryScope
}

///|
/// The arguments of a dictionary command: the options that each command has,
/// the flags and the options of this command, and the other arguments.
priv struct DictionaryArgs {
  positional : Array[String]
  flags : Map[String, Bool]
  values : Map[String, Array[String]]
  scope : DictionaryScope
}

///|
/// Reads the arguments of a dictionary command. `flags` are the options
/// without a value, and `options` are the options with a value.
fn read_dictionary_args(
  args : ArrayView[String],
  flags~ : Array[String] = [],
  options~ : Array[String] = [],
) -> DictionaryArgs raise UsageError {
  let r : Reader = { args, i: 0, }
  let positional : Array[String] = []
  let found_flags : Map[String, Bool] = Map([])
  let values : Map[String, Array[String]] = Map([])
  let mut root : TargetPath? = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    if arg == "--format" {
      format = parse_format(r.value(arg, inline))
    } else if arg == "--root" {
      root = Some(TargetPath::TargetPath(r.value(arg, inline)))
    } else if flags.contains(arg) {
      if inline is Some(v) {
        raise UnexpectedArgument("\{arg}=\{v}")
      }
      found_flags[arg] = true
    } else if options.contains(arg) {
      let value = r.value(arg, inline)
      match values.get(arg) {
        Some(list) => list.push(value)
        None => values[arg] = [value]
      }
    } else if arg.has_prefix("-") && arg != "-" {
      raise UnknownOption(arg)
    } else {
      positional.push(arg)
    }
  }
  { positional, flags: found_flags, values, scope: { root, format, }, }
}

///|
/// The one value of an option, or `None`. The last value wins.
fn DictionaryArgs::one(self : DictionaryArgs, option : String) -> String? {
  self.values.get(option).bind(list => list.last())
}

///|
/// A text of a dictionary command. The type has the rule: the text is not
/// blank, and it has no space at its ends. A blank text is a wrong use of the
/// command.
fn dictionary_text(
  name : String,
  text : String,
) -> @core.DictionaryText raise UsageError {
  @core.DictionaryText(text) catch {
    error => raise InvalidValue(name, text, error.message())
  }
}

///|
fn dictionary_file(
  name : String,
  text : String,
) -> @core.DictionaryFilePath raise UsageError {
  @core.DictionaryFilePath(text) catch {
    error => raise InvalidValue(name, text, error.message())
  }
}

///|
fn parse_dictionary_show(args : ArrayView[String]) -> Request raise UsageError {
  let read = read_dictionary_args(args, flags=["--intrinsic"])
  let term = match read.positional {
    [] => None
    [term] => Some(dictionary_text("TERM", term))
    [_, extra, ..] => raise UnexpectedArgument(extra)
  }
  DictionaryShow({
    term,
    intrinsic: read.flags.contains("--intrinsic"),
    scope: read.scope,
  })
}

///|
fn parse_dictionary_add(args : ArrayView[String]) -> Request raise UsageError {
  let read = read_dictionary_args(args, options=[
    "--definition", "--alt", "--file", "--iri",
  ])
  let label = match read.positional {
    [] => raise MissingArgument("LABEL")
    [label] => dictionary_text("LABEL", label)
    [_, extra, ..] => raise UnexpectedArgument(extra)
  }
  guard read.one("--definition") is Some(definition) else {
    raise MissingArgument("--definition TEXT")
  }
  let alt_labels = read.values
    .get("--alt")
    .unwrap_or([])
    .map(alt => dictionary_text("--alt", alt))
  DictionaryAdd({
    label,
    definition: dictionary_text("--definition", definition),
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    file: match read.one("--file") {
      Some(path) => dictionary_file("--file", path)
      None => @core.DictionaryFilePath::local_file()
    },
    iri: read.one("--iri").map(iri => dictionary_text("--iri", iri)),
    scope: read.scope,
  })
}

///|
fn parse_dictionary_alias(args : ArrayView[String]) -> Request raise UsageError {
  let read = read_dictionary_args(args)
  match read.positional {
    [] => raise MissingArgument("TERM")
    [_] => raise MissingArgument("LABEL")
    [term, label] =>
      DictionaryAlias({
        term: dictionary_text("TERM", term),
        label: dictionary_text("LABEL", label),
        scope: read.scope,
      })
    [_, _, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
fn parse_dictionary_deprecate(
  args : ArrayView[String],
) -> Request raise UsageError {
  let read = read_dictionary_args(args, options=["--replaced-by"])
  match read.positional {
    [] => raise MissingArgument("TERM")
    [term] =>
      DictionaryDeprecate({
        term: dictionary_text("TERM", term),
        replaced_by: read
        .one("--replaced-by")
        .map(other => dictionary_text("--replaced-by", other)),
        scope: read.scope,
      })
    [_, extra, ..] => raise UnexpectedArgument(extra)
  }
}

///|
fn parse_dictionary_audit(args : ArrayView[String]) -> Request raise UsageError {
  let read = read_dictionary_args(args)
  guard !read.positional.is_empty() else { raise MissingArgument("PATH") }
  DictionaryAudit({
    paths: ReadOnlyArray::from_array(
      // A path has the same rule: not blank, and no space at its ends.
      read.positional.map(path => dictionary_text("PATH", path).to_string()),
    ),
    scope: read.scope,
  })
}

///|
fn parse_dictionary_format(
  args : ArrayView[String],
) -> Request raise UsageError {
  let read = read_dictionary_args(args, flags=["--check"])
  DictionaryFormat({
    files: ReadOnlyArray::from_array(
      read.positional.map(path => dictionary_file("FILE", path)),
    ),
    check: read.flags.contains("--check"),
    scope: read.scope,
  })
}

///|
pub extend DictionaryScope with Eq::{not_equal, equal}

///|
pub extend DictionaryScope with @debug.Debug::{to_repr}

///|
pub extend DictionaryShowRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryShowRequest with @debug.Debug::{to_repr}

///|
pub extend DictionaryAddRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryAddRequest with @debug.Debug::{to_repr}

///|
pub extend DictionaryAliasRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryAliasRequest with @debug.Debug::{to_repr}

///|
pub extend DictionaryDeprecateRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryDeprecateRequest with @debug.Debug::{to_repr}

///|
pub extend DictionaryAuditRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryAuditRequest with @debug.Debug::{to_repr}

///|
pub extend DictionaryFormatRequest with Eq::{not_equal, equal}

///|
pub extend DictionaryFormatRequest with @debug.Debug::{to_repr}
