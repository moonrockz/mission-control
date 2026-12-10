// The built-in workflow packs (PACK-5). Each one is YAML text of the pack
// format, so a team can copy it. The kinds are concepts of the project data
// dictionary.

///|
/// The text of the built-in pack `openspec-sdlc-v1`.
pub let openspec_sdlc_v1_text : String =
  #|workflow: openspec-sdlc-v1
  #|title: OpenSpec SDLC v1
  #|description: Explore, propose, implement and verify a change with OpenSpec.
  #|score-floor: { value: 85, overridable: true }
  #|initial: explore
  #|stages:
  #|  - id: explore
  #|    label: Explore
  #|    produces:
  #|      - kind: proposal
  #|  - id: propose
  #|    label: Propose
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: design
  #|      - kind: requirements-specification
  #|      - kind: task-list
  #|  - id: security
  #|    label: Security Gate
  #|    enabled: false
  #|    overridable: true
  #|    requires:
  #|      - kind: proposal
  #|      - kind: design
  #|    produces:
  #|      - kind: security-sign-off
  #|        by: team:security
  #|  - id: implement
  #|    label: Implement
  #|    requires:
  #|      - kind: requirements-specification
  #|      - kind: task-list
  #|    produces:
  #|      - kind: code
  #|      - kind: test
  #|  - id: verify
  #|    label: Verify Gate
  #|    requires:
  #|      - kind: code
  #|      - kind: test
  #|    produces:
  #|      - kind: check-result
  #|      - kind: review-verdict
  #|  - id: archived
  #|    label: Archived
  #|transitions:
  #|  - { from: explore, to: propose }
  #|  - { from: propose, to: security }
  #|  - { from: security, to: implement }
  #|  - { from: implement, to: verify }
  #|  - { from: verify, to: archived }
  #|tests:
  #|  - name: a proposal is ready and its design is not
  #|    stage: propose
  #|    facts:
  #|      - kind: proposal
  #|    not-tracked: [task-list]
  #|    expect:
  #|      requires:
  #|        proposal: present
  #|      produces:
  #|        design: missing
  #|        requirements-specification: missing
  #|        task-list: not-tracked
  #|  - name: no source states the code
  #|    stage: implement
  #|    facts:
  #|      - kind: requirements-specification
  #|      - kind: task-list
  #|        stale: true
  #|    not-tracked: [code, test]
  #|    expect:
  #|      requires:
  #|        requirements-specification: present
  #|        task-list: stale
  #|      produces:
  #|        code: not-tracked
  #|        test: not-tracked
  #|

///|
/// The text of the built-in pack `regulated-bpmn-v1`.
pub let regulated_bpmn_v1_text : String =
  #|workflow: regulated-bpmn-v1
  #|title: Regulated BPMN v1
  #|description: The OpenSpec stages with a security stage and an owner approval.
  #|score-floor: { value: 85, overridable: true }
  #|initial: explore
  #|stages:
  #|  - id: explore
  #|    label: Explore
  #|    produces:
  #|      - kind: proposal
  #|  - id: propose
  #|    label: Propose
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: design
  #|      - kind: requirements-specification
  #|      - kind: task-list
  #|  - id: security
  #|    label: Security Gate
  #|    overridable: true
  #|    requires:
  #|      - kind: proposal
  #|      - kind: design
  #|    produces:
  #|      - kind: security-sign-off
  #|        by: team:security
  #|  - id: implement
  #|    label: Implement
  #|    requires:
  #|      - kind: requirements-specification
  #|      - kind: task-list
  #|      - kind: design
  #|    produces:
  #|      - kind: code
  #|      - kind: test
  #|  - id: verify
  #|    label: Verify Gate
  #|    requires:
  #|      - kind: code
  #|      - kind: test
  #|    produces:
  #|      - kind: check-result
  #|      - kind: review-verdict
  #|      - kind: owner-approval
  #|  - id: archived
  #|    label: Archived
  #|transitions:
  #|  - { from: explore, to: propose }
  #|  - { from: propose, to: security }
  #|  - { from: security, to: implement }
  #|  - { from: implement, to: verify }
  #|  - { from: verify, to: archived }
  #|tests:
  #|  - name: the security team signs off
  #|    stage: security
  #|    facts:
  #|      - kind: proposal
  #|      - kind: design
  #|      - kind: security-sign-off
  #|        by: team:security
  #|    expect:
  #|      requires:
  #|        proposal: present
  #|        design: present
  #|      produces:
  #|        security-sign-off: present
  #|  - name: a sign-off of a different party does not count
  #|    stage: security
  #|    facts:
  #|      - kind: security-sign-off
  #|        by: human:alex
  #|    not-tracked: [security-sign-off]
  #|    expect:
  #|      produces:
  #|        security-sign-off: missing
  #|

///|
/// The text of the built-in pack `lightweight-rfc-v1`.
pub let lightweight_rfc_v1_text : String =
  #|workflow: lightweight-rfc-v1
  #|title: Lightweight RFC v1
  #|description: A proposal and a task list, with no design and no requirements specification.
  #|score-floor: { value: 85, overridable: true }
  #|initial: explore
  #|stages:
  #|  - id: explore
  #|    label: Explore
  #|    produces:
  #|      - kind: proposal
  #|  - id: propose
  #|    label: Propose
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: task-list
  #|  - id: security
  #|    label: Security Gate
  #|    enabled: false
  #|    overridable: true
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: security-sign-off
  #|        by: team:security
  #|  - id: implement
  #|    label: Implement
  #|    requires:
  #|      - kind: task-list
  #|    produces:
  #|      - kind: code
  #|      - kind: test
  #|  - id: verify
  #|    label: Verify Gate
  #|    requires:
  #|      - kind: code
  #|    produces:
  #|      - kind: review-verdict
  #|  - id: archived
  #|    label: Archived
  #|transitions:
  #|  - { from: explore, to: propose }
  #|  - { from: propose, to: security }
  #|  - { from: security, to: implement }
  #|  - { from: implement, to: verify }
  #|  - { from: verify, to: archived }
  #|tests:
  #|  - name: a proposal is ready and the task list is not
  #|    stage: propose
  #|    facts:
  #|      - kind: proposal
  #|    expect:
  #|      requires:
  #|        proposal: present
  #|      produces:
  #|        task-list: missing
  #|

