///|
/// Lines of `name    description`, with the descriptions lined up and at
/// least four spaces between the columns.
fn table(rows : Array[(String, String)]) -> Array[String] {
  let width = rows.fold(init=7, (w, row) => {
    let n = row.0.length()
    if n > w {
      n
    } else {
      w
    }
  })
  rows.map(row => {
    let pad = " ".repeat(width + 4 - row.0.length())
    "  \{row.0}\{pad}\{row.1}"
  })
}

///|
/// The help text: the nouns and the single commands.
pub fn usage() -> String {
  let rows = @contracts.nouns
    .iter()
    .map(n => (n.path_text(), n.description()))
    .collect()
  for command in @contracts.commands {
    if command.noun() is None {
      rows.push((command.path_text(), command.description()))
    }
  }
  (["Usage: mission-control <command>", "", "Commands:"] + table(rows)).join(
    "\n",
  )
}

///|
/// The help text of one noun: its commands.
pub fn noun_usage(noun : @contracts.Noun) -> String {
  let path = noun.path_text()
  let rows = noun.commands().map(c => (c.path_text(), c.description()))
  ([
    "Usage: mission-control \{path} <command>",
    "",
    noun.description(),
    "",
    "Commands:",
  ] +
  table(rows)).join("\n")
}

///|
/// The options of a command, for its usage text.
fn options_of(
  command : @contracts.Command,
) -> (String, Array[(String, String)]) {
  let format = (
    "--format text|jsonl", "Write text (the default) or JSONL records",
  )
  let validate = [
    (
      "--select KEY=VALUE", "Keep the documents that match (type, status, tag, bundle or a field)",
    ),
    (
      "--related[=DEPTH]", "Add the documents linked to the targets (depth 1 by default)",
    ),
    (
      "--direction both|out|in", "The link direction of --related (both by default)",
    ),
    ("--stdin", "Read targets from standard input: JSONL records or paths"),
    ("--use NAME|PATH", "Turn on a built-in profile or a rule pack"),
    ("--severity RULE=LEVEL", "Set the severity of a rule: error, warn or info"),
    ("--skip RULE", "Turn off an overridable rule"),
    ("--strict", "Fail for warnings too"),
    format,
  ]
  let instance = (
    "--instance NAME", "Use this instance, not the one of MISSION_CONTROL_INSTANCE",
  )
  let root = (
    "--root FOLDER", "The workspace root (the working directory by default)",
  )
  let port = ("--port PORT", "Start the server on this port (0 is a free port)")
  let verbose = (
    "--verbose", "Also write the steps of the log to standard error",
  )
  match command {
    Kb(Validate) => ("[TARGET...]", validate)
    Kb(Rules(List)) => ("[TARGET...]", validate)
    Kb(Rules(Show)) => ("RULE [TARGET...]", validate)
    Kb(Rules(Check)) | Kb(Rules(Test)) => ("[PACK...]", [format])
    Kb(Profiles(Show)) => ("NAME", [format])
    Kb(Profiles(List)) | Config(Show) => ("", [format])
    Config(Claude) => ("", [instance])
    Project(Add) =>
      (
        "FOLDER",
        [
          ("--title TITLE", "Set the display title of the project"),
          ("--caption TEXT", "Set a short description of the project"),
          instance,
          format,
        ],
      )
    Project(Remove) => ("PROJECT", [instance, format])
    Project(List) => ("", [instance, format])
    Project(Show) => ("[PROJECT]", [instance, format])
    Workspace(List) => ("[PROJECT]", [instance, format])
    Workspace(Show) => ("[WORKSPACE]", [instance, format])
    Workspace(Sources) => ("[WORKSPACE]", [instance, format])
    Workspace(Add) => ("PROJECT PATH", [instance, format])
    Workspace(Forget) => ("PROJECT/WORKSPACE", [instance, format])
    Workspace(Create) =>
      (
        "PATH --branch BRANCH",
        [
          ("--branch BRANCH", "Branch name for the new Git worktree"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          ("--from REF", "Starting commit or branch when creating a new branch"),
          instance,
          format,
        ],
      )
    Workspace(Rename) => ("BRANCH [WORKSPACE]", [instance, format])
    Workspace(Reset) =>
      (
        "[WORKSPACE]",
        [
          ("--to REF", "Target commit or branch to reset to (default HEAD)"),
          ("--hard", "Discard uncommitted changes before resetting"),
          instance,
          format,
        ],
      )
    Workspace(Delete) =>
      (
        "WORKSPACE",
        [
          ("--force", "Force removal even with uncommitted changes"),
          instance,
          format,
        ],
      )
    Improve =>
      (
        "OPERATION [PROJECT]",
        [
          ("--request ID", "Use a unique request ID for each write"),
          ("--preview ID", "Confirm the exact impact preview"),
          ("--target TYPE:ID", "Use run, work or product"),
          ("--runs IDS", "Select comma-separated run IDs"),
          ("--rule YAML", "Supply a complete replacement rule"),
          ("--start MS", "Start in Unix milliseconds"),
          ("--end MS", "End in Unix milliseconds"),
          instance,
          format,
        ],
      )
    Trigger(List) | Approval(List) | Action(List) =>
      (
        "[PROJECT]",
        [("--run RUN_ID", "Select a single live run"), instance, format],
      )
    Trigger(Save) =>
      (
        "[PROJECT]",
        [
          ("--draft JSON", "Use the exact draft from the preview"),
          ("--review HEX", "Confirm the reviewed file change"),
          ("--issued MS", "Use the issue time from the preview"),
          ("--mutation HEX", "Identify this save and any retry"),
          instance,
          format,
        ],
      )
    Trigger(Preview) =>
      (
        "[KEY] [PROJECT]",
        [
          ("--draft JSON", "Review a file edit without a run or key"),
          ("--run RUN_ID", "Select one live run"),
          ("--revision SHA256", "Use the saved rule revision"),
          instance,
          format,
        ],
      )
    Trigger(Evaluate) =>
      (
        "KEY [PROJECT]",
        [
          ("--run RUN_ID", "Select a live run"),
          ("--revision SHA256", "Use the pinned revision"),
          ("--dry-run", "Explain the match without scheduling work"),
          ("--sample JSON", "Use a sample with --dry-run"),
          instance,
          format,
        ],
      )
    Trigger(History) =>
      (
        "[PROJECT]",
        [
          ("--run RUN_ID", "Filter by run"),
          ("--rule KEY", "Filter by qualified trigger key"),
          instance,
          format,
        ],
      )
    Trigger(Show) =>
      (
        "KEY [PROJECT]",
        [("--run RUN_ID", "Select a single live run"), instance, format],
      )
    Action(Show) =>
      (
        "REQUEST [PROJECT]",
        [("--run RUN_ID", "Select a single live run"), instance, format],
      )
    Trigger(Adopt | Pause | Resume | Grant | Revoke)
    | Approval(Approve | Reject)
    | Action(Respond) => {
      let flags = [
        ("--run RUN_ID", "Select the reviewed run"),
        (
          "--revision SHA256", "Use the reviewed rule revision including sha256:",
        ),
        (
          "--mutation HEX", "Use a unique 64-digit lowercase hexadecimal ID. Reuse it only for a retry.",
        ),
      ]
      match command {
        Trigger(Adopt) => {
          flags.push(("--review HEX", "Confirm the adoption preview"))
          flags.push(("--issued MS", "Use the issue time from the preview"))
        }
        Trigger(Grant) =>
          flags.push(("--expires MS", "Set expiry in Unix milliseconds"))
        Trigger(Revoke) =>
          flags.push(("--grant HEX", "Revoke this grant reference"))
        Action(Respond) => {
          flags.push(("--request REQUEST", "Select the pending item"))
          flags.push(("--answer TEXT", "Answer this item once"))
        }
        Approval(_) => {
          flags.push(("--request REQUEST", "Select the pending approval"))
          flags.push(("--review HEX", "Confirm the reviewed payload"))
        }
        _ => ()
      }
      ("KEY [PROJECT]", [..flags, instance, format])
    }
    Run(List) => ("[PROJECT]", [instance, format])
    Run(Start) =>
      (
        "[PROJECT] --workflow NAME --stage ID",
        [
          ("--workflow NAME", "Workflow pack to bind and pin by digest"),
          ("--stage ID", "Initial stage identifier"),
          ("--step ID", "Optional initial step identifier"),
          (
            "--level LEVEL", "Run hierarchy level: campaign, wave, change, or sub-workflow",
          ),
          ("--id RUN_ID", "Explicit live run identifier (generated if omitted)"),
          ("--branch NAME", "Bind to a Git branch"),
          ("--change NAME", "Bind to an OpenSpec change"),
          ("--work-item REF", "Bind to an issue or work item reference"),
          ("--product REF", "Bind to a product reference"),
          ("--parent RUN_ID", "Parent live run identifier"),
          (
            "--parent-stage ID", "Stage in the parent workflow declaring this sub-workflow",
          ),
          (
            "--default-model PROVIDER/ID", "Default model for this run policy layer",
          ),
          (
            "--allow-model MATCHER", "Allow matcher for this run policy layer (repeatable)",
          ),
          (
            "--exclude-model MATCHER", "Exclude matcher for this run policy layer (repeatable)",
          ),
          ("--policy-yaml YAML", "Inline YAML PolicyLayer for this run"),
          instance,
          format,
        ],
      )
    Run(Advance) =>
      (
        "RUN_ID [PROJECT]",
        [
          ("--stage ID", "Target stage identifier for a stage transition"),
          ("--step ID", "Optional step identifier in the target stage"),
          ("--gate-satisfied ID", "Gate satisfied for a gated stage transition"),
          (
            "--default-model PROVIDER/ID", "Narrow default model in the run policy layer",
          ),
          (
            "--allow-model MATCHER", "Narrow allow matcher in the run policy layer (repeatable)",
          ),
          (
            "--exclude-model MATCHER", "Add exclude matcher to the run policy layer (repeatable)",
          ),
          ("--policy-yaml YAML", "Narrowing YAML PolicyLayer update"),
          ("--resolve-block ID", "Blocked action item identifier to resolve"),
          ("--resolution TEXT", "Explanation for resolving the blocked item"),
          ("--complete", "Mark the live run as completed"),
          ("--cancel", "Mark the live run as cancelled"),
          ("--reason TEXT", "Optional reason when cancelling"),
          (
            "--expected-version N", "Optimistic concurrency check against stream version",
          ),
          instance,
          format,
        ],
      )
    Run(RecordStep) =>
      (
        "RUN_ID [PROJECT] --stage ID --step ID",
        [
          ("--stage ID", "Stage identifier of the executed step"),
          ("--step ID", "Step identifier within the stage"),
          ("--actor REF", "Optional actor or role reference"),
          (
            "--available-model PROVIDER/ID", "Candidate available model (repeatable)",
          ),
          ("--outcome OUTCOME", "Step outcome: succeeded, failed, or cancelled"),
          ("--detail TEXT", "Optional human-readable detail note"),
          (
            "--expected-version N", "Optimistic concurrency check against stream version",
          ),
          instance,
          format,
        ],
      )
    Run(Show) => ("RUN_ID [PROJECT]", [instance, format])
    Run(Audit) => ("RUN_ID [PROJECT]", [instance, format])
    Product(List) =>
      (
        "[PROJECT]",
        [
          (
            "--include-archived", "Include archived products, suites, and components",
          ),
          (
            "--include-baseline", "Include the workspace baseline policy summary",
          ),
          instance,
          format,
        ],
      )
    Product(Create) =>
      (
        "[PROJECT] --kind KIND --title TITLE",
        [
          ("--kind KIND", "Resource kind: product, suite, or component"),
          ("--title TITLE", "Display title"),
          ("--bundle DIR", "Target OKF bundle directory (default kb/<slug>)"),
          ("--path PATH", "Document path inside bundle (default /product.md)"),
          (
            "--no-bootstrap", "Do not scaffold index.md when target bundle does not exist",
          ),
          ("--description TEXT", "Short description"),
          ("--version VER", "Version label"),
          (
            "--versioning-strategy STRAT", "Versioning strategy (semver, calver, date, or custom)",
          ),
          (
            "--lifecycle STAGE", "Lifecycle stage (experimental, active, deprecated, or custom)",
          ),
          ("--owner OWNER", "Owning team or person"),
          ("--charter TEXT", "Inline charter preamble text"),
          ("--charter-path PATH", "Linked charter document path"),
          ("--attr KEY=VALUE", "Custom frontmatter attribute (repeatable)"),
          instance,
          format,
        ],
      )
    Product(Update) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          ("--title TITLE", "Update display title"),
          ("--description TEXT", "Update description"),
          ("--version VER", "Update version label"),
          ("--versioning-strategy STRAT", "Update versioning strategy"),
          ("--lifecycle STAGE", "Update lifecycle stage"),
          ("--owner OWNER", "Update owner"),
          ("--charter TEXT", "Update inline charter preamble"),
          ("--charter-path PATH", "Switch to linked charter document"),
          ("--attr KEY=VALUE", "Upsert custom attribute (repeatable)"),
          ("--remove-attr KEY", "Remove custom attribute (repeatable)"),
          instance,
          format,
        ],
      )
    Product(Archive) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          ("--note TEXT", "Optional archive note"),
          (
            "--children MODE", "Active children policy: refuse (default), cascade, or detach",
          ),
          instance,
          format,
        ],
      )
    Product(Restore) =>
      (
        "[PROJECT] (--bundle BUNDLE --path PATH | --trash-id ID)",
        [
          ("--bundle BUNDLE", "Archived resource bundle label"),
          ("--path PATH", "Archived resource document path"),
          ("--trash-id ID", "Recycle bin entry ULID to restore"),
          instance,
          format,
        ],
      )
    Product(Bin) =>
      (
        "[PROJECT] --bundle BUNDLE --path PATH",
        [
          ("--bundle BUNDLE", "Target bundle label"),
          ("--path PATH", "Target document path inside bundle"),
          (
            "--children MODE", "Active children policy: refuse (default), cascade, or detach",
          ),
          instance,
          format,
        ],
      )
    Product(Trash) => ("[PROJECT]", [instance, format])
    Product(Purge) =>
      (
        "[PROJECT] (--trash-id ID | --all) --yes",
        [
          ("--trash-id ID", "Permanently delete one recycle bin entry"),
          ("--all", "Permanently delete every recycle bin entry"),
          ("--yes", "Required confirmation for permanent deletion"),
          instance,
          format,
        ],
      )
    Planning(List) =>
      (
        "[PROJECT] [--roadmap PATH] [--type NAME] [--scope private|published]",
        [
          (
            "--roadmap PATH", "Show only this roadmap and its milestones, such as kb/plans:/q1.md",
          ),
          (
            "--type NAME", "Show only documents of this type: roadmap, milestone, workstream or a declared type",
          ),
          (
            "--scope SCOPE", "Ledger scope that gives the work: private (default) or published",
          ),
          instance,
          format,
        ],
      )
    Planning(Map) =>
      (
        "MILESTONE ADDRESS... [--project PROJECT] [--expected-fingerprint TEXT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          (
            "--expected-fingerprint TEXT", "Write the previewed change when the document fingerprint matches",
          ),
          instance,
        ],
      )
    Planning(Unmap) =>
      (
        "MILESTONE ADDRESS... [--project PROJECT] [--expected-fingerprint TEXT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          (
            "--expected-fingerprint TEXT", "Write the previewed change when the document fingerprint matches",
          ),
          instance,
        ],
      )
    Planning(CreateGitHub) =>
      (
        "MILESTONE --repo OWNER/NAME [OPTIONS]",
        [
          ("--repo OWNER/NAME", "GitHub repository"),
          ("--title TEXT", "Title to publish"),
          ("--description TEXT", "Description to publish (empty to omit)"),
          ("--due YYYY-MM-DD", "Due date (empty to omit)"),
          ("--confirm REFERENCE", "Create the reviewed GitHub milestone once"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
        ],
      )
    Planning(Counterparts) =>
      (
        "[PROJECT] [--from PLACE]",
        [
          (
            "--from PLACE", "Platform place to read, such as <owner>/<name> for GitHub",
          ),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
        ],
      )
    Workflow(List) => ("[PROJECT]", [instance, format])
    Workflow(Show) => ("NAME [PROJECT]", [instance, format])
    Workflow(Validate) => ("[PROJECT]", [instance, format])
    Workflow(Effective) =>
      (
        "[PROJECT]",
        [
          ("--preset NAME", "Inspect the effective workflow for this preset"),
          instance,
          format,
        ],
      )
    Intent(Status) =>
      (
        "[ITEM]",
        [
          (
            "--workspace WORKSPACE", "Inspect this workspace (defaults to current folder)",
          ),
          (
            "--check", "Exit with 1 when any linked item is drifted, missing, or unavailable",
          ),
          instance,
          format,
        ],
      )
    Intent(Adopt) =>
      (
        "FRAMEWORK_PATH --bundle BUNDLE",
        [
          (
            "--bundle BUNDLE", "Product knowledge bundle path for the adopted intent document",
          ),
          (
            "--framework NAME", "Framework adapter identifier (openspec or superpowers)",
          ),
          (
            "--workspace WORKSPACE", "Product workspace (defaults to current folder)",
          ),
          (
            "--source-workspace WORKSPACE", "Component workspace containing FRAMEWORK_PATH",
          ),
          ("--intent-id ID", "Explicit product intent identifier override"),
          (
            "--dry-run", "Show planned files and fingerprints without writing to disk",
          ),
          instance,
          format,
        ],
      )
    Intent(Materialize) =>
      (
        "PRODUCT_INTENT --framework NAME --slug SLUG",
        [
          (
            "--framework NAME", "Target framework adapter (openspec or superpowers)",
          ),
          (
            "--slug SLUG", "Kebab-case slug for the materialized framework artifact",
          ),
          (
            "--workspace WORKSPACE", "Product workspace (defaults to current folder)",
          ),
          (
            "--target-workspace WORKSPACE", "Target component workspace for the framework files",
          ),
          ("--capability PATH", "Capability path for OpenSpec spec files"),
          (
            "--date YYYY-MM-DD", "Valid calendar date prefix for Superpowers spec/plan files",
          ),
          ("--dry-run", "Show planned framework files without writing to disk"),
          instance,
          format,
        ],
      )
    Intent(Reconcile) =>
      (
        "PRODUCT_INTENT",
        [
          (
            "--workspace WORKSPACE", "Product workspace (defaults to current folder)",
          ),
          (
            "--resolve CHOICE", "Resolve conflicts with keep-product or keep-framework",
          ),
          ("--approve", "Apply the reviewed reconcile draft (requires digests)"),
          (
            "--draft-digest DIGEST", "Reviewed canonical draft digest for --approve",
          ),
          (
            "--expected-product-digest DIGEST", "Reviewed product exact-byte digest for --approve",
          ),
          (
            "--expected-framework-digest DIGEST", "Reviewed framework exact-byte digest for --approve",
          ),
          (
            "--check", "Exit with 1 when unresolved conflicts exist in the draft",
          ),
          instance,
          format,
        ],
      )
    Work(verb) => {
      let args = match verb {
        Plan =>
          return (
            "[URL|ITEM]",
            [
              ("--workspace WORKSPACE", "Registered project workspace"),
              instance,
            ],
          )
        Inspect => "URL"
        Track => "URL --expect REFERENCE"
        ProjectInspect | ProjectList => "ITEM"
        ProjectLink => "ITEM --expect REFERENCE"
        List => ""
        Show => "ITEM"
        Promote =>
          "ITEM --bundle PATH --slug SLUG --producer REF --rationale TEXT [--title TITLE] [--apply --plan-digest SHA]"
        Materialize =>
          "ITEM --revision N --slug SLUG --capability PATH --require-check CHECK"
      }
      (
        args,
        [
          ("--workspace WORKSPACE", "Registered project workspace"),
          instance,
          format,
        ],
      )
    }
    Ledger(Discover) =>
      (
        "DISCOVERY_ID [PROJECT] --title TITLE --producer REF --source REF --rationale TEXT",
        [
          ("--title TITLE", "Human-readable discovery title"),
          ("--producer REF", "Producer recording the discovery"),
          ("--source REF", "Source note, document path, or URI"),
          ("--rationale TEXT", "Approved rationale for the discovery"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Revise) =>
      (
        "DISCOVERY_ID [PROJECT] --source REF --producer REF --rationale TEXT",
        [
          ("--source REF", "Source document path or URI for this revision"),
          (
            "--source-digest DIGEST", "Explicit exact-byte digest (fnv1a64:<hex>:<bytes> or sha256:<hex>; optional when reading from workspace)",
          ),
          ("--intent-uri URI", "Portable mc-intent URI override"),
          ("--status STATUS", "Revision status: draft or ready"),
          ("--producer REF", "Producer recording the revision"),
          ("--rationale TEXT", "Approved rationale for this revision"),
          (
            "--workspace WORKSPACE", "Workspace containing --source (defaults to default workspace)",
          ),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Defer) | Ledger(Withdraw) =>
      (
        "DISCOVERY_ID [PROJECT] --producer REF --rationale TEXT",
        [
          ("--producer REF", "Producer recording this disposition"),
          ("--rationale TEXT", "Approved rationale for this disposition"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Handoff) =>
      (
        "DISCOVERY_ID [PROJECT] --revision N --producer REF --rationale TEXT",
        [
          ("--revision N", "Current Ready revision number offered for delivery"),
          (
            "--expected-source-digest DIGEST", "Expected exact-byte digest of the source document (fnv1a64:<hex>:<bytes> or sha256:<hex>)",
          ),
          ("--evidence REF", "Supporting gate evidence reference (repeatable)"),
          ("--producer REF", "Producer recording the intent handoff"),
          ("--rationale TEXT", "Approved rationale for this handoff"),
          (
            "--workspace WORKSPACE", "Workspace to verify live source and workflow gate",
          ),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Show) =>
      (
        "DISCOVERY_ID [PROJECT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(List) => ("[PROJECT]", [instance, format])
    Ledger(Effort) =>
      (
        "EFFORT_ID [PROJECT] --effort-kind KIND --title TITLE --producer REF --rationale TEXT",
        [
          (
            "--effort-kind KIND", "Effort group kind: epic, sprint, spree, campaign, workstream, or the label or IRI of a kind that the project declares",
          ),
          ("--title TITLE", "Human-readable effort title"),
          ("--producer REF", "Producer registering the effort"),
          ("--source REF", "Source authority (defaults to mission-control)"),
          ("--source-revision REV", "Source revision tag (defaults to local)"),
          ("--rationale TEXT", "Rationale for registering this effort"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Link) =>
      (
        "LINK_ID [PROJECT] --from ENTITY --to ENTITY --relation REL --producer REF --rationale TEXT",
        [
          (
            "--from ENTITY", "Source entity (effort:<kind>:<id>, discovery:<id>@r<n>, work:<key>, run:<id>, pr:<forge>/<owner>/<repo>#<n>, release:<forge>/<owner>/<repo>@<tag>, artifact:<src>:<ref>)",
          ),
          ("--from-project URN", "Explicit project URN override for --from"),
          ("--to ENTITY", "Target entity, as for --from, or milestone:<id>"),
          ("--to-project URN", "Explicit project URN override for --to"),
          (
            "--relation REL", "Relation: contributes-to, delivers-revision, executes-for, produces-artifact, feedback-from, or corrects",
          ),
          ("--producer REF", "Producer recording the link"),
          ("--source REF", "Source authority (defaults to mission-control)"),
          ("--source-revision REV", "Source revision tag (defaults to local)"),
          ("--rationale TEXT", "Rationale for adding this link"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Unlink) =>
      (
        "LINK_ID [PROJECT] --producer REF --rationale TEXT",
        [
          ("--producer REF", "Producer removing the link"),
          ("--source REF", "Source authority (defaults to mission-control)"),
          ("--source-revision REV", "Source revision tag (defaults to local)"),
          ("--rationale TEXT", "Rationale for removing this link"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Observe) =>
      (
        "[PROJECT] --observation pr|run|release|outcome|feedback ... --producer REF --rationale TEXT",
        [
          (
            "--observation KIND", "Observation kind: pr, run, release, outcome, or feedback",
          ),
          ("--pr ENTITY", "Pull request entity (for --observation pr)"),
          (
            "--release ENTITY", "Release entity (for --observation release or feedback)",
          ),
          (
            "--delivered ENTITY", "Delivered discovery revision (for --observation release)",
          ),
          (
            "--subject ENTITY", "Subject entity, such as milestone:<id> (for --observation outcome)",
          ),
          (
            "--subject-project URN", "Explicit project URN override for the observed subject",
          ),
          ("--run RUN_ID", "Live run ID (for --observation run)"),
          (
            "--state STATE", "Observed PR state (open|merged|closed-unmerged) or run state",
          ),
          (
            "--status STATUS", "Goal outcome status: unknown, achieved, partially-achieved, or not-achieved",
          ),
          ("--authoritative", "Mark PR observation as authoritative (default)"),
          ("--claim", "Mark PR observation as a non-authoritative claim"),
          (
            "--origin-discovery ID", "Origin discovery ID (for --observation feedback)",
          ),
          (
            "--origin-revision N", "Origin revision number (for --observation feedback)",
          ),
          (
            "--followup-discovery ID", "Follow-up discovery ID (for --observation feedback)",
          ),
          ("--summary TEXT", "Outcome or feedback summary"),
          ("--producer REF", "Producer recording the observation"),
          ("--source REF", "Source authority (defaults to mission-control)"),
          ("--source-revision REV", "Source revision tag (defaults to local)"),
          ("--rationale TEXT", "Rationale for recording this observation"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Correct) =>
      (
        "FACT_ID [PROJECT] --resolution superseded|retracted|disputed --producer REF --rationale TEXT",
        [
          (
            "--resolution MODE", "Correction resolution: superseded, retracted, or disputed",
          ),
          (
            "--authoritative-fact FACT_ID", "Authoritative fact ID when --resolution disputed",
          ),
          ("--producer REF", "Producer recording the correction"),
          ("--source REF", "Source authority (defaults to mission-control)"),
          ("--source-revision REV", "Source revision tag (defaults to local)"),
          ("--rationale TEXT", "Rationale for this correction"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Links) =>
      (
        "[PROJECT] [--effort EFFORT_ID]",
        [
          ("--effort EFFORT_ID", "Filter effort summary to one effort ID"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Check) =>
      (
        "[PROJECT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Repair(Preview)) =>
      (
        "[PROJECT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          (
            "--workspace WS", "Workspace whose local shared ledger branch to consult",
          ),
          (
            "--choice TARGET=ACTION", "Per-record repair choice (e.g. g_links.jsonl:12=set-aside or g_links.jsonl:12=keep:13)",
          ),
          (
            "--producer REF", "Person or actor recorded in markers (default: user)",
          ),
          ("--reason TEXT", "Default rationale recorded in set-aside markers"),
          instance,
          format,
        ],
      )
    Ledger(Repair(Confirm)) =>
      (
        "[PROJECT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          (
            "--digest SHA256", "Required confirmation digest from `ledger repair preview`",
          ),
          (
            "--workspace WS", "Workspace whose local shared ledger branch to consult",
          ),
          (
            "--choice TARGET=ACTION", "Same per-record choices passed to `ledger repair preview`",
          ),
          (
            "--producer REF", "Person or actor recorded in repair plan and markers",
          ),
          ("--reason TEXT", "Default rationale recorded in set-aside markers"),
          instance,
          format,
        ],
      )
    Ledger(Repair(Undo)) =>
      (
        "REPAIR_ID [PROJECT]",
        [
          ("--project PROJECT", "Target project (defaults to current folder)"),
          ("--producer REF", "Person or actor recorded in the undo record"),
          instance,
          format,
        ],
      )
    Ledger(Publish(Preview)) =>
      (
        "[PROJECT] [--scope all|links] [--discovery ID]... [--fact ID]...",
        [
          ("--scope SCOPE", "Selection scope: all (default) or links"),
          ("--discovery ID", "Select one discovery stream (repeatable)"),
          ("--fact ID", "Select one specific local fact ID (repeatable)"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Publish(Confirm)) =>
      (
        "[PROJECT] --digest SHA256 [--branch NAME] [--queue-only]",
        [
          (
            "--digest SHA256", "Exact confirmation digest returned by ledger publish preview",
          ),
          (
            "--branch NAME", "Configured dedicated journal branch (defaults to workflow-ledger)",
          ),
          (
            "--queue-only", "Queue batches locally in the journal ref without pushing to origin",
          ),
          ("--attempts N", "Maximum remote sync attempts from 1 to 16"),
          ("--scope SCOPE", "Selection scope matching preview: all or links"),
          ("--discovery ID", "Discovery ID matching preview (repeatable)"),
          ("--fact ID", "Fact ID matching preview (repeatable)"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Publish(Sync)) =>
      (
        "[PROJECT] [--attempts N]",
        [
          ("--attempts N", "Maximum remote sync attempts from 1 to 16"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Publish(Status)) =>
      (
        "[PROJECT]",
        [
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Report(Handoffs)) =>
      (
        "[PROJECT] [--scope private|published] [--discovery ID]",
        [
          ("--scope SCOPE", "Report scope: private (default) or published"),
          ("--discovery ID", "Filter handoffs and backlog to one discovery"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Report(Progress)) =>
      (
        "[PROJECT] [--scope private|published] [--effort ID]",
        [
          ("--scope SCOPE", "Report scope: private (default) or published"),
          ("--effort ID", "Filter progress rollup to one effort"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Report(Outcomes)) =>
      (
        "[PROJECT] [--scope private|published] [--release REF] [--effort ID]",
        [
          ("--scope SCOPE", "Report scope: private (default) or published"),
          ("--release REF", "Filter release outcomes by substring match"),
          ("--effort ID", "Filter effort outcomes to one effort"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Report(History)) =>
      (
        "[PROJECT] [--scope private|published] [--discovery ID] [--effort ID]",
        [
          ("--scope SCOPE", "Report scope: private (default) or published"),
          ("--discovery ID", "Filter discoveries and timeline to one discovery"),
          ("--effort ID", "Filter efforts to one effort"),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Report(RebuildIndex)) =>
      (
        "[PROJECT] [--scope private|published]",
        [
          (
            "--scope SCOPE", "Index partition to rebuild: private (default) or published",
          ),
          ("--workspace WS", "Target workspace for journal configuration"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Complete)) =>
      (
        "[PROJECT] (--discovery ID | --effort ID) --disposition DISP --producer REF --rationale TEXT",
        [
          ("--discovery ID", "Discovery to mark completed"),
          ("--effort ID", "Effort to mark completed"),
          (
            "--disposition DISP", "Completion disposition: delivered, withdrawn, deferred, cancelled, or superseded",
          ),
          ("--producer REF", "Producer recording the completion"),
          ("--rationale TEXT", "Reason for recording completion"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Hold)) =>
      (
        "place|release HOLD_ID (--discovery ID | --effort ID) --producer REF --rationale TEXT",
        [
          ("--action ACTION", "Hold action: place or release"),
          ("--hold-id ID", "Stable retention hold identifier"),
          ("--discovery ID", "Discovery subject for the hold"),
          ("--effort ID", "Effort subject for the hold"),
          ("--producer REF", "Producer placing or releasing the hold"),
          ("--rationale TEXT", "Reason for placing or releasing the hold"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Preview)) =>
      (
        "[PROJECT] [--scope private|published] [--detail-class CLASS] [--discovery ID | --effort ID]",
        [
          ("--scope SCOPE", "Retention scope: private (default) or published"),
          (
            "--detail-class CLASS", "Detail class: summary-only (default), local-attempt-detail, or local-detail-mirror",
          ),
          ("--discovery ID", "Preview one discovery only"),
          ("--effort ID", "Preview one effort only"),
          ("--workspace WS", "Target workspace for retention policy config"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Confirm)) =>
      (
        "[PROJECT] (--discovery ID | --effort ID) --expected-digest SHA256 [--retain-snapshot]",
        [
          ("--discovery ID", "Discovery to seal into an immutable summary"),
          ("--effort ID", "Effort to seal into an immutable summary"),
          (
            "--expected-digest SHA256", "Preview digest returned by `ledger archive preview`",
          ),
          (
            "--retain-snapshot", "Write a verified retained archive snapshot outside the local eviction set",
          ),
          ("--scope SCOPE", "Retention scope: private (default) or published"),
          ("--workspace WS", "Target workspace for retention policy config"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Compact)) =>
      (
        "ARCHIVE_ID --expected-digest SHA256 [--detail-class local-attempt-detail|local-detail-mirror]",
        [
          ("--archive-id ID", "Sealed archive ID to compact"),
          (
            "--expected-digest SHA256", "Preview digest returned by `ledger archive preview`",
          ),
          (
            "--detail-class CLASS", "Recoverable local detail class: local-attempt-detail (default) or local-detail-mirror",
          ),
          ("--scope SCOPE", "Retention scope: private (default) or published"),
          ("--workspace WS", "Target workspace for retention policy config"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Show)) =>
      (
        "[ARCHIVE_ID] [--discovery ID | --effort ID] [--include-attempts]",
        [
          ("--archive-id ID", "Inspect one sealed archive by ID"),
          ("--discovery ID", "Inspect sealed archive for one discovery"),
          ("--effort ID", "Inspect sealed archive for one effort"),
          (
            "--include-attempts", "Inspect granular execution attempts (or explicit DetailUnavailable after compaction)",
          ),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Ledger(Archive(Restore)) =>
      (
        "ARCHIVE_ID [PROJECT]",
        [
          ("--archive-id ID", "Sealed archive ID whose local detail to restore"),
          ("--workspace WS", "Target workspace for Git journal verification"),
          ("--project PROJECT", "Target project (defaults to current folder)"),
          instance,
          format,
        ],
      )
    Dictionary(Show) =>
      (
        "[TERM]",
        [
          ("--intrinsic", "Also show the terms of the intrinsic vocabulary"),
          root,
          format,
        ],
      )
    Dictionary(Add) =>
      (
        "LABEL --definition TEXT",
        [
          ("--definition TEXT", "The definition of the concept, in English"),
          ("--alt LABEL", "A non-preferred label (use the option for each one)"),
          (
            "--file PATH", "The Turtle file in .mission-control/dictionary (local.ttl by default)",
          ),
          ("--iri IRI", "The IRI of the concept, not one from the label"),
          root,
          format,
        ],
      )
    Dictionary(Alias) => ("TERM LABEL", [root, format])
    Dictionary(Deprecate) =>
      (
        "TERM",
        [
          ("--replaced-by OTHER", "The term to use in place of this term"),
          root,
          format,
        ],
      )
    Dictionary(Audit) => ("PATH...", [root, format])
    Dictionary(Format) =>
      (
        "[FILE...]",
        [
          (
            "--check", "Write no file, and exit with 1 when a file is not canonical",
          ),
          root,
          format,
        ],
      )
    Web =>
      (
        "[FOLDER]",
        [
          instance,
          port,
          ("--no-open", "Print the link and do not open the browser"),
          format,
        ],
      )
    Token =>
      (
        "",
        [
          instance,
          ("--no-copy", "Do not copy the access code to the clipboard"),
          format,
        ],
      )
    Desktop(Open) => ("[FOLDER]", [instance, format])
    Desktop(Install) =>
      (
        "",
        [
          ("--instance NAME", "Install the app for this instance only"),
          (
            "--channel NAME", "Install from this channel (stable, insiders, dev)",
          ),
          ("--version X.Y.Z", "Install this version, not the newest one"),
          (
            "--from FOLDER", "Use the files of a release in this folder, and no network",
          ),
          verbose,
          format,
        ],
      )
    Desktop(Update) =>
      (
        "",
        [
          ("--instance NAME", "Update the app of this instance only"),
          ("--channel NAME", "Update from this channel (stable, insiders, dev)"),
          verbose,
          format,
        ],
      )
    Status => ("", [("--instance NAME", "Show this instance only"), format])
    Stop => ("", [instance, format])
    Serve => ("", [instance, port, format])
    Mcp =>
      (
        "",
        [
          instance,
          ("--workspace WORKSPACE", "Default workspace ID or folder path"),
          ("--read-only", "Expose only ReadOnly tools (default)"),
          ("--allow-writes", "Permit WorkspaceMutation tools"),
          (
            "--progressive", "Expose 3 compact discovery tools (mc_tool_search, mc_tool_describe, mc_tool_call)",
          ),
          (
            "--hosted-token-env VAR", "Read hosted turn-scoped tool token from environment variable VAR",
          ),
          (
            "--server-url URL", "Loopback Mission Control server URL for hosted token mode",
          ),
        ],
      )
    Dry =>
      (
        "",
        [
          (
            "--permit-native PATH SHA256 INPUT-SHA256", "Trust one installed native provider for this exact input",
          ),
          (
            "--permit-wasm PATH SHA256 INPUT-SHA256", "Use one bounded WebAssembly provider for this exact input",
          ),
          format,
        ],
      )
    Setup =>
      (
        "[FOLDER | repository options]",
        [
          ("FOLDER", "Register a folder immediately and resume the checklist"),
          (
            "--status", "Show setup progress, direct links and current Products without registering a folder",
          ),
          (
            "--starter NAME", "Review a new local Git repository without sample work",
          ),
          ("--demo NAME", "Review a separate Orbit Calendar demo"),
          ("--existing PATH", "Review a local checkout before registration"),
          ("--project ID", "Review a registered project by URN"),
          ("--workspace ID", "Select a workspace by URN with --project"),
          ("--demo-copy", "Try Orbit separately with --existing or --project"),
          ("--no-product", "Skip adding a product"),
          (
            "--no-knowledge", "Skip knowledge files except the index a new product needs",
          ),
          ("--workflow", "Include OpenSpec and a local review workflow"),
          ("--reset-demo ID", "Review a fresh demo and keep the old files"),
          ("--exit-demo ID", "Review leaving a demo without deleting it"),
          ("--interactive", "Ask for confirmation after review"),
          ("--confirm DIGEST", "Apply only the matching review"),
          instance,
        ],
      )
    Decision(Evaluate) =>
      (
        "(--workspace REF [--item SLUG] | --stdin [--policy PATH])",
        [
          (
            "--workspace REF", "Evaluate a workspace via the running server (never reads stdin)",
          ),
          (
            "--item SLUG", "Restrict workspace evaluation to one intent item slug",
          ),
          ("--stdin", "Evaluate canonical Rego decision input JSON from stdin"),
          ("--policy PATH", "Custom Rego v1 policy file for --stdin evaluation"),
          instance,
          format,
        ],
      )
    Decision(Replay) =>
      (
        "[--policy PATH]",
        [
          ("--policy PATH", "Replay against a custom Rego v1 policy file"),
          format,
        ],
      )
    Attest(_) =>
      (
        "[OPTIONS]",
        [
          ("--project PROJECT", "Target registered project identifier"),
          instance,
          format,
        ],
      )
    Release(_) =>
      (
        "[OPTIONS]",
        [
          ("--project PROJECT", "Target registered project identifier"),
          instance,
          format,
        ],
      )
    Flag(_) =>
      (
        "[OPTIONS]",
        [
          ("--project PROJECT", "Target registered project identifier"),
          instance,
          format,
        ],
      )
    Doctor =>
      (
        "",
        [
          ("--fix", "Run safe automatic repairs for broken repository setup"),
          (
            "--force", "Overwrite locally edited managed files during --fix (requires --fix)",
          ),
          format,
        ],
      )
    Agent(Providers) =>
      (
        "",
        [
          (
            "--workspace WORKSPACE", "Resolve advisory provider preferences for this workspace",
          ),
          instance,
          format,
        ],
      )
    Agent(Actions) =>
      (
        "",
        [
          ("--workspace WORKSPACE", "Resolve actions for this workspace"),
          instance,
          format,
        ],
      )
    Agent(Start) =>
      (
        "PROMPT",
        [
          ("--provider NAME", "Use this CLI agent provider (claude or codex)"),
          (
            "--workspace WORKSPACE", "Workspace ID or folder path (defaults to current folder)",
          ),
          (
            "--mutation-policy MODE", "Mutation policy: read-only (default), isolated-worktree, or workspace-write",
          ),
          ("--model NAME", "Override the provider model for this session"),
          (
            "--action ACTION", "Authoring action (general, author-document, author-data-dictionary, author-rego-rule, resolve-findings, assist-form)",
          ),
          (
            "--target TARGET", "Target path, prefixed target (doc:, dict:, rule:, part:, resource:), or JSON target",
          ),
          instance,
          format,
        ],
      )
    Agent(Send) => ("SESSION_ID PROMPT", [instance, format])
    Agent(Sessions) =>
      (
        "",
        [
          ("--workspace WORKSPACE", "Filter sessions to this workspace"),
          instance,
          format,
        ],
      )
    Agent(Show) => ("SESSION_ID", [instance, format])
    Agent(Cancel) => ("SESSION_ID", [instance, format])
    Agent(Apply) =>
      (
        "SESSION_ID TURN_ID PROPOSAL_ID",
        [
          (
            "--expected-fingerprint FP", "Require the target file to match this pre-turn raw-byte fingerprint",
          ),
          instance,
          format,
        ],
      )
    Tool(List) =>
      (
        "",
        [
          ("--tag TAG", "Filter tools by tag"),
          ("--namespace NAME", "Filter tools by namespace"),
          (
            "--allow-writes", "Include WorkspaceMutation tools (default lists ReadOnly tools only)",
          ),
          instance,
          format,
        ],
      )
    Tool(Describe) =>
      (
        "TOOL_ID",
        [
          ("--schema FORMAT", "Schema format: json (default) or ts"),
          instance,
          format,
        ],
      )
    Tool(Call) =>
      (
        "TOOL_ID",
        [
          ("--json-arg JSON", "Tool arguments as a JSON object string"),
          ("--stdin", "Read tool arguments JSON object from standard input"),
          (
            "--workspace WORKSPACE", "Workspace ID, name, or folder path (defaults to current folder)",
          ),
          (
            "--allow-writes", "Permit invoking WorkspaceMutation tools (default is ReadOnly)",
          ),
          instance,
          format,
        ],
      )
    Campaign(Briefing) =>
      (
        "[PATH]",
        [
          (
            "--path DIR", "Path to hunt-bundle.v1 campaign root (defaults to cwd)",
          ),
          (
            "--format FORMAT", "Briefing format: slack-json (default), json, or markdown",
          ),
        ],
      )
    Help | Version => ("", [])
  }
}

///|
/// The help text of one command: its arguments and options.
pub fn command_usage(command : @contracts.Command) -> String {
  let (arguments, options) = options_of(command)
  let line = ["Usage: mission-control", command.path_text(), arguments]
    .filter(p => p.length() > 0)
    .join(" ")
  let lines = [line, "", command.description()]
  if command == Improve {
    lines.push("")
    lines.push("Operations (brackets mark optional inputs)")
    lines.append(
      table(
        @app.improvement_verbs()
        .iter()
        .map(v => {
          let inputs = v
            .fields()
            .iter()
            .map(s => {
              if s.has_suffix("?") {
                "[--" + s[:s.length() - 1].to_owned() + "]"
              } else {
                "--" + s
              }
            })
            .collect()
          if v.writes() {
            inputs.push("--request")
          }
          (v.name(), v.label() + "  " + inputs.join(" "))
        })
        .collect(),
      ),
    )
  }
  if options.length() > 0 {
    lines.push("")
    lines.push("Options:")
    lines.append(table(options))
  }
  lines.join("\n")
}
