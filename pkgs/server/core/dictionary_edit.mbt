// The edits of a Turtle file of the local dictionary folder, for the commands
// `mission-control dictionary add`, `alias`, `deprecate` and `format`. Each
// edit is a function from a loaded dictionary and a request to a new text, or
// to a typed error. It reads and writes no file.

///|
/// The path of the local dictionary folder from the workspace root.
pub let local_dictionary_location : String = ".mission-control/dictionary"

///|
/// The namespace of a concept that `add` makes in a file without one scheme.
let local_concept_namespace : String = "https://mission-control.local/dict/"

///|
/// Why a text is not the path of a Turtle file of the local dictionary folder.
#derive(Eq, Debug)
pub(all) suberror DictionaryFilePathError {
  EmptyFilePath
  AbsoluteFilePath(String)
  /// The path has an empty segment, a `.` segment or a `..` segment.
  DotSegment(String)
  /// The path has a `\` or a `:`.
  PlatformCharacter(String)
  NotTurtleFile(String)
  /// The path has a hidden name, or a name that the loader of the dictionary
  /// skips, such as `node_modules`.
  SkippedName(String)
}

///|
/// The reason as a text for people. It names the path.
pub fn DictionaryFilePathError::message(
  self : DictionaryFilePathError,
) -> String {
  match self {
    EmptyFilePath => "the path of a dictionary file is empty"
    AbsoluteFilePath(path) =>
      "'\{path}' is absolute. Give a path from the folder \{local_dictionary_location}"
    DotSegment(path) =>
      "'\{path}' has an empty, '.' or '..' segment. Give a path below the folder \{local_dictionary_location}"
    PlatformCharacter(path) =>
      "'\{path}' has a '\\' or a ':'. Use '/' between the names of a path from the folder \{local_dictionary_location}"
    NotTurtleFile(path) =>
      "'\{path}' is not a Turtle file. The name must end in .ttl"
    SkippedName(path) =>
      "'\{path}' has a name that the dictionary does not load: a hidden name, node_modules, _build or target"
  }
}

///|
/// The path of a Turtle file from the local dictionary folder. It has one or
/// more names, no `.` and no `..` segment, no `\` and no `:`, and it ends in
/// `.ttl`. Thus it cannot leave the folder.
#derive(Eq, Debug)
pub struct DictionaryFilePath {
  priv segments : ReadOnlyArray[String]
}

///|
/// Reads the path of a Turtle file from the local dictionary folder.
pub fn DictionaryFilePath::DictionaryFilePath(
  text : String,
) -> DictionaryFilePath raise DictionaryFilePathError {
  guard !text.is_empty() else { raise EmptyFilePath }
  guard !text.contains("\\") && !text.contains(":") else {
    raise PlatformCharacter(text)
  }
  guard !text.has_prefix("/") else { raise AbsoluteFilePath(text) }
  let segments : Array[String] = text
    .split("/")
    .map(segment => segment.to_owned())
    .collect()
  for segment in segments {
    guard segment != "" && segment != "." && segment != ".." else {
      raise DotSegment(text)
    }
    guard !is_skipped_folder(segment) else { raise SkippedName(text) }
  }
  guard @rdf.RdfFormat::of_path(text) is Some(Turtle) else {
    raise NotTurtleFile(text)
  }
  { segments: ReadOnlyArray::from_array(segments), }
}

///|
/// `local.ttl`, the file that `add` writes without `--file`.
pub fn DictionaryFilePath::local_file() -> DictionaryFilePath {
  { segments: ["local.ttl"], }
}

///|
/// The names of the path.
pub fn DictionaryFilePath::segments(
  self : DictionaryFilePath,
) -> ReadOnlyArray[String] {
  self.segments
}

///|
/// The path with `/` between the names.
pub fn DictionaryFilePath::to_string(self : DictionaryFilePath) -> String {
  self.segments.iter().collect().join("/")
}

///|
/// The path from the workspace root, with `/` between the names.
pub fn DictionaryFilePath::workspace_path(self : DictionaryFilePath) -> String {
  "\{local_dictionary_location}/\{self.to_string()}"
}

///|
/// Why a text is not a text of a dictionary command.
#derive(Eq, Debug)
pub(all) suberror DictionaryTextError {
  /// The text is empty or has only space.
  BlankDictionaryText
}

///|
/// The reason as a text for people.
pub fn DictionaryTextError::message(self : DictionaryTextError) -> String {
  match self {
    BlankDictionaryText => "the text must not be blank"
  }
}

