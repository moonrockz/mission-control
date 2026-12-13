///|
/// Follow only the consumer lock. Never inspect the publisher or discover
/// RDF exports by extension alone.
fn load_standards_graphs(root : FolderPath?, load : DictLoad) -> Inquiry[Unit] {
  guard root is Some(root) else { return Done(()) }
  let path = root.join([".mission-control", "standards.lock.json"])
  let label = ".mission-control/standards.lock.json"
  Look(path, kind => {
    if kind is Missing {
      return Done(())
    }
    guard kind is File else {
      load.problems.push("\{label}: expected a readable lock file")
      return Done(())
    }
    RealPath(path, answer => {
      match answer {
        Missing => return Done(())
        Resolved(real) if real.same_folder(path) => ()
        _ => {
          load.problems.push("\{label}: cannot verify the lock path")
          return Done(())
        }
      }
      ReadFileUpTo(path, ReadLimit::locked(@standards.max_lock_bytes), text => {
        guard text is Found(content) else {
          load.problems.push("\{label}: cannot read the lock")
          return Done(())
        }
        let lock = @standards.Lock(content) catch {
          e => {
            load.problems.push("\{label}: \{e}")
            return Done(())
          }
        }
        let specs : Array[DictGraphSpec] = []
        for node in lock.nodes {
          if !node.files.iter().any(file => file.entry.role is Vocabulary) {
            continue
          }
          let pin = node.pin
          let origin = pin.directory.text()
          let id = pin.id.text()
          specs.push({
            id: "urn:mc:dict:standards:\{id}:\{origin}",
            name: "\{id} from \{pin.origin()}",
            kind: DictionaryFolder,
            origin: Bundle,
            access: ReadOnly,
            origin_path: origin,
            folder: root.join([
              ".mission-control",
              "standards",
              pin.digest.text(),
            ]),
            container: Standards(node),
            containment_root: root,
            rel_folder: "",
          })
        }
        load_graph_specs(specs, 0, load)
      })
    })
  })
}

///|
/// A snapshot file must resolve to the exact path under the real root.
/// The dictionary does not follow links even into another installed bundle.
fn locked_vocabulary_files(
  spec : DictGraphSpec,
  node : @standards.LockedNode,
  problems : Array[String],
) -> Inquiry[Array[RdfFileToRead]] {
  let files : Array[RdfFileToRead] = []
  let terms = node.files
    .iter()
    .filter(f => f.entry.role is Vocabulary)
    .collect()
  fn next(i : Int32) -> Inquiry[Array[RdfFileToRead]] {
    if i == terms.length() {
      return Done(files)
    }
    let rel = terms[i].entry.path.text()
    let path = spec.folder.join(
      rel.split("/").map(part => part.to_owned()).collect(),
    )
    RealPath(path, answer => {
      if answer is Resolved(real) &&
        path.same_folder(real) &&
        spec.containment_root.contains(real) {
        files.push({ real, rel, })
      } else {
        problems.push(
          "\{spec.name}/\{rel}: missing vocabulary or unexpected path",
        )
      }
      next(i + 1)
    })
  }
  let path = spec.folder.join(["standards.json"])
  let invalid = () => {
    problems.push(
      "\{spec.name}/standards.json: missing manifest or differs from the standards lock",
    )
    Done(files)
  }
  RealPath(path, answer => {
    guard answer is Resolved(real) &&
      path.same_folder(real) &&
      spec.containment_root.contains(real) else {
      return invalid()
    }
    ReadFileUpTo(real, ReadLimit::locked(@standards.max_manifest_bytes), text => {
      guard text is Found(content) && node.matches_manifest(content) else {
        return invalid()
      }
      next(0)
    })
  })
}

///|
/// Verify the same text that the RDF parser receives.
fn verified_vocabulary(
  node : @standards.LockedNode,
  rel : String,
  text : String,
) -> Bool {
  let file = node.files.iter().find_first(f => f.entry.path.text() == rel)
  file is Some(f) &&
  f.entry.role is Vocabulary &&
  f.digest == @managed.Digest::of(@utf8.encode(text))
}

///|
/// An assertion can add a definition without declaring a new concept.
priv struct DictionaryDefinition {
  iri : String
  text : String
  language : String?
  graph : String
  shared : Bool
}

