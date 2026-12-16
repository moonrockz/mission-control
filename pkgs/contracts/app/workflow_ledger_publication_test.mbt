// Smart-constructor and JSON round-trip tests for workflow ledger publication
// wire contracts (`pkgs/contracts/app/workflow_ledger_publication.mbt`).

///|
test "WireJournalBranchName enforces Git journal rules and blocks reserved branches case-insensitively" {
  let valid = @app.WireJournalBranchName("workflow-ledger")
  let consolidated = @app.WireJournalBranchName("__mission-control__")
  let leading_underscore = @app.WireJournalBranchName("_mc_internal-1")
  let upper = @app.WireJournalBranchName("Team_Ledger-2")
  let max_valid = @app.WireJournalBranchName("a".repeat(128))
  let invalid_inputs = [
    "",
    "factory-ledger",
    "Factory-Ledger",
    "FACTORY-LEDGER",
    "main",
    "Main",
    "MAIN",
    "master",
    "HEAD",
    "head",
    "develop",
    "trunk",
    "1-starts-digit",
    "-starts-dash",
    "has/slash",
    "has space",
    "a".repeat(129),
  ]
  @expect.expect_all(s => {
    s.expect(valid.to_string()).to_equal("workflow-ledger")
    s.expect(@app.WireJournalBranchName::default_branch()).to_equal(valid)
    s.expect(consolidated.to_string()).to_equal("__mission-control__")
    s
    .expect(@app.WireJournalBranchName::default_state_store_branch())
    .to_equal(consolidated)
    s.expect(leading_underscore.to_string()).to_equal("_mc_internal-1")
    s.expect(upper.to_string()).to_equal("Team_Ledger-2")
    s.expect(max_valid.to_string().length()).to_equal(128)
    for raw in invalid_inputs {
      let parsed : @app.WireJournalBranchName? = Some(
        @app.WireJournalBranchName(raw),
      ) catch {
        _ => None
      }
      s.expect(parsed is None).to_be_true()
    }
  })
}

///|
test "WireExportId enforces non-empty alphanumeric-start and 96-character limit" {
  let min_ok = @app.WireExportId("a")
  let max_ok = @app.WireExportId("e" + "1".repeat(95))
  let sample = @app.WireExportId("exp:abc_123.v1")
  let bad_inputs = [
    "",
    "-leading-dash",
    ".leading-dot",
    "_leading-underscore",
    "has space",
    "has/slash",
    "has@at",
    "e" + "1".repeat(96),
  ]
  @expect.expect_all(s => {
    s.expect(min_ok.to_string()).to_equal("a")
    s.expect(max_ok.to_string().length()).to_equal(96)
    s.expect(sample.to_string()).to_equal("exp:abc_123.v1")
    for raw in bad_inputs {
      let parsed : @app.WireExportId? = Some(@app.WireExportId(raw)) catch {
        _ => None
      }
      s.expect(parsed is None).to_be_true()
    }
  })
}

///|
test "WirePreviewDigest and WireGitCommitId enforce exact hex formats" {
  let hex64 = "0123456789abcdef".repeat(4)
  let hex40 = "0123456789abcdef".repeat(2) + "01234567"
  let digest = @app.WirePreviewDigest("sha256:" + hex64)
  let sha1 = @app.WireGitCommitId(hex40)
  let sha256 = @app.WireGitCommitId(hex64)
  @expect.expect_all(s => {
    s.expect(digest.to_string()).to_equal("sha256:" + hex64)
    s.expect(sha1.to_string()).to_equal(hex40)
    s.expect(sha256.to_string()).to_equal(hex64)
    for
      bad in [
        "",
        "fnv1a64:0123456789abcdef:4",
        "sha256:short",
        "sha256:" + "A".repeat(64),
      ] {
      let parsed : @app.WirePreviewDigest? = Some(@app.WirePreviewDigest(bad)) catch {
        _ => None
      }
      s.expect(parsed is None).to_be_true()
    }
    for bad_oid in ["", "abc", "0".repeat(39), "0".repeat(41), "A".repeat(40)] {
      let parsed : @app.WireGitCommitId? = Some(@app.WireGitCommitId(bad_oid)) catch {
        _ => None
      }
      s.expect(parsed is None).to_be_true()
    }
  })
}

