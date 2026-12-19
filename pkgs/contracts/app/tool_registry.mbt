// Canonical Mission Control Tool Registry covering 100% of `server_commands`
// with complete three-axis classification, parameter schemas, and request
// adapters (REG-1, SCH-1).

///|
/// Canonical specification of one registered Mission Control command as a
/// policy-gated tool.
#derive(Eq, Debug)
pub(all) struct ToolSpec {
  id : String
  description : String
  effect : ToolEffect
  scope : ToolScope
  exposure : ToolExposure
  namespace_name : String
  tags : ReadOnlyArray[String]
  adapter : ToolRequestAdapter
  input_schema : ParamSchema
  output_schema : ParamSchema?
}

///|
pub extend ToolSpec with Eq::{equal, not_equal}

///|
pub extend ToolSpec with @debug.Debug::{to_repr}

///|
/// Projects `self` to its wire `ToolSummary`.
pub fn ToolSpec::summary(self : ToolSpec) -> ToolSummary {
  {
    id: self.id,
    description: self.description,
    effect: self.effect,
    scope: self.scope,
    exposure: self.exposure,
    namespace_name: self.namespace_name,
    tags: self.tags,
  }
}

///|
/// Emits the JSON Schema for `self`'s input parameters.
pub fn ToolSpec::to_json_schema(
  self : ToolSpec,
  dialect~ : JsonSchemaDialect = StandardJsonSchema,
  omit_bound_workspace~ : Bool = false,
) -> Json {
  self.input_schema.to_json_schema(dialect~, omit_bound_workspace~)
}

///|
/// Emits a deterministic TypeScript declaration for `self`.
pub fn ToolSpec::to_typescript_decl(
  self : ToolSpec,
  omit_bound_workspace~ : Bool = false,
) -> String {
  emit_tool_typescript_decl(
    tool_id=self.id,
    description=self.description,
    input_schema=self.input_schema,
    output_schema=self.output_schema,
    omit_bound_workspace~,
  )
}

///|
fn empty_object_schema(description : String) -> ParamSchema {
  param_object(description, [])
}

///|
fn root_workspace_schema(description : String) -> ParamSchema {
  WorkspaceContext(field_name=None, description~)
}

///|
fn workspace_field() -> ParamField {
  ParamField::required(
    "workspace",
    WorkspaceContext(
      field_name=Some("workspace"),
      description="Target project and workspace reference.",
    ),
  )
}

///|
fn project_scalar_object_schema(description : String) -> ParamSchema {
  param_object(description, [
    ParamField::required(
      "project",
      param_string("Project URN identifier.", format=ProjectUrn),
    ),
  ])
}

///|
fn optional_workspace_id_schema(description : String) -> ParamSchema {
  param_object(description, [
    ParamField::optional(
      "workspace_id",
      param_string("Optional workspace URN or path filter."),
    ),
  ])
}

///|
fn field_patch_schema(
  description : String,
  value_schema : ParamSchema,
) -> ParamSchema {
  param_union(description, [
    Unit(name="Keep", description="Leave the existing value untouched."),
    Unit(name="Clear", description="Remove the existing value."),
    Tagged(
      name="Set",
      description="Replace the existing value.",
      payload=value_schema,
    ),
  ])
}

///|
let product_resource_kind_schema : ParamSchema = param_string(
  "Product resource kind.",
  enum_values=["Product", "Suite", "Component"],
)

///|
let versioning_strategy_schema : ParamSchema = param_union(
  "Versioning strategy for a product, suite, or component.",
  [
    Unit(name="SemVer", description="Semantic Versioning 2.0.0."),
    Unit(name="CalVer", description="Calendar Versioning."),
    Unit(name="DateBased", description="ISO date-based versioning."),
    Tagged(
      name="Custom",
      description="Team-defined non-empty custom strategy label.",
      payload=param_string("Custom versioning strategy label.", format=NonEmpty),
    ),
  ],
  rdf_term=Some("urn:mc:vocab#versioningStrategy"),
)

///|
let product_lifecycle_schema : ParamSchema = param_union(
  "Lifecycle stage of a product, suite, or component.",
  [
    Unit(name="Experimental", description="Experimental stage."),
    Unit(name="Active", description="Active production stage."),
    Unit(name="Deprecated", description="Deprecated stage."),
    Tagged(
      name="Custom",
      description="Team-defined non-empty custom lifecycle stage.",
      payload=param_string("Custom lifecycle label.", format=NonEmpty),
    ),
  ],
  rdf_term=Some("urn:mc:vocab#lifecycle"),
)

///|
let product_ref_schema : ParamSchema = param_object(
  "Reference to a declared product or suite.",
  [
    ParamField::required("title", param_string("Display title.")),
    ParamField::required("bundle_label", param_string("Bundle label.")),
    ParamField::required(
      "document_path",
      param_string("Bundle-relative document path."),
    ),
  ],
)

///|
let resource_attribute_schema : ParamSchema = param_object(
  "Custom frontmatter attribute key/value entry.",
  [
    ParamField::required("key", param_string("Attribute key.")),
    ParamField::required("value", param_string("Attribute value.")),
    ParamField::optional(
      "is_scalar",
      param_bool("True when value is a scalar rather than compact JSON."),
    ),
  ],
)

///|
let charter_draft_schema : ParamSchema = param_union(
  "Product charter content draft.",
  [
    Tagged(
      name="Inline",
      description="Inline charter sections inside the product document.",
      payload=param_object("Inline charter content.", [
        ParamField::required("preamble", param_string("Charter preamble.")),
        ParamField::optional(
          "why_it_exists",
          param_string("Why the product exists."),
        ),
        ParamField::optional(
          "who_it_serves",
          param_string("Who the product serves."),
        ),
        ParamField::optional(
          "what_it_does_not_do",
          param_string("Explicit non-goals."),
        ),
      ]),
    ),
    Tagged(
      name="Linked",
      description="Link to a separate charter Markdown document.",
      payload=param_object("Linked charter target.", [
        ParamField::required(
          "path",
          param_string("Bundle-relative charter path."),
        ),
        ParamField::optional(
          "create_if_missing",
          param_bool("Scaffold charter document when missing."),
        ),
      ]),
    ),
  ],
  rdf_term=Some("urn:mc:vocab#hasCharter"),
)

///|
let requirement_draft_schema : ParamSchema = param_union(
  "Requirement document link or scaffold entry.",
  [
    Tagged(
      name="LinkExisting",
      description="Link an existing requirements document.",
      payload=param_object("Existing requirements document path.", [
        ParamField::optional(
          "bundle_label",
          param_string("Optional target bundle label for cross-bundle links."),
        ),
        ParamField::required("path", param_string("Document path.")),
      ]),
    ),
    Tagged(
      name="ScaffoldNew",
      description="Scaffold and link a new requirements document.",
      payload=param_object("New requirements document scaffold.", [
        ParamField::required("title", param_string("Document title.")),
        ParamField::required("path", param_string("Document path.")),
        ParamField::optional("version", param_string("Initial version.")),
        ParamField::optional("date", param_string("Document date.")),
        ParamField::optional("status", param_string("Document status.")),
      ]),
    ),
  ],
)

///|
let connection_draft_target_schema : ParamSchema = param_union(
  "Target of an outgoing product or component connection.",
  [
    Tagged(
      name="Resolved",
      description="Resolved workspace resource target.",
      payload=param_object("Resolved target.", [
        ParamField::required("bundle_label", param_string("Bundle label.")),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
      ]),
    ),
    Tagged(
      name="RawPath",
      description="Raw path reference preserved verbatim.",
      payload=param_object("Raw target path.", [
        ParamField::required("raw", param_string("Raw path reference.")),
      ]),
    ),
  ],
)

///|
let connection_draft_schema : ParamSchema = param_object(
  "Outgoing connection entry in a product authoring draft.",
  [
    ParamField::required("target", connection_draft_target_schema),
    ParamField::required("relation", param_string("Connection relation.")),
    ParamField::optional("protocol", param_string("Optional protocol.")),
    ParamField::optional("description", param_string("Optional description.")),
  ],
)

///|
let create_product_draft_schema : ParamSchema = param_object(
  "Create draft for a new product, product suite, or component.",
  [
    ParamField::required("kind", product_resource_kind_schema),
    ParamField::required("bundle_dir", param_string("Target bundle directory.")),
    ParamField::required(
      "document_path",
      param_string("Bundle-relative document path."),
    ),
    ParamField::optional(
      "bootstrap_bundle",
      param_bool("Bootstrap the target bundle if it does not yet exist."),
    ),
    ParamField::required("title", param_string("Resource title.")),
    ParamField::optional("description", param_string("Resource description.")),
    ParamField::optional(
      "component_kind",
      param_string(
        "Component classification when kind is Component.",
        rdf_term=Some("urn:mc:vocab#componentKind"),
      ),
    ),
    ParamField::optional(
      "version",
      param_string(
        "Current version string.",
        rdf_term=Some("urn:mc:vocab#version"),
      ),
    ),
    ParamField::optional("versioning_strategy", versioning_strategy_schema),
    ParamField::optional("lifecycle", product_lifecycle_schema),
    ParamField::optional(
      "owner",
      param_string(
        "Owning team or person.",
        rdf_term=Some("urn:mc:vocab#owner"),
      ),
    ),
    ParamField::optional("suite", product_ref_schema),
    ParamField::optional(
      "member_products",
      param_array("Member products for a suite.", product_ref_schema),
    ),
    ParamField::optional("parent_product", product_ref_schema),
    ParamField::optional(
      "repositories",
      param_array(
        "Repository URLs or identifiers.",
        param_string("Repository.", rdf_term=Some("urn:mc:vocab#repository")),
        rdf_term=Some("urn:mc:vocab#repository"),
      ),
    ),
    ParamField::optional(
      "tags",
      param_array("Resource tags.", param_string("Tag.")),
    ),
    ParamField::optional("charter", charter_draft_schema),
    ParamField::optional(
      "requirements",
      param_array(
        "Linked or scaffolded requirements.", requirement_draft_schema,
      ),
    ),
    ParamField::optional(
      "connections",
      param_array("Outgoing connections.", connection_draft_schema),
    ),
    ParamField::optional(
      "depends_on",
      param_array("Dependency references.", param_string("Dependency.")),
    ),
    ParamField::optional(
      "attributes",
      param_array("Custom frontmatter attributes.", resource_attribute_schema),
    ),
  ],
)

