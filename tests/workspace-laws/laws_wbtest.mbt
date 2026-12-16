///|
/// Property-based laws for the Mission Control workspace domain, contracts,
/// RFC 3339 timestamps, `projects.toml` codec, `Inquiry[T]` monad,
/// `MetadataDeriver` monoid, and Git `-z` porcelain parser (WS-8).

///|
let platforms : ReadOnlyArray[@core.Platform] = [Windows, MacOs, Linux]

///|
fn pick(choice : UInt32, length : Int32) -> Int32 {
  (choice % length.reinterpret_as_uint()).reinterpret_as_int()
}

// ===========================================================================
// Law Family 1: Identity, smart constructors, and wire DTO round-trips
// ===========================================================================

///|
#derive(Debug)
priv struct PathSpellingPair {
  platform_idx : UInt32
  pair_idx : UInt32
}

///|
impl @quickcheck.Arbitrary for PathSpellingPair with fn arbitrary(size, state) {
  {
    platform_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    pair_idx: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for PathSpellingPair with fn shrink(self) {
  @shrink.Shrink::shrink((self.platform_idx, self.pair_idx)).map(p => {
    platform_idx: p.0,
    pair_idx: p.1,
  })
}

///|
fn equivalent_pairs(
  platform : @core.Platform,
) -> ReadOnlyArray[(String, String)] {
  match platform {
    Windows =>
      [
        ("C:\\code\\Payments", "c:/code/payments/"),
        ("\\\\?\\C:\\CODE\\x\\..\\Payments", "C:\\code\\payments"),
        ("//SERVER/share/Docs/", "\\\\server\\share\\docs"),
        ("D:\\目標 🌙", "d:/目標 🌙/"),
      ]
    MacOs | Linux =>
      [
        ("/code/payments", "//code/./payments/"),
        ("/code/x/../payments", "/code/payments"),
        ("/worktrees/payments-billing", "/worktrees/a/../payments-billing/"),
        ("/quote \" and \\ and\nline", "//quote \" and \\ and\nline/"),
      ]
  }
}

///|
test "law: cross-spelling equivalence yields identical ProjectId and WorkspaceId URNs" {
  @expect.for_all(
    (input : PathSpellingPair) => {
      let platform = platforms[pick(input.platform_idx, platforms.length())]
      let pairs = equivalent_pairs(platform)
      let (raw_a, raw_b) = pairs[pick(input.pair_idx, pairs.length())]
      let a = @core.FolderPath::FolderPath(raw_a, platform)
      let b = @core.FolderPath::FolderPath(raw_b, platform)
      let ws_a = @core.workspace_id_of(a)
      let ws_b = @core.workspace_id_of(b)
      let proj_a = @core.project_id_of(Folder(a))
      let proj_b = @core.project_id_of(Folder(b))
      let repo_a = @core.project_id_of(
        Repository(
          backend=@app.BackendId::git(),
          store=a,
          seen=@core.SeenWorkspaces::empty(),
        ),
      )
      let repo_b = @core.project_id_of(
        Repository(
          backend=@app.BackendId::git(),
          store=b,
          seen=@core.SeenWorkspaces::empty(),
        ),
      )
      @expect.expect_all(s => {
        s.expect(ws_a, label="workspace URN equivalence").to_equal(ws_b)
        s
        .expect(
          @app.WorkspaceId::WorkspaceId(ws_a.to_string()),
          label="workspace URN round-trip",
        )
        .to_equal(ws_a)
        s
        .expect(proj_a, label="folder project URN equivalence")
        .to_equal(proj_b)
        s
        .expect(
          @app.ProjectId::ProjectId(proj_a.to_string()),
          label="project URN round-trip",
        )
        .to_equal(proj_a)
        s.expect(repo_a, label="repo project URN equivalence").to_equal(repo_b)
        let title_a = @core.default_project_title(Folder(a)).to_string()
        let title_b = @core.default_project_title(Folder(b)).to_string()
        let same_title = match platform {
          Windows => title_a.to_lower() == title_b.to_lower()
          MacOs | Linux => title_a == title_b
        }
        s
        .expect(same_title, label="default title totality & equivalence")
        .to_equal(true)
      })
    },
    count=150,
    max_size=20,
    max_shrinks=100,
    seed=8101,
  )
}

///|
#derive(Debug)
priv struct WireCase {
  kind : UInt32
  ws_count : UInt32
  default_idx : UInt32
  pos_kind : UInt32
  opened_ms : UInt32
  has_caption : Bool
}

///|
impl @quickcheck.Arbitrary for WireCase with fn arbitrary(size, state) {
  {
    kind: @quickcheck.Arbitrary::arbitrary(size, state),
    ws_count: @quickcheck.Arbitrary::arbitrary(size, state),
    default_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    pos_kind: @quickcheck.Arbitrary::arbitrary(size, state),
    opened_ms: @quickcheck.Arbitrary::arbitrary(size, state),
    has_caption: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for WireCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.kind, self.ws_count, self.default_idx)).map(t => {
    ..self,
    kind: t.0,
    ws_count: t.1,
    default_idx: t.2,
  })
}

///|
let sample_sha : String = "0123456789abcdef0123456789abcdef01234567"

///|
fn build_position(kind : UInt32) -> @app.Position raise {
  let line = @app.LineName::LineName("feat/work-\{pick(kind, 9)}")
  let rev = @app.RevisionId::RevisionId(sample_sha)
  match pick(kind, 4) {
    0 => Unversioned
    1 => Unborn(line~)
    2 => OnLine(line~, revision=rev)
    _ => Detached(revision=rev)
  }
}

///|
test "law: wire DTOs (ProjectWorkspaces, WorkspaceSet, Position, Project) round-trip via JSON" {
  @expect.for_all(
    (input : WireCase) => {
      let n = 1 + pick(input.ws_count, 5)
      let workspaces : Array[@app.Workspace] = []
      for i in 0..<n {
        let root = @core.FolderPath::FolderPath("/code/ws-\{i}", Linux)
        let opened = if i % 2 == 0 {
          Some(@app.UnixMillis::UnixMillis(input.opened_ms.to_int64()))
        } else {
          None
        }
        workspaces.push({
          id: @core.workspace_id_of(root),
          name: @core.default_workspace_name(root),
          path: root.to_string(),
          backend: @app.BackendId::git(),
          folder: if i == 0 {
            Present
          } else {
            Missing
          },
          position: build_position(input.pos_kind + i.reinterpret_as_uint()),
          opened,
        })
      }
      let def_id = workspaces[pick(input.default_idx, n)].id
      let set = @app.WorkspaceSet::WorkspaceSet(workspaces, default_id=def_id)
      let pw : @app.ProjectWorkspaces = match pick(input.kind, 3) {
        0 => Empty
        1 => Populated(set)
        _ =>
          Unavailable(reason=BackendNotKnown(@app.BackendId::BackendId("jj")), remembered=[
            {
              id: def_id,
              name: @app.WorkspaceName::WorkspaceName("ws-0"),
              path: "/code/ws-0",
              opened: None,
            },
          ])
      }
      let decoded_pw : @app.ProjectWorkspaces = @json.from_json(
        @json.parse(@json.to_json(pw).stringify()),
      )
      let proj : @app.Project = {
        id: @core.project_id_of(
          Folder(@core.FolderPath::FolderPath("/code/demo", Linux)),
        ),
        name: "demo",
        title: @app.ProjectTitle::ProjectTitle("Demo Project"),
        caption: if input.has_caption {
          Some(@app.ProjectCaption::ProjectCaption("acme/demo"))
        } else {
          None
        },
        demo: false,
        registration: None,
        parent: None,
        path: "/code/demo",
        backend: @app.BackendId::git(),
        folder: Present,
        added: @app.UnixMillis::UnixMillis(1764720000000L),
        opened: None,
      }
      let decoded_proj : @app.Project = @json.from_json(
        @json.parse(@json.to_json(proj).stringify()),
      )
      @expect.expect_all(s => {
        s
        .expect(set.get(set.default_workspace().id))
        .to_equal(Some(set.default_workspace()))
        s
        .expect(decoded_pw, label="ProjectWorkspaces JSON round-trip")
        .to_equal(pw)
        s.expect(decoded_proj, label="Project JSON round-trip").to_equal(proj)
      })
    },
    count=150,
    max_size=20,
    max_shrinks=100,
    seed=8102,
  )
}

// ===========================================================================
// Law Family 2: Stateful ProjectList / Anchor / reconcile / open_workspace
// ===========================================================================

///|
#derive(Debug)
priv struct DomainOps {
  ops : ReadOnlyArray[(UInt32, UInt32)]
}

///|
impl @quickcheck.Arbitrary for DomainOps with fn arbitrary(size, state) {
  let raw : Array[(UInt32, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  { ops: ReadOnlyArray::from_iter(raw.iter().take(16)), }
}

///|
impl @shrink.Shrink for DomainOps with fn shrink(self) {
  @shrink.Shrink::shrink(self.ops).map(ops => { ops, })
}

///|
test "law: stateful admit/reconcile/open_workspace/remove preserves domain invariants and TOML round-trip" {
  @expect.for_all(
    (input : DomainOps) => {
      let mut list = @core.ProjectList::empty()
      let plain_a = @core.FolderPath::FolderPath("/code/notes", Linux)
      let repo_store = @core.FolderPath::FolderPath(
        "/code/payments/.git",
        Linux,
      )
      let wt_main = @core.FolderPath::FolderPath("/code/payments", Linux)
      let wt_bill = @core.FolderPath::FolderPath(
        "/worktrees/payments-billing",
        Linux,
      )
      let sub_store = @core.FolderPath::FolderPath(
        "/code/payments/.git/modules/vendor/shared",
        Linux,
      )
      let sub_root = @core.FolderPath::FolderPath(
        "/code/payments/vendor/shared",
        Linux,
      )
      let bare_store = @core.FolderPath::FolderPath("/code/archive.git", Linux)
      let rev = @app.RevisionId::RevisionId(sample_sha)
      let repo_obs : @core.Observation = Checkouts([
        {
          root: wt_main,
          folder: Present,
          position: OnLine(line=@app.LineName::LineName("main"), revision=rev),
        },
        { root: wt_bill, folder: Present, position: Detached(revision=rev), },
      ])
      @expect.expect_all(s => {
        for step_idx, op in input.ops {
          let now = @app.UnixMillis::UnixMillis(
            1764720000000L + step_idx.to_int64() * 1000L,
          )
          let (kind, arg) = op
          match pick(kind, 7) {
            0 => {
              let (next, _, _) = list.add(plain_a, now)
              list = next
            }
            1 => {
              let loc = @core.Located::Checkout(
                backend=@app.BackendId::git(),
                store=repo_store,
                root=if pick(arg, 2) == 0 { wt_main } else { wt_bill },
              )
              let (next, _, _) = list.admit(
                loc,
                title=@core.default_project_title(loc.to_anchor()),
                caption=None,
                now,
              )
              list = next
            }
            2 => {
              let loc = @core.Located::Checkout(
                backend=@app.BackendId::git(),
                store=sub_store,
                root=sub_root,
              )
              let (next, _, _) = list.admit(
                loc,
                title=@core.default_project_title(loc.to_anchor()),
                caption=None,
                now,
              )
              list = next
            }
            3 => {
              let loc = @core.Located::BareStore(
                backend=@app.BackendId::git(),
                store=bare_store,
              )
              let (next, _, _) = list.admit(
                loc,
                title=@core.default_project_title(loc.to_anchor()),
                caption=None,
                now,
              )
              list = next
            }
            4 =>
              if !list.entries().is_empty() {
                let entry = list.entries()[pick(arg, list.entries().length())]
                let obs : @core.Observation = match entry.anchor {
                  Folder(p) =>
                    Checkouts([
                      { root: p, folder: Present, position: Unversioned, },
                    ])
                  Repository(store~, ..) =>
                    if store.same_folder(repo_store) {
                      repo_obs
                    } else if store.same_folder(bare_store) {
                      Checkouts([])
                    } else {
                      Checkouts([
                        {
                          root: sub_root,
                          folder: Present,
                          position: Detached(revision=rev),
                        },
                      ])
                    }
                }
                let (e1, ws1, _) = entry.reconcile(obs)
                let (e2, ws2, _) = e1.reconcile(obs)
                s.expect(e2, label="reconcile entry idempotence").to_equal(e1)
                s
                .expect(ws2, label="reconcile workspaces idempotence")
                .to_equal(ws1)
                if entry.anchor is Folder(_) {
                  let is_one = match ws1 {
                    Populated(set) => set.workspaces().length() == 1
                    _ => false
                  }
                  s
                  .expect(is_one, label="plain folder cardinality 1")
                  .to_equal(true)
                }
                list = list.replace_entry(e1)
              }
            5 =>
              if !list.entries().is_empty() {
                let entry = list.entries()[pick(arg, list.entries().length())]
                if entry.anchor is Repository(store~, ..) &&
                  store.same_folder(repo_store) {
                  let roots = entry.known_roots()
                  let target_ws = @core.workspace_id_of(
                    roots[pick(arg, roots.length())],
                  )
                  let (next, opened_entry, opened_ws, events) = list.open_workspace(
                    entry.id,
                    target_ws,
                    repo_obs,
                    now,
                  )
                  s
                  .expect(opened_entry.opened, label="project opened")
                  .to_equal(Some(now))
                  s
                  .expect(opened_ws.opened, label="workspace opened")
                  .to_equal(Some(now))
                  s
                  .expect(events, label="WorkspaceOpened event")
                  .to_equal([WorkspaceOpened(entry.id, target_ws, now)])
                  list = next
                }
              }
            _ =>
              if !list.entries().is_empty() {
                let entry = list.entries()[pick(arg, list.entries().length())]
                let (next, _) = list.remove(entry.id)
                list = next
              }
          }
          // Invariant A: unique anchors & unique IDs across all entries.
          let entries = list.entries()
          for i, a in entries {
            for j in (i + 1)..<entries.length() {
              s.expect(a.id != entries[j].id, label="unique IDs").to_equal(true)
              s
              .expect(
                !a.anchor.same_anchor(entries[j].anchor),
                label="unique anchors",
              )
              .to_equal(true)
            }
          }
          // Invariant B: projects.toml encodes cleanly without id/next and round-trips identically.
          let toml = list.to_file_text()
          s
          .expect(toml.contains("next ="), label="no next field")
          .to_equal(false)
          s.expect(toml.contains("id ="), label="no id field").to_equal(false)
          s
          .expect(
            @core.ProjectList::of_file_text(toml, Linux),
            label="TOML round-trip",
          )
          .to_equal(list)
        }
      })
    },
    count=120,
    max_size=16,
    max_shrinks=100,
    seed=8201,
  )
}

// ===========================================================================
// Law Family 3: RFC 3339 OffsetDateTime <-> UnixMillis bijection
// ===========================================================================

///|
#derive(Debug)
priv struct TimestampCase {
  days : UInt32
  secs : UInt32
  ms : UInt32
}

///|
impl @quickcheck.Arbitrary for TimestampCase with fn arbitrary(size, state) {
  {
    days: @quickcheck.Arbitrary::arbitrary(size, state),
    secs: @quickcheck.Arbitrary::arbitrary(size, state),
    ms: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for TimestampCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.days, self.secs, self.ms)).map(t => {
    days: t.0,
    secs: t.1,
    ms: t.2,
  })
}

///|
test "law: RFC 3339 UTC OffsetDateTime and UnixMillis form an exact bijection" {
  @expect.for_all(
    (input : TimestampCase) => {
      // Covers 1970-01-01 through year ~4700 (including 2000, 2024, 2100 leap boundaries).
      let day = (input.days % 1_000_000U).to_int64()
      let sec = (input.secs % 86_400U).to_int64()
      let ms = (input.ms % 1000U).to_int64()
      let raw = day * 86_400_000L + sec * 1000L + ms
      let ts = @app.UnixMillis::UnixMillis(raw)
      let formatted = @core.format_utc_timestamp(ts)
      let parsed = @core.parse_offset_datetime(formatted)
      @expect.expect_all(s => {
        s.expect(parsed, label="timestamp round-trip \{formatted}").to_equal(ts)
        s.expect(formatted.has_suffix("Z"), label="UTC Z suffix").to_equal(true)
        s
        .expect(formatted.contains("."), label="fractional only when ms != 0")
        .to_equal(ms != 0L)
      })
    },
    count=300,
    max_size=50,
    max_shrinks=100,
    seed=8301,
  )
}

// ===========================================================================
// Law Family 4: Inquiry[T] monad, DerivedMetadata monoid & Git porcelain parser
// ===========================================================================

///|
fn[T] interpret(inquiry : @core.Inquiry[T]) -> T {
  let mut cur = inquiry
  while true {
    match cur {
      Done(v) => return v
      Run(_, next) => cur = next(Exited(code=0, stdout="ok", stderr=""))
      Look(_, next) => cur = next(Folder)
      Names(_, next) => cur = next(Entries([]))
      ReadFile(_, next) | ReadFileUpTo(_, _, next) => cur = next(Missing)
      RealPath(path, next) => cur = next(Resolved(path))
    }
  }
  panic()
}

///|
test "law: Inquiry::then satisfies left identity, right identity and associativity" {
  let dummy = @core.FolderPath::FolderPath("/code", Linux)
  @expect.for_all(
    (x : Int32) => {
      let f = (n : Int32) => @core.Inquiry::Look(dummy, _ => Done(n * 3 + 1))
      let g = (n : Int32) => @core.Inquiry::Names(dummy, _ => Done(n ^ 0x55))
      let m = @core.Inquiry::Look(dummy, _ => Done(x))
      @expect.expect_all(s => {
        s
        .expect(
          interpret(@core.Inquiry::Done(x).then(f)),
          label="left identity",
        )
        .to_equal(interpret(f(x)))
        s
        .expect(interpret(m.then(v => Done(v))), label="right identity")
        .to_equal(interpret(m))
        s
        .expect(interpret(m.then(f).then(g)), label="associativity")
        .to_equal(interpret(m.then(v => f(v).then(g))))
      })
    },
    count=200,
    max_size=50,
    max_shrinks=100,
    seed=8401,
  )
}

///|
#derive(Debug)
priv struct MetaTriple {
  a_t : Bool
  a_c : Bool
  b_t : Bool
  b_c : Bool
  c_t : Bool
  c_c : Bool
}

///|
impl @quickcheck.Arbitrary for MetaTriple with fn arbitrary(size, state) {
  {
    a_t: @quickcheck.Arbitrary::arbitrary(size, state),
    a_c: @quickcheck.Arbitrary::arbitrary(size, state),
    b_t: @quickcheck.Arbitrary::arbitrary(size, state),
    b_c: @quickcheck.Arbitrary::arbitrary(size, state),
    c_t: @quickcheck.Arbitrary::arbitrary(size, state),
    c_c: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for MetaTriple with fn shrink(_) {
  Iter::empty()
}

///|
test "law: DerivedMetadata::or_else is a monoid and MetadataDerivers::resolve is total" {
  let loc = @core.Located::PlainFolder(
    @core.ValidatedFolder::of_path(
      @core.FolderPath::FolderPath("/quote \" and\nline", Linux),
    ),
  )
  @expect.for_all(
    (input : MetaTriple) => {
      let mk = (t : Bool, c : Bool, tag : String) => @core.DerivedMetadata::{
        title: if t {
          Some(@app.ProjectTitle::ProjectTitle("Title-\{tag}"))
        } else {
          None
        },
        caption: if c {
          Some(@app.ProjectCaption::ProjectCaption("Cap-\{tag}"))
        } else {
          None
        },
      }
      let a = mk(input.a_t, input.a_c, "A")
      let b = mk(input.b_t, input.b_c, "B")
      let c = mk(input.c_t, input.c_c, "C")
      let e = @core.DerivedMetadata::empty()
      let chain = @core.MetadataDerivers::MetadataDerivers([
        @core.FnMetadataDeriver(_ => Done(b)) as &@core.MetadataDeriver,
        @core.FnMetadataDeriver(_ => Done(c)) as &@core.MetadataDeriver,
      ])
      let (resolved_title, resolved_cap) = interpret(
        chain.resolve(loc, explicit=a),
      )
      @expect.expect_all(s => {
        s.expect(e.or_else(a), label="left identity").to_equal(a)
        s.expect(a.or_else(e), label="right identity").to_equal(a)
        s
        .expect(a.or_else(b).or_else(c), label="associativity")
        .to_equal(a.or_else(b.or_else(c)))
        // Explicit user override always wins when provided.
        if a.title is Some(t) {
          s.expect(resolved_title, label="explicit title wins").to_equal(t)
        }
        if a.caption is Some(cap) {
          s
          .expect(resolved_cap, label="explicit caption wins")
          .to_equal(Some(cap))
        }
      })
    },
    count=100,
    max_size=10,
    max_shrinks=50,
    seed=8402,
  )
}

///|
#derive(Debug)
priv struct PorcelainCase {
  include_bare : Bool
  specs : ReadOnlyArray[(UInt32, Bool, Bool)]
}

///|
impl @quickcheck.Arbitrary for PorcelainCase with fn arbitrary(size, state) {
  let raw : Array[(UInt32, Bool, Bool)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    include_bare: @quickcheck.Arbitrary::arbitrary(size, state),
    specs: ReadOnlyArray::from_iter(raw.iter().take(6)),
  }
}

///|
impl @shrink.Shrink for PorcelainCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.specs).map(specs => { ..self, specs, })
}

///|
test "law: Git porcelain -z generate and parse round-trips working trees and excludes bare stanzas" {
  @expect.for_all(
    (input : PorcelainCase) => {
      let buf = StringBuilder()
      let expected : Array[@git.ParsedWorktree] = []
      if input.include_bare {
        buf.write_string("worktree /code/bare.git\u{0}bare\u{0}\u{0}")
      }
      for i, item in input.specs {
        let (pos_kind, locked, prunable) = item
        let path_str = match i % 3 {
          0 => "/code/wt-\{i}"
          1 => "/code/space wt \{i}"
          _ => "/code/目標-\{i}"
        }
        let root = @core.FolderPath::FolderPath(path_str, Linux)
        buf.write_string("worktree \{path_str}\u{0}")
        let position : @app.Position = match pick(pos_kind, 3) {
          0 => {
            buf.write_string("HEAD \{sample_sha}\u{0}")
            buf.write_string("branch refs/heads/branch-\{i}\u{0}")
            OnLine(
              line=@app.LineName::LineName("branch-\{i}"),
              revision=@app.RevisionId::RevisionId(sample_sha),
            )
          }
          1 => {
            buf.write_string(
              "HEAD 0000000000000000000000000000000000000000\u{0}",
            )
            buf.write_string("branch refs/heads/unborn-\{i}\u{0}")
            Unborn(line=@app.LineName::LineName("unborn-\{i}"))
          }
          _ => {
            buf.write_string("HEAD \{sample_sha}\u{0}detached\u{0}")
            Detached(revision=@app.RevisionId::RevisionId(sample_sha))
          }
        }
        if locked {
          buf.write_string("locked\u{0}")
        }
        if prunable {
          buf.write_string("prunable gitdir missing\u{0}")
        }
        buf.write_char('\u{0}')
        expected.push({ root, position, prunable, locked, })
      }
      let parsed = @git.parse_worktree_list(buf.to_string(), Linux)
      @expect.expect(parsed).to_equal(ReadOnlyArray::from_array(expected))
    },
    count=150,
    max_size=15,
    max_shrinks=100,
    seed=8403,
  )
}

///|
test "law: Git porcelain -z parser is total on arbitrary malformed input" {
  @expect.for_all(
    (raw : String) => {
      let parsed = @git.parse_worktree_list(raw, Linux)
      @expect.expect(parsed.length() >= 0).to_equal(true)
    },
    count=200,
    max_size=60,
    max_shrinks=50,
    seed=8404,
  )
}

// ===========================================================================
// Law Family 5: Smart-constructor negative boundaries, totality, default
// workspace selection, deepest-ancestor matching, and offset/corruption laws
// ===========================================================================

///|
test "law: smart constructors reject invalid boundaries and default title/name derivation is total" {
  @expect.for_all(
    (raw : String) => {
      // Negative boundaries for URN, BackendId, SingleLine, LineName, RevisionId, ToolName.
      let bad_proj_urn = try {
        ignore(@app.ProjectId::ProjectId("urn:mc:ws:abc-12345678"))
        false
      } catch {
        InvalidProjectId(rule=Prefix, ..) => true
        _ => false
      }
      let bad_ws_urn = try {
        ignore(@app.WorkspaceId::WorkspaceId("urn:mc:ws:UPPER"))
        false
      } catch {
        InvalidWorkspaceId(rule=FirstCharacter, ..) => true
        _ => false
      }
      let bad_backend = try {
        ignore(@app.BackendId::BackendId("-bad"))
        false
      } catch {
        InvalidBackendId(rule=FirstCharacter, ..) => true
        _ => false
      }
      let bad_title_pad = try {
        ignore(@app.ProjectTitle::ProjectTitle(" padded "))
        false
      } catch {
        InvalidProjectTitle(rule=Padding, ..) => true
        _ => false
      }
      let bad_caption_ctrl = try {
        ignore(@app.ProjectCaption::ProjectCaption("line1\nline2"))
        false
      } catch {
        InvalidProjectCaption(rule=ControlCharacter, ..) => true
        _ => false
      }
      let bad_line_space = try {
        ignore(@app.LineName::LineName("feat branch"))
        false
      } catch {
        InvalidLineName(rule=WhitespaceOrControl, ..) => true
        _ => false
      }
      let bad_rev_len = try {
        ignore(@app.RevisionId::RevisionId("0123456789abcdef"))
        false
      } catch {
        InvalidRevisionId(rule=Length, ..) => true
        _ => false
      }
      let bad_tool_sep = try {
        ignore(@core.ToolName::ToolName("/usr/bin/git"))
        false
      } catch {
        InvalidToolName(rule=PathSeparator, ..) => true
        _ => false
      }
      // Totality of default_project_title and default_workspace_name on arbitrary segment text.
      let seg = if raw.contains("\u{0}") {
        raw.replace_all(old="\u{0}", new="_")
      } else {
        raw
      }
      let path = @core.FolderPath::FolderPath("/code/\{seg}", Linux)
      let folder_title = @core.default_project_title(Folder(path))
      let repo_title = @core.default_project_title(
        Repository(
          backend=@app.BackendId::git(),
          store=path,
          seen=@core.SeenWorkspaces::empty(),
        ),
      )
      let ws_name = @core.default_workspace_name(path)
      let title_round_trips = @app.ProjectTitle::ProjectTitle(
          folder_title.to_string(),
        ) ==
        folder_title &&
        @app.ProjectTitle::ProjectTitle(repo_title.to_string()) == repo_title
      let ws_round_trips = @app.WorkspaceName::WorkspaceName(
          ws_name.to_string(),
        ) ==
        ws_name
      @expect.expect_all(s => {
        s.expect(bad_proj_urn, label="reject wrong URN prefix").to_equal(true)
        s.expect(bad_ws_urn, label="reject uppercase URN").to_equal(true)
        s
        .expect(bad_backend, label="reject leading hyphen backend")
        .to_equal(true)
        s.expect(bad_title_pad, label="reject padded title").to_equal(true)
        s
        .expect(bad_caption_ctrl, label="reject control caption")
        .to_equal(true)
        s.expect(bad_line_space, label="reject whitespace line").to_equal(true)
        s.expect(bad_rev_len, label="reject short revision").to_equal(true)
        s
        .expect(bad_tool_sep, label="reject path separator tool")
        .to_equal(true)
        s
        .expect(title_round_trips, label="default title always valid")
        .to_equal(true)
        s
        .expect(ws_round_trips, label="default workspace name always valid")
        .to_equal(true)
      })
    },
    count=150,
    max_size=40,
    max_shrinks=50,
    seed=8501,
  )
}

///|
#derive(Debug)
priv struct DefaultWsCase {
  entries : ReadOnlyArray[(Bool, UInt32)]
}

///|
impl @quickcheck.Arbitrary for DefaultWsCase with fn arbitrary(size, state) {
  let raw : Array[(Bool, UInt32)] = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let trimmed : Array[(Bool, UInt32)] = raw.iter().take(6).collect()
  if trimmed.is_empty() {
    trimmed.push((true, 0U))
  }
  { entries: ReadOnlyArray::from_array(trimmed), }
}

///|
impl @shrink.Shrink for DefaultWsCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.entries)
  .filter(arr => !arr.is_empty())
  .map(entries => { entries, })
}

