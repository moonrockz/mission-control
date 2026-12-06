///|
/// Property-based laws for `workspace-sources` (`SRC-1`, `SRC-2`, `SRC-3`):
/// - `TreePath` confinement across all platforms
/// - Workspace-scoped and trust-scoped `SourceId` determinism and uniqueness
/// - Name-collision trust precedence across trusted vs untrusted config layers
/// - `WorkspaceSources` JSON round-trip fidelity

///|
#derive(Debug)
priv struct TreePathInput {
  seg_count : UInt32
  seg_seed : UInt32
  platform_idx : UInt32
  bad_kind : UInt32
}

///|
impl @quickcheck.Arbitrary for TreePathInput with fn arbitrary(size, state) {
  {
    seg_count: @quickcheck.Arbitrary::arbitrary(size, state),
    seg_seed: @quickcheck.Arbitrary::arbitrary(size, state),
    platform_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    bad_kind: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for TreePathInput with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.seg_count, self.seg_seed, self.platform_idx, self.bad_kind),
  ).map(t => {
    seg_count: t.0,
    seg_seed: t.1,
    platform_idx: t.2,
    bad_kind: t.3,
  })
}

///|
let valid_tree_segments : ReadOnlyArray[String] = [
  "openspec", "docs", "shared", "glossary", "kb-root", "a_b.c", "specs", "v1", "目標",
  "café",
]

///|
test "law: TreePath accepts safe relative paths confined to workspace root and rejects traversal, backslash, colon, and overlong paths" {
  @expect.for_all(
    (input : TreePathInput) => {
      let count = pick(input.seg_count, 5) + 1
      let segs : Array[String] = []
      for i in 0..<count {
        let idx = pick(
          input.seg_seed + i.reinterpret_as_uint() * 7U,
          valid_tree_segments.length(),
        )
        segs.push(valid_tree_segments[idx])
      }
      let joined = segs.join("/")
      let tp = @app.TreePath::TreePath(joined)
      let platform = platforms[pick(input.platform_idx, platforms.length())]
      let root = match platform {
        Windows => @core.FolderPath::FolderPath("C:\\code\\payments", Windows)
        MacOs | Linux =>
          @core.FolderPath::FolderPath("/code/payments", platform)
      }
      let child = root.join_tree(tp)
      // Construct an adversarial variant that must always fail validation.
      let (bad_text, expected_rule) : (String, @app.TreePathRule) = match
        pick(input.bad_kind, 9) {
        0 => ("", Empty)
        1 => ("/" + joined, AbsolutePath)
        2 => (joined + "\\evil", BackslashNotAllowed)
        3 => ("C:" + joined, ColonNotAllowed)
        4 => (joined + "/../secrets", PathTraversal)
        5 => ("./" + joined, DotSegment)
        6 => (joined + "//extra", EmptySegment)
        7 => (joined + "\n", ControlChar)
        _ => {
          let buf = StringBuilder()
          for _ in 0..<257 {
            buf.write_char('é')
          }
          (buf.to_string(), TooLong)
        }
      }
      let bad_result : Result[@app.TreePath, @app.TreePathError] = Ok(
        @app.TreePath::TreePath(bad_text),
      ) catch {
        err => Err(err)
      }
      @expect.expect_all(s => {
        s.expect(tp.to_string(), label="TreePath string").to_equal(joined)
        s
        .expect(tp.segments(), label="TreePath segments")
        .to_equal(ReadOnlyArray::from_array(segs))
        s
        .expect(root.contains(child), label="join_tree stays inside root")
        .to_equal(true)
        s
        .expect(
          bad_result,
          label="adversarial TreePath rejected with expected rule",
        )
        .to_equal(Err(InvalidTreePath(text=bad_text, rule=expected_rule)))
      })
    },
    count=200,
    max_size=24,
    seed=0x53524331UL,
  )
}

///|
#derive(Debug)
priv struct SourceIdInput {
  ws_a_idx : UInt32
  ws_b_delta : UInt32
  name_idx : UInt32
  tier_a_idx : UInt32
  tier_b_delta : UInt32
  has_kind : Bool
}

