// Property-based laws for the context of a JSON-LD document.

///|
/// The terms of one context, each as a member of a JSON object. Each term is
/// after the terms that it uses: as a prefix, as an alias, as a type, as a
/// reverse property, and as the prefix of a compact IRI term with and without
/// `@id`.
let context_terms : ReadOnlyArray[String] = [
  "\"base\": \"https://example.org/\"", "\"kind\": \"base:Kind\"", "\"rel\": \"base:knows\"",
  "\"name\": \"base:name\"", "\"alias\": \"name\"", "\"knows\": {\"@id\": \"rel\", \"@type\": \"kind\"}",
  "\"knownBy\": {\"@reverse\": \"rel\"}", "\"base:tag\": {\"@type\": \"@id\"}", "\"base:mark\": {\"@id\": \"https://example.org/mark\"}",
]

///|
/// A document that uses each term of `context_terms`, with the terms of its
/// context in the order of `terms`.
fn document_with_terms(terms : Array[String]) -> String {
  let context = terms.join(", ")
  let node =
    #|"@id": "https://example.org/s", "name": "N", "alias": "A", "knows": "x",
    #| "knownBy": {"@id": "https://example.org/o"},
    #| "base:tag": "https://example.org/t", "base:mark": "M"
  "{\"@context\": {\{context}}, \{node}}"
}

///|
/// The items in an order that `seed` gives.
fn[T] shuffled(items : ReadOnlyArray[T], seed : UInt32) -> Array[T] {
  let out = items.iter().collect()
  let mut state = seed
  for i = out.length() - 1; i > 0; i = i - 1 {
    state = state * 1664525U + 1013904223U
    out.swap(i, pick(state >> 8, i + 1))
  }
  out
}

///|
test "law: the order of the terms of a JSON-LD context does not change the dataset" {
  let expected = @rdf.parse_jsonld(
    document_with_terms(context_terms.iter().collect()),
  )
  // `name` and `alias` are one predicate with two objects.
  @expect.expect(expected.length()).to_equal(6)
  @expect.for_all(
    (seed : UInt32) => {
      let terms = shuffled(context_terms, seed)
      @expect.expect(@rdf.parse_jsonld(document_with_terms(terms))).to_equal(
        expected,
      )
    },
    count=120U,
    max_size=16U,
    seed=0x1493_0101UL,
  )
}