///|
test "law: derived default workspace prefers latest opened Present, then first Present, then first" {
  let store = @core.FolderPath::FolderPath("/code/pay/.git", Linux)
  let rev = @app.RevisionId::RevisionId(sample_sha)
  let base_time = @app.UnixMillis::UnixMillis(1764720000000L)
  @expect.for_all(
    (input : DefaultWsCase) => {
      let checkouts : Array[@core.Checkout] = []
      let mut best_opened : (@app.WorkspaceId, Int64)? = None
      let mut first_present : @app.WorkspaceId? = None
      let opened_targets : Array[(@app.WorkspaceId, @app.UnixMillis)] = []
      for i, item in input.entries {
        let (present, opened_choice) = item
        let root = @core.FolderPath::FolderPath("/worktrees/wt-\{i}", Linux)
        let ws_id = @core.workspace_id_of(root)
        let opened : @app.UnixMillis? = if opened_choice % 3U == 0U {
          None
        } else {
          let ts = @app.UnixMillis::UnixMillis(
            1764720000000L + (opened_choice % 50U).to_int64() * 1000L,
          )
          opened_targets.push((ws_id, ts))
          Some(ts)
        }
        let folder : @app.FolderState = if present { Present } else { Missing }
        checkouts.push({ root, folder, position: Detached(revision=rev), })
        if present {
          if first_present is None {
            first_present = Some(ws_id)
          }
          if opened is Some(ts) {
            let t = ts.to_int64()
            match best_opened {
              Some((_, latest)) if t < latest => ()
              _ => best_opened = Some((ws_id, t))
            }
          }
        }
      }
      let expected_default = match best_opened {
        Some((id, _)) => id
        None =>
          match first_present {
            Some(id) => id
            None => @core.workspace_id_of(checkouts[0].root)
          }
      }
      let (list0, adm, _) = @core.ProjectList::empty().admit(
        BareStore(backend=@app.BackendId::git(), store~),
        title=@app.ProjectTitle::ProjectTitle("pay"),
        caption=None,
        base_time,
      )
      let proj_id = match adm {
        Added(e, _) | Existing(e, _) => e.id
      }
      let obs : @core.Observation = Checkouts(
        ReadOnlyArray::from_array(checkouts),
      )
      let mut list = list0
      for c in checkouts {
        let (next, _, _) = list.admit(
          Checkout(backend=@app.BackendId::git(), store~, root=c.root),
          title=@app.ProjectTitle::ProjectTitle("pay"),
          caption=None,
          base_time,
        )
        list = next
      }
      for target in opened_targets {
        let (next, _, _, _) = list.open_workspace(
          proj_id,
          target.0,
          obs,
          target.1,
        )
        list = next
      }
      let entry = list.entry(proj_id)
      let (_, domain_ws, _) = entry.reconcile(obs)
      let actual_default = match domain_ws {
        Populated(set) => Some(set.default_id())
        _ => None
      }
      @expect.expect(actual_default).to_equal(Some(expected_default))
    },
    count=150,
    max_size=15,
    max_shrinks=100,
    seed=8502,
  )
}

