// Laws for the edits of a dictionary file (`plan_dictionary_edit` and
// `plan_dictionary_format` of `pkgs/server/core`).

///|
/// A list of random words. Each word gives one edit.
#derive(Debug)
priv struct EditSeed {
  words : Array[UInt32]
}

///|
impl @quickcheck.Arbitrary for EditSeed with fn arbitrary(size, state) {
  { words: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for EditSeed with fn shrink(self) {
  @shrink.Shrink::shrink(self.words).map(w => { words: w, })
}

///|
/// The parts of the labels of the laws: letters of two cases, a label without
/// a letter for the slug, a quotation mark, a backslash and a letter that is
/// not ASCII.
let label_parts : ReadOnlyArray[String] = [
  "Stage", "gate", "Work item", "C++", "C#", "Été", "a \"quoted\" name", "back\\slash",
  "Wave plan", "ID 42", "+++", "stage",
]

///|
/// The part of a word at `shift`, as an index below `count`.
fn edit_index(word : UInt32, shift : Int32, count : Int32) -> Int32 {
  ((word >> shift) % count.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// A label of one or two parts.
fn label_of_word(word : UInt32, shift : Int32) -> String {
  let first = label_parts[edit_index(word, shift, label_parts.length())]
  if edit_index(word, shift + 5, 3) == 0 {
    let second = label_parts[edit_index(word, shift + 7, label_parts.length())]
    "\{first} \{second}"
  } else {
    first
  }
}

///|
/// The dictionary of the workspace `/repo`, whose local dictionary folder has
/// the file `local.ttl` with this text, or no file.
fn law_load(text : String?) -> @core.LoadedDictionary {
  let folder = "/repo/.mission-control/dictionary"
  let file = "\{folder}/local.ttl"
  let dirs = ["/", "/repo", "/repo/.mission-control", folder]
  let root = @core.FolderPath("/repo", Linux) catch {
    _ => abort("/repo is a path")
  }
  let read = (path : @core.FolderPath) => {
    match text {
      Some(content) if path.to_string() == file =>
        @core.FileText::Found(content)
      _ => Missing
    }
  }
  let mut step = @core.load_root_dictionary(root, @core.HostEnv::empty(Linux))
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => {
        let at = path.to_string()
        step = next(
          if dirs.contains(at) {
            Folder
          } else if at == file && text is Some(_) {
            File
          } else {
            Missing
          },
        )
      }
      Names(path, next) =>
        step = next(
          match path.to_string() {
            "/" => Entries(["repo"])
            "/repo" => Entries([".mission-control"])
            "/repo/.mission-control" => Entries(["dictionary"])
            at if at == folder =>
              Entries(if text is Some(_) { ["local.ttl"] } else { [] })
            _ => Missing
          },
        )
      ReadFile(path, next) => step = next(read(path))
      ReadFileUpTo(path, _, next) => step = next(read(path))
      RealPath(path, next) => {
        let at = path.to_string()
        step = next(
          if dirs.contains(at) || (at == file && text is Some(_)) {
            Resolved(path)
          } else {
            Missing
          },
        )
      }
    }
  }
  panic()
}

///|
/// The result of an edit, as a value.
priv enum LawEdit {
  Wrote(@core.DictionaryWrite)
  Refused(@core.DictionaryEditError)
}

///|
/// The result of an edit of `local.ttl` with this text.
fn law_edit(text : String?, edit : @core.DictionaryEdit) -> LawEdit {
  try @core.plan_dictionary_edit(law_load(text), edit) catch {
    error => Refused(error)
  } noraise {
    write => Wrote(write)
  }
}

///|
/// The statements of a text in the canonical form, which needs no base IRI.
fn law_triples(text : String?) -> Array[@rdf.Triple] {
  guard text is Some(content) else { return [] }
  let dataset = @rdf.parse_turtle(content) catch { _ => return [] }
  dataset.triples_in(DefaultGraph).iter().collect()
}

///|
/// The local concept with this IRI in the dictionary of a text.
fn law_concept(text : String, iri : String) -> @app.WireDictionaryConcept? {
  law_load(Some(text)).dictionary.concepts
  .iter()
  .find_first(concept => concept.iri == iri && concept.origin == Local)
}

///|
/// A text of a law as a text of a dictionary command. No text of a law is
/// blank.
fn law_text(text : String) -> @core.DictionaryText {
  @core.DictionaryText(text) catch {
    _ => abort("a text of a law is not blank")
  }
}

///|
/// The edit of a word. `labels` has the labels that the earlier edits added.
fn edit_of_word(word : UInt32, labels : Array[String]) -> @core.DictionaryEdit {
  let known = (shift : Int32) => {
    if labels.is_empty() {
      "No Such Term"
    } else {
      labels[edit_index(word, shift, labels.length())]
    }
  }
  match edit_index(word, 0, 4) {
    0 | 1 => {
      let label = label_of_word(word, 2)
      Add(
        label=law_text(label),
        // The type removes the space at the ends of a text.
        definition=law_text("  The definition of \{label}.  "),
        alt_labels=if edit_index(word, 14, 2) == 0 {
          []
        } else {
          [law_text(label_of_word(word, 16))]
        },
        file=@core.DictionaryFilePath::local_file(),
        iri=None,
      )
    }
    2 => Alias(term=law_text(known(2)), label=law_text(label_of_word(word, 16)))
    _ =>
      Deprecate(
        term=law_text(known(2)),
        replaced_by=if edit_index(word, 14, 2) == 0 {
          None
        } else {
          Some(law_text(known(16)))
        },
      )
  }
}

///|
test "law: an edit keeps the statements, writes the canonical form, and does nothing a second time" {
  @expect.for_all((input : EditSeed) => {
    let mut text : String? = None
    let labels : Array[String] = []
    let mut lost_statement = false
    let mut not_canonical = false
    let mut wrong_result = false
    let mut second_changes = false
    let mut load_problem = false
    for word in input.words {
      let edit = edit_of_word(word, labels)
      guard law_edit(text, edit) is Wrote(write) else { continue }
      guard write.text is Some(after) else { continue }
      let before = law_triples(text)
      let now = law_triples(Some(after))
      // Law 1: each statement of the old text is in the new text, except
      // the replacement that a new replacement replaces.
      let replaces = edit is Deprecate(replaced_by=Some(_), ..)
      for triple in before {
        let is_replacement = triple.predicate() ==
          @rdf.Iri::dcterms_is_replaced_by()
        if !now.contains(triple) && !(replaces && is_replacement) {
          lost_statement = true
        }
      }
      // Law 2: the new text is in the canonical form.
      let loaded = law_load(Some(after))
      if !loaded.dictionary.problems.is_empty() {
        load_problem = true
      }
      let formats = @core.plan_dictionary_format(loaded, []) catch { _ => [] }
      if !(formats is [format] &&
        format.text is None &&
        format.change == Format(canonical=true)) {
        not_canonical = true
      }
      // Law 3: the new text has the statements that the edit intended.
      match (edit, write.change) {
        (Add(label~, definition~, ..), Add(iri~, ..)) => {
          labels.push(label.to_string())
          if !(law_concept(after, iri) is Some(concept) &&
            concept.pref_label == label.to_string() &&
            concept.definition == definition.to_string() &&
            !concept.definition.has_prefix(" ") &&
            !concept.definition.has_suffix(" ")) {
            wrong_result = true
          }
        }
        (Alias(label~, ..), Alias(iri~, ..)) =>
          if !(law_concept(after, iri) is Some(concept) &&
            concept.alt_labels.contains(label.to_string())) {
            wrong_result = true
          }
        (Deprecate(replaced_by~, ..), Deprecate(iri~, replaced_by=to, ..)) =>
          if !(law_concept(after, iri) is Some(concept) &&
            concept.deprecated &&
            (replaced_by is None || to is Some(_))) {
            wrong_result = true
          }
        _ => wrong_result = true
      }
      // Law 4: the same edit a second time changes nothing.
      match law_edit(Some(after), edit) {
        Wrote(second) => if second.text is Some(_) { second_changes = true }
        Refused(error) =>
          if !(edit is Add(..) && error is LabelTaken(..)) {
            second_changes = true
          }
      }
      text = Some(after)
    }
    @expect.expect_all(s => {
      s
      .expect(lost_statement, label="a statement of the old text is gone")
      .to_equal(false)
      s
      .expect(not_canonical, label="the new text is not canonical")
      .to_equal(false)
      s
      .expect(wrong_result, label="the new text does not have the change")
      .to_equal(false)
      s
      .expect(second_changes, label="the second edit changes the text")
      .to_equal(false)
      s
      .expect(load_problem, label="the new text has a load problem")
      .to_equal(false)
    })
  })
}

///|
test "the first edit of the law makes a file, so the law is not empty" {
  let edit = edit_of_word(0U, [])
  assert_true(law_edit(None, edit) is Wrote({ text: Some(_), .. }))
  assert_true(law_edit(None, edit_of_word(2U, [])) is Refused(NoTerm(_)))
}
