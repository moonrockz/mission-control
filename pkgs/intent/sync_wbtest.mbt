// Focused unit tests for `pkgs/intent` sync domain types, smart constructors,
// semantic vs exact-byte digests, OKF frontmatter preservation, and the open
// `IntentSyncAdapter` trait.

///|
test "AdapterId::superpowers equals parsed AdapterId" {
  let built = AdapterId::superpowers()
  let parsed = AdapterId("superpowers")
  @expect.expect_all(s => {
    s.expect(built).to_equal(parsed)
    s.expect(built.as_str()).to_equal("superpowers")
  })
}

///|
test "SemanticFingerprint and ExactByteDigest smart constructors validate format boundaries" {
  let valid_sfp = SemanticFingerprint("fnv1a64:0123456789abcdef")
  let valid_ebd = ExactByteDigest("fnv1a64:0123456789abcdef:42")
  let valid_dd = DraftDigest("fnv1a64:0123456789abcdef:0")
  @expect.expect_all(s => {
    s.expect(valid_sfp.as_str()).to_equal("fnv1a64:0123456789abcdef")
    s.expect(valid_ebd.byte_length()).to_equal(42)
    s.expect(valid_dd.as_str()).to_equal("fnv1a64:0123456789abcdef:0")
  })
  let bad_sfp : Result[SemanticFingerprint, SyncDigestError] = Ok(
    SemanticFingerprint("fnv1a64:0123456789ABCDEF"),
  ) catch {
    err => Err(err)
  }
  let bad_ebd_len : Result[ExactByteDigest, SyncDigestError] = Ok(
    ExactByteDigest("fnv1a64:0123456789abcdef:01"),
  ) catch {
    err => Err(err)
  }
  let bad_dd_missing : Result[DraftDigest, SyncDigestError] = Ok(
    DraftDigest("fnv1a64:0123456789abcdef"),
  ) catch {
    err => Err(err)
  }
  @expect.expect_all(s => {
    s
    .expect(bad_sfp is Err(InvalidSemanticFingerprint(rule=InvalidHex, ..)))
    .to_equal(true)
    s
    .expect(bad_ebd_len is Err(InvalidExactByteDigest(rule=InvalidLength, ..)))
    .to_equal(true)
    s
    .expect(bad_dd_missing is Err(InvalidDraftDigest(rule=MissingLength, ..)))
    .to_equal(true)
  })
}

///|
test "PortableIntentUri builds, parses, and extracts from Markdown" {
  let uri = PortableIntentUri::build(
    product_urn=ProductUrn("urn:mc:product:billing"),
    intent_id=IntentKey("billing-alerts"),
    path=DocumentPath("kb/billing/alerts.md"),
  )
  let reparsed = PortableIntentUri(uri.as_str())
  let unencoded = PortableIntentUri(
    "mc-intent:urn:mc:product:billing/billing-alerts?path=kb/billing/alerts.md",
  )
  let md = "See [Billing Alerts](\{uri.as_str()}) for product scope."
  let found = extract_portable_intent_uris(md)
  @expect.expect_all(s => {
    s.expect(reparsed).to_equal(uri)
    s.expect(unencoded).to_equal(uri)
    s.expect(uri.product_urn().as_str()).to_equal("urn:mc:product:billing")
    s.expect(uri.intent_id().as_str()).to_equal("billing-alerts")
    s.expect(uri.path().as_str()).to_equal("kb/billing/alerts.md")
    s.expect(found).to_equal([uri])
  })
  let traversal : Result[PortableIntentUri, PortableIntentUriError] = Ok(
    PortableIntentUri(
      "mc-intent:urn:mc:product:billing/billing-alerts?path=..%2Fsecret.md",
    ),
  ) catch {
    err => Err(err)
  }
  @expect.expect(
    traversal is Err(InvalidPortableIntentUri(rule=InvalidDocumentPath, ..)),
  ).to_equal(true)
}