///|
impl @quickcheck.Arbitrary for SourceIdInput with fn arbitrary(size, state) {
  {
    ws_a_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    ws_b_delta: @quickcheck.Arbitrary::arbitrary(size, state),
    name_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    tier_a_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    tier_b_delta: @quickcheck.Arbitrary::arbitrary(size, state),
    has_kind: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for SourceIdInput with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.ws_a_idx,
      self.ws_b_delta,
      self.name_idx,
      self.tier_a_idx,
      self.tier_b_delta,
    ),
  ).map(t => {
    ws_a_idx: t.0,
    ws_b_delta: t.1,
    name_idx: t.2,
    tier_a_idx: t.3,
    tier_b_delta: t.4,
    has_kind: self.has_kind,
  })
}

///|
let sample_ws_paths : ReadOnlyArray[String] = [
  "/code/payments", "/code/payments-wt1", "/code/payments-wt2", "/code/billing",
  "/code/ledger", "/code/identity",
]

///|
let sample_source_names : ReadOnlyArray[String] = [
  "openspec", "org-kb", "shared", "docs", "pci-rules", "glossary_v2",
]

///|
let all_trust_tiers : ReadOnlyArray[@app.TrustTier] = [
  ProjectMount,
  LocalMount,
  UserMount,
  SystemMount,
]

///|
test "law: SourceId is deterministic and distinct across peer workspaces and colliding trust tiers" {
  @expect.for_all(
    (input : SourceIdInput) => {
      let n_ws = sample_ws_paths.length()
      let idx_a = pick(input.ws_a_idx, n_ws)
      let idx_b = (idx_a + pick(input.ws_b_delta, n_ws - 1) + 1) % n_ws
      let ws_a = @core.workspace_id_of(
        @core.FolderPath::FolderPath(sample_ws_paths[idx_a], Linux),
      )
      let ws_b = @core.workspace_id_of(
        @core.FolderPath::FolderPath(sample_ws_paths[idx_b], Linux),
      )
      let name = @app.SourceName::SourceName(
        sample_source_names[pick(input.name_idx, sample_source_names.length())],
      )
      let n_tiers = all_trust_tiers.length()
      let t_a_i = pick(input.tier_a_idx, n_tiers)
      let t_b_i = (t_a_i + pick(input.tier_b_delta, n_tiers - 1) + 1) % n_tiers
      let tier_a = all_trust_tiers[t_a_i]
      let tier_b = all_trust_tiers[t_b_i]
      let kind : @app.MountKind? = if input.has_kind {
        Some(@app.MountKind::folder())
      } else {
        None
      }
      let loc = @app.InTreeLocation::Subpath(
        @app.TreePath::TreePath("openspec"),
      )
      let in_tree_a1 = @core.source_id_in_tree(
        ws_a,
        @app.AdapterId::openspec(),
        name,
        loc,
      )
      let in_tree_a2 = @core.source_id_in_tree(
        ws_a,
        @app.AdapterId::openspec(),
        name,
        loc,
      )
      let in_tree_b = @core.source_id_in_tree(
        ws_b,
        @app.AdapterId::openspec(),
        name,
        loc,
      )
      let m_ws_a_t_a_1 = @core.source_id_mounted(ws_a, tier_a, kind, name)
      let m_ws_a_t_a_2 = @core.source_id_mounted(ws_a, tier_a, kind, name)
      let m_ws_b_t_a = @core.source_id_mounted(ws_b, tier_a, kind, name)
      let m_ws_a_t_b = @core.source_id_mounted(ws_a, tier_b, kind, name)
      @expect.expect_all(s => {
        s
        .expect(in_tree_a1, label="in-tree SourceId deterministic")
        .to_equal(in_tree_a2)
        s
        .expect(
          @app.SourceId::SourceId(in_tree_a1.to_string()),
          label="in-tree SourceId valid URN",
        )
        .to_equal(in_tree_a1)
        s
        .expect(
          in_tree_a1 != in_tree_b,
          label="peer worktrees distinct in-tree IDs",
        )
        .to_equal(true)
        s
        .expect(m_ws_a_t_a_1, label="mounted SourceId deterministic")
        .to_equal(m_ws_a_t_a_2)
        s
        .expect(
          @app.SourceId::SourceId(m_ws_a_t_a_1.to_string()),
          label="mounted SourceId valid URN",
        )
        .to_equal(m_ws_a_t_a_1)
        s
        .expect(
          m_ws_a_t_a_1 != m_ws_b_t_a,
          label="peer worktrees distinct mounted IDs",
        )
        .to_equal(true)
        s
        .expect(
          m_ws_a_t_a_1 != m_ws_a_t_b,
          label="colliding trust tiers distinct mounted IDs",
        )
        .to_equal(true)
        s
        .expect(
          in_tree_a1 != m_ws_a_t_a_1,
          label="in-tree and mounted IDs distinct",
        )
        .to_equal(true)
      })
    },
    count=200,
    max_size=24,
    seed=0x53524332UL,
  )
}

