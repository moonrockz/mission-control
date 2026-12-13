// The command group `mission-control dictionary`: `show`, `add`, `alias`,
// `deprecate`, `audit` and `format`. Each command builds an inquiry of the
// core, answers it with the files of the workspace, and writes text or
// records. The commands start no server and connect to no server.

///|
/// The dictionary of a workspace root, loaded for a command.
priv struct OpenDictionary {
  root : @core.FolderPath
  loaded : @core.LoadedDictionary
}

///|
/// The start of a dictionary command: the loaded dictionary, or the end of the
/// command.
priv enum Opened {
  Open(OpenDictionary)
  Ended(Outcome)
}

///|
/// The end of a dictionary command that the user did not use correctly, for a
/// fact that only the files show: exit code 2, and no record.
fn dictionary_usage(
  command : @contracts.DictionaryCommand,
  message : String,
) -> Outcome {
  let path = @contracts.Command::Dictionary(command).path_text()
  {
    lines: [
      Stderr("mission-control: \{message}"),
      Stderr("Run 'mission-control \{path} --help' for help."),
    ],
    exit: ExitCode::usage(),
  }
}

///|
/// The machine as the loader of the dictionary sees it, which is what the
/// server gives to the loader.
fn Host::host_env(self : Host) -> @core.HostEnv {
  {
    platform: self.path_platform(),
    system_config_dir: None,
    user_config_dir: None,
    env_vars: ReadOnlyArray::from_iter(self.env_vars.iter()),
  }
}

///|
/// Loads the dictionary of the workspace root: the folder of `--root`, or the
/// working directory. The command does not search the folders above. A root
/// without the folder `.mission-control/dictionary` is a wrong use of the
/// command, unless `new_folder` is true and the user gave `--root`.
async fn Host::open_dictionary(
  self : Host,
  scope : @request.DictionaryScope,
  command : @contracts.DictionaryCommand,
  out : Writer,
  new_folder~ : Bool = false,
) -> Opened raise @request.UsageError {
  let root = match scope.root {
    Some(target) => self.folder(target)
    None =>
      match self.working_folder() {
        Some(folder) => folder
        None =>
          return Ended(
            dictionary_usage(
              command,
              "the working directory '\{self.working_dir}' is not an absolute path. Give the workspace root with --root",
            ),
          )
      }
  }
  let folder = @core.local_dictionary_folder(root)
  match self.ask(Look(folder, looked => Done(looked))) {
    Folder => ()
    Missing | File =>
      if !(new_folder && scope.root is Some(_)) {
        let hint = if new_folder {
          ". Give the workspace root with --root. With --root, 'add' makes the folder"
        } else {
          ". Give the workspace root with --root"
        }
        return Ended(
          dictionary_usage(
            command,
            "\{root.to_string()} has no folder \{@core.local_dictionary_location}\{hint}",
          ),
        )
      }
    TimedOut =>
      return Ended(out.fail("cannot read \{folder.to_string()} (timed out)"))
    Failed(reason) =>
      return Ended(out.fail("cannot read \{folder.to_string()} (\{reason})"))
  }
  let loaded = self.ask(@core.load_root_dictionary(root, self.host_env()))
  Open({ root, loaded, })
}

///|
/// Writes each problem of the load or of a walk: a `dictionary.problem` record
/// in JSONL mode, or a line on standard error.
fn Writer::dictionary_problems(
  self : Writer,
  problems : ReadOnlyArray[String],
) -> Unit {
  for problem in problems {
    self.stderr_record(
      DictionaryProblem({ message: problem, }),
      "Problem: \{problem}",
    )
  }
}

///|
/// The reason of a failure for the problems of the load.
fn load_problems_reason(count : Int32) -> String {
  if count == 1 {
    "the dictionary has 1 problem"
  } else {
    "the dictionary has \{count} problems"
  }
}

///|
/// The path of the one file of the local dictionary folder that has the term
/// as a subject, from the workspace root.
fn local_file_of(loaded : @core.LoadedDictionary, iri : String) -> String? {
  let files : Array[String] = []
  for file in loaded.local_files {
    if file.subjects is Some(subjects) && subjects.contains(iri) {
      files.push(file.workspace_path)
    }
  }
  match files {
    [file] => Some(file)
    _ => None
  }
}

