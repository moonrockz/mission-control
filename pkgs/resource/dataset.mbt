// `to_dataset`: the RDF projection of a comment. The read path never uses it; it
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
/// The IRI of a node of a comment: the identifier of the comment with a fragment,
/// such as `urn:mc:comment:01jf2m…#body`.
fn node_iri(comment : Comment, fragment : String) -> @rdf.Iri {
  @rdf.Iri(comment.id.to_text() + "#" + fragment) catch {
    _ => abort("a comment identifier with a fragment is an IRI")
  }
}

///|
fn urn_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("an identifier URN is an IRI")
  }
}

///|
/// The statements of a comment, without its author and its time.
fn comment_quads(comment : Comment) -> Array[@rdf.Quad] {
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
  let subject = urn_iri(comment.id.to_text())
  add(subject, rdf_type, IriObject(vocabulary(oa, "Annotation")))
  let motivation = match comment.target {
    OnComment(_) => "replying"
    _ => "commenting"
  }
  add(
    subject,
    vocabulary(oa, "motivatedBy"),
    IriObject(vocabulary(oa, motivation)),
  )
  let body = node_iri(comment, "body")
  add(subject, vocabulary(oa, "hasBody"), IriObject(body))
  add(body, rdf_type, IriObject(vocabulary(oa, "TextualBody")))
  add(body, vocabulary(dc, "format"), plain("text/markdown"))
  add(body, vocabulary(rdf_namespace, "value"), plain(comment.body.to_text()))
  match comment.target {
    OnResource(resource) =>
      add(
        subject,
        vocabulary(oa, "hasTarget"),
        IriObject(urn_iri(resource.to_text())),
      )
    OnComment(parent) =>
      add(
        subject,
        vocabulary(oa, "hasTarget"),
        IriObject(urn_iri(parent.to_text())),
      )
    OnRange(source~, ..) | OnPreview(source~, ..) => {
      let target = node_iri(comment, "target")
      add(subject, vocabulary(oa, "hasTarget"), IriObject(target))
      add(target, rdf_type, IriObject(vocabulary(oa, "SpecificResource")))
      add(
        target,
        vocabulary(oa, "hasSource"),
        IriObject(urn_iri(source.to_text())),
      )
      let selectors = match comment.target {
        OnPreview(preview~, selectors~, ..) => {
          add(target, vocabulary(dcterms, "isPartOf"), IriObject(preview.item))
          add(
            target,
            vocabulary(dcterms, "identifier"),
            plain(preview.snapshot.as_str()),
          )
          add(
            target,
            vocabulary(dcterms, "source"),
            plain(preview.page.to_text()),
          )
          selectors
        }
        OnRange(selectors~, ..) => Some(selectors)
        _ => None
      }
      guard selectors is Some(selectors) else { return quads }
      let quote = selectors.quote()
      let first = node_iri(comment, "selector-1")
      add(target, vocabulary(oa, "hasSelector"), IriObject(first))
      add(first, rdf_type, IriObject(vocabulary(oa, "TextQuoteSelector")))
      add(first, vocabulary(oa, "exact"), plain(quote.exact()))
      add(first, vocabulary(oa, "prefix"), plain(quote.prefix()))
      add(first, vocabulary(oa, "suffix"), plain(quote.suffix()))
      if selectors.position() is Some(position) {
        let second = node_iri(comment, "selector-2")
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
/// The statements of the `comment` value of a comment event, with each node that has
/// no identifier in the JSON-LD form named by an IRI of the comment:
/// `<comment>#body`, `<comment>#target`, `<comment>#selector-1` and `<comment>#selector-2`.
///
/// It has no blank node, so the datasets of two comments can join without a
/// collision of labels.
pub fn comment_dataset(comment : Comment) -> @rdf.Dataset {
  @rdf.Dataset(comment_quads(comment))
}

///|
/// The RDF projection of a comment event: the statements of the comment
/// (`comment_dataset`), and `dcterms:creator` (the actor as an IRI) and
/// `dcterms:created` (an `xsd:dateTime`) from the envelope. A
/// `ThreadStateSet` event gives the empty dataset.
pub fn to_dataset(event : CommentEvent) -> @rdf.Dataset {
  match event {
    ThreadStateSet(_, ..) => @rdf.Dataset::empty()
    CommentAdded(envelope, comment) => {
      let quads = comment_quads(comment)
      let subject = @rdf.Subject::IriSubject(urn_iri(comment.id.to_text()))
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
