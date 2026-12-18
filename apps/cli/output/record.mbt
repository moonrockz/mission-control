///|
/// What a finding is about, as the output names it.
#derive(Eq, Debug)
pub(all) enum Subject {
  /// A document of a bundle.
  Document(@okf.BundleLabel, @okf.BundlePath)
  /// A Markdown file outside every bundle.
  Stray(@okf.StorePath)
  /// A profile, by name.
  Profile(String)
  /// A rule pack, by the path that the user or the configuration gave. The
  /// path is display text: it can be relative and can point outside a store.
  Pack(String)
  /// The configuration.
  Config
}

///|
/// One validation result.
#derive(Eq, Debug)
pub(all) struct FindingRecord {
  severity : @knowledge.Severity
  rule : @knowledge.RuleName
  subject : Subject
  line : Int32?
  /// Free text for people.
  message : String
  /// Free text for people.
  hint : String?
}

///|
/// Raised when a number is not a count.
#derive(Eq, Debug)
pub(all) suberror CountError {
  /// The number is less than 0.
  NegativeCount(Int32)
}

///|
/// A number of things: 0 or more.
#derive(Eq, Compare, Debug)
struct Count {
  value : Int32
}

///|
pub fn Count::Count(value : Int32) -> Count raise CountError {
  guard value >= 0 else { raise NegativeCount(value) }
  { value, }
}

///|
/// The length of an array, which is a count by construction.
pub fn[T] Count::of_length(items : ArrayView[T]) -> Count {
  { value: items.length(), }
}

///|
pub fn Count::to_int(self : Count) -> Int32 {
  self.value
}

///|
/// The counts and the result of one validation run.
#derive(Eq, Debug)
pub(all) struct SummaryRecord {
  errors : Count
  warnings : Count
  info : Count
  /// True when the run fails for its strictness.
  fails : Bool
  /// The number of documents in the target set.
  checked : Count
}

///|
/// One active rule.
#derive(Eq, Debug)
pub(all) struct RuleRecord {
  name : @knowledge.RuleName
  severity : @knowledge.Severity
  default_severity : @knowledge.Severity
  /// Where the rule comes from, such as `advisory`, `openspec` or a pack path.
  /// Display text.
  source : String
  /// The layer that set the effective severity, such as `config`. Display text.
  layer : String
  overridable : Bool
  replaces : @knowledge.RuleName?
  /// Free text for people.
  description : String?
}

///|
/// One profile.
#derive(Eq, Debug)
pub(all) struct ProfileRecord {
  name : String
  /// Free text for people.
  description : String
  keys : ReadOnlyArray[String]
  rules : ReadOnlyArray[@knowledge.RuleName]
}

///|
/// A finding that a rule pack test case expects or gets.
#derive(Eq, Debug)
pub(all) struct ExpectedFinding {
  rule : @knowledge.RuleName
  path : @okf.BundlePath
  line : Int32?
}

///|
/// The result of one rule pack test case. The case passes when no finding is
/// missing and no finding is unexpected.
#derive(Eq, Debug)
pub(all) struct TestRecord {
  /// The pack path. Display text.
  pack : String
  /// The fixture path. Display text.
  fixture : String
  missing : ReadOnlyArray[ExpectedFinding]
  unexpected : ReadOnlyArray[ExpectedFinding]
  /// Why the test case could not run, such as a fixture that cannot be read.
  /// Free text for people.
  error : String?
}

///|
/// True when the test case ran, no finding is missing and no finding is
/// unexpected.
pub fn TestRecord::passed(self : TestRecord) -> Bool {
  self.error is None &&
  self.missing.length() == 0 &&
  self.unexpected.length() == 0
}

///|
/// One setting of the merged configuration.
#derive(Eq, Debug)
pub(all) struct SettingRecord {
  /// The key path, such as `kb.use`.
  key : String
  value : Json
  /// The file or the environment variable that set the value. Display text.
  origin : String
}

///|
/// A server that is ready for the browser.
#derive(Eq, Debug)
pub(all) struct WebReadyRecord {
  instance : @app.InstanceName
  /// The version of the server.
  version : @contracts.Version
  /// The address of the server, such as `http://127.0.0.1:3090`.
  address : @core.ServerAddress
  /// The link that opens the UI for 10 minutes. It gives access to the server. Text for
  /// a browser.
  link : String
  /// The project that the link opens, when there is one.
  project : @app.ProjectId?
}

///|
/// A short-lived access code issued by `mission-control token`.
#derive(Eq, Debug)
pub(all) struct TokenIssuedRecord {
  instance : @app.InstanceName
  /// The version of the server.
  version : @contracts.Version
  /// The address of the server, such as `http://127.0.0.1:3090`.
  address : @core.ServerAddress
  /// The formatted 8-digit access code (`XXXX-XXXX`).
  code : @core.AccessCode
  /// Lifetime of the code in seconds.
  expires_in_seconds : Count
  /// True when copied to the system clipboard.
  copied : Bool
}

///|
/// A desktop app that a command started, and the server of its window.
#derive(Eq, Debug)
pub(all) struct DesktopStartedRecord {
  instance : @app.InstanceName
  /// The version of the server.
  version : @contracts.Version
  /// The address of the server, such as `http://127.0.0.1:3093`.
  address : @core.ServerAddress
  /// The project of the folder that the user gave.
  project : @app.ProjectId?
}

///|
/// The desktop app that is installed for an instance after `desktop install` or
/// `desktop update`.
#derive(Eq, Debug)
pub(all) struct DesktopInstalledRecord {
  instance : @app.InstanceName
  /// The version of the app. An app that the command did not change can have none.
  version : @contracts.Version?
  /// The path of the program. Text for people and scripts; the system has its rules.
  program : String
  /// True when the command installed or replaced the app.
  changed : Bool
  /// The version of the app that the command replaced.
  replaced : @contracts.Version?
}

///|
/// An instance that runs.
#derive(Eq, Debug)
pub(all) struct ServerStatusRecord {
  instance : @app.InstanceName
  version : @contracts.Version
  /// The address of the server.
  address : @core.ServerAddress
  /// The number of views that are connected.
  views : Count
}

///|
/// An instance that does not run after `stop`.
#derive(Eq, Debug)
pub(all) struct ServerStoppedRecord {
  instance : @app.InstanceName
  /// False when no server ran before the command.
  was_running : Bool
}

///|
/// A project of the list of an instance.
#derive(Eq, Debug)
pub(all) struct ProjectRecord {
  id : @app.ProjectId
  /// The display title of the project.
  title : @app.ProjectTitle
  /// Optional short description of the project.
  caption : @app.ProjectCaption?
  /// The name of the folder. Display text.
  name : String
  /// The backend that owns the project, such as `folder` or `git`.
  backend : @app.BackendId
  /// The complete path of the folder, as the server gave it. Display text.
  path : String
  folder : @app.FolderState
  /// The time when the user added the project.
  added : @app.UnixMillis
  /// The time when the user opened the project last, if the user opened it.
  opened : @app.UnixMillis?
}

///|
/// A project that the command removed from the list.
#derive(Eq, Debug)
pub(all) struct ProjectRemovedRecord {
  /// The ID that the project had.
  id : @app.ProjectId
  /// The name of the folder. Display text.
  name : String
  /// The complete path of the folder. Display text.
  path : String
}

///|
/// One peer workspace of a project.
#derive(Eq, Debug)
pub(all) struct WorkspaceRecord {
  id : @app.WorkspaceId
  project : @app.ProjectId
  name : @app.WorkspaceName
  backend : @app.BackendId
  folder : @app.FolderState
  position : @app.Position
  /// The complete path of the workspace root. Display text.
  path : String
  /// The time when the user opened the workspace last, if the user opened it.
  opened : @app.UnixMillis?
  /// True when this workspace is the default workspace of its project.
  is_default : Bool
}

///|
/// One composed source attached to a workspace.
#derive(Eq, Debug)
pub(all) struct WorkspaceSourceRecord {
  workspace : @app.WorkspaceId
  source : @app.WorkspaceSource
}

///|
/// One configuration problem encountered while composing workspace sources.
#derive(Eq, Debug)
pub(all) struct WorkspaceSourceProblemRecord {
  workspace : @app.WorkspaceId
  problem : @app.SourceProblem
}

///|
/// One run of a project, as `run list` writes it.
#derive(Eq, Debug)
pub(all) struct DeliveryRunRecord {
  project : @app.ProjectId
  /// The run. Its pull request is the open pull request of its branch.
  run : @app.Run
  /// Whether the server knows the pull requests. With `Unknown`, the run has
  /// no pull request, as in `@app.RunsReport`. When the run has one, the line
  /// gives `Unknown` and not the pull request.
  pull_requests : @app.PullRequestState
}

///|
/// One parked run of a project, as `run list` writes it (design RUN-6).
#derive(Eq, Debug)
pub(all) struct DeliveryParkedRunRecord {
  project : @app.ProjectId
  parked : @app.ParkedRun
}

///|
/// One live workflow run of a project (`delivery.live_run`, version `0.1.0`).
#derive(Eq, Debug)
pub(all) struct DeliveryLiveRunRecord {
  project : @app.ProjectId
  summary : @app.LiveRunSummary
  policy : @app.WirePolicyLayer?
  open_blocked_items : ReadOnlyArray[@app.WireBlockedActionItem]
  resolved_blocked_items : ReadOnlyArray[@app.WireBlockedActionItem]
  children : ReadOnlyArray[@app.LiveRunChildNode]
  workflow_drifted : Bool
}

///|
/// Builds a `DeliveryLiveRunRecord` from a `LiveRunSummary`.
pub fn DeliveryLiveRunRecord::from_summary(
  summary : @app.LiveRunSummary,
) -> DeliveryLiveRunRecord {
  {
    project: summary.project,
    summary,
    policy: None,
    open_blocked_items: [],
    resolved_blocked_items: [],
    children: [],
    workflow_drifted: false,
  }
}

