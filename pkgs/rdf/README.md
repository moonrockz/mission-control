# `moonrockz/rdf`

Pure, zero-I/O, four-target (`wasm`, `wasm-gc`, `js`, `native`) RDF 1.1 dataset, SKOS/SHACL domain projection, and Turtle / JSON-LD codecs for Mission Control.

## Formats

`parse_rdf` reads a document in one of the formats of `RdfFormat`. `RdfFormat::of_extension` and `RdfFormat::of_path` select the format from a file extension. The letter case of the extension does not matter. An unknown extension gives `None`.

| Format | Extension | Status |
| --- | --- | --- |
| Turtle | `.ttl` | Supported |
| TriG | `.trig` | Supported |
| N-Triples | `.nt` | Supported |
| N-Quads | `.nq` | Supported |
| JSON-LD | `.jsonld` | Goes to the existing reader (see below) |
| RDF/XML | `.rdf`, `.owl` | Not yet supported. `parse_rdf` refuses it with a parse error. |

The JSON-LD reader is the compact-form reader that was there before. It is not yet the full JSON-LD 1.1 reader.

## Use

```mbt nocheck
let dataset = @rdf.parse_rdf(
  text,
  Turtle,
  graph=@rdf.GraphName::DefaultGraph,
  base=@rdf.Iri("https://example.org/terms.ttl"),
) catch {
  e => fail("line \{e.line()}: \{e.message()}")
}
```

- `graph` is the target graph. Triples that the document does not put into a named graph go into this graph.
- `base` is the base IRI for relative references. A document can set its own base. If a relative reference has no base, the reader raises a parse error.
- `contexts` gives the JSON-LD context documents. The readers never do I/O.
- A parse error is an `RdfParseError`. Its `line()` is the line number of the error, counted from 1.
- The Turtle family readers accept RDF 1.1 syntax only. They refuse RDF 1.2 syntax.
- A TriG or N-Quads graph name can be a blank node. The dataset keeps it as `GraphName::BlankGraph`.

## Specifications and conformance

Each reader follows the W3C Recommendation of its format:

| Format | Specification |
| --- | --- |
| Data model, literals, datasets | RDF 1.1 Concepts and Abstract Syntax |
| N-Triples | RDF 1.1 N-Triples |
| N-Quads | RDF 1.1 N-Quads |
| Turtle | RDF 1.1 Turtle |
| TriG | RDF 1.1 TriG |
| IRIs and relative references | RFC 3987, RFC 3986 section 5 |
| Language tags | BCP 47 |

The package `tests/rdf-conformance` runs this implementation against test files that are copied from the W3C `rdf-tests` repository, at commit `5d724d7c47aa213e62d396e914093b80c734fb34` (folders `rdf/rdf11/rdf-n-triples`, `rdf-n-quads`, `rdf-turtle` and `rdf-trig`). The file `tests/rdf-conformance/w3c/LOCK.toml` records the commit and the license. The results of the last run:

| Test files | Passed | Failed | Excluded |
| --- | --- | --- | --- |
| `rdf-n-triples` | 70 | 0 | 0 |
| `rdf-n-quads` | 87 | 0 | 0 |
| `rdf-turtle` | 313 | 0 | 0 |
| `rdf-trig` | 357 | 0 | 0 |

These are results of this implementation against those copied files. They are not a claim of conformance that the W3C has checked. The W3C does not certify this implementation. The tests of the RDF/XML and JSON-LD readers are not part of these results.

## Tests

- `tests/rdf-laws` has the property laws. Two of them check the Turtle family readers: the output of `serialize_turtle` gives an isomorphic dataset when it is read as Turtle or as TriG, and N-Triples lines give the same dataset in all four formats.
- `tests/rdf-acceptance` has the Gherkin scenarios for format selection and for the Turtle family readers.
- `tests/rdf-conformance` has the conformance suites.