///|
test "WireSyncAttempts enforces 1..16 bounds and non-empty selection wrappers reject empty lists" {
  let empty_disc : @app.WireNonEmptyDiscoveryIds? = Some(
    @app.WireNonEmptyDiscoveryIds([]),
  ) catch {
    _ => None
  }
  let empty_facts : @app.WireNonEmptyFactIds? = Some(
    @app.WireNonEmptyFactIds([]),
  ) catch {
    _ => None
  }
  @expect.expect_all(s => {
    s.expect(@app.WireSyncAttempts::default_attempts().to_int()).to_equal(3)
    s.expect(@app.WireSyncAttempts(1).to_int()).to_equal(1)
    s.expect(@app.WireSyncAttempts(16).to_int()).to_equal(16)
    for bad in [0, -1, 17] {
      let parsed : @app.WireSyncAttempts? = Some(@app.WireSyncAttempts(bad)) catch {
        _ => None
      }
      s.expect(parsed is None).to_be_true()
    }
    s.expect(empty_disc is None).to_be_true()
    s.expect(empty_facts is None).to_be_true()
  })
}

///|
test "publication unions use constructor-wrapper JSON and round-trip cleanly" {
  let d1 = @app.WireDiscoveryId("offline-search")
  let f1 = @app.WireFactId("disc-1")
  let exp1 = @app.WireExportId("exp-abc123")
  let cid = @app.WireGitCommitId("a".repeat(40))
  let selections : Array[@app.WirePublicationSelection] = [
    AllEligible,
    LinksOnly,
    Discoveries(discovery_ids=@app.WireNonEmptyDiscoveryIds([d1])),
    Facts(fact_ids=@app.WireNonEmptyFactIds([f1])),
  ]
  let states : Array[@app.WireExportReceiptState] = [
    Queued,
    Published(commit_id=Some(cid), tail_version=2L, tail_digest="d".repeat(64)),
    Conflicted(reason="incompatible disposition"),
  ]
  let conflicts : Array[@app.WirePublicationConflictReason] = [
    Incompatible,
    Capacity,
    Identity(key="exp:disc-1"),
    Dependency(export_id=exp1),
  ]
  let journal_states : Array[@app.WireJournalConfigState] = [
    Disabled,
    Configured(branch=@app.WireJournalBranchName::default_branch()),
  ]
  let adapter_states : Array[@app.WireJournalAdapterState] = [
    Available,
    Unavailable(reason="wasm target has no Git host"),
  ]
  let bad_receipt_zero_ver : Result[@app.WireExportReceiptState, Error] = Ok(
    @json.from_json(
      Json::object({
        "Published": Json::object({
          "tail_version": Json::number(0.0),
          "tail_digest": Json::string("d".repeat(64)),
        }),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  let bad_receipt_empty_digest : Result[@app.WireExportReceiptState, Error] = Ok(
    @json.from_json(
      Json::object({
        "Published": Json::object({
          "tail_version": Json::number(1.0),
          "tail_digest": Json::string("   "),
        }),
      }),
    ),
  ) catch {
    err => Err(err)
  }
  @expect.expect_all(s => {
    for sel in selections {
      let j = sel.to_json()
      s.expect(j.stringify().contains("\"kind\"")).to_be_false()
      s.expect(j.stringify().contains("\"type\"")).to_be_false()
      let decoded : @app.WirePublicationSelection = @json.from_json(j)
      s.expect(decoded).to_equal(sel)
    }
    for st in states {
      let j = st.to_json()
      let decoded : @app.WireExportReceiptState = @json.from_json(j)
      s.expect(decoded).to_equal(st)
    }
    for c in conflicts {
      let j = c.to_json()
      let decoded : @app.WirePublicationConflictReason = @json.from_json(j)
      s.expect(decoded).to_equal(c)
    }
    for js in journal_states {
      let j = js.to_json()
      let decoded : @app.WireJournalConfigState = @json.from_json(j)
      s.expect(decoded).to_equal(js)
    }
    for ad in adapter_states {
      let j = ad.to_json()
      let decoded : @app.WireJournalAdapterState = @json.from_json(j)
      s.expect(decoded).to_equal(ad)
    }
    s.expect(bad_receipt_zero_ver is Err(_)).to_be_true()
    s.expect(bad_receipt_empty_digest is Err(_)).to_be_true()
  })
}