///|
/// Builds a `DeliveryLiveRunRecord` from a `LiveRunDetail`.
pub fn DeliveryLiveRunRecord::from_detail(
  detail : @app.LiveRunDetail,
) -> DeliveryLiveRunRecord {
  {
    project: detail.summary.project,
    summary: detail.summary,
    policy: detail.policy,
    open_blocked_items: detail.open_blocked_items,
    resolved_blocked_items: detail.resolved_blocked_items,
    children: detail.children,
    workflow_drifted: detail.workflow_drifted,
  }
}

///|
/// One sequenced audit event of a live workflow run (`delivery.run_audit`,
/// version `0.1.0`).
#derive(Eq, Debug)
pub(all) struct DeliveryRunAuditRecord {
  project : @app.ProjectId
  run_id : @app.LiveRunId
  entry : @app.LiveRunAuditEntry
}

///|
/// Status of a single `mission-control doctor` diagnostic check.
#derive(Eq, Debug)
pub(all) enum DoctorCheckStatus {
  Pass
  Warn
  Fail
}

///|
/// Machine string for a `DoctorCheckStatus` (`pass`, `warn`, or `fail`).
pub fn DoctorCheckStatus::wire_name(self : DoctorCheckStatus) -> String {
  match self {
    Pass => "pass"
    Warn => "warn"
    Fail => "fail"
  }
}

///|
/// One diagnostic check emitted by `mission-control doctor`.
#derive(Eq, Debug)
pub(all) struct DoctorCheckRecord {
  id : String
  category : String
  status : DoctorCheckStatus
  summary : String
  remediation : String?
}

///|
/// Aggregate diagnostic summary emitted at the end of `mission-control doctor`.
#derive(Eq, Debug)
pub(all) struct DoctorSummaryRecord {
  passed : Count
  warned : Count
  failed : Count
  ok : Bool
}

///|
/// Kind of a `product` JSONL record. A standalone component is not a case of
/// `@app.ProductKind`, so the record has its own union (design REC-7).
#derive(Eq, Debug)
pub(all) enum ProductRecordKind {
  Product
  Suite
  Component
}

///|
/// The constructor name in a string, such as `"Suite"`.
pub impl ToJson for ProductRecordKind with fn to_json(self) {
  match self {
    Product => Json::string("Product")
    Suite => Json::string("Suite")
    Component => Json::string("Component")
  }
}

///|
/// Reads only the constructor names, and refuses the lower-case names of
/// earlier builds.
pub impl @json.FromJson for ProductRecordKind with fn from_json(json, path) {
  match json {
    String("Product") => Product
    String("Suite") => Suite
    String("Component") => Component
    _ => raise path.error("expected \"Product\", \"Suite\" or \"Component\"")
  }
}

///|
/// Summary of one component declared under a product in a `product` JSONL
/// record.
#derive(Eq, Debug)
pub(all) struct ProductComponentSummary {
  title : String
  description : String
  bundle_label : String
  document_path : String
  kind : String?
  version : String?
  versioning_strategy : @app.VersioningStrategy?
  lifecycle : @app.ProductLifecycle?
  owner : String?
  attributes : ReadOnlyArray[@app.ResourceAttribute]
  source_paths : ReadOnlyArray[String]
  policy_summary : @app.PolicyApplicabilitySummary?
  problem_count : Count
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : @app.DeclaredType?
}

///|
/// Raised when constructing a `ProductRecord` that violates the standalone
/// component invariants.
#derive(Eq, Debug)
pub(all) suberror ProductRecordError {
  /// A standalone component record cannot belong to a parent product suite.
  ComponentWithSuite(@app.ProductRef)
  /// A standalone component record cannot declare member products.
  ComponentWithMemberProducts(Int32)
  /// A standalone component record cannot declare nested components.
  ComponentWithNestedComponents(Int32)
}

///|
/// Human-readable message for a `ProductRecordError`.
pub fn ProductRecordError::message(self : ProductRecordError) -> String {
  match self {
    ComponentWithSuite(suite) =>
      "standalone component record cannot belong to suite `\{suite.title}`"
    ComponentWithMemberProducts(count) =>
      "standalone component record cannot have \{count} member product(s)"
    ComponentWithNestedComponents(count) =>
      "standalone component record cannot have \{count} nested component(s)"
  }
}

///|
/// Internal discriminated representation ensuring a standalone `Component`
/// cannot hold `suite`, `member_products`, or `components` even inside this
/// package.
#derive(Eq, Debug)
priv enum ProductRecordShape {
  Declared(
    kind~ : @app.ProductKind,
    suite~ : @app.ProductRef?,
    member_products~ : ReadOnlyArray[@app.ProductRef],
    components~ : ReadOnlyArray[ProductComponentSummary],
  )
  StandaloneComponent
}

///|
/// One declared product, product suite, or standalone component of a project
/// workspace (`product` JSONL record, version `0.2.0`).
///
/// Standalone `Component` records cannot have a parent `suite`,
/// `member_products`, or nested `components`. Construct values via
/// `ProductRecord::ProductRecord`, `ProductRecord::declared`, or
/// `ProductRecord::standalone_component`.
#derive(Eq, Debug)
pub struct ProductRecord {
  priv project : @app.ProjectId
  priv workspace : @app.WorkspaceId
  priv shape : ProductRecordShape
  priv title : String
  priv description : String
  priv bundle_label : String
  priv document_path : String
  priv version : String?
  priv versioning_strategy : @app.VersioningStrategy?
  priv lifecycle : @app.ProductLifecycle?
  priv owner : String?
  priv attributes : ReadOnlyArray[@app.ResourceAttribute]
  priv charter : @app.CharterStatus
  priv requirements : ReadOnlyArray[@app.ProductRequirementDoc]
  priv connections : ReadOnlyArray[@app.ResourceConnection]
  priv shared_components : ReadOnlyArray[@app.ProductRef]
  priv source_paths : ReadOnlyArray[String]
  priv policy_summary : @app.PolicyApplicabilitySummary?
  priv problem_count : Count
  priv archived : Bool
  priv archived_at : String?
  priv archived_note : String?
  /// The declared type of the document, when its type is not a built-in type.
  priv declared_type : @app.DeclaredType?
}

///|
/// Constructs a `ProductRecord`, rejecting standalone `Component` records that
/// carry a parent `suite`, non-empty `member_products`, or non-empty
/// `components`.
pub fn ProductRecord::ProductRecord(
  project~ : @app.ProjectId,
  workspace~ : @app.WorkspaceId,
  kind~ : ProductRecordKind,
  title~ : String,
  description~ : String,
  bundle_label~ : String,
  document_path~ : String,
  version~ : String?,
  versioning_strategy~ : @app.VersioningStrategy?,
  lifecycle~ : @app.ProductLifecycle?,
  owner~ : String?,
  suite~ : @app.ProductRef?,
  member_products~ : ReadOnlyArray[@app.ProductRef],
  attributes~ : ReadOnlyArray[@app.ResourceAttribute],
  charter~ : @app.CharterStatus,
  requirements~ : ReadOnlyArray[@app.ProductRequirementDoc],
  connections~ : ReadOnlyArray[@app.ResourceConnection],
  components~ : ReadOnlyArray[ProductComponentSummary],
  problem_count~ : Count,
  shared_components~ : ReadOnlyArray[@app.ProductRef] = [],
  source_paths~ : ReadOnlyArray[String] = [],
  policy_summary~ : @app.PolicyApplicabilitySummary? = None,
  archived~ : Bool = false,
  archived_at~ : String? = None,
  archived_note~ : String? = None,
  declared_type~ : @app.DeclaredType? = None,
) -> ProductRecord raise ProductRecordError {
  let shape : ProductRecordShape = match kind {
    Product => Declared(kind=Product, suite~, member_products~, components~)
    Suite => Declared(kind=Suite, suite~, member_products~, components~)
    Component => {
      if suite is Some(parent) {
        raise ComponentWithSuite(parent)
      }
      if !member_products.is_empty() {
        raise ComponentWithMemberProducts(member_products.length())
      }
      if !components.is_empty() {
        raise ComponentWithNestedComponents(components.length())
      }
      StandaloneComponent
    }
  }
  {
    project,
    workspace,
    shape,
    title,
    description,
    bundle_label,
    document_path,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    attributes,
    charter,
    requirements,
    connections,
    shared_components,
    source_paths,
    policy_summary,
    problem_count,
    archived,
    archived_at,
    archived_note,
    declared_type,
  }
}

///|
/// Constructs a `ProductRecord` for a declared product or product suite, which
/// is valid by construction.
pub fn ProductRecord::declared(
  project~ : @app.ProjectId,
  workspace~ : @app.WorkspaceId,
  kind~ : @app.ProductKind,
  title~ : String,
  description~ : String,
  bundle_label~ : String,
  document_path~ : String,
  version~ : String?,
  versioning_strategy~ : @app.VersioningStrategy?,
  lifecycle~ : @app.ProductLifecycle?,
  owner~ : String?,
  suite~ : @app.ProductRef?,
  member_products~ : ReadOnlyArray[@app.ProductRef],
  attributes~ : ReadOnlyArray[@app.ResourceAttribute],
  charter~ : @app.CharterStatus,
  requirements~ : ReadOnlyArray[@app.ProductRequirementDoc],
  connections~ : ReadOnlyArray[@app.ResourceConnection],
  components~ : ReadOnlyArray[ProductComponentSummary],
  problem_count~ : Count,
  shared_components~ : ReadOnlyArray[@app.ProductRef] = [],
  source_paths~ : ReadOnlyArray[String] = [],
  policy_summary~ : @app.PolicyApplicabilitySummary? = None,
  archived~ : Bool = false,
  archived_at~ : String? = None,
  archived_note~ : String? = None,
  declared_type~ : @app.DeclaredType? = None,
) -> ProductRecord {
  {
    project,
    workspace,
    shape: Declared(kind~, suite~, member_products~, components~),
    title,
    description,
    bundle_label,
    document_path,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    attributes,
    charter,
    requirements,
    connections,
    shared_components,
    source_paths,
    policy_summary,
    problem_count,
    archived,
    archived_at,
    archived_note,
    declared_type,
  }
}

