// `to_dataset`: the RDF projection of a note. The read path never uses it; it
// is a view of the typed value.

///|
fn vocabulary(space : String, name : String) -> @rdf.Iri {
  @rdf.Iri(space + name) catch {
    _ => abort("a vocabulary term is an IRI")
  }
}

///|
let oa : String = "http://www.w3.org/ns/oa#"

///|
let dc : String = "http://purl.org/dc/elements/1.1/"

///|
let dcterms : String = "http://purl.org/dc/terms/"

///|
let rdf_namespace : String = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

///|
let xsd : String = "http://www.w3.org/2001/XMLSchema#"

///|
/// The IRI of a node of a note: the identifier of the note with a fragment,
/// such as `urn:mc:note:01jf2m…#body`.
fn node_iri(note : Note, fragment : String) -> @rdf.Iri {
  @rdf.Iri(note.id.to_text() + "#" + fragment) catch {
    _ => abort("a note identifier with a fragment is an IRI")
  }
}

///|
fn urn_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("an identifier URN is an IRI")
  }
}

///|
/// The statements of a note, without its author and its time.
fn note_quads(note : Note) -> Array[@rdf.Quad] {
  let quads : Array[@rdf.Quad] = []
  let add = (subject : @rdf.Iri, predicate : @rdf.Iri, object : @rdf.ObjectTerm) => {
    quads.push(@rdf.Quad(subject=IriSubject(subject), predicate~, object~))
  }
  let plain = (text : String) => @rdf.ObjectTerm::LiteralObject(Plain(text))
  let integer = (value : Int32) => {
    @rdf.ObjectTerm::LiteralObject(
      Typed(
        value=value.to_string(),
        datatype=vocabulary(xsd, "nonNegativeInteger"),
      ),
    )
  }
  let rdf_type = @rdf.Iri::rdf_type()
  let subject = urn_iri(note.id.to_text())
  add(subject, rdf_type, IriObject(vocabulary(oa, "Annotation")))
  let motivation = match note.target {
    OnNote(_) => "replying"
    _ => "commenting"
  }
  add(
    subject,
    vocabulary(oa, "motivatedBy"),
    IriObject(vocabulary(oa, motivation)),
  )
  let body = node_iri(note, "body")
  add(subject, vocabulary(oa, "hasBody"), IriObject(body))
  add(body, rdf_type, IriObject(vocabulary(oa, "TextualBody")))
  add(body, vocabulary(dc, "format"), plain("text/markdown"))
  add(body, vocabulary(rdf_namespace, "value"), plain(note.body.to_text()))
  match note.target {
    OnResource(resource) =>
      add(
        subject,
        vocabulary(oa, "hasTarget"),
        IriObject(urn_iri(resource.to_text())),
      )
    OnNote(parent) =>
      add(
        subject,
        vocabulary(oa, "hasTarget"),
        IriObject(urn_iri(parent.to_text())),
      )
    OnRange(source~, selectors~) => {
      let target = node_iri(note, "target")
      add(subject, vocabulary(oa, "hasTarget"), IriObject(target))
      add(target, rdf_type, IriObject(vocabulary(oa, "SpecificResource")))
      add(
        target,
        vocabulary(oa, "hasSource"),
        IriObject(urn_iri(source.to_text())),
      )
      let quote = selectors.quote()
      let first = node_iri(note, "selector-1")
      add(target, vocabulary(oa, "hasSelector"), IriObject(first))
      add(first, rdf_type, IriObject(vocabulary(oa, "TextQuoteSelector")))
      add(first, vocabulary(oa, "exact"), plain(quote.exact()))
      add(first, vocabulary(oa, "prefix"), plain(quote.prefix()))
      add(first, vocabulary(oa, "suffix"), plain(quote.suffix()))
      if selectors.position() is Some(position) {
        let second = node_iri(note, "selector-2")
        add(target, vocabulary(oa, "hasSelector"), IriObject(second))
        add(second, rdf_type, IriObject(vocabulary(oa, "TextPositionSelector")))
        add(second, vocabulary(oa, "start"), integer(position.start()))
        add(second, vocabulary(oa, "end"), integer(position.end()))
      }
    }
  }
  quads
}

///|
/// The statements of the `note` value of a note event, with each node that has
/// no identifier in the JSON-LD form named by an IRI of the note:
/// `<note>#body`, `<note>#target`, `<note>#selector-1` and `<note>#selector-2`.
///
/// It has no blank node, so the datasets of two notes can join without a
/// collision of labels.
pub fn note_dataset(note : Note) -> @rdf.Dataset {
  @rdf.Dataset(note_quads(note))
}

///|
/// The RDF projection of a note event: the statements of the note
/// (`note_dataset`), and `dcterms:creator` (the actor as an IRI) and
/// `dcterms:created` (an `xsd:dateTime`) from the envelope. A
/// `ThreadStateSet` event gives the empty dataset.
pub fn to_dataset(event : NoteEvent) -> @rdf.Dataset {
  match event {
    ThreadStateSet(_, ..) => @rdf.Dataset::empty()
    NoteAdded(envelope, note) => {
      let quads = note_quads(note)
      let subject = @rdf.Subject::IriSubject(urn_iri(note.id.to_text()))
      quads.push(
        @rdf.Quad(
          subject~,
          predicate=vocabulary(dcterms, "creator"),
          object=IriObject(envelope.by.iri()),
        ),
      )
      quads.push(
        @rdf.Quad(
          subject~,
          predicate=vocabulary(dcterms, "created"),
          object=LiteralObject(
            Typed(
              value=envelope.at.to_text(),
              datatype=vocabulary(xsd, "dateTime"),
            ),
          ),
        ),
      )
      @rdf.Dataset(quads)
    }
  }
}
