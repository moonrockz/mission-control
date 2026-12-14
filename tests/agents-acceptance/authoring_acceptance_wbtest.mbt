///|
priv struct AuthoringWorld {
  mut last_budget_exceeded : Bool
  mut last_scope_error : String?
  mut last_outcome : @server_core.AuthoringVerificationOutcome?
}

///|
fn AuthoringWorld::AuthoringWorld() -> AuthoringWorld {
  { last_budget_exceeded: false, last_scope_error: None, last_outcome: None, }
}

///|
fn default_openspec_plan() -> @packs.RulePlan {
  let dict_prof = @server_core.DictionaryProfile(findings=[], audited_paths=[])
  let openspec = @openspec.OpenSpecProfile()
  let policy = @server_core.build_server_policy_layer(
    @packs.KbSettings::empty(),
    openspec~,
    dictionary=dict_prof,
  )
  @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    policy,
    [],
  )
}

///|
impl @moonspec.World for AuthoringWorld with fn configure(self, setup) {
  setup.when1(
    "context packing runs for an oversized Unicode target over budget {int}",
    (budget : Int32) => {
      let ws_id = "urn:mc:ws:acc-00000001"
      let big_content = "é".repeat(budget)
      self.last_budget_exceeded = try {
        let rel = @server_core.AuthoringRelPath("docs/a.md", @server_core.Linux)
        let input = @server_core.AuthoringContextInput(
          action=AuthorDocument,
          target=DocumentPath(workspace_id=ws_id, path="docs/a.md"),
          target_rel_path=rel,
          prompt="Rewrite",
          required_content=big_content,
          optional_sections=[],
          budget_bytes=budget,
          include_proposal_schema=false,
        )
        ignore(@server_core.pack_authoring_context(input))
        false
      } catch {
        @server_core.ContextBudgetExceeded(..) => true
        _ => false
      }
    },
  )
  setup.when2("an {string} action checks a proposal targeting {string}", (
    action_id : String,
    proposed_path : String,
  ) => {
    guard @server_core.AuthoringAction::parse(action_id) is Some(action) else {
      self.last_scope_error = Some("unknown action")
      return
    }
    let authorized_raw = match action {
      AuthorRegoRule => "rules/check.rego"
      AuthorDataDictionary => ".mission-control/dictionary/local.ttl"
      _ => "openspec/specs/auth/spec.md"
    }
    let authorized = @server_core.AuthoringRelPath(
      authorized_raw,
      @server_core.Linux,
    )
    self.last_scope_error = try {
      ignore(
        @server_core.check_proposal_in_action_scope(
          action,
          authorized,
          proposed_path,
          @server_core.Linux,
        ),
      )
      None
    } catch {
      err => Some(err.message())
    }
  })
  setup.when0(
    "ResolveFindings verifies an EARS fix on a two-requirement OpenSpec document",
    () => {
      let ws = @app.WorkspaceId("urn:mc:ws:acc-00000002") catch {
        _ => abort("valid ws id")
      }
      let before_doc =
        #|# Auth Spec
        #|
        #|## Purpose
        #|
        #|Authentication rules.
        #|
        #|## Requirements
        #|
        #|### Requirement: Session Login
        #|Users can log in cleanly.
        #|
        #|#### Scenario: Happy login
        #|- **WHEN** a user submits valid credentials
        #|- **THEN** the system creates a session
        #|
        #|### Requirement: Session Logout
        #|WHEN a user requests logout, the Auth service SHALL revoke the session token.
        #|
        #|#### Scenario: Happy logout
        #|- **WHEN** a user requests logout
        #|- **THEN** the session token is revoked
        #|
      let after_doc =
        #|# Auth Spec
        #|
        #|## Purpose
        #|
        #|Authentication rules.
        #|
        #|## Requirements
        #|
        #|### Requirement: Session Login
        #|WHEN a user submits valid credentials, the Auth service SHALL create a session.
        #|
        #|#### Scenario: Happy login
        #|- **WHEN** a user submits valid credentials
        #|- **THEN** the system creates a session
        #|
        #|### Requirement: Session Logout
        #|WHEN a user requests logout, the Auth service SHALL revoke the session token.
        #|
        #|#### Scenario: Happy logout
        #|- **WHEN** a user requests logout
        #|- **THEN** the session token is revoked
        #|
      let plan = default_openspec_plan()
      let bundle = @server_core.OverlayBundleSnapshot(
        root_rel="openspec",
        label="openspec",
        files=[("openspec/specs/auth/spec.md", before_doc)],
        plan~,
      )
      self.last_outcome = Some(
        @server_core.verify_document_overlay(
          workspace=ws,
          target_rel_path="openspec/specs/auth/spec.md",
          proposed_content=after_doc,
          root_plan=plan,
          bundles=[bundle],
        ),
      )
    },
  )
  setup.when0(
    "AuthorDataDictionary verifies a Turtle file with a SHACL shape",
    () => {
      let ws = @app.WorkspaceId("urn:mc:ws:acc-00000003") catch {
        _ => abort("valid ws id")
      }
      let ttl =
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|@prefix sh: <http://www.w3.org/ns/shacl#> .
        #|@prefix ex: <https://example.org/dict#> .
        #|
        #|ex:Account a skos:Concept ;
        #|  skos:prefLabel "Account"@en ;
        #|  skos:definition "A customer billing account."@en .
        #|
        #|ex:AccountShape a sh:NodeShape ;
        #|  sh:targetClass skos:Concept ;
        #|  sh:property [ sh:path skos:notation ; sh:minCount 1 ] .
        #|
      self.last_outcome = Some(
        @server_core.verify_data_dictionary_overlay(
          target_rel_path=".mission-control/dictionary/local.ttl",
          proposed_content=ttl,
          intent={ workspace: ws, items: [], specs: [], diagnostics: [], },
        ),
      )
    },
  )
  setup.when0(
    "AuthorRegoRule verifies a valid Rego policy without companion tests",
    () => {
      let rego =
        #|package okf.custom
        #|
        #|# METADATA
        #|# scope: rule
        #|# description: Require summary
        #|# custom:
        #|#   okf:
        #|#     rule: custom-summary
        #|#     severity: warn
        #|deny contains msg if {
        #|  not input.document.title
        #|  msg := {"path": "doc.md", "message": "missing title"}
        #|}
        #|
      self.last_outcome = Some(
        @server_core.verify_rego_rule_overlay(
          Read(
            path="rules/custom.rego",
            is_rego=true,
            raw_text=rego,
            admission_refusal=None,
            fixtures=[],
            companion_rego_test=Absent,
          ),
        ),
      )
    },
  )
  setup.then0("context packing fails with ContextBudgetExceeded", () => {
    @expect.expect(self.last_budget_exceeded).to_be_true()
  })
  setup.then0("the scope check refuses the proposal", () => {
    @expect.expect(self.last_scope_error is Some(_)).to_be_true()
  })
  setup.then0("the proposal is Eligible with a positive ScoreDelta", () => {
    guard self.last_outcome is Some(o) else { fail("expected outcome") }
    @expect.expect(o.admission).to_equal(
      @app.ProposalAdmissionStateDto::Eligible,
    )
    guard o.report.score_delta is Some(sd) else { fail("expected score_delta") }
    @expect.expect(sd.resolved_findings > 0).to_be_true()
  })
  setup.then1("the verification report includes check {string}", (
    check_id : String,
  ) => {
    guard self.last_outcome is Some(o) else { fail("expected outcome") }
    @expect.expect(o.report.checks.iter().any(c => c.id == check_id)).to_be_true()
  })
}