///|
/// Constructs a `ProductRecord` for a standalone component, which is valid by
/// construction (`suite` is `None`, and `member_products` and `components` are
/// empty).
pub fn ProductRecord::standalone_component(
  project~ : @app.ProjectId,
  workspace~ : @app.WorkspaceId,
  title~ : String,
  description~ : String,
  bundle_label~ : String,
  document_path~ : String,
  version~ : String?,
  versioning_strategy~ : @app.VersioningStrategy?,
  lifecycle~ : @app.ProductLifecycle?,
  owner~ : String?,
  attributes~ : ReadOnlyArray[@app.ResourceAttribute],
  charter~ : @app.CharterStatus,
  requirements~ : ReadOnlyArray[@app.ProductRequirementDoc],
  connections~ : ReadOnlyArray[@app.ResourceConnection],
  problem_count~ : Count,
  source_paths~ : ReadOnlyArray[String] = [],
  policy_summary~ : @app.PolicyApplicabilitySummary? = None,
  archived~ : Bool = false,
  archived_at~ : String? = None,
  archived_note~ : String? = None,
  declared_type~ : @app.DeclaredType? = None,
) -> ProductRecord {
  {
    project,
    workspace,
    shape: StandaloneComponent,
    title,
    description,
    bundle_label,
    document_path,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    attributes,
    charter,
    requirements,
    connections,
    shared_components: [],
    source_paths,
    policy_summary,
    problem_count,
    archived,
    archived_at,
    archived_note,
    declared_type,
  }
}

///|
/// Returns the deterministic URN identifier of the project.
pub fn ProductRecord::project(self : ProductRecord) -> @app.ProjectId {
  self.project
}

///|
/// Returns the deterministic URN identifier of the workspace.
pub fn ProductRecord::workspace(self : ProductRecord) -> @app.WorkspaceId {
  self.workspace
}

///|
/// Returns whether this record is a product, product suite, or standalone
/// component.
pub fn ProductRecord::kind(self : ProductRecord) -> ProductRecordKind {
  match self.shape {
    Declared(kind=Product, ..) => Product
    Declared(kind=Suite, ..) => Suite
    StandaloneComponent => Component
  }
}

///|
/// Returns the declared type of the resource: the IRI and the label of a
/// subtype that the workspace declares. The function returns `None` for a
/// resource of a built-in type.
pub fn ProductRecord::declared_type(self : ProductRecord) -> @app.DeclaredType? {
  self.declared_type
}

///|
/// Returns the display title of the product, suite, or component. Free text.
pub fn ProductRecord::title(self : ProductRecord) -> String {
  self.title
}

///|
/// Returns the short frontmatter description, or empty when omitted. Free text.
pub fn ProductRecord::description(self : ProductRecord) -> String {
  self.description
}

///|
/// Returns the stable bundle location key (display text, for example
/// `kb/billing`).
pub fn ProductRecord::bundle_label(self : ProductRecord) -> String {
  self.bundle_label
}

///|
/// Returns the bundle-rooted Markdown path of the declaring document.
pub fn ProductRecord::document_path(self : ProductRecord) -> String {
  self.document_path
}

///|
/// Returns the optional version label declared in frontmatter. Free text.
pub fn ProductRecord::version(self : ProductRecord) -> String? {
  self.version
}

///|
/// Returns the optional versioning strategy (`SemVer`, `CalVer`, `DateBased`,
/// or `Custom`).
pub fn ProductRecord::versioning_strategy(
  self : ProductRecord,
) -> @app.VersioningStrategy? {
  self.versioning_strategy
}

///|
/// Returns the optional lifecycle stage (`Experimental`, `Active`,
/// `Deprecated`, or `Custom`).
pub fn ProductRecord::lifecycle(self : ProductRecord) -> @app.ProductLifecycle? {
  self.lifecycle
}

///|
/// Returns the optional owning team or person. Free text.
pub fn ProductRecord::owner(self : ProductRecord) -> String? {
  self.owner
}

///|
/// Returns the optional parent product suite reference (`None` for standalone
/// components).
pub fn ProductRecord::suite(self : ProductRecord) -> @app.ProductRef? {
  match self.shape {
    Declared(suite~, ..) => suite
    StandaloneComponent => None
  }
}

///|
/// Returns the member products of a suite (always empty for standalone
/// components).
pub fn ProductRecord::member_products(
  self : ProductRecord,
) -> ReadOnlyArray[@app.ProductRef] {
  match self.shape {
    Declared(member_products~, ..) => member_products
    StandaloneComponent => []
  }
}

///|
/// Returns the declared custom resource attributes.
pub fn ProductRecord::attributes(
  self : ProductRecord,
) -> ReadOnlyArray[@app.ResourceAttribute] {
  self.attributes
}

///|
/// Returns the charter summary status of the resource.
pub fn ProductRecord::charter(self : ProductRecord) -> @app.CharterStatus {
  self.charter
}

///|
/// Returns the requirements documents linked to this resource.
pub fn ProductRecord::requirements(
  self : ProductRecord,
) -> ReadOnlyArray[@app.ProductRequirementDoc] {
  self.requirements
}

///|
/// Returns the outgoing resource connections.
pub fn ProductRecord::connections(
  self : ProductRecord,
) -> ReadOnlyArray[@app.ResourceConnection] {
  self.connections
}

///|
/// Returns the nested components declared under this product or suite (always
/// empty for standalone components).
pub fn ProductRecord::components(
  self : ProductRecord,
) -> ReadOnlyArray[ProductComponentSummary] {
  match self.shape {
    Declared(components~, ..) => components
    StandaloneComponent => []
  }
}

///|
/// Shared component references declared outside this product's owned children.
pub fn ProductRecord::shared_components(
  self : ProductRecord,
) -> ReadOnlyArray[@app.ProductRef] {
  self.shared_components
}

///|
/// Declared source paths owned by this product, suite, or standalone component.
pub fn ProductRecord::source_paths(
  self : ProductRecord,
) -> ReadOnlyArray[String] {
  self.source_paths
}

///|
/// Optional policy applicability summary for this product, suite, or component.
pub fn ProductRecord::policy_summary(
  self : ProductRecord,
) -> @app.PolicyApplicabilitySummary? {
  self.policy_summary
}

///|
/// Returns the count of error and warning findings on this resource or its
/// charter.
pub fn ProductRecord::problem_count(self : ProductRecord) -> Count {
  self.problem_count
}

///|
/// True when this resource is archived in place.
pub fn ProductRecord::archived(self : ProductRecord) -> Bool {
  self.archived
}

///|
/// Optional ISO date when this resource was archived.
pub fn ProductRecord::archived_at(self : ProductRecord) -> String? {
  self.archived_at
}

///|
/// Optional archive note explaining why this resource was retired.
pub fn ProductRecord::archived_note(self : ProductRecord) -> String? {
  self.archived_note
}

///|
/// Mutation verb recorded in a `product-mutation` JSONL line.
#derive(Eq, Debug)
pub(all) enum ProductMutationAction {
  Create
  Update
  Archive
  Restore
  Bin
  Purge
}

///|
pub fn ProductMutationAction::wire_name(self : ProductMutationAction) -> String {
  match self {
    Create => "create"
    Update => "update"
    Archive => "archive"
    Restore => "restore"
    Bin => "bin"
    Purge => "purge"
  }
}

///|
/// Result of a product authoring or lifecycle mutation (`product-mutation`
/// JSONL record, version `0.1.0`).
#derive(Eq, Debug)
pub(all) struct ProductMutationRecord {
  project : @app.ProjectId
  workspace : @app.WorkspaceId
  action : ProductMutationAction
  bundle_label : String?
  document_path : String?
  trash_id : String?
  written_files : ReadOnlyArray[String]
}

///|
/// One entry in the local gitignored Recycle Bin (`product-trash` JSONL record,
/// version `0.1.0`).
#derive(Eq, Debug)
pub(all) struct ProductTrashRecord {
  project : @app.ProjectId
  workspace : @app.WorkspaceId
  entry : @app.TrashedProductEntry
}

///|
/// One term of the Data Dictionary, as `dictionary show` writes it.
#derive(Eq, Debug)
pub(all) struct DictionaryTermRecord {
  /// The IRI of the term. Text of the dictionary file.
  iri : String
  /// The preferred label.
  label : String
  kind : @app.DictionaryTermKind
  deprecated : Bool
  /// The non-preferred labels.
  alt_labels : ReadOnlyArray[String]
  origin : @app.DictionaryGraphOrigin
  /// The ID of the graph of the source that has the term.
  graph : String
  definition : String?
  /// The IRI of each term that replaces this term.
  replaced_by : ReadOnlyArray[String]
  /// The path of the dictionary file from the workspace root, with `/` between
  /// the names, for a term of one file of the local dictionary folder.
  file : String?
}

///|
/// What a write command did to one dictionary file.
#derive(Eq, Debug)
pub(all) struct DictionaryWriteRecord {
  /// The path of the file from the workspace root, with `/` between the names.
  file : String
  /// False when the command did not write the file.
  changed : Bool
  change : @core.DictionaryChange
}

///|
/// One line of a Markdown file with a label that `dictionary audit` reports.
#derive(Eq, Debug)
pub(all) struct DictionaryFindingRecord {
  /// The path of the file from the workspace root, with `/` between the names.
  file : String
  line : @core.LineNumber
  /// The label, in the spelling of the dictionary.
  label : String
  kind : @core.TermOccurrenceKind
  /// The IRI of the term that has the label.
  iri : String
  /// The text of the line.
  excerpt : String
  /// The term to use in place of the label.
  preferred : @core.PreferredTerm?
}

///|
/// The totals of one run of `dictionary audit`.
#derive(Eq, Debug)
pub(all) struct DictionaryAuditRecord {
  /// The number of Markdown files that the audit read.
  files : Count
  findings : Count
}

///|
/// A problem of the load of the dictionary, or of the walk of an audit. The
/// command continues after it.
#derive(Eq, Debug)
pub(all) struct DictionaryProblemRecord {
  /// Free text for people. It names the file.
  message : String
}