///|
test "law: deepest-ancestor project_of_folder prefers submodule over superproject and matches linked worktrees" {
  let super_store = @core.FolderPath::FolderPath("/code/app/.git", Linux)
  let super_root = @core.FolderPath::FolderPath("/code/app", Linux)
  let linked_root = @core.FolderPath::FolderPath("/worktrees/app-feat", Linux)
  let sub_store = @core.FolderPath::FolderPath(
    "/code/app/.git/modules/vendor/lib",
    Linux,
  )
  let sub_root = @core.FolderPath::FolderPath("/code/app/vendor/lib", Linux)
  let now = @app.UnixMillis::UnixMillis(1764720000000L)
  let (list1, adm_super, _) = @core.ProjectList::empty().admit(
    Checkout(backend=@app.BackendId::git(), store=super_store, root=super_root),
    title=@app.ProjectTitle::ProjectTitle("app"),
    caption=None,
    now,
  )
  let (list2, _, _) = list1.admit(
    Checkout(backend=@app.BackendId::git(), store=super_store, root=linked_root),
    title=@app.ProjectTitle::ProjectTitle("app"),
    caption=None,
    now,
  )
  let (list3, adm_sub, _) = list2.admit(
    Checkout(backend=@app.BackendId::git(), store=sub_store, root=sub_root),
    title=@app.ProjectTitle::ProjectTitle("lib"),
    caption=None,
    now,
  )
  let super_id = match adm_super {
    Added(e, _) | Existing(e, _) => e.id
  }
  let sub_id = match adm_sub {
    Added(e, _) | Existing(e, _) => e.id
  }
  @expect.for_all(
    (depth : UInt32) => {
      let sub_depth = 1 + pick(depth, 4)
      let suffix = Array::make(sub_depth, "pkg").join("/")
      let inside_sub = @core.FolderPath::FolderPath(
        "/code/app/vendor/lib/\{suffix}",
        Linux,
      )
      let inside_linked = @core.FolderPath::FolderPath(
        "/worktrees/app-feat/\{suffix}",
        Linux,
      )
      let inside_super = @core.FolderPath::FolderPath(
        "/code/app/src/\{suffix}",
        Linux,
      )
      @expect.expect_all(s => {
        s
        .expect(list3.project_of_folder(inside_sub).map(p => (p.0.id, p.1)))
        .to_equal(Some((sub_id, Some(@core.workspace_id_of(sub_root)))))
        s
        .expect(list3.project_of_folder(inside_linked).map(p => (p.0.id, p.1)))
        .to_equal(Some((super_id, Some(@core.workspace_id_of(linked_root)))))
        s
        .expect(list3.project_of_folder(inside_super).map(p => (p.0.id, p.1)))
        .to_equal(Some((super_id, Some(@core.workspace_id_of(super_root)))))
      })
    },
    count=100,
    max_size=10,
    max_shrinks=50,
    seed=8503,
  )
}