///|
/// A text that a person gives to a dictionary command: a label, a definition,
/// or the label or the IRI that names a term. It has a character that is not
/// space, and no space at its ends. So no function checks a second time that
/// a label or a definition is not blank.
#derive(Eq, Debug)
pub struct DictionaryText {
  priv text : String
}

///|
/// Reads a text of a dictionary command. The result has no space at its ends.
pub fn DictionaryText::DictionaryText(
  text : String,
) -> DictionaryText raise DictionaryTextError {
  let clean = text.trim().to_owned()
  guard !clean.is_empty() else { raise BlankDictionaryText }
  { text: clean, }
}

///|
pub fn DictionaryText::to_string(self : DictionaryText) -> String {
  self.text
}

///|
/// A change that a user asks for.
#derive(Eq, Debug)
pub(all) enum DictionaryEdit {
  /// A new SKOS concept in `file`. `iri` is the IRI that the user gave.
  Add(
    label~ : DictionaryText,
    definition~ : DictionaryText,
    alt_labels~ : ReadOnlyArray[DictionaryText],
    file~ : DictionaryFilePath,
    iri~ : DictionaryText?,
  )
  /// A new non-preferred label of the term that `term` matches.
  Alias(term~ : DictionaryText, label~ : DictionaryText)
  /// The deprecation of the term that `term` matches, with the term that
  /// replaces it.
  Deprecate(term~ : DictionaryText, replaced_by~ : DictionaryText?)
}

///|
/// What a write command did, or would do, to a file.
#derive(Eq, Debug)
pub(all) enum DictionaryChange {
  Add(iri~ : String, label~ : String)
  Alias(iri~ : String, label~ : String, alt_label~ : String)
  /// `replaced_by` is the IRI of the replacement that the term has after the
  /// edit.
  Deprecate(iri~ : String, label~ : String, replaced_by~ : String?)
  /// `canonical` is true when the bytes of the file were the canonical form.
  /// A file with CRLF line ends is not in the canonical form.
  Format(canonical~ : Bool)
}

///|
/// The result of an edit: the file, the text that the edit read, and the new
/// text.
#derive(Eq, Debug)
pub(all) struct DictionaryWrite {
  file : DictionaryFilePath
  /// The text of the file that the loader read. `None` for a file that the
  /// loader did not find.
  original : String?
  /// The new text of the file. `None` when the file needs no change.
  text : String?
  change : DictionaryChange
}

///|
/// Why an edit gives no new text.
#derive(Eq, Debug)
pub(all) suberror DictionaryEditError {
  NoTerm(String)
  ManyTerms(term~ : String, iris~ : ReadOnlyArray[String])
  /// The term has no statement in the local dictionary folder.
  NotLocal(label~ : String, iri~ : String)
  /// The term also has statements in a source that is not the local folder.
  NotOnlyLocal(label~ : String, iri~ : String)
  /// The statements of the term are in a file that is not Turtle.
  NotTurtle(iri~ : String, file~ : String)
  ManyFiles(iri~ : String, files~ : ReadOnlyArray[String])
  IriNotAbsolute(String)
  IriTaken(String)
  /// `label` is a label of the different term `term`.
  LabelTaken(label~ : String, term~ : String, iri~ : String)
  /// `label` is the preferred label of the term that would get it as a
  /// non-preferred label.
  LabelIsPreferred(label~ : String)
  NoReplacement(String)
  ManyReplacements(term~ : String, iris~ : ReadOnlyArray[String])
  ReplacementIsTerm(String)
  ReplacementDeprecated(String)
  /// The text of the file is different from the canonical form of its
  /// statements.
  NotCanonical(String)
  FileHasError(file~ : String, detail~ : String)
  NoStatement(String)
  NoSuchFile(String)
  /// The new text does not have the statements that the edit needs.
  NotVerified(String)
}

