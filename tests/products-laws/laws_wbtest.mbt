// Property-based laws for `list_products` contracts: class-partitioned
// transitive total orders (including mixed SemVer/non-SemVer versions and
// valid/invalid ISO dates) and JSON round-trip laws across all four targets.

///|
#derive(@debug.Debug)
priv struct Seeds {
  a : UInt32
  b : UInt32
  c : UInt32
}

///|
impl @quickcheck.Arbitrary for Seeds with fn arbitrary(size, state) {
  {
    a: @quickcheck.Arbitrary::arbitrary(size, state),
    b: @quickcheck.Arbitrary::arbitrary(size, state),
    c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for Seeds with fn shrink(self) {
  @shrink.Shrink::shrink((self.a, self.b, self.c)).map(t => {
    a: t.0,
    b: t.1,
    c: t.2,
  })
}

///|
priv struct Dice {
  mut state : UInt32
}

///|
fn Dice::Dice(seed : UInt32) -> Dice {
  { state: seed, }
}

///|
fn Dice::roll(self : Dice, n : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  ((self.state >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] Dice::pick(self : Dice, items : ReadOnlyArray[T]) -> T {
  items[self.roll(items.length())]
}

///|
fn sign(n : Int32) -> Int32 {
  if n < 0 {
    -1
  } else if n > 0 {
    1
  } else {
    0
  }
}

///|
let version_pool : ReadOnlyArray[String?] = [
  None,
  Some("0.1.0"),
  Some("1.0.0-alpha.1"),
  Some("1.0.0"),
  Some("2.2.0"),
  Some("2.10.0"),
  Some("2.10.0+build.1"),
  Some("2.15"),
  Some("365"),
  Some("v2"),
  Some("spring-2026"),
]

///|
let date_pool : ReadOnlyArray[String?] = [
  None,
  Some("2025-01-01"),
  Some("2026-11"),
  Some("2026-11-01"),
  Some("2026-12-09"),
  Some("Dec 2026"),
  Some("not-a-date"),
]

///|
fn req_doc_of(dice : Dice) -> @app.ProductRequirementDoc {
  {
    title: dice.pick(["Alpha", "Beta", "Gamma"]),
    bundle_label: dice.pick(["kb/a", "kb/b"]),
    document_path: dice.pick(["/reqs/1.md", "/reqs/2.md"]),
    version: dice.pick(version_pool),
    date: dice.pick(date_pool),
    status: dice.pick([None, Some("draft"), Some("stable")]),
    declared_type: None,
  }
}

///|
fn connection_of(dice : Dice) -> @app.ResourceConnection {
  let target_title = dice.pick(["api", "ledger", "auth"])
  let target_kind : @app.ConnectionTargetKind = match dice.roll(3) {
    0 => Product
    1 => Component
    _ => Unresolved
  }
  {
    target_title,
    target_bundle: dice.pick(["kb/a", "kb/b"]),
    target_path: "/\{target_title}.md",
    target_kind,
    relation: dice.pick(["calls", "depends_on", "reads"]),
    protocol: dice.pick([None, Some("gRPC"), Some("HTTP/JSON")]),
    description: dice.pick([None, Some("Syncs state")]),
    from_depends_on: dice.roll(2) == 0,
  }
}

///|
fn charter_status_of(dice : Dice) -> @app.CharterStatus {
  match dice.roll(2) {
    0 => Missing
    _ =>
      Present({
        source: if dice.roll(2) == 0 {
          InlineSection
        } else {
          LinkedDocument(bundle_label="kb/shared", document_path="/charter.md")
        },
        title: "Charter",
        preamble: "Body text.",
        body: "Body text.",
        why_it_exists: dice.pick([None, Some("Reason")]),
        who_it_serves: dice.pick([None, Some("Users")]),
        what_it_does_not_do: dice.pick([None, Some("Out of scope")]),
      })
  }
}

///|
fn strategy_of(dice : Dice) -> @app.VersioningStrategy? {
  match dice.roll(5) {
    0 => None
    1 => Some(SemVer)
    2 => Some(CalVer)
    3 => Some(DateBased)
    _ => Some(Custom(dice.pick(["annual", "edition"])))
  }
}

///|
fn lifecycle_of(dice : Dice) -> @app.ProductLifecycle? {
  match dice.roll(5) {
    0 => None
    1 => Some(Experimental)
    2 => Some(Active)
    3 => Some(Deprecated)
    _ => Some(Custom(dice.pick(["retired", "sunset"])))
  }
}

///|
fn workspace_products_of(dice : Dice) -> @app.WorkspaceProducts raise {
  if dice.roll(4) == 0 {
    return Unavailable(dice.pick(["workspace not found", "io error"]))
  }
  let ws_id = @app.WorkspaceId("urn:mc:ws:01jf2k00000000000000000001")
  let comp : @app.DeclaredComponent = {
    title: dice.pick(["api", "worker"]),
    description: "Component description",
    bundle_label: "kb/a",
    document_path: "/comp.md",
    access: if dice.roll(2) == 0 {
      ReadWrite
    } else {
      ReadOnly
    },
    document_fingerprint: dice.pick([None, Some("fnv1a64:0123456789abcdef:42")]),
    kind: dice.pick([None, Some("service")]),
    version: dice.pick(version_pool),
    versioning_strategy: strategy_of(dice),
    lifecycle: lifecycle_of(dice),
    owner: dice.pick([None, Some("platform")]),
    repositories: if dice.roll(2) == 0 {
      []
    } else {
      ["https://github.com/org/repo"]
    },
    source_paths: if dice.roll(2) == 0 {
      []
    } else {
      ["pkgs/core"]
    },
    attributes: if dice.roll(2) == 0 {
      []
    } else {
      [{ key: "x-tier", value: "core", is_scalar: dice.roll(2) == 0, }]
    },
    charter: charter_status_of(dice),
    requirements: [req_doc_of(dice)],
    connections: [connection_of(dice)],
    policy: if dice.roll(2) == 0 {
      None
    } else {
      Some({
        effective_minimum: IndependentReview,
        proposed_minimum: Some(IndependentHumanApproval),
        obligations: [Require("quorum")],
        proposed_obligations: [Prohibit("self-merge")],
        classification: Classified(
          scheme="impact-v1",
          category="shared",
          status=Proposed,
          reason=Some("Shared component"),
          provenance=Declared,
        ),
        unknown_classification: false,
        matched_rules: [
          {
            rule_id: "suite:shared",
            scheme: "impact-v1",
            status: Proposed,
            authority: "Suite: /suite.md",
            minimum: IndependentReview,
            obligations: [Require("quorum")],
            rationale: Some("Suite policy"),
          },
        ],
        conflicts: [],
      })
    },
    problem_count: dice.roll(3),
    declared_type: None,
  }
  let prod : @app.DeclaredProduct = {
    kind: if dice.roll(2) == 0 {
      Product
    } else {
      Suite
    },
    title: dice.pick(["Core", "Suite"]),
    description: "Product description",
    bundle_label: "kb/a",
    document_path: "/product.md",
    access: if dice.roll(2) == 0 {
      ReadWrite
    } else {
      ReadOnly
    },
    document_fingerprint: dice.pick([None, Some("fnv1a64:fedcba9876543210:88")]),
    version: dice.pick(version_pool),
    versioning_strategy: strategy_of(dice),
    lifecycle: lifecycle_of(dice),
    owner: dice.pick([None, Some("team-a")]),
    repositories: [],
    source_paths: [],
    tags: ["core"],
    suite: if dice.roll(2) == 0 {
      None
    } else {
      Some({ title: "Suite", bundle_label: "kb/a", document_path: "/suite.md", })
    },
    member_products: [],
    attributes: [{ key: "x-license", value: "enterprise", is_scalar: true, }],
    charter: charter_status_of(dice),
    requirements: [req_doc_of(dice)],
    connections: [connection_of(dice)],
    components: [comp],
    shared_components: if dice.roll(2) == 0 {
      []
    } else {
      [
        {
          title: "Policy",
          bundle_label: "kb/a",
          document_path: "/shared/policy.md",
        },
      ]
    },
    policy: Some(@app.PolicyApplicabilitySummary::baseline_default()),
    problem_count: dice.roll(3),
    declared_type: None,
  }
  let cap : @app.DeclaredCapability = {
    title: "Review a change",
    description: "Trace evidence",
    bundle_label: "kb/a",
    document_path: "/capabilities/review.md",
    access: ReadWrite,
    availability: Some(if dice.roll(2) == 0 { Available } else { Proposed }),
    components: [
      {
        title: "Policy",
        bundle_label: "kb/a",
        document_path: "/shared/policy.md",
      },
    ],
    source_paths: ["pkgs/rego"],
    linked_documents: [],
    attributes: [],
    policy: comp.policy,
    problem_count: 0,
    declared_type: None,
  }
  Available({
    workspace: ws_id,
    products: [prod],
    standalone_components: if dice.roll(2) == 0 {
      []
    } else {
      [comp]
    },
    capabilities: if dice.roll(2) == 0 {
      []
    } else {
      [cap]
    },
    archived_products: [],
    archived_components: [],
    archived_capabilities: [],
    baseline_policy: Some(@app.PolicyApplicabilitySummary::baseline_default()),
    trashed_items: [],
    writable_bundles: ["kb/a"],
    findings: [
      {
        rule: "product-missing-charter",
        severity: Error,
        bundle_label: "kb/a",
        document_path: "/product.md",
        message: "Missing charter.",
      },
    ],
    problems: [],
  })
}

///|
test "law: ProductRequirementDoc::compare is a transitive total order" {
  @expect.for_all(
    (seeds : Seeds) => {
      let a = req_doc_of(Dice(seeds.a))
      let b = req_doc_of(Dice(seeds.b))
      let c = req_doc_of(Dice(seeds.c))
      let ab = a.compare(b)
      let bc = b.compare(c)
      let ac = a.compare(c)
      @expect.expect_all(s => {
        s.expect(a.compare(a), label="reflexive").to_equal(0)
        s.expect(sign(ab), label="antisymmetric").to_equal(-sign(b.compare(a)))
        s.expect(ab <= 0 || b.compare(a) <= 0, label="total").to_equal(true)
        s
        .expect(!(ab <= 0 && bc <= 0) || ac <= 0, label="transitive")
        .to_equal(true)
        s
        .expect(!(ab == 0 && bc == 0) || ac == 0, label="transitive ties")
        .to_equal(true)
      })
    },
    count=500U,
    max_size=20U,
    seed=0x50524401UL,
  )
}

///|
test "law: ResourceConnection::compare is a transitive total order" {
  @expect.for_all(
    (seeds : Seeds) => {
      let a = connection_of(Dice(seeds.a))
      let b = connection_of(Dice(seeds.b))
      let c = connection_of(Dice(seeds.c))
      let ab = a.compare(b)
      let bc = b.compare(c)
      let ac = a.compare(c)
      @expect.expect_all(s => {
        s.expect(a.compare(a), label="reflexive").to_equal(0)
        s.expect(sign(ab), label="antisymmetric").to_equal(-sign(b.compare(a)))
        s.expect(ab <= 0 || b.compare(a) <= 0, label="total").to_equal(true)
        s
        .expect(!(ab <= 0 && bc <= 0) || ac <= 0, label="transitive")
        .to_equal(true)
        s
        .expect(!(ab == 0 && bc == 0) || ac == 0, label="transitive ties")
        .to_equal(true)
      })
    },
    count=500U,
    max_size=20U,
    seed=0x50524402UL,
  )
}

///|
test "law: WorkspaceProducts survives JSON round trip across available and unavailable replies" {
  @expect.for_all(
    (seeds : Seeds) => {
      let reply = workspace_products_of(Dice(seeds.a ^ seeds.b ^ seeds.c))
      let text = @json.to_json(reply).stringify()
      let decoded : @app.WorkspaceProducts = @json.from_json(@json.parse(text))
      @expect.expect(decoded, label=text).to_equal(reply)
    },
    count=300U,
    max_size=20U,
    seed=0x50524403UL,
  )
}

///|
test "law: ProductMutationReply survives JSON round trip across all variants" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let child : @app.ChildTargetSnapshot = {
        bundle_label: dice.pick(["kb/a", "kb/b"]),
        document_path: dice.pick(["/product.md", "/components/api.md"]),
        title: dice.pick(["API", "Word"]),
        document_fingerprint: "fnv1a64:0123456789abcdef:10",
      }
      let reply : @app.ProductMutationReply = match dice.roll(5) {
        0 =>
          match workspace_products_of(dice) {
            Available(report) =>
              Applied(
                report~,
                written_files=["kb/a/product.md"],
                selected_bundle=Some("kb/a"),
                selected_path=Some("/product.md"),
              )
            Unavailable(_) => Refused(code=NotFound, message="not found")
          }
        1 => BlockedByActiveChildren(children=[child])
        2 => ChildSetChanged(current_children=[child])
        3 =>
          FingerprintConflict(
            current_fingerprint="fnv1a64:aaaaaaaaaaaaaaaa:1",
            message="conflict",
          )
        _ =>
          Refused(
            code=dice.pick([
              ReadOnlySource,
              PathEscapesWorkspace,
              InvalidPath,
              AlreadyExists,
              NotFound,
              InvalidUtf8Encoding,
              ReservedAttributeKey,
              BundleIndexMissingVersion,
              BundleDiscoveryDisabled,
              RestorePathCollision,
              TrashIntegrityError,
              TrashSetChanged,
              LockUnavailable,
            ]),
            message="refused",
          )
      }
      let text = @json.to_json(reply).stringify()
      let decoded : @app.ProductMutationReply = @json.from_json(
        @json.parse(text),
      )
      @expect.expect(decoded, label=text).to_equal(reply)
    },
    count=200U,
    max_size=20U,
    seed=0x50524404UL,
  )
}