///|
test "x-intent-sync frontmatter upsert preserves comments and unknown x-* keys" {
  let doc =
    #|---
    #|# Product intent for threshold alerts
    #|type: Product Intent
    #|id: billing-alerts
    #|status: Ready
    #|x-owner-team: billing-platform
    #|---
    #|# Billing Alerts
    #|
    #|## Purpose
    #|Notify operators when spend exceeds a threshold.
  let link = SyncLink(
    product_urn=ProductUrn("urn:mc:product:billing"),
    intent_id=IntentKey("billing-alerts"),
    product_path=DocumentPath("kb/billing/alerts.md"),
    framework=AdapterId::openspec(),
    target_workspace=WorkspaceKey("billing-service"),
    origin_path=DocumentPath("openspec/changes/add-billing-alerts"),
    product_fingerprint=SemanticFingerprint::of_product_document(doc),
    framework_fingerprint=SemanticFingerprint::of_text("framework"),
  )
  let updated = upsert_intent_sync_frontmatter(doc, link)
  let parsed = parse_intent_sync_frontmatter(
    DocumentPath("kb/billing/alerts.md"),
    updated,
  )
  @expect.expect_all(s => {
    s
    .expect(updated.contains("# Product intent for threshold alerts"))
    .to_equal(true)
    s.expect(updated.contains("x-owner-team: billing-platform")).to_equal(true)
    s.expect(parsed).to_equal(Some(link))
    s
    .expect(SemanticFingerprint::of_product_document(updated))
    .to_equal(SemanticFingerprint::of_product_document(doc))
    s
    .expect(ExactByteDigest::of_utf8(updated) != ExactByteDigest::of_utf8(doc))
    .to_equal(true)
  })
}

///|
test "FnIntentSyncAdapter registers a custom adapter through open trait" {
  let custom_id = AdapterId("custom-sdd")
  let custom_key = IntentKey("custom-item")
  let custom = FnIntentSyncAdapter(
    id=custom_id,
    adopt=input => {
      let product_path = DocumentPath(
        "\{input.bundle_path().as_str()}/custom.md",
      ) catch {
        _ => raise InvalidPath(input=input.bundle_path().as_str(), reason="bad")
      }
      let link = SyncLink(
        product_urn=input.product_urn(),
        intent_id=custom_key,
        product_path~,
        framework=custom_id,
        target_workspace=input.target_workspace(),
        origin_path=input.origin_path(),
        product_fingerprint=SemanticFingerprint::of_text("prod"),
        framework_fingerprint=SemanticFingerprint::of_framework_files(
          input.framework_files()[:],
        ),
      )
      AdoptPlan(link~, writes=[], expected_tokens=[])
    },
    materialize=input => {
      guard input.product_doc().status() is Ready else {
        raise NotReady(reason="Draft cannot materialize")
      }
      let origin_path = DocumentPath("custom/\{input.slug()}") catch {
        _ => raise InvalidPath(input=input.slug(), reason="bad")
      }
      let link = SyncLink(
        product_urn=input.product_doc().product_urn(),
        intent_id=input.product_doc().intent_id(),
        product_path=input.product_doc().path(),
        framework=custom_id,
        target_workspace=input.target_workspace(),
        origin_path~,
        product_fingerprint=input.product_doc().semantic_fingerprint(),
        framework_fingerprint=SemanticFingerprint::of_text("fw"),
      )
      MaterializePlan(link~, writes=[], expected_tokens=[])
    },
    reconcile=input => {
      ReconcileDraft(
        link=input.link(),
        drift=InSync,
        current_product_fingerprint=input
          .product_doc()
          .map(d => d.semantic_fingerprint()),
        current_framework_fingerprint=Some(
          SemanticFingerprint::of_framework_files(input.framework_files()[:]),
        ),
        approval_required=false,
      )
    },
  )
  let as_trait : &IntentSyncAdapter = custom as &IntentSyncAdapter
  @expect.expect(as_trait.adapter_id().as_str()).to_equal("custom-sdd")
}