///|
/// The reason as a text for people. It names the term, the IRI or the file.
pub fn DictionaryEditError::message(self : DictionaryEditError) -> String {
  match self {
    NoTerm(term) => "no term of the dictionary matches '\{term}'"
    ManyTerms(term~, iris~) =>
      "\{iris.length()} terms match '\{term}'. Use the IRI of one of them: \{iri_list(iris)}"
    NotLocal(label~, iri~) =>
      "the term '\{label}' <\{iri}> is not in the local dictionary folder \{local_dictionary_location}. The command writes only that folder"
    NotOnlyLocal(label~, iri~) =>
      "the term '\{label}' <\{iri}> also has statements in a source that is not the local dictionary folder"
    NotTurtle(iri~, file~) =>
      "the term <\{iri}> is in \{file}. The command writes only Turtle files (.ttl)"
    ManyFiles(iri~, files~) =>
      "the term <\{iri}> has statements in \{files.length()} files: \{files.iter().collect().join(", ")}. Put them in one file"
    IriNotAbsolute(iri) => "'\{iri}' is not an absolute IRI"
    IriTaken(iri) => "the dictionary already has statements about <\{iri}>"
    LabelTaken(label~, term~, iri~) =>
      "'\{label}' is a label of the term '\{term}' <\{iri}>"
    LabelIsPreferred(label~) =>
      "'\{label}' is the preferred label of the term, so it cannot also be a non-preferred label"
    NoReplacement(term) =>
      "no term of the dictionary matches the replacement '\{term}'"
    ManyReplacements(term~, iris~) =>
      "\{iris.length()} terms match the replacement '\{term}'. Use the IRI of one of them: \{iri_list(iris)}"
    ReplacementIsTerm(term) => "the term '\{term}' cannot replace itself"
    ReplacementDeprecated(term) =>
      "the replacement '\{term}' is deprecated. Give a term that is in use"
    NotCanonical(file) =>
      "\{file} is not in the canonical form. Run 'mission-control dictionary format' first. It removes the comments of the file"
    FileHasError(file~, detail~) => "\{file}: \{detail}"
    NoStatement(file) => "\{file} has no statement"
    NoSuchFile(file) => "the local dictionary folder has no Turtle file \{file}"
    NotVerified(file) =>
      "the new text of \{file} does not have the statements of the change. The file is not written"
  }
}

///|
fn iri_list(iris : ReadOnlyArray[String]) -> String {
  iris.iter().map(iri => "<\{iri}>").collect().join(", ")
}

///|
/// True when `text` names the term: it is the IRI of the term, or it is,
/// without regard to the case of ASCII letters, the preferred label or a
/// non-preferred label of the term.
pub fn dictionary_term_matches(
  concept : @app.WireDictionaryConcept,
  text : DictionaryText,
) -> Bool {
  let wanted = text.to_string()
  if concept.iri == wanted {
    return true
  }
  let lower = ascii_lower(wanted)
  ascii_lower(concept.pref_label.trim().to_owned()) == lower ||
  concept.alt_labels
  .iter()
  .any(alt => ascii_lower(alt.trim().to_owned()) == lower)
}

///|
/// One term of the dictionary for an edit: the entries of the wire with one
/// IRI.
priv struct EditTerm {
  iri : String
  label : String
  alt_labels : Array[String]
  mut deprecated : Bool
  /// True for a term of the intrinsic vocabulary.
  mut intrinsic : Bool
  /// True when a source that is not the local dictionary folder has the term.
  mut outside_local : Bool
}

///|
/// The terms of the dictionary, one for each IRI, in the order of the wire.
fn edit_terms(loaded : LoadedDictionary) -> Array[EditTerm] {
  let by_iri : Map[String, EditTerm] = Map([])
  for concept in loaded.dictionary.concepts {
    let term = match by_iri.get(concept.iri) {
      Some(term) => term
      None => {
        let term : EditTerm = {
          iri: concept.iri,
          label: concept.pref_label,
          alt_labels: [],
          deprecated: false,
          intrinsic: false,
          outside_local: false,
        }
        by_iri.set(concept.iri, term)
        term
      }
    }
    for alt in concept.alt_labels {
      if !term.alt_labels.contains(alt) {
        term.alt_labels.push(alt)
      }
    }
    if concept.deprecated {
      term.deprecated = true
    }
    match concept.origin {
      Local => ()
      Intrinsic => {
        term.intrinsic = true
        term.outside_local = true
      }
      Mount | Bundle => term.outside_local = true
    }
  }
  by_iri.values().collect()
}

///|
fn same_label(a : String, b : String) -> Bool {
  ascii_lower(a.trim().to_owned()) == ascii_lower(b.trim().to_owned())
}

///|
/// The terms that `text` names.
fn matching_terms(
  terms : Array[EditTerm],
  text : DictionaryText,
) -> Array[EditTerm] {
  let wanted = text.to_string()
  terms.filter(term => {
    term.iri == wanted ||
    same_label(term.label, wanted) ||
    term.alt_labels.iter().any(alt => same_label(alt, wanted))
  })
}

