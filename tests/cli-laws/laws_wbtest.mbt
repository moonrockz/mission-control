///|
/// A record version from three small parts. Every case is a valid version,
/// and shrinking keeps it valid.
#derive(Debug)
priv struct VersionCase {
  major : UInt32
  minor : UInt32
  patch : UInt32
}

///|
impl @quickcheck.Arbitrary for VersionCase with fn arbitrary(size, state) {
  let (major, minor, patch) : (UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  // Small parts make equal major and minor parts frequent.
  { major: major % 3, minor: minor % 3, patch: patch % 4, }
}

///|
impl @shrink.Shrink for VersionCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.major, self.minor, self.patch)).map(p => {
    major: p.0 % 3,
    minor: p.1 % 3,
    patch: p.2 % 4,
  })
}

///|
fn VersionCase::text(self : VersionCase) -> String {
  "\{self.major}.\{self.minor}.\{self.patch}"
}

///|
fn VersionCase::version(self : VersionCase) -> @output.RecordVersion {
  @output.RecordVersion::RecordVersion(self.text()) catch {
    _ => panic()
  }
}

///|
/// The compatibility line of a version, from the rule in the spec.
fn VersionCase::line(self : VersionCase) -> (UInt32, UInt32) {
  if self.major == 0 {
    (0, self.minor)
  } else {
    (self.major, 0)
  }
}

///|
test "law: a version reads itself" {
  @expect.for_all(
    (v : VersionCase) => {
      @expect.expect(v.version().reads(v.version()), label=v.text()).to_equal(
        Compatible,
      )
    },
    count=300,
    max_size=20,
    max_shrinks=100,
    seed=3001,
  )
}

///|
test "law: compatibility is symmetric and follows the compatibility line" {
  @expect.for_all(
    (pair : (VersionCase, VersionCase)) => {
      let (a, b) = pair
      let expected : @output.Compatibility = if a.line() == b.line() {
        Compatible
      } else {
        Incompatible
      }
      @expect.expect_all(s => {
        s
        .expect(
          a.version().reads(b.version()),
          label="\{a.text()} reads \{b.text()}",
        )
        .to_equal(expected)
        s
        .expect(
          b.version().reads(a.version()),
          label="\{b.text()} reads \{a.text()}",
        )
        .to_equal(expected)
      })
    },
    count=500,
    max_size=20,
    max_shrinks=100,
    seed=3002,
  )
}

///|
test "law: before 1.0.0 a minor change breaks and a patch change does not" {
  @expect.for_all(
    (v : VersionCase) => {
      let zero = { ..v, major: 0, }
      let next_patch = { ..zero, patch: zero.patch + 1, }
      let next_minor = { ..zero, minor: zero.minor + 1, }
      @expect.expect_all(s => {
        s
        .expect(zero.version().reads(next_patch.version()), label="patch")
        .to_equal(Compatible)
        s
        .expect(zero.version().reads(next_minor.version()), label="minor")
        .to_equal(Incompatible)
      })
    },
    count=200,
    max_size=20,
    max_shrinks=100,
    seed=3003,
  )
}