///|
let update_product_patch_schema : ParamSchema = param_object(
  "Sparse lossless update patch for an existing product, suite, or component.",
  [
    ParamField::required("bundle_label", param_string("Target bundle label.")),
    ParamField::required(
      "document_path",
      param_string("Bundle-relative document path."),
    ),
    ParamField::required(
      "expected_fingerprint",
      param_string("Expected document fingerprint for optimistic concurrency."),
    ),
    ParamField::optional(
      "title",
      field_patch_schema("Title patch.", param_string("New title.")),
    ),
    ParamField::optional(
      "description",
      field_patch_schema("Description patch.", param_string("New description.")),
    ),
    ParamField::optional(
      "component_kind",
      field_patch_schema(
        "Component kind patch.",
        param_string(
          "New component kind.",
          rdf_term=Some("urn:mc:vocab#componentKind"),
        ),
      ),
    ),
    ParamField::optional(
      "version",
      field_patch_schema(
        "Version patch.",
        param_string("New version.", rdf_term=Some("urn:mc:vocab#version")),
      ),
    ),
    ParamField::optional(
      "versioning_strategy",
      field_patch_schema(
        "Versioning strategy patch.", versioning_strategy_schema,
      ),
    ),
    ParamField::optional(
      "lifecycle",
      field_patch_schema("Lifecycle patch.", product_lifecycle_schema),
    ),
    ParamField::optional(
      "owner",
      field_patch_schema(
        "Owner patch.",
        param_string("New owner.", rdf_term=Some("urn:mc:vocab#owner")),
      ),
    ),
    ParamField::optional(
      "suite",
      field_patch_schema("Suite reference patch.", product_ref_schema),
    ),
    ParamField::optional_omit_only(
      "member_products",
      field_patch_schema(
        "Member products patch.",
        param_array("Member products.", product_ref_schema),
      ),
    ),
    ParamField::optional(
      "parent_product",
      field_patch_schema("Parent product patch.", product_ref_schema),
    ),
    ParamField::optional_omit_only(
      "repositories",
      field_patch_schema(
        "Repositories patch.",
        param_array(
          "Repositories.",
          param_string("Repository.", rdf_term=Some("urn:mc:vocab#repository")),
          rdf_term=Some("urn:mc:vocab#repository"),
        ),
      ),
    ),
    ParamField::optional_omit_only(
      "tags",
      field_patch_schema(
        "Tags patch.",
        param_array("Tags.", param_string("Tag.")),
      ),
    ),
    ParamField::optional(
      "charter",
      field_patch_schema("Charter patch.", charter_draft_schema),
    ),
    ParamField::optional_omit_only(
      "requirements",
      field_patch_schema(
        "Requirements patch.",
        param_array("Requirements.", requirement_draft_schema),
      ),
    ),
    ParamField::optional_omit_only(
      "connections",
      field_patch_schema(
        "Connections patch.",
        param_array("Connections.", connection_draft_schema),
      ),
    ),
    ParamField::optional_omit_only(
      "depends_on",
      field_patch_schema(
        "Dependencies patch.",
        param_array("Dependencies.", param_string("Dependency.")),
      ),
    ),
    ParamField::optional(
      "attributes_upsert",
      param_array(
        "Custom attributes to insert or update.", resource_attribute_schema,
      ),
    ),
    ParamField::optional(
      "attributes_remove",
      param_array(
        "Custom attribute keys to remove.",
        param_string("Attribute key."),
      ),
    ),
  ],
)

///|
let workspace_binding_stamp_schema : ParamSchema = param_object(
  "Server-captured workspace binding stamp.",
  [
    ParamField::required(
      "project",
      param_string("Registered project URN.", format=ProjectUrn),
    ),
    ParamField::required(
      "workspace",
      param_string("Registered workspace URN.", format=WorkspaceUrn),
    ),
    ParamField::required(
      "registered_root",
      param_string("Registered root path.", format=NonEmpty),
    ),
    ParamField::required(
      "physical_root",
      param_string("Physical root path.", format=NonEmpty),
    ),
    ParamField::required(
      "repo_identity",
      param_string("Repository identity.", format=NonEmpty),
    ),
    ParamField::optional("branch", param_string("Current Git branch.")),
    ParamField::optional("head_tip", param_string("Current Git HEAD revision.")),
    ParamField::required(
      "workspace_generation",
      param_int64_string("Server workspace generation.", min=Some(0L)),
    ),
  ],
)

///|
let product_destination_expectation_schema : ParamSchema = param_union(
  "Expected destination state for a conditional assist preview.",
  [
    Tagged(
      name="CreateDestination",
      description="Expected create destination state.",
      payload=param_object("Create destination expectation.", [
        ParamField::required("bundle_dir", param_string("Bundle directory.")),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
        ParamField::required(
          "bootstrap_bundle",
          param_bool("Whether bundle bootstrap is enabled."),
        ),
        ParamField::required(
          "bundle_exists",
          param_bool("Whether the target bundle exists."),
        ),
        ParamField::required(
          "document_exists",
          param_bool("Whether the target document exists."),
        ),
      ]),
    ),
    Tagged(
      name="UpdateDestination",
      description="Expected update destination state.",
      payload=param_object("Update destination expectation.", [
        ParamField::required(
          "bundle_label",
          param_string("Target bundle label."),
        ),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
        ParamField::required(
          "expected_fingerprint",
          param_string("Expected raw file fingerprint.", format=NonEmpty),
        ),
      ]),
    ),
  ],
)

///|
let product_preview_precondition_schema : ParamSchema = param_object(
  "Optional assist precondition enforcing workspace binding and destination freshness.",
  [
    ParamField::required("binding", workspace_binding_stamp_schema),
    ParamField::required("destination", product_destination_expectation_schema),
  ],
)

///|
let product_save_mode_schema : ParamSchema = param_union(
  "Whether to create a new product resource or patch an existing one.",
  [
    Tagged(
      name="Create",
      description="Create a new product, suite, or component.",
      payload=create_product_draft_schema,
    ),
    Tagged(
      name="Update",
      description="Losslessly patch an existing product, suite, or component.",
      payload=update_product_patch_schema,
    ),
  ],
)

///|
let child_target_snapshot_schema : ParamSchema = param_object(
  "Snapshot of an active child resource for TOCTOU-safe confirmation.",
  [
    ParamField::required("bundle_label", param_string("Child bundle label.")),
    ParamField::required(
      "document_path",
      param_string("Child bundle-relative document path."),
    ),
    ParamField::required("title", param_string("Child title.")),
    ParamField::required(
      "document_fingerprint",
      param_string("Expected child document fingerprint."),
    ),
  ],
)

///|
let child_lifecycle_policy_schema : ParamSchema = param_union(
  "How archiving or binning handles active child resources.",
  [
    Unit(
      name="RefuseIfActiveChildren",
      description="Refuse if any active child resource exists.",
    ),
    Tagged(
      name="Cascade",
      description="Cascade the operation to the expected active children.",
      payload=param_object("Cascade payload.", [
        ParamField::required(
          "expected_children",
          param_array("Expected active children.", child_target_snapshot_schema),
        ),
      ]),
    ),
    Tagged(
      name="Detach",
      description="Detach the expected active children before proceeding.",
      payload=param_object("Detach payload.", [
        ParamField::required(
          "expected_children",
          param_array("Expected active children.", child_target_snapshot_schema),
        ),
      ]),
    ),
  ],
)

///|
let restore_target_schema : ParamSchema = param_union(
  "Target to restore from in-place archive or from the Recycle Bin.",
  [
    Tagged(
      name="FromArchive",
      description="Restore an archived document in place.",
      payload=param_object("Archived document target.", [
        ParamField::required("bundle_label", param_string("Bundle label.")),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
        ParamField::required(
          "expected_fingerprint",
          param_string("Expected document fingerprint."),
        ),
      ]),
    ),
    Tagged(
      name="FromTrash",
      description="Restore one entry from the local Recycle Bin.",
      payload=param_object("Trash entry target.", [
        ParamField::required(
          "entry_id",
          param_string("Recycle Bin manifest entry ID."),
        ),
      ]),
    ),
  ],
)

///|
let scorecard_target_schema : ParamSchema = param_union(
  "Target whose scorecard should be evaluated.",
  [
    Unit(name="Workspace", description="Entire workspace scorecard."),
    Tagged(
      name="Document",
      description="Single workspace document scorecard.",
      payload=param_object("Document target.", [
        ParamField::required("path", param_string("Workspace-relative path.")),
      ]),
    ),
    Tagged(
      name="Item",
      description="Single live intent item scorecard.",
      payload=param_object("Intent item target.", [
        ParamField::required("item_id", param_string("Intent item ID.")),
      ]),
    ),
  ],
)

///|
let rule_scope_schema : ParamSchema = param_union(
  "Rule plan scope: the policy root or a specific workspace bundle.",
  [
    Unit(name="PolicyRoot", description="Workspace policy root."),
    Tagged(
      name="Bundle",
      description="Specific workspace bundle by source URN.",
      payload=param_object("Bundle target.", [
        ParamField::required(
          "source",
          param_string("Bundle source URN.", format=SourceUrn),
        ),
      ]),
    ),
  ],
)