///|
/// A Turtle file of the local dictionary folder for an edit.
priv struct TurtleFile {
  file : DictionaryFilePath
  /// The text that the loader read. `None` for a new file.
  original : String?
  /// The statements, one time each, in the order of `distinct_triples`.
  triples : Array[@rdf.Triple]
  /// The prefix declarations of the file that its statements use, then the
  /// prefixes of the dictionary with a different name.
  prefixes : Array[(String, @rdf.Iri)]
  /// True when the text is the canonical form of the statements, without
  /// regard to CRLF line ends. `add`, `alias` and `deprecate` use it, because
  /// a checkout on Windows can give CRLF line ends. `format` compares the
  /// bytes.
  canonical : Bool
}

///|
/// The statements one time each, in one order for each set of statements, so
/// two results are equal when their statements are the same. The order is not
/// the order of the canonical form, which `@rdf.serialize_turtle` gives.
fn distinct_triples(triples : Array[@rdf.Triple]) -> Array[@rdf.Triple] {
  let sorted = triples.copy()
  sorted.sort_by((a, b) => a.compare(b))
  let out : Array[@rdf.Triple] = []
  for triple in sorted {
    if !(out.last() is Some(last) && last == triple) {
      out.push(triple)
    }
  }
  out
}

///|
/// The declarations of `declared` that the canonical form of `triples` has:
/// the declarations that a statement uses, in their order.
fn used_declarations(
  file : DictionaryFilePath,
  declared : Array[(String, @rdf.Iri)],
  triples : Array[@rdf.Triple],
) -> Array[(String, @rdf.Iri)] raise DictionaryEditError {
  // The writer decides which prefix a term gets, so its text is the answer.
  let text = canonical_text(triples, declared)
  @rdf.turtle_prefixes(text) catch {
    // The reader refuses a text of the writer, which is a defect of the
    // writer.
    _ => raise NotVerified(file.workspace_path())
  }
}

///|
/// The prefixes of a file for the canonical form: the declarations of the
/// file that its statements use, then each prefix of the dictionary with a
/// different name.
///
/// A declaration that no statement uses is not in the canonical form. So it
/// must not take the name of a prefix of the dictionary: the new text has no
/// such declaration, and a reader of the new text would then give the name to
/// the prefix of the dictionary and write a different text.
fn file_prefixes(
  file : DictionaryFilePath,
  declared : Array[(String, @rdf.Iri)],
  triples : Array[@rdf.Triple],
) -> Array[(String, @rdf.Iri)] raise DictionaryEditError {
  let used = used_declarations(file, declared, triples)
  let out = used.copy()
  for prefix in dictionary_prefixes() {
    if !used.iter().any(entry => entry.0 == prefix.0) {
      out.push(prefix)
    }
  }
  out
}

///|
/// The base IRI of a file of the local dictionary folder: the base IRI that
/// the loader of the dictionary gives to it.
fn local_file_base(file : DictionaryFilePath) -> @rdf.Iri {
  dictionary_base_iri(Workspace, file.workspace_path())
}

///|
/// The statements and the prefix declarations of a Turtle text of the local
/// dictionary folder. The function resolves each relative IRI reference
/// against the base IRI of the file.
fn read_turtle_text(
  file : DictionaryFilePath,
  text : String,
) -> (Array[@rdf.Triple], Array[(String, @rdf.Iri)]) raise DictionaryEditError {
  let base = local_file_base(file)
  let dataset = @rdf.parse_rdf(
    text,
    Turtle,
    base~,
    contexts=@rdf.ContextDocuments::empty(),
  ) catch {
    err =>
      raise FileHasError(
        file=file.workspace_path(),
        detail="Turtle parse error on line \{err.line()}: \{err.message()}",
      )
  }
  let declared = @rdf.turtle_prefixes(text, base~) catch {
    _ =>
      raise FileHasError(
        file=file.workspace_path(),
        detail="cannot read the prefix declarations",
      )
  }
  let triples = distinct_triples(
    dataset.triples_in(DefaultGraph).iter().collect(),
  )
  (triples, file_prefixes(file, declared, triples))
}

///|
/// The canonical form of the statements of a file.
fn canonical_text(
  triples : Array[@rdf.Triple],
  prefixes : Array[(String, @rdf.Iri)],
) -> String {
  @rdf.serialize_turtle(ReadOnlyArray::from_array(triples), prefixes~)
}

///|
fn without_cr(text : String) -> String {
  text.replace_all(old="\r\n", new="\n")
}

