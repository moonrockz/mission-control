// Unit tests for the pure consolidated state store domain model (`STORE-1`, `STORE-2`).

///|
test "StateStreamId parses valid namespaces and rejects cross-namespace or malformed inputs" {
  let wf_links = @state_store.StateStreamId("wf/links")
  let wf_disc = @state_store.StateStreamId("wf/d/offline-search")
  let attest = @state_store.StateStreamId::attest_year(2026)
  let flags = @state_store.StateStreamId::flags_ledger()
  let release = @state_store.StateStreamId::release_ledger()
  let factory = @state_store.StateStreamId::factory_quarter(2026, 4)

  @expect.expect_all(s => {
    s.expect(wf_links.namespace_of()).to_equal(@state_store.Workflow)
    s.expect(wf_disc.namespace_of()).to_equal(@state_store.Workflow)
    s.expect(attest.as_str()).to_equal("attest/2026")
    s.expect(attest.namespace_of()).to_equal(@state_store.Attest)
    s.expect(flags.as_str()).to_equal("flags/ledger")
    s.expect(flags.namespace_of()).to_equal(@state_store.Flags)
    s.expect(release.as_str()).to_equal("release/ledger")
    s.expect(release.namespace_of()).to_equal(@state_store.Release)
    s.expect(factory.as_str()).to_equal("factory/2026-q4")
    s.expect(factory.namespace_of()).to_equal(@state_store.Factory)
  })

  // Cross-namespace write guard fails closed.
  let cross_err : @state_store.StateStoreError? = try {
    flags.require_namespace(@state_store.Attest)
    None
  } catch {
    err => Some(err)
  }
  @expect.expect(cross_err is Some(NamespaceViolation(..))).to_be_true()

  for
    bad in [
      "", "wf/", "wf/d/", "wf/d/-bad", "attest/26", "attest/1969", "attest/latest",
      "flags/other", "release/v1", "factory/2026-q0", "factory/2026-q5", "other/x",
      " flags/ledger",
    ] {
    let parsed : @state_store.StateStreamId? = Some(
      @state_store.StateStreamId(bad),
    ) catch {
      _ => None
    }
    @expect.expect(parsed is None, label=bad).to_be_true()
  }
}

///|
test "admit_write protects governance reserve when non-governance namespaces are full (P1-5)" {
  let full_ng = @state_store.StateStoreUsage(
    governance_files=0,
    governance_bytes=0,
    non_governance_files=@state_store.non_governance_max_files,
    non_governance_bytes=@state_store.non_governance_max_bytes,
    largest_blob_bytes=65536,
  )

  // Non-governance namespaces cannot encroach on the 64-file / 4 MiB reserve.
  let wf_stream = @state_store.StateStreamId("wf/d/extra-discovery")
  let wf_blocked : @state_store.StateStoreError? = try {
    ignore(
      @state_store.admit_write(
        full_ng,
        wf_stream,
        is_new_stream=true,
        projected_blob_bytes=512,
        delta_bytes=512,
      ),
    )
    None
  } catch {
    err => Some(err)
  }
  @expect.expect(wf_blocked is Some(NamespaceQuotaExceeded(..))).to_be_true()

  // Kill-switch on flags/ledger and revocation on attest/2026 still succeed!
  let after_kill = @state_store.admit_write(
    full_ng,
    @state_store.StateStreamId::flags_ledger(),
    is_new_stream=true,
    projected_blob_bytes=2048,
    delta_bytes=2048,
  )
  let after_revoke = @state_store.admit_write(
    after_kill,
    @state_store.StateStreamId::attest_year(2026),
    is_new_stream=true,
    projected_blob_bytes=4096,
    delta_bytes=4096,
  )
  @expect.expect_all(s => {
    s.expect(after_revoke.governance_files()).to_equal(2)
    s.expect(after_revoke.governance_bytes()).to_equal(6144)
    s
    .expect(after_revoke.total_files())
    .to_equal(@state_store.non_governance_max_files + 2)
  })
}

///|
test "evaluate_capacity emits advisory warnings at 75 percent threshold" {
  let healthy = @state_store.evaluate_capacity(
    @state_store.StateStoreUsage(
      governance_files=3,
      governance_bytes=8192,
      non_governance_files=100,
      non_governance_bytes=1048576,
      largest_blob_bytes=262144,
    ),
  )
  @expect.expect(healthy.status == Healthy).to_be_true()

  let warn_files = @state_store.evaluate_capacity(
    @state_store.StateStoreUsage(
      governance_files=3,
      governance_bytes=8192,
      non_governance_files=765,
      non_governance_bytes=1048576,
      largest_blob_bytes=262144,
    ),
  )
  match warn_files.status {
    Warning(warnings~) => {
      @expect.expect(warnings.length()).to_equal(1)
      @expect.expect(warnings[0].metric).to_equal(@state_store.Files)
      @expect.expect(warnings[0].percent).to_equal(75)
    }
    Healthy => fail("expected capacity warning at 768/1024 files")
  }
}

///|
test "admit_write rejects huge delta_bytes without Int32 overflow" {
  let near_limit = @state_store.StateStoreUsage(
    governance_files=1,
    governance_bytes=1048576,
    non_governance_files=10,
    non_governance_bytes=20000000,
    largest_blob_bytes=1048576,
  )
  let err : @state_store.StateStoreError? = try {
    ignore(
      @state_store.admit_write(
        near_limit,
        @state_store.StateStreamId::flags_ledger(),
        is_new_stream=false,
        projected_blob_bytes=2048,
        delta_bytes=2147483647,
      ),
    )
    None
  } catch {
    e => Some(e)
  }
  @expect.expect(err is Some(BranchLimitExceeded(metric=TotalBytes, ..))).to_be_true()
}