///|
/// Summary vs detail shape of one `workflow.pack` record.
#derive(Eq, Debug)
pub(all) enum WorkflowPackShape {
  Summary(stage_count~ : Count, nested_count~ : Count)
  Detail(
    score_floor~ : @app.WireScoreFloor?,
    initial~ : @app.WireStageId?,
    stages~ : ReadOnlyArray[@app.WirePackStage],
    transitions~ : ReadOnlyArray[@app.WireStageTransition],
  )
}

///|
/// One workflow pack emitted by `workflow list` (summary) or `workflow show` (detail).
#derive(Eq, Debug)
pub(all) struct WorkflowPackRecord {
  workspace : @app.WorkspaceId
  name : @app.WireWorkflowName
  title : String
  description : String?
  kind : @app.WirePackKind
  extends : @app.WireWorkflowName?
  layer : @app.WireWorkflowLayer
  source : @app.WireWorkflowSource
  active : Bool
  shape : WorkflowPackShape
}

///|
/// The effective merged workflow emitted by `workflow effective`.
#derive(Eq, Debug)
pub(all) struct WorkflowEffectiveRecord {
  workspace : @app.WorkspaceId
  workflow : @app.WireEffectiveWorkflow
  applied : ReadOnlyArray[@app.WireAppliedPack]
}

///|
/// One validation finding emitted by `workflow validate`.
#derive(Eq, Debug)
pub(all) struct WorkflowFindingRecord {
  pack : String?
  stage : String?
  code : String
  message : String
  source : @app.WireWorkflowSource?
}

///|
/// Final summary record emitted by `workflow validate`.
#derive(Eq, Debug)
pub(all) struct WorkflowValidationRecord {
  workspace : @app.WorkspaceId
  packs_checked : Count
  findings : Count
  valid : Bool
}

///|
/// One linked intent item's live synchronization status (`intent.sync.status`).
#derive(Eq, Debug)
pub(all) struct IntentSyncStatusRecord {
  workspace : @app.WorkspaceId
  item : @app.WireSyncStatusItem
}

///|
/// One planned or reviewable intent synchronization draft (`intent.sync.plan`).
#derive(Eq, Debug)
pub(all) struct IntentSyncPlanRecord {
  workspace : @app.WorkspaceId
  operation : String
  link : @app.WireSyncLink
  drift : @app.WireDriftState?
  draft_digest : String?
  product_exact_digest : String?
  framework_exact_digest : String?
  writes : ReadOnlyArray[@app.WirePlannedFileWrite]
  expected_tokens : ReadOnlyArray[@app.WireExpectedFileToken]
  approval_required : Bool
  dry_run : Bool
}

///|
/// One explicit conflict emitted by `intent reconcile` (`intent.sync.conflict`).
#derive(Eq, Debug)
pub(all) struct IntentSyncConflictRecord {
  workspace : @app.WorkspaceId
  product_path : String
  conflict : @app.WireSyncConflict
}

///|
/// Applied intent synchronization result (`intent.sync.result`).
#derive(Eq, Debug)
pub(all) struct IntentSyncResultRecord {
  workspace : @app.WorkspaceId
  operation : String
  link : @app.WireSyncLink
  written_files : ReadOnlyArray[String]
  draft_digest : String?
}

///|
/// A failure that stopped a command.
#derive(Eq, Debug)
pub(all) struct ErrorRecord {
  /// Free text for people.
  message : String
  /// The file that caused the failure, when there is one. Display text.
  path : String?
  /// Structured recovery details when a multi-file intent sync fails mid-batch.
  partial_sync_failure : @app.WirePartialSyncFailure?
}

///|
/// One declared active or archived capability of a project workspace
/// (`product.capability` JSONL record, version `0.2.0`).
#derive(Eq, Debug)
pub(all) struct ProductCapabilityRecord {
  project : @app.ProjectId
  workspace : @app.WorkspaceId
  title : String
  description : String
  bundle_label : String
  document_path : String
  availability : @app.CapabilityAvailability?
  components : ReadOnlyArray[@app.ProductRef]
  source_paths : ReadOnlyArray[String]
  linked_documents : ReadOnlyArray[@app.ProductRef]
  attributes : ReadOnlyArray[@app.ResourceAttribute]
  policy_summary : @app.PolicyApplicabilitySummary?
  problem_count : Count
  archived : Bool
  archived_at : String?
  archived_note : String?
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : @app.DeclaredType?
}

///|
/// Workspace baseline policy summary emitted when `product list --include-baseline`
/// is requested (`product.policy_baseline` JSONL record, version `0.2.0`).
#derive(Eq, Debug)
pub(all) struct ProductPolicyBaselineRecord {
  project : @app.ProjectId
  workspace : @app.WorkspaceId
  policy_summary : @app.PolicyApplicabilitySummary
}

///|
/// One item of `planning list`, with the workspace that has it and the scope of
/// the ledger that the command used (`planning.roadmap` and
/// `planning.workstream` version `0.1.0`; `planning.milestone` version `0.1.1`).
/// The fields of the item are the fields of the server reply.
#derive(Eq, Debug)
pub(all) struct PlanningRecord[T] {
  workspace : @app.WorkspaceRef
  scope : @app.WireReportScope
  item : T
}

///|
/// One record of the JSONL output.
#derive(Eq, Debug)
pub(all) enum Record {
  Finding(FindingRecord)
  Summary(SummaryRecord)
  Rule(RuleRecord)
  Profile(ProfileRecord)
  Test(TestRecord)
  Setting(SettingRecord)
  WebReady(WebReadyRecord)
  TokenIssued(TokenIssuedRecord)
  DesktopStarted(DesktopStartedRecord)
  DesktopInstalled(DesktopInstalledRecord)
  ServerStatus(ServerStatusRecord)
  ServerStopped(ServerStoppedRecord)
  Project(ProjectRecord)
  ProjectRemoved(ProjectRemovedRecord)
  Workspace(WorkspaceRecord)
  WorkspaceSource(WorkspaceSourceRecord)
  WorkspaceSourceProblem(WorkspaceSourceProblemRecord)
  DoctorCheck(DoctorCheckRecord)
  DoctorSummary(DoctorSummaryRecord)
  DeliveryRun(DeliveryRunRecord)
  DeliveryParkedRun(DeliveryParkedRunRecord)
  DeliveryLiveRun(DeliveryLiveRunRecord)
  DeliveryRunAudit(DeliveryRunAuditRecord)
  TriggerEdit(@app.TriggerDiff)
  TriggerEntry(@app.TriggerEntry)
  Improvement(@app.ImprovementReport)
  TriggerReceipt(@app.TriggerReceipt)
  Product(ProductRecord)
  ProductCapability(ProductCapabilityRecord)
  ProductPolicyBaseline(ProductPolicyBaselineRecord)
  ProductMutation(ProductMutationRecord)
  ProductTrash(ProductTrashRecord)
  PlanningRoadmap(PlanningRecord[@app.PlanningRoadmap])
  PlanningMilestone(PlanningRecord[@app.PlanningMilestone])
  PlanningWorkstream(PlanningRecord[@app.PlanningWorkstream])
  WorkflowPack(WorkflowPackRecord)
  WorkflowEffective(WorkflowEffectiveRecord)
  WorkflowFinding(WorkflowFindingRecord)
  WorkflowValidation(WorkflowValidationRecord)
  IntentSyncStatus(IntentSyncStatusRecord)
  IntentSyncPlan(IntentSyncPlanRecord)
  IntentSyncConflict(IntentSyncConflictRecord)
  IntentSyncResult(IntentSyncResultRecord)
  DictionaryTerm(DictionaryTermRecord)
  DictionaryWrite(DictionaryWriteRecord)
  DictionaryFinding(DictionaryFindingRecord)
  DictionaryAudit(DictionaryAuditRecord)
  DictionaryProblem(DictionaryProblemRecord)
  ToolSummary(@app.ToolSummary)
  ToolDescription(@app.ToolDescription)
  ToolResult(ToolResultRecord)
  DryReport(Json)
  DecisionReplay(DecisionReplayRecord)
  WorkItem(@app.IntakeView)
  WorkProject(@app.WorkProject)
  WorkDiscussion(DiscussionRecord)
  WorkActions(ActionsRecord)
  WorkflowLedgerDiscovery(WorkflowLedgerDiscoveryRecord)
  WorkflowLedgerLinks(WorkflowLedgerLinksRecord)
  WorkflowLedgerCheck(@app.WireLedgerCheck)
  WorkflowLedgerRepairPreview(@app.WireLedgerRepairPreview)
  WorkflowLedgerRepairConfirm(@app.WireLedgerRepairConfirmed)
  WorkflowLedgerRepairUndo(@app.WireLedgerRepairUndone)
  WorkflowLedgerPublicationPreview(WorkflowLedgerPublicationPreviewRecord)
  WorkflowLedgerPublicationStatus(WorkflowLedgerPublicationStatusRecord)
  WorkflowLedgerReportHandoffs(@app.WireHandoffReportView)
  WorkflowLedgerReportProgress(@app.WireProgressReportView)
  WorkflowLedgerReportOutcomes(@app.WireOutcomeReportView)
  WorkflowLedgerReportHistory(@app.WireHistoryReportView)
  WorkflowLedgerReportIndex(@app.WireReportIndexStatusView)
  WorkflowLedgerArchiveCompletion(@app.WireCompletionRecordView)
  WorkflowLedgerArchiveHold(@app.WireRetentionHoldView)
  WorkflowLedgerArchivePreview(@app.WireRetentionPreviewView)
  WorkflowLedgerArchiveSummary(@app.WireArchiveSummaryRecord)
  WorkflowLedgerArchiveCompaction(@app.WireCompactionScopeReport)
  WorkflowLedgerArchiveDetail(@app.WireArchiveDetailView)
  WorkflowLedgerArchiveRestoration(@app.WireDetailRestorationView)
  AttestationRecord(@app.WireAttestShowReply)
  AttestationVerification(@app.WireAttestVerifyReply)
  AttestationPublish(@app.WireAttestPublishReply)
  ReleaseStatus(@app.WireReleaseStatusReply)
  ReleaseChannels(@app.WireReleaseChannelsReply)
  ReleaseVersion(@app.WireReleaseVersionStatus)
  FlagRecord(@app.WireFlagShowReply)
  FlagEvaluation(@app.WireFlagEvaluateReply)
  FlagPublish(@app.WireFlagPublishReply)
  Error(ErrorRecord)
}