///|
/// Reads a file that the loader found.
fn TurtleFile::of_loaded(
  file : DictionaryFilePath,
  loaded : LocalDictionaryFile,
) -> TurtleFile raise DictionaryEditError {
  let (triples, prefixes) = read_turtle_text(file, loaded.text)
  {
    file,
    original: Some(loaded.text),
    triples,
    prefixes,
    canonical: without_cr(loaded.text) == canonical_text(triples, prefixes),
  }
}

///|
/// A file that does not exist: no statement, and the prefixes of the
/// dictionary.
fn TurtleFile::new_file(file : DictionaryFilePath) -> TurtleFile {
  {
    file,
    original: None,
    triples: [],
    prefixes: dictionary_prefixes(),
    canonical: true,
  }
}

///|
/// The new text of a file for the statements `wanted`, or `None` when the
/// file already has exactly these statements. A file that needs a change must
/// be in the canonical form. The function parses the new text and compares its
/// statements with `wanted` before it gives the text.
fn TurtleFile::rewrite(
  self : TurtleFile,
  wanted : Array[@rdf.Triple],
) -> String? raise DictionaryEditError {
  let wanted = distinct_triples(wanted)
  if wanted == self.triples {
    return None
  }
  guard self.canonical else { raise NotCanonical(self.file.workspace_path()) }
  Some(verified_text(self.file, wanted, self.prefixes))
}

///|
/// The canonical form of `wanted`, after a check: the text parses to `wanted`,
/// and the canonical form of what it parses to is the same text.
fn verified_text(
  file : DictionaryFilePath,
  wanted : Array[@rdf.Triple],
  prefixes : Array[(String, @rdf.Iri)],
) -> String raise DictionaryEditError {
  let text = canonical_text(wanted, prefixes)
  let (parsed, parsed_prefixes) = read_turtle_text(file, text) catch {
    _ => raise NotVerified(file.workspace_path())
  }
  guard parsed == wanted && canonical_text(parsed, parsed_prefixes) == text else {
    raise NotVerified(file.workspace_path())
  }
  text
}

///|
fn known_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("\{text} is a valid IRI")
  }
}

///|
fn skos_concept_scheme() -> @rdf.Iri {
  known_iri("http://www.w3.org/2004/02/skos/core#ConceptScheme")
}

///|
fn skos_in_scheme() -> @rdf.Iri {
  known_iri("http://www.w3.org/2004/02/skos/core#inScheme")
}

///|
/// An English text.
fn english(text : String) -> @rdf.ObjectTerm {
  LiteralObject(LangString(value=text, lang=@rdf.LangTag::en()))
}

///|
fn statement(
  subject : @rdf.Iri,
  predicate : @rdf.Iri,
  object : @rdf.ObjectTerm,
) -> @rdf.Triple {
  @rdf.Triple(subject=IriSubject(subject), predicate~, object~)
}

///|
/// The file of the local dictionary folder with the path `file`, when the
/// loader found it.
fn loaded_file(
  loaded : LoadedDictionary,
  file : DictionaryFilePath,
) -> LocalDictionaryFile? {
  let path = file.to_string()
  loaded.local_files.iter().find_first(entry => entry.path == path)
}

///|
/// The namespace of a concept scheme: its IRI to its last `#`, or to its last
/// `/` when it has no `#`, with that character.
fn scheme_namespace(scheme : String) -> String {
  match scheme.rev_find("#") {
    Some(at) => scheme[:at + 1].to_owned()
    None =>
      match scheme.rev_find("/") {
        Some(at) => scheme[:at + 1].to_owned()
        None => scheme
      }
  }
}

///|
/// The IRI of each concept scheme of a file, one time each.
fn schemes_of(triples : Array[@rdf.Triple]) -> Array[@rdf.Iri] {
  let schemes : Array[@rdf.Iri] = []
  for triple in triples {
    if triple.predicate() == @rdf.Iri::rdf_type() &&
      triple.object() == IriObject(skos_concept_scheme()) &&
      triple.subject() is IriSubject(scheme) &&
      !schemes.contains(scheme) {
      schemes.push(scheme)
    }
  }
  schemes
}

///|
/// The first IRI of `namespace` and the slug of `label` that is the subject
/// of no statement of the dictionary: the slug, then the slug with `-2`, with
/// `-3`, and so on.
fn free_iri(
  loaded : LoadedDictionary,
  ns : String,
  label : String,
) -> @rdf.Iri raise DictionaryEditError {
  let slug = slug_of(label, "concept")
  let mut candidate = "\{ns}\{slug}"
  let mut suffix = 2
  while loaded.subjects.contains(candidate) {
    candidate = "\{ns}\{slug}-\{suffix}"
    suffix += 1
  }
  @rdf.Iri(candidate) catch {
    _ => raise IriNotAbsolute(candidate)
  }
}

