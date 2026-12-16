// Property-based bidirectional laws for the Mission Control Tool Registry
// (REG-1, SCH-1):
// 1. 1:1 order and name parity with `server_commands`
// 2. Forward law: `validate_tool_input(spec.input_schema, spec.adapter.wrap(req.to_json()))`
//    passes for all 34 exposed tools across arbitrary request variants
// 3. Reverse law: schema-generated JSON payloads accepted by `validate_tool_input`
//    decode cleanly via each command's real `FromJson` after `spec.adapter.unwrap`
// 4. Root-object JSON Schema invariant for every exposed tool
// 5. Lossless JSON round-trips for all tool wire DTOs

///|
#derive(@debug.Debug)
priv struct Seed {
  s : UInt32
}

///|
impl @quickcheck.Arbitrary for Seed with fn arbitrary(size, state) {
  { s: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for Seed with fn shrink(self) {
  @shrink.Shrink::shrink(self.s).map(s => { s, })
}

///|
priv struct Dice {
  mut state : UInt32
}

///|
fn Dice::Dice(seed : UInt32) -> Dice {
  { state: seed ^ 0x9e3779b9U, }
}

///|
fn Dice::roll(self : Dice, n : Int32) -> Int32 {
  self.state = self.state * 1664525U + 1013904223U
  ((self.state >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn Dice::bool(self : Dice) -> Bool {
  self.roll(2) == 1
}

///|
fn[T] Dice::pick(self : Dice, items : ReadOnlyArray[T]) -> T {
  items[self.roll(items.length())]
}

///|
fn Dice::opt_str(self : Dice) -> String? {
  if self.bool() {
    Some(self.pick(["alpha", "beta-1", "docs/guide.md", "v1.2.3"]))
  } else {
    None
  }
}

///|
fn make_project_id(d : Dice) -> @app.ProjectId {
  let raw = d.pick([
    "urn:mc:proj:demo-12345678", "urn:mc:proj:mission-control-abcdef01", "urn:mc:proj:alpha-00000001",
  ])
  @app.ProjectId(raw) catch {
    _ => abort("valid constant project urn")
  }
}

///|
fn make_workspace_id(d : Dice) -> @app.WorkspaceId {
  let raw = d.pick([
    "urn:mc:ws:demo-main-12345678", "urn:mc:ws:feature-a-abcdef01", "urn:mc:ws:alpha-00000001",
  ])
  @app.WorkspaceId(raw) catch {
    _ => abort("valid constant workspace urn")
  }
}

///|
fn make_source_id(d : Dice) -> @app.SourceId {
  let raw = d.pick(["urn:mc:src:kb-main-12345678", "urn:mc:src:docs-abcdef01"])
  @app.SourceId(raw) catch {
    _ => abort("valid constant source urn")
  }
}

///|
fn make_comment_id(d : Dice) -> @app.CommentId {
  let raw = d.pick([
    "urn:mc:comment:01jf2m00000000000000000001", "urn:mc:comment:01jf2m00000000000000000002",
  ])
  @app.CommentId(raw) catch {
    _ => abort("valid constant comment urn")
  }
}

///|
fn make_resource_id(d : Dice) -> @app.ResourceId {
  let raw = d.pick([
    "urn:mc:res:01jf2k00000000000000000001", "urn:mc:res:01jf2k00000000000000000002",
  ])
  @app.ResourceId(raw) catch {
    _ => abort("valid constant resource urn")
  }
}

///|
fn make_workspace_ref(d : Dice) -> @app.WorkspaceRef {
  { project: make_project_id(d), workspace: make_workspace_id(d), }
}

///|
fn make_product_ref(d : Dice) -> @app.ProductRef {
  {
    title: d.pick(["Payments", "Ledger Suite", "Gateway"]),
    bundle_label: d.pick(["kb", "docs/kb"]),
    document_path: d.pick(["/products/payments/product.md", "/suite.md"]),
  }
}

///|
fn make_versioning_strategy(d : Dice) -> @app.VersioningStrategy {
  match d.roll(4) {
    0 => SemVer
    1 => CalVer
    2 => DateBased
    _ => Custom(d.pick(["quarter-release", "rolling-v2"]))
  }
}

///|
fn make_lifecycle(d : Dice) -> @app.ProductLifecycle {
  match d.roll(4) {
    0 => Experimental
    1 => Active
    2 => Deprecated
    _ => Custom(d.pick(["beta", "sunset"]))
  }
}

///|
fn make_charter_draft(d : Dice) -> @app.CharterDraft {
  if d.bool() {
    Inline(
      preamble="Core capability",
      why_it_exists=d.opt_str(),
      who_it_serves=d.opt_str(),
      what_it_does_not_do=d.opt_str(),
    )
  } else {
    Linked(path="/products/payments/charter.md", create_if_missing=d.bool())
  }
}

///|
fn make_requirement_draft(d : Dice) -> @app.RequirementDraft {
  if d.bool() {
    LinkExisting(
      bundle_label=d.opt_str(),
      path="/products/payments/requirements.md",
    )
  } else {
    ScaffoldNew(
      title="Requirements v1",
      path="/products/payments/requirements.md",
      version=d.opt_str(),
      date=d.opt_str(),
      status=d.opt_str(),
    )
  }
}

///|
fn make_connection_draft(d : Dice) -> @app.ConnectionDraft {
  let target : @app.ConnectionDraftTarget = if d.bool() {
    Resolved(bundle_label="kb", document_path="/products/auth/product.md")
  } else {
    RawPath(raw="../auth/product.md")
  }
  {
    target,
    relation: d.pick(["calls", "depends_on", "publishes"]),
    protocol: d.opt_str(),
    description: d.opt_str(),
  }
}

///|
fn make_attr(d : Dice) -> @app.ResourceAttribute {
  {
    key: d.pick(["x-tier", "x-sla"]),
    value: d.pick(["tier-1", "{\"ms\":50}"]),
    is_scalar: d.bool(),
  }
}

///|
fn[T] make_patch(d : Dice, make_val : (Dice) -> T) -> @app.FieldPatchDto[T] {
  match d.roll(3) {
    0 => Keep
    1 => Clear
    _ => Set(make_val(d))
  }
}

///|
fn make_product_save_mode(d : Dice) -> @app.ProductSaveMode {
  if d.bool() {
    let kind : @app.ProductResourceKind = d.pick([Product, Suite, Component])
    Create({
      kind,
      bundle_dir: d.pick(["kb", "docs/kb"]),
      document_path: "/products/demo/product.md",
      bootstrap_bundle: d.bool(),
      title: "Demo Product",
      description: d.opt_str(),
      component_kind: d.opt_str(),
      version: d.opt_str(),
      versioning_strategy: if d.bool() {
        Some(make_versioning_strategy(d))
      } else {
        None
      },
      lifecycle: if d.bool() {
        Some(make_lifecycle(d))
      } else {
        None
      },
      owner: d.opt_str(),
      suite: if d.bool() {
        Some(make_product_ref(d))
      } else {
        None
      },
      member_products: if d.bool() {
        [make_product_ref(d)]
      } else {
        []
      },
      parent_product: if d.bool() {
        Some(make_product_ref(d))
      } else {
        None
      },
      repositories: if d.bool() {
        ["https://example.org/repo"]
      } else {
        []
      },
      tags: if d.bool() {
        ["core", "api"]
      } else {
        []
      },
      charter: if d.bool() {
        Some(make_charter_draft(d))
      } else {
        None
      },
      requirements: if d.bool() {
        [make_requirement_draft(d)]
      } else {
        []
      },
      connections: if d.bool() {
        [make_connection_draft(d)]
      } else {
        []
      },
      depends_on: if d.bool() {
        ["auth"]
      } else {
        []
      },
      attributes: if d.bool() {
        [make_attr(d)]
      } else {
        []
      },
    })
  } else {
    Update({
      bundle_label: "kb",
      document_path: "/products/demo/product.md",
      expected_fingerprint: "fnv1a64:0123456789abcdef",
      title: make_patch(d, _ => "Updated Title"),
      description: make_patch(d, _ => "Updated Desc"),
      component_kind: make_patch(d, _ => "service"),
      version: make_patch(d, _ => "2.0.0"),
      versioning_strategy: make_patch(d, make_versioning_strategy),
      lifecycle: make_patch(d, make_lifecycle),
      owner: make_patch(d, _ => "platform-team"),
      suite: make_patch(d, make_product_ref),
      member_products: make_patch(d, d2 => [make_product_ref(d2)]),
      parent_product: make_patch(d, make_product_ref),
      repositories: make_patch(d, _ => ["https://example.org/r2"]),
      tags: make_patch(d, _ => ["v2"]),
      charter: make_patch(d, make_charter_draft),
      requirements: make_patch(d, d2 => [make_requirement_draft(d2)]),
      connections: make_patch(d, d2 => [make_connection_draft(d2)]),
      depends_on: make_patch(d, _ => ["billing"]),
      attributes_upsert: if d.bool() {
        [make_attr(d)]
      } else {
        []
      },
      attributes_remove: if d.bool() {
        ["x-old"]
      } else {
        []
      },
    })
  }
}

///|
fn make_child_policy(d : Dice) -> @app.ChildLifecyclePolicy {
  let snap : @app.ChildTargetSnapshot = {
    bundle_label: "kb",
    document_path: "/products/demo/components/api.md",
    title: "API",
    document_fingerprint: "fnv1a64:abcdef0123456789",
  }
  match d.roll(3) {
    0 => RefuseIfActiveChildren
    1 => Cascade(expected_children=[snap])
    _ => Detach(expected_children=[])
  }
}

///|
/// Builds a real contract request `ToJson` for any of the 45 exposed tools.
fn sample_contract_request_json(tool_id : String, d : Dice) -> Json {
  match tool_id {
    "app_info" | "list_projects" | "list_profiles" => Json::object({})
    "list_workspaces" | "list_runs" => make_project_id(d).to_json()
    "show_live_run" =>
      (
        {
          project: make_project_id(d),
          run_id: @app.LiveRunId(d.pick(["lr-alpha", "lr-beta-1"])) catch {
            _ => abort("valid live run id")
          },
        } : @app.ShowLiveRunRequest).to_json()
    "list_run_audit" =>
      (
        {
          project: make_project_id(d),
          run_id: @app.LiveRunId(d.pick(["lr-alpha", "lr-beta-1"])) catch {
            _ => abort("valid live run id")
          },
        } : @app.ListRunAuditRequest).to_json()
    "contribute_feedback" =>
      ToJson::to_json(@app.AgentFeedback::{
        workspace: make_workspace_ref(d),
        request: "agent-note",
        target: "general",
        text: "Review the label",
        context: Some("Plan"),
        scope: Some(make_project_id(d)),
        links: None,
        build: None,
        environment: None,
      })
    "list_products"
    | "list_workspace_sources"
    | "list_workspace_intent"
    | "list_workspace_dictionary"
    | "list_workspace_knowledge"
    | "evaluate_workspace_sdlc"
    | "list_workflows"
    | "validate_workflows"
    | "list_workspace_comments"
    | "list_workspace_problems"
    | "list_workspace_work"
    | "list_workspace_reviews"
    | "read_workspace_decision"
    | "state_store_status"
    | "convert_notes_log" => make_workspace_ref(d).to_json()
    "intent_sync_status" =>
      (
        { workspace: make_workspace_ref(d), item: d.opt_str(), } :
        @app.IntentSyncStatusRequest).to_json()
    "adopt_intent" =>
      (
        {
          workspace: make_workspace_ref(d),
          framework_path: "openspec/changes/demo/proposal.md",
          bundle: "kb",
          framework: if d.bool() {
            Some(@app.AdapterId::openspec())
          } else {
            None
          },
          source_workspace: if d.bool() {
            Some(make_workspace_ref(d))
          } else {
            None
          },
          intent_id: d.opt_str(),
          dry_run: d.bool(),
        } : @app.AdoptIntentRequest).to_json()
    "materialize_intent" =>
      (
        {
          workspace: make_workspace_ref(d),
          product_intent: "intent-1",
          framework: if d.bool() {
            @app.AdapterId::openspec()
          } else {
            @app.AdapterId::superpowers()
          },
          slug: "add-demo-feature",
          target_workspace: if d.bool() {
            Some(make_workspace_ref(d))
          } else {
            None
          },
          capability: d.opt_str(),
          date: if d.bool() {
            Some("2026-12-12")
          } else {
            None
          },
          dry_run: d.bool(),
        } : @app.MaterializeIntentRequest).to_json()
    "plan_intent_reconcile" =>
      (
        {
          workspace: make_workspace_ref(d),
          product_intent: "intent-1",
          resolutions: if d.bool() {
            [
              {
                section: Purpose,
                resolution: if d.bool() {
                  KeepProductScope
                } else {
                  ManualMergedDraft("Merged purpose.")
                },
              },
            ]
          } else {
            []
          },
        } : @app.PlanIntentReconcileRequest).to_json()
    "apply_intent_reconcile" =>
      (
        {
          workspace: make_workspace_ref(d),
          product_intent: "intent-1",
          approved: d.bool(),
          draft_digest: "sha256:abcdef0123456789",
          expected_product_digest: d.opt_str(),
          expected_framework_digest: d.opt_str(),
          expected_tokens: if d.bool() {
            [
              {
                workspace_role: ProductWorkspace,
                path: "kb/intent.md",
                expected_digest: d.opt_str(),
              },
            ]
          } else {
            []
          },
          resolutions: if d.bool() {
            [{ section: Scope, resolution: KeepFramework, }]
          } else {
            []
          },
        } : @app.ApplyIntentReconcileRequest).to_json()
    "show_workflow" =>
      (
        {
          workspace: make_workspace_ref(d),
          name: @app.WireWorkflowName(d.pick(["standard", "strict"])) catch {
            _ => abort("valid workflow name")
          },
        } : @app.ShowWorkflowRequest).to_json()
    "inspect_effective_workflow" =>
      (
        {
          workspace: make_workspace_ref(d),
          preset: if d.bool() {
            Some(
              @app.WireWorkflowName("standard") catch {
                _ => abort("valid workflow name")
              },
            )
          } else {
            None
          },
        } : @app.InspectWorkflowRequest).to_json()
    "preview_product_draft" =>
      (
        {
          workspace: make_workspace_ref(d),
          mode: make_product_save_mode(d),
          precondition: None,
        } : @app.PreviewProductDraftRequest).to_json()
    "save_product_resource" =>
      (
        { workspace: make_workspace_ref(d), mode: make_product_save_mode(d), } :
        @app.SaveProductResourceRequest).to_json()
    "archive_product_resource" =>
      (
        {
          workspace: make_workspace_ref(d),
          bundle_label: "kb",
          document_path: "/products/demo/product.md",
          expected_fingerprint: "fnv1a64:1111222233334444",
          note: d.opt_str(),
          children: make_child_policy(d),
        } : @app.ArchiveProductResourceRequest).to_json()
    "restore_product_resource" => {
      let target : @app.RestoreTarget = if d.bool() {
        FromArchive(
          bundle_label="kb",
          document_path="/products/demo/product.md",
          expected_fingerprint="fnv1a64:1111222233334444",
        )
      } else {
        FromTrash(entry_id="trash-01")
      }
      (
        { workspace: make_workspace_ref(d), target, } :
        @app.RestoreProductResourceRequest).to_json()
    }
    "bin_product_resource" =>
      (
        {
          workspace: make_workspace_ref(d),
          bundle_label: "kb",
          document_path: "/products/demo/product.md",
          expected_fingerprint: "fnv1a64:1111222233334444",
          children: make_child_policy(d),
        } : @app.BinProductResourceRequest).to_json()
    "add_dictionary_concept" =>
      (
        {
          workspace: make_workspace_ref(d),
          pref_label: "Tool",
          definition: "A registered policy-gated operation.",
          alt_labels: if d.bool() {
            ["Capability", "Action"]
          } else {
            []
          },
        } : @app.AddDictionaryConcept).to_json()
    "save_workspace_workflow" =>
      (
        {
          workspace: make_workspace_ref(d),
          preset: d.pick(["standard", "strict", "rapid"]),
          min_scorecard: d.roll(101),
          require_security_gate: d.bool(),
        } : @app.SaveWorkspaceWorkflow).to_json()
    "read_document_text" | "read_workspace_source" =>
      (
        {
          workspace: make_workspace_ref(d),
          path: d.pick(["README.md", "docs/guide.md"]),
        } : @app.ReadDocumentText).to_json()
    "read_review_files" => {
      let req : @app.ReadReviewFiles = {
        workspace: make_workspace_ref(d),
        document: "openspec/changes/demo/design.md",
        revision: "rev-1",
        snapshot: d.opt_str(),
      }
      ToJson::to_json(req)
    }
    "read_resource_view" =>
      (
        {
          workspace: make_workspace_ref(d),
          path: d.pick(["README.md", "docs/guide.md"]),
        } : @app.ReadResourceView).to_json()
    "read_scorecard" => {
      let target : @app.ScorecardTarget = match d.roll(3) {
        0 => Workspace
        1 => Document(path="README.md")
        _ => Item(item_id="add-tool-registry")
      }
      ({ workspace: make_workspace_ref(d), target, } : @app.ReadScorecardRequest).to_json()
    }
    "read_rule_plan" => {
      let scope : @app.WireRuleScope = if d.bool() {
        PolicyRoot
      } else {
        Bundle(source=make_source_id(d))
      }
      ({ workspace: make_workspace_ref(d), scope, } : @app.ReadRulePlan).to_json()
    }
    "read_rule_definition" => {
      let target : @app.WireRuleDefinitionTarget = if d.bool() {
        try! @app.WireRuleDefinitionTarget::rule(
          policy="root:pack:rules/decisions.yaml",
          name="decision-needs-owner",
        )
      } else {
        try! @app.WireRuleDefinitionTarget::gate(name="Scorecard Floor")
      }
      ({ workspace: make_workspace_ref(d), target, } : @app.ReadRuleDefinition).to_json()
    }
    "add_comment" => {
      let target : @app.CommentTarget = match d.roll(4) {
        0 => Document(path="README.md")
        1 => Range(path="README.md", start=0, end=5, exact="Hello")
        2 =>
          Preview({
            document: "openspec/changes/demo/design.md",
            revision: "rev-1",
            snapshot: "snap-1",
            page: "openspec/changes/demo/mockups/index.html",
            selection: if d.bool() {
              Some({ start: 0, end: 5, exact: "Hello", })
            } else {
              None
            },
          })
        _ => Reply(comment=make_comment_id(d))
      }
      (
        { workspace: make_workspace_ref(d), target, text: "Looks solid.", } :
        @app.AddComment).to_json()
    }
    "set_thread_state" =>
      (
        {
          workspace: make_workspace_ref(d),
          thread: make_comment_id(d),
          state: if d.bool() {
            Open
          } else {
            Resolved
          },
        } : @app.SetThreadState).to_json()
    "attach_resource" =>
      (
        {
          workspace: make_workspace_ref(d),
          resource: make_resource_id(d),
          path: "docs/moved.md",
        } : @app.AttachResource).to_json()
    "create_workspace" =>
      (
        {
          project: make_project_id(d),
          path: "/tmp/worktree-a",
          branch: "feat/demo",
          start_point: d.opt_str(),
        } : @app.CreateWorkspace).to_json()
    "rename_workspace" =>
      (
        { workspace: make_workspace_ref(d), new_branch: "feat/renamed", } :
        @app.RenameWorkspace).to_json()
    "list_agent_providers" =>
      ({ workspace_id: d.opt_str(), } : @app.ListAgentProvidersRequest).to_json()
    "list_agent_actions" =>
      ({ workspace_id: d.opt_str(), } : @app.ListAgentActionsRequest).to_json()
    "list_agent_sessions" =>
      ({ workspace_id: d.opt_str(), } : @app.ListAgentSessionsRequest).to_json()
    "read_agent_session" =>
      (
        {
          session_id: "as-01",
          after_sequence: if d.bool() {
            Some(d.roll(1000).to_int64())
          } else {
            None
          },
        } : @app.ReadAgentSessionRequest).to_json()
    "attest_list" =>
      (
        {
          project: make_project_id(d),
          include_published: if d.bool() {
            Some(d.bool())
          } else {
            None
          },
        } : @app.WireAttestListRequest).to_json()
    "attest_show" =>
      (
        {
          project: make_project_id(d),
          id: try! @app.WireAttestationId("att-demo-1"),
        } : @app.WireAttestShowRequest).to_json()
    "attest_verify" =>
      (
        {
          project: make_project_id(d),
          id: try! @app.WireAttestationId("att-demo-1"),
          now_ms: if d.bool() {
            Some(try! @app.UnixMillis(1780272000000L))
          } else {
            None
          },
        } : @app.WireAttestVerifyRequest).to_json()
    "release_status" =>
      (
        {
          project: make_project_id(d),
          version: if d.bool() {
            Some(try! @contracts.Version::Version("0.19.0"))
          } else {
            None
          },
        } : @app.WireReleaseStatusRequest).to_json()
    "release_channels" =>
      ({ project: make_project_id(d), } : @app.WireReleaseChannelsRequest).to_json()
    "flag_list" =>
      ({ project: make_project_id(d), } : @app.WireFlagListRequest).to_json()
    "flag_show" =>
      (
        {
          project: make_project_id(d),
          key: try! @app.WireFlagKey("desktop.auto-update"),
        } : @app.WireFlagShowRequest).to_json()
    "flag_evaluate" =>
      (
        {
          project: make_project_id(d),
          key: try! @app.WireFlagKey("desktop.auto-update"),
          platform: DarwinArm64,
          version: if d.bool() {
            Some(try! @contracts.Version::Version("0.19.0"))
          } else {
            None
          },
          allow_local_overrides: if d.bool() {
            Some(d.bool())
          } else {
            None
          },
        } : @app.WireFlagEvaluateRequest).to_json()
    _ => abort("unhandled exposed tool in forward law: \{tool_id}")
  }
}

///|
/// Schema-driven JSON generator used by the reverse law: synthesizes arbitrary
/// JSON payloads strictly from a `ParamSchema` (never referencing the target
/// contract struct directly).
fn gen_json_for_schema(schema : @app.ParamSchema, d : Dice) -> Json {
  match schema {
    String(format~, enum_values~, ..) =>
      if !enum_values.is_empty() {
        Json::string(d.pick(enum_values))
      } else {
        match format {
          Plain =>
            Json::string(
              d.pick(["", "hello", "docs/spec.md", "v1.0.0", "sample-value"]),
            )
          NonEmpty | TrimmedSingleLine =>
            Json::string(d.pick(["custom-a", "rolling", "tier-1"]))
          ProjectUrn => Json::string(make_project_id(d).to_string())
          WorkspaceUrn => Json::string(make_workspace_id(d).to_string())
          SourceUrn => Json::string(make_source_id(d).to_string())
          CommentUrn => Json::string(make_comment_id(d).to_string())
          ResourceUrn => Json::string(make_resource_id(d).to_string())
          Semver =>
            Json::string(
              d.pick(["0.18.0", "0.18.1", "0.19.0", "0.20.0", "1.0.0"]),
            )
        }
      }
    Integer(min~, max~, ..) => {
      let lo = min.unwrap_or(0)
      let hi = max.unwrap_or(lo + 50)
      let span = if hi > lo { hi - lo + 1 } else { 1 }
      Json::number((lo + d.roll(span)).to_double())
    }
    Int64String(min~, max~, ..) => {
      let lo = min.unwrap_or(0L)
      let hi = max.unwrap_or(lo + 500L)
      let span = if hi > lo { (hi - lo + 1L).to_int() } else { 1 }
      let v = lo + d.roll(span).to_int64()
      if d.bool() {
        Json::string(v.to_string())
      } else {
        Json::number(v.to_double())
      }
    }
    Boolean(..) => Json::boolean(d.bool())
    Array(items~, ..) => {
      let len = d.roll(3)
      let arr : Array[Json] = []
      for _ in 0..<len {
        arr.push(gen_json_for_schema(items, d))
      }
      Json::array(arr)
    }
    WorkspaceContext(..) =>
      Json::object({
        "project": Json::string(make_project_id(d).to_string()),
        "workspace": Json::string(make_workspace_id(d).to_string()),
      })
    Object(fields~, ..) => {
      let obj : Map[String, Json] = Map([])
      for field in fields {
        match field.presence {
          Required => obj[field.name] = gen_json_for_schema(field.schema, d)
          OptionalNullable =>
            match d.roll(3) {
              0 => () // omit
              1 => obj[field.name] = Json::null()
              _ => obj[field.name] = gen_json_for_schema(field.schema, d)
            }
          OptionalOmitOnly =>
            if d.bool() {
              obj[field.name] = gen_json_for_schema(field.schema, d)
            }
        }
      }
      Json::object(obj)
    }
    TaggedUnion(variants~, ..) => {
      let variant = d.pick(variants)
      match variant {
        Unit(name~, ..) => Json::string(name)
        Tagged(name~, payload~, ..) => {
          let m : Map[String, Json] = Map([])
          m[name] = gen_json_for_schema(payload, d)
          Json::object(m)
        }
      }
    }
  }
}

///|
/// Decodes an unwrapped JSON payload using the real contract command `FromJson`.
fn decode_contract_request(
  tool_id : String,
  wire_json : Json,
) -> Result[Unit, String] {
  try {
    match tool_id {
      "app_info" | "list_projects" | "list_profiles" => {
        guard wire_json is Object(_) else {
          return Err("expected empty object for \{tool_id}")
        }
        ()
      }
      "list_workspaces" | "list_runs" => {
        let _ : @app.ProjectId = @json.from_json(wire_json)
        ()
      }
      "show_live_run" => {
        let _ : @app.ShowLiveRunRequest = @json.from_json(wire_json)
        ()
      }
      "list_run_audit" => {
        let _ : @app.ListRunAuditRequest = @json.from_json(wire_json)
        ()
      }
      "contribute_feedback" => {
        let _ : @app.AgentFeedback = @json.from_json(wire_json)
        ()
      }
      "list_products"
      | "list_workspace_sources"
      | "list_workspace_intent"
      | "list_workspace_dictionary"
      | "list_workspace_knowledge"
      | "evaluate_workspace_sdlc"
      | "list_workflows"
      | "validate_workflows"
      | "list_workspace_comments"
      | "list_workspace_problems"
      | "list_workspace_work"
      | "list_workspace_reviews"
      | "read_workspace_decision"
      | "state_store_status"
      | "convert_notes_log" => {
        let _ : @app.WorkspaceRef = @json.from_json(wire_json)
        ()
      }
      "attest_list" => {
        let _ : @app.WireAttestListRequest = @json.from_json(wire_json)
        ()
      }
      "attest_show" => {
        let _ : @app.WireAttestShowRequest = @json.from_json(wire_json)
        ()
      }
      "attest_verify" => {
        let _ : @app.WireAttestVerifyRequest = @json.from_json(wire_json)
        ()
      }
      "release_status" => {
        let _ : @app.WireReleaseStatusRequest = @json.from_json(wire_json)
        ()
      }
      "release_channels" => {
        let _ : @app.WireReleaseChannelsRequest = @json.from_json(wire_json)
        ()
      }
      "flag_list" => {
        let _ : @app.WireFlagListRequest = @json.from_json(wire_json)
        ()
      }
      "flag_show" => {
        let _ : @app.WireFlagShowRequest = @json.from_json(wire_json)
        ()
      }
      "flag_evaluate" => {
        let _ : @app.WireFlagEvaluateRequest = @json.from_json(wire_json)
        ()
      }
      "intent_sync_status" => {
        let _ : @app.IntentSyncStatusRequest = @json.from_json(wire_json)
        ()
      }
      "adopt_intent" => {
        let _ : @app.AdoptIntentRequest = @json.from_json(wire_json)
        ()
      }
      "materialize_intent" => {
        let _ : @app.MaterializeIntentRequest = @json.from_json(wire_json)
        ()
      }
      "plan_intent_reconcile" => {
        let _ : @app.PlanIntentReconcileRequest = @json.from_json(wire_json)
        ()
      }
      "apply_intent_reconcile" => {
        let _ : @app.ApplyIntentReconcileRequest = @json.from_json(wire_json)
        ()
      }
      "show_workflow" => {
        let _ : @app.ShowWorkflowRequest = @json.from_json(wire_json)
        ()
      }
      "inspect_effective_workflow" => {
        let _ : @app.InspectWorkflowRequest = @json.from_json(wire_json)
        ()
      }
      "preview_product_draft" => {
        let _ : @app.PreviewProductDraftRequest = @json.from_json(wire_json)
        ()
      }
      "save_product_resource" => {
        let _ : @app.SaveProductResourceRequest = @json.from_json(wire_json)
        ()
      }
      "archive_product_resource" => {
        let _ : @app.ArchiveProductResourceRequest = @json.from_json(wire_json)
        ()
      }
      "restore_product_resource" => {
        let _ : @app.RestoreProductResourceRequest = @json.from_json(wire_json)
        ()
      }
      "bin_product_resource" => {
        let _ : @app.BinProductResourceRequest = @json.from_json(wire_json)
        ()
      }
      "add_dictionary_concept" => {
        let _ : @app.AddDictionaryConcept = @json.from_json(wire_json)
        ()
      }
      "save_workspace_workflow" => {
        let _ : @app.SaveWorkspaceWorkflow = @json.from_json(wire_json)
        ()
      }
      "read_document_text" | "read_workspace_source" => {
        let _ : @app.ReadDocumentText = @json.from_json(wire_json)
        ()
      }
      "read_review_files" => {
        let _ : @app.ReadReviewFiles = @json.from_json(wire_json)
        ()
      }
      "read_resource_view" => {
        let _ : @app.ReadResourceView = @json.from_json(wire_json)
        ()
      }
      "read_scorecard" => {
        let _ : @app.ReadScorecardRequest = @json.from_json(wire_json)
        ()
      }
      "read_rule_plan" => {
        let _ : @app.ReadRulePlan = @json.from_json(wire_json)
        ()
      }
      "read_rule_definition" => {
        let _ : @app.ReadRuleDefinition = @json.from_json(wire_json)
        ()
      }
      "add_comment" => {
        let _ : @app.AddComment = @json.from_json(wire_json)
        ()
      }
      "set_thread_state" => {
        let _ : @app.SetThreadState = @json.from_json(wire_json)
        ()
      }
      "attach_resource" => {
        let _ : @app.AttachResource = @json.from_json(wire_json)
        ()
      }
      "create_workspace" => {
        let _ : @app.CreateWorkspace = @json.from_json(wire_json)
        ()
      }
      "rename_workspace" => {
        let _ : @app.RenameWorkspace = @json.from_json(wire_json)
        ()
      }
      "list_agent_providers" => {
        let _ : @app.ListAgentProvidersRequest = @json.from_json(wire_json)
        ()
      }
      "list_agent_actions" => {
        let _ : @app.ListAgentActionsRequest = @json.from_json(wire_json)
        ()
      }
      "list_agent_sessions" => {
        let _ : @app.ListAgentSessionsRequest = @json.from_json(wire_json)
        ()
      }
      "read_agent_session" => {
        let _ : @app.ReadAgentSessionRequest = @json.from_json(wire_json)
        ()
      }
      _ => return Err("unhandled exposed tool in reverse law: \{tool_id}")
    }
    Ok(())
  } catch {
    err => Err("\{tool_id} decode failed: \{err} for \{wire_json.stringify()}")
  }
}

///|
test "law: server_commands and tool_registry have exact 1:1 order and name parity" {
  @expect.expect(@app.tool_registry.length()).to_equal(
    @app.server_commands.length(),
  )
  for i = 0; i < @app.server_commands.length(); i = i + 1 {
    @expect.expect(@app.tool_registry[i].id).to_equal(@app.server_commands[i])
  }
}

///|
test "law: forward wire parity — wrapped ToJson(req) passes validate_tool_input for all 34 exposed tools" {
  @expect.for_all(
    (seed : Seed) => {
      let d = Dice(seed.s)
      for spec in @app.tool_registry {
        if spec.exposure == InternalRpcOnly {
          continue
        }
        let wire_json = sample_contract_request_json(spec.id, d)
        let tool_json = spec.adapter.wrap(wire_json)
        let res = @app.validate_tool_input(spec.input_schema, tool_json)
        @expect.expect(res, label="\{spec.id}: \{tool_json.stringify()}").to_equal(
          Ok(()),
        )
      }
    },
    count=100U,
    max_size=20U,
    seed=0x544f4f4c01UL,
  )
}

///|
test "law: reverse wire parity — every schema-valid generated payload decodes via FromJson after unwrap for all 34 exposed tools" {
  @expect.for_all(
    (seed : Seed) => {
      let d = Dice(seed.s)
      for spec in @app.tool_registry {
        if spec.exposure == InternalRpcOnly {
          continue
        }
        let generated = gen_json_for_schema(spec.input_schema, d)
        let valid = @app.validate_tool_input(spec.input_schema, generated)
        @expect.expect(
          valid,
          label="validate \{spec.id}: \{generated.stringify()}",
        ).to_equal(Ok(()))
        let unwrapped = spec.adapter.unwrap(generated)
        guard unwrapped is Ok(wire_json) else {
          fail("unwrap failed for \{spec.id}: \{generated.stringify()}")
        }
        let decoded = decode_contract_request(spec.id, wire_json)
        @expect.expect(
          decoded,
          label="decode \{spec.id}: \{wire_json.stringify()}",
        ).to_equal(Ok(()))
      }
    },
    count=120U,
    max_size=20U,
    seed=0x544f4f4c02UL,
  )
}

///|
test "law: emitted JSON Schema always has type object at root for every exposed tool" {
  for spec in @app.tool_registry {
    if spec.exposure == InternalRpcOnly {
      continue
    }
    for
      dialect in [
        @app.JsonSchemaDialect::StandardJsonSchema,
        @app.JsonSchemaDialect::StrictStructuredOutput,
      ] {
      for omit_bound_workspace in [false, true] {
        let schema = spec.to_json_schema(dialect~, omit_bound_workspace~)
        guard schema is Object(obj) else {
          fail("expected object schema for \{spec.id}")
        }
        @expect.expect(obj.get("type")).to_equal(Some(Json::string("object")))
      }
    }
  }
}

///|
test "law: tool wire DTOs round-trip losslessly over JSON" {
  @expect.for_all(
    (seed : Seed) => {
      let d = Dice(seed.s)
      let effect : @app.ToolEffect = d.pick([
        ReadOnly,
        WorkspaceMutation,
        DestructiveMutation,
        AdminOrControl,
      ])
      let scope : @app.ToolScope = d.pick([
        WorkspaceScoped,
        ProjectScoped,
        InstanceScoped,
      ])
      let exposure : @app.ToolExposure = d.pick([
        HostedAndExternal,
        ExternalOnly,
        InternalRpcOnly,
      ])
      let code : @app.ToolErrorCode = d.pick([
        UnknownTool,
        ValidationError,
        WorkspaceRequired,
        PayloadTooLarge,
        ToolNotExposed,
        PolicyDenied,
        WorkspaceMismatch,
        Refusal,
        InternalError,
      ])
      let fmt : @app.ToolSchemaFormat = d.pick([JsonSchema, TypeScript])
      let list_req : @app.ToolListRequest = {
        allow_writes: d.bool(),
        namespace_filter: d.opt_str(),
        tag: d.opt_str(),
      }
      let summary : @app.ToolSummary = {
        id: "read_scorecard",
        description: "Read scorecard.",
        effect,
        scope,
        exposure,
        namespace_name: "scorecard",
        tags: if d.bool() {
          ["scorecard", "read"]
        } else {
          []
        },
      }
      let list_reply : @app.ToolListReply = { tools: [summary], }
      let desc_req : @app.ToolDescribeRequest = {
        tool: "read_scorecard",
        format: fmt,
        workspace: None,
      }
      let desc : @app.ToolDescription = {
        id: summary.id,
        description: summary.description,
        effect,
        scope,
        exposure,
        namespace_name: summary.namespace_name,
        tags: summary.tags,
        format: fmt,
        json_schema: if fmt == JsonSchema {
          Some(Json::object({ "type": Json::string("object") }))
        } else {
          None
        },
        typescript_decl: if fmt == TypeScript {
          Some("export function readScorecard(input: {}): Promise<unknown>;")
        } else {
          None
        },
      }
      let call_req : @app.ToolCallRequest = {
        tool: "read_scorecard",
        arguments: Json::object({ "target": Json::string("Workspace") }),
        allow_writes: d.bool(),
        workspace: if d.bool() {
          Some(make_workspace_ref(d))
        } else {
          None
        },
      }
      let reply : @app.ToolCallReply = if d.bool() {
        Ok(
          tool="read_scorecard",
          result=Json::object({ "score": Json::number(98.0) }),
        )
      } else {
        Err(
          tool="read_scorecard",
          error=@app.ToolError(code, "Denied", field=d.opt_str()),
        )
      }
      let r1 : @app.ToolListRequest = @json.from_json(
        @json.parse(list_req.to_json().stringify()),
      )
      let r2 : @app.ToolListReply = @json.from_json(
        @json.parse(list_reply.to_json().stringify()),
      )
      let r3 : @app.ToolDescribeRequest = @json.from_json(
        @json.parse(desc_req.to_json().stringify()),
      )
      let r4 : @app.ToolDescription = @json.from_json(
        @json.parse(desc.to_json().stringify()),
      )
      let r5 : @app.ToolCallRequest = @json.from_json(
        @json.parse(call_req.to_json().stringify()),
      )
      let r6 : @app.ToolCallReply = @json.from_json(
        @json.parse(reply.to_json().stringify()),
      )
      @expect.expect_all(s => {
        s.expect(r1, label="ToolListRequest").to_equal(list_req)
        s.expect(r2, label="ToolListReply").to_equal(list_reply)
        s.expect(r3, label="ToolDescribeRequest").to_equal(desc_req)
        s.expect(r4, label="ToolDescription").to_equal(desc)
        s.expect(r5, label="ToolCallRequest").to_equal(call_req)
        s.expect(r6, label="ToolCallReply").to_equal(reply)
      })
    },
    count=100U,
    max_size=20U,
    seed=0x544f4f4c03UL,
  )
}

///|
test "law (BRG-1): every emitted Hosted Non-MCP bridge schema has an object root, zero open objects, and round-4 Final-only" {
  @expect.for_all(
    (seed : Seed) => {
      let d = Dice(seed.s)
      let policy : @app.AgentMutationPolicyDto = match d.roll(3) {
        0 => ReadOnly
        1 => IsolatedWorktree
        _ => WorkspaceWrite
      }
      let round = d.roll(6) + 1
      let permitted = @core.hosted_permitted_tools(policy)
      let schema = @core.build_hosted_bridge_schema(permitted, round~)
      let strict_ok = @core.schema_is_provider_strict_object(schema)
      let raw = schema.stringify()
      let final_only_ok = if round >= @core.hosted_bridge_max_rounds {
        !raw.contains("\"tool_calls\"") && raw.contains("\"maxItems\":0")
      } else {
        raw.contains("\"tool_calls\"") && raw.contains("\"maxItems\":8")
      }
      // Also verify round-trip of HostedBridgeEnvelope wire DTOs.
      let env : @app.HostedBridgeEnvelope = if round >=
        @core.hosted_bridge_max_rounds ||
        d.bool() {
        {
          kind: Final,
          calls: [],
          final_answer: Some("Answer \{round}"),
          final_structured_json: None,
        }
      } else {
        let pick_idx = d.roll(permitted.length())
        {
          kind: ToolCalls,
          calls: [{ tool: permitted[pick_idx].id, arguments_json: "{}", }],
          final_answer: None,
          final_structured_json: None,
        }
      }
      let env_rt : @app.HostedBridgeEnvelope = @json.from_json(
        @json.parse(env.to_json().stringify()),
      )
      @expect.expect_all(s => {
        s
        .expect(strict_ok, label="strict object root with zero open objects")
        .to_be_true()
        s
        .expect(final_only_ok, label="round \{round} tool_calls/Final gate")
        .to_be_true()
        s.expect(env_rt, label="HostedBridgeEnvelope round-trip").to_equal(env)
      })
    },
    count=80U,
    max_size=12U,
    seed=0x544f4f4c04UL,
  )
}