///|
let agent_authoring_feature : String =
  #|Feature: AI Agent Authoring Actions and Domain Verification
  #|
  #|  Scenario: Oversized Unicode target fails deterministically with ContextBudgetExceeded
  #|    When context packing runs for an oversized Unicode target over budget 64
  #|    Then context packing fails with ContextBudgetExceeded
  #|
  #|  Scenario: Out-of-scope proposal from AuthorRegoRule is refused
  #|    When an "author-rego-rule" action checks a proposal targeting "openspec/specs/auth/spec.md"
  #|    Then the scope check refuses the proposal
  #|
  #|  Scenario: ResolveFindings admits an EARS improvement with positive ScoreDelta
  #|    When ResolveFindings verifies an EARS fix on a two-requirement OpenSpec document
  #|    Then the proposal is Eligible with a positive ScoreDelta
  #|
  #|  Scenario: AuthorDataDictionary reports honest SHACL non-evaluation
  #|    When AuthorDataDictionary verifies a Turtle file with a SHACL shape
  #|    Then the verification report includes check "rdf.shacl_conformance_not_evaluated"
  #|
  #|  Scenario: AuthorRegoRule distinguishes NoTests from verified pass
  #|    When AuthorRegoRule verifies a valid Rego policy without companion tests
  #|    Then the verification report includes check "rego.tests.no_tests"
  #|

///|
test "acceptance: AI agent authoring actions and domain verification" {
  let options = @moonspec.RunOptions([
    @moonspec.FeatureSource::Text(
      "features/agent-authoring.feature", agent_authoring_feature,
    ),
  ])
  @moonspec.run_or_fail_sync(() => AuthoringWorld(), options)
}
