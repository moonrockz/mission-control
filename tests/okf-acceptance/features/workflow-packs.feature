Feature: Workflow packs
  A workflow pack is a YAML file that defines a delivery workflow as data: the
  stages, the transitions and, for each stage, a contract of the artifact kinds
  that the stage requires and produces. The library merges packs from three
  layers and gives each kind of a contract a status from artifact facts.

  The running example is the pack `team-delivery`: the stage `propose`
  requires `proposal` and produces `design` and `task-list`, and the stage
  `done` follows it.

  # Workflow pack parsing

  Scenario: A legacy workflow has no triggers
    When the running example is parsed
    Then the definition has no effective triggers

  Scenario: A budget review selects entry into Off plan
    When the workflow pack is parsed:
      """
      workflow: budget
      initial: work
      stages: [{id: work}]
      triggers:
        - id: budget-review
          on:
            event: run.health_changed
            to: OffPlan
          action:
            kind: enlist_agent
            role: delivery-manager
          policy: automatic
      """
    Then the budget review requests the delivery manager on entry into Off plan

  Scenario: A workspace tightens one rule and cannot replace another
    Given the workflow pack "policy.yaml" of the policy root:
      """
      workflow: reviews
      extends: openspec-sdlc-v1
      triggers:
        - id: budget-review
          on: {event: run.health_changed, to: OffPlan}
          action: {kind: enlist_agent, role: delivery-manager}
          policy: automatic
        - id: confirm
          on: {event: run.started}
          action: {kind: run_check, check: lint}
          policy: notify
      """
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team
      extends: reviews
      triggers:
        - id: budget-review
          on: {event: run.health_changed, to: OffPlan}
          action: {kind: open_issue, repository: tools, template: Review}
          policy: automatic
        - id: confirm
          conditions: [{stage: propose}]
          policy: approval_required
          cooldown: 5m
      """
    And the workspace selects the workflow "team"
    When the layers are merged
    Then the merge reports the problems "workflow-override-refused"
    And a "workflow-override-refused" problem names "budget-review"
    And the trigger trace keeps the protected review and accepts the restriction

  Scenario: Only the file source can set debounce
    When the workflow pack is parsed:
      """
      workflow: reports
      extends: openspec-sdlc-v1
      triggers:
        - id: report
          on: {event: filesystem.changed, root: reports, patterns: ['*.md'], debounce: 1s}
          debounce: 2s
          action: {kind: run_check, check: lint}
          policy: approval_required
      """
    Then the parse is refused with a problem that names "debounce"
    And the parse is refused on line 6

  Scenario: Definition with two stages
    When the running example is parsed
    Then the parse gives a definition with the name "team-delivery"
    And the definition has the initial stage "propose", the stages "propose, done" and the transitions "propose>done"

  Scenario: Text that is not YAML
    When the workflow pack is parsed:
      """
      workflow: [unclosed
      """
    Then the parse is refused with a line and a problem

  Scenario: Key that the format does not have
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stagez: []
      """
    Then the parse is refused with a problem that names "stagez"
    And the parse is refused on line 3

  Scenario: Key two times in one mapping
    When the workflow pack is parsed:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor:
        value: 90
        overridable: false
        overridable: true
      """
    Then the parse is refused with a problem that names "overridable"
    And the parse is refused with a problem that names "two times"
    And the parse is refused on line 6

  Scenario: Pack without a name
    When the workflow pack is parsed:
      """
      initial: done
      """
    Then the parse is refused with a problem that names "workflow"

  # Title and description of a pack

  Scenario: Pack with a title
    When the workflow pack is parsed:
      """
      workflow: lid-v1
      title: Linked-Intent Development v1
      initial: done
      stages:
        - id: done
      """
    Then the parsed workflow has the title "Linked-Intent Development v1"

  Scenario: Pack and stage without a title and a label
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stages:
        - id: done
      """
    Then the parsed workflow has the title "team-delivery"
    And the defined stage "done" has the label "done"

  # Names of workflows and stages

  Scenario: Stage identifier with a space
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stages:
        - id: Propose Stage
      """
    Then the parse is refused with a problem that names "Propose Stage"

  Scenario: Two stages with one identifier
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: implement
      stages:
        - id: implement
        - id: implement
      """
    Then the parse is refused with a problem that names "implement"

  # Definition of a workflow

  Scenario: Transition to a stage that the pack does not have
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
      transitions:
        - { from: propose, to: review }
      """
    Then the parse is refused with a problem that names "review"

  Scenario: Stage that cannot be reached
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
        - id: done
        - id: audit
      transitions:
        - { from: propose, to: done }
      """
    Then the parse is refused with a problem that names "audit"

  Scenario: Definition with one stage
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stages:
        - id: done
      """
    Then the definition has the initial stage "done", the stages "done" and the transitions ""

  # Contract of a stage

  Scenario: Entry with a producer
    When the running example is parsed
    Then the defined stage "propose" requires "proposal" and produces "design, task-list"
    And the defined entry "task-list" of "produces" of the stage "propose" has the producer "team:delivery"

  Scenario: Kind two times in one list
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: proposal
            - kind: proposal
      """
    Then the parse is refused with a problem that names "propose"
    And the parse is refused with a problem that names "proposal"

  Scenario: Kind in the two lists of one stage
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: design
          produces:
            - kind: design
      """
    Then the parse raises no error
    And the defined stage "propose" requires "design" and produces "design"

  # Producer of an entry in a pack

  Scenario: Producer that is a team
    When the workflow pack is parsed:
      """
      workflow: gate
      initial: security
      stages:
        - id: security
          produces:
            - kind: security-sign-off
              by: team:security
      """
    Then the defined entry "security-sign-off" of "produces" of the stage "security" has the producer "team:security"

  Scenario: Producer that is empty
    When the workflow pack is parsed:
      """
      workflow: gate
      initial: security
      stages:
        - id: security
          produces:
            - kind: security-sign-off
              by: ""
      """
    Then the parse is refused with a problem that names "security"
    And the parse is refused with a problem that names "security-sign-off"

  Scenario: Producer that is free text
    When the workflow pack is parsed:
      """
      workflow: gate
      initial: security
      stages:
        - id: security
          produces:
            - kind: security-sign-off
              by: "security team"
      """
    Then the parse is refused with a problem that names "security team"
    And the parse is refused with a problem that names "security-sign-off"

  Scenario: Producer with a version
    When the workflow pack is parsed:
      """
      workflow: gate
      initial: review
      stages:
        - id: review
          produces:
            - kind: review-verdict
              by: review-agent/2
      """
    Then the defined entry "review-verdict" of "produces" of the stage "review" has the producer "review-agent/2"

  # Artifact kinds in a pack

  Scenario: Local name and full IRI
    Then the kind "proposal" is the IRI "https://mission-control.local/ns/artifact-kind#proposal"
    And the kind "https://example.org/kinds#risk-register" is the IRI "https://example.org/kinds#risk-register"

  Scenario: Text that is not a kind
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: Task List
      """
    Then the parse is refused with a problem that names "Task List"

  # Score floor of a pack

  Scenario: Score floor with the mark
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      score-floor: { value: 90, overridable: true }
      initial: done
      stages:
        - id: done
      """
    Then the definition has the score floor 90 "with" the mark

  Scenario: Definition without a score floor
    When the running example is parsed
    Then the definition has the score floor 85 "without" the mark

  Scenario: Score floor out of range
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      score-floor: { value: 150 }
      initial: done
      stages:
        - id: done
      """
    Then the parse is refused with a problem that names "150"

  # Stage that is off

  Scenario: Security stage that is off
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: propose
      stages:
        - id: propose
        - id: security
          enabled: false
        - id: implement
      transitions:
        - { from: propose, to: security }
        - { from: security, to: implement }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "propose>implement"
    And the stage "security" is "off"
    And the effective workflow has the stages "propose, security, implement"

  Scenario: Security stage that is on
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: propose
      stages:
        - id: propose
        - id: security
        - id: implement
      transitions:
        - { from: propose, to: security }
        - { from: security, to: implement }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "propose>security, security>implement"

  Scenario: Two stages in sequence that are off
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: a
      stages:
        - id: a
        - { id: b, enabled: false }
        - { id: c, enabled: false }
        - id: d
      transitions:
        - { from: a, to: b }
        - { from: b, to: c }
        - { from: c, to: d }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "a>d"

  # Initial stage that is off in a definition

  Scenario: Initial stage that is off
    When the workflow pack is parsed:
      """
      workflow: flow
      initial: a
      stages:
        - { id: a, enabled: false }
      """
    Then the parse is refused with a problem that names "a"

  # Order of the transitions of an effective workflow

  Scenario: Bypass that would give a transition with two equal ends
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: review
      stages:
        - id: review
        - { id: rework, enabled: false }
      transitions:
        - { from: review, to: rework }
        - { from: rework, to: review }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has no transition

  Scenario: Bypass that would give one transition two times
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: a
      stages:
        - id: a
        - { id: b, enabled: false }
        - id: c
      transitions:
        - { from: a, to: b }
        - { from: a, to: c }
        - { from: b, to: c }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "a>c"

  Scenario: Stage that is off with two ends
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: a
      stages:
        - id: a
        - { id: gate, enabled: false }
        - id: b
        - id: c
      transitions:
        - { from: a, to: gate }
        - { from: gate, to: c }
        - { from: gate, to: b }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "a>b, a>c"

  Scenario: Bypass at the place of the first transition
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: propose
      stages:
        - id: propose
        - id: review
        - { id: security, enabled: false }
        - id: implement
      transitions:
        - { from: propose, to: review }
        - { from: review, to: security }
        - { from: review, to: propose }
        - { from: security, to: implement }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the effective workflow has the transitions "propose>review, review>implement, review>propose"
    And the next stage of "review" is "implement"

  Scenario: Same result for the same input
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the setting "require_security_gate" turns the stage "security" "on"
    When the layers are merged
    And the layers are merged a second time
    Then the two effective workflows are equal
    And the effective workflow has the transitions "explore>propose, propose>security, security>implement, implement>verify, verify>archived"

  # Change packs

  Scenario: Change pack that adds a requirement
    When the workflow pack is parsed:
      """
      workflow: team-strict
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: owner-approval
      """
    Then the parse gives a change pack "team-strict" of "team-delivery"

  Scenario: Change pack with transitions
    When the workflow pack is parsed:
      """
      workflow: team-strict
      extends: team-delivery
      transitions: []
      """
    Then the parse is refused with a problem that names "transitions"

  Scenario: Waiver in a definition
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    Then the parse is refused with a problem that names "proposal"

  # Order and permits of the layers

  Scenario: Policy pack that is also in the chain
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: org-policy
      stages:
        - id: propose
          requires:
            - kind: design
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the merge applies the packs "preset openspec-sdlc-v1, policy root org-policy, workspace team-strict"
    And the entry "proposal" of "requires" of the stage "propose" is "waived"
    And the merge reports no problem

  Scenario: Two policy packs
    Given the workflow pack "policies/a.yaml" of the policy root:
      """
      workflow: floor-90
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the workflow pack "policies/b.yaml" of the policy root:
      """
      workflow: floor-95
      extends: openspec-sdlc-v1
      score-floor: { value: 95 }
      """
    And the workspace selects the workflow "openspec-sdlc-v1"
    When the layers are merged
    Then the effective score floor is 95
    And the score floor has the steps:
      | layer       | source           | change         | result  |
      | preset      | openspec-sdlc-v1 | defined        | applied |
      | policy root | policies/a.yaml  | score floor 90 | applied |
      | policy root | policies/b.yaml  | score floor 95 | applied |

  Scenario: Merge with no change pack
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    When the layers are merged
    Then the effective workflow has the stages "propose, done"
    And the stage "propose" requires "proposal" and produces "design, task-list"
    And the effective workflow has the transitions "propose>done"
    And each step of the effective workflow has the preset layer
    And the merge reports no problem

  # Permits of the layers

  Scenario: Policy root that waives an entry
    Given the running example as the workflow pack "policies/flow.yaml" of the policy root
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the policy root names the workflow "team-delivery"
    When the layers are merged
    Then the entry "proposal" of "requires" of the stage "propose" is "waived"
    And the entry "proposal" of "requires" of the stage "propose" has the steps:
      | layer       | source             | change  | result  |
      | preset      | policies/flow.yaml | defined | applied |
      | policy root | policies/org.yaml  | waived  | applied |

  Scenario: Workspace pack that a policy pack extends
    Given the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: openspec-sdlc-v1
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: team-strict
      score-floor: { value: 90 }
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the entry "proposal" of "requires" of the stage "propose" is "required"
    And the merge reports the problems "workflow-override-refused"
    And a "workflow-override-refused" problem names "team.yaml"

  # Change to a stage that the definition does not have

  Scenario: Entry for a stage that the definition does not have
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: team-delivery
      stages:
        - id: audit
          requires:
            - kind: design
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the effective workflow has no stage "audit"
    And the merge reports the problems "workflow-change-not-applied"
    And a "workflow-change-not-applied" problem names "audit"
    And a "workflow-change-not-applied" problem names "team.yaml"

  # Changes of the workspace layer that make a workflow stricter

  Scenario: Added requirement
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: design
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the stage "propose" requires "proposal, design" and produces "design, task-list"
    And the entry "design" of "requires" of the stage "propose" has the steps:
      | layer     | source    | change      | result  |
      | workspace | team.yaml | entry added | applied |

  Scenario: Score floor that a setting raises
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And the setting "min_scorecard" gives the score floor 95
    When the layers are merged
    Then the effective score floor is 95
    And the merge reports no problem

  Scenario: Producer for an entry that has none
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: team-delivery
      stages:
        - id: propose
          produces:
            - kind: design
              by: team:architecture
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the entry "design" of "produces" of the stage "propose" has the producer "team:architecture"
    And the merge reports no problem

  # Changes of the workspace layer that need the mark

  Scenario: Waiver of an entry without the mark
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-loose
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the stage "propose" requires "proposal" and produces "design, task-list"
    And the merge reports the problems "workflow-override-refused"
    And a "workflow-override-refused" problem names "propose"
    And a "workflow-override-refused" problem names "proposal"
    And a "workflow-override-refused" problem names "team.yaml"

  Scenario: Waiver of an entry with the mark
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: proposal
              overridable: true
      """
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-loose
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the entry "proposal" of "requires" of the stage "propose" is "waived"
    And the merge reports no problem

  Scenario: Score floor that a setting lowers
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And the setting "min_scorecard" gives the score floor 60
    When the layers are merged
    Then the effective score floor is 85
    And the merge reports the problems "workflow-override-refused"
    And a "workflow-override-refused" problem names "min_scorecard"

  Scenario: Producer that the workspace layer changes
    Given the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-loose
      extends: regulated-bpmn-v1
      stages:
        - id: security
          produces:
            - kind: security-sign-off
              by: human:alex
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the entry "security-sign-off" of "produces" of the stage "security" has the producer "team:security"
    And the merge reports the problems "workflow-override-refused"

  Scenario: Stage that the policy root does not let the workspace turn off
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: regulated-bpmn-v1
      stages:
        - id: security
          overridable: false
      """
    And the workspace selects the workflow "regulated-bpmn-v1"
    And the setting "require_security_gate" turns the stage "security" "off"
    When the layers are merged
    Then the stage "security" is "on"
    And the merge reports the problems "workflow-override-refused"

  # Overridable marks

  Scenario: Mark that the workspace layer states
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-loose
      extends: team-delivery
      stages:
        - id: propose
          requires:
            - kind: proposal
              overridable: true
              waive: true
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the entry "proposal" of "requires" of the stage "propose" is "required"
    And the entry "proposal" of "requires" of the stage "propose" is not overridable
    And the merge reports the problems "workflow-override-refused, workflow-override-refused"

  Scenario: Mark that the policy root removes
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { overridable: false }
      """
    When the layers are merged
    Then the score floor is "not overridable"

  # Changes that the library refuses in each layer

  Scenario: Policy root that turns off the initial stage
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      stages:
        - id: explore
          enabled: false
      """
    When the layers are merged
    Then the stage "explore" is "on"
    And the merge reports the problems "workflow-change-refused"
    And a "workflow-change-refused" problem names "explore"

  # Names of the packs of a caller

  Scenario: Workspace pack with the name of a built-in pack
    Given the workflow pack "mine.yaml" of the workspace:
      """
      workflow: openspec-sdlc-v1
      initial: only
      stages:
        - id: only
      """
    And the workspace selects the workflow "openspec-sdlc-v1"
    When the layers are merged
    Then the effective workflow has the stages "explore, propose, security, implement, verify, archived"
    And the merge reports the problems "workflow-name-conflict"
    And a "workflow-name-conflict" problem names "mine.yaml"

  Scenario: Workspace pack with the name of a policy pack
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the workflow pack "mine.yaml" of the workspace:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      """
    And the workspace selects the workflow "openspec-sdlc-v1"
    When the layers are merged
    Then the merge applies the packs "preset openspec-sdlc-v1, policy root org-policy"
    And the effective score floor is 90
    And the merge reports the problems "workflow-name-conflict"
    And a "workflow-name-conflict" problem names "mine.yaml"

  Scenario: Policy pack with the name of a built-in pack
    Given the workflow pack "policies/lid.yaml" of the policy root:
      """
      workflow: lid-v1
      initial: only
      stages:
        - id: only
      """
    And the workspace selects the workflow "lid-v1"
    When the layers are merged
    Then the effective workflow has the title "Linked-Intent Development v1"
    And the merge reports the problems "workflow-name-conflict"
    And a "workflow-name-conflict" problem names "policies/lid.yaml"

  # Base of a pack of the policy root

  Scenario: Workspace definition with the name of the base of the selected policy pack
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-flow
      extends: corp-base
      score-floor: { value: 90 }
      """
    And the policy root names the workflow "org-flow"
    And the workflow pack "w.yaml" of the workspace:
      """
      workflow: corp-base
      initial: start
      stages:
        - id: start
        - id: done
      transitions:
        - { from: start, to: done }
      """
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the effective workflow has the definition "openspec-sdlc-v1"
    And the effective workflow has the stages "explore, propose, security, implement, verify, archived"
    And the merge applies the packs "preset openspec-sdlc-v1"
    And the merge reports the problems "workflow-not-usable, workflow-policy-not-applied"
    And a "workflow-not-usable" problem names "org-flow"
    And a "workflow-not-usable" problem names "corp-base"
    And a "workflow-not-usable" problem names "policies/org.yaml"
    And a "workflow-not-usable" problem names "w.yaml"

  Scenario: Workspace base of a policy pack when the policy root names no workflow
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-flow
      extends: corp-base
      score-floor: { value: 90 }
      """
    And the workflow pack "w.yaml" of the workspace:
      """
      workflow: corp-base
      initial: start
      stages:
        - id: start
        - id: done
      transitions:
        - { from: start, to: done }
      """
    And the workspace selects the workflow "org-flow"
    When the layers are merged
    Then the effective workflow has the name "org-flow"
    And the effective workflow has the definition "corp-base"
    And the effective score floor is 90
    And the merge reports no problem

  # Packs of one layer with one name

  Scenario: Two workspace packs with one name
    Given the running example as the workflow pack "a.yaml" of the workspace
    And the running example as the workflow pack "b.yaml" of the workspace
    When the layers are merged
    Then the merge reports the problems "workflow-name-conflict"
    And a "workflow-name-conflict" problem names "a.yaml"
    And a "workflow-name-conflict" problem names "b.yaml"
    And the merge applies the packs "preset openspec-sdlc-v1"

  Scenario: Two policy packs with one name and a workspace pack with that name
    Given the workflow pack "policies/p1.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the workflow pack "policies/p2.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { value: 95 }
      """
    And the workflow pack "mine.yaml" of the workspace:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      score-floor: { value: 100 }
      """
    When the layers are merged
    Then the merge applies the packs "preset openspec-sdlc-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-name-conflict, workflow-name-conflict"

  # Name of the workflow that the policy root selects

  Scenario: Workspace definition with the name of the selected workflow
    Given the policy root names the workflow "regulated-bpmn-v1"
    And the workflow pack "mine.yaml" of the workspace:
      """
      workflow: regulated-bpmn-v1
      initial: only
      stages:
        - id: only
      """
    When the layers are merged
    Then the effective workflow has the name "regulated-bpmn-v1"
    And the stage "security" is "on"
    And the merge reports the problems "workflow-name-conflict"

  Scenario: Name that only the workspace defines
    Given the policy root names the workflow "org-flow"
    And the workflow pack "mine.yaml" of the workspace:
      """
      workflow: org-flow
      initial: only
      stages:
        - id: only
      """
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge reports the problems "workflow-name-conflict, workflow-not-usable"
    And a "workflow-not-usable" problem names "org-flow"

  # Selection of a workflow

  Scenario: Workspace pack that extends a built-in pack
    Given the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the effective workflow has the name "team-strict"
    And the effective workflow has the definition "openspec-sdlc-v1"
    And the effective workflow has the stages "explore, propose, security, implement, verify, archived"
    And the effective score floor is 90

  Scenario: Name that no pack has
    Given the workspace selects the workflow "no-such-flow"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge reports the problems "workflow-not-usable"
    And a "workflow-not-usable" problem names "no-such-flow"

  Scenario: Cycle
    Given the workflow pack "a.yaml" of the workspace:
      """
      workflow: a
      extends: b
      """
    And the workflow pack "b.yaml" of the workspace:
      """
      workflow: b
      extends: a
      """
    And the workspace selects the workflow "a"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge reports the problems "workflow-not-usable"
    And a "workflow-not-usable" problem names "cycle"

  # Workflow that the policy root selects

  Scenario: Different preset in the workspace layer
    Given the policy root names the workflow "regulated-bpmn-v1"
    And the workspace selects the workflow "lightweight-rfc-v1"
    When the layers are merged
    Then the effective workflow has the name "regulated-bpmn-v1"
    And the merge reports the problems "workflow-override-refused"
    And a "workflow-override-refused" problem names "regulated-bpmn-v1"
    And a "workflow-override-refused" problem names "lightweight-rfc-v1"

  Scenario: Workspace pack that extends the workflow of the policy root
    Given the policy root names the workflow "regulated-bpmn-v1"
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-strict
      extends: regulated-bpmn-v1
      score-floor: { value: 95 }
      """
    And the workspace selects the workflow "team-strict"
    When the layers are merged
    Then the effective workflow has the name "team-strict"
    And the merge reports no problem

  Scenario: Policy root that names no workflow
    Given the workspace selects the workflow "lightweight-rfc-v1"
    When the layers are merged
    Then the effective workflow has the name "lightweight-rfc-v1"

  # Workflow of the policy root that the library cannot use

  Scenario: Workspace pack that extends the default workflow
    Given the policy root names the workflow "org-flow"
    And the workflow pack "loose.yaml" of the workspace:
      """
      workflow: team-loose
      extends: openspec-sdlc-v1
      score-floor: { value: 0 }
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge applies the packs "preset openspec-sdlc-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-not-usable, workflow-override-refused"
    And a "workflow-not-usable" problem names "org-flow"
    And a "workflow-override-refused" problem names "org-flow"
    And a "workflow-override-refused" problem names "team-loose"

  Scenario: Workspace layer that names the workflow of the policy root
    Given the policy root names the workflow "org-flow"
    And the workspace selects the workflow "org-flow"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge reports the problems "workflow-not-usable"

  Scenario: Setting of the workspace for the default workflow
    Given the policy root names the workflow "org-flow"
    And the setting "min_scorecard" gives the score floor 60
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the effective score floor is 60
    And the merge reports the problems "workflow-not-usable"

  # Preset of the policy root that is not a workflow name

  Scenario: Preset with a wrong case and a workspace pack
    Given the policy root names a workflow with the text "Regulated-BPMN-v1", which is not a workflow name
    And the workflow pack "loose.yaml" of the workspace:
      """
      workflow: team-loose
      extends: openspec-sdlc-v1
      score-floor: { value: 0 }
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge applies the packs "preset openspec-sdlc-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-not-usable, workflow-override-refused"
    And a "workflow-not-usable" problem names "Regulated-BPMN-v1"
    And a "workflow-override-refused" problem names "team-loose"

  Scenario: Policy pack for a workspace pack with a preset that is not a workflow name
    Given the policy root names a workflow with the text "Org-Flow", which is not a workflow name
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-flow
      extends: openspec-sdlc-v1
      """
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-exempt
      extends: team-flow
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "team-flow"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge applies the packs "preset openspec-sdlc-v1"
    And the entry "proposal" of "requires" of the stage "propose" is "required"
    And the merge reports the problems "workflow-not-usable, workflow-override-refused, workflow-policy-not-applied"
    And a "workflow-policy-not-applied" problem names "policies/org.yaml"

  # Workflow policy of the policy root that the caller cannot read

  Scenario: Policy that cannot be read and a workspace pack
    Given the workflow policy of the policy root cannot be read
    And the workflow pack "loose.yaml" of the workspace:
      """
      workflow: team-loose
      extends: openspec-sdlc-v1
      score-floor: { value: 0 }
      """
    And the workspace selects the workflow "team-loose"
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge applies the packs "preset openspec-sdlc-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-not-usable, workflow-override-refused"
    And a "workflow-not-usable" problem names "cannot be read"
    And a "workflow-override-refused" problem names "team-loose"

  Scenario: Policy that cannot be read and no selection of the workspace
    Given the workflow policy of the policy root cannot be read
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the merge reports the problems "workflow-not-usable"

  # Selected workflow with a policy pack that extends a workspace pack

  Scenario: Selected pack with a policy pack that extends a workspace pack
    Given the policy root names the workflow "regulated-bpmn-v1"
    And the workflow pack "base.yaml" of the workspace:
      """
      workflow: team-base
      extends: regulated-bpmn-v1
      """
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-mid
      extends: team-base
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workflow pack "top.yaml" of the workspace:
      """
      workflow: team-top
      extends: org-mid
      """
    And the workspace selects the workflow "team-top"
    When the layers are merged
    Then the effective workflow has the name "regulated-bpmn-v1"
    And the merge applies the packs "preset regulated-bpmn-v1"
    And the entry "proposal" of "requires" of the stage "propose" is "required"
    And the merge reports the problems "workflow-override-refused, workflow-policy-not-applied"
    And a "workflow-override-refused" problem names "team-top"
    And a "workflow-override-refused" problem names "policies/org.yaml"
    And a "workflow-override-refused" problem names "base.yaml"

  # Eligible change packs of the policy root

  Scenario: Policy for a preset that the workspace does not use
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: regulated-bpmn-v1
      score-floor: { value: 95 }
      """
    And the workspace selects the workflow "lid-v1"
    When the layers are merged
    Then the effective workflow has the name "lid-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-policy-not-applied"
    And a "workflow-policy-not-applied" problem names "policies/org.yaml"
    And a "workflow-policy-not-applied" problem names "lid-v1"

  Scenario: Policy pack that extends a policy pack
    Given the workflow pack "policies/base.yaml" of the policy root:
      """
      workflow: org-base
      extends: openspec-sdlc-v1
      score-floor: { value: 90 }
      """
    And the workflow pack "policies/security.yaml" of the policy root:
      """
      workflow: org-security
      extends: org-base
      score-floor: { value: 95 }
      """
    And the workspace selects the workflow "openspec-sdlc-v1"
    When the layers are merged
    Then the merge applies the packs "preset openspec-sdlc-v1, policy root org-base, policy root org-security"
    And the effective score floor is 95

  Scenario: Policy packs that extend each other
    Given the workflow pack "policies/a.yaml" of the policy root:
      """
      workflow: a
      extends: b
      score-floor: { value: 90 }
      """
    And the workflow pack "policies/b.yaml" of the policy root:
      """
      workflow: b
      extends: a
      score-floor: { value: 95 }
      """
    And the workspace selects the workflow "openspec-sdlc-v1"
    When the layers are merged
    Then the merge applies the packs "preset openspec-sdlc-v1"
    And the effective score floor is 85
    And the merge reports the problems "workflow-policy-not-applied, workflow-policy-not-applied"

  Scenario: Policy pack that extends a workspace pack that is not in the chain
    Given the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-flow
      extends: regulated-bpmn-v1
      """
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-exempt
      extends: team-flow
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "regulated-bpmn-v1"
    When the layers are merged
    Then the merge applies the packs "preset regulated-bpmn-v1"
    And the entry "proposal" of "requires" of the stage "propose" is "required"
    And the merge reports the problems "workflow-policy-not-applied"
    And a "workflow-policy-not-applied" problem names "policies/org.yaml"

  # Eligible change packs when the policy root names a workflow

  Scenario: Policy pack for a workspace pack when the policy root names a workflow
    Given the policy root names the workflow "regulated-bpmn-v1"
    And the workflow pack "team.yaml" of the workspace:
      """
      workflow: team-flow
      extends: regulated-bpmn-v1
      """
    And the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-exempt
      extends: team-flow
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "team-flow"
    When the layers are merged
    Then the effective workflow has the name "team-flow"
    And the merge applies the packs "preset regulated-bpmn-v1, workspace team-flow"
    And the entry "proposal" of "requires" of the stage "propose" is "required"
    And the merge reports the problems "workflow-policy-not-applied"
    And a "workflow-policy-not-applied" problem names "policies/org.yaml"
    And a "workflow-policy-not-applied" problem names "team.yaml"

  # Merge steps

  Scenario: Entry of the policy root
    Given the workflow pack "policies/delivery.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      stages:
        - id: implement
          requires:
            - kind: owner-approval
      """
    When the layers are merged
    Then the entry "owner-approval" of "requires" of the stage "implement" has the steps:
      | layer       | source                 | change      | result  |
      | policy root | policies/delivery.yaml | entry added | applied |

  Scenario: Refused waiver
    Given the workflow pack ".mission-control/workflows/team.yaml" of the workspace:
      """
      workflow: team
      extends: openspec-sdlc-v1
      stages:
        - id: propose
          requires:
            - kind: proposal
              waive: true
      """
    And the workspace selects the workflow "team"
    When the layers are merged
    Then the entry "proposal" of "requires" of the stage "propose" has the steps:
      | layer     | source                               | change  | result                   |
      | preset    | openspec-sdlc-v1                     | defined | applied                  |
      | workspace | .mission-control/workflows/team.yaml | waived  | refused: not overridable |

  Scenario: Setting that changes nothing
    Given the setting "min_scorecard" gives the score floor 85
    When the layers are merged
    Then the score floor has the steps:
      | layer     | source                                       | change         | result                  |
      | preset    | openspec-sdlc-v1                             | defined        | applied                 |
      | workspace | .mission-control/workflow.toml#min_scorecard | score floor 85 | not applied: same value |

  # Waived entries in an effective workflow

  Scenario: Waived entry in an evaluation
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: regulated-bpmn-v1
      stages:
        - id: implement
          requires:
            - kind: design
              waive: true
      """
    And the workspace selects the workflow "regulated-bpmn-v1"
    When the layers are merged
    And the contract of the stage "implement" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the contract has no status for the kind "design" of "requires"
    And the entry "design" of "requires" of the stage "implement" is "waived"
    And the entry "design" of "requires" of the stage "implement" has the steps:
      | layer       | source            | change  | result  |
      | preset      | regulated-bpmn-v1 | defined | applied |
      | policy root | policies/org.yaml | waived  | applied |

  # Built-in workflow packs

  Scenario: Tests of each built-in pack
    Then each built-in pack has tests, and no test reports a difference

  # Stages of the presets of the earlier releases

  Scenario: Next stage without the security stage
    When the layers are merged
    Then the effective workflow has the name "openspec-sdlc-v1"
    And the next stage of "propose" is "implement"
    And the next stage of "verify" is "archived"
    And the stage "archived" has no next stage

  Scenario: Next stage with the security stage
    Given the workspace selects the workflow "regulated-bpmn-v1"
    When the layers are merged
    Then the next stage of "propose" is "security"
    And the next stage of "security" is "implement"

  Scenario: Setting that lowers the score floor of a preset
    Given the setting "min_scorecard" gives the score floor 60
    When the layers are merged
    Then the effective score floor is 60
    And the merge reports no problem

  Scenario: Contract of the stage propose
    When the layers are merged
    Then the stage "propose" requires "proposal" and produces "design, requirements-specification, task-list"

  # Built-in pack for Linked-Intent Development

  Scenario: Stages and review stops of lid-v1
    Given the workspace selects the workflow "lid-v1"
    When the layers are merged
    Then the effective workflow has the title "Linked-Intent Development v1"
    And the effective workflow has the stages "high-level-design, low-level-design, ears-specs, edge-audit, tests-first, code, done"
    And the stage "high-level-design" requires "" and produces "design, review-verdict"
    And the stage "low-level-design" requires "design" and produces "design, review-verdict"
    And the stage "ears-specs" requires "design" and produces "requirements-specification, review-verdict"
    And the stage "edge-audit" requires "requirements-specification" and produces "review-verdict"
    And the stage "done" requires "" and produces ""
    And the next stage of "code" is "done"

  # Tests of a pack

  Scenario: Test of a stage that the pack does not have
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stages:
        - id: done
      tests:
        - name: audit is ready
          stage: audit
      """
    Then the parse is refused with a problem that names "audit is ready"
    And the parse is refused with a problem that names "`audit`"

  Scenario: Test fact with a producer that is not a valid actor
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: done
      stages:
        - id: done
      tests:
        - name: signed
          stage: done
          facts:
            - kind: security-sign-off
              by: "security team"
      """
    Then the parse is refused with a problem that names "signed"
    And the parse is refused with a problem that names "security team"

  # Run of the tests of a pack

  Scenario: Test that passes
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: proposal
          produces:
            - kind: task-list
      tests:
        - name: ready
          stage: propose
          facts:
            - kind: proposal
          expect:
            requires:
              proposal: present
            produces:
              task-list: missing
      """
    And the tests of the parsed pack are run
    Then the run reports no difference

  Scenario: Test that fails
    When the workflow pack is parsed:
      """
      workflow: team-delivery
      initial: propose
      stages:
        - id: propose
          requires:
            - kind: proposal
          produces:
            - kind: task-list
      tests:
        - name: ready
          stage: propose
          facts:
            - kind: proposal
          expect:
            produces:
              task-list: present
      """
    And the tests of the parsed pack are run
    Then the run reports for the test "ready" that the kind "task-list" has the status "missing" and not "present"

  Scenario: Test fact with a producer
    When the workflow pack is parsed:
      """
      workflow: gate
      initial: security
      stages:
        - id: security
          produces:
            - kind: security-sign-off
              by: team:security
      tests:
        - name: signed
          stage: security
          facts:
            - kind: security-sign-off
              by: team:security
          expect:
            produces:
              security-sign-off: present
      """
    And the tests of the parsed pack are run
    Then the run reports no difference

  # Artifact facts

  Scenario: Fact of a file
    Given a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    Then the first fact has no producer and no end

  Scenario: Fact that stops being valid before its observation
    When a fact is made that was observed at "2026-03-02T00:00:00Z" and stops being valid at "2026-03-01T00:00:00Z"
    Then the fact is refused

  # Status of a kind in a contract

  Scenario: Present and missing kinds
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    And the tracked kinds "proposal, design, task-list"
    When the layers are merged
    And the contract of the stage "propose" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "proposal" of "requires" has the status "present" with 1 artifacts
    And the kind "design" of "produces" has the status "missing" with 0 artifacts
    And the kind "task-list" of "produces" has the status "missing" with 0 artifacts

  Scenario: Stale kind
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d" that stops being valid at "2026-03-01T00:00:00Z"
    When the layers are merged
    And the contract of the stage "propose" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "proposal" of "requires" has the status "stale" with 1 artifacts

  Scenario: Fact that stops being valid at the time of the evaluation
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d" that stops being valid at "2026-03-01T00:00:00Z"
    When the layers are merged
    And the contract of the stage "propose" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-01T00:00:00Z"
    Then the kind "proposal" of "requires" has the status "stale"

  Scenario: One valid fact and one fact that is not valid
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d" that stops being valid at "2026-03-01T00:00:00Z"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    When the layers are merged
    And the contract of the stage "propose" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "proposal" of "requires" has the status "present" with 2 artifacts

  Scenario: Kind that no source states
    Given the tracked kinds "task-list"
    When the layers are merged
    And the contract of the stage "implement" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "code" of "produces" has the status "not-tracked"
    And the kind "task-list" of "requires" has the status "missing"

  Scenario: Fact of a different work item
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    And a fact of the kind "proposal" for the work item "urn:mc:intent:add-export-5e6f7a8b"
    And the tracked kinds "proposal"
    When the layers are merged
    And the contract of the stage "propose" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "proposal" of "requires" has the status "missing" with 0 artifacts

  Scenario: Kind with a different IRI
    Given the workflow pack "gate.yaml" of the workspace:
      """
      workflow: gate
      initial: sign
      stages:
        - id: sign
          requires:
            - kind: approval
      """
    And the workspace selects the workflow "gate"
    And a fact of the kind "owner-approval" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    And the tracked kinds "approval, owner-approval"
    When the layers are merged
    And the contract of the stage "sign" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "approval" of "requires" has the status "missing"

  # Producer of an entry in an evaluation

  Scenario: Fact with the expected producer
    Given the workspace selects the workflow "regulated-bpmn-v1"
    And a fact of the kind "security-sign-off" for the work item "urn:mc:intent:add-status-1a2b3c4d" by "team:security"
    When the layers are merged
    And the contract of the stage "security" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "security-sign-off" of "produces" has the status "present" with 1 artifacts
    And the kind "security-sign-off" of "produces" has no detail

  Scenario: Fact with a different producer
    Given the workspace selects the workflow "regulated-bpmn-v1"
    And a fact of the kind "security-sign-off" for the work item "urn:mc:intent:add-status-1a2b3c4d" by "human:alex"
    When the layers are merged
    And the contract of the stage "security" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "security-sign-off" of "produces" has the status "missing" with 0 artifacts
    And the kind "security-sign-off" of "produces" names the expected producer "team:security"

  Scenario: Fact without a producer
    Given the workspace selects the workflow "regulated-bpmn-v1"
    And a fact of the kind "security-sign-off" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    When the layers are merged
    And the contract of the stage "security" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "security-sign-off" of "produces" has the status "missing"
    And the kind "security-sign-off" of "produces" names the expected producer "team:security"

  Scenario: No fact for an entry with a producer
    Given the workspace selects the workflow "regulated-bpmn-v1"
    When the layers are merged
    And the contract of the stage "security" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "security-sign-off" of "produces" has the status "not-tracked"
    And the kind "security-sign-off" of "produces" has no detail

  Scenario: Producer with a different version
    Given the workflow pack "gate.yaml" of the workspace:
      """
      workflow: gate
      initial: review
      stages:
        - id: review
          produces:
            - kind: review-verdict
              by: review-agent/2
      """
    And the workspace selects the workflow "gate"
    And a fact of the kind "review-verdict" for the work item "urn:mc:intent:add-status-1a2b3c4d" by "review-agent/1"
    When the layers are merged
    And the contract of the stage "review" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the kind "review-verdict" of "produces" has the status "missing"
    And the kind "review-verdict" of "produces" names the expected producer "review-agent/2"

  # Evaluation of a stage that the workflow does not have

  Scenario: Stage of a different workflow
    Given the workspace selects the workflow "lid-v1"
    When the layers are merged
    And the contract of the stage "implement" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the result is stage not in workflow

  Scenario: Stage that is off
    When the layers are merged
    And the contract of the stage "security" is evaluated for "urn:mc:intent:add-status-1a2b3c4d" at "2026-03-02T00:00:00Z"
    Then the result is stage not in workflow

  # Next stage

  Scenario: Stage with two transitions
    Given the workflow pack "flow.yaml" of the workspace:
      """
      workflow: flow
      initial: propose
      stages:
        - id: propose
        - id: review
        - id: implement
      transitions:
        - { from: propose, to: review }
        - { from: review, to: implement }
        - { from: review, to: propose }
      """
    And the workspace selects the workflow "flow"
    When the layers are merged
    Then the next stage of "review" is "implement"

  Scenario: Stage that the workflow does not have
    When the layers are merged
    Then the stage "release" has no next stage

  # Effective workflow as an OKF register

  Scenario: Register and profile of a preset
    When the layers are merged
    Then the register for the concept type "Change" and the field "stage" has the states "explore, propose, implement, verify, archived"
    And the register "allows" the change from "propose" to "implement"
    And the register "denies" the change from "explore" to "verify"
    And the profile has the name "openspec-sdlc-v1" and 1 register

  # Effective workflow, contracts and transitions as RDF

  Scenario: Dataset of the running example
    Given the running example as the workflow pack "flow.yaml" of the workspace
    And the workspace selects the workflow "team-delivery"
    When the layers are merged
    Then the dataset of the workflow has the statement "urn:mc:workflow:team-delivery" "rdf:type" "delivery:Workflow"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery" "delivery:hasStage" "urn:mc:workflow:team-delivery:stage:propose"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery" "delivery:hasStage" "urn:mc:workflow:team-delivery:stage:done"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:stage:propose" "rdf:type" "delivery:Stage"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:stage:propose" "delivery:hasContract" "urn:mc:workflow:team-delivery:stage:propose:contract"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:stage:propose:contract" "rdf:type" "delivery:Contract"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:stage:propose:contract" "delivery:requires" "kind:proposal"
    And the dataset of the workflow has 1 statements with "delivery:requires" from "urn:mc:workflow:team-delivery:stage:propose:contract"
    And the dataset of the workflow has 2 statements with "delivery:produces" from "urn:mc:workflow:team-delivery:stage:propose:contract"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery" "delivery:hasTransition" "urn:mc:workflow:team-delivery:transition:propose:done"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:transition:propose:done" "rdf:type" "delivery:Transition"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:transition:propose:done" "delivery:fromStage" "urn:mc:workflow:team-delivery:stage:propose"
    And the dataset of the workflow has the statement "urn:mc:workflow:team-delivery:transition:propose:done" "delivery:toStage" "urn:mc:workflow:team-delivery:stage:done"

  Scenario: Waived entry, stage that is off and bypass transition
    Given the workflow pack "policies/org.yaml" of the policy root:
      """
      workflow: org-policy
      extends: openspec-sdlc-v1
      stages:
        - id: implement
          requires:
            - kind: task-list
              waive: true
      """
    When the layers are merged
    Then the dataset of the workflow has 1 statements with "delivery:requires" from "urn:mc:workflow:openspec-sdlc-v1:stage:implement:contract"
    And the dataset of the workflow has no statement about "urn:mc:workflow:openspec-sdlc-v1:stage:security"
    And the dataset of the workflow has no statement about "urn:mc:workflow:openspec-sdlc-v1:stage:security:contract"
    And the dataset of the workflow has the statement "urn:mc:workflow:openspec-sdlc-v1:transition:propose:implement" "delivery:toStage" "urn:mc:workflow:openspec-sdlc-v1:stage:implement"
    And the dataset of the workflow has 4 statements with "delivery:hasTransition" from "urn:mc:workflow:openspec-sdlc-v1"

  # Artifact facts and their producer as RDF

  Scenario: Fact with the built-in origin
    Given a fact of the kind "proposal" for the work item "urn:mc:intent:add-status-1a2b3c4d"
    Then the dataset of the facts has 3 statements, each in the graph of the built-in origin
    And the dataset of the facts has the statement "https://mission-control.local/files/workspace/artifact-0.md" "rdf:type" "delivery:Artifact"
    And the dataset of the facts has the statement "https://mission-control.local/files/workspace/artifact-0.md" "delivery:ofKind" "kind:proposal"
    And the dataset of the facts has the statement "https://mission-control.local/files/workspace/artifact-0.md" "dcterms:isPartOf" "urn:mc:intent:add-status-1a2b3c4d"
    And the dataset of the facts has no statement with "delivery:producedBy"

  Scenario: Fact with a producer
    Given a fact of the kind "security-sign-off" for the work item "urn:mc:intent:add-status-1a2b3c4d" by "team:security"
    Then the dataset of the facts has 5 statements, each in the graph of the built-in origin
    And the dataset of the facts has the statement "https://mission-control.local/files/workspace/artifact-0.md" "delivery:producedBy" "urn:mc:actor:team%3Asecurity"
    And the dataset of the facts has the statement "urn:mc:actor:team%3Asecurity" "rdf:type" "delivery:Producer"

  # Product lifecycle, nested sub-workflows, steps, roles, model hook, and RDF

  Scenario: Overarching product lifecycle built-in pack with ready exit gate and nested delivery workflows
    Given the workspace selects the workflow "product-lifecycle-v1"
    When the layers are merged
    Then the effective workflow has the stages "intake, explore, refine, deliver, release, improve"
    And the transition from "refine" to "deliver" has the gate "ready"
    And the stage "deliver" has the nested workflows "openspec-sdlc-v1, regulated-bpmn-v1, lightweight-rfc-v1, lid-v1"
    And the effective workflow has the resolved children "openspec-sdlc-v1, regulated-bpmn-v1, lightweight-rfc-v1, lid-v1, improvement-v1"
    And the merge reports no problem

  Scenario: Wide 8-level acyclic diamond DAG resolves each distinct child once in bounded deterministic order
    Given an 8-level diamond DAG of workspace workflows rooted at "d0"
    And the workspace selects the workflow "d0"
    When the layers are merged
    Then the effective workflow has 16 resolved children
    And the merge reports no problem

  Scenario: Exceeding nested depth cap stops expansion and reports workflow-nested-limit-exceeded
    Given a depth-9 chain of workspace workflows rooted at "c0"
    And the workspace selects the workflow "c0"
    When the layers are merged
    Then the effective workflow has 8 resolved children
    And the merge reports the problems "workflow-nested-limit-exceeded"

  Scenario: Indirect cyclic workflow nesting is rejected without infinite recursion
    Given the workflow pack "a.yaml" of the workspace:
      """
      workflow: flow-a
      initial: deliver
      stages:
        - id: deliver
          workflows: [flow-b]
      """
    And the workflow pack "b.yaml" of the workspace:
      """
      workflow: flow-b
      initial: implement
      stages:
        - id: implement
          workflows: [flow-a]
      """
    And the workspace selects the workflow "flow-a"
    When the layers are merged
    Then the merge reports the problems "workflow-nested-cycle"
    And a "workflow-nested-cycle" problem names "flow-a"
    And a "workflow-nested-cycle" problem names "flow-b"

  Scenario: Unknown nested workflow reference is omitted and reported
    Given the workflow pack "parent.yaml" of the workspace:
      """
      workflow: parent-flow
      initial: deliver
      stages:
        - id: deliver
          workflows: [missing-flow]
      """
    And the workspace selects the workflow "parent-flow"
    When the layers are merged
    Then the effective workflow has 0 resolved children
    And the merge reports the problems "workflow-nested-unknown"
    And a "workflow-nested-unknown" problem names "deliver"
    And a "workflow-nested-unknown" problem names "missing-flow"

  Scenario: Pinned parent resolves built-in child and applies eligible policy-root change pack
    Given the policy root names the workflow "product-lifecycle-v1"
    And the workflow pack "policies/openspec.yaml" of the policy root:
      """
      workflow: org-openspec-strict
      extends: openspec-sdlc-v1
      score-floor: { value: 94 }
      """
    When the layers are merged
    Then the effective workflow has the name "product-lifecycle-v1"
    And the resolved child "openspec-sdlc-v1" has score floor 94
    And the merge reports no problem

  Scenario: Pinned parent with workspace extension root adding workspace child
    Given the policy root names the workflow "product-lifecycle-v1"
    And the workflow pack "team-flow.yaml" of the workspace:
      """
      workflow: team-flow
      initial: work
      stages:
        - id: work
      """
    And the workflow pack "team-lifecycle.yaml" of the workspace:
      """
      workflow: team-lifecycle
      extends: product-lifecycle-v1
      stages:
        - id: deliver
          workflows: [team-flow]
      """
    And the workspace selects the workflow "team-lifecycle"
    When the layers are merged
    Then the effective workflow has the name "team-lifecycle"
    And the effective workflow has 6 resolved children
    And the merge reports no problem

  Scenario: Pinned parent with unusable child policy chain reports workflow-nested-unknown
    Given the policy root names the workflow "product-lifecycle-v1"
    And the workflow pack "team-base.yaml" of the workspace:
      """
      workflow: team-base
      initial: work
      stages:
        - id: work
      """
    And the workflow pack "policies/bad-child.yaml" of the policy root:
      """
      workflow: org-bad-child
      extends: team-base
      score-floor: { value: 90 }
      """
    And the workflow pack "team-bad.yaml" of the workspace:
      """
      workflow: team-bad
      extends: product-lifecycle-v1
      stages:
        - id: deliver
          workflows: [org-bad-child]
      """
    And the workspace selects the workflow "team-bad"
    When the layers are merged
    Then the merge reports the problems "workflow-nested-unknown, workflow-policy-not-applied"
    And a "workflow-nested-unknown" problem names "deliver"
    And a "workflow-nested-unknown" problem names "org-bad-child"
    And a "workflow-nested-unknown" problem names "policies/bad-child.yaml"
    And a "workflow-nested-unknown" problem names "team-base.yaml"

  Scenario: Workspace layer monotonicity for stage steps and roles
    Given the workflow pack "team-steps.yaml" of the workspace:
      """
      workflow: team-steps
      extends: product-lifecycle-v1
      stages:
        - id: refine
          roles: [security-reviewer]
          remove-roles: [product-owner]
          steps:
            - id: threat-model
              label: Threat model
            - id: adversarial-review
              enabled: false
      """
    And the workspace selects the workflow "team-steps"
    When the layers are merged
    Then the stage "refine" has the roles "product-owner, architect, security-reviewer"
    And the stage "refine" has the steps "draft-proposal, adversarial-review, threat-model"
    And the step "adversarial-review" of stage "refine" is "on"
    And the merge reports the problems "workflow-override-refused, workflow-override-refused"

  Scenario: Model policy hooks preserved on pack, stage, and step
    Given the workflow pack "model-hooks.yaml" of the workspace:
      """
      workflow: model-hooks
      model:
        default: claude/claude-sonnet-4
        allow: [claude/*]
      initial: refine
      stages:
        - id: refine
          model:
            exclude: ["*-preview*"]
          steps:
            - id: adversarial-review
              model:
                different-family-from: explore
      """
    And the workspace selects the workflow "model-hooks"
    When the layers are merged
    Then the effective workflow preserves the model policy hooks on pack, stage, and step
    And the merge reports no problem

  Scenario: RDF projection of stage roles, enabled step roles, nested workflows, gates, and disabled-step exclusion
    Given the workflow pack "rdf-roles.yaml" of the workspace:
      """
      workflow: rdf-roles
      initial: refine
      stages:
        - id: refine
          roles: [product-owner]
          steps:
            - id: draft-proposal
              roles: [architect]
            - id: optional-audit
              enabled: false
              roles: [security-reviewer]
        - id: deliver
          workflows: [openspec-sdlc-v1]
      transitions:
        - { from: refine, to: deliver, gate: ready }
      """
    And the workspace selects the workflow "rdf-roles"
    When the layers are merged
    Then the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:stage:refine" "delivery:hasRole" "role:product-owner"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:stage:refine" "delivery:hasStep" "urn:mc:workflow:rdf-roles:stage:refine:step:draft-proposal"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:stage:refine:step:draft-proposal" "rdf:type" "delivery:Step"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:stage:refine:step:draft-proposal" "delivery:hasRole" "role:architect"
    And the dataset of the workflow has no statement about "urn:mc:workflow:rdf-roles:stage:refine:step:optional-audit"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:stage:deliver" "delivery:hasNestedWorkflow" "urn:mc:workflow:openspec-sdlc-v1"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:transition:refine:deliver" "delivery:hasGate" "urn:mc:workflow:rdf-roles:gate:ready"
    And the dataset of the workflow has the statement "urn:mc:workflow:rdf-roles:gate:ready" "rdf:type" "delivery:Gate"
