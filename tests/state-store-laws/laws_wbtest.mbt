// Four-target (`wasm`, `wasm-gc`, `js`, `native`) property-based QuickCheck
// laws for the consolidated state store (`STORE-1`, `STORE-2`, P1-5, P2-5).

///|
#derive(Debug)
priv struct QuotaStressCase {
  ng_bytes : Int32
  gov_files : Int32
  gov_bytes : Int32
  kill_switch_bytes : Int32
  revocation_bytes : Int32
  use_factory_for_overflow : Bool
  year : Int32
  quarter : Int32
}

///|
impl @quickcheck.Arbitrary for QuotaStressCase with fn arbitrary(_size, rs) {
  let ng_bytes = @state_store.non_governance_max_bytes -
    rs.split().next_positive_int() % 65536
  let gov_files = rs.split().next_positive_int() % 50 // 0..49 (< 62 so +2 <= 64)
  let gov_bytes = rs.split().next_positive_int() % 1048576 // 0..1 MiB
  let kill_switch_bytes = 128 + rs.split().next_positive_int() % 8192
  let revocation_bytes = 128 + rs.split().next_positive_int() % 8192
  let use_factory_for_overflow = rs.split().next_positive_int() % 2 == 0
  let year = 2024 + rs.split().next_positive_int() % 10
  let quarter = 1 + rs.split().next_positive_int() % 4
  {
    ng_bytes,
    gov_files,
    gov_bytes,
    kill_switch_bytes,
    revocation_bytes,
    use_factory_for_overflow,
    year,
    quarter,
  }
}

///|
impl @shrink.Shrink for QuotaStressCase with fn shrink(self) {
  let out : Array[QuotaStressCase] = []
  if self.gov_files > 0 {
    out.push({ ..self, gov_files: self.gov_files - 1, })
  }
  if self.gov_bytes > 0 {
    out.push({ ..self, gov_bytes: self.gov_bytes / 2, })
  }
  out.iter()
}

///|
#derive(Debug)
priv struct StreamCase {
  kind : Int32
  year : Int32
  quarter : Int32
  slug_num : Int32
}

///|
impl @quickcheck.Arbitrary for StreamCase with fn arbitrary(_size, rs) {
  {
    kind: rs.split().next_positive_int() % 6,
    year: 1970 + rs.split().next_positive_int() % 8030,
    quarter: 1 + rs.split().next_positive_int() % 4,
    slug_num: rs.split().next_positive_int() % 100000,
  }
}

///|
impl @shrink.Shrink for StreamCase with fn shrink(self) {
  let out : Array[StreamCase] = []
  if self.slug_num > 0 {
    out.push({ ..self, slug_num: self.slug_num / 2, })
  }
  out.iter()
}

///|
#derive(Debug)
priv struct BranchNameCase {
  leading_underscore : Bool
  suffix_len : Int32
  seed : Int32
}

///|
impl @quickcheck.Arbitrary for BranchNameCase with fn arbitrary(size, rs) {
  let max_extra = if size < 1 { 1 } else if size > 40 { 40 } else { size }
  {
    leading_underscore: rs.split().next_positive_int() % 2 == 0,
    suffix_len: 1 + rs.split().next_positive_int() % max_extra,
    seed: rs.split().next_positive_int() % 100000,
  }
}

///|
impl @shrink.Shrink for BranchNameCase with fn shrink(self) {
  let out : Array[BranchNameCase] = []
  if self.suffix_len > 1 {
    out.push({ ..self, suffix_len: self.suffix_len - 1, })
  }
  out.iter()
}