///|
/// Structured result emitted by `mission-control tool call --format jsonl`.
#derive(Eq, Debug)
pub(all) struct ToolResultRecord {
  tool : String
  result : Json
}

///|
/// Structured Rego decision evaluation and replay verification emitted by
/// `mission-control decision evaluate|replay --format jsonl`.
#derive(Eq, Debug)
pub(all) struct DecisionReplayRecord {
  item_slug : String?
  verification : @app.DecisionReplayVerification
  evidence : @app.DecisionReplayEvidence
}

///|
pub extend ToolResultRecord with Eq::{not_equal, equal}

///|
pub extend ToolResultRecord with @debug.Debug::{to_repr}

///|

///|
/// Structured workflow ledger discovery summary or detail emitted by
/// `mission-control ledger discover|revise|defer|withdraw|handoff|show|list --format jsonl`.
#derive(Eq, Debug)
pub(all) struct WorkflowLedgerDiscoveryRecord {
  project : @app.ProjectId
  discovery_id : @app.WireDiscoveryId
  title : @app.WireDiscoveryTitle
  lifecycle : @app.WireDiscoveryLifecycle
  current_revision : @app.WireRevisionNumber?
  latest_handoff_revision : @app.WireRevisionNumber?
  revision_count : Count
  handoff_count : Count
  freshness : @app.WireLedgerFreshness
  created_at : @app.UnixMillis
  updated_at : @app.UnixMillis
  producer : @app.WireProducerRef?
  source_ref : @app.WireSourceRef?
  rationale : @app.WireRationale?
  revisions : ReadOnlyArray[@app.WireLedgerRevision]
  handoffs : ReadOnlyArray[@app.WireIntentHandoff]
  decisions : ReadOnlyArray[@app.WireLedgerDecision]
}

///|
/// Builds a `WorkflowLedgerDiscoveryRecord` from a `WireLedgerDiscoverySummary`.
pub fn WorkflowLedgerDiscoveryRecord::from_summary(
  s : @app.WireLedgerDiscoverySummary,
) -> WorkflowLedgerDiscoveryRecord {
  {
    project: s.project,
    discovery_id: s.discovery_id,
    title: s.title,
    lifecycle: s.lifecycle,
    current_revision: s.current_revision,
    latest_handoff_revision: s.latest_handoff_revision,
    revision_count: Count::Count(s.revision_count) catch {
      _ => { value: 0, }
    },
    handoff_count: Count::Count(s.handoff_count) catch {
      _ => { value: 0, }
    },
    freshness: s.freshness,
    created_at: s.created_at,
    updated_at: s.updated_at,
    producer: None,
    source_ref: None,
    rationale: None,
    revisions: [],
    handoffs: [],
    decisions: [],
  }
}

///|
/// Builds a `WorkflowLedgerDiscoveryRecord` from a `WireLedgerDiscoveryDetail`.
pub fn WorkflowLedgerDiscoveryRecord::from_detail(
  d : @app.WireLedgerDiscoveryDetail,
) -> WorkflowLedgerDiscoveryRecord {
  let current_revision : @app.WireRevisionNumber? = if d.revisions.is_empty() {
    None
  } else {
    Some(d.revisions[d.revisions.length() - 1].revision)
  }
  let latest_handoff_revision : @app.WireRevisionNumber? = if d.handoffs.is_empty() {
    None
  } else {
    Some(d.handoffs[d.handoffs.length() - 1].revision)
  }
  {
    project: d.project,
    discovery_id: d.discovery_id,
    title: d.title,
    lifecycle: d.lifecycle,
    current_revision,
    latest_handoff_revision,
    revision_count: Count::of_length(d.revisions[:]),
    handoff_count: Count::of_length(d.handoffs[:]),
    freshness: d.freshness,
    created_at: d.created_at,
    updated_at: d.updated_at,
    producer: Some(d.producer),
    source_ref: Some(d.source_ref),
    rationale: Some(d.rationale),
    revisions: d.revisions,
    handoffs: d.handoffs,
    decisions: d.decisions,
  }
}

///|
pub extend WorkflowLedgerDiscoveryRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowLedgerDiscoveryRecord with @debug.Debug::{to_repr}

///|
/// Structured project-scoped workflow ledger links, observations, release
/// outcomes, and discrepancies record emitted by
/// `mission-control ledger effort|link|unlink|observe|correct|links --format jsonl`.
#derive(Eq, Debug)
pub(all) struct WorkflowLedgerLinksRecord {
  project : @app.ProjectId
  efforts : ReadOnlyArray[@app.WireLedgerEffortRecord]
  links : ReadOnlyArray[@app.WireLedgerLinkRecord]
  observations : ReadOnlyArray[@app.WireLedgerObservationRecord]
  discrepancies : ReadOnlyArray[@app.WireLedgerDiscrepancyRecord]
  corrections : ReadOnlyArray[@app.WireLedgerCorrectionRecord]
  releases : ReadOnlyArray[@app.WireReleaseOutcomeSummary]
  effort_count : Count
  active_link_count : Count
  discrepancy_count : Count
  freshness : @app.WireLedgerFreshness
}

///|
/// Builds a `WorkflowLedgerLinksRecord` from a `WireLedgerLinksView`.
pub fn WorkflowLedgerLinksRecord::from_view(
  v : @app.WireLedgerLinksView,
) -> WorkflowLedgerLinksRecord {
  let mut active_links = 0
  for l in v.links {
    if l.lifecycle is Active {
      active_links += 1
    }
  }
  {
    project: v.project,
    efforts: v.efforts,
    links: v.links,
    observations: v.observations,
    discrepancies: v.discrepancies,
    corrections: v.corrections,
    releases: v.release_outcomes,
    effort_count: Count::of_length(v.efforts[:]),
    active_link_count: Count::Count(active_links) catch {
      _ => { value: 0, }
    },
    discrepancy_count: Count::of_length(v.discrepancies[:]),
    freshness: v.freshness,
  }
}

///|
pub extend WorkflowLedgerLinksRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowLedgerLinksRecord with @debug.Debug::{to_repr}

///|
/// Structured workflow ledger publication preview emitted by
/// `mission-control ledger publish preview --format jsonl`.
#derive(Eq, Debug)
pub(all) struct WorkflowLedgerPublicationPreviewRecord {
  project : @app.ProjectId
  branch : @app.WireJournalBranchName
  workspace : @app.WorkspaceId
  selection : @app.WirePublicationSelection
  selection_digest : @app.WirePreviewDigest
  batch_count : Count
  excluded_count : Count
  already_published_count : Count
  already_pending_count : Count
  batches : ReadOnlyArray[@app.WireExportBatchPreview]
  excluded : ReadOnlyArray[@app.WireExcludedFactNotice]
  verified_at : @app.UnixMillis
}

///|
/// Builds a `WorkflowLedgerPublicationPreviewRecord` from a `WirePublicationPreview`.
pub fn WorkflowLedgerPublicationPreviewRecord::from_preview(
  p : @app.WirePublicationPreview,
) -> WorkflowLedgerPublicationPreviewRecord {
  {
    project: p.project,
    branch: p.branch,
    workspace: p.workspace,
    selection: p.selection,
    selection_digest: p.selection_digest,
    batch_count: Count::of_length(p.batches[:]),
    excluded_count: Count::of_length(p.excluded[:]),
    already_published_count: Count::Count(p.already_published_count) catch {
      _ => { value: 0, }
    },
    already_pending_count: Count::Count(p.already_pending_count) catch {
      _ => { value: 0, }
    },
    batches: p.batches,
    excluded: p.excluded,
    verified_at: p.verified_at,
  }
}

///|
pub extend WorkflowLedgerPublicationPreviewRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowLedgerPublicationPreviewRecord with @debug.Debug::{to_repr}

///|
/// Structured workflow ledger publication status emitted by
/// `mission-control ledger publish confirm|sync|status --format jsonl`.
#derive(Eq, Debug)
pub(all) struct WorkflowLedgerPublicationStatusRecord {
  project : @app.ProjectId
  journal_configured : Bool
  branch : @app.WireJournalBranchName?
  adapter_available : Bool
  adapter_unavailable_reason : String?
  publication_state : @app.WirePublicationState
  published_commit_id : @app.WireGitCommitId?
  published_stream_count : Count
  published_fact_count : Count
  pending_export_ids : ReadOnlyArray[@app.WireExportId]
  conflicts : ReadOnlyArray[@app.WirePublicationConflict]
  receipts : ReadOnlyArray[@app.WirePublicationReceipt]
  verified_at : @app.UnixMillis
}

///|
/// Builds a `WorkflowLedgerPublicationStatusRecord` from a `WirePublicationStatusView`.
pub fn WorkflowLedgerPublicationStatusRecord::from_status(
  s : @app.WirePublicationStatusView,
) -> WorkflowLedgerPublicationStatusRecord {
  {
    project: s.project,
    journal_configured: s.journal_configured(),
    branch: s.branch(),
    adapter_available: s.adapter_available(),
    adapter_unavailable_reason: s.adapter_unavailable_reason(),
    publication_state: s.publication_state,
    published_commit_id: s.published_commit_id,
    published_stream_count: Count::Count(s.published_stream_count) catch {
      _ => { value: 0, }
    },
    published_fact_count: Count::Count(s.published_fact_count) catch {
      _ => { value: 0, }
    },
    pending_export_ids: s.pending_export_ids,
    conflicts: s.conflicts,
    receipts: s.receipts,
    verified_at: s.verified_at,
  }
}