///|
fn term_record(
  loaded : @core.LoadedDictionary,
  concept : @app.WireDictionaryConcept,
) -> @output.DictionaryTermRecord {
  {
    iri: concept.iri,
    label: concept.pref_label,
    kind: concept.kind,
    deprecated: concept.deprecated,
    alt_labels: concept.alt_labels,
    origin: concept.origin,
    graph: concept.graph_id,
    definition: if concept.definition.trim().is_empty() {
      None
    } else {
      Some(concept.definition)
    },
    replaced_by: loaded.replaced_by.get(concept.iri).unwrap_or([]),
    file: if concept.origin is Local {
      local_file_of(loaded, concept.iri)
    } else {
      None
    },
  }
}

///|
/// The deprecation state of a term, for people.
fn term_state(deprecated : Bool) -> String {
  if deprecated {
    "deprecated"
  } else {
    "current"
  }
}

///|
/// The row of a term in the list of `show`.
fn term_row(term : @output.DictionaryTermRecord) -> String {
  "\{term.label}  \{term.kind.wire_name()}  \{term_state(term.deprecated)}  <\{term.iri}>"
}

///|
/// The text of one term for `show TERM`.
fn term_text(
  term : @output.DictionaryTermRecord,
  concept : @app.WireDictionaryConcept,
) -> String {
  let lines : Array[String] = [
    "\{term.label}  <\{term.iri}>",
    "  kind: \{term.kind.wire_name()}",
    "  state: \{term_state(term.deprecated)}",
  ]
  if !term.alt_labels.is_empty() {
    lines.push(
      "  non-preferred labels: \{term.alt_labels.iter().collect().join(", ")}",
    )
  }
  if term.definition is Some(definition) {
    lines.push("  definition: \{definition}")
  }
  if !term.replaced_by.is_empty() {
    let iris = term.replaced_by.iter().map(iri => "<\{iri}>").collect()
    lines.push("  replaced by: \{iris.join(", ")}")
  }
  let origin = match term.origin {
    Local => "local dictionary folder"
    Mount => "mounted source"
    Bundle if concept.graph_id.has_prefix("urn:mc:dict:standards:") =>
      "standards bundle"
    Bundle => "knowledge bundle"
    Intrinsic => "intrinsic vocabulary"
  }
  lines.push(
    match term.file {
      Some(file) => "  source: \{file} (\{origin})"
      None => "  source: \{concept.graph_name} (\{origin})"
    },
  )
  let turtle = concept.turtle.trim().to_owned()
  if !turtle.is_empty() {
    lines.push("  turtle:")
    for line in turtle.split("\n") {
      let line = line.to_owned().trim_end(chars="\r").to_owned()
      // An empty line of the Turtle text stays empty, with no spaces.
      lines.push(if line.is_empty() { "" } else { "    \{line}" })
    }
  }
  lines.join("\n")
}

///|
/// The terms in the order of their labels, without regard to the case of the
/// letters, and then of their IRIs.
fn terms_in_label_order(
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
) -> Array[@app.WireDictionaryConcept] {
  let sorted = concepts.iter().collect()
  // `String::compare` puts a shorter text first, so the order of the
  // characters needs `lexical_compare`.
  sorted.sort_by((a, b) => {
    let by_label = a.pref_label
      .to_lower()
      .lexical_compare(b.pref_label.to_lower())
    if by_label != 0 {
      by_label
    } else {
      let by_spelling = a.pref_label.lexical_compare(b.pref_label)
      if by_spelling != 0 {
        by_spelling
      } else {
        a.iri.lexical_compare(b.iri)
      }
    }
  })
  sorted
}

