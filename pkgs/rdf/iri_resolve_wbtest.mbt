// Tests for RFC 3986 relative IRI resolution.

///|
test "RFC 3986 normal examples" {
  let base = Iri("http://a/b/c/d;p?q")
  let cases : Array[(String, String)] = [
    ("g:h", "g:h"),
    ("g", "http://a/b/c/g"),
    ("./g", "http://a/b/c/g"),
    ("g/", "http://a/b/c/g/"),
    ("/g", "http://a/g"),
    ("//g", "http://g"),
    ("?y", "http://a/b/c/d;p?y"),
    ("g?y", "http://a/b/c/g?y"),
    ("#s", "http://a/b/c/d;p?q#s"),
    ("g#s", "http://a/b/c/g#s"),
    ("g?y#s", "http://a/b/c/g?y#s"),
    (";x", "http://a/b/c/;x"),
    ("g;x", "http://a/b/c/g;x"),
    ("g;x?y#s", "http://a/b/c/g;x?y#s"),
    ("", "http://a/b/c/d;p?q"),
    (".", "http://a/b/c/"),
    ("./", "http://a/b/c/"),
    ("..", "http://a/b/"),
    ("../", "http://a/b/"),
    ("../g", "http://a/b/g"),
    ("../..", "http://a/"),
    ("../../", "http://a/"),
    ("../../g", "http://a/g"),
  ]
  @expect.expect_all(s => {
    for c in cases {
      s.expect(resolve_iri(base, c.0).as_str()).to_equal(c.1)
    }
  })
}

///|
test "RFC 3986 abnormal examples" {
  let base = Iri("http://a/b/c/d;p?q")
  let cases : Array[(String, String)] = [
    ("../../../g", "http://a/g"),
    ("../../../../g", "http://a/g"),
    ("/./g", "http://a/g"),
    ("/../g", "http://a/g"),
    ("g.", "http://a/b/c/g."),
    (".g", "http://a/b/c/.g"),
    ("g..", "http://a/b/c/g.."),
    ("..g", "http://a/b/c/..g"),
    ("./../g", "http://a/b/g"),
    ("./g/.", "http://a/b/c/g/"),
    ("g/./h", "http://a/b/c/g/h"),
    ("g/../h", "http://a/b/c/h"),
    ("g;x=1/./y", "http://a/b/c/g;x=1/y"),
    ("g;x=1/../y", "http://a/b/c/y"),
    ("g?y/./x", "http://a/b/c/g?y/./x"),
    ("g?y/../x", "http://a/b/c/g?y/../x"),
    ("g#s/./x", "http://a/b/c/g#s/./x"),
    ("g#s/../x", "http://a/b/c/g#s/../x"),
    ("http:g", "http:g"),
  ]
  @expect.expect_all(s => {
    for c in cases {
      s.expect(resolve_iri(base, c.0).as_str()).to_equal(c.1)
    }
  })
}

///|
test "fragment against a file base" {
  let base = Iri("https://example.org/terms.rdf")
  @expect.expect(resolve_iri(base, "#Loan").as_str()).to_equal(
    "https://example.org/terms.rdf#Loan",
  )
}

///|
test "is_absolute_iri detects a scheme" {
  @expect.expect_all(s => {
    s.expect(is_absolute_iri("http:g")).to_equal(true)
    s.expect(is_absolute_iri("g")).to_equal(false)
    s.expect(is_absolute_iri("./a:b")).to_equal(false)
    s.expect(is_absolute_iri("#x")).to_equal(false)
  })
}

///|
test "resolution against a base with an empty path" {
  let base = Iri("http://a")
  @expect.expect_all(s => {
    s.expect(resolve_iri(base, "g").as_str()).to_equal("http://a/g")
    s.expect(resolve_iri(base, "./g").as_str()).to_equal("http://a/g")
    s.expect(resolve_iri(base, "../g").as_str()).to_equal("http://a/g")
    s.expect(resolve_iri(base, "?y").as_str()).to_equal("http://a?y")
  })
}

///|
test "empty reference drops the base fragment" {
  let base = Iri("http://a/b?q#f")
  @expect.expect(resolve_iri(base, "").as_str()).to_equal("http://a/b?q")
}

///|
test "resolution keeps non-ASCII and non-BMP path segments" {
  let base = Iri("https://x/ä/😀/d")
  @expect.expect_all(s => {
    s.expect(resolve_iri(base, "g").as_str()).to_equal("https://x/ä/😀/g")
    s.expect(resolve_iri(base, "../g").as_str()).to_equal("https://x/ä/g")
  })
}