///|
/// The rule for a preferred label that `add` gives: it is not a non-preferred
/// label of a term, and it is not a label of a term of the target file. The
/// rule does not read the terms of the intrinsic vocabulary.
fn check_new_preferred(
  terms : Array[EditTerm],
  label : String,
  file_subjects : ReadOnlyArray[String],
) -> Unit raise DictionaryEditError {
  for term in terms {
    if term.intrinsic {
      continue
    }
    let taken = term.alt_labels.iter().any(alt => same_label(alt, label)) ||
      (file_subjects.contains(term.iri) && same_label(term.label, label))
    if taken {
      raise LabelTaken(label~, term=term.label, iri=term.iri)
    }
  }
}

///|
/// The rule for a non-preferred label that `add` or `alias` gives: it is not
/// a label of a different term. `own` is the IRI of the term that gets the
/// label. The rule does not read the terms of the intrinsic vocabulary.
fn check_new_alt(
  terms : Array[EditTerm],
  label : String,
  own : String?,
) -> Unit raise DictionaryEditError {
  for term in terms {
    if term.intrinsic || own == Some(term.iri) {
      continue
    }
    if same_label(term.label, label) ||
      term.alt_labels.iter().any(alt => same_label(alt, label)) {
      raise LabelTaken(label~, term=term.label, iri=term.iri)
    }
  }
}

///|
fn plan_add(
  loaded : LoadedDictionary,
  label : DictionaryText,
  definition : DictionaryText,
  alt_labels : ReadOnlyArray[DictionaryText],
  file : DictionaryFilePath,
  given_iri : DictionaryText?,
) -> DictionaryWrite raise DictionaryEditError {
  let label = label.to_string()
  let definition = definition.to_string()
  let alts : Array[String] = []
  for alt in alt_labels {
    let clean = alt.to_string()
    guard !same_label(clean, label) else { raise LabelIsPreferred(label=clean) }
    if !alts.iter().any(other => same_label(other, clean)) {
      alts.push(clean)
    }
  }
  let found = loaded_file(loaded, file)
  let target = match found {
    Some(entry) => TurtleFile::of_loaded(file, entry)
    None => TurtleFile::new_file(file)
  }
  let terms = edit_terms(loaded)
  let file_subjects : ReadOnlyArray[String] = match found {
    Some(entry) => entry.subjects.unwrap_or([])
    None => []
  }
  check_new_preferred(terms, label, file_subjects)
  for alt in alts {
    check_new_alt(terms, alt, None)
  }
  let schemes = schemes_of(target.triples)
  let (iri, scheme) : (@rdf.Iri, @rdf.Iri?) = match given_iri {
    Some(text) => {
      let text = text.to_string()
      let iri = @rdf.Iri(text) catch { _ => raise IriNotAbsolute(text) }
      guard !loaded.subjects.contains(iri.as_str()) else {
        raise IriTaken(iri.as_str())
      }
      (iri, None)
    }
    None =>
      match schemes {
        [scheme] =>
          (
            free_iri(loaded, scheme_namespace(scheme.as_str()), label),
            Some(scheme),
          )
        _ => (free_iri(loaded, local_concept_namespace, label), None)
      }
  }
  let wanted = target.triples.copy()
  wanted.push(
    statement(iri, @rdf.Iri::rdf_type(), IriObject(@rdf.Iri::skos_concept())),
  )
  wanted.push(statement(iri, @rdf.Iri::skos_pref_label(), english(label)))
  wanted.push(statement(iri, @rdf.Iri::skos_definition(), english(definition)))
  for alt in alts {
    wanted.push(statement(iri, @rdf.Iri::skos_alt_label(), english(alt)))
  }
  if scheme is Some(scheme) {
    wanted.push(statement(iri, skos_in_scheme(), IriObject(scheme)))
  }
  {
    file,
    original: target.original,
    text: target.rewrite(wanted),
    change: Add(iri=iri.as_str(), label~),
  }
}

///|
/// The IRIs of the terms in the order of their characters, so a message has
/// the same text for each order of the sources.
fn iris_in_order(terms : Array[EditTerm]) -> ReadOnlyArray[String] {
  let iris = terms.map(term => term.iri)
  iris.sort_by((a, b) => a.lexical_compare(b))
  ReadOnlyArray::from_array(iris)
}