///|
#derive(Debug)
priv struct OffsetTimestampCase {
  days : UInt32
  secs : UInt32
  offset_mins : Int32
}

///|
impl @quickcheck.Arbitrary for OffsetTimestampCase with fn arbitrary(
  size,
  state,
) {
  {
    days: @quickcheck.Arbitrary::arbitrary(size, state),
    secs: @quickcheck.Arbitrary::arbitrary(size, state),
    offset_mins: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for OffsetTimestampCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.days, self.secs, self.offset_mins)).map(t => {
    days: t.0,
    secs: t.1,
    offset_mins: t.2,
  })
}

///|
fn two_digits(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
test "law: non-UTC +/-HH:MM RFC 3339 offsets parse to the exact same UnixMillis instant as UTC" {
  @expect.for_all(
    (input : OffsetTimestampCase) => {
      // Start at least 1 day after epoch so negative offsets stay >= 1970-01-01.
      let day = 2L + (input.days % 300_000U).to_int64()
      let sec = (input.secs % 86_400U).to_int64()
      let utc_ms = day * 86_400_000L + sec * 1000L
      let utc_ts = @app.UnixMillis::UnixMillis(utc_ms)
      let raw_off = input.offset_mins % 1440
      let sign = if raw_off < 0 { "-" } else { "+" }
      let abs_off = if raw_off < 0 { -raw_off } else { raw_off }
      let off_h = abs_off / 60
      let off_m = abs_off % 60
      let local_ms = utc_ms + raw_off.to_int64() * 60_000L
      let local_ts = @app.UnixMillis::UnixMillis(local_ms)
      let local_utc_text = @core.format_utc_timestamp(local_ts)
      let without_z = local_utc_text[:local_utc_text.length() - 1].to_owned()
      let with_offset = "\{without_z}\{sign}\{two_digits(off_h)}:\{two_digits(off_m)}"
      let parsed = @core.parse_offset_datetime(with_offset)
      @expect.expect(parsed, label="offset \{with_offset}").to_equal(utc_ts)
    },
    count=200,
    max_size=50,
    max_shrinks=100,
    seed=8504,
  )
}

///|
test "law: projects.toml rejects local datetimes, duplicate anchors, dual/missing anchors, and newer formats" {
  let bad_inputs : ReadOnlyArray[(String, String)] = [
    (
      "local datetime without offset", "format = 1\n\n[[projects]]\nadded = 2025-12-03T00:00:00\nfolder = \"/code/a\"\n",
    ),
    (
      "duplicate folder anchor", "format = 1\n\n[[projects]]\nadded = 2025-12-03T00:00:00Z\nfolder = \"/code/a\"\n\n[[projects]]\nadded = 2025-12-03T00:00:00Z\nfolder = \"/code/./a/\"\n",
    ),
    (
      "both folder and repository", "format = 1\n\n[[projects]]\nadded = 2025-12-03T00:00:00Z\nfolder = \"/code/a\"\n[projects.repository]\nbackend = \"git\"\nstore = \"/code/a/.git\"\n",
    ),
    (
      "neither folder nor repository", "format = 1\n\n[[projects]]\nadded = 2025-12-03T00:00:00Z\n",
    ),
  ]
  for pair in bad_inputs {
    let (label, content) = pair
    let ok = try {
      ignore(@core.ProjectList::of_file_text(content, Linux))
      false
    } catch {
      @core.ProjectFileError::Damaged(_) => true
      _ => false
    }
    assert_true(ok, msg="expected Damaged for \{label}")
  }
  let newer_ok = try {
    ignore(@core.ProjectList::of_file_text("format = 3\n", Linux))
    false
  } catch {
    @core.ProjectFileError::NewerFormat(3) => true
    _ => false
  }
  assert_true(newer_ok, msg="expected NewerFormat(3)")
}

///|
#derive(Debug)
priv struct UnionWireInput {
  tag : UInt32
  num : UInt32
}

///|
impl @quickcheck.Arbitrary for UnionWireInput with fn arbitrary(size, state) {
  {
    tag: @quickcheck.Arbitrary::arbitrary(size, state),
    num: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for UnionWireInput with fn shrink(self) {
  @shrink.Shrink::shrink((self.tag, self.num)).map(p => { tag: p.0, num: p.1, })
}

///|
fn[T : ToJson + @json.FromJson] json_round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(@json.to_json(value).stringify()))
}

///|
test "law: wrapper-encoded contract unions round-trip losslessly via JSON" {
  @expect.for_all(
    (input : UnionWireInput) => {
      let ws_id = @app.WorkspaceId::WorkspaceId("urn:mc:ws:demo-11223344")
      let src_id = @app.SourceId::SourceId("urn:mc:src:org-kb-33333333")
      let n = (input.num % 10000U).reinterpret_as_int()
      let limit : @app.DiscoveryLimit = match pick(input.tag, 3) {
        0 => Folders(n)
        1 => Depth(n)
        _ => Names(n)
      }
      let bundle_kind : @app.BundleKind = match pick(input.tag, 2) {
        0 => Okf(version="0.3")
        _ => Folder
      }
      let container : @app.BundleContainer = match pick(input.tag, 2) {
        0 => Workspace
        _ => Mount(src_id)
      }
      let location : @app.BundleLocation = match pick(input.tag, 2) {
        0 => Root
        _ => Subpath(@app.TreePath::TreePath("kb/sub-\{n}"))
      }
      let bundle_status : @app.BundleStatus = match pick(input.tag, 3) {
        0 => Available
        1 => EscapesContainer
        _ => Unavailable("err-\{n}")
      }
      let role : @app.WireArtifactRole = match pick(input.tag, 6) {
        0 => Proposal
        1 => Design
        2 => RequirementsSpecification(Proposed)
        3 => Tasks
        4 => RequirementsSpecification(Current)
        _ => Custom("custom-\{n}")
      }
      let requirement : @app.WireRequirement = {
        change: match pick(input.tag, 5) {
          0 => None
          1 => Some(Added)
          2 => Some(Modified)
          3 => Some(Removed)
          _ => Some(Renamed(from="earlier-\{n}"))
        },
        title: "requirement-\{n}",
        text: "",
        scenarios: [],
      }
      let intent_status : @app.WireIntentStatus = match pick(input.tag, 4) {
        0 => Active
        1 => ReadyToVerify
        2 => Archived
        _ => Blocked("blocked-\{n}")
      }
      let runtime : @app.InstanceRuntimeState = match pick(input.tag, 3) {
        0 =>
          Running(
            version=@contracts.version(),
            address="http://127.0.0.1:3090",
            total_views=@app.ViewCount::ViewCount(n),
            browser_views=@app.ViewCount::zero(),
            desktop_views=@app.ViewCount::ViewCount(n),
          )
        1 => Silent
        _ => NewerFormat(2 + n % 5)
      }
      let target : @app.AddedTarget = match pick(input.tag, 2) {
        0 => WorkspaceRoot(ws_id)
        _ => RepositoryOnly
      }
      let unavail : @app.UnavailableReason = match pick(input.tag, 5) {
        0 => StoreMissing
        1 => BackendNotKnown(@app.BackendId::BackendId("jj"))
        2 => ToolMissing
        3 => TimedOut
        _ => Failed("fail-\{n}")
      }
      let set_err : @app.WorkspaceSetError = match pick(input.tag, 3) {
        0 => NoWorkspace
        1 => DuplicateWorkspace(ws_id)
        _ => DefaultNotMember(ws_id)
      }
      @expect.expect_all(s => {
        s.expect(json_round_trip(limit), label="DiscoveryLimit").to_equal(limit)
        s
        .expect(json_round_trip(bundle_kind), label="BundleKind")
        .to_equal(bundle_kind)
        s
        .expect(json_round_trip(container), label="BundleContainer")
        .to_equal(container)
        s
        .expect(json_round_trip(location), label="BundleLocation")
        .to_equal(location)
        s
        .expect(json_round_trip(bundle_status), label="BundleStatus")
        .to_equal(bundle_status)
        s.expect(json_round_trip(role), label="WireArtifactRole").to_equal(role)
        s
        .expect(json_round_trip(requirement), label="WireRequirement")
        .to_equal(requirement)
        s
        .expect(json_round_trip(intent_status), label="WireIntentStatus")
        .to_equal(intent_status)
        s
        .expect(json_round_trip(runtime), label="InstanceRuntimeState")
        .to_equal(runtime)
        s.expect(json_round_trip(target), label="AddedTarget").to_equal(target)
        s
        .expect(json_round_trip(unavail), label="UnavailableReason")
        .to_equal(unavail)
        s
        .expect(json_round_trip(set_err), label="WorkspaceSetError")
        .to_equal(set_err)
      })
    },
    count=150,
    max_size=16,
    max_shrinks=100,
    seed=8505,
  )
}