///|
fn make_branch_name(c : BranchNameCase) -> String {
  let alphabet = "abcdefghijklmnopqrstuvwxyz0123456789_-"
  let buf = StringBuilder()
  if c.leading_underscore {
    buf.write_char('_')
  } else {
    buf.write_char('b')
  }
  let mut state = c.seed + 17
  for _ in 0..<c.suffix_len {
    state = (state * 1103515245 + 12345) & 0x7fffffff
    let idx = state % alphabet.length()
    buf.write_char(alphabet[idx].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
test "law (P1-5): full non-governance namespaces never block flags kill switch or attestation revocation" {
  @expect.for_all(
    (c : QuotaStressCase) => {
      let full_ng_files = @state_store.StateStoreUsage(
        governance_files=c.gov_files,
        governance_bytes=c.gov_bytes,
        non_governance_files=@state_store.non_governance_max_files,
        non_governance_bytes=c.ng_bytes,
        largest_blob_bytes=65536,
      )
      let overflow_stream = if c.use_factory_for_overflow {
        @state_store.StateStreamId::factory_quarter(c.year, c.quarter)
      } else {
        @state_store.StateStreamId("wf/d/disc-\{c.year}")
      }
      let ng_rejected = try {
        ignore(
          @state_store.admit_write(
            full_ng_files,
            overflow_stream,
            is_new_stream=true,
            projected_blob_bytes=512,
            delta_bytes=512,
          ),
        )
        false
      } catch {
        @state_store.NamespaceQuotaExceeded(..) => true
        _ => false
      }
      @expect.expect(ng_rejected).to_be_true()
      // Kill-switch and revocation must BOTH succeed into the reserved governance quota.
      let after_kill = @state_store.admit_write(
        full_ng_files,
        @state_store.StateStreamId::flags_ledger(),
        is_new_stream=true,
        projected_blob_bytes=c.kill_switch_bytes,
        delta_bytes=c.kill_switch_bytes,
      )
      let attest_stream = @state_store.StateStreamId::attest_year(c.year)
      let after_revoke = @state_store.admit_write(
        after_kill,
        attest_stream,
        is_new_stream=true,
        projected_blob_bytes=c.revocation_bytes,
        delta_bytes=c.revocation_bytes,
      )
      @expect.expect_all(s => {
        s.expect(after_revoke.governance_files()).to_equal(c.gov_files + 2)
        s
        .expect(after_revoke.governance_bytes())
        .to_equal(c.gov_bytes + c.kill_switch_bytes + c.revocation_bytes)
        s
        .expect(
          after_revoke.total_files() <= @state_store.eventing_git_max_files,
        )
        .to_be_true()
        s
        .expect(
          after_revoke.total_bytes() <=
          @state_store.eventing_git_max_total_bytes,
        )
        .to_be_true()
      })
    },
    max_size=10,
    max_shrinks=50,
    seed=20261215,
  )
}

///|
test "law: stream namespaces are strictly disjoint and round-trip cleanly" {
  let all_ns : ReadOnlyArray[@state_store.StateNamespace] = [
    Workflow,
    Attest,
    Flags,
    Release,
    Factory,
  ]
  @expect.for_all(
    (c : StreamCase) => {
      let stream = match c.kind {
        0 => @state_store.StateStreamId("wf/links")
        1 => @state_store.StateStreamId("wf/d/item-\{c.slug_num}")
        2 => @state_store.StateStreamId::attest_year(c.year)
        3 => @state_store.StateStreamId::flags_ledger()
        4 => @state_store.StateStreamId::release_ledger()
        _ => @state_store.StateStreamId::factory_quarter(c.year, c.quarter)
      }
      let reparsed = @state_store.StateStreamId(stream.as_str())
      let ns = stream.namespace_of()
      let decoded_ns : @state_store.StateNamespace = @json.from_json(
        ns.to_json(),
      )
      @expect.expect_all(s => {
        s.expect(reparsed).to_equal(stream)
        s.expect(stream.as_str().has_prefix(ns.prefix())).to_be_true()
        s.expect(decoded_ns).to_equal(ns)
        for other in all_ns {
          let ok = try {
            stream.require_namespace(other)
            true
          } catch {
            @state_store.NamespaceViolation(..) => false
            _ => false
          }
          s.expect(ok).to_equal(other == ns)
        }
      })
    },
    max_size=10,
    max_shrinks=50,
    seed=20261216,
  )
}

///|
test "law (P2-5): valid leading-underscore branch names parse and branch mismatches fail closed" {
  @expect.for_all(
    (c : BranchNameCase) => {
      let name = make_branch_name(c)
      let parsed = @app.WireJournalBranchName(name)
      let reparsed : @app.WireJournalBranchName = @json.from_json(
        parsed.to_json(),
      )
      let dash_rejected = try {
        ignore(@app.WireJournalBranchName("-" + name))
        false
      } catch {
        _ => true
      }
      @expect.expect_all(s => {
        s.expect(reparsed).to_equal(parsed)
        s.expect(dash_rejected).to_be_true()
      })
      if name != @app.default_state_store_branch {
        let cfg = @core.parse_workspace_state_store_config([
          (
            "mission-control.toml",
            "[state_store]\nenabled = true\n\n[workflow_ledger]\nenabled = true\nbranch = \"\{name}\"\n",
          ),
        ])
        @expect.expect(cfg.is_configured()).to_be_false()
        @expect.expect(
          cfg.problems
          .iter()
          .any(p => p.contains("ConflictingJournalBranchConfig")),
        ).to_be_true()
      }
    },
    max_size=24,
    max_shrinks=50,
    seed=20261217,
  )
}