///|
/// The one term that `text` names, with its Turtle file of the local
/// dictionary folder.
fn local_term(
  loaded : LoadedDictionary,
  terms : Array[EditTerm],
  text : DictionaryText,
) -> (EditTerm, TurtleFile) raise DictionaryEditError {
  let term = match matching_terms(terms, text) {
    [] => raise NoTerm(text.to_string())
    [term] => term
    many => raise ManyTerms(term=text.to_string(), iris=iris_in_order(many))
  }
  let files = loaded.local_files
    .iter()
    .filter(file => {
      file.subjects is Some(subjects) && subjects.contains(term.iri)
    })
    .collect()
  let entry = match files {
    [] => raise NotLocal(label=term.label, iri=term.iri)
    [entry] => entry
    many =>
      raise ManyFiles(
        iri=term.iri,
        files=ReadOnlyArray::from_array(many.map(file => file.workspace_path)),
      )
  }
  guard @rdf.RdfFormat::of_path(entry.path) is Some(Turtle) else {
    raise NotTurtle(iri=term.iri, file=entry.workspace_path)
  }
  guard !term.outside_local else {
    raise NotOnlyLocal(label=term.label, iri=term.iri)
  }
  let file = DictionaryFilePath(entry.path) catch {
    _ => raise NotTurtle(iri=term.iri, file=entry.workspace_path)
  }
  (term, TurtleFile::of_loaded(file, entry))
}

///|
fn plan_alias(
  loaded : LoadedDictionary,
  term_text : DictionaryText,
  label : DictionaryText,
) -> DictionaryWrite raise DictionaryEditError {
  let label = label.to_string()
  let terms = edit_terms(loaded)
  let (term, target) = local_term(loaded, terms, term_text)
  let subject = known_iri(term.iri)
  let change : DictionaryChange = Alias(
    iri=term.iri,
    label=term.label,
    alt_label=label,
  )
  // A label that the term already has needs no rule and no canonical file.
  let has_label = target.triples
    .iter()
    .any(triple => {
      triple.subject() == IriSubject(subject) &&
      triple.predicate() == @rdf.Iri::skos_alt_label() &&
      triple.object() is LiteralObject(literal) &&
      same_label(literal.lexical(), label)
    })
  if has_label {
    return { file: target.file, original: target.original, text: None, change, }
  }
  guard !same_label(term.label, label) else { raise LabelIsPreferred(label~) }
  check_new_alt(terms, label, Some(term.iri))
  let wanted = target.triples.copy()
  wanted.push(statement(subject, @rdf.Iri::skos_alt_label(), english(label)))
  {
    file: target.file,
    original: target.original,
    text: target.rewrite(wanted),
    change,
  }
}

///|
fn plan_deprecate(
  loaded : LoadedDictionary,
  term_text : DictionaryText,
  replaced_by : DictionaryText?,
) -> DictionaryWrite raise DictionaryEditError {
  let terms = edit_terms(loaded)
  let (term, target) = local_term(loaded, terms, term_text)
  let subject = known_iri(term.iri)
  let replacement : @rdf.Iri? = match replaced_by {
    None => None
    Some(other) => {
      let name = other.to_string()
      match matching_terms(terms, other) {
        [] => raise NoReplacement(name)
        [found] => {
          guard found.iri != term.iri else { raise ReplacementIsTerm(name) }
          guard !found.deprecated else { raise ReplacementDeprecated(name) }
          Some(known_iri(found.iri))
        }
        many => raise ManyReplacements(term=name, iris=iris_in_order(many))
      }
    }
  }
  let is_replacement = (triple : @rdf.Triple) => {
    triple.subject() == IriSubject(subject) &&
    triple.predicate() == @rdf.Iri::dcterms_is_replaced_by()
  }
  let wanted : Array[@rdf.Triple] = match replacement {
    // A new replacement is the one replacement of the term.
    Some(_) => target.triples.filter(triple => !is_replacement(triple))
    None => target.triples.copy()
  }
  let is_deprecated = target.triples
    .iter()
    .any(triple => {
      triple.subject() == IriSubject(subject) &&
      triple.predicate() == @rdf.Iri::owl_deprecated() &&
      triple.object() is LiteralObject(literal) &&
      literal.lexical() == "true"
    })
  if !is_deprecated {
    wanted.push(
      statement(
        subject,
        @rdf.Iri::owl_deprecated(),
        LiteralObject(Typed(value="true", datatype=@rdf.Iri::xsd_boolean())),
      ),
    )
  }
  if replacement is Some(other) {
    wanted.push(
      statement(subject, @rdf.Iri::dcterms_is_replaced_by(), IriObject(other)),
    )
  }
  let now_replaced_by : String? = distinct_triples(wanted)
    .iter()
    .filter(is_replacement)
    .filter_map(triple => {
      match triple.object() {
        IriObject(iri) => Some(iri.as_str())
        _ => None
      }
    })
    .head()
  {
    file: target.file,
    original: target.original,
    text: target.rewrite(wanted),
    change: Deprecate(
      iri=term.iri,
      label=term.label,
      replaced_by=now_replaced_by,
    ),
  }
}