///|
pub extend WorkflowLedgerPublicationStatusRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowLedgerPublicationStatusRecord with @debug.Debug::{to_repr}

///|
pub extend DecisionReplayRecord with Eq::{not_equal, equal}

///|
pub extend DecisionReplayRecord with @debug.Debug::{to_repr}

///|
/// The type of a record: the key that holds it on a line.
#derive(Eq, Debug)
pub(all) enum RecordType {
  FindingType
  SummaryType
  RuleType
  ProfileType
  TestType
  SettingType
  WebReadyType
  TokenIssuedType
  DesktopStartedType
  DesktopInstalledType
  ServerStatusType
  ServerStoppedType
  ProjectType
  ProjectRemovedType
  WorkspaceType
  WorkspaceSourceType
  WorkspaceSourceProblemType
  DoctorCheckType
  DoctorSummaryType
  DeliveryRunType
  DeliveryParkedRunType
  DeliveryLiveRunType
  DeliveryRunAuditType
  TriggerEditType
  TriggerEntryType
  ImprovementType
  TriggerReceiptType
  ProductType
  ProductCapabilityType
  ProductPolicyBaselineType
  ProductMutationType
  ProductTrashType
  PlanningRoadmapType
  PlanningMilestoneType
  PlanningWorkstreamType
  WorkflowPackType
  WorkflowEffectiveType
  WorkflowFindingType
  WorkflowValidationType
  IntentSyncStatusType
  IntentSyncPlanType
  IntentSyncConflictType
  IntentSyncResultType
  DictionaryTermType
  DictionaryWriteType
  DictionaryFindingType
  DictionaryAuditType
  DictionaryProblemType
  ToolSummaryType
  ToolDescriptionType
  ToolResultType
  DryReportType
  DecisionReplayType
  WorkItemType
  WorkDiscussionType
  WorkActionsType
  WorkProjectType
  WorkflowLedgerDiscoveryType
  WorkflowLedgerLinksType
  WorkflowLedgerCheckType
  WorkflowLedgerRepairPreviewType
  WorkflowLedgerRepairConfirmType
  WorkflowLedgerRepairUndoType
  WorkflowLedgerPublicationPreviewType
  WorkflowLedgerPublicationStatusType
  WorkflowLedgerReportHandoffsType
  WorkflowLedgerReportProgressType
  WorkflowLedgerReportOutcomesType
  WorkflowLedgerReportHistoryType
  WorkflowLedgerReportIndexType
  WorkflowLedgerArchiveCompletionType
  WorkflowLedgerArchiveHoldType
  WorkflowLedgerArchivePreviewType
  WorkflowLedgerArchiveSummaryType
  WorkflowLedgerArchiveCompactionType
  WorkflowLedgerArchiveDetailType
  WorkflowLedgerArchiveRestorationType
  AttestationRecordType
  AttestationVerificationType
  AttestationPublishType
  ReleaseStatusType
  ReleaseChannelsType
  ReleaseVersionType
  FlagRecordType
  FlagEvaluationType
  FlagPublishType
  ErrorType
}

///|
/// Every record type, in a fixed order.
pub let record_types : ReadOnlyArray[RecordType] = [
  FindingType,
  SummaryType,
  RuleType,
  ProfileType,
  TestType,
  SettingType,
  WebReadyType,
  TokenIssuedType,
  DesktopStartedType,
  DesktopInstalledType,
  ServerStatusType,
  ServerStoppedType,
  ProjectType,
  ProjectRemovedType,
  WorkspaceType,
  WorkspaceSourceType,
  WorkspaceSourceProblemType,
  DoctorCheckType,
  DoctorSummaryType,
  DeliveryRunType,
  DeliveryParkedRunType,
  DeliveryLiveRunType,
  DeliveryRunAuditType,
  TriggerEditType,
  TriggerEntryType,
  ImprovementType,
  TriggerReceiptType,
  ProductType,
  ProductCapabilityType,
  ProductPolicyBaselineType,
  ProductMutationType,
  ProductTrashType,
  PlanningRoadmapType,
  PlanningMilestoneType,
  PlanningWorkstreamType,
  WorkflowPackType,
  WorkflowEffectiveType,
  WorkflowFindingType,
  WorkflowValidationType,
  IntentSyncStatusType,
  IntentSyncPlanType,
  IntentSyncConflictType,
  IntentSyncResultType,
  DictionaryTermType,
  DictionaryWriteType,
  DictionaryFindingType,
  DictionaryAuditType,
  DictionaryProblemType,
  ToolSummaryType,
  ToolDescriptionType,
  ToolResultType,
  DryReportType,
  DecisionReplayType,
  WorkItemType,
  WorkDiscussionType,
  WorkActionsType,
  WorkProjectType,
  WorkflowLedgerDiscoveryType,
  WorkflowLedgerLinksType,
  WorkflowLedgerCheckType,
  WorkflowLedgerRepairPreviewType,
  WorkflowLedgerRepairConfirmType,
  WorkflowLedgerRepairUndoType,
  WorkflowLedgerPublicationPreviewType,
  WorkflowLedgerPublicationStatusType,
  WorkflowLedgerReportHandoffsType,
  WorkflowLedgerReportProgressType,
  WorkflowLedgerReportOutcomesType,
  WorkflowLedgerReportHistoryType,
  WorkflowLedgerReportIndexType,
  WorkflowLedgerArchiveCompletionType,
  WorkflowLedgerArchiveHoldType,
  WorkflowLedgerArchivePreviewType,
  WorkflowLedgerArchiveSummaryType,
  WorkflowLedgerArchiveCompactionType,
  WorkflowLedgerArchiveDetailType,
  WorkflowLedgerArchiveRestorationType,
  AttestationRecordType,
  AttestationVerificationType,
  AttestationPublishType,
  ReleaseStatusType,
  ReleaseChannelsType,
  ReleaseVersionType,
  FlagRecordType,
  FlagEvaluationType,
  FlagPublishType,
  ErrorType,
]

///|
/// The key of the record type on a line, such as `finding`.
pub fn RecordType::key(self : RecordType) -> String {
  match self {
    FindingType => "finding"
    SummaryType => "summary"
    RuleType => "rule"
    ProfileType => "profile"
    TestType => "test"
    SettingType => "setting"
    WebReadyType => "web.ready"
    TokenIssuedType => "token.issued"
    DesktopStartedType => "desktop.started"
    DesktopInstalledType => "desktop.installed"
    ServerStatusType => "server.status"
    ServerStoppedType => "server.stopped"
    ProjectType => "project"
    ProjectRemovedType => "project.removed"
    WorkspaceType => "workspace"
    WorkspaceSourceType => "workspace.source"
    WorkspaceSourceProblemType => "workspace.source.problem"
    DoctorCheckType => "doctor.check"
    DoctorSummaryType => "doctor.summary"
    // Not `run`: the output reserves `run` for the ID of a later run of the
    // command.
    DeliveryRunType => "delivery.run"
    DeliveryParkedRunType => "delivery.parked_run"
    DeliveryLiveRunType => "delivery.live_run"
    DeliveryRunAuditType => "delivery.run_audit"
    TriggerEditType => "trigger.edit"
    TriggerEntryType => "trigger.entry"
    ImprovementType => "improvement.report"
    TriggerReceiptType => "trigger.receipt"
    ProductType => "product"
    ProductCapabilityType => "product.capability"
    ProductPolicyBaselineType => "product.policy_baseline"
    ProductMutationType => "product-mutation"
    ProductTrashType => "product-trash"
    PlanningRoadmapType => "planning.roadmap"
    PlanningMilestoneType => "planning.milestone"
    PlanningWorkstreamType => "planning.workstream"
    WorkflowPackType => "workflow.pack"
    WorkflowEffectiveType => "workflow.effective"
    WorkflowFindingType => "workflow.finding"
    WorkflowValidationType => "workflow.validation"
    IntentSyncStatusType => "intent.sync.status"
    IntentSyncPlanType => "intent.sync.plan"
    IntentSyncConflictType => "intent.sync.conflict"
    IntentSyncResultType => "intent.sync.result"
    DictionaryTermType => "dictionary.term"
    DictionaryWriteType => "dictionary.write"
    DictionaryFindingType => "dictionary.finding"
    DictionaryAuditType => "dictionary.audit"
    DictionaryProblemType => "dictionary.problem"
    ToolSummaryType => "tool.summary"
    ToolDescriptionType => "tool.description"
    ToolResultType => "tool.result"
    DryReportType => "dry.report"
    DecisionReplayType => "decision.replay"
    WorkItemType => "work.item"
    WorkDiscussionType => "work.discussion"
    WorkActionsType => "work.actions"
    WorkProjectType => "work.project"
    WorkflowLedgerDiscoveryType => "workflow.ledger_discovery"
    WorkflowLedgerLinksType => "workflow.ledger_links"
    WorkflowLedgerCheckType => "workflow.ledger_check"
    WorkflowLedgerRepairPreviewType => "workflow.ledger_repair_preview"
    WorkflowLedgerRepairConfirmType => "workflow.ledger_repair_confirm"
    WorkflowLedgerRepairUndoType => "workflow.ledger_repair_undo"
    WorkflowLedgerPublicationPreviewType =>
      "workflow.ledger_publication_preview"
    WorkflowLedgerPublicationStatusType => "workflow.ledger_publication_status"
    WorkflowLedgerReportHandoffsType => "workflow.ledger_report_handoffs"
    WorkflowLedgerReportProgressType => "workflow.ledger_report_progress"
    WorkflowLedgerReportOutcomesType => "workflow.ledger_report_outcomes"
    WorkflowLedgerReportHistoryType => "workflow.ledger_report_history"
    WorkflowLedgerReportIndexType => "workflow.ledger_report_index"
    WorkflowLedgerArchiveCompletionType => "workflow.ledger_archive_completion"
    WorkflowLedgerArchiveHoldType => "workflow.ledger_archive_hold"
    WorkflowLedgerArchivePreviewType => "workflow.ledger_archive_preview"
    WorkflowLedgerArchiveSummaryType => "workflow.ledger_archive_summary"
    WorkflowLedgerArchiveCompactionType => "workflow.ledger_archive_compaction"
    WorkflowLedgerArchiveDetailType => "workflow.ledger_archive_detail"
    WorkflowLedgerArchiveRestorationType =>
      "workflow.ledger_archive_restoration"
    AttestationRecordType => "attestation.record"
    AttestationVerificationType => "attestation.verification"
    AttestationPublishType => "attestation.publish"
    ReleaseStatusType => "release.status"
    ReleaseChannelsType => "release.channels"
    ReleaseVersionType => "release.version"
    FlagRecordType => "flag.record"
    FlagEvaluationType => "flag.evaluation"
    FlagPublishType => "flag.publish"
    ErrorType => "error"
  }
}