///|
/// `dictionary show [TERM]`: the terms of the dictionary, or each term that
/// `TERM` names.
async fn dictionary_show(
  host : Host,
  request : @request.DictionaryShowRequest,
) -> Outcome raise @request.UsageError {
  let out = Writer::new(request.scope.format)
  let open = match host.open_dictionary(request.scope, Show, out) {
    Ended(outcome) => return outcome
    Open(open) => open
  }
  let loaded = open.loaded
  let problems = loaded.dictionary.problems
  out.dictionary_problems(problems)
  let concepts = terms_in_label_order(loaded.dictionary.concepts)
  match request.term {
    None =>
      for concept in concepts {
        if request.intrinsic || !(concept.origin is Intrinsic) {
          let term = term_record(loaded, concept)
          out.record(DictionaryTerm(term), term_row(term))
        }
      }
    Some(text) => {
      let matching = concepts.filter(concept => {
        @core.dictionary_term_matches(concept, text)
      })
      if matching.is_empty() {
        return out.fail(
          "no term of the dictionary matches '\{text.to_string()}'",
        )
      }
      for concept in matching {
        let term = term_record(loaded, concept)
        out.record(DictionaryTerm(term), term_text(term, concept))
      }
    }
  }
  if request.scope.format is Text {
    for amb in loaded.dictionary.ambiguities {
      let show_amb = match request.term {
        None => true
        Some(text) => {
          let wanted = text.to_string().trim().to_owned().to_lower()
          amb.label.trim().to_owned().to_lower() == wanted ||
          amb.entries.iter().any(e => e.iri.to_lower() == wanted)
        }
      }
      if show_amb {
        let iris = amb.entries
          .iter()
          .map(e => "<\{e.iri}>")
          .collect()
          .join(", ")
        out.message(
          "Ambiguity: label '\{amb.label}' matches distinct local and standards concepts (\{iris}); link with skos:exactMatch or owl:differentFrom.",
        )
      }
    }
  }
  if problems.is_empty() {
    out.done(ExitCode::success())
  } else {
    out.fail(load_problems_reason(problems.length()))
  }
}

///|
/// What the replacement of a dictionary file did.
priv enum WriteEnd {
  Written
  /// The file already has the change.
  Unchanged
  /// The reason that the command wrote no file. It names the file.
  Stopped(String)
}

///|
/// Writes the new text of a dictionary file. The steps are: find the place of
/// the file with the real path of each folder, read the file again and compare
/// it with the text that the command parsed, make the folders that do not
/// exist, and replace the file in one step.
async fn Host::apply_write(
  self : Host,
  root : @core.FolderPath,
  write : @core.DictionaryWrite,
) -> WriteEnd noraise {
  guard write.text is Some(text) else { return Unchanged }
  let shown = write.file.workspace_path()
  let (path, make) = match
    self.ask(@core.find_dictionary_write_place(root, write.file)) {
    Refused(reason) => return Stopped("\{reason}. The command writes no file")
    Inside(path~, make~) => (path, make)
  }
  let now = self.ask(
    ReadFileUpTo(path, @core.ReadLimit::dictionary(), found => Done(found)),
  )
  match (write.original, now) {
    (Some(before), Found(current)) =>
      if current != before {
        return Stopped(
          "\{shown} changed while the command ran, so the command did not replace it. Run the command again",
        )
      }
    (None, Missing) => ()
    (Some(_), Missing) =>
      return Stopped(
        "\{shown} was removed while the command ran, so the command did not write it. Run the command again",
      )
    (None, Found(_)) =>
      return Stopped(
        "\{shown} exists now, and it did not exist when the command read the dictionary. The command did not replace it. Run the command again",
      )
    (_, TooLarge) =>
      return Stopped("cannot read \{shown} again (it exceeds 16 MiB)")
    (_, TimedOut) => return Stopped("cannot read \{shown} again (timed out)")
    (_, Failed(reason)) =>
      return Stopped("cannot read \{shown} again (\{reason})")
  }
  for folder in make {
    if self.workspace_files.make_folder(folder) is Failed(reason) {
      return Stopped(
        "cannot make the folder \{folder.to_string()} for \{shown} (\{reason})",
      )
    }
  }
  match self.workspace_files.write_file(path, text) {
    Changed => Written
    Failed(reason) =>
      Stopped("cannot write \{shown} (\{reason}). The file is not changed")
  }
}

