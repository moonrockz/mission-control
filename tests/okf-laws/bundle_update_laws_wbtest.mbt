///|
/// A pair of bundle cases to test incremental updates across arbitrary edits,
/// additions, and removals.
#derive(Debug)
priv struct BundleUpdatePair {
  prior : BundleCase
  next : BundleCase
}

///|
impl @quickcheck.Arbitrary for BundleUpdatePair with fn arbitrary(size, state) {
  let prior : BundleCase = @quickcheck.Arbitrary::arbitrary(size, state)
  let next : BundleCase = @quickcheck.Arbitrary::arbitrary(size, state)
  { prior, next, }
}

///|
impl @shrink.Shrink for BundleUpdatePair with fn shrink(self) {
  @shrink.Shrink::shrink((self.prior, self.next)).map(p => {
    prior: p.0,
    next: p.1,
  })
}

///|
test "law: Bundle::update equals load_bundle and parses only changed or added docs" {
  @expect.for_all(
    (pair : BundleUpdatePair) => {
      let prior_set = pair.prior.set()
      let next_set = pair.next.set()
      let prior_bundle = @okf.load_bundle(prior_set)
      let parsed : Array[@okf.StorePath] = []
      let updated = prior_bundle.update(next_set, on_parse=path => {
        parsed.push(path)
      })
      let fresh = @okf.load_bundle(next_set)
      let prior_texts : Map[@okf.StorePath, String] = Map([])
      for doc in prior_bundle.documents() {
        prior_texts[doc.store_path()] = doc.text()
      }
      let expected_parsed : Array[@okf.StorePath] = []
      for doc in fresh.documents() {
        match prior_texts.get(doc.store_path()) {
          Some(text) if text == doc.text() => ()
          _ => expected_parsed.push(doc.store_path())
        }
      }
      @expect.expect_all(s => {
        s.expect(updated, label="updated equals load_bundle").to_equal(fresh)
        s
        .expect(parsed, label="only changed or added docs parsed")
        .to_equal(expected_parsed)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=2042,
  )
}