///|
/// Generation choices for one record. Every record it builds is valid by
/// construction, and shrinking the choices keeps it valid.
#derive(Debug)
priv struct RecordCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for RecordCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for RecordCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn RecordCase::pick(self : RecordCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
/// Texts with characters that JSON must escape or that are outside ASCII.
let texts : Array[String] = [
  "", "plain", "quote \" and \\ backslash", "line\nbreak\ttab", "ünïcödé 🌙 目標",
  "control \u{01}", "/slash/",
]

///|
let rule_names : Array[String] = [
  "decision-needs-owner", "link-broken", "rule-pack-invalid",
]

///|
let labels : Array[String] = ["design", "specs"]

///|
let paths : Array[String] = ["/index.md", "/decisions/0001.md", "/café.md"]

///|
fn RecordCase::text(self : RecordCase, i : Int32) -> String {
  texts[self.pick(i, texts.length())]
}

///|
fn RecordCase::address(self : RecordCase, i : Int32) -> @core.ServerAddress {
  let port = @core.Port(1 + self.pick(i, 65535)) catch { _ => panic() }
  port.address()
}

///|
fn RecordCase::text_opt(self : RecordCase, i : Int32) -> String? {
  if self.pick(i, 2) == 0 {
    None
  } else {
    Some(self.text(i + 1))
  }
}

///|
fn RecordCase::rule(self : RecordCase, i : Int32) -> @knowledge.RuleName {
  @knowledge.RuleName::RuleName(rule_names[self.pick(i, rule_names.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::path(self : RecordCase, i : Int32) -> @okf.BundlePath {
  @okf.BundlePath::BundlePath(paths[self.pick(i, paths.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::severity(self : RecordCase, i : Int32) -> @knowledge.Severity {
  match self.pick(i, 3) {
    0 => Error
    1 => Warning
    _ => Info
  }
}

///|
fn RecordCase::subject(self : RecordCase, i : Int32) -> @output.Subject {
  match self.pick(i, 5) {
    0 =>
      Document(
        @okf.BundleLabel::BundleLabel(labels[self.pick(i + 1, labels.length())]) catch {
          _ => panic()
        },
        self.path(i + 2),
      )
    1 =>
      Stray(
        @okf.StorePath::StorePath(paths[self.pick(i + 1, paths.length())]) catch {
          _ => panic()
        },
      )
    2 => Profile(self.text(i + 1))
    3 => Pack(self.text(i + 1))
    _ => Config
  }
}

///|
fn RecordCase::expected(
  self : RecordCase,
  i : Int32,
) -> Array[@output.ExpectedFinding] {
  let n = self.pick(i, 3)
  Array::makei(n, j => {
    rule: self.rule(i + j * 3 + 1),
    path: self.path(i + j * 3 + 2),
    line: if self.pick(i + j * 3 + 3, 2) == 0 {
      None
    } else {
      Some(self.pick(i + j, 500) + 1)
    },
  })
}

///|
fn RecordCase::instance(self : RecordCase, i : Int32) -> @app.InstanceName {
  let names = ["stable", "a", "review-42"]
  @app.InstanceName(names[self.pick(i, names.length())]) catch {
    _ => panic()
  }
}

///|
/// A version from three parts, as a server writes it.
fn RecordCase::server_version(
  self : RecordCase,
  i : Int32,
) -> @contracts.Version {
  let part = j => self.pick(i + j, 120)
  @contracts.Version("\{part(0)}.\{part(1)}.\{part(2)}") catch {
    _ => panic()
  }
}

///|
let project_urns : Array[String] = [
  "urn:mc:proj:docs-01234567", "urn:mc:proj:payments-a1b2c3d4", "urn:mc:proj:research-89abcdef",
]

///|
let workspace_urns : Array[String] = [
  "urn:mc:ws:docs-01234567", "urn:mc:ws:payments-billing-7c1f8a2b", "urn:mc:ws:main-89abcdef",
]

///|
fn RecordCase::project_id(self : RecordCase, i : Int32) -> @app.ProjectId {
  @app.ProjectId(project_urns[self.pick(i, project_urns.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::project(self : RecordCase, i : Int32) -> @app.ProjectId? {
  match self.pick(i, 4) {
    0 => None
    _ => Some(self.project_id(i + 1))
  }
}

///|
fn RecordCase::workspace_id(self : RecordCase, i : Int32) -> @app.WorkspaceId {
  @app.WorkspaceId(workspace_urns[self.pick(i, workspace_urns.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::project_title(self : RecordCase, i : Int32) -> @app.ProjectTitle {
  let titles = ["Docs", "Payments Platform", "ünïcödé 🌙"]
  @app.ProjectTitle(titles[self.pick(i, titles.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::project_caption_opt(
  self : RecordCase,
  i : Int32,
) -> @app.ProjectCaption? {
  if self.pick(i, 2) == 0 {
    None
  } else {
    let captions = ["Billing services", "github.com/acme/payments"]
    Some(@app.ProjectCaption(captions[self.pick(i + 1, captions.length())])) catch {
      _ => panic()
    }
  }
}

///|
fn RecordCase::backend(self : RecordCase, i : Int32) -> @app.BackendId {
  match self.pick(i, 3) {
    0 => @app.BackendId::folder()
    1 => @app.BackendId::git()
    _ => @app.BackendId("jj") catch { _ => panic() }
  }
}

///|
fn RecordCase::workspace_name(
  self : RecordCase,
  i : Int32,
) -> @app.WorkspaceName {
  let names = ["docs", "payments-billing", "worktree 1"]
  @app.WorkspaceName(names[self.pick(i, names.length())]) catch {
    _ => panic()
  }
}

///|
fn RecordCase::position(self : RecordCase, i : Int32) -> @app.Position {
  let line = @app.LineName("feat/billing") catch { _ => panic() }
  let rev = @app.RevisionId("0123456789abcdef0123456789abcdef01234567") catch {
    _ => panic()
  }
  match self.pick(i, 4) {
    0 => Unversioned
    1 => Unborn(line~)
    2 => OnLine(line~, revision=rev)
    _ => Detached(revision=rev)
  }
}

///|
/// A time before the year 10000, which is the last one that RFC 3339 can write.
fn RecordCase::time(self : RecordCase, i : Int32) -> @app.UnixMillis {
  let days = self.pick(i, 2_932_897).to_int64()
  let millis = self.pick(i + 1, 86_400_000).to_int64()
  @app.UnixMillis(days * 86_400_000L + millis) catch {
    _ => panic()
  }
}

///|
/// A parked run: a branch merged or idle, or an idle change on the base.
fn RecordCase::delivery_parked_run(self : RecordCase) -> @output.Record {
  let parked = if self.pick(1, 3) == 0 {
    let change = @app.ChangeName(
      ["add-a", "fix-b", "add-shell-strip-and-home"][self.pick(2, 3)],
    ) catch {
      _ => panic()
    }
    @app.ParkedRun(
      subject=BaseChange(change),
      last_commit_at=self.time(3),
      reason=Idle,
    ) catch {
      _ => panic()
    }
  } else {
    let branch = @app.LineName(
      ["feat/billing", "campaign/wave-a", "spike/idea"][self.pick(2, 3)],
    ) catch {
      _ => panic()
    }
    let reason : @app.ParkedReason = if self.pick(4, 2) == 0 {
      Idle
    } else {
      Merged(
        @app.PullRequestNumber(self.pick(5, 9000) + 1) catch {
          _ => panic()
        },
      )
    }
    @app.ParkedRun(subject=Branch(branch), last_commit_at=self.time(3), reason~) catch {
      _ => panic()
    }
  }
  DeliveryParkedRun({ project: self.project_id(30), parked, })
}

///|
/// A run of each kind and health, with or without a branch, and a pull request
/// only when the server knows the pull requests.
fn RecordCase::delivery_run(self : RecordCase) -> @output.Record {
  let kinds : Array[@app.RunKind] = [Spike, Campaign, Change, Branch]
  let healths = @app.run_healths
  let change_names = ["add-a", "fix-b", "add-shell-strip-and-home"]
  let change = (i : Int32) => {
    @app.ChangeName(change_names[self.pick(i, change_names.length())]) catch {
      _ => panic()
    }
  }
  let tasks = (i : Int32) => {
    let total = self.pick(i, 200)
    @app.ChangeTasks(change(i + 1), ticked=self.pick(i + 2, total + 1), total~) catch {
      _ => panic()
    }
  }
  let pull_requests : @app.PullRequestState = if self.pick(1, 2) == 0 {
    Known(GhCli)
  } else {
    Unknown(self.text(2))
  }
  let health = healths[self.pick(3, healths.length())]
  let last_commit_at = self.time(4)
  let run = if self.pick(6, 3) == 0 {
    let only = tasks(7)
    @app.Run(
      name=@app.RunName::of_change(only.change),
      kind=Change,
      branch=None,
      changes=[only],
      size=None,
      last_commit_at~,
      pull_request=None,
      health~,
    ) catch {
      _ => panic()
    }
  } else {
    let branch = @app.LineName(
      ["feat/billing", "campaign/wave-a", "spike/idea"][self.pick(7, 3)],
    ) catch {
      _ => panic()
    }
    let commits = self.pick(8, 50) + 1
    let requirement_lines = self.pick(9, 1000)
    let commits_after_delivery = self.pick(11, commits + 1)
    // Lines after the last delivery commit need a commit after it.
    let requirement_lines_after_delivery = if commits_after_delivery == 0 {
      0
    } else {
      self.pick(12, requirement_lines + 1)
    }
    let size = @app.RunSize(
      commits~,
      requirement_lines~,
      delivery_lines=self.pick(10, 5000),
      commits_after_delivery~,
      requirement_lines_after_delivery~,
    ) catch {
      _ => panic()
    }
    let pull_request : @app.PullRequest? = if pull_requests is Known(_) &&
      self.pick(13, 2) == 0 {
      Some({
        number: @app.PullRequestNumber(self.pick(14, 9999) + 1) catch {
          _ => panic()
        },
        title: self.text(15),
        draft: self.pick(16, 2) == 0,
        url: "https://github.com/acme/payments/pull/7",
        head_branch: branch,
      })
    } else {
      None
    }
    @app.Run(
      name=@app.RunName::of_branch(branch),
      kind=kinds[self.pick(17, kinds.length())],
      branch=Some(branch),
      changes=ReadOnlyArray::from_array(
        Array::makei(self.pick(18, 3), j => tasks(19 + 3 * j)),
      ),
      size=Some(size),
      last_commit_at~,
      pull_request~,
      health~,
    ) catch {
      _ => panic()
    }
  }
  DeliveryRun({ project: self.project_id(30), run, pull_requests, })
}

///|
/// Custom texts as the server gives them: trimmed and not blank (design REC-7).
let custom_texts : Array[String] = [
  "yearly", "quote \" and \\ backslash", "ünïcödé 🌙 目標", "/slash/",
]

///|
fn RecordCase::versioning_strategy(
  self : RecordCase,
  i : Int32,
) -> @app.VersioningStrategy? {
  match self.pick(i, 5) {
    0 => None
    1 => Some(SemVer)
    2 => Some(CalVer)
    3 => Some(DateBased)
    _ => Some(Custom(custom_texts[self.pick(i + 1, custom_texts.length())]))
  }
}

///|
fn RecordCase::lifecycle(
  self : RecordCase,
  i : Int32,
) -> @app.ProductLifecycle? {
  match self.pick(i, 5) {
    0 => None
    1 => Some(Experimental)
    2 => Some(Active)
    3 => Some(Deprecated)
    _ => Some(Custom(custom_texts[self.pick(i + 1, custom_texts.length())]))
  }
}

///|
/// No declared type, or one with any label.
fn RecordCase::declared_type(
  self : RecordCase,
  index : Int32,
) -> @app.DeclaredType? {
  if self.pick(index, 2) == 0 {
    None
  } else {
    Some({ iri: "https://acme.example/terms#T", label: self.text(index), })
  }
}

///|
/// A `product` record. A standalone component has no suite, no member products
/// and no components, as the command writes it (design REC-9).
fn RecordCase::product_record(self : RecordCase) -> @output.Record {
  let charter : @app.CharterStatus = match self.pick(2, 3) {
    0 => Missing
    1 => {
      let body = self.text(4)
      Present({
        source: InlineSection,
        title: self.text(3),
        body,
        preamble: body,
        why_it_exists: self.text_opt(5),
        who_it_serves: self.text_opt(6),
        what_it_does_not_do: self.text_opt(7),
      })
    }
    _ => {
      let body = self.text(4)
      Present({
        source: LinkedDocument(
          bundle_label="kb/demo",
          document_path="/charter.md",
        ),
        title: self.text(3),
        body,
        preamble: body,
        why_it_exists: None,
        who_it_serves: None,
        what_it_does_not_do: None,
      })
    }
  }
  let project = self.project_id(8)
  let workspace = self.workspace_id(9)
  let title = self.text(10)
  let description = self.text(11)
  let version = self.text_opt(12)
  let versioning_strategy = self.versioning_strategy(13)
  let lifecycle = self.lifecycle(39)
  let owner = self.text_opt(15)
  let attributes : ReadOnlyArray[@app.ResourceAttribute] = if self.pick(20, 2) ==
    0 {
    []
  } else {
    [{ key: "x-tier", value: self.text(21), is_scalar: true, }]
  }
  let requirements : ReadOnlyArray[@app.ProductRequirementDoc] = if self.pick(
      22, 2,
    ) ==
    0 {
    []
  } else {
    [
      {
        title: self.text(23),
        bundle_label: "kb/demo",
        document_path: "/reqs/v1.md",
        version: self.text_opt(24),
        date: Some("2026-12-09"),
        status: self.text_opt(25),
        declared_type: self.declared_type(50),
      },
    ]
  }
  let connections : ReadOnlyArray[@app.ResourceConnection] = if self.pick(26, 2) ==
    0 {
    []
  } else {
    [
      {
        target_title: self.text(27),
        target_bundle: "kb/demo",
        target_path: "/other.md",
        target_kind: match self.pick(28, 3) {
          0 => Product
          1 => Component
          _ => Unresolved
        },
        relation: "calls",
        protocol: self.text_opt(29),
        description: self.text_opt(30),
        from_depends_on: false,
      },
    ]
  }
  let problem_count = @output.Count::of_length(Array::make(self.pick(38, 5), 0))
  match self.pick(1, 3) {
    2 =>
      Product(
        @output.ProductRecord::standalone_component(
          project~,
          workspace~,
          title~,
          description~,
          bundle_label="kb/demo",
          document_path="/component.md",
          version~,
          versioning_strategy~,
          lifecycle~,
          owner~,
          attributes~,
          charter~,
          requirements~,
          connections~,
          problem_count~,
          declared_type=self.declared_type(52),
        ),
      )
    pick => {
      let declared_kind : @app.ProductKind = if pick == 0 {
        Product
      } else {
        Suite
      }
      let suite : @app.ProductRef? = if self.pick(16, 2) == 0 {
        None
      } else {
        Some({
          title: self.text(17),
          bundle_label: "kb/demo",
          document_path: "/suite.md",
        })
      }
      let member_products : ReadOnlyArray[@app.ProductRef] = if self.pick(18, 2) ==
        0 {
        []
      } else {
        [
          {
            title: self.text(19),
            bundle_label: "kb/demo",
            document_path: "/member.md",
          },
        ]
      }
      let components : ReadOnlyArray[@output.ProductComponentSummary] = if self.pick(
          31, 2,
        ) ==
        0 {
        []
      } else {
        [
          {
            title: self.text(32),
            description: self.text(33),
            bundle_label: "kb/demo",
            document_path: "/comp.md",
            kind: self.text_opt(34),
            version: self.text_opt(35),
            versioning_strategy: self.versioning_strategy(41),
            lifecycle: self.lifecycle(43),
            owner: self.text_opt(36),
            attributes: if self.pick(44, 2) == 0 {
              []
            } else {
              [{ key: "x-tier", value: "core", is_scalar: true, }]
            },
            source_paths: if self.pick(45, 2) == 0 {
              []
            } else {
              ["pkgs/rego"]
            },
            policy_summary: if self.pick(46, 2) == 0 {
              None
            } else {
              Some(@app.PolicyApplicabilitySummary::baseline_default())
            },
            problem_count: @output.Count::of_length(
              Array::make(self.pick(37, 5), 0),
            ),
            declared_type: self.declared_type(51),
          },
        ]
      }
      Product(
        @output.ProductRecord::declared(
          project~,
          workspace~,
          kind=declared_kind,
          title~,
          description~,
          bundle_label="kb/demo",
          document_path="/product.md",
          version~,
          versioning_strategy~,
          lifecycle~,
          owner~,
          suite~,
          member_products~,
          attributes~,
          charter~,
          requirements~,
          connections~,
          components~,
          problem_count~,
          shared_components=if self.pick(47, 2) == 0 {
            []
          } else {
            [
              {
                title: "Policy engine",
                bundle_label: "kb/demo",
                document_path: "/shared/policy.md",
              },
            ]
          },
          source_paths=if self.pick(48, 2) == 0 { [] } else { ["apps/web"] },
          policy_summary=if self.pick(49, 2) == 0 {
            None
          } else {
            Some(@app.PolicyApplicabilitySummary::baseline_default())
          },
          archived=self.pick(39, 2) == 1,
          archived_at=if self.pick(39, 2) == 1 {
            Some("2026-12-11")
          } else {
            None
          },
          archived_note=if self.pick(39, 2) == 1 {
            self.text_opt(40)
          } else {
            None
          },
          declared_type=self.declared_type(52),
        ),
      )
    }
  }
}

///|
fn RecordCase::product_capability_record(self : RecordCase) -> @output.Record {
  let availability : @app.CapabilityAvailability? = match self.pick(4, 4) {
    0 => None
    1 => Some(Available)
    2 => Some(Proposed)
    _ => Some(Custom("beta"))
  }
  ProductCapability({
    project: self.project_id(1),
    workspace: self.workspace_id(2),
    title: self.text(3),
    description: self.text(5),
    bundle_label: "kb/demo",
    document_path: "/capabilities/review.md",
    availability,
    components: [
      {
        title: "Policy engine",
        bundle_label: "kb/demo",
        document_path: "/shared/policy.md",
      },
    ],
    source_paths: ["pkgs/rego"],
    linked_documents: [],
    attributes: [],
    policy_summary: Some(@app.PolicyApplicabilitySummary::baseline_default()),
    problem_count: @output.Count::of_length(Array::make(self.pick(6, 3), 0)),
    archived: self.pick(7, 2) == 1,
    archived_at: if self.pick(7, 2) == 1 {
      Some("2026-12-12")
    } else {
      None
    },
    archived_note: None,
    declared_type: self.declared_type(8),
  })
}

///|
fn RecordCase::product_policy_baseline_record(
  self : RecordCase,
) -> @output.Record {
  ProductPolicyBaseline({
    project: self.project_id(1),
    workspace: self.workspace_id(2),
    policy_summary: @app.PolicyApplicabilitySummary::baseline_default(),
  })
}

///|
fn RecordCase::product_mutation_record(self : RecordCase) -> @output.Record {
  let action : @output.ProductMutationAction = match self.pick(1, 6) {
    0 => Create
    1 => Update
    2 => Archive
    3 => Restore
    4 => Bin
    _ => Purge
  }
  ProductMutation({
    project: self.project_id(2),
    workspace: self.workspace_id(3),
    action,
    bundle_label: self.text_opt(4),
    document_path: if self.pick(5, 2) == 0 {
      None
    } else {
      Some("/product.md")
    },
    trash_id: if self.pick(6, 2) == 0 {
      None
    } else {
      Some("01jf2k00000000000000000001")
    },
    written_files: ["kb/demo/product.md"],
  })
}

///|
fn RecordCase::product_trash_record(self : RecordCase) -> @output.Record {
  let kind : @app.ProductResourceKind = match self.pick(1, 3) {
    0 => Product
    1 => Suite
    _ => Component
  }
  ProductTrash({
    project: self.project_id(2),
    workspace: self.workspace_id(3),
    entry: {
      id: "01jf2k00000000000000000001",
      kind,
      title: self.text(4),
      bundle_label: "kb/demo",
      document_path: "/product.md",
      was_archived: self.pick(5, 2) == 1,
      trashed_at: "2026-12-11T18:00:00Z",
      files: [
        {
          original_path: "kb/demo/product.md",
          fingerprint: "fnv1a64:0123456789abcdef:10",
        },
      ],
    },
  })
}

///|
/// A document of the planning records.
fn RecordCase::planning_document(
  self : RecordCase,
  i : Int32,
) -> @app.PlanningDocument {
  {
    title: self.text(i),
    name: "kb/plans:/item.md",
    bundle_label: "kb/plans",
    document_path: "/item.md",
    owner: self.text_opt(i + 1),
    declared_type: self.declared_type(i + 3),
  }
}

///|
/// A link with or without a target.
fn RecordCase::planning_link(self : RecordCase, i : Int32) -> @app.PlanningLink {
  {
    path: "/other.md",
    target: if self.pick(i, 2) == 0 {
      None
    } else {
      Some({
        title: self.text(i + 1),
        name: "shared:/other.md",
        bundle_label: "shared:.",
        document_path: "/other.md",
        archived: self.pick(i + 2, 2) == 1,
      })
    },
  }
}

///|
/// Counted work with an effort of each form of a kind, or an unknown one.
fn RecordCase::planning_work(self : RecordCase, i : Int32) -> @app.PlanningWork {
  if self.pick(i, 3) == 0 {
    return Unknown(self.text(i + 1))
  }
  let kind : @app.WireEffortKind = match self.pick(i + 2, 3) {
    0 => Campaign
    1 => Workstream
    _ =>
      Declared(
        @app.DeclaredEffortKind(
          iri="https://acme.example/terms#T",
          label="Track",
          ancestor=Epic,
        ),
      ) catch {
        _ => panic()
      }
  }
  let merged = self.pick(i + 3, 4)
  Counted({
    efforts: [
      {
        id: @app.WireEffortId("github-intake") catch {
          _ => panic()
        },
        kind,
        title: self.text_opt(i + 4),
      },
    ],
    work_items: self.pick(i + 6, 9),
    pull_requests: merged + self.pick(i + 7, 4),
    merged_pull_requests: merged,
  })
}

///|
fn RecordCase::planning_counterparts(
  self : RecordCase,
  offset : Int32,
) -> ReadOnlyArray[@app.PlanningCounterpart] {
  match self.pick(offset, 5) {
    0 => []
    1 =>
      [
        {
          address: "https://github.com/acme/billing/milestone/7",
          platform: Some("GitHub milestone"),
          reading: Read({
            title: self.text(offset + 1),
            address: "https://github.com/acme/billing/milestone/7",
            state: if self.pick(offset + 2, 2) == 0 {
              Open
            } else {
              Closed
            },
            totals: {
              work_items: self.pick(offset + 3, 20),
              closed_work_items: self.pick(offset + 4, 10),
              pull_requests: self.pick(offset + 5, 10),
              merged_pull_requests: self.pick(offset + 6, 5),
            },
            read_at: self.time(offset + 7),
            uncounted: if self.pick(offset + 8, 2) == 0 {
              None
            } else {
              Some("More than 1000 items.")
            },
            problem: if self.pick(offset + 9, 2) == 0 {
              None
            } else {
              Some("GitHub did not answer.")
            },
          }),
        },
      ]
    2 =>
      [
        {
          address: "https://github.com/acme/billing/milestone/9",
          platform: Some("GitHub milestone"),
          reading: NotRead("GitHub did not answer."),
        },
      ]
    3 =>
      [
        {
          address: "https://github.com/acme/billing/milestone/10",
          platform: Some("GitHub milestone"),
          reading: NotReadYet,
        },
      ]
    _ =>
      [
        {
          address: "https://tracker.example/versions/3",
          platform: None,
          reading: NoReader,
        },
      ]
  }
}

///|
/// The records of `planning list`, which `kind` chooses.
fn RecordCase::planning_record(
  self : RecordCase,
  kind : Int32,
) -> @output.Record {
  let workspace : @app.WorkspaceRef = {
    project: self.project_id(1),
    workspace: self.workspace_id(2),
  }
  let scope : @app.WireReportScope = if self.pick(3, 2) == 0 {
    Private
  } else {
    Published
  }
  let document = self.planning_document(4)
  match kind {
    0 => {
      let entries : ReadOnlyArray[@app.PlanningEntry] = [
        { milestone: self.planning_link(10), confidence: self.text_opt(13), },
      ]
      PlanningRoadmap({ workspace, scope, item: { document, entries, }, })
    }
    1 =>
      PlanningMilestone({
        workspace,
        scope,
        item: {
          document,
          id: if self.pick(10, 2) == 0 {
            None
          } else {
            Some("beta")
          },
          target: if self.pick(11, 2) == 0 {
            None
          } else {
            Some("2027-01")
          },
          conditions: [self.text(12)],
          workstream: if self.pick(13, 2) == 0 {
            None
          } else {
            Some(self.planning_link(14))
          },
          products: [self.planning_link(17)],
          roadmaps: ["kb/plans:/q1.md"],
          status: match self.pick(20, 4) {
            0 => Open
            1 => Overdue
            2 => Reached
            _ => Unknown
          },
          outcome: if self.pick(21, 2) == 0 {
            None
          } else {
            Some({
              status: match self.pick(22, 4) {
                0 => Unknown
                1 => Achieved
                2 => PartiallyAchieved
                _ => NotAchieved
              },
              producer: "pm:alex",
              recorded_at: self.time(23),
              summary: self.text(25),
            })
          },
          work: self.planning_work(26),
          counterparts: self.planning_counterparts(28),
          attached: [],
        },
      })
    _ =>
      PlanningWorkstream({
        workspace,
        scope,
        item: {
          title: self.text(10),
          id: if self.pick(11, 2) == 0 {
            None
          } else {
            Some("work-intake")
          },
          document: if self.pick(12, 2) == 0 {
            None
          } else {
            Some(document)
          },
          kind: if self.pick(13, 2) == 0 {
            None
          } else {
            Some(Workstream)
          },
          work: self.planning_work(26),
        },
      })
  }
}

///|
/// The records of the dictionary commands, which `kind` chooses.
fn RecordCase::dictionary_record(
  self : RecordCase,
  kind : Int32,
) -> @output.Record {
  let count = (i : Int32) => {
    @output.Count::of_length(Array::make(self.pick(i, 50), 0))
  }
  match kind {
    0 =>
      DictionaryTerm({
        iri: self.text(1),
        label: self.text(2),
        kind: match self.pick(3, 3) {
          0 => Concept
          1 => Class
          _ => Property
        },
        deprecated: self.pick(4, 2) == 0,
        alt_labels: ReadOnlyArray::from_array(
          Array::makei(self.pick(5, 3), i => self.text(6 + i)),
        ),
        origin: match self.pick(9, 4) {
          0 => Local
          1 => Mount
          2 => Bundle
          _ => Intrinsic
        },
        graph: self.text(10),
        definition: self.text_opt(11),
        replaced_by: ReadOnlyArray::from_array(
          Array::makei(self.pick(13, 3), i => self.text(14 + i)),
        ),
        file: self.text_opt(17),
      })
    1 =>
      DictionaryWrite({
        file: self.text(1),
        changed: self.pick(2, 2) == 0,
        change: match self.pick(3, 4) {
          0 => Add(iri=self.text(4), label=self.text(5))
          1 =>
            Alias(iri=self.text(4), label=self.text(5), alt_label=self.text(6))
          2 =>
            Deprecate(
              iri=self.text(4),
              label=self.text(5),
              replaced_by=self.text_opt(6),
            )
          _ => Format(canonical=self.pick(4, 2) == 0)
        },
      })
    2 =>
      DictionaryFinding({
        file: self.text(1),
        line: @core.LineNumber::LineNumber(1 + self.pick(2, 5000)) catch {
          _ => abort("a line number from 1")
        },
        label: self.text(3),
        kind: if self.pick(4, 2) == 0 {
          Deprecated
        } else {
          NonPreferred
        },
        iri: self.text(5),
        excerpt: self.text(6),
        preferred: if self.pick(7, 2) == 0 {
          None
        } else {
          Some({ label: self.text(8), iri: self.text(9), })
        },
      })
    3 => DictionaryAudit({ files: count(1), findings: count(2), })
    _ => DictionaryProblem({ message: self.text(1), })
  }
}

///|
/// The records of the `mission-control workflow` commands, which `kind` chooses.
fn RecordCase::workflow_record(
  self : RecordCase,
  kind : Int32,
) -> @output.Record {
  let ws = self.workspace_id(1)
  let wf_name = (raw : String) => {
    @app.WireWorkflowName::WireWorkflowName(raw) catch {
      _ => abort("valid workflow name")
    }
  }
  let stage_id = (raw : String) => {
    @app.WireStageId::WireStageId(raw) catch {
      _ => abort("valid stage id")
    }
  }
  let step_id = (raw : String) => {
    @app.WireStepId::WireStepId(raw) catch {
      _ => abort("valid step id")
    }
  }
  let gate_id = (raw : String) => {
    @app.WireGateId::WireGateId(raw) catch {
      _ => abort("valid gate id")
    }
  }
  let floor = (n : Int32) => {
    @app.WireScoreFloor::WireScoreFloor(n) catch {
      _ => abort("valid score floor")
    }
  }
  let iri = (raw : String) => {
    @app.WireIri::WireIri(raw) catch {
      _ => abort("valid iri")
    }
  }
  let source : @app.WireWorkflowSource = match self.pick(2, 3) {
    0 => BuiltIn(wf_name("product-lifecycle-v1"))
    1 => PackFile(".mission-control/workflows/team.yaml")
    _ => Setting(file=".mission-control/workflow.toml", key="preset")
  }
  let layer : @app.WireWorkflowLayer = match self.pick(3, 3) {
    0 => Preset
    1 => PolicyRoot
    _ => Workspace
  }
  let role : @app.WireWorkflowRole = {
    iri: iri("https://mission-control.local/ns/role#developer"),
    label: "Developer",
  }
  let art_kind : @app.WireArtifactKind = {
    iri: iri("https://mission-control.local/ns/artifact#proposal"),
    label: "Proposal",
  }
  let count = (i : Int32) => {
    @output.Count::of_length(Array::make(self.pick(i, 20), 0))
  }
  match kind {
    0 => {
      let pack_kind : @app.WirePackKind = if self.pick(4, 2) == 0 {
        Definition
      } else {
        ChangePack
      }
      let shape : @output.WorkflowPackShape = if self.pick(5, 2) == 0 {
        Summary(stage_count=count(6), nested_count=count(7))
      } else {
        Detail(
          score_floor=if self.pick(8, 2) == 0 { Some(floor(85)) } else { None },
          initial=Some(stage_id("refine")),
          stages=[
            {
              id: stage_id("refine"),
              label: "Refine",
              enabled: Some(true),
              overridable: Some(false),
              requires: [
                {
                  artifact_kind: art_kind,
                  producer: None,
                  overridable: None,
                  waive: false,
                },
              ],
              produces: [],
              stage_steps: [
                {
                  id: step_id("review-step"),
                  label: if pack_kind is ChangePack && self.pick(13, 2) == 0 {
                    None
                  } else {
                    Some("Review")
                  },
                  description: self.text_opt(9),
                  enabled: if pack_kind is ChangePack && self.pick(14, 2) == 0 {
                    None
                  } else {
                    Some(true)
                  },
                  overridable: if pack_kind is ChangePack &&
                    self.pick(15, 2) == 0 {
                    None
                  } else {
                    Some(true)
                  },
                  roles: [role],
                },
              ],
              roles: [role],
              remove_roles: if pack_kind is ChangePack {
                [role]
              } else {
                []
              },
              nested_workflows: [wf_name("openspec-sdlc-v1")],
              remove_workflows: if pack_kind is ChangePack {
                [wf_name("lid-v1")]
              } else {
                []
              },
            },
          ],
          transitions=[
            {
              from: stage_id("refine"),
              to: stage_id("deliver"),
              gate: Some(gate_id("ready")),
            },
          ],
        )
      }
      WorkflowPack({
        workspace: ws,
        name: wf_name("product-lifecycle-v1"),
        title: self.text(10),
        description: self.text_opt(11),
        kind: pack_kind,
        extends: if pack_kind is ChangePack {
          Some(wf_name("openspec-sdlc-v1"))
        } else {
          None
        },
        layer,
        source,
        active: self.pick(12, 2) == 0,
        shape,
      })
    }
    1 => {
      let child_wf = @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
        name=wf_name("openspec-sdlc-v1"),
        title="OpenSpec SDLC",
        score_floor={ value: floor(85), overridable: true, steps: [], },
        stages=[
          {
            id: stage_id("propose"),
            label: "Propose",
            enabled: true,
            overridable: true,
            requires: [],
            produces: [],
            stage_steps: [],
            roles: [],
            nested_workflows: [],
            steps: [],
          },
        ],
        transitions=[],
        children=[],
        gates=[],
        problems=[],
      ) catch {
        _ => abort("valid child workflow")
      }
      let wf = @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
        name=wf_name("product-lifecycle-v1"),
        title=self.text(4),
        score_floor={ value: floor(85), overridable: true, steps: [], },
        stages=[
          {
            id: stage_id("refine"),
            label: "Refine",
            enabled: true,
            overridable: true,
            requires: [],
            produces: [],
            stage_steps: [],
            roles: [],
            nested_workflows: [],
            steps: [],
          },
          {
            id: stage_id("deliver"),
            label: "Deliver",
            enabled: true,
            overridable: true,
            requires: [],
            produces: [],
            stage_steps: [
              {
                id: step_id("build"),
                label: "Build",
                description: None,
                enabled: true,
                overridable: true,
                roles: [role],
                steps: [],
              },
            ],
            roles: [role],
            nested_workflows: [wf_name("openspec-sdlc-v1")],
            steps: [],
          },
        ],
        transitions=[
          {
            from: stage_id("refine"),
            to: stage_id("deliver"),
            gate: Some(gate_id("ready")),
          },
        ],
        children=[{ name: wf_name("openspec-sdlc-v1"), workflow: child_wf, }],
        gates=[],
        problems=if self.pick(5, 2) == 0 {
          []
        } else {
          [
            {
              code: match self.pick(6, 4) {
                0 => NestedWorkflowUnknown
                1 => NestedWorkflowCycle
                2 => NestedWorkflowLimitExceeded
                _ => Unknown("FutureCode")
              },
              message: self.text(7),
              source: Some(source),
            },
          ]
        },
      ) catch {
        _ => abort("valid workflow")
      }
      WorkflowEffective({
        workspace: ws,
        workflow: wf,
        applied: [{ layer, source, name: wf_name("product-lifecycle-v1"), }],
      })
    }
    2 =>
      WorkflowFinding({
        pack: self.text_opt(4),
        stage: self.text_opt(5),
        code: "workflow-nested-cycle",
        message: self.text(6),
        source: if self.pick(7, 2) == 0 {
          Some(source)
        } else {
          None
        },
      })
    _ => {
      let findings_count = count(4)
      WorkflowValidation({
        workspace: ws,
        packs_checked: count(5),
        findings: findings_count,
        valid: findings_count.to_int() == 0,
      })
    }
  }
}

///|
/// The records of the `mission-control intent` commands, which `kind` chooses.
fn RecordCase::intent_sync_record(
  self : RecordCase,
  kind : Int32,
) -> @output.Record {
  let ws = self.workspace_id(1)
  let fw = if self.pick(2, 2) == 0 {
    @app.AdapterId::openspec()
  } else {
    @app.AdapterId::superpowers()
  }
  let link : @app.WireSyncLink = {
    product_urn: "urn:mc:product:billing",
    intent_id: "billing-alerts",
    product_path: "kb/billing/alerts.md",
    portable_uri: "mc-intent:urn:mc:product:billing/billing-alerts?path=kb%2Fbilling%2Falerts.md",
    framework: fw,
    target_workspace: "billing-service",
    origin_path: "openspec/changes/add-billing-alerts",
    product_fingerprint: "fnv1a64:0123456789abcdef",
    framework_fingerprint: "fnv1a64:fedcba9876543210",
  }
  let drift : @app.WireDriftState = match self.pick(3, 7) {
    0 => InSync
    1 => ProductChanged
    2 => FrameworkChanged
    3 => BothChanged
    4 => MissingProduct
    5 => MissingFramework
    _ => PeerWorkspaceUnavailable(uri=link.portable_uri, reason=self.text(4))
  }
  let role : @app.WireSyncWorkspaceRole = if self.pick(5, 2) == 0 {
    ProductWorkspace
  } else {
    FrameworkWorkspace
  }
  let write_kind : @app.WirePlannedWriteKind = if self.pick(6, 2) == 0 {
    CreateFile
  } else {
    UpdateFile
  }
  let writes : ReadOnlyArray[@app.WirePlannedFileWrite] = [
    {
      workspace_role: role,
      path: "openspec/changes/add-billing-alerts/proposal.md",
      write_kind,
      content: self.text(7),
    },
  ]
  let expected_tokens : ReadOnlyArray[@app.WireExpectedFileToken] = [
    {
      workspace_role: role,
      path: "openspec/changes/add-billing-alerts/proposal.md",
      expected_digest: if self.pick(8, 2) == 0 {
        None
      } else {
        Some("fnv1a64:0123456789abcdef:42")
      },
    },
  ]
  match kind {
    0 =>
      IntentSyncStatus({
        workspace: ws,
        item: {
          link,
          drift,
          current_product_fingerprint: self.text_opt(9),
          current_framework_fingerprint: self.text_opt(10),
          product_exact_digest: self.text_opt(11),
          framework_exact_digest: self.text_opt(12),
          relocated_product_path: self.text_opt(13),
          relocation_candidate: self.text_opt(14),
        },
      })
    1 =>
      IntentSyncPlan({
        workspace: ws,
        operation: match self.pick(9, 3) {
          0 => "adopt"
          1 => "materialize"
          _ => "reconcile"
        },
        link,
        drift: if self.pick(10, 2) == 0 {
          None
        } else {
          Some(drift)
        },
        draft_digest: if self.pick(11, 2) == 0 {
          None
        } else {
          Some("fnv1a64:7b2e19c4081a3d55:412")
        },
        product_exact_digest: self.text_opt(12),
        framework_exact_digest: self.text_opt(13),
        writes,
        expected_tokens,
        approval_required: self.pick(14, 2) == 0,
        dry_run: self.pick(15, 2) == 0,
      })
    2 =>
      IntentSyncConflict({
        workspace: ws,
        product_path: link.product_path,
        conflict: {
          section: match self.pick(9, 3) {
            0 => Purpose
            1 => Scope
            _ => Requirements
          },
          summary: self.text(10),
          product_excerpt: self.text(11),
          framework_excerpt: self.text(12),
        },
      })
    _ =>
      IntentSyncResult({
        workspace: ws,
        operation: match self.pick(9, 3) {
          0 => "adopt"
          1 => "materialize"
          _ => "reconcile"
        },
        link,
        written_files: [
          "kb/billing/alerts.md", "openspec/changes/add-billing-alerts/proposal.md",
        ],
        draft_digest: self.text_opt(10),
      })
  }
}

///|
fn RecordCase::delivery_live_run(self : RecordCase) -> @output.Record {
  let project = self.project_id(30)
  let run_id = @app.LiveRunId(["lr-1", "lr-wave-a", "RunA"][self.pick(1, 3)]) catch {
    _ => panic()
  }
  let workflow = @app.WireWorkflowName(
    ["standard-flow", "campaign-flow"][self.pick(2, 2)],
  ) catch {
    _ => panic()
  }
  let stage = @app.WireStageId(
    ["propose", "implement", "review"][self.pick(3, 3)],
  ) catch {
    _ => panic()
  }
  let step : @app.WireStepId? = if self.pick(4, 2) == 0 {
    None
  } else {
    Some(
      @app.WireStepId(["design", "check"][self.pick(5, 2)]) catch {
        _ => panic()
      },
    )
  }
  let branch = @app.LineName("feat/live-runs") catch { _ => panic() }
  let binding = @app.LiveRunBinding(level=Change, branch~) catch {
    _ => panic()
  }
  let digest = @app.WorkflowDigest(
    "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  ) catch {
    _ => panic()
  }
  let status : @app.LiveRunStatus = match self.pick(6, 4) {
    0 => Active
    1 => Blocked
    2 => Completed
    _ => Cancelled
  }
  let ts = self.time(7)
  let summary : @app.LiveRunSummary = {
    project,
    run_id,
    binding,
    workflow,
    workflow_digest: digest,
    stage,
    step,
    status,
    version: (self.pick(8, 20) + 1).to_int64(),
    open_blocked_count: 0,
    audit_count: self.pick(9, 10) + 1,
    last_model_audit: None,
    created_at: ts,
    updated_at: ts,
  }
  DeliveryLiveRun(@output.DeliveryLiveRunRecord::from_summary(summary))
}

///|
fn RecordCase::delivery_run_audit(self : RecordCase) -> @output.Record {
  let project = self.project_id(30)
  let run_id = @app.LiveRunId("lr-audit-1") catch { _ => panic() }
  let ts = self.time(2)
  let detail : @app.LiveRunAuditDetail = match self.pick(1, 3) {
    0 => RunCompleted
    1 => RunCancelled(reason=self.text_opt(3))
    _ =>
      StageAdvanced(
        from_stage=@app.WireStageId("propose") catch { _ => panic() },
        to_stage=@app.WireStageId("implement") catch { _ => panic() },
        step=None,
        gate_satisfied=None,
      )
  }
  DeliveryRunAudit({
    project,
    run_id,
    entry: {
      sequence: (self.pick(4, 100) + 1).to_int64(),
      recorded_at: ts,
      detail,
    },
  })
}

///|
fn RecordCase::trigger_record(self : RecordCase) -> @output.Record {
  let request = @app.ActionItemId("trigger-1-0") catch { _ => panic() }
  let digest = @app.RevisionId("a".repeat(64)) catch { _ => panic() }
  let key = @app.TriggerKey("flow/budget") catch { _ => panic() }
  let detail : @app.TriggerDetail = match self.pick(1, 6) {
    5 =>
      Adoption({
        previous: "unbound",
        definition: self.text(3),
        obsolete: [request],
        in_flight: [],
        permitted: self.pick(2, 2) == 0,
        issued: self.time(4),
        review: digest,
      })
    4 =>
      Evaluation({
        matches: true,
        conditions: "unknown",
        operation: key,
        policy: "automatic",
        rights: [key],
        missing: [],
        paused: false,
        request: if self.pick(3, 2) == 0 {
          None
        } else {
          Some(request)
        },
      })
    0 =>
      Definition({
        overview: None,
        workflow: @app.WireWorkflowName("flow") catch {
          _ => panic()
        },
        paused: self.pick(2, 2) == 0,
        definition: self.text_opt(3),
      })
    1 =>
      Activity({
        audit: None,
        request,
        at: self.time(2),
        status: "passed",
        reason: self.text_opt(4),
        answer: None,
      })
    2 =>
      Approval({
        request,
        review: digest,
        worker: digest,
        destination: digest,
        expires: self.time(3),
        operation: key,
      })
    _ =>
      Action({ request, question: self.pick(2, 2) == 0, text: self.text(3), })
  }
  TriggerEntry({
    project: self.project_id(30),
    run: @app.LiveRunId("lr-trigger") catch {
      _ => panic()
    },
    rule: key,
    revision: @app.WorkflowDigest("sha256:" + digest.to_string()) catch {
      _ => panic()
    },
    detail,
  })
}

///|
fn RecordCase::record(self : RecordCase) -> @output.Record {
  match self.pick(0, 85) {
    0 =>
      Finding({
        severity: self.severity(1),
        rule: self.rule(2),
        subject: self.subject(3),
        line: if self.pick(6, 2) == 0 {
          None
        } else {
          Some(self.pick(7, 1000) + 1)
        },
        message: self.text(8),
        hint: self.text_opt(9),
      })
    1 =>
      Summary({
        errors: @output.Count::of_length(Array::make(self.pick(1, 50), 0)),
        warnings: @output.Count::of_length(Array::make(self.pick(2, 50), 0)),
        info: @output.Count::of_length(Array::make(self.pick(3, 50), 0)),
        fails: self.pick(4, 2) == 0,
        checked: @output.Count::of_length(Array::make(self.pick(5, 500), 0)),
      })
    2 =>
      Rule({
        name: self.rule(1),
        severity: self.severity(2),
        default_severity: self.severity(3),
        source: self.text(4),
        layer: self.text(5),
        overridable: self.pick(6, 2) == 0,
        replaces: if self.pick(7, 2) == 0 {
          None
        } else {
          Some(self.rule(8))
        },
        description: self.text_opt(9),
      })
    3 =>
      Profile({
        name: self.text(1),
        description: self.text(2),
        keys: ReadOnlyArray::from_array(
          Array::makei(self.pick(3, 3), j => self.text(4 + j)),
        ),
        rules: ReadOnlyArray::from_array(
          Array::makei(self.pick(5, 3), j => self.rule(6 + j)),
        ),
      })
    4 =>
      Test({
        pack: self.text(1),
        fixture: self.text(2),
        missing: ReadOnlyArray::from_array(self.expected(3)),
        unexpected: ReadOnlyArray::from_array(self.expected(13)),
        error: self.text_opt(20),
      })
    5 =>
      Setting({
        key: self.text(1),
        value: match self.pick(2, 4) {
          0 => Json::string(self.text(3))
          1 => Json::boolean(true)
          2 => Json::array([Json::string(self.text(4))])
          _ => Json::null()
        },
        origin: self.text(5),
      })
    6 =>
      WebReady({
        instance: self.instance(1),
        version: self.server_version(2),
        address: self.address(5),
        link: self.text(6),
        project: self.project(7),
      })
    7 =>
      ServerStatus({
        instance: self.instance(1),
        version: self.server_version(2),
        address: self.address(5),
        views: @output.Count::of_length(Array::make(self.pick(6, 50), 0)),
      })
    8 =>
      ServerStopped({
        instance: self.instance(1),
        was_running: self.pick(2, 2) == 0,
      })
    9 =>
      Project({
        id: self.project_id(1),
        title: self.project_title(2),
        caption: self.project_caption_opt(3),
        name: self.text(4),
        backend: self.backend(5),
        path: self.text(6),
        folder: if self.pick(7, 2) == 0 {
          Present
        } else {
          Missing
        },
        added: self.time(8),
        opened: if self.pick(10, 2) == 0 {
          None
        } else {
          Some(self.time(11))
        },
      })
    10 =>
      ProjectRemoved({
        id: self.project_id(1),
        name: self.text(2),
        path: self.text(3),
      })
    11 =>
      DesktopStarted({
        instance: self.instance(1),
        version: self.server_version(2),
        address: self.address(5),
        project: self.project(6),
      })
    12 =>
      DesktopInstalled({
        instance: self.instance(1),
        version: if self.pick(2, 2) == 0 {
          None
        } else {
          Some(self.server_version(3))
        },
        program: self.text(4),
        changed: self.pick(5, 2) == 0,
        replaced: if self.pick(6, 2) == 0 {
          None
        } else {
          Some(self.server_version(7))
        },
      })
    13 =>
      Workspace({
        id: self.workspace_id(1),
        project: self.project_id(2),
        name: self.workspace_name(3),
        backend: self.backend(4),
        folder: if self.pick(5, 2) == 0 {
          Present
        } else {
          Missing
        },
        position: self.position(6),
        path: self.text(7),
        opened: if self.pick(8, 2) == 0 {
          None
        } else {
          Some(self.time(9))
        },
        is_default: self.pick(11, 2) == 0,
      })
    14 => {
      let ws_id = self.workspace_id(1)
      let src_id = @app.SourceId("urn:mc:src:openspec-a1b2c3d4") catch {
        _ => panic()
      }
      let name = @app.SourceName("org-kb") catch { _ => panic() }
      let origin = @app.ConfigOrigin("/code/payments/mission-control.toml") catch {
        _ => panic()
      }
      let source : @app.WorkspaceSource = match self.pick(2, 3) {
        0 =>
          InTree({
            id: src_id,
            name,
            adapter: @app.AdapterId::openspec(),
            role: Intent,
            location: if self.pick(3, 2) == 0 {
              WorkspaceRoot
            } else {
              Subpath(@app.TreePath("openspec") catch { _ => panic() })
            },
            path: "/code/payments/openspec",
            access: ReadWrite,
            status: match self.pick(4, 3) {
              0 => Available
              1 => EscapesWorkspace
              _ => Unavailable(self.text(5))
            },
          })
        1 =>
          Mounted(
            Resolved({
              id: src_id,
              name,
              kind: @app.MountKind::folder(),
              role: KnowledgeBase,
              target: "/org/pci-kb",
              resolved_path: "/org/pci-kb",
              access: if self.pick(3, 2) == 0 {
                ReadOnly
              } else {
                ReadWrite
              },
              trust: match self.pick(4, 4) {
                0 => ProjectMount
                1 => LocalMount
                2 => UserMount
                _ => SystemMount
              },
              origin,
              status: match self.pick(5, 3) {
                0 => Available
                1 => Missing
                _ => Unavailable(self.text(6))
              },
            }),
          )
        _ =>
          Mounted(
            Refused({
              id: src_id,
              name,
              kind: if self.pick(3, 2) == 0 {
                None
              } else {
                Some(@app.MountKind::folder())
              },
              role: if self.pick(4, 2) == 0 {
                None
              } else {
                Some(Dictionary)
              },
              target: self.text_opt(5),
              trust: ProjectMount,
              origin,
              reason: match self.pick(6, 6) {
                0 =>
                  InvalidPath(
                    InvalidTreePath(text="../secrets", rule=PathTraversal),
                  )
                1 => WriteAccessNotAllowed
                2 => EscapesWorkspace
                3 => ShadowsTrustedMount
                4 =>
                  UnknownMountKind(@app.MountKind("s3") catch { _ => panic() })
                _ => InvalidEntry(self.text(7))
              },
            }),
          )
      }
      WorkspaceSource({ workspace: ws_id, source, })
    }
    15 => {
      let ws_id = self.workspace_id(1)
      let origin = @app.ConfigOrigin("/code/payments/mission-control.toml") catch {
        _ => panic()
      }
      let container : @app.BundleContainer = if self.pick(4, 2) == 0 {
        Workspace
      } else {
        Mount(
          @app.SourceId("urn:mc:src:org-kb-0a1b2c3d") catch {
            _ => panic()
          },
        )
      }
      let strategy = match self.pick(5, 3) {
        0 => @app.StrategyId::declared()
        1 => @app.StrategyId::okf_scan()
        _ => @app.StrategyId::legacy()
      }
      let problem : @app.SourceProblem = match self.pick(2, 8) {
        0 => ConfigReadFailed(origin~, reason=self.text(3))
        1 => ConfigParseFailed(origin~, reason=self.text(3))
        2 => ConfigTooLarge(origin~)
        3 => InvalidBundleEntry(origin~, name="fx", reason=self.text(3))
        4 =>
          InvalidDiscoverySetting(origin~, key="okf_scan", reason=self.text(3))
        5 =>
          DiscoveryLimitReached(
            strategy~,
            container~,
            limit=match self.pick(3, 3) {
              0 => Folders(8192)
              1 => Depth(32)
              _ => Names(64)
            },
          )
        6 =>
          DiscoveryScopeUnreadable(strategy~, container~, reason=self.text(3))
        _ =>
          InvalidMountName(
            origin~,
            name="Bad Name",
            rule=match self.pick(3, 4) {
              0 => Empty
              1 => TooLong
              2 => InvalidStart
              _ => InvalidChar
            },
          )
      }
      WorkspaceSourceProblem({ workspace: ws_id, problem, })
    }
    16 =>
      DoctorCheck({
        id: self.text(1),
        category: self.text(2),
        status: match self.pick(3, 3) {
          0 => Pass
          1 => Warn
          _ => Fail
        },
        summary: self.text(4),
        remediation: self.text_opt(5),
      })
    17 => {
      let passed = @output.Count::of_length(Array::make(self.pick(1, 20), 0))
      let warned = @output.Count::of_length(Array::make(self.pick(2, 20), 0))
      let failed = @output.Count::of_length(Array::make(self.pick(3, 20), 0))
      DoctorSummary({ passed, warned, failed, ok: self.pick(4, 2) == 0, })
    }
    18 =>
      TokenIssued({
        instance: self.instance(1),
        version: self.server_version(2),
        address: self.address(5),
        code: @core.AccessCode("4829-1037") catch {
          _ => abort("valid access code")
        },
        expires_in_seconds: @output.Count::of_length(
          Array::make(self.pick(6, 50), 0),
        ),
        copied: self.pick(7, 2) == 0,
      })
    19 => self.delivery_run()
    20 => self.delivery_parked_run()
    21 => self.delivery_live_run()
    22 => self.delivery_run_audit()
    23 => self.product_record()
    24 => self.product_mutation_record()
    25 => self.product_trash_record()
    26 => self.dictionary_record(0)
    27 => self.dictionary_record(1)
    28 => self.dictionary_record(2)
    29 => self.dictionary_record(3)
    30 => self.dictionary_record(4)
    31 => self.workflow_record(0)
    32 => self.workflow_record(1)
    33 => self.workflow_record(2)
    34 => self.workflow_record(3)
    35 => self.intent_sync_record(0)
    36 => self.intent_sync_record(1)
    37 => self.intent_sync_record(2)
    38 => self.intent_sync_record(3)
    39 =>
      ToolSummary({
        id: "read_scorecard",
        description: self.text(1),
        effect: match self.pick(2, 4) {
          0 => ReadOnly
          1 => WorkspaceMutation
          2 => DestructiveMutation
          _ => AdminOrControl
        },
        scope: match self.pick(3, 3) {
          0 => WorkspaceScoped
          1 => ProjectScoped
          _ => InstanceScoped
        },
        exposure: match self.pick(4, 3) {
          0 => HostedAndExternal
          1 => ExternalOnly
          _ => InternalRpcOnly
        },
        namespace_name: "scorecard",
        tags: ["scorecard", "read"],
      })
    40 => {
      let is_ts = self.pick(5, 2) == 1
      ToolDescription({
        id: "read_scorecard",
        description: self.text(1),
        effect: ReadOnly,
        scope: WorkspaceScoped,
        exposure: HostedAndExternal,
        namespace_name: "scorecard",
        tags: ["scorecard", "read"],
        format: if is_ts {
          TypeScript
        } else {
          JsonSchema
        },
        json_schema: if is_ts {
          None
        } else {
          Some(Json::object({ "type": Json::string("object") }))
        },
        typescript_decl: if is_ts {
          Some("export function readScorecard(input: {}): Promise<unknown>;")
        } else {
          None
        },
      })
    }
    45 => DryReport(sample_assessment())
    46 => self.product_capability_record()
    47 => self.product_policy_baseline_record()
    48 => {
      let project = self.project_id(30)
      let ts = self.time(2)
      let discovery_id = @app.WireDiscoveryId("offline-search") catch {
        _ => panic()
      }
      let title = @app.WireDiscoveryTitle("Offline Search") catch {
        _ => panic()
      }
      let producer = @app.WireProducerRef("researcher:maya") catch {
        _ => panic()
      }
      let source_ref = @app.WireSourceRef("notes/offline-search.md") catch {
        _ => panic()
      }
      let rationale = @app.WireRationale("Field engineers lose signal") catch {
        _ => panic()
      }
      let lifecycle : @app.WireDiscoveryLifecycle = match self.pick(1, 3) {
        0 => Active
        1 => Deferred(rationale~, producer~, deferred_at=ts)
        _ => Withdrawn(rationale~, producer~, withdrawn_at=ts)
      }
      let freshness : @app.WireLedgerFreshness = {
        local_sequence: (self.pick(3, 10) + 1).to_int64(),
        journal_configured: false,
        publication_state: LocalOnly,
        verified_at: ts,
      }
      if self.pick(4, 2) == 0 {
        let summary : @app.WireLedgerDiscoverySummary = {
          project,
          discovery_id,
          title,
          lifecycle,
          current_revision: None,
          latest_handoff_revision: None,
          revision_count: 0,
          handoff_count: 0,
          freshness,
          created_at: ts,
          updated_at: ts,
        }
        WorkflowLedgerDiscovery(
          @output.WorkflowLedgerDiscoveryRecord::from_summary(summary),
        )
      } else {
        let detail : @app.WireLedgerDiscoveryDetail = {
          project,
          discovery_id,
          title,
          producer,
          source_ref,
          rationale,
          lifecycle,
          revisions: [],
          handoffs: [],
          decisions: [],
          freshness,
          created_at: ts,
          updated_at: ts,
        }
        WorkflowLedgerDiscovery(
          @output.WorkflowLedgerDiscoveryRecord::from_detail(detail),
        )
      }
    }
    77 => self.planning_record(0)
    78 => self.planning_record(1)
    79 => self.planning_record(2)
    67 =>
      WorkActions({
        id: None,
        actions: {
          url: "https://github.com/example/calendar/actions/runs/9001/attempts/1",
          repository_id: "9007199254740993",
          run_id: "9001",
          attempt: "1",
          workflow_id: "8",
          name: "Calendar",
          head_sha: "a".repeat(40),
          status: "completed",
          conclusion: "failure",
          confirmation: Some(self.pick(0, 10).to_string().repeat(64)),
        },
        observed_at: self.time(2),
        promotion: None,
        delivery: None,
      })
    66 =>
      WorkDiscussion({
        id: None,
        discussion: {
          url: "https://github.com/example/calendar/discussions/73",
          node_id: "D_73",
          title: "Quiet hours",
          answered: self.pick(1, 2) == 0,
        },
        observed_at: self.time(2),
        promotion: None,
        delivery: None,
      })
    65 =>
      WorkItem({
        id: None,
        issue: {
          url: "https://github.com/example/calendar/issues/42",
          node_id: "I_42",
          title: "Calendar",
          state: "open",
        },
        observed_at: self.time(2),
        promotion: None,
        delivery: None,
      })
    49 => {
      let verification : @app.DecisionReplayVerification = match
        self.pick(1, 4) {
        0 => Verified
        1 =>
          PolicyVersionMismatch(
            recorded="fnv1a64:0000000000000001",
            current="fnv1a64:0000000000000002",
          )
        2 =>
          InputDigestMismatch(
            recorded="fnv1a64:0000000000000003",
            computed="fnv1a64:0000000000000004",
          )
        _ => VerdictDrift(details=["allow drifted"])
      }
      DecisionReplay({
        item_slug: self.text_opt(2),
        verification,
        evidence: {
          policy_id: "mc.decisions/1",
          policy_digest: "fnv1a64:1111111111111111",
          input_digest: "fnv1a64:2222222222222222",
          canonical_input_json: "{\"score\":95}",
          allow: self.pick(3, 2) == 0,
          advisory_only_dry: true,
          mandatory_checks: [
            {
              name: "Review Approvals",
              rego_rule: "data.mc.decisions.approvals_ok",
              passed: true,
              mandatory: true,
              detail: "Satisfied",
            },
          ],
          advisory_checks: [
            {
              name: "DRY Review Decision Requested",
              rego_rule: "data.mc.decisions.dry_decision_requested",
              passed: false,
              mandatory: false,
              detail: "No actionable DRY findings.",
            },
          ],
          blocking_reasons: [],
          advisory_reasons: [],
          reviews_summary: {
            configured: true,
            problem_count: 0,
            required_count: 1,
            satisfied_count: 1,
            pending_count: 0,
            blocked_count: 0,
            approvals_complete: true,
            effective_tier: 2,
            missing_approvals: [],
          },
        },
      })
    }
    41 =>
      ToolResult({
        tool: "app_info",
        result: Json::object({ "ok": Json::boolean(true) }),
      })
    44 =>
      TriggerEdit({
        draft: {
          workspace: {
            project: self.project_id(30),
            workspace: self.workspace_id(1),
          },
          workflow: @app.WireWorkflowName("build") catch {
            _ => panic()
          },
          file: ".mission-control/workflows/build.yaml",
          policy_root: self.pick(3, 2) == 0,
          create: self.pick(2, 2) == 0,
          definition: self.text(3),
        },
        rule: @app.TriggerKey("build/lint") catch {
          _ => panic()
        },
        previous: self.text(5),
        effective: self.text(6),
        revision: @app.WorkflowDigest("sha256:" + "a".repeat(64)) catch {
          _ => panic()
        },
        line: 2,
        removed: self.text(7),
        inserted: self.text(8),
        permitted: self.pick(4, 2) == 0,
        issued: self.time(3),
        review: @app.RevisionId("a".repeat(64)) catch {
          _ => panic()
        },
      })
    42 => self.trigger_record()
    43 =>
      TriggerReceipt({
        reference: @app.RevisionId("b".repeat(64)) catch {
          _ => panic()
        },
        at: self.time(1),
      })
    50 => {
      let project = self.project_id(31)
      let ts = self.time(2)
      let freshness : @app.WireLedgerFreshness = {
        local_sequence: 3L,
        journal_configured: false,
        publication_state: LocalOnly,
        verified_at: ts,
      }
      let prov : @app.WireObservationProvenance = {
        producer: @app.WireProducerRef("pm:alex") catch {
          _ => panic()
        },
        source: @app.WireSourceAuthorityId("github.com") catch {
          _ => panic()
        },
        source_revision: @app.WireSourceRevision("rev-1") catch {
          _ => panic()
        },
        observed_at: ts,
        effective_at: None,
        rationale: @app.WireRationale("Verified in law") catch {
          _ => panic()
        },
      }
      let pr_ref : @app.WirePullRequestRef = {
        project,
        forge: @app.WireForgeHost("github.com") catch {
          _ => panic()
        },
        repository: @app.WireRepositorySlug("acme/search-lib") catch {
          _ => panic()
        },
        number: @app.WirePullRequestNumber(12) catch {
          _ => panic()
        },
      }
      let rel_ref : @app.WireReleaseRef = {
        project,
        forge: @app.WireForgeHost("github.com") catch {
          _ => panic()
        },
        repository: @app.WireRepositorySlug("acme/search-cli") catch {
          _ => panic()
        },
        tag: @app.WireReleaseTag("v1.4.0") catch {
          _ => panic()
        },
      }
      let rev_ref : @app.WireDiscoveryRevisionRef = {
        project,
        discovery_id: @app.WireDiscoveryId("offline-search") catch {
          _ => panic()
        },
        revision: @app.WireRevisionNumber(3) catch {
          _ => panic()
        },
      }
      let run_id = @app.LiveRunId("run-1") catch { _ => panic() }
      let view : @app.WireLedgerLinksView = {
        project,
        efforts: [
          {
            fact_id: @app.WireFactId("f-eff-1") catch {
              _ => panic()
            },
            project,
            effort_id: @app.WireEffortId("camp-offline") catch {
              _ => panic()
            },
            effort_kind: Campaign,
            title: @app.WireDiscoveryTitle("Offline Search Campaign") catch {
              _ => panic()
            },
            provenance: prov,
            distinct_work_item_count: 1,
            distinct_run_count: 1,
            distinct_pull_request_count: 1,
            distinct_merged_pr_count: 0,
            linked_runs: [run_id],
            linked_pull_requests: [pr_ref.to_entity_ref()],
          },
        ],
        links: [
          {
            fact_id: @app.WireFactId("f-lnk-1") catch {
              _ => panic()
            },
            link_id: @app.WireLinkId("l-1") catch {
              _ => panic()
            },
            from_ref: LiveRun(project~, run_id~),
            to_ref: pr_ref.to_entity_ref(),
            relation: ProducesArtifact,
            lifecycle: Active,
            provenance: prov,
          },
        ],
        observations: [
          {
            fact_id: @app.WireFactId("f-obs-1") catch {
              _ => panic()
            },
            observation: PullRequestStateObserved(
              pr=pr_ref,
              state=Open,
              authoritative=true,
            ),
            provenance: prov,
            disputed: false,
          },
        ],
        discrepancies: [
          {
            subject: pr_ref.to_entity_ref(),
            claim_fact_id: @app.WireFactId("f-claim-1") catch {
              _ => panic()
            },
            authoritative_fact_id: Some(
              @app.WireFactId("f-obs-1") catch {
                _ => panic()
              },
            ),
            reason: "Claim conflicts with forge",
            can_authorize_gate: false,
          },
        ],
        corrections: [
          {
            fact_id: @app.WireFactId("f-corr-1") catch {
              _ => panic()
            },
            corrects_fact: @app.WireFactId("f-claim-1") catch {
              _ => panic()
            },
            resolution: Disputed(
              authoritative_fact=Some(
                @app.WireFactId("f-obs-1") catch {
                  _ => panic()
                },
              ),
            ),
            provenance: prov,
          },
        ],
        release_outcomes: [
          {
            release: rel_ref,
            delivered_revision: Some(rev_ref),
            outcome: Unknown,
            feedback_discoveries: [
              @app.WireDiscoveryId("battery-indexing") catch {
                _ => panic()
              },
            ],
          },
        ],
        freshness,
      }
      WorkflowLedgerLinks(@output.WorkflowLedgerLinksRecord::from_view(view))
    }
    51 => {
      let project = self.project_id(32)
      let workspace = @app.WorkspaceId("urn:mc:ws:main-11223344") catch {
        _ => panic()
      }
      let ts = self.time(3)
      let preview : @app.WirePublicationPreview = {
        project,
        branch: @app.WireJournalBranchName::default_branch(),
        workspace,
        selection: AllEligible,
        selection_digest: @app.WirePreviewDigest("sha256:" + "a".repeat(64)) catch {
          _ => panic()
        },
        batches: [
          {
            export_id: @app.WireExportId("exp-0123456789abcdef") catch {
              _ => panic()
            },
            stream_id: "wf/p_11223344/d/offline-search",
            base_version: None,
            base_digest: "0".repeat(64),
            facts: [
              {
                export_event_id: "exp:disc-1",
                local_fact_id: @app.WireFactId("disc-1") catch {
                  _ => panic()
                },
                local_stream: "d_offline-search",
                local_sequence: 1L,
                fact_kind: "DiscoveryPublished",
                summary: "discovery offline-search (Offline Search)",
              },
            ],
            payload_bytes: 128,
          },
        ],
        excluded: [
          {
            local_stream: "d_offline-search",
            local_sequence: 2L,
            fact_id: @app.WireFactId("rev-draft-1") catch {
              _ => panic()
            },
            reason: LocalDraft,
            detail: "Draft revision stays private",
          },
        ],
        already_published_count: 0,
        already_pending_count: 0,
        verified_at: ts,
      }
      WorkflowLedgerPublicationPreview(
        @output.WorkflowLedgerPublicationPreviewRecord::from_preview(preview),
      )
    }
    52 => {
      let project = self.project_id(33)
      let ts = self.time(4)
      let cid = @app.WireGitCommitId("b".repeat(40)) catch { _ => panic() }
      let exp_id = @app.WireExportId("exp-0123456789abcdef") catch {
        _ => panic()
      }
      let status : @app.WirePublicationStatusView = {
        project,
        journal: Configured(branch=@app.WireJournalBranchName::default_branch()),
        adapter: Available,
        publication_state: Published,
        published_commit_id: Some(cid),
        published_stream_count: 1,
        published_fact_count: 2,
        pending_export_ids: [],
        conflicts: [
          {
            export_id: exp_id,
            stream_id: "wf/p_11223344/d/offline-search",
            observed_version: Some(1L),
            observed_digest: "c".repeat(64),
            reason: Incompatible,
            local_fact_ids: [
              @app.WireFactId("withdraw-2") catch {
                _ => panic()
              },
            ],
          },
        ],
        receipts: [
          {
            export_id: exp_id,
            stream_id: "wf/p_11223344/d/offline-search",
            state: Published(
              commit_id=Some(cid),
              tail_version=1L,
              tail_digest="c".repeat(64),
            ),
            local_fact_ids: [@app.WireFactId("disc-1") catch { _ => panic() }],
          },
        ],
        verified_at: ts,
      }
      WorkflowLedgerPublicationStatus(
        @output.WorkflowLedgerPublicationStatusRecord::from_status(status),
      )
    }
    53 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let freshness : @app.WireReportFreshness = {
        scope: Private,
        index_backend: Sqlite,
        projection_schema_version: 1,
        coverage: Complete,
        published_commit_id: None,
        stream_progress: [
          LocalStream(
            stream=@app.WireStreamKey("d_offline-search") catch { _ => panic() },
            sequence=@app.WireStreamPosition(4L) catch { _ => panic() },
          ),
        ],
        pending_conflicts: [],
        set_aside_records: 0,
        set_aside_discoveries: 0,
        verified_at: ts,
      }
      WorkflowLedgerReportHandoffs({
        project,
        filter_discovery: Some(
          @app.WireDiscoveryId("offline-search") catch {
            _ => panic()
          },
        ),
        ready_backlog: [
          {
            discovery_id: @app.WireDiscoveryId("offline-search") catch {
              _ => panic()
            },
            title: @app.WireDiscoveryTitle("Offline Search") catch {
              _ => panic()
            },
            revision: @app.WireRevisionNumber(4) catch {
              _ => panic()
            },
            supersedes: Some(@app.WireRevisionNumber(3) catch { _ => panic() }),
            intent_uri: None,
            source_ref: @app.WireSourceRef("kb/offline-search.md") catch {
              _ => panic()
            },
            source_digest: @app.WireSourceDigest("fnv1a64:0123456789abcdef:40") catch {
              _ => panic()
            },
            producer: @app.WireProducerRef("pm:alex") catch {
              _ => panic()
            },
            rationale: @app.WireRationale("Follow-up revision") catch {
              _ => panic()
            },
            recorded_at: ts,
            handed_off: false,
          },
        ],
        handed_off: [],
        unresolved_decisions: [
          {
            subject: "discovery:offline-search@r4",
            kind: PendingReadinessDecision,
            reason: "Ready revision r4 has no recorded intent handoff yet.",
          },
        ],
        freshness,
      })
    }
    54 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let freshness : @app.WireReportFreshness = {
        scope: Private,
        index_backend: PortableFold,
        projection_schema_version: 1,
        coverage: Incomplete(missing=["journal disabled"]),
        published_commit_id: None,
        stream_progress: [],
        pending_conflicts: [],
        set_aside_records: 0,
        set_aside_discoveries: 0,
        verified_at: ts,
      }
      WorkflowLedgerReportProgress({
        project,
        filter_effort: Some(@app.WireEffortId("push-q3") catch { _ => panic() }),
        efforts: [
          {
            effort_id: @app.WireEffortId("push-q3") catch {
              _ => panic()
            },
            kind: FeaturePush,
            title: @app.WireDiscoveryTitle("Q3 Push") catch {
              _ => panic()
            },
            contributing_efforts: [
              @app.WireEffortId("camp-lib") catch {
                _ => panic()
              },
            ],
            delivered_revisions: [
              {
                discovery_id: @app.WireDiscoveryId("offline-search") catch {
                  _ => panic()
                },
                revision: @app.WireRevisionNumber(3) catch {
                  _ => panic()
                },
                paths: [
                  ["effort:feature-push:push-q3", "discovery:offline-search@r3"],
                ],
              },
            ],
            distinct_work_items: [
              @app.WireWorkItemKey("WI-1") catch {
                _ => panic()
              },
            ],
            distinct_runs: [],
            distinct_prs: [
              {
                pr: {
                  project,
                  forge: @app.WireForgeHost("github.com") catch {
                    _ => panic()
                  },
                  repository: @app.WireRepositorySlug("acme/lib") catch {
                    _ => panic()
                  },
                  number: @app.WirePullRequestNumber(12) catch {
                    _ => panic()
                  },
                },
                state: Some(Merged),
                authoritative: true,
                paths: [
                  ["effort:feature-push:push-q3", "pr:github.com/acme/lib#12"],
                ],
              },
            ],
            distinct_artifacts: [],
            distinct_work_count: 1,
            distinct_run_count: 0,
            distinct_pr_count: 1,
            distinct_artifact_count: 0,
            blockers: [],
            discrepancies: [],
          },
        ],
        freshness,
      })
    }
    55 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let freshness : @app.WireReportFreshness = {
        scope: Published,
        index_backend: Sqlite,
        projection_schema_version: 1,
        coverage: Stale(reason="prefix replaced"),
        published_commit_id: None,
        stream_progress: [],
        pending_conflicts: [],
        set_aside_records: 0,
        set_aside_discoveries: 0,
        verified_at: ts,
      }
      WorkflowLedgerReportOutcomes({
        project,
        filter_release: Some(
          @app.WireReleaseFilter("v1.0.0") catch {
            _ => panic()
          },
        ),
        filter_effort: None,
        releases: [
          {
            release: {
              project,
              forge: @app.WireForgeHost("github.com") catch {
                _ => panic()
              },
              repository: @app.WireRepositorySlug("acme/cli") catch {
                _ => panic()
              },
              tag: @app.WireReleaseTag("v1.0.0") catch {
                _ => panic()
              },
            },
            delivered_revision: None,
            goal_status: Unknown,
            assessments: [],
            missing_evidence: ["No explicit outcome assessment recorded."],
            feedback: [],
          },
        ],
        efforts: [],
        freshness,
      })
    }
    56 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let freshness : @app.WireReportFreshness = {
        scope: Private,
        index_backend: Sqlite,
        projection_schema_version: 1,
        coverage: Complete,
        published_commit_id: None,
        stream_progress: [],
        pending_conflicts: [],
        set_aside_records: 0,
        set_aside_discoveries: 0,
        verified_at: ts,
      }
      WorkflowLedgerReportHistory({
        project,
        filter_discovery: None,
        filter_effort: None,
        discoveries: [],
        efforts: [],
        timeline: [
          {
            source_stream: "d_offline-search",
            sequence: 1L,
            fact_id: @app.WireFactId("d-1") catch {
              _ => panic()
            },
            fact_kind: DiscoveryRecorded,
            summary: "Recorded discovery offline-search",
            producer: @app.WireProducerRef("pm:alex") catch {
              _ => panic()
            },
            recorded_at: ts,
            corrected_by: [],
          },
        ],
        unresolved_decisions: [],
        freshness,
      })
    }
    57 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let freshness : @app.WireReportFreshness = {
        scope: Private,
        index_backend: Sqlite,
        projection_schema_version: 1,
        coverage: Complete,
        published_commit_id: None,
        stream_progress: [],
        pending_conflicts: [],
        set_aside_records: 0,
        set_aside_discoveries: 0,
        verified_at: ts,
      }
      WorkflowLedgerReportIndex({
        project,
        scope: Private,
        index_backend: Sqlite,
        projection_schema_version: 1,
        rebuilt: true,
        processed_fact_count: 10,
        indexed_entity_count: 4,
        indexed_link_count: 3,
        elapsed_ms: 2L,
        freshness,
      })
    }
    58 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchiveCompletion({
        project,
        subject: Effort(
          effort_id=@app.WireEffortId("camp-search") catch { _ => panic() },
        ),
        stage: Completed,
        disposition: Delivered,
        producer: @app.WireProducerRef("pm:alex") catch {
          _ => panic()
        },
        rationale: @app.WireRationale("Campaign delivered r3") catch {
          _ => panic()
        },
        completed_at: ts,
      })
    }
    59 => {
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchiveHold({
        hold_id: @app.WireRetentionHoldId("audit-hold-1") catch {
          _ => panic()
        },
        subject: Discovery(
          discovery_id=@app.WireDiscoveryId("offline-search") catch {
            _ => panic()
          },
        ),
        status: Active,
        producer: @app.WireProducerRef("compliance:ops") catch {
          _ => panic()
        },
        rationale: @app.WireRationale("Quarterly audit hold") catch {
          _ => panic()
        },
        placed_at: ts,
      })
    }
    60 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchivePreview({
        project,
        scope: Private,
        detail_class: SummaryOnly,
        policy_configured: true,
        candidates: [
          {
            subject: Discovery(
              discovery_id=@app.WireDiscoveryId("offline-search") catch {
                _ => panic()
              },
            ),
            title: @app.WireDiscoveryTitle("Offline Search") catch {
              _ => panic()
            },
            current_stage: Active,
            disposition: None,
            active_holds: [],
            eligibility: Blocked(blockers=[
              NotCompleted(
                subject="discovery:offline-search",
                reason="still active",
              ),
            ]),
            compaction: Blocked(blockers=[
              NoRetainedSource(reason="no retained copy"),
            ]),
            preview_digest: @app.WirePreviewDigest("sha256:" + "a".repeat(64)) catch {
              _ => panic()
            },
          },
        ],
        evaluated_at: ts,
      })
    }
    61 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchiveSummary({
        archive_schema_version: 1,
        archive_id: @app.WireArchiveId("arc-disc-offline-search-11223344") catch {
          _ => panic()
        },
        project,
        subject: Discovery(
          discovery_id=@app.WireDiscoveryId("offline-search") catch {
            _ => panic()
          },
        ),
        scope: Private,
        stage: Archived,
        disposition: Withdrawn,
        title: @app.WireDiscoveryTitle("Offline Search") catch {
          _ => panic()
        },
        rationale: @app.WireRationale("Withdrawn before delivery") catch {
          _ => panic()
        },
        source_refs: [
          @app.WireSourceRef("notes/offline-search.md") catch {
            _ => panic()
          },
        ],
        revision_links: [],
        workflow_digests: [],
        evidence_refs: [],
        decision_fact_ids: [@app.WireFactId("d-1") catch { _ => panic() }],
        distinct_pull_requests: [],
        distinct_runs: [],
        distinct_work_items: [],
        distinct_releases: [],
        outcomes: [],
        missing_evidence: [],
        distinct_work_count: 0,
        distinct_artifact_count: 0,
        covered_prefixes: [],
        projection_schema_version: 1,
        retained_sources: [],
        summary_digest: @app.WirePreviewDigest("sha256:" + "b".repeat(64)) catch {
          _ => panic()
        },
        sealed_at: ts,
      })
    }
    62 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchiveCompaction({
        project,
        archive_id: @app.WireArchiveId("arc-eff-camp-search-11223344") catch {
          _ => panic()
        },
        subject: Effort(
          effort_id=@app.WireEffortId("camp-search") catch { _ => panic() },
        ),
        detail_class: LocalAttemptDetail,
        local_detail_removed: ["local_detail/arc-eff-camp-search-11223344.json"],
        retained_sources_verified: [
          RetainedArchiveCopy(
            location=@app.WireSourceRef(
              "retained_archives/arc-eff-camp-search-11223344.json",
            ) catch {
              _ => panic()
            },
            digest=@app.WirePreviewDigest("sha256:" + "c".repeat(64)) catch {
              _ => panic()
            },
            verified_at=ts,
          ),
        ],
        trial_rebuild_verified: true,
        remote_storage_reclaimed: false,
        scope_note: "Local detail removed only; no remote storage reclaimed.",
        compacted_at: ts,
      })
    }
    63 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      let aid = @app.WireArchiveId("arc-eff-camp-search-11223344") catch {
        _ => panic()
      }
      let dig = @app.WirePreviewDigest("sha256:" + "d".repeat(64)) catch {
        _ => panic()
      }
      WorkflowLedgerArchiveDetail({
        summary: {
          archive_schema_version: 1,
          archive_id: aid,
          project,
          subject: Effort(
            effort_id=@app.WireEffortId("camp-search") catch { _ => panic() },
          ),
          scope: Private,
          stage: LocallyCompacted,
          disposition: Delivered,
          title: @app.WireDiscoveryTitle("Search Campaign") catch {
            _ => panic()
          },
          rationale: @app.WireRationale("Delivered r3") catch {
            _ => panic()
          },
          source_refs: [],
          revision_links: [],
          workflow_digests: [],
          evidence_refs: [],
          decision_fact_ids: [],
          distinct_pull_requests: [],
          distinct_runs: [],
          distinct_work_items: [],
          distinct_releases: [],
          outcomes: [],
          missing_evidence: [],
          distinct_work_count: 0,
          distinct_artifact_count: 0,
          covered_prefixes: [],
          projection_schema_version: 1,
          retained_sources: [],
          summary_digest: dig,
          sealed_at: ts,
        },
        late_corrections: [],
        detail_availability: DetailUnavailable(
          reason="Local attempt detail was compacted.",
          archive_id=aid,
          summary_digest=dig,
          retained_sources=[],
        ),
      })
    }
    64 => {
      let project = @app.ProjectId("urn:mc:proj:search-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_765_700_000_000L) catch { _ => panic() }
      WorkflowLedgerArchiveRestoration({
        project,
        archive_id: @app.WireArchiveId("arc-eff-camp-search-11223344") catch {
          _ => panic()
        },
        subject: Effort(
          effort_id=@app.WireEffortId("camp-search") catch { _ => panic() },
        ),
        restored_attempts_count: 2,
        verified_source: RetainedArchiveCopy(
          location=@app.WireSourceRef(
            "retained_archives/arc-eff-camp-search-11223344.json",
          ) catch {
            _ => panic()
          },
          digest=@app.WirePreviewDigest("sha256:" + "e".repeat(64)) catch {
            _ => panic()
          },
          verified_at=ts,
        ),
        restored_at: ts,
      })
    }
    68 => {
      let project = @app.ProjectId("urn:mc:proj:attest-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_780_272_000_000L) catch { _ => panic() }
      let digest = @app.WireSha256Digest("sha256:" + "a".repeat(64)) catch {
        _ => panic()
      }
      let att : @app.WireAttestation = {
        schema_version: @app.attestation_schema_version,
        id: @app.WireAttestationId("att-law-1") catch {
          _ => panic()
        },
        actor: @app.WireActorIdentity("github:damian") catch {
          _ => panic()
        },
        authority_role: RepoAdmin,
        target: Commit(
          commit_sha=@app.WireGitCommitId("1".repeat(40)) catch { _ => panic() },
          version=None,
        ),
        scope: SmokePlatform(platform=Macos),
        disposition: Waived,
        policy_context: Pre1_0,
        rationale: @app.WireAttestationRationale("law test rationale") catch {
          _ => panic()
        },
        evidence_refs: [],
        issued_at_ms: ts,
        expires_at_ms: None,
        canonical_digest: digest,
        signature: Unsigned,
      }
      AttestationRecord({
        project,
        attestation: att,
        source: LocalOnly,
        status: Active,
        signing_payload: "\{@app.attestation_canonical_domain}:\{digest.to_string()}",
      })
    }
    69 => {
      let project = @app.ProjectId("urn:mc:proj:attest-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_780_272_000_000L) catch { _ => panic() }
      AttestationVerification({
        project,
        id: @app.WireAttestationId("att-law-1") catch {
          _ => panic()
        },
        canonical_digest: @app.WireSha256Digest("sha256:" + "a".repeat(64)) catch {
          _ => panic()
        },
        status: Active,
        verified_at_ms: ts,
      })
    }
    70 => {
      let project = @app.ProjectId("urn:mc:proj:attest-11223344") catch {
        _ => panic()
      }
      AttestationPublish({
        project,
        action: "preview",
        branch: "__mission-control__",
        eligible_ids: [
          @app.WireAttestationId("att-law-1") catch {
            _ => panic()
          },
        ],
        excluded: [],
        target_streams: ["attest/2026"],
        selection_digest: Some(
          @app.WireSha256Digest("sha256:" + "b".repeat(64)) catch {
            _ => panic()
          },
        ),
        published_count: 0,
        pending_batches: 0,
        outcome: "PreviewReady",
      })
    }
    71 => {
      let project = @app.ProjectId("urn:mc:proj:rel-11223344") catch {
        _ => panic()
      }
      let v = @contracts.Version::Version("0.19.0") catch { _ => panic() }
      ReleaseStatus({
        project,
        queried_version: v,
        effective_channel: Preview,
        effective_grade: NonProduction,
        releases: [],
        warnings: [],
      })
    }
    72 => {
      let project = @app.ProjectId("urn:mc:proj:rel-11223344") catch {
        _ => panic()
      }
      ReleaseChannels({
        project,
        channels: [
          {
            channel: Preview,
            name: "preview",
            grade: NonProduction,
            defers_mooncakes_by_default: true,
          },
          {
            channel: Stable,
            name: "stable",
            grade: Production,
            defers_mooncakes_by_default: false,
          },
        ],
      })
    }
    73 => {
      let v = @contracts.Version::Version("0.19.0") catch { _ => panic() }
      ReleaseVersion({
        version: v,
        initial_channel: Preview,
        effective_channel: Stable,
        effective_grade: Production,
        commit_sha: @app.WireGitCommitId("a".repeat(40)) catch {
          _ => panic()
        },
        artifact_digest: @app.WireSha256Digest("sha256:" + "b".repeat(64)) catch {
          _ => panic()
        },
        mooncakes_published: true,
        verifications: [],
        promotion_attestation_ids: [],
      })
    }
    74 => {
      let project = @app.ProjectId("urn:mc:proj:flag-11223344") catch {
        _ => panic()
      }
      let ts = @app.UnixMillis(1_780_272_000_000L) catch { _ => panic() }
      FlagRecord({
        project,
        entry: {
          key: @app.WireFlagKey("desktop.auto-update") catch {
            _ => panic()
          },
          rule: Disabled(
            reason=@app.WireAttestationText("kill switch") catch {
              _ => panic()
            },
          ),
          attestation_id: None,
          updated_at_ms: ts,
        },
      })
    }
    75 => {
      let project = @app.ProjectId("urn:mc:proj:flag-11223344") catch {
        _ => panic()
      }
      FlagEvaluation({
        project,
        evaluation: Disabled(
          key=@app.WireFlagKey("desktop.auto-update") catch { _ => panic() },
          effective_channel=Stable,
          effective_grade=Production,
          reason="no rule",
          source="compiled-default",
        ),
        warnings: [],
      })
    }
    76 => {
      let project = @app.ProjectId("urn:mc:proj:flag-11223344") catch {
        _ => panic()
      }
      FlagPublish({
        project,
        action: "preview",
        branch: "__mission-control__",
        eligible_keys: [
          @app.WireFlagKey("desktop.auto-update") catch {
            _ => panic()
          },
        ],
        selection_digest: Some(
          @app.WireSha256Digest("sha256:" + "c".repeat(64)) catch {
            _ => panic()
          },
        ),
        published_count: 0,
        pending_batches: 0,
        outcome: "PreviewReady",
      })
    }
    80 => {
      let position = @app.WireStreamPosition(self.pick(1, 40).to_int64()) catch {
        _ => panic()
      }
      let problems = @app.LedgerProblem::all()
      let problem = problems[self.pick(2, problems.length())]
      let choices = @app.LedgerRepairChoice::all()
      let finding : @app.WireLedgerFinding = {
        problem,
        fault: match self.pick(3, 3) {
          0 => None
          1 => Some(Damaged)
          _ => Some(NewerVersion)
        },
        file: "g_links.jsonl",
        stream: match self.pick(4, 4) {
          0 => None
          1 => Some(Links)
          2 => Some(ArchivedRuns)
          _ =>
            Some(
              Discovery(
                discovery_id=@app.WireDiscoveryId("offline-search") catch {
                  _ => panic()
                },
              ),
            )
        },
        line: if self.pick(5, 2) == 0 {
          None
        } else {
          Some(12)
        },
        positions: if self.pick(6, 2) == 0 {
          None
        } else {
          Some({ first: position, last: position, })
        },
        reason: self.text(7),
        text: if self.pick(8, 2) == 0 {
          None
        } else {
          Some(self.text(9))
        },
        choices: [choices[self.pick(10, choices.length())]],
      }
      WorkflowLedgerCheck({
        project: self.project_id(33),
        records: self.pick(11, 500),
        fault: finding.fault,
        findings: if self.pick(12, 4) == 0 {
          []
        } else {
          [finding]
        },
        copies: if self.pick(13, 2) == 0 {
          []
        } else {
          [
            UnfinishedWrite(
              copy="unfinished-1700000000000-1-g_links.jsonl",
              file="g_links.jsonl",
              saved_at=self.time(14),
            ),
          ]
        },
        repairs: if self.pick(15, 2) == 0 {
          []
        } else {
          [
            {
              repair_id: @app.WireRepairId("rep-1") catch {
                _ => panic()
              },
              producer: @app.WireProducerRef("pm:alex") catch {
                _ => panic()
              },
              recorded_at: self.time(16),
              automatic: self.pick(17, 2) == 0,
              records_restored: self.pick(18, 5),
              records_set_aside: self.pick(19, 5),
              set_aside_discoveries: 0,
              copy_folder: "repairs/rep-1",
              undone_at: None,
              undone_by: None,
            },
          ]
        },
        last_auto_repair: None,
      })
    }
    81 => {
      let project = self.project_id(34)
      let digest = @app.WirePreviewDigest(
        "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      ) catch {
        _ => panic()
      }
      let empty_check : @app.WireLedgerCheck = {
        project,
        records: 4,
        fault: None,
        findings: [],
        copies: [],
        repairs: [],
        last_auto_repair: None,
      }
      WorkflowLedgerRepairPreview({
        project,
        recorded_as: @app.WireProducerRef("pm:alex") catch {
          _ => panic()
        },
        preview_digest: digest,
        can_confirm: true,
        check_before: empty_check,
        check_after: empty_check,
        items: [],
        files_changed: ["streams/g_links.jsonl"],
        result: {
          active_links: [],
          links_may_count_again: false,
          outcomes: [],
          discoveries: [],
          set_aside_discoveries: [],
          records_restored: 1,
          records_set_aside: 0,
          writes_markers: false,
          warnings: [],
        },
        blockers: [],
      })
    }
    82 => {
      let project = self.project_id(35)
      let digest = @app.WirePreviewDigest(
        "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      ) catch {
        _ => panic()
      }
      let repair_id = @app.WireRepairId("rep-42") catch { _ => panic() }
      let producer = @app.WireProducerRef("pm:alex") catch { _ => panic() }
      let empty_check : @app.WireLedgerCheck = {
        project,
        records: 4,
        fault: None,
        findings: [],
        copies: [],
        repairs: [],
        last_auto_repair: None,
      }
      WorkflowLedgerRepairConfirm({
        project,
        repair: {
          repair_id,
          producer,
          recorded_at: self.time(20),
          automatic: false,
          records_restored: 1,
          records_set_aside: 0,
          set_aside_discoveries: 0,
          copy_folder: "repairs/rep-42",
          undone_at: None,
          undone_by: None,
        },
        preview_digest: digest,
        check_after: empty_check,
      })
    }
    83 => {
      let project = self.project_id(36)
      let repair_id = @app.WireRepairId("rep-42") catch { _ => panic() }
      let producer = @app.WireProducerRef("pm:alex") catch { _ => panic() }
      let empty_check : @app.WireLedgerCheck = {
        project,
        records: 4,
        fault: None,
        findings: [],
        copies: [],
        repairs: [],
        last_auto_repair: None,
      }
      WorkflowLedgerRepairUndo({
        project,
        repair_id,
        producer,
        undone_at: self.time(21),
        check_after: empty_check,
      })
    }
    _ =>
      Error({
        message: self.text(1),
        path: self.text_opt(2),
        partial_sync_failure: if self.pick(3, 2) == 0 {
          None
        } else {
          Some({
            succeeded_files: ["a.md"],
            rolled_back_files: ["a.md"],
            remaining_files: ["b.md"],
            reason: self.text(4),
            recovery_action: self.text(5),
          })
        },
      })
  }
}

///|
test "law: a written line reads back as the same line" {
  @expect.for_all(
    (input : RecordCase) => {
      let line = @output.Line::Line(input.record())
      let text = line.to_text()
      @expect.expect_all(s => {
        s.expect(text.contains("\n"), label="one line: \{text}").to_equal(false)
        let read = @output.Line::parse(text) catch {
          e => {
            s.expect(Some(e), label="parse \{text}").to_equal(None)
            return
          }
        }
        s.expect(read, label=text).to_equal(line)
      })
    },
    count=500,
    max_size=20,
    max_shrinks=200,
    seed=3004,
  )
}