///|
/// The line of a write for people.
fn write_text(record : @output.DictionaryWriteRecord) -> String {
  let unchanged = "unchanged"
  match record.change {
    Add(iri~, label~) => "added  \{label}  <\{iri}>  \{record.file}"
    Alias(iri~, label~, ..) => {
      let action = if record.changed { "alias" } else { unchanged }
      "\{action}  \{label}  <\{iri}>  \{record.file}"
    }
    Deprecate(iri~, label~, replaced_by~) => {
      let action = if record.changed { "deprecated" } else { unchanged }
      let line = "\{action}  \{label}  <\{iri}>  \{record.file}"
      match replaced_by {
        Some(other) => "\{line}  replaced by <\{other}>"
        None => line
      }
    }
    Format(canonical~) =>
      if record.changed {
        "formatted  \{record.file}"
      } else if canonical {
        "\{unchanged}  \{record.file}"
      } else {
        "not canonical  \{record.file}"
      }
  }
}

///|
/// `dictionary add`, `alias` and `deprecate`: one change of one file of the
/// local dictionary folder. A problem of the load stops the command before a
/// write, because a file with an error can hide a label.
async fn dictionary_edit(
  host : Host,
  scope : @request.DictionaryScope,
  command : @contracts.DictionaryCommand,
  edit : @core.DictionaryEdit,
) -> Outcome raise @request.UsageError {
  let out = Writer::new(scope.format)
  let open = match
    host.open_dictionary(scope, command, out, new_folder=edit is Add(..)) {
    Ended(outcome) => return outcome
    Open(open) => open
  }
  let problems = open.loaded.dictionary.problems
  out.dictionary_problems(problems)
  if !problems.is_empty() {
    return out.fail(
      "\{load_problems_reason(problems.length())}, so the command changes no file",
    )
  }
  let write = @core.plan_dictionary_edit(open.loaded, edit) catch {
    error => return out.fail(error.message())
  }
  let file = write.file.workspace_path()
  let changed = match host.apply_write(open.root, write) {
    Stopped(reason) => return out.fail(reason, path=file)
    Written => true
    Unchanged => false
  }
  let record : @output.DictionaryWriteRecord = {
    file,
    changed,
    change: write.change,
  }
  out.record(DictionaryWrite(record), write_text(record))
  out.done(ExitCode::success())
}

///|
/// `dictionary format [FILE...]`: each file in the canonical form. With
/// `--check` the command writes no file, and the exit code 1 says that a file
/// is not in the canonical form.
async fn dictionary_format(
  host : Host,
  request : @request.DictionaryFormatRequest,
) -> Outcome raise @request.UsageError {
  let out = Writer::new(request.scope.format)
  let open = match host.open_dictionary(request.scope, Format, out) {
    Ended(outcome) => return outcome
    Open(open) => open
  }
  let loaded = open.loaded
  // A file that does not exist is a wrong use of the command.
  for file in request.files {
    let path = file.to_string()
    if !loaded.local_files.iter().any(entry => entry.path == path) {
      let place = @core.local_dictionary_file(open.root, file)
      if host.ask(Look(place, looked => Done(looked))) is Missing {
        return dictionary_usage(
          Format,
          "the local dictionary folder has no file '\{path}'",
        )
      }
    }
  }
  let problems = loaded.dictionary.problems
  out.dictionary_problems(problems)
  if !problems.is_empty() {
    return out.fail(
      "\{load_problems_reason(problems.length())}, so the command changes no file",
    )
  }
  let writes = @core.plan_dictionary_format(loaded, request.files) catch {
    error => return out.fail(error.message())
  }
  let mut not_canonical = 0
  for write in writes {
    let file = write.file.workspace_path()
    let changed = if request.check {
      if write.change is Format(canonical=false) {
        not_canonical += 1
      }
      false
    } else {
      match host.apply_write(open.root, write) {
        Stopped(reason) => return out.fail(reason, path=file)
        Written => true
        Unchanged => false
      }
    }
    let record : @output.DictionaryWriteRecord = {
      file,
      changed,
      change: write.change,
    }
    out.record(DictionaryWrite(record), write_text(record))
  }
  if not_canonical > 0 {
    // The command did its work: the code is the answer, and no `error` record
    // follows.
    out.done(ExitCode::failure())
  } else {
    out.done(ExitCode::success())
  }
}