///|
#derive(Debug)
priv struct CollisionInput {
  name_idx : UInt32
  trusted_is_user : Bool
  untrusted_kind : UInt32
}

///|
impl @quickcheck.Arbitrary for CollisionInput with fn arbitrary(size, state) {
  {
    name_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    trusted_is_user: @quickcheck.Arbitrary::arbitrary(size, state),
    untrusted_kind: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for CollisionInput with fn shrink(self) {
  @shrink.Shrink::shrink((self.name_idx, self.untrusted_kind)).map(t => {
    name_idx: t.0,
    trusted_is_user: self.trusted_is_user,
    untrusted_kind: t.1,
  })
}

///|
fn run_mount_cfg(
  inquiry : @core.Inquiry[@core.MountConfigResult],
  files : Map[String, @core.FileText],
) -> @core.MountConfigResult {
  let mut step = inquiry
  for _ in 0..<2048 {
    match step {
      Done(res) => return res
      ReadFile(path, next) | ReadFileUpTo(path, _, next) =>
        step = next(files.get(path.to_string()).unwrap_or(Missing))
      Names(dir, next) => {
        let dir_str = dir.to_string()
        let prefix = if dir_str == "/" { "/" } else { dir_str + "/" }
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        step = next(
          if entries.is_empty() {
            Missing
          } else {
            Entries(ReadOnlyArray::from_array(entries))
          },
        )
      }
      Look(_, next) => step = next(Missing)
      RealPath(path, next) => step = next(Resolved(path))
      Run(_, next) => step = next(NotInstalled)
    }
  }
  panic()
}

///|
test "law: untrusted project or local mount never overrides trusted system or user mount of the same name" {
  @expect.for_all(
    (input : CollisionInput) => {
      let raw_name = sample_source_names[pick(
          input.name_idx,
          sample_source_names.length(),
        )]
      let ws_root = @core.FolderPath::FolderPath("/code/payments", Linux)
      let ws_id = @core.workspace_id_of(ws_root)
      let env : @core.HostEnv = {
        platform: Linux,
        system_config_dir: None,
        user_config_dir: None,
        env_vars: [
          ("HOME", "/home/ada"),
          ("XDG_CONFIG_HOME", "/home/ada/.config"),
        ],
      }
      let trusted_path = if input.trusted_is_user {
        "/home/ada/.config/mission-control/mission-control.toml"
      } else {
        "/etc/mission-control/mission-control.toml"
      }
      let expected_trusted_tier : @app.TrustTier = if input.trusted_is_user {
        UserMount
      } else {
        SystemMount
      }
      let trusted_toml =
        $|[workspace.mounts.\{raw_name}]
        $|kind = "folder"
        $|role = "knowledge-base"
        $|path = "/org/trusted-kb"
        $|
      let untrusted_toml =
        $|[workspace.mounts.\{raw_name}]
        $|kind = "folder"
        $|role = "knowledge-base"
        $|path = "local-kb"
        $|
      let files : Map[String, @core.FileText] = Map([])
      files[trusted_path] = Found(trusted_toml)
      let expected_untrusted_tier : @app.TrustTier = match
        pick(input.untrusted_kind, 3) {
        0 => {
          files["/code/payments/mission-control.toml"] = Found(untrusted_toml)
          ProjectMount
        }
        1 => {
          files["/code/payments/mission-control.toml"] = Found("")
          files["/code/payments/mission-control.local.toml"] = Found(
            untrusted_toml,
          )
          LocalMount
        }
        _ => {
          files["/code/payments/mission-control.toml"] = Found("")
          files["/code/payments/mission-control.user.toml"] = Found(
            untrusted_toml,
          )
          LocalMount
        }
      }
      let res = run_mount_cfg(
        @core.load_workspace_mounts(Some(ws_id), Some(ws_root), env),
        files,
      )
      @expect.expect_all(s => {
        s.expect(res.mounts.length(), label="two distinct entries").to_equal(2)
        guard res.mounts[0] is Accepted(trusted_spec) else {
          s
          .expect(false, label="first entry must be Accepted trusted mount")
          .to_equal(true)
          return
        }
        guard res.mounts[1] is Refused(refused_entry) else {
          s
          .expect(false, label="second entry must be Refused untrusted mount")
          .to_equal(true)
          return
        }
        s
        .expect(trusted_spec.trust(), label="trusted tier preserved")
        .to_equal(expected_trusted_tier)
        s
        .expect(
          trusted_spec.target().display(),
          label="trusted target preserved",
        )
        .to_equal("/org/trusted-kb")
        s
        .expect(refused_entry.trust, label="untrusted tier preserved")
        .to_equal(expected_untrusted_tier)
        s
        .expect(refused_entry.reason, label="refused as ShadowsTrustedMount")
        .to_equal(ShadowsTrustedMount)
        let trusted_id = @core.source_id_mounted(
          ws_id,
          trusted_spec.trust(),
          Some(trusted_spec.kind),
          trusted_spec.name,
        )
        s
        .expect(
          trusted_id != refused_entry.id,
          label="distinct URNs on collision",
        )
        .to_equal(true)
      })
    },
    count=120,
    max_size=16,
    seed=0x53524333UL,
  )
}

///|
#derive(Debug)
priv struct WorkspaceSourcesJsonInput {
  in_tree_status_idx : UInt32
  resolved_status_idx : UInt32
  refusal_idx : UInt32
  problem_idx : UInt32
  root_location : Bool
  refused_has_kind : Bool
}

///|
impl @quickcheck.Arbitrary for WorkspaceSourcesJsonInput with fn arbitrary(
  size,
  state,
) {
  {
    in_tree_status_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    resolved_status_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    refusal_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    problem_idx: @quickcheck.Arbitrary::arbitrary(size, state),
    root_location: @quickcheck.Arbitrary::arbitrary(size, state),
    refused_has_kind: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for WorkspaceSourcesJsonInput with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.in_tree_status_idx,
      self.resolved_status_idx,
      self.refusal_idx,
      self.problem_idx,
    ),
  ).map(t => {
    in_tree_status_idx: t.0,
    resolved_status_idx: t.1,
    refusal_idx: t.2,
    problem_idx: t.3,
    root_location: self.root_location,
    refused_has_kind: self.refused_has_kind,
  })
}

///|
test "law: WorkspaceSources wire DTO round-trips losslessly through JSON" {
  @expect.for_all(
    (input : WorkspaceSourcesJsonInput) => {
      let ws_id = @core.workspace_id_of(
        @core.FolderPath::FolderPath("/code/payments", Linux),
      )
      let in_tree_status : @app.InTreeStatus = match
        pick(input.in_tree_status_idx, 3) {
        0 => Available
        1 => EscapesWorkspace
        _ => Unavailable("real path timed out")
      }
      let resolved_status : @app.ResolvedMountStatus = match
        pick(input.resolved_status_idx, 3) {
        0 => Available
        1 => Missing
        _ => Unavailable("permission denied")
      }
      let refusal : @app.MountRefusalReason = match pick(input.refusal_idx, 6) {
        0 => InvalidPath(InvalidTreePath(text="../secrets", rule=PathTraversal))
        1 => WriteAccessNotAllowed
        2 => EscapesWorkspace
        3 => ShadowsTrustedMount
        4 => UnknownMountKind(@app.MountKind::MountKind("s3"))
        _ => InvalidEntry("missing role")
      }
      let origin = @app.ConfigOrigin::ConfigOrigin(
        "/code/payments/mission-control.toml",
      )
      let problem : @app.SourceProblem = match pick(input.problem_idx, 9) {
        0 => ConfigReadFailed(origin~, reason="read timed out")
        1 => ConfigParseFailed(origin~, reason="unexpected token")
        2 => ConfigTooLarge(origin~)
        3 => InvalidBundleEntry(origin~, name="fx", reason="path is required")
        4 =>
          InvalidDiscoverySetting(
            origin~,
            key="okf_scan",
            reason="expected true or false",
          )
        5 =>
          DiscoveryLimitReached(
            strategy=@app.StrategyId::okf_scan(),
            container=Workspace,
            limit=Folders(8192),
          )
        6 =>
          DiscoveryLimitReached(
            strategy=@app.StrategyId::okf_scan(),
            container=Workspace,
            limit=Depth(32),
          )
        7 =>
          DiscoveryLimitReached(
            strategy=@app.StrategyId::legacy(),
            container=Workspace,
            limit=Names(64),
          )
        _ => InvalidMountName(origin~, name="Bad Name", rule=InvalidStart)
      }
      let location : @app.InTreeLocation = if input.root_location {
        WorkspaceRoot
      } else {
        Subpath(@app.TreePath::TreePath("openspec"))
      }
      let kind_opt : @app.MountKind? = if input.refused_has_kind {
        Some(@app.MountKind::folder())
      } else {
        None
      }
      let payload : @app.WorkspaceSources = {
        workspace: ws_id,
        sources: [
          InTree({
            id: @core.source_id_in_tree(
              ws_id,
              @app.AdapterId::openspec(),
              @app.SourceName::SourceName("openspec"),
              location,
            ),
            name: @app.SourceName::SourceName("openspec"),
            adapter: @app.AdapterId::openspec(),
            role: Intent,
            location,
            path: "/code/payments/openspec",
            access: ReadWrite,
            status: in_tree_status,
          }),
          Mounted(
            Resolved({
              id: @core.source_id_mounted(
                ws_id,
                UserMount,
                Some(@app.MountKind::folder()),
                @app.SourceName::SourceName("org-kb"),
              ),
              name: @app.SourceName::SourceName("org-kb"),
              kind: @app.MountKind::folder(),
              role: KnowledgeBase,
              target: "/org/pci-kb",
              resolved_path: "/org/pci-kb",
              access: ReadOnly,
              trust: UserMount,
              origin,
              status: resolved_status,
            }),
          ),
          Mounted(
            Refused({
              id: @core.source_id_mounted(
                ws_id,
                ProjectMount,
                kind_opt,
                @app.SourceName::SourceName("escape"),
              ),
              name: @app.SourceName::SourceName("escape"),
              kind: kind_opt,
              role: if input.refused_has_kind {
                Some(Dictionary)
              } else {
                None
              },
              target: if input.refused_has_kind {
                Some("../secrets")
              } else {
                None
              },
              trust: ProjectMount,
              origin,
              reason: refusal,
            }),
          ),
        ],
        problems: [problem],
      }
      let round_tripped : @app.WorkspaceSources = @json.from_json(
        payload.to_json(),
      )
      @expect.expect(round_tripped, label="WorkspaceSources JSON round-trip").to_equal(
        payload,
      )
    },
    count=150,
    max_size=16,
    seed=0x53524334UL,
  )
}

// ===========================================================================
// Law Family: bundle discovery (`bundle-discovery`)
// ===========================================================================

///|
#derive(Debug)
priv struct DiscoveryInput {
  workspace_cells : UInt32
  mount_cells : UInt32
  rotation : UInt32
  reversed : Bool
  scopes_swapped : Bool
}

///|
impl @quickcheck.Arbitrary for DiscoveryInput with fn arbitrary(size, state) {
  {
    workspace_cells: @quickcheck.Arbitrary::arbitrary(size, state),
    mount_cells: @quickcheck.Arbitrary::arbitrary(size, state),
    rotation: @quickcheck.Arbitrary::arbitrary(size, state),
    reversed: @quickcheck.Arbitrary::arbitrary(size, state),
    scopes_swapped: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for DiscoveryInput with fn shrink(self) {
  @shrink.Shrink::shrink(
    (self.workspace_cells, self.mount_cells, self.rotation),
  ).map(t => {
    workspace_cells: t.0,
    mount_cells: t.1,
    rotation: t.2,
    reversed: self.reversed,
    scopes_swapped: self.scopes_swapped,
  })
}

///|
let workspace_bundle_pool : ReadOnlyArray[String] = [
  "a", "b", "kb/c", "kb/d/e", "notes", "x/y/z",
]

///|
let mount_bundle_pool : ReadOnlyArray[String] = ["p", "q/r", "q/s"]

///|
/// Adds an `index.md` for each pool entry whose cell is 1 (OKF) or 2 (plain).
fn add_pool_files(
  files : Map[String, @core.FileText],
  root : String,
  pool : ReadOnlyArray[String],
  cells : UInt32,
) -> Unit {
  let mut rest = cells
  for location in pool {
    let cell = rest % 3U
    rest = rest / 3U
    if cell == 1U {
      files["\{root}/\{location}/index.md"] = Found(
        "---\nokf_version: \"0.3\"\n---\n",
      )
    } else if cell == 2U {
      files["\{root}/\{location}/index.md"] = Found("# Notes\n")
    }
  }
}

///|
/// Answers the questions of `discover_bundles` over a map of files. The order
/// of the names in each listing follows `rotation` and `reversed`.
fn run_discovery(
  inquiry : @core.Inquiry[
    (ReadOnlyArray[@core.DomainBundleSource], ReadOnlyArray[@app.SourceProblem]),
  ],
  files : Map[String, @core.FileText],
  rotation~ : Int32,
  reversed~ : Bool,
) -> (
  ReadOnlyArray[@core.DomainBundleSource],
  ReadOnlyArray[@app.SourceProblem],
) {
  let exists = fn(key : String) {
    files.contains(key) || files.keys().any(p => p.has_prefix(key + "/"))
  }
  let mut step = inquiry
  for _ in 0..<100000 {
    match step {
      Done(res) => return res
      ReadFile(path, next) | ReadFileUpTo(path, _, next) =>
        step = next(files.get(path.to_string()).unwrap_or(Missing))
      Look(path, next) => {
        let key = path.to_string()
        step = next(
          if files.contains(key) {
            File
          } else if exists(key) {
            Folder
          } else {
            Missing
          },
        )
      }
      RealPath(path, next) =>
        step = next(
          if exists(path.to_string()) {
            Resolved(path)
          } else {
            Missing
          },
        )
      Names(dir, next) => {
        let prefix = dir.to_string() + "/"
        let entries : Array[String] = []
        for path, _ in files {
          guard path.has_prefix(prefix) else { continue }
          let rest = path[prefix.length():].to_owned()
          let name = match rest.find("/") {
            Some(at) => rest[:at].to_owned()
            None => rest
          }
          if !entries.contains(name) {
            entries.push(name)
          }
        }
        if entries.is_empty() {
          step = next(Missing)
        } else {
          let turned : Array[String] = []
          for i in 0..<entries.length() {
            turned.push(entries[(i + rotation) % entries.length()])
          }
          if reversed {
            turned.rev_in_place()
          }
          step = next(Entries(ReadOnlyArray::from_array(turned)))
        }
      }
      Run(_, next) => step = next(NotInstalled)
    }
  }
  panic()
}

///|
fn render_discovery(
  result : (
    ReadOnlyArray[@core.DomainBundleSource],
    ReadOnlyArray[@app.SourceProblem],
  ),
) -> String {
  let (bundles, problems) = result
  let lines = bundles
    .iter()
    .map(b => b.to_wire().to_json().stringify())
    .collect()
  let problem_lines : Array[String] = problems
    .iter()
    .map(p => p.to_json().stringify())
    .collect()
  problem_lines.sort()
  lines.join("\n") + "\n--\n" + problem_lines.join("\n")
}

///|
test "law: discover_bundles gives the same bundles for any order of the folder names and of the scopes" {
  @expect.for_all(
    (input : DiscoveryInput) => {
      let files : Map[String, @core.FileText] = Map([])
      add_pool_files(files, "/w", workspace_bundle_pool, input.workspace_cells)
      add_pool_files(files, "/m", mount_bundle_pool, input.mount_cells)
      files["/w/keep.txt"] = Found("")
      files["/m/keep.txt"] = Found("")
      let ws_root = @core.FolderPath::FolderPath("/w", Linux)
      let mount_root = @core.FolderPath::FolderPath("/m", Linux)
      let ws_id = @core.workspace_id_of(ws_root)
      let mount_id = @core.source_id_bundle(
        ws_id,
        Workspace,
        Root,
        @app.SourceName::SourceName("org-kb"),
      )
      let workspace_scope : @core.BundleScope = {
        scope: {
          container: Workspace,
          root: ws_root,
          real_root: ws_root,
          declared: [],
        },
        access: ReadWrite,
        root_name: @app.SourceName::SourceName("kb-root"),
      }
      let mount_scope : @core.BundleScope = {
        scope: {
          container: Mount(mount_id),
          root: mount_root,
          real_root: mount_root,
          declared: [],
        },
        access: ReadOnly,
        root_name: @app.SourceName::SourceName("org-kb"),
      }
      let discover = fn(
        scopes : ReadOnlyArray[@core.BundleScope],
        rotation : Int32,
        reversed : Bool,
      ) {
        render_discovery(
          run_discovery(
            @core.discover_bundles(
              ws_id,
              scopes,
              @core.default_bundle_strategies(),
              @core.DiscoveryPlan::default(),
            ),
            files,
            rotation~,
            reversed~,
          ),
        )
      }
      let base = discover([workspace_scope, mount_scope], 0, false)
      let scopes : ReadOnlyArray[@core.BundleScope] = if input.scopes_swapped {
        [mount_scope, workspace_scope]
      } else {
        [workspace_scope, mount_scope]
      }
      let turned = discover(scopes, pick(input.rotation, 7), input.reversed)
      assert_eq(turned, base)
    },
    count=100,
    max_size=16,
    max_shrinks=100,
    seed=0x53524335UL,
  )
}

///|
#derive(Debug)
priv struct BundleIdInput {
  first_container : UInt32
  first_location : UInt32
  second_container : UInt32
  second_location : UInt32
}

///|
impl @quickcheck.Arbitrary for BundleIdInput with fn arbitrary(size, state) {
  {
    first_container: @quickcheck.Arbitrary::arbitrary(size, state),
    first_location: @quickcheck.Arbitrary::arbitrary(size, state),
    second_container: @quickcheck.Arbitrary::arbitrary(size, state),
    second_location: @quickcheck.Arbitrary::arbitrary(size, state),
  }
}

///|
impl @shrink.Shrink for BundleIdInput with fn shrink(self) {
  @shrink.Shrink::shrink(
    (
      self.first_container,
      self.first_location,
      self.second_container,
      self.second_location,
    ),
  ).map(t => {
    first_container: t.0,
    first_location: t.1,
    second_container: t.2,
    second_location: t.3,
  })
}

///|
let bundle_location_texts : ReadOnlyArray[String] = [
  "", "kb", "kb/finance", "kb/finance/fx", "docs", "docs/kb", "notes", "a/b/c", "bundles/fx",
  "bundles/morphir/morphir-cli", "glossary", "x",
]

///|
test "law: source_id_bundle is injective over the container and the location of a bundle" {
  let ws_id = @core.workspace_id_of(@core.FolderPath::FolderPath("/w", Linux))
  let mounts : Array[@app.BundleContainer] = [Workspace]
  for name in ["org-kb", "shared-kb", "team-kb"] {
    mounts.push(
      Mount(
        @core.source_id_bundle(
          ws_id,
          Workspace,
          Root,
          @app.SourceName::SourceName(name),
        ),
      ),
    )
  }
  let name = @app.SourceName::SourceName("kb")
  let container_of = fn(seed : UInt32) { mounts[pick(seed, mounts.length())] }
  let location_of = fn(seed : UInt32) -> @app.BundleLocation raise {
    let text = bundle_location_texts[pick(seed, bundle_location_texts.length())]
    if text.is_empty() {
      Root
    } else {
      Subpath(@app.TreePath::TreePath(text))
    }
  }
  @expect.for_all(
    (input : BundleIdInput) => {
      let c1 = container_of(input.first_container)
      let l1 = location_of(input.first_location)
      let c2 = container_of(input.second_container)
      let l2 = location_of(input.second_location)
      let same_id = @core.source_id_bundle(ws_id, c1, l1, name) ==
        @core.source_id_bundle(ws_id, c2, l2, name)
      assert_eq(same_id, c1 == c2 && l1 == l2)
    },
    count=300,
    max_size=16,
    max_shrinks=100,
    seed=0x53524336UL,
  )
}
