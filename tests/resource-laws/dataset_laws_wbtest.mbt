///|
fn iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("a valid test IRI")
  }
}

///|
let oa : String = "http://www.w3.org/ns/oa#"

///|
fn jsonld_dataset(
  envelope : @resource.Envelope,
  comment : @resource.Comment,
) -> @rdf.Dataset raise {
  guard @resource.comment_json(comment) is Object(fields) else {
    fail("expected a Web Annotation object")
  }
  fields["creator"] = Json::string(envelope.by().to_text())
  fields["created"] = Json::string(envelope.at().to_text())
  let parsed = @rdf.parse_jsonld_full(
    Json::object(fields).stringify(),
    DefaultGraph,
    None,
    @rdf.ContextDocuments::empty(),
    expand_context=@resource.web_annotation_context,
  )
  // The JSON-LD context makes the body, range target, and selectors blank
  // nodes. Identify them by the relationships and types in the parsed RDF.
  let fragments : Map[@rdf.BlankNodeId, String] = Map([])
  for quad in parsed.quads() {
    if quad.object() is BlankObject(blank) {
      match quad.predicate().as_str() {
        "http://www.w3.org/ns/oa#hasBody" => fragments[blank] = "body"
        "http://www.w3.org/ns/oa#hasTarget" => fragments[blank] = "target"
        _ => ()
      }
    }
    if quad.subject() is BlankSubject(blank) &&
      quad.predicate() == @rdf.Iri::rdf_type() &&
      quad.object() is IriObject(kind) {
      match kind.as_str() {
        "http://www.w3.org/ns/oa#TextQuoteSelector" =>
          fragments[blank] = "selector-1"
        "http://www.w3.org/ns/oa#TextPositionSelector" =>
          fragments[blank] = "selector-2"
        _ => ()
      }
    }
  }
  let rename = (blank : @rdf.BlankNodeId) => {
    let fragment = fragments.get(blank).unwrap_or("unexpected-node")
    iri(comment.id().to_text() + "#" + fragment)
  }
  @rdf.Dataset(
    parsed
    .quads()
    .iter()
    .map(quad => {
      let subject : @rdf.Subject = match quad.subject() {
        BlankSubject(blank) => IriSubject(rename(blank))
        other => other
      }
      let object : @rdf.ObjectTerm = match quad.object() {
        BlankObject(blank) => IriObject(rename(blank))
        other => other
      }
      @rdf.Quad(
        subject~,
        predicate=quad.predicate(),
        object~,
        graph=quad.graph(),
      )
    })
    .collect(),
  )
}

///|
fn check_projection(
  event : @resource.CommentEvent,
  selectors? : @text.RangeSelectors,
) -> Unit raise {
  guard event is CommentAdded(envelope, comment) else {
    fail("expected a comment event")
  }
  let projected = @resource.to_dataset(event)
  let expected = jsonld_dataset(envelope, comment)
  let creator = iri("http://purl.org/dc/terms/creator")
  let subjects = projected.quads()
  let comment_subject : @rdf.Subject = IriSubject(iri(comment.id().to_text()))
  let actor : @rdf.ObjectTerm = IriObject(iri(envelope.by().to_text()))
  @expect.expect_all(s => {
    s.expect(projected).to_equal(expected)
    s
    .expect(
      subjects.any(quad => {
        quad.subject() is BlankSubject(_) || quad.object() is BlankObject(_)
      }),
    )
    .to_equal(false)
    s
    .expect(
      subjects
      .iter()
      .filter(quad => quad.predicate() == creator)
      .map(quad => (quad.subject(), quad.object()))
      .collect(),
    )
    .to_equal([(comment_subject, actor)])
    if selectors is Some(selectors) {
      let target : @rdf.Subject = IriSubject(
        iri(comment.id().to_text() + "#target"),
      )
      let kind : @rdf.ObjectTerm = IriObject(iri(oa + "SpecificResource"))
      s
      .expect(
        subjects.contains(
          @rdf.Quad(subject=target, predicate=@rdf.Iri::rdf_type(), object=kind),
        ),
      )
      .to_equal(true)
      let quote : @rdf.Subject = IriSubject(
        iri(comment.id().to_text() + "#selector-1"),
      )
      for
        (name, value) in [
          ("prefix", selectors.quote().prefix()),
          ("suffix", selectors.quote().suffix()),
        ] {
        s
        .expect(
          subjects.contains(
            @rdf.Quad(
              subject=quote,
              predicate=iri(oa + name),
              object=LiteralObject(Plain(value)),
            ),
          ),
        )
        .to_equal(true)
      }
    }
  })
}

///|
test "law: comment projection matches JSON-LD and represents the actor as an IRI" {
  @expect.for_all(
    (seed : (UInt32, UInt32)) => {
      let resource = resource_id(seed.0, 0)
      let quote = "🚀 heading \{seed.1}"
      let variants : ReadOnlyArray[(String, String)] = [
        ("", ""),
        ("", " following"),
        ("preceding ", ""),
        ("preceding ", " following"),
      ]
      for i, (prefix, suffix) in variants {
        let document = @text.document_text(prefix + quote + suffix)
        let start = prefix.length()
        let selected = @text.select(
          document,
          range(start, start + quote.iter().count()),
        )
        let selectors = if (i + pick(seed.1, 2)) % 2 == 0 {
          selected
        } else {
          @text.RangeSelectors(quote=selected.quote())
        }
        check_projection(
          comment_event(seed.0, i, OnRange(source=resource, selectors~)),
          selectors~,
        )
      }
      check_projection(comment_event(seed.0, 4, OnResource(resource)))
      check_projection(
        comment_event(seed.0, 5, OnComment(comment_id(seed.0, 4))),
      )
      let state = @resource.CommentEvent::ThreadStateSet(
        envelope(seed.0, 6),
        thread=comment_id(seed.0, 4),
        state=Resolved,
      )
      @expect.expect(@resource.to_dataset(state)).to_equal(
        @rdf.Dataset::empty(),
      )
    },
    seed=0xa226_0010UL,
    count=32U,
    max_size=32U,
  )
}