///|
/// The line of a finding for people. It starts with the file, a `:`, the line
/// number and a `:`.
fn term_finding_text(found : @core.TermOccurrence) -> String {
  let place = "\{found.path}:\{found.line.to_int()}:"
  let what = match found.kind {
    NonPreferred => "'\{found.label}' is a non-preferred label."
    Deprecated =>
      if found.label.to_lower() == found.term_label.to_lower() {
        "'\{found.label}' is deprecated."
      } else {
        "'\{found.label}' is a label of the deprecated term '\{found.term_label}'."
      }
  }
  match found.preferred {
    Some(preferred) => "\{place} \{what} Use '\{preferred.label}'."
    None => "\{place} \{what}"
  }
}

///|
/// A number with its noun, such as `1 finding` and `12 files`.
fn counted(count : Int32, noun : String) -> String {
  if count == 1 {
    "1 \{noun}"
  } else {
    "\{count} \{noun}s"
  }
}

///|
/// `dictionary audit PATH...`: each line of the Markdown files that has the
/// label of a deprecated term or a non-preferred label of a term. A relative
/// path starts at the workspace root.
async fn dictionary_audit(
  host : Host,
  request : @request.DictionaryAuditRequest,
) -> Outcome raise @request.UsageError {
  let out = Writer::new(request.scope.format)
  let open = match host.open_dictionary(request.scope, Audit, out) {
    Ended(outcome) => return outcome
    Open(open) => open
  }
  let loaded = open.loaded
  let found = match host.ask(@core.find_audit_files(open.root, request.paths)) {
    Err(error) => return dictionary_usage(Audit, error.message())
    Ok(found) => found
  }
  let read = host.ask(@core.read_audit_files(found.files))
  let load_problems = loaded.dictionary.problems
  out.dictionary_problems(load_problems)
  out.dictionary_problems(found.problems)
  out.dictionary_problems(read.problems)
  let terms = @core.audit_terms(
    loaded.dictionary.concepts,
    replaced_by=loaded.replaced_by,
  )
  // A term that two graphs have gives one finding for a line.
  let seen : Map[String, Unit] = Map([])
  let findings : Array[@core.TermOccurrence] = []
  for occurrence in @core.audit_prose(terms, read.documents) {
    let key = "\{occurrence.path}\n\{occurrence.line.to_int()}\n\{occurrence.label}\n\{occurrence.iri}"
    if !seen.contains(key) {
      seen[key] = ()
      findings.push(occurrence)
    }
  }
  for finding in findings {
    out.record(
      DictionaryFinding({
        file: finding.path,
        line: finding.line,
        label: finding.label,
        kind: finding.kind,
        iri: finding.iri,
        excerpt: finding.excerpt,
        preferred: finding.preferred,
      }),
      term_finding_text(finding),
    )
  }
  let documents = read.documents.iter().collect()
  out.record(
    DictionaryAudit({
      files: @output.Count::of_length(documents),
      findings: @output.Count::of_length(findings),
    }),
    "\{counted(findings.length(), "finding")} in \{counted(documents.length(), "file")}",
  )
  let reasons : Array[String] = []
  if !load_problems.is_empty() {
    reasons.push(load_problems_reason(load_problems.length()))
  }
  for problem in found.problems {
    reasons.push(problem)
  }
  for problem in read.problems {
    reasons.push(problem)
  }
  if documents.is_empty() {
    reasons.push("the audit read no Markdown file")
  }
  if !reasons.is_empty() {
    out.fail(reasons.join("; "))
  } else if !findings.is_empty() {
    // The command did its work: the code is the answer, and no `error` record
    // follows.
    out.done(ExitCode::failure())
  } else {
    out.done(ExitCode::success())
  }
}
