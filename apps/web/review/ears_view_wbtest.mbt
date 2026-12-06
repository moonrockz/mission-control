// Whitebox tests for EARS specification analysis and structured sheet rendering.

///|
test "analyze_requirement_text parses multi-sentence EventDriven and Ubiquitous EARS requirements in order" {
  let text = "WHEN the library resolves a link, the library SHALL remove the fragment and query. The default base SHALL be the directory of the file."
  let (sentences, dominant) = analyze_requirement_text(text)
  assert_eq(sentences.length(), 2)
  assert_eq(dominant, Some(@ears.Pattern::EventDriven))
  match sentences[0] {
    ParsedEars(req) => {
      assert_eq(req.pattern(), @ears.Pattern::EventDriven)
      assert_false(req.modal().negated)
    }
    LexicalFallback(_) => abort("expected parsed EARS sentence 0")
  }
  match sentences[1] {
    ParsedEars(req) => assert_eq(req.pattern(), @ears.Pattern::Ubiquitous)
    LexicalFallback(_) => abort("expected parsed EARS sentence 1")
  }
}

///|
test "analyze_requirement_text handles negated modals and custom-lexicon lexical fallback without dropping sentences" {
  let text = "WHEN a bundle declares `okf_version` 0.3 or later, the library SHALL NOT apply the bundle-root fallback."
  let (sentences, dominant) = analyze_requirement_text(text)
  assert_eq(sentences.length(), 1)
  assert_eq(dominant, Some(@ears.Pattern::EventDriven))
  match sentences[0] {
    ParsedEars(req) => assert_true(req.modal().negated)
    LexicalFallback(_) => abort("expected parsed EARS sentence")
  }

  // Custom bare system noun not in default openspec_dialect falls back cleanly.
  let bare = "Text comparison SHALL normalize line endings before diffing."
  let (bare_sentences, bare_dom) = analyze_requirement_text(bare)
  assert_eq(bare_sentences.length(), 1)
  assert_eq(bare_dom, Some(@ears.Pattern::Ubiquitous))
}

///|
test "analyze_requirement_text distinguishes StateDriven, OptionalFeature, UnwantedBehaviour, and Complex" {
  let (_, state_pat) = analyze_requirement_text(
    "WHILE the server is stopping, the server SHALL reject new sessions.",
  )
  assert_eq(state_pat, Some(@ears.Pattern::StateDriven))

  let (_, opt_pat) = analyze_requirement_text(
    "WHERE a knowledge base mount is configured, the server SHALL expose its documents.",
  )
  assert_eq(opt_pat, Some(@ears.Pattern::OptionalFeature))

  let (_, unw_pat) = analyze_requirement_text(
    "IF the token has expired, THEN the server SHALL return HTTP 403.",
  )
  assert_eq(unw_pat, Some(@ears.Pattern::UnwantedBehaviour))

  let (_, cplx_pat) = analyze_requirement_text(
    "WHILE the drawer is paused, WHEN a diagnostic arrives, the UI SHALL buffer it.",
  )
  assert_eq(cplx_pat, Some(@ears.Pattern::Complex))
}