///|
let comment_target_schema : ParamSchema = param_union(
  "Target of a new workspace comment.",
  [
    Tagged(
      name="Document",
      description="Comment on an entire document.",
      payload=param_object("Document comment target.", [
        ParamField::required("path", param_string("Workspace-relative path.")),
      ]),
    ),
    Tagged(
      name="Range",
      description="Comment on a code-point text range of a document.",
      payload=param_object("Range comment target.", [
        ParamField::required("path", param_string("Workspace-relative path.")),
        ParamField::required(
          "start",
          param_int("Start code-point offset (inclusive).", min=Some(0)),
        ),
        ParamField::required(
          "end",
          param_int("End code-point offset (exclusive).", min=Some(0)),
        ),
        ParamField::required(
          "exact",
          param_string("Exact selected text observed by the caller."),
        ),
      ]),
    ),
    Tagged(
      name="Preview",
      description="Comment on a reviewed HTML design preview snapshot.",
      payload=param_object("Preview comment target.", [
        ParamField::required(
          "document",
          param_string("Referring workspace-relative document path."),
        ),
        ParamField::required(
          "revision",
          param_string("Reviewed document revision identifier."),
        ),
        ParamField::required(
          "snapshot",
          param_string("Verified review snapshot digest."),
        ),
        ParamField::required(
          "page",
          param_string("Workspace-relative HTML preview page path."),
        ),
        ParamField::optional_omit_only(
          "selection",
          param_object("Optional source selection inside the HTML page.", [
            ParamField::required(
              "start",
              param_int("Start code-point offset (inclusive).", min=Some(0)),
            ),
            ParamField::required(
              "end",
              param_int("End code-point offset (exclusive).", min=Some(0)),
            ),
            ParamField::required(
              "exact",
              param_string("Exact selected text observed by the caller."),
            ),
          ]),
        ),
      ]),
    ),
    Tagged(
      name="Reply",
      description="Reply to an existing comment.",
      payload=param_object("Reply target.", [
        ParamField::required(
          "comment",
          param_string("Comment URN identifier.", format=CommentUrn),
        ),
      ]),
    ),
  ],
)

///|
fn internal_spec(
  id : String,
  description : String,
  effect : ToolEffect,
  scope : ToolScope,
  namespace_name : String,
  tags : ReadOnlyArray[String],
) -> ToolSpec {
  {
    id,
    description,
    effect,
    scope,
    exposure: InternalRpcOnly,
    namespace_name,
    tags,
    adapter: Identity,
    input_schema: empty_object_schema(description),
    output_schema: None,
  }
}

///|
let explicit_workspace_ref_schema : ParamSchema = param_object(
  "Explicit project and workspace reference.",
  [
    ParamField::required(
      "project",
      param_string("Project URN identifier.", format=ProjectUrn),
    ),
    ParamField::required(
      "workspace",
      param_string("Workspace URN identifier.", format=WorkspaceUrn),
    ),
  ],
)

///|
let sync_workspace_role_schema : ParamSchema = param_string(
  "Workspace role in product-to-framework intent synchronization.",
  enum_values=["ProductWorkspace", "FrameworkWorkspace"],
)

///|
let sync_conflict_kind_schema : ParamSchema = param_string(
  "Intent section with a synchronization conflict.",
  enum_values=["Purpose", "Scope", "Requirements"],
)

///|
let conflict_resolution_schema : ParamSchema = param_union(
  "Explicit conflict resolution choice during intent reconciliation.",
  [
    Unit(
      name="KeepProductScope",
      description="Keep the product-side scope content.",
    ),
    Unit(name="KeepFramework", description="Keep the framework-side content."),
    Tagged(
      name="ManualMergedDraft",
      description="Use a manually merged Markdown draft.",
      payload=param_string("Merged Markdown content."),
    ),
  ],
)

///|
let conflict_decision_schema : ParamSchema = param_object(
  "Conflict section paired with its resolution choice.",
  [
    ParamField::required("section", sync_conflict_kind_schema),
    ParamField::required("resolution", conflict_resolution_schema),
  ],
)

///|
let expected_file_token_schema : ParamSchema = param_object(
  "Expected workspace file digest token for optimistic concurrency checks.",
  [
    ParamField::required("workspace_role", sync_workspace_role_schema),
    ParamField::required("path", param_string("Workspace-relative file path.")),
    ParamField::optional(
      "expected_digest",
      param_string("Optional expected content digest."),
    ),
  ],
)

///|
let rule_definition_target_schema : ParamSchema = param_union(
  "Target rule or built-in gate whose declarative source definition should be read.",
  [
    Tagged(
      name="Rule",
      description="Rule identified by its workspace policy key and rule name.",
      payload=param_object("Rule target in a workspace rule plan.", [
        ParamField::required(
          "policy",
          param_string(
            "Workspace policy key from read_rule_plan (e.g. root:pack:rules/decisions.yaml).",
            format=TrimmedSingleLine,
          ),
        ),
        ParamField::required(
          "name",
          param_string("Kebab-case rule name.", format=TrimmedSingleLine),
        ),
      ]),
    ),
    Tagged(
      name="Gate",
      description="Gate in the built-in mc.gates Rego policy.",
      payload=param_object("Built-in gate target.", [
        ParamField::required(
          "name",
          param_string(
            "Gate display name (e.g. Scorecard Floor) or Rego rule name (e.g. score_floor_ok).",
            format=TrimmedSingleLine,
          ),
        ),
      ]),
    ),
  ],
)