///|
/// The text of the built-in pack `lid-v1`, for Linked-Intent Development
/// (https://github.com/jszmajda/lid). Each of the six phases of LID is a
/// stage that stops for a review. The data dictionary maps the HLD and the
/// LLD of LID to the kind `design`, and the edge audit to `review-verdict`.
pub let lid_v1_text : String =
  #|workflow: lid-v1
  #|title: Linked-Intent Development v1
  #|description: The six phases of Linked-Intent Development, each with a review stop.
  #|initial: high-level-design
  #|stages:
  #|  - id: high-level-design
  #|    label: HLD check
  #|    produces:
  #|      - kind: design
  #|      - kind: review-verdict
  #|  - id: low-level-design
  #|    label: LLD check or draft
  #|    requires:
  #|      - kind: design
  #|    produces:
  #|      - kind: design
  #|      - kind: review-verdict
  #|  - id: ears-specs
  #|    label: EARS specifications
  #|    requires:
  #|      - kind: design
  #|    produces:
  #|      - kind: requirements-specification
  #|      - kind: review-verdict
  #|  - id: edge-audit
  #|    label: Intent-narrowing edge audit
  #|    requires:
  #|      - kind: requirements-specification
  #|    produces:
  #|      - kind: review-verdict
  #|  - id: tests-first
  #|    label: Tests first
  #|    requires:
  #|      - kind: requirements-specification
  #|      - kind: review-verdict
  #|    produces:
  #|      - kind: test
  #|      - kind: review-verdict
  #|  - id: code
  #|    label: Code
  #|    requires:
  #|      - kind: test
  #|    produces:
  #|      - kind: code
  #|      - kind: review-verdict
  #|  - id: done
  #|    label: Done
  #|transitions:
  #|  - { from: high-level-design, to: low-level-design }
  #|  - { from: low-level-design, to: ears-specs }
  #|  - { from: ears-specs, to: edge-audit }
  #|  - { from: edge-audit, to: tests-first }
  #|  - { from: tests-first, to: code }
  #|  - { from: code, to: done }
  #|tests:
  #|  - name: the specifications wait for their review
  #|    stage: ears-specs
  #|    facts:
  #|      - kind: design
  #|      - kind: requirements-specification
  #|    expect:
  #|      requires:
  #|        design: present
  #|      produces:
  #|        requirements-specification: present
  #|        review-verdict: missing
  #|  - name: the edge audit is a review verdict
  #|    stage: edge-audit
  #|    facts:
  #|      - kind: requirements-specification
  #|      - kind: review-verdict
  #|    expect:
  #|      requires:
  #|        requirements-specification: present
  #|      produces:
  #|        review-verdict: present
  #|

///|
/// The texts of the built-in packs, in the order of `builtin_definitions`.
pub fn builtin_pack_texts() -> ReadOnlyArray[String] {
  [
    openspec_sdlc_v1_text, regulated_bpmn_v1_text, lightweight_rfc_v1_text, lid_v1_text,
  ]
}

///|
/// The name of the workflow that the merge uses when no layer selects one, and
/// when the selected workflow cannot be used: `openspec-sdlc-v1`.
pub fn default_workflow_name() -> WorkflowName {
  { text: "openspec-sdlc-v1", }
}

///|
/// A definition with one stage, for the case that the text of the default
/// pack does not parse. A test checks that each built-in text parses, so the
/// merge does not use this value.
fn last_resort_definition() -> Definition {
  let explore : StageId = { text: "explore", }
  {
    name: default_workflow_name(),
    title: "OpenSpec SDLC v1",
    description: None,
    score_floor: { value: ScoreFloor::default(), overridable: true, },
    initial: explore,
    stages: [
      {
        id: explore,
        label: "Explore",
        enabled: true,
        overridable: false,
        requires: [],
        produces: [],
      },
    ],
    transitions: [],
    tests: [],
  }
}

///|
/// The built-in definitions, parsed one time.
let parsed_builtin_definitions : ReadOnlyArray[Definition] = {
  let out : Array[Definition] = []
  for text in builtin_pack_texts() {
    let parsed : WorkflowPack? = Some(WorkflowPack::parse(text)) catch {
      _ => None
    }
    if parsed is Some(Defines(definition)) {
      out.push(definition)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The built-in workflows: `openspec-sdlc-v1`, `regulated-bpmn-v1`,
/// `lightweight-rfc-v1` and `lid-v1`.
pub fn builtin_definitions() -> ReadOnlyArray[Definition] {
  parsed_builtin_definitions
}

///|
/// The built-in workflow with this name.
pub fn builtin_definition(name : WorkflowName) -> Definition? {
  parsed_builtin_definitions.iter().find_first(d => d.name == name)
}

///|
/// The definition of `default_workflow_name()`.
fn default_definition() -> Definition {
  match builtin_definition(default_workflow_name()) {
    Some(definition) => definition
    None => last_resort_definition()
  }
}