///|
/// The record type with that key.
pub fn RecordType::of_key(key : String) -> RecordType? {
  record_types.iter().find_first(t => t.key() == key)
}

///|
/// The version that this command writes and reads for the record type.
pub fn RecordType::version(self : RecordType) -> RecordVersion {
  match self {
    FindingType
    | SummaryType
    | RuleType
    | ProfileType
    | TestType
    | SettingType
    | WebReadyType
    | TokenIssuedType
    | DesktopStartedType
    | DesktopInstalledType
    | ServerStatusType
    | ServerStoppedType
    | ProjectRemovedType
    | DoctorCheckType
    | DoctorSummaryType
    | DeliveryLiveRunType
    | DeliveryRunAuditType
    | TriggerEditType
    | TriggerEntryType
    | ImprovementType
    | TriggerReceiptType
    | ProductMutationType
    | ProductTrashType
    | PlanningRoadmapType
    | PlanningWorkstreamType
    | WorkflowPackType
    | WorkflowEffectiveType
    | WorkflowFindingType
    | WorkflowValidationType
    | IntentSyncStatusType
    | IntentSyncPlanType
    | IntentSyncConflictType
    | IntentSyncResultType
    | DictionaryTermType
    | DictionaryWriteType
    | DictionaryFindingType
    | DictionaryAuditType
    | DictionaryProblemType
    | ToolSummaryType
    | ToolDescriptionType
    | ToolResultType
    | DryReportType
    | DecisionReplayType
    | WorkItemType
    | WorkDiscussionType
    | WorkActionsType
    | WorkProjectType
    | WorkflowLedgerDiscoveryType
    | WorkflowLedgerLinksType
    | WorkflowLedgerCheckType
    | WorkflowLedgerRepairPreviewType
    | WorkflowLedgerRepairConfirmType
    | WorkflowLedgerRepairUndoType
    | WorkflowLedgerPublicationPreviewType
    | WorkflowLedgerPublicationStatusType
    | WorkflowLedgerReportHandoffsType
    | WorkflowLedgerReportProgressType
    | WorkflowLedgerReportOutcomesType
    | WorkflowLedgerReportHistoryType
    | WorkflowLedgerReportIndexType
    | WorkflowLedgerArchiveCompletionType
    | WorkflowLedgerArchiveHoldType
    | WorkflowLedgerArchivePreviewType
    | WorkflowLedgerArchiveSummaryType
    | WorkflowLedgerArchiveCompactionType
    | WorkflowLedgerArchiveDetailType
    | WorkflowLedgerArchiveRestorationType
    | AttestationRecordType
    | AttestationVerificationType
    | AttestationPublishType
    | ReleaseStatusType
    | ReleaseChannelsType
    | ReleaseVersionType
    | FlagRecordType
    | FlagEvaluationType
    | FlagPublishType
    | ErrorType => RecordVersion::initial()
    // Optional `counterparts` array added for mapped platform milestones.
    PlanningMilestoneType =>
      RecordVersion::RecordVersion("0.1.1") catch {
        _ => panic()
      }
    // Wrapper union encoding for FolderState and Position is a breaking change.
    ProjectType | WorkspaceType =>
      RecordVersion::RecordVersion("0.2.0") catch {
        _ => panic()
      }
    // Wrapper union encoding of the run, parked run and product unions, after
    // release v0.14.0 wrote the old forms on the line 0.1.
    DeliveryRunType
    | DeliveryParkedRunType
    | ProductType
    | ProductCapabilityType
    | ProductPolicyBaselineType =>
      RecordVersion::RecordVersion("0.2.0") catch {
        _ => panic()
      }
    // Wrapper union encoding for embedded source unions and SourceProblem.
    WorkspaceSourceType | WorkspaceSourceProblemType =>
      RecordVersion::RecordVersion("0.3.0") catch {
        _ => panic()
      }
  }
}

///|
pub fn Record::record_type(self : Record) -> RecordType {
  match self {
    Finding(_) => FindingType
    Summary(_) => SummaryType
    Rule(_) => RuleType
    Profile(_) => ProfileType
    Test(_) => TestType
    Setting(_) => SettingType
    WebReady(_) => WebReadyType
    TokenIssued(_) => TokenIssuedType
    DesktopStarted(_) => DesktopStartedType
    DesktopInstalled(_) => DesktopInstalledType
    ServerStatus(_) => ServerStatusType
    ServerStopped(_) => ServerStoppedType
    Project(_) => ProjectType
    ProjectRemoved(_) => ProjectRemovedType
    Workspace(_) => WorkspaceType
    WorkspaceSource(_) => WorkspaceSourceType
    WorkspaceSourceProblem(_) => WorkspaceSourceProblemType
    DoctorCheck(_) => DoctorCheckType
    DoctorSummary(_) => DoctorSummaryType
    DeliveryRun(_) => DeliveryRunType
    DeliveryParkedRun(_) => DeliveryParkedRunType
    DeliveryLiveRun(_) => DeliveryLiveRunType
    DeliveryRunAudit(_) => DeliveryRunAuditType
    TriggerEdit(_) => TriggerEditType
    TriggerEntry(_) => TriggerEntryType
    Improvement(_) => ImprovementType
    TriggerReceipt(_) => TriggerReceiptType
    Product(_) => ProductType
    ProductCapability(_) => ProductCapabilityType
    ProductPolicyBaseline(_) => ProductPolicyBaselineType
    ProductMutation(_) => ProductMutationType
    ProductTrash(_) => ProductTrashType
    PlanningRoadmap(_) => PlanningRoadmapType
    PlanningMilestone(_) => PlanningMilestoneType
    PlanningWorkstream(_) => PlanningWorkstreamType
    WorkflowPack(_) => WorkflowPackType
    WorkflowEffective(_) => WorkflowEffectiveType
    WorkflowFinding(_) => WorkflowFindingType
    WorkflowValidation(_) => WorkflowValidationType
    IntentSyncStatus(_) => IntentSyncStatusType
    IntentSyncPlan(_) => IntentSyncPlanType
    IntentSyncConflict(_) => IntentSyncConflictType
    IntentSyncResult(_) => IntentSyncResultType
    DictionaryTerm(_) => DictionaryTermType
    DictionaryWrite(_) => DictionaryWriteType
    DictionaryFinding(_) => DictionaryFindingType
    DictionaryAudit(_) => DictionaryAuditType
    DictionaryProblem(_) => DictionaryProblemType
    ToolSummary(_) => ToolSummaryType
    ToolDescription(_) => ToolDescriptionType
    ToolResult(_) => ToolResultType
    DryReport(_) => DryReportType
    DecisionReplay(_) => DecisionReplayType
    WorkItem(_) => WorkItemType
    WorkDiscussion(_) => WorkDiscussionType
    WorkActions(_) => WorkActionsType
    WorkProject(_) => WorkProjectType
    WorkflowLedgerDiscovery(_) => WorkflowLedgerDiscoveryType
    WorkflowLedgerLinks(_) => WorkflowLedgerLinksType
    WorkflowLedgerCheck(_) => WorkflowLedgerCheckType
    WorkflowLedgerRepairPreview(_) => WorkflowLedgerRepairPreviewType
    WorkflowLedgerRepairConfirm(_) => WorkflowLedgerRepairConfirmType
    WorkflowLedgerRepairUndo(_) => WorkflowLedgerRepairUndoType
    WorkflowLedgerPublicationPreview(_) => WorkflowLedgerPublicationPreviewType
    WorkflowLedgerPublicationStatus(_) => WorkflowLedgerPublicationStatusType
    WorkflowLedgerReportHandoffs(_) => WorkflowLedgerReportHandoffsType
    WorkflowLedgerReportProgress(_) => WorkflowLedgerReportProgressType
    WorkflowLedgerReportOutcomes(_) => WorkflowLedgerReportOutcomesType
    WorkflowLedgerReportHistory(_) => WorkflowLedgerReportHistoryType
    WorkflowLedgerReportIndex(_) => WorkflowLedgerReportIndexType
    WorkflowLedgerArchiveCompletion(_) => WorkflowLedgerArchiveCompletionType
    WorkflowLedgerArchiveHold(_) => WorkflowLedgerArchiveHoldType
    WorkflowLedgerArchivePreview(_) => WorkflowLedgerArchivePreviewType
    WorkflowLedgerArchiveSummary(_) => WorkflowLedgerArchiveSummaryType
    WorkflowLedgerArchiveCompaction(_) => WorkflowLedgerArchiveCompactionType
    WorkflowLedgerArchiveDetail(_) => WorkflowLedgerArchiveDetailType
    WorkflowLedgerArchiveRestoration(_) => WorkflowLedgerArchiveRestorationType
    AttestationRecord(_) => AttestationRecordType
    AttestationVerification(_) => AttestationVerificationType
    AttestationPublish(_) => AttestationPublishType
    ReleaseStatus(_) => ReleaseStatusType
    ReleaseChannels(_) => ReleaseChannelsType
    ReleaseVersion(_) => ReleaseVersionType
    FlagRecord(_) => FlagRecordType
    FlagEvaluation(_) => FlagEvaluationType
    FlagPublish(_) => FlagPublishType
    Error(_) => ErrorType
  }
}