///|
/// The result of an edit of the local dictionary folder: the file and its new
/// text, or the reason that the edit is not possible. A result without a new
/// text says that the file already has the change.
///
/// An edit that needs a new statement needs a file in the canonical form,
/// without regard to CRLF line ends, because the new text is the canonical
/// form of the statements and has no comment. The new text has each statement
/// of the old text, except that a new replacement of `Deprecate` replaces the
/// `dcterms:isReplacedBy` statements of the term.
pub fn plan_dictionary_edit(
  loaded : LoadedDictionary,
  edit : DictionaryEdit,
) -> DictionaryWrite raise DictionaryEditError {
  match edit {
    Add(label~, definition~, alt_labels~, file~, iri~) =>
      plan_add(loaded, label, definition, alt_labels, file, iri)
    Alias(term~, label~) => plan_alias(loaded, term, label)
    Deprecate(term~, replaced_by~) => plan_deprecate(loaded, term, replaced_by)
  }
}

///|
/// The result of `format` for each file of `files`, or for each Turtle file
/// of the local dictionary folder when `files` is empty. The new text of a
/// file is the canonical form of its statements, with LF line ends. The
/// function raises for a file that the loader did not find, for a file with a
/// syntax error and for a file without a statement, so that the caller writes
/// no file then.
pub fn plan_dictionary_format(
  loaded : LoadedDictionary,
  files : ReadOnlyArray[DictionaryFilePath],
) -> Array[DictionaryWrite] raise DictionaryEditError {
  let targets : Array[(DictionaryFilePath, LocalDictionaryFile)] = []
  if files.is_empty() {
    for entry in loaded.local_files {
      // The loader gives no path that the type refuses, except a file that is
      // not Turtle.
      let file = DictionaryFilePath(entry.path) catch { _ => continue }
      targets.push((file, entry))
    }
  } else {
    let seen : Set[String] = Set([])
    for file in files {
      guard loaded_file(loaded, file) is Some(entry) else {
        raise NoSuchFile(file.workspace_path())
      }
      let path = file.workspace_path()
      if !seen.contains(path) {
        seen.insert(path)
        targets.push((file, entry))
      }
    }
  }
  let writes : Array[DictionaryWrite] = []
  for target in targets {
    let (file, entry) = target
    let turtle = TurtleFile::of_loaded(file, entry)
    guard !turtle.triples.is_empty() else {
      raise NoStatement(file.workspace_path())
    }
    let text = verified_text(file, turtle.triples, turtle.prefixes)
    // The canonical form has LF line ends, so the command compares the bytes.
    // A file with CRLF line ends is not canonical, and `format` writes it.
    let canonical = text == entry.text
    writes.push({
      file,
      original: Some(entry.text),
      text: if canonical {
        None
      } else {
        Some(text)
      },
      change: Format(canonical~),
    })
  }
  writes
}

///|
pub extend DictionaryFilePathError with Eq::{not_equal, equal}

///|
pub extend DictionaryFilePathError with @debug.Debug::{to_repr}

///|
pub extend DictionaryFilePath with Eq::{not_equal, equal}

///|
pub extend DictionaryFilePath with @debug.Debug::{to_repr}

///|
pub extend DictionaryTextError with Eq::{not_equal, equal}

///|
pub extend DictionaryTextError with @debug.Debug::{to_repr}

///|
pub extend DictionaryText with Eq::{not_equal, equal}

///|
pub extend DictionaryText with @debug.Debug::{to_repr}

///|
pub extend DictionaryEdit with Eq::{not_equal, equal}

///|
pub extend DictionaryEdit with @debug.Debug::{to_repr}

///|
pub extend DictionaryChange with Eq::{not_equal, equal}

///|
pub extend DictionaryChange with @debug.Debug::{to_repr}

///|
pub extend DictionaryWrite with Eq::{not_equal, equal}

///|
pub extend DictionaryWrite with @debug.Debug::{to_repr}

///|
pub extend DictionaryEditError with Eq::{not_equal, equal}

///|
pub extend DictionaryEditError with @debug.Debug::{to_repr}