///|
/// Use a comment as a fallback only when there is no SKOS definition,
/// just as the dictionary projection does.
fn collect_definitions(
  dataset : @rdf.Dataset,
  spec : DictGraphSpec,
  out : Array[DictionaryDefinition],
) -> Unit {
  let explicit : Map[String, Unit] = Map([])
  let comments = []
  for quad in dataset.quads() {
    let defines = quad.predicate() == @rdf.Iri::skos_definition()
    guard (defines || quad.predicate() == @rdf.Iri::rdfs_comment()) &&
      quad.subject() is IriSubject(subject) &&
      quad.object() is LiteralObject(lit) &&
      !lit.lexical().is_empty() else {
      continue
    }
    let language = match lit {
      LangString(lang~, ..) => Some(lang.as_str())
      _ => None
    }
    let entry : DictionaryDefinition = {
      iri: subject.as_str(),
      text: lit.lexical(),
      language,
      graph: spec.name,
      shared: spec.container is Standards(_),
    }
    if defines {
      explicit[entry.iri] = ()
      out.push(entry)
    } else {
      comments.push(entry)
    }
  }
  for comment in comments {
    if !explicit.contains(comment.iri) {
      out.push(comment)
    }
  }
}

///|
/// Compare assertions across graphs. A different translation can coexist
/// with the shared definition. A mapping alone contributes no definition.
fn report_standards_conflicts(load : DictLoad) -> Unit {
  let shared : Map[String, Array[DictionaryDefinition]] = Map([])
  for term in load.definitions {
    if term.shared {
      match shared.get(term.iri) {
        Some(entries) => entries.push(term)
        None => shared[term.iri] = [term]
      }
    }
  }
  if shared.is_empty() {
    return
  }
  let reported : Map[(String, String, String), Unit] = Map([])
  for term in load.definitions {
    guard shared.get(term.iri) is Some(entries) else { continue }
    for prior in entries {
      if prior.graph == term.graph ||
        prior.text == term.text ||
        (
          prior.language is Some(_) &&
          term.language is Some(_) &&
          prior.language != term.language
        ) {
        continue
      }
      let key = (term.iri, prior.graph, term.graph)
      if !reported.contains(key) {
        reported[(term.iri, term.graph, prior.graph)] = ()
        reported[key] = ()
        load.problems.push(
          "conflicting definitions for <\{term.iri}> in \{prior.graph} and \{term.graph}",
        )
      }
    }
  }
}

///|
fn is_standards_graph_id(graph_id : String) -> Bool {
  graph_id.has_prefix("urn:mc:dict:standards:")
}

///|
fn concepts_explicitly_linked(
  a : @app.WireDictionaryConcept,
  b : @app.WireDictionaryConcept,
) -> Bool {
  a.exact_matches.contains(b.iri) ||
  b.exact_matches.contains(a.iri) ||
  a.different_from.contains(b.iri) ||
  b.different_from.contains(a.iri)
}

///|
/// Reports non-fatal same-label ambiguities between local dictionary concepts
/// and installed standards vocabulary concepts that have distinct IRIs and no
/// `skos:exactMatch` or `owl:differentFrom` statement linking them.
///
/// Never appends to `dictionary.problems`, so `dictionary show`, `add`, and
/// `format` remain usable and exit 0.
pub fn collect_dictionary_ambiguities(
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
) -> ReadOnlyArray[@app.WireDictionaryAmbiguity] {
  let by_label : Map[String, (String, Array[@app.WireDictionaryConcept])] = Map([],
  )
  for c in concepts {
    let trimmed = c.pref_label.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    let key = @casefold.casefold(trimmed)
    match by_label.get(key) {
      Some((_, list)) => list.push(c)
      None => by_label[key] = (trimmed, [c])
    }
  }
  let out : Array[@app.WireDictionaryAmbiguity] = []
  for entry in by_label {
    let (_, (display_label, group)) = entry
    let locals : Array[@app.WireDictionaryConcept] = []
    let standards : Array[@app.WireDictionaryConcept] = []
    for c in group {
      if c.origin == Local {
        locals.push(c)
      } else if is_standards_graph_id(c.graph_id) {
        standards.push(c)
      }
    }
    if locals.is_empty() || standards.is_empty() {
      continue
    }
    let unresolved : Array[@app.WireDictionaryAmbiguityEntry] = []
    let push_entry = (c : @app.WireDictionaryConcept) => {
      let item : @app.WireDictionaryAmbiguityEntry = {
        iri: c.iri,
        graph_id: c.graph_id,
        graph_name: c.graph_name,
        origin: c.origin,
      }
      if !unresolved.contains(item) {
        unresolved.push(item)
      }
    }
    for loc in locals {
      for std in standards {
        if loc.iri != std.iri && !concepts_explicitly_linked(loc, std) {
          push_entry(loc)
          push_entry(std)
        }
      }
    }
    if !unresolved.is_empty() {
      unresolved.sort_by((a, b) => {
        let g = code_point_compare(a.graph_id, b.graph_id)
        if g != 0 {
          g
        } else {
          code_point_compare(a.iri, b.iri)
        }
      })
      out.push({
        label: display_label,
        entries: ReadOnlyArray::from_array(unresolved),
      })
    }
  }
  out.sort_by((a, b) => {
    code_point_compare(@casefold.casefold(a.label), @casefold.casefold(b.label))
  })
  ReadOnlyArray::from_array(out)
}