///|
/// The document that the record names, when it names one: the subject of a
/// document finding.
pub fn Record::document(self : Record) -> (@okf.BundleLabel, @okf.BundlePath)? {
  match self {
    Finding({ subject: Document(label, path), .. }) => Some((label, path))
    _ => None
  }
}

///|
/// The top-level keys that the output reserves. No record type uses one.
pub let reserved_keys : ReadOnlyArray[String] = ["v", "seq", "ts", "run", "src"]

///|
/// One line of JSONL output: a record and the version of its type.
#derive(Eq, Debug)
struct Line {
  version : RecordVersion
  record : Record
}

///|
/// A line with the version that this command writes for the record type.
pub fn Line::Line(record : Record) -> Line {
  { version: record.record_type().version(), record, }
}

///|
pub fn Line::version(self : Line) -> RecordVersion {
  self.version
}

///|
pub fn Line::record(self : Line) -> Record {
  self.record
}

///|
pub extend Subject with Eq::{not_equal, equal}

///|
pub extend DoctorCheckStatus with Eq::{not_equal, equal}

///|
pub extend DoctorCheckStatus with @debug.Debug::{to_repr}

///|
pub extend DoctorCheckRecord with Eq::{not_equal, equal}

///|
pub extend DoctorCheckRecord with @debug.Debug::{to_repr}

///|
pub extend DoctorSummaryRecord with Eq::{not_equal, equal}

///|
pub extend DoctorSummaryRecord with @debug.Debug::{to_repr}

///|
pub extend TokenIssuedRecord with Eq::{not_equal, equal}

///|
pub extend TokenIssuedRecord with @debug.Debug::{to_repr}

///|
pub extend Subject with @debug.Debug::{to_repr}

///|
pub extend FindingRecord with Eq::{not_equal, equal}

///|
pub extend FindingRecord with @debug.Debug::{to_repr}

///|
pub extend SummaryRecord with Eq::{not_equal, equal}

///|
pub extend SummaryRecord with @debug.Debug::{to_repr}

///|
pub extend RuleRecord with Eq::{not_equal, equal}

///|
pub extend RuleRecord with @debug.Debug::{to_repr}

///|
pub extend ProfileRecord with Eq::{not_equal, equal}

///|
pub extend ProfileRecord with @debug.Debug::{to_repr}

///|
pub extend ExpectedFinding with Eq::{not_equal, equal}

///|
pub extend ExpectedFinding with @debug.Debug::{to_repr}

///|
pub extend TestRecord with Eq::{not_equal, equal}

///|
pub extend TestRecord with @debug.Debug::{to_repr}

///|
pub extend SettingRecord with Eq::{not_equal, equal}

///|
pub extend SettingRecord with @debug.Debug::{to_repr}

///|
pub extend WebReadyRecord with Eq::{not_equal, equal}

///|
pub extend WebReadyRecord with @debug.Debug::{to_repr}

///|
pub extend DesktopStartedRecord with Eq::{not_equal, equal}

///|
pub extend DesktopStartedRecord with @debug.Debug::{to_repr}

///|
pub extend DesktopInstalledRecord with Eq::{not_equal, equal}

///|
pub extend DesktopInstalledRecord with @debug.Debug::{to_repr}

///|
pub extend ServerStatusRecord with Eq::{not_equal, equal}

///|
pub extend ServerStatusRecord with @debug.Debug::{to_repr}

///|
pub extend ServerStoppedRecord with Eq::{not_equal, equal}

///|
pub extend ServerStoppedRecord with @debug.Debug::{to_repr}

///|
pub extend ProjectRecord with Eq::{not_equal, equal}

///|
pub extend ProjectRecord with @debug.Debug::{to_repr}

///|
pub extend ProjectRemovedRecord with Eq::{not_equal, equal}

///|
pub extend ProjectRemovedRecord with @debug.Debug::{to_repr}

///|
pub extend WorkspaceRecord with Eq::{not_equal, equal}

///|
pub extend WorkspaceRecord with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSourceRecord with Eq::{not_equal, equal}

///|
pub extend WorkspaceSourceRecord with @debug.Debug::{to_repr}

///|
pub extend WorkspaceSourceProblemRecord with Eq::{not_equal, equal}

///|
pub extend WorkspaceSourceProblemRecord with @debug.Debug::{to_repr}

///|
pub extend DeliveryParkedRunRecord with Eq::{not_equal, equal}

///|
pub extend DeliveryParkedRunRecord with @debug.Debug::{to_repr}

///|
pub extend DeliveryLiveRunRecord with Eq::{not_equal, equal}

///|
pub extend DeliveryLiveRunRecord with @debug.Debug::{to_repr}

///|
pub extend DeliveryRunAuditRecord with Eq::{not_equal, equal}

///|
pub extend DeliveryRunAuditRecord with @debug.Debug::{to_repr}

///|
pub extend DeliveryRunRecord with Eq::{not_equal, equal}

///|
pub extend DeliveryRunRecord with @debug.Debug::{to_repr}

///|
pub extend ErrorRecord with Eq::{not_equal, equal}

///|

///|
pub extend ProductRecordKind with Eq::{not_equal, equal}

///|
pub extend ProductRecordKind with @debug.Debug::{to_repr}

///|
pub extend ProductRecordKind with ToJson::{to_json}

///|
pub extend ProductRecordKind with @json.FromJson::{from_json}

///|
pub extend ProductRecordError with Eq::{not_equal, equal}

///|
pub extend ProductRecordError with @debug.Debug::{to_repr}

///|
pub extend ProductComponentSummary with Eq::{not_equal, equal}

///|
pub extend ProductComponentSummary with @debug.Debug::{to_repr}

///|
pub extend ProductRecord with Eq::{not_equal, equal}

///|
pub extend ProductRecord with @debug.Debug::{to_repr}

///|
pub extend ProductCapabilityRecord with Eq::{not_equal, equal}

///|
pub extend ProductCapabilityRecord with @debug.Debug::{to_repr}

///|
pub extend ProductPolicyBaselineRecord with Eq::{not_equal, equal}

///|
pub extend ProductPolicyBaselineRecord with @debug.Debug::{to_repr}

///|
pub extend DictionaryTermRecord with Eq::{not_equal, equal}

///|
pub extend DictionaryTermRecord with @debug.Debug::{to_repr}

///|
pub extend DictionaryWriteRecord with Eq::{not_equal, equal}

///|
pub extend DictionaryWriteRecord with @debug.Debug::{to_repr}

///|
pub extend DictionaryFindingRecord with Eq::{not_equal, equal}

///|
pub extend DictionaryFindingRecord with @debug.Debug::{to_repr}

///|
pub extend DictionaryAuditRecord with Eq::{not_equal, equal}

///|
pub extend DictionaryAuditRecord with @debug.Debug::{to_repr}

///|
pub extend DictionaryProblemRecord with Eq::{not_equal, equal}

///|
pub extend DictionaryProblemRecord with @debug.Debug::{to_repr}

///|
pub extend WorkflowPackShape with Eq::{not_equal, equal}

///|
pub extend WorkflowPackShape with @debug.Debug::{to_repr}

///|
pub extend WorkflowPackRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowPackRecord with @debug.Debug::{to_repr}

///|
pub extend WorkflowEffectiveRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowEffectiveRecord with @debug.Debug::{to_repr}

///|
pub extend WorkflowFindingRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowFindingRecord with @debug.Debug::{to_repr}

///|
pub extend WorkflowValidationRecord with Eq::{not_equal, equal}

///|
pub extend WorkflowValidationRecord with @debug.Debug::{to_repr}

///|
pub extend IntentSyncStatusRecord with Eq::{not_equal, equal}

///|
pub extend IntentSyncStatusRecord with @debug.Debug::{to_repr}

///|
pub extend IntentSyncPlanRecord with Eq::{not_equal, equal}

///|
pub extend IntentSyncPlanRecord with @debug.Debug::{to_repr}

///|
pub extend IntentSyncConflictRecord with Eq::{not_equal, equal}

///|
pub extend IntentSyncConflictRecord with @debug.Debug::{to_repr}

///|
pub extend IntentSyncResultRecord with Eq::{not_equal, equal}

///|
pub extend IntentSyncResultRecord with @debug.Debug::{to_repr}

///|
pub extend ErrorRecord with @debug.Debug::{to_repr}

///|
pub extend Record with Eq::{not_equal, equal}

///|
pub extend Record with @debug.Debug::{to_repr}

///|
pub extend RecordType with Eq::{not_equal, equal}

///|
pub extend RecordType with @debug.Debug::{to_repr}

///|
pub extend Line with Eq::{not_equal, equal}

///|
pub extend Line with @debug.Debug::{to_repr}

///|
pub extend CountError with Eq::{not_equal, equal}

///|
pub extend CountError with @debug.Debug::{to_repr}

///|
pub extend Count with Eq::{not_equal, equal}

///|
pub extend Count with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Count with @debug.Debug::{to_repr}

///|
pub extend ProductMutationAction with Eq::{not_equal, equal}

///|
pub extend ProductMutationAction with @debug.Debug::{to_repr}

///|
pub extend ProductMutationRecord with Eq::{not_equal, equal}

///|
pub extend ProductMutationRecord with @debug.Debug::{to_repr}

///|
pub extend ProductTrashRecord with Eq::{not_equal, equal}

///|
pub extend ProductTrashRecord with @debug.Debug::{to_repr}

///|
pub extend PlanningRecord with Eq::{not_equal, equal}

///|
pub extend PlanningRecord with @debug.Debug::{to_repr}

///|
/// JSONL payload for a GitHub Discussion, including optional local work.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DiscussionRecord {
  id : @app.WorkItemRef?
  discussion : @app.DiscussionSnapshot
  observed_at : @app.UnixMillis
  promotion : @app.PromotionView?
  delivery : @app.DeliveryView?
}

///|
/// A preview or a confirmed snapshot of a failed GitHub Actions attempt.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ActionsRecord {
  id : @app.WorkItemRef?
  actions : @app.ActionSnapshot
  observed_at : @app.UnixMillis
  promotion : @app.PromotionView?
  delivery : @app.DeliveryView?
}