///|
/// Canonical registry of all Mission Control server commands in the exact
/// order of `server_commands` (REG-1).
pub let tool_registry : ReadOnlyArray[ToolSpec] = [
  // 1. app_info
  {
    id: app_info.name(),
    description: "Return the running server instance name and version.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "server",
    tags: ["server", "read"],
    adapter: Identity,
    input_schema: empty_object_schema("No parameters required."),
    output_schema: None,
  },
  // 2. list_projects
  {
    id: list_projects.name(),
    description: "List registered projects in display order.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "projects",
    tags: ["projects", "read"],
    adapter: Identity,
    input_schema: empty_object_schema("No parameters required."),
    output_schema: None,
  },
  internal_spec(
    guided_setup.name(),
    "Read or update personal setup and Config DB records.",
    AdminOrControl,
    InstanceScoped,
    "projects",
    ["projects", "admin"],
  ),
  internal_spec(
    repository_setup.name(),
    "Review or confirm local repository setup.",
    AdminOrControl,
    InstanceScoped,
    "projects",
    ["projects", "admin"],
  ),
  internal_spec(
    setup_assist.name(),
    "Inspect setup sources or request advice from a read-only provider.",
    AdminOrControl,
    InstanceScoped,
    "projects",
    ["projects", "admin"],
  ),
  internal_spec(
    issue_plan.name(),
    "Inspect and review an issue plan in the selected workspace.",
    AdminOrControl,
    WorkspaceScoped,
    "projects",
    ["projects", "admin"],
  ),
  internal_spec(
    claude_preferences.name(),
    "Manage the account's Claude Code connections on this host.",
    AdminOrControl,
    InstanceScoped,
    "projects",
    ["projects", "admin"],
  ),
  // 3. add_project
  internal_spec(
    add_project.name(),
    "Add a folder to the project list.",
    AdminOrControl,
    InstanceScoped,
    "projects",
    ["projects", "admin"],
  ),
  // 4. open_project
  internal_spec(
    open_project.name(),
    "Record that the user opened a project.",
    AdminOrControl,
    ProjectScoped,
    "projects",
    ["projects", "admin"],
  ),
  // 5. remove_project
  internal_spec(
    remove_project.name(),
    "Remove a project from the project list without deleting files.",
    AdminOrControl,
    ProjectScoped,
    "projects",
    ["projects", "admin"],
  ),
  // 6. show_project
  internal_spec(
    show_project.name(),
    "Tell connected views of a surface to focus a project.",
    AdminOrControl,
    ProjectScoped,
    "projects",
    ["projects", "admin"],
  ),
  // 7. list_workspaces
  {
    id: list_workspaces.name(),
    description: "List peer workspaces of a registered project.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "workspaces",
    tags: ["workspaces", "read"],
    adapter: ScalarField(name="project"),
    input_schema: project_scalar_object_schema(
      "Project whose peer workspaces should be listed.",
    ),
    output_schema: None,
  },
  internal_spec(
    resolve_launch_target.name(),
    "Find the deepest registered workspace for a folder.",
    ReadOnly,
    InstanceScoped,
    "workspaces",
    ["workspaces", "read"],
  ),
  internal_spec(
    read_workspace_choices.name(),
    "Read saved choices or explicitly discover Git checkouts.",
    ReadOnly,
    ProjectScoped,
    "workspaces",
    ["workspaces", "read"],
  ),
  internal_spec(
    bind_workspace.name(),
    "Register a checkout of this repository.",
    AdminOrControl,
    ProjectScoped,
    "workspaces",
    ["workspaces", "admin"],
  ),
  internal_spec(
    bind_existing_branch.name(),
    "Check out an existing local branch and register its root.",
    AdminOrControl,
    ProjectScoped,
    "workspaces",
    ["workspaces", "admin"],
  ),
  internal_spec(
    confirm_workspaces.name(),
    "Confirm saved registrations.",
    AdminOrControl,
    ProjectScoped,
    "workspaces",
    ["workspaces", "admin"],
  ),
  internal_spec(
    forget_workspace.name(),
    "Forget a workspace without removing its files.",
    AdminOrControl,
    WorkspaceScoped,
    "workspaces",
    ["workspaces", "admin"],
  ),
  internal_spec(
    list_tracked_runs.name(),
    "List activity on registered local branches.",
    ReadOnly,
    ProjectScoped,
    "runs",
    ["runs", "read"],
  ),
  // 8. list_runs
  {
    id: list_runs.name(),
    description: "List branches, OpenSpec changes, and pull requests of a project.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "runs",
    tags: ["runs", "read"],
    adapter: ScalarField(name="project"),
    input_schema: project_scalar_object_schema(
      "Project whose runs should be listed.",
    ),
    output_schema: None,
  },
  // start_live_run
  internal_spec(
    start_live_run.name(),
    "Start a durable live workflow run for a project outside Git.",
    AdminOrControl,
    ProjectScoped,
    "runs",
    ["runs", "admin"],
  ),
  // advance_live_run
  internal_spec(
    advance_live_run.name(),
    "Advance stage/step, narrow policy, resolve a blocked action item, complete, or cancel a live workflow run.",
    AdminOrControl,
    ProjectScoped,
    "runs",
    ["runs", "admin"],
  ),
  // record_run_step
  internal_spec(
    record_run_step.name(),
    "Record a live workflow run step after authoritative server-side model policy evaluation.",
    AdminOrControl,
    ProjectScoped,
    "runs",
    ["runs", "admin"],
  ),
  // show_live_run
  {
    id: show_live_run.name(),
    description: "Show the projected state, pinned workflow digest, hierarchy subtree, active model policy, and blocked action items of one live run.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "runs",
    tags: ["runs", "read"],
    adapter: Identity,
    input_schema: param_object("Show one live workflow run.", [
      ParamField::required(
        "project",
        param_string("Project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "run_id",
        param_string("Live workflow run identifier.", format=NonEmpty),
      ),
    ]),
    output_schema: None,
  },
  // list_run_audit
  {
    id: list_run_audit.name(),
    description: "List the ordered event-sourced audit trail of one live workflow run.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "runs",
    tags: ["runs", "read"],
    adapter: Identity,
    input_schema: param_object(
      "List audit entries for one live workflow run.",
      [
        ParamField::required(
          "project",
          param_string("Project URN identifier.", format=ProjectUrn),
        ),
        ParamField::required(
          "run_id",
          param_string("Live workflow run identifier.", format=NonEmpty),
        ),
      ],
    ),
    output_schema: None,
  },
  // These operations require a peer-bound trigger session.
  internal_spec(
    improvements.name(),
    "Inspect and decide improvement work with verified project access.",
    AdminOrControl,
    ProjectScoped,
    "improvements",
    ["improvements", "decide"],
  ),
  {
    id: contribute_feedback.name(),
    description: "Record an improvement observation with the host's verified agent identity. Returns only its ID.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "improvements",
    tags: ["improvements", "write"],
    adapter: Identity,
    input_schema: param_object(
      "Report feedback without deciding or dispatching work.",
      [
        workspace_field(),
        ParamField::required(
          "request",
          param_string("Stable request ID for this report.", format=NonEmpty),
        ),
        ParamField::required(
          "target",
          param_string(
            "general or kind:value for the affected subject.",
            format=NonEmpty,
          ),
        ),
        ParamField::required(
          "text",
          param_string("Original wording.", format=NonEmpty),
        ),
        ParamField::optional(
          "context",
          param_string("Journey where the problem occurred.", format=NonEmpty),
        ),
        ParamField::optional(
          "scope",
          param_string("Project ID of the affected subject.", format=ProjectUrn),
        ),
        ParamField::optional(
          "build",
          param_string("Observed build.", format=NonEmpty),
        ),
        ParamField::optional(
          "environment",
          param_string("Observed environment.", format=NonEmpty),
        ),
        ParamField::optional(
          "links",
          param_string("Comma-separated evidence references.", format=NonEmpty),
        ),
      ],
    ),
    output_schema: None,
  },
  internal_spec(
    read_triggers.name(),
    "Read authorized trigger definitions and activity.",
    ReadOnly,
    ProjectScoped,
    "triggers",
    ["triggers", "read"],
  ),
  internal_spec(
    preview_trigger_edit.name(),
    "Preview a trigger edit in a registered workspace.",
    ReadOnly,
    WorkspaceScoped,
    "triggers",
    ["triggers", "read"],
  ),
  internal_spec(
    save_trigger_edit.name(),
    "Save a reviewed trigger edit.",
    WorkspaceMutation,
    WorkspaceScoped,
    "triggers",
    ["triggers", "write"],
  ),
  internal_spec(
    preview_adoption.name(),
    "Preview a trigger revision for a live run.",
    ReadOnly,
    ProjectScoped,
    "triggers",
    ["triggers", "read"],
  ),
  internal_spec(
    simulate_trigger.name(),
    "Simulate a pinned trigger without starting work.",
    ReadOnly,
    ProjectScoped,
    "triggers",
    ["triggers", "read"],
  ),
  internal_spec(
    evaluate_trigger.name(),
    "Evaluate the current trigger observation.",
    AdminOrControl,
    ProjectScoped,
    "triggers",
    ["triggers", "admin"],
  ),
  internal_spec(
    control_trigger.name(),
    "Apply a reviewed trigger decision or control.",
    AdminOrControl,
    ProjectScoped,
    "triggers",
    ["triggers", "admin"],
  ),
  // 9. list_products
  {
    id: list_products.name(),
    description: "List declared products, product suites, components, charters, requirements, connections, and validation findings of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "read", "knowledge"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose products should be listed.",
    ),
    output_schema: None,
  },
  // The planning data has records of the workflow ledger, which no external tool
  // can read.
  internal_spec(
    list_planning.name(),
    "List the roadmaps, milestones and workstreams of a workspace with their work and results.",
    ReadOnly,
    WorkspaceScoped,
    "planning",
    ["planning", "read", "knowledge"],
  ),
  internal_spec(
    read_milestone_work.name(),
    "List the efforts, work items and pull requests that a person can link to one milestone.",
    ReadOnly,
    WorkspaceScoped,
    "planning",
    ["planning", "read", "ledger"],
  ),
  internal_spec(
    change_milestone_work.name(),
    "Add and remove links of one milestone in the private workflow ledger, in one step.",
    WorkspaceMutation,
    WorkspaceScoped,
    "planning",
    ["planning", "write", "ledger"],
  ),
  internal_spec(
    record_milestone_result.name(),
    "Record the result of one milestone in the private workflow ledger.",
    WorkspaceMutation,
    WorkspaceScoped,
    "planning",
    ["planning", "write", "ledger"],
  ),
  // A person decides what a milestone maps to, so no agent gets these tools.
  internal_spec(
    refresh_counterparts.name(),
    "Read the counterparts of the milestones of a workspace from their platforms.",
    ReadOnly,
    WorkspaceScoped,
    "planning",
    ["planning", "read"],
  ),
  internal_spec(
    list_counterpart_choices.name(),
    "List the open counterparts that each platform offers for a project.",
    ReadOnly,
    WorkspaceScoped,
    "planning",
    ["planning", "read"],
  ),
  internal_spec(
    preview_milestone_mapping.name(),
    "Show the exact change of the counterparts in a milestone document.",
    ReadOnly,
    WorkspaceScoped,
    "planning",
    ["planning", "read"],
  ),
  internal_spec(
    save_milestone_mapping.name(),
    "Write the counterparts of one milestone into its document.",
    WorkspaceMutation,
    WorkspaceScoped,
    "planning",
    ["planning", "write"],
  ),
  internal_spec(
    create_github_milestone.name(),
    "Review and confirm creation of a GitHub milestone.",
    AdminOrControl,
    WorkspaceScoped,
    "planning",
    ["planning", "write"],
  ),
  // 10. preview_product_draft
  {
    id: preview_product_draft.name(),
    description: "Preview and validate a product, product suite, or component create/update draft without writing to disk.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "read", "preview"],
    adapter: Identity,
    input_schema: param_object(
      "Preview a product authoring create or update draft.",
      [
        workspace_field(),
        ParamField::required("mode", product_save_mode_schema),
        ParamField::optional(
          "precondition", product_preview_precondition_schema,
        ),
      ],
    ),
    output_schema: None,
  },
  // 11. save_product_resource
  {
    id: save_product_resource.name(),
    description: "Create or losslessly update a product, product suite, or component in a writable workspace bundle.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "write"],
    adapter: Identity,
    input_schema: param_object(
      "Create or update a product, suite, or component.",
      [
        workspace_field(),
        ParamField::required("mode", product_save_mode_schema),
      ],
    ),
    output_schema: None,
  },
  // 12. archive_product_resource
  {
    id: archive_product_resource.name(),
    description: "Archive a product, product suite, or component in place (archived: true).",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "write", "lifecycle"],
    adapter: Identity,
    input_schema: param_object(
      "Archive a product, suite, or component in place.",
      [
        workspace_field(),
        ParamField::required(
          "bundle_label",
          param_string("Target bundle label."),
        ),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
        ParamField::required(
          "expected_fingerprint",
          param_string("Expected document fingerprint."),
        ),
        ParamField::optional("note", param_string("Optional archival note.")),
        ParamField::optional("children", child_lifecycle_policy_schema),
      ],
    ),
    output_schema: None,
  },
  // 13. restore_product_resource
  {
    id: restore_product_resource.name(),
    description: "Restore a product, product suite, or component from in-place archive or from the Recycle Bin.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "write", "lifecycle"],
    adapter: Identity,
    input_schema: param_object("Restore a product, suite, or component.", [
      workspace_field(),
      ParamField::required("target", restore_target_schema),
    ]),
    output_schema: None,
  },
  // 14. bin_product_resource
  {
    id: bin_product_resource.name(),
    description: "Move a product, product suite, or component into the local gitignored Recycle Bin.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "products",
    tags: ["products", "write", "lifecycle"],
    adapter: Identity,
    input_schema: param_object(
      "Move a product, suite, or component to the Recycle Bin.",
      [
        workspace_field(),
        ParamField::required(
          "bundle_label",
          param_string("Target bundle label."),
        ),
        ParamField::required(
          "document_path",
          param_string("Bundle-relative document path."),
        ),
        ParamField::required(
          "expected_fingerprint",
          param_string("Expected document fingerprint."),
        ),
        ParamField::optional("children", child_lifecycle_policy_schema),
      ],
    ),
    output_schema: None,
  },
  // 15. purge_product_trash
  internal_spec(
    purge_product_trash.name(),
    "Permanently delete one entry or empty the local product Recycle Bin.",
    DestructiveMutation,
    WorkspaceScoped,
    "products",
    ["products", "destructive"],
  ),
  // 16. list_profiles
  {
    id: list_profiles.name(),
    description: "List available user profiles and the default profile.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "profiles",
    tags: ["profiles", "read"],
    adapter: Identity,
    input_schema: empty_object_schema("No parameters required."),
    output_schema: None,
  },
  // 17. open_workspace
  internal_spec(
    open_workspace.name(),
    "Record that the user opened a workspace.",
    AdminOrControl,
    WorkspaceScoped,
    "workspaces",
    ["workspaces", "admin"],
  ),
  // 18. list_workspace_sources
  {
    id: list_workspace_sources.name(),
    description: "List composed in-tree, mounted, and bundle sources of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "sources",
    tags: ["sources", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose sources should be listed.",
    ),
    output_schema: None,
  },
  // 19. list_workspace_intent
  {
    id: list_workspace_intent.name(),
    description: "List live canonical intent items, requirements specifications, and diagnostics of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "intent",
    tags: ["intent", "read", "openspec"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose intent items should be listed.",
    ),
    output_schema: None,
  },
  // intent_sync_status
  {
    id: intent_sync_status.name(),
    description: "Inspect product-to-framework intent synchronization links and drift for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "intent",
    tags: ["intent", "read", "sync"],
    adapter: Identity,
    input_schema: param_object(
      "Inspect product-to-framework intent synchronization status.",
      [
        workspace_field(),
        ParamField::optional(
          "item",
          param_string("Optional product intent item identifier filter."),
        ),
      ],
    ),
    output_schema: None,
  },
  // adopt_intent
  {
    id: adopt_intent.name(),
    description: "Adopt a framework intent artifact into a product knowledge bundle and record its sync link.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "intent",
    tags: ["intent", "write", "sync"],
    adapter: Identity,
    input_schema: param_object(
      "Adopt a framework artifact into a product knowledge bundle.",
      [
        workspace_field(),
        ParamField::required(
          "framework_path",
          param_string("Workspace-relative path to the framework artifact."),
        ),
        ParamField::required(
          "bundle",
          param_string("Target product knowledge bundle directory or label."),
        ),
        ParamField::optional(
          "framework",
          param_string(
            "Optional framework adapter identifier.",
            format=NonEmpty,
          ),
        ),
        ParamField::optional("source_workspace", explicit_workspace_ref_schema),
        ParamField::optional(
          "intent_id",
          param_string("Optional explicit product intent identifier."),
        ),
        ParamField::required(
          "dry_run",
          param_bool(
            "When true, preview planned writes without modifying disk.",
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // materialize_intent
  {
    id: materialize_intent.name(),
    description: "Materialize a product intent document into a framework artifact and record its sync link.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "intent",
    tags: ["intent", "write", "sync"],
    adapter: Identity,
    input_schema: param_object(
      "Materialize a product intent document into a framework artifact.",
      [
        workspace_field(),
        ParamField::required(
          "product_intent",
          param_string("Product intent identifier or path to materialize."),
        ),
        ParamField::required(
          "framework",
          param_string("Target framework adapter identifier.", format=NonEmpty),
        ),
        ParamField::required(
          "slug",
          param_string("Target framework artifact slug."),
        ),
        ParamField::optional("target_workspace", explicit_workspace_ref_schema),
        ParamField::optional(
          "capability",
          param_string("Optional framework capability name."),
        ),
        ParamField::optional(
          "date",
          param_string("Optional ISO date string for dated framework paths."),
        ),
        ParamField::required(
          "dry_run",
          param_bool(
            "When true, preview planned writes without modifying disk.",
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // plan_intent_reconcile
  {
    id: plan_intent_reconcile.name(),
    description: "Compute a read-only reconciliation plan and conflict draft for a linked product intent.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "intent",
    tags: ["intent", "read", "sync"],
    adapter: Identity,
    input_schema: param_object(
      "Plan reconciliation for a linked product intent.",
      [
        workspace_field(),
        ParamField::required(
          "product_intent",
          param_string("Linked product intent identifier or path."),
        ),
        ParamField::optional(
          "resolutions",
          param_array(
            "Optional conflict resolution choices to apply to the draft.", conflict_decision_schema,
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // apply_intent_reconcile
  {
    id: apply_intent_reconcile.name(),
    description: "Apply an approved intent reconciliation plan with optimistic concurrency digest checks.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "intent",
    tags: ["intent", "write", "sync"],
    adapter: Identity,
    input_schema: param_object(
      "Apply an approved intent reconciliation plan.",
      [
        workspace_field(),
        ParamField::required(
          "product_intent",
          param_string("Linked product intent identifier or path."),
        ),
        ParamField::required(
          "approved",
          param_bool(
            "Explicit confirmation that the reconciliation draft is approved.",
          ),
        ),
        ParamField::required(
          "draft_digest",
          param_string("Digest of the approved reconciliation draft."),
        ),
        ParamField::optional(
          "expected_product_digest",
          param_string("Optional expected digest of the product document."),
        ),
        ParamField::optional(
          "expected_framework_digest",
          param_string("Optional expected digest of the framework document."),
        ),
        ParamField::optional(
          "expected_tokens",
          param_array(
            "Expected per-file digest tokens.", expected_file_token_schema,
          ),
        ),
        ParamField::optional(
          "resolutions",
          param_array(
            "Explicit conflict resolution decisions.", conflict_decision_schema,
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // 20. list_workspace_dictionary
  {
    id: list_workspace_dictionary.name(),
    description: "List RDF/SKOS Data Dictionary named graphs, concepts, and Prose Term Audit findings of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "dictionary",
    tags: ["dictionary", "read", "rdf"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose Data Dictionary should be listed.",
    ),
    output_schema: None,
  },
  // 21. list_workspace_knowledge
  {
    id: list_workspace_knowledge.name(),
    description: "List Knowledge Base bundles, Markdown documents, outlines, and link neighborhoods of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "knowledge",
    tags: ["knowledge", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose knowledge bundles should be listed.",
    ),
    output_schema: None,
  },
  // 22. add_dictionary_concept
  {
    id: add_dictionary_concept.name(),
    description: "Add a local SKOS concept to .mission-control/dictionary/local.ttl inside a workspace.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "dictionary",
    tags: ["dictionary", "write", "rdf"],
    adapter: Identity,
    input_schema: param_object(
      "Add a local SKOS concept to the workspace Data Dictionary.",
      [
        workspace_field(),
        ParamField::required(
          "pref_label",
          param_string("Canonical preferred label for the new concept."),
        ),
        ParamField::required(
          "definition",
          param_string("Definition of the new concept."),
        ),
        ParamField::required(
          "alt_labels",
          param_array(
            "Non-preferred alternative labels.",
            param_string("Alternative label."),
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // 23. evaluate_workspace_sdlc
  {
    id: evaluate_workspace_sdlc.name(),
    description: "Evaluate live document scorecards and Rego transition gates for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "sdlc",
    tags: ["sdlc", "read", "scorecard"],
    adapter: Identity,
    input_schema: root_workspace_schema("Workspace to evaluate."),
    output_schema: None,
  },
  // 24. save_workspace_workflow
  {
    id: save_workspace_workflow.name(),
    description: "Persist .mission-control/workflow.toml for a workspace and return the re-evaluated SDLC state.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "sdlc",
    tags: ["sdlc", "write"],
    adapter: Identity,
    input_schema: param_object("Save workspace workflow settings.", [
      workspace_field(),
      ParamField::required("preset", param_string("Workflow preset name.")),
      ParamField::required(
        "min_scorecard",
        param_int(
          "Minimum passing scorecard threshold (0-100).",
          min=Some(0),
          max=Some(100),
        ),
      ),
      ParamField::required(
        "require_security_gate",
        param_bool("Whether the security transition gate is required."),
      ),
    ]),
    output_schema: None,
  },
  // list_workflows
  {
    id: list_workflows.name(),
    description: "List all available built-in, policy root, and workspace workflow packs for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "workflows",
    tags: ["workflows", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose workflow packs should be listed.",
    ),
    output_schema: None,
  },
  // show_workflow
  {
    id: show_workflow.name(),
    description: "Show the detailed structure of one workflow pack by name for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "workflows",
    tags: ["workflows", "read"],
    adapter: Identity,
    input_schema: param_object("Show one workflow pack by name.", [
      workspace_field(),
      ParamField::required(
        "name",
        param_string("Workflow pack name.", format=NonEmpty),
      ),
    ]),
    output_schema: None,
  },
  // validate_workflows
  {
    id: validate_workflows.name(),
    description: "Validate all workflow packs, nested references, cycles, caps, merge problems, and embedded pack tests for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "workflows",
    tags: ["workflows", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose workflow packs should be validated.",
    ),
    output_schema: None,
  },
  // inspect_effective_workflow
  {
    id: inspect_effective_workflow.name(),
    description: "Inspect the effective merged workflow with normalized children, steps, roles, gates, applied packs, and problems for a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "workflows",
    tags: ["workflows", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Inspect the effective merged workflow for a workspace.",
      [
        workspace_field(),
        ParamField::optional(
          "preset",
          param_string("Optional workflow preset override.", format=NonEmpty),
        ),
      ],
    ),
    output_schema: None,
  },
  // 25. list_workspace_comments
  {
    id: list_workspace_comments.name(),
    description: "List comment threads, detached resources, and comment problems of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "comments",
    tags: ["comments", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose comments should be listed.",
    ),
    output_schema: None,
  },
  {
    id: read_workspace_source.name(),
    description: "Read a bounded UTF-8 workspace source file.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: InternalRpcOnly,
    namespace_name: "documents",
    tags: ["documents", "read"],
    adapter: Identity,
    input_schema: param_object("Read workspace source.", [
      workspace_field(),
      ParamField::required(
        "path",
        param_string("Workspace-relative file path."),
      ),
    ]),
    output_schema: None,
  },
  // 26. read_document_text
  {
    id: read_document_text.name(),
    description: "Read the UTF-8 text and fingerprint of one document in a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "documents",
    tags: ["documents", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Read one workspace document's UTF-8 text and fingerprint.",
      [
        workspace_field(),
        ParamField::required(
          "path",
          param_string("Workspace-relative document path."),
        ),
      ],
    ),
    output_schema: None,
  },
  // read_review_files
  {
    id: read_review_files.name(),
    description: "Resolve review files and local preview assets from a selected document at its reviewed revision.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "documents",
    tags: ["documents", "read", "review"],
    adapter: Identity,
    input_schema: param_object(
      "Read review files manifest or snapshot bytes for a reviewed document.",
      [
        workspace_field(),
        ParamField::required(
          "document",
          param_string("Workspace-relative referring document path."),
        ),
        ParamField::required(
          "revision",
          param_string("Reviewed document revision identifier."),
        ),
        ParamField::optional_omit_only(
          "snapshot",
          param_string(
            "Optional snapshot digest returned by an initial manifest call to fetch file bytes.",
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // 27. read_resource_view
  {
    id: read_resource_view.name(),
    description: "Read the resource view (outline, facts, and problems) of one document in a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "documents",
    tags: ["documents", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Read one workspace document's structured resource view.",
      [
        workspace_field(),
        ParamField::required(
          "path",
          param_string("Workspace-relative document path."),
        ),
      ],
    ),
    output_schema: None,
  },
  // 28. read_scorecard
  {
    id: read_scorecard.name(),
    description: "Read the scorecard (outcome, entries, findings, rule problems, and rubric) of a document, intent item, or workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "scorecard",
    tags: ["scorecard", "read", "rules"],
    adapter: Identity,
    input_schema: param_object(
      "Read a scorecard for a document, intent item, or workspace.",
      [
        workspace_field(),
        ParamField::required("target", scorecard_target_schema),
      ],
    ),
    output_schema: None,
  },
  // 29. read_rule_plan
  {
    id: read_rule_plan.name(),
    description: "Read the rule plan (bundles, policies, rules, findings, gate policy, and completeness) for the policy root or one bundle.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "rules",
    tags: ["rules", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Read the effective rule plan for a workspace scope.",
      [workspace_field(), ParamField::required("scope", rule_scope_schema)],
    ),
    output_schema: None,
  },
  // 30. read_rule_definition
  {
    id: read_rule_definition.name(),
    description: "Read the declarative YAML or Rego source definition of one rule or built-in gate.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "rules",
    tags: ["rules", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Read the declarative definition for one rule or gate.",
      [
        workspace_field(),
        ParamField::required("target", rule_definition_target_schema),
      ],
    ),
    output_schema: None,
  },
  // 30. list_workspace_problems
  {
    id: list_workspace_problems.name(),
    description: "List rule findings, rule plan problems, configuration/source problems, Prose Term Audit findings, and workflow problems of a workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: HostedAndExternal,
    namespace_name: "problems",
    tags: ["problems", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose problems should be listed.",
    ),
    output_schema: None,
  },
  // 31. add_comment
  {
    id: add_comment.name(),
    description: "Add a comment on a document, a text range, or as a reply to an existing comment.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "comments",
    tags: ["comments", "write"],
    adapter: Identity,
    input_schema: param_object(
      "Add a comment to a workspace document or thread.",
      [
        workspace_field(),
        ParamField::required("target", comment_target_schema),
        ParamField::required("text", param_string("Comment Markdown body.")),
      ],
    ),
    output_schema: None,
  },
  // 32. set_thread_state
  {
    id: set_thread_state.name(),
    description: "Resolve or reopen a workspace comment thread.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "comments",
    tags: ["comments", "write"],
    adapter: Identity,
    input_schema: param_object("Update the state of a comment thread.", [
      workspace_field(),
      ParamField::required(
        "thread",
        param_string("Root comment URN identifier.", format=CommentUrn),
      ),
      ParamField::required(
        "state",
        param_string("New thread state.", enum_values=["Open", "Resolved"]),
      ),
    ]),
    output_schema: None,
  },
  // 33. attach_resource
  {
    id: attach_resource.name(),
    description: "Attach a detached comment resource to a workspace document path.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "comments",
    tags: ["comments", "write"],
    adapter: Identity,
    input_schema: param_object(
      "Attach a detached resource to a document path.",
      [
        workspace_field(),
        ParamField::required(
          "resource",
          param_string("Resource URN identifier.", format=ResourceUrn),
        ),
        ParamField::required(
          "path",
          param_string("Workspace-relative document path."),
        ),
      ],
    ),
    output_schema: None,
  },
  // 34. convert_notes_log
  {
    id: convert_notes_log.name(),
    description: "Convert a legacy .mission-control/notes.jsonl file into the comment log.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "comments",
    tags: ["comments", "write"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose legacy notes log should be converted.",
    ),
    output_schema: None,
  },
  // 35. create_workspace
  {
    id: create_workspace.name(),
    description: "Create a new Git worktree workspace for a registered project.",
    effect: WorkspaceMutation,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "workspaces",
    tags: ["workspaces", "write"],
    adapter: Identity,
    input_schema: param_object("Create a new Git worktree workspace.", [
      ParamField::required(
        "project",
        param_string("Project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "path",
        param_string("Filesystem path for the new worktree."),
      ),
      ParamField::required(
        "branch",
        param_string("Branch name for the new worktree."),
      ),
      ParamField::optional(
        "start_point",
        param_string("Optional Git start point ref or commit."),
      ),
    ]),
    output_schema: None,
  },
  // 36. rename_workspace
  {
    id: rename_workspace.name(),
    description: "Rename the active Git branch of a workspace.",
    effect: WorkspaceMutation,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "workspaces",
    tags: ["workspaces", "write"],
    adapter: Identity,
    input_schema: param_object("Rename the active Git branch of a workspace.", [
      workspace_field(),
      ParamField::required("new_branch", param_string("New Git branch name.")),
    ]),
    output_schema: None,
  },
  // 37. reset_workspace
  internal_spec(
    reset_workspace.name(),
    "Reset a Git workspace to a target commit or HEAD.",
    DestructiveMutation,
    WorkspaceScoped,
    "workspaces",
    ["workspaces", "destructive"],
  ),
  // 38. delete_workspace
  internal_spec(
    delete_workspace.name(),
    "Remove a non-default Git worktree workspace.",
    DestructiveMutation,
    WorkspaceScoped,
    "workspaces",
    ["workspaces", "destructive"],
  ),
  // 39. list_diagnostics
  internal_spec(
    list_diagnostics.name(),
    "Return the server's recent redacted diagnostic ring buffer.",
    AdminOrControl,
    InstanceScoped,
    "diagnostics",
    ["diagnostics", "admin"],
  ),
  // 40. list_activity
  internal_spec(
    list_activity.name(),
    "List running server instances and live connected views.",
    AdminOrControl,
    InstanceScoped,
    "activity",
    ["activity", "admin"],
  ),
  internal_spec(
    list_process_activity.name(),
    "Read supervised processes on this server.",
    AdminOrControl,
    InstanceScoped,
    "activity",
    ["activity", "admin"],
  ),
  // 41. stop_instance
  internal_spec(
    stop_instance.name(),
    "Gracefully stop a running server instance by name.",
    AdminOrControl,
    InstanceScoped,
    "server",
    ["server", "admin"],
  ),
  // 42. instance_launch_link
  internal_spec(
    instance_launch_link.name(),
    "Mint a short-lived authenticated browser launch URL.",
    AdminOrControl,
    InstanceScoped,
    "server",
    ["server", "admin"],
  ),
  // 43. get_ui_config
  internal_spec(
    get_ui_config.name(),
    "Read the effective UI layout configuration.",
    AdminOrControl,
    InstanceScoped,
    "config",
    ["config", "admin"],
  ),
  // 44. save_ui_config
  internal_spec(
    save_ui_config.name(),
    "Save a UI layout setting to a configuration scope.",
    AdminOrControl,
    InstanceScoped,
    "config",
    ["config", "admin"],
  ),
  // 45. list_config_files
  internal_spec(
    list_config_files.name(),
    "List resolved configuration files and their editable text.",
    AdminOrControl,
    InstanceScoped,
    "config",
    ["config", "admin"],
  ),
  // 46. save_config_file
  internal_spec(
    save_config_file.name(),
    "Validate and save raw configuration file text.",
    AdminOrControl,
    InstanceScoped,
    "config",
    ["config", "admin"],
  ),
  // 47. list_agent_providers
  {
    id: list_agent_providers.name(),
    description: "List discovered AI agent providers with availability and effective mutation policies.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "agents",
    tags: ["agents", "read"],
    adapter: Identity,
    input_schema: optional_workspace_id_schema(
      "List discovered AI agent providers, optionally scoped to a workspace.",
    ),
    output_schema: None,
  },
  // 48. list_agent_actions
  {
    id: list_agent_actions.name(),
    description: "List available AI agent authoring actions.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "agents",
    tags: ["agents", "read"],
    adapter: Identity,
    input_schema: optional_workspace_id_schema(
      "List registered AI agent authoring actions, optionally scoped to a workspace.",
    ),
    output_schema: None,
  },
  // 49. list_agent_sessions
  {
    id: list_agent_sessions.name(),
    description: "List durable AI agent sessions.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "agents",
    tags: ["agents", "read"],
    adapter: Identity,
    input_schema: optional_workspace_id_schema(
      "List durable AI agent sessions, optionally filtered by workspace.",
    ),
    output_schema: None,
  },
  // 50. read_agent_session
  {
    id: read_agent_session.name(),
    description: "Read the projected transcript, summary, and watermarked cursor of one durable AI agent session.",
    effect: ReadOnly,
    scope: InstanceScoped,
    exposure: ExternalOnly,
    namespace_name: "agents",
    tags: ["agents", "read"],
    adapter: Identity,
    input_schema: param_object("Read one durable AI agent session.", [
      ParamField::required(
        "session_id",
        param_string("Agent session identifier."),
      ),
      ParamField::optional(
        "after_sequence",
        param_int64_string("Optional event sequence cursor for tail events."),
      ),
    ]),
    output_schema: None,
  },
  // 51. start_agent_session
  internal_spec(
    start_agent_session.name(),
    "Start a new AI agent session and submit its initial turn.",
    AdminOrControl,
    InstanceScoped,
    "agents",
    ["agents", "admin"],
  ),
  // 52. send_agent_turn
  internal_spec(
    send_agent_turn.name(),
    "Submit a follow-up turn to an existing durable AI agent session.",
    AdminOrControl,
    InstanceScoped,
    "agents",
    ["agents", "admin"],
  ),
  // 53. cancel_agent_session
  internal_spec(
    cancel_agent_session.name(),
    "Cancel the active turn of an AI agent session.",
    AdminOrControl,
    InstanceScoped,
    "agents",
    ["agents", "admin"],
  ),
  // 54. apply_agent_proposal
  internal_spec(
    apply_agent_proposal.name(),
    "Atomically apply a verified read-only AI agent proposal.",
    AdminOrControl,
    InstanceScoped,
    "agents",
    ["agents", "admin"],
  ),
  // 55. stop_app
  internal_spec(
    stop_app.name(),
    "Stop the server of the current instance.",
    AdminOrControl,
    InstanceScoped,
    "server",
    ["server", "admin"],
  ),
  // 56. list_workspace_work
  {
    id: list_workspace_work.name(),
    description: "List connected personal work items, source availability or outage notices, and actor summary for one workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "work",
    tags: ["work", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose connected personal work items should be listed.",
    ),
    output_schema: None,
  },
  // 81. list_workspace_reviews
  {
    id: list_workspace_reviews.name(),
    description: "List routed review requests, recent Informed notices, participation status, independence evaluations, and actor authority for one workspace.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "reviews",
    tags: ["reviews", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose routed review requests and notices should be listed.",
    ),
    output_schema: None,
  },
  // 82. submit_review_response
  internal_spec(
    submit_review_response.name(),
    "Submit a revision-bound, idempotent review response for one workspace.",
    WorkspaceMutation,
    WorkspaceScoped,
    "reviews",
    ["reviews", "write"],
  ),
  // 83. read_workspace_decision
  {
    id: read_workspace_decision.name(),
    description: "Read per-item and workspace Rego decision replay evidence together with optional DRY findings, snapshot source excerpts, and analyzer rubric breakdown.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "decisions",
    tags: ["decisions", "dry", "rego", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose Rego decision replay and DRY assessment should be read.",
    ),
    output_schema: None,
  },
  // 84. record_ledger_discovery
  internal_spec(
    record_ledger_discovery.name(),
    "Record a product discovery in the private workflow ledger.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 85. record_ledger_revision
  internal_spec(
    record_ledger_revision.name(),
    "Record an intent revision linked to its preceding revision in the private workflow ledger.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 86. defer_ledger_discovery
  internal_spec(
    defer_ledger_discovery.name(),
    "Record deferral of a workflow ledger discovery with rationale.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 87. withdraw_ledger_discovery
  internal_spec(
    withdraw_ledger_discovery.name(),
    "Record withdrawal of a workflow ledger discovery with rationale.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 88. record_ledger_handoff
  internal_spec(
    record_ledger_handoff.name(),
    "Record a verified Ready intent handoff bound to exact source and workflow digests.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 89. show_ledger_discovery
  internal_spec(
    show_ledger_discovery.name(),
    "Read one workflow ledger discovery, its revisions, handoffs, decisions, and source freshness.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read"],
  ),
  // 90. list_ledger_discoveries
  internal_spec(
    list_ledger_discoveries.name(),
    "List workflow ledger discoveries for a project with source freshness.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read"],
  ),
  internal_spec(
    check_ledger_records.name(),
    "Check all private workflow ledger files of a project and name each damaged or possibly newer record. Changes no file.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read"],
  ),
  internal_spec(
    preview_ledger_repair.name(),
    "Preview a repair plan and confirmation digest for damaged private workflow ledger files without changing any file.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read"],
  ),
  internal_spec(
    confirm_ledger_repair.name(),
    "Apply a digest-bound private workflow ledger repair under project and exclusive store locks, saving copies before any edit.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  internal_spec(
    undo_ledger_repair.name(),
    "Undo a confirmed private workflow ledger repair when every affected file still matches its recorded pre- or post-repair digest.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  internal_spec(
    prepare_repair_records_prompt.name(),
    "Prepare the editable composer prompt for the read-only repair-records agent action with damaged text, surrounding records, and project work.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read", "agents"],
  ),
  internal_spec(
    apply_repair_suggestion.name(),
    "Append a user-accepted repair-records suggestion as a new record at the end of the private workflow ledger links stream.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write", "agents"],
  ),
  // 100. register_ledger_effort
  internal_spec(
    register_ledger_effort.name(),
    "Register a workflow ledger planning effort group (epic, sprint, spree, campaign, workstream, or a declared kind).",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 101. add_ledger_link
  internal_spec(
    add_ledger_link.name(),
    "Add a typed relationship link between two project-qualified workflow ledger entities.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 102. remove_ledger_link
  internal_spec(
    remove_ledger_link.name(),
    "Remove an active workflow ledger relationship link while preserving its history.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 103. record_ledger_observation
  internal_spec(
    record_ledger_observation.name(),
    "Record a delivery, run outcome, release, goal assessment, or post-release feedback observation.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 104. correct_ledger_fact
  internal_spec(
    correct_ledger_fact.name(),
    "Record a correction or dispute against an earlier workflow ledger fact.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "write"],
  ),
  // 105. show_ledger_links
  internal_spec(
    show_ledger_links.name(),
    "Read a project's workflow ledger efforts, relationship history, distinct counts, release outcomes, and discrepancies.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "read"],
  ),
  // 106. preview_ledger_publication
  internal_spec(
    preview_ledger_publication.name(),
    "Preview shareable workflow ledger facts, exclusions, target branch, and confirmation digest without publishing.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "publish", "read"],
  ),
  // 107. confirm_ledger_publication
  internal_spec(
    confirm_ledger_publication.name(),
    "Confirm a digest-bound workflow ledger publication selection and queue or synchronize it to the configured journal branch.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "publish", "write"],
  ),
  // 108. sync_ledger_publication
  internal_spec(
    sync_ledger_publication.name(),
    "Synchronize queued workflow ledger publication batches with the configured journal branch.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "publish", "write"],
  ),
  // 109. show_ledger_publication_status
  internal_spec(
    show_ledger_publication_status.name(),
    "Inspect workflow ledger publication configuration, published commit, pending queue, receipts, and conflicts without publishing.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "publish", "read"],
  ),
  // 110. query_ledger_handoffs_report
  internal_spec(
    query_ledger_handoffs_report.name(),
    "Query the workflow ledger Ready backlog, handed-off revisions, delivery links, and unresolved decisions.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "report", "read"],
  ),
  // 111. query_ledger_progress_report
  internal_spec(
    query_ledger_progress_report.name(),
    "Query workflow ledger effort progress with deduplicated cross-group pull request, run, and artifact counts.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "report", "read"],
  ),
  // 112. query_ledger_outcomes_report
  internal_spec(
    query_ledger_outcomes_report.name(),
    "Query workflow ledger release and effort outcomes, missing evidence, and post-release feedback.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "report", "read"],
  ),
  // 113. query_ledger_history_report
  internal_spec(
    query_ledger_history_report.name(),
    "Query the workflow ledger historical provenance report across discoveries, efforts, and ordered facts.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "report", "read"],
  ),
  // 114. rebuild_ledger_report_index
  internal_spec(
    rebuild_ledger_report_index.name(),
    "Rebuild and verify the disposable local SQLite workflow ledger report index for a project scope.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "report", "write"],
  ),
  // 115. record_ledger_completion
  internal_spec(
    record_ledger_completion.name(),
    "Record an explicit completion disposition for a workflow ledger discovery or effort.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "write"],
  ),
  // 116. manage_ledger_retention_hold
  internal_spec(
    manage_ledger_retention_hold.name(),
    "Place or release a named retention hold on a workflow ledger discovery or effort.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "write"],
  ),
  // 117. preview_ledger_retention
  internal_spec(
    preview_ledger_retention.name(),
    "Evaluate retention eligibility, blockers, and digest-bound proposed archive summaries without mutating data.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "read"],
  ),
  // 118. confirm_ledger_archive
  internal_spec(
    confirm_ledger_archive.name(),
    "Seal an immutable verified archive summary for an eligible workflow ledger discovery or effort.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "write"],
  ),
  // 119. compact_ledger_detail
  internal_spec(
    compact_ledger_detail.name(),
    "Verify retained sources and trial report rebuilds before compacting recoverable local detail.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "write"],
  ),
  // 120. show_ledger_archive_detail
  internal_spec(
    show_ledger_archive_detail.name(),
    "Inspect sealed workflow ledger archive summaries, late-correction overlays, and local detail availability.",
    ReadOnly,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "read"],
  ),
  // 121. restore_ledger_detail
  internal_spec(
    restore_ledger_detail.name(),
    "Verify a retained source digest and restore locally compacted workflow ledger detail.",
    WorkspaceMutation,
    ProjectScoped,
    "ledger",
    ["ledger", "archive", "write"],
  ),
  // 122. state_store_status
  {
    id: state_store_status.name(),
    description: "Inspect consolidated state store configuration, disjoint namespaces, reserved governance capacity quotas, and branch conflict diagnostics without writing Git refs.",
    effect: ReadOnly,
    scope: WorkspaceScoped,
    exposure: ExternalOnly,
    namespace_name: "state_store",
    tags: ["state-store", "governance", "read"],
    adapter: Identity,
    input_schema: root_workspace_schema(
      "Workspace whose consolidated state store status should be read.",
    ),
    output_schema: None,
  },
  // 123. attest_list
  {
    id: attest_list.name(),
    description: "List local and optionally published attestations with their verification status for a project.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "attest",
    tags: ["attestation", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for listing project attestations.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
      ParamField::optional(
        "include_published",
        param_bool(
          "When true, merge published attestations from the consolidated state store journal.",
        ),
      ),
    ]),
    output_schema: None,
  },
  // 124. attest_show
  {
    id: attest_show.name(),
    description: "Show one attestation with its canonical digest, signing payload, source, and verification status.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "attest",
    tags: ["attestation", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for showing one attestation.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "id",
        param_string("Attestation identifier to inspect.", format=NonEmpty),
      ),
    ]),
    output_schema: None,
  },
  // 125. attest_verify
  {
    id: attest_verify.name(),
    description: "Verify an attestation's canonical digest, signature against origin/main signers, expiry, and revocation status.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "attest",
    tags: ["attestation", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for verifying one attestation.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "id",
        param_string("Attestation identifier to verify.", format=NonEmpty),
      ),
      ParamField::optional(
        "now_ms",
        param_int64_string(
          "Optional Unix epoch milliseconds for expiry evaluation.",
          min=Some(0L),
        ),
      ),
    ]),
    output_schema: None,
  },
  // 126. attest_record
  internal_spec(
    attest_record.name(),
    "Record an immutable attestation locally with optional host-side SSH signing.",
    AdminOrControl,
    ProjectScoped,
    "attest",
    ["attestation", "governance", "write"],
  ),
  // 127. attest_revoke
  internal_spec(
    attest_revoke.name(),
    "Append an immutable Revoked attestation superseding an existing attestation.",
    AdminOrControl,
    ProjectScoped,
    "attest",
    ["attestation", "governance", "write"],
  ),
  // 128. attest_publish
  internal_spec(
    attest_publish.name(),
    "Preview, confirm, sync, or inspect publication of attestations to attest/<YYYY> on the consolidated state store branch.",
    AdminOrControl,
    ProjectScoped,
    "attest",
    ["attestation", "governance", "publish"],
  ),
  // 129. release_status
  {
    id: release_status.name(),
    description: "Inspect read-verified release channel state, post-release verifications, and dynamically resolved effective runtime channel for a version.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "release",
    tags: ["release", "channels", "read"],
    adapter: Identity,
    input_schema: param_object(
      "Arguments for inspecting release channel status.",
      [
        ParamField::required(
          "project",
          param_string("Registered project URN identifier.", format=ProjectUrn),
        ),
        ParamField::optional(
          "version",
          param_string(
            "Optional semantic version (major.minor.patch) to query; defaults to current binary version.",
            format=Semver,
          ),
        ),
      ],
    ),
    output_schema: None,
  },
  // 130. release_channels
  {
    id: release_channels.name(),
    description: "List Mission Control release channels and their Non-Production or Production grades.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "release",
    tags: ["release", "channels", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for listing release channels.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
    ]),
    output_schema: None,
  },
  // 131. release_promote
  internal_spec(
    release_promote.name(),
    "Promote a verified Non-Production release to Production (Stable) without rebuilding binaries.",
    AdminOrControl,
    ProjectScoped,
    "release",
    ["release", "channels", "write"],
  ),
  // 132. release_verify_post_release
  internal_spec(
    release_verify_post_release.name(),
    "Record a release publication or asynchronous post-release verification event in release/ledger.",
    AdminOrControl,
    ProjectScoped,
    "release",
    ["release", "channels", "write"],
  ),
  // 133. flag_list
  {
    id: flag_list.name(),
    description: "List read-verified out-of-band feature flags and their active rules.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "flag",
    tags: ["feature-flags", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for listing feature flags.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
    ]),
    output_schema: None,
  },
  // 134. flag_show
  {
    id: flag_show.name(),
    description: "Show one read-verified out-of-band feature flag and its rule.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "flag",
    tags: ["feature-flags", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for showing one feature flag.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "key",
        param_string("Lowercase feature flag key.", format=NonEmpty),
      ),
    ]),
    output_schema: None,
  },
  // 135. flag_evaluate
  {
    id: flag_evaluate.name(),
    description: "Evaluate an out-of-band feature flag for a runtime platform, version, and dynamically resolved effective channel.",
    effect: ReadOnly,
    scope: ProjectScoped,
    exposure: ExternalOnly,
    namespace_name: "flag",
    tags: ["feature-flags", "governance", "read"],
    adapter: Identity,
    input_schema: param_object("Arguments for evaluating a feature flag.", [
      ParamField::required(
        "project",
        param_string("Registered project URN identifier.", format=ProjectUrn),
      ),
      ParamField::required(
        "key",
        param_string("Lowercase feature flag key.", format=NonEmpty),
      ),
      ParamField::required(
        "platform",
        param_string("Target runtime platform.", enum_values=[
          "LinuxX64", "LinuxArm64", "DarwinArm64", "DarwinX64", "WindowsX64", "WindowsArm64",
        ]),
      ),
      ParamField::optional(
        "version",
        param_string(
          "Optional semantic version (major.minor.patch); defaults to current binary version.",
          format=Semver,
        ),
      ),
      ParamField::optional(
        "allow_local_overrides",
        param_bool(
          "Explicitly allow mission-control.local.toml overrides on Production channels for local testing.",
        ),
      ),
    ]),
    output_schema: None,
  },
  // 136. flag_set
  internal_spec(
    flag_set.name(),
    "Create or update a scoped feature flag rule locally.",
    AdminOrControl,
    ProjectScoped,
    "flag",
    ["feature-flags", "governance", "write"],
  ),
  // 137. flag_enable
  internal_spec(
    flag_enable.name(),
    "Enable a feature flag for specified channels and verification requirements.",
    AdminOrControl,
    ProjectScoped,
    "flag",
    ["feature-flags", "governance", "write"],
  ),
  // 138. flag_disable
  internal_spec(
    flag_disable.name(),
    "Disable a feature flag immediately with a kill-switch reason.",
    AdminOrControl,
    ProjectScoped,
    "flag",
    ["feature-flags", "governance", "write"],
  ),
  // 139. flag_publish
  internal_spec(
    flag_publish.name(),
    "Preview, confirm, sync, or inspect publication of feature flag events to flags/ledger.",
    AdminOrControl,
    ProjectScoped,
    "flag",
    ["feature-flags", "governance", "publish"],
  ),
  internal_spec(
    query_intake.name(),
    "Inspect a source or read tracked work.",
    ReadOnly,
    ProjectScoped,
    "work",
    ["work", "read"],
  ),
  internal_spec(
    change_intake.name(),
    "Track or promote a workspace item.",
    WorkspaceMutation,
    ProjectScoped,
    "work",
    ["work", "write"],
  ),
  internal_spec(
    query_work.name(),
    "Inspect a source or read tracked work.",
    ReadOnly,
    ProjectScoped,
    "work",
    ["work", "read"],
  ),
  internal_spec(
    change_work.name(),
    "Track or promote a workspace item.",
    WorkspaceMutation,
    ProjectScoped,
    "work",
    ["work", "write"],
  ),
  internal_spec(
    query_mixed_work.name(),
    "Inspect GitHub sources or read mixed work.",
    ReadOnly,
    ProjectScoped,
    "work",
    ["work", "read"],
  ),
  internal_spec(
    change_mixed_work.name(),
    "Track a GitHub source or promote reviewed work.",
    WorkspaceMutation,
    ProjectScoped,
    "work",
    ["work", "write"],
  ),
  internal_spec(
    query_work_projects.name(),
    "Inspect or list projects for a tracked issue.",
    ReadOnly,
    ProjectScoped,
    "work",
    ["work", "read"],
  ),
  internal_spec(
    link_work_project.name(),
    "Confirm a project for a tracked issue.",
    WorkspaceMutation,
    ProjectScoped,
    "work",
    ["work", "write"],
  ),
]

///|
/// Looks up a registered `ToolSpec` by its canonical tool ID.
pub fn find_tool_spec(id : String) -> ToolSpec? {
  for spec in tool_registry {
    if spec.id == id {
      return Some(spec)
    }
  }
  None
}
