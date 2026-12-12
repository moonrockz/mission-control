// Operation tests for `read_resource_view` (Task 7.3: SRV-1, VIEW-2, TRUST-1).

///|
let rv_worked_example : String = "# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Score floor\nWHEN a score is below the floor, the gate SHALL fail.\n\n#### Scenario: Low score\n- **WHEN** a score is 80 and the floor is 95\n- **THEN** the gate fails\n"

///|
let rv_worked_path : String = "openspec/changes/add-thing/specs/app/gates/spec.md"

///|
async test "read_resource_view serves worked example matching read_document_text and writes nothing" {
  with_comments(async fn(comments) {
    comments.write(rv_worked_path, rv_worked_example)
    let doc_text : @app.DocumentText = comments.call(@app.read_document_text, {
      workspace: comments.workspace,
      path: rv_worked_path,
    })
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: rv_worked_path, },
    )
    assert_eq(reply.fingerprint, doc_text.fingerprint)
    assert_eq(reply.fingerprint, "fnv1a64:4e1809f53124bf07")
    assert_eq(reply.subject, Unbound(at=InWorkspace(path=rv_worked_path)))
    assert_eq(reply.problems, [])
    assert_eq(reply.parts.length(), 10)
    // Verify no comment or binding log was written.
    assert_eq(comments.meta("resources.jsonl"), "<none>")
    assert_eq(comments.meta("comments.jsonl"), "<none>")
  })
}

///|
async test "read_resource_view refuses files over 2 MiB without naming comments and refuses paths outside workspace" {
  with_comments(async fn(comments) {
    let three_mib = "a".repeat(3 * 1024 * 1024)
    comments.write("big.md", three_mib)
    let big_err = comments.refusal(@app.read_resource_view, {
      workspace: comments.workspace,
      path: "big.md",
    })
    assert_true(big_err.contains("2 MiB"))
    assert_false(big_err.to_lower().contains("comment"))

    let outside_err = comments.refusal(@app.read_resource_view, {
      workspace: comments.workspace,
      path: "../outside.md",
    })
    assert_true(!outside_err.is_empty())

    let outside = below(comments.folder, "outside")
    @fs.mkdir(outside)
    write_below(outside, "secret.md", "# Secret\n")
    @fs.symlink(target=outside, comments.at("escape"))
    let escape_err = comments.refusal(@app.read_resource_view, {
      workspace: comments.workspace,
      path: "escape/secret.md",
    })
    assert_true(escape_err.contains("outside"))
  })
}

///|
async test "read_resource_view resolves bound, unbound, and moved documents read-only and works with v0.9.0 notes.jsonl" {
  with_comments(async fn(comments) {
    comments.write(proposal_path, proposal_text)
    comments.write("docs/plain.md", "# Plain\n\nBody.\n")

    // Unbound before any comment.
    let unbound_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: proposal_path, },
    )
    assert_eq(
      unbound_reply.subject,
      Unbound(at=InWorkspace(path=proposal_path)),
    )
    assert_eq(comments.meta("resources.jsonl"), "<none>")

    // Add a comment to bind the proposal.
    let _ : @app.WorkspaceComments = comments.call(@app.add_comment, {
      workspace: comments.workspace,
      target: document(proposal_path),
      text: "Check the floor.",
    })
    let resources_before = comments.meta("resources.jsonl")
    let comments_before = comments.meta("comments.jsonl")

    // Bound document returns its ResourceId; plain document stays Unbound.
    let bound_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: proposal_path, },
    )
    let res_id = match bound_reply.subject {
      Bound(id~, at~) => {
        assert_eq(at, InWorkspace(path=proposal_path))
        id
      }
      Unbound(..) => fail("expected Bound subject after comment")
    }
    let plain_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: "docs/plain.md", },
    )
    assert_eq(
      plain_reply.subject,
      Unbound(at=InWorkspace(path="docs/plain.md")),
    )
    assert_eq(comments.meta("resources.jsonl"), resources_before)
    assert_eq(comments.meta("comments.jsonl"), comments_before)

    // Move proposal to archive path: read_resource_view resolves the same ResourceId without writing.
    comments.write(archived_path, proposal_text)
    @fs.remove(comments.at(proposal_path))
    let moved_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: archived_path, },
    )
    assert_eq(
      moved_reply.subject,
      Bound(id=res_id, at=InWorkspace(path=archived_path)),
    )
    assert_eq(moved_reply.problems, [])
    assert_eq(comments.meta("resources.jsonl"), resources_before)
    assert_eq(comments.meta("comments.jsonl"), comments_before)

    // Present v0.9.0 notes.jsonl does not stop read_resource_view.
    comments.write(".mission-control/notes.jsonl", "{\"v\":1}\n")
    let with_notes_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: archived_path, },
    )
    assert_eq(
      with_notes_reply.subject,
      Bound(id=res_id, at=InWorkspace(path=archived_path)),
    )
    assert_eq(with_notes_reply.problems, [])
    assert_eq(comments.meta("resources.jsonl"), resources_before)
    assert_eq(comments.meta("comments.jsonl"), comments_before)
  })
}

///|
async test "read_resource_view handles symlinked binding log as Unbound with InputNotUsed problem" {
  with_comments(async fn(comments) {
    comments.write("docs/guide.md", "# Guide\n\n## Purpose\n\nGoals.\n")
    let outside = below(comments.folder, "outside_log.jsonl")
    @fs.write_file(outside, "")
    @fs.mkdir(comments.at(".mission-control"))
    // Windows without the privilege of a link cannot make the linked log.
    if !file_link(outside, comments.at(".mission-control/resources.jsonl")) {
      return
    }
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: "docs/guide.md", },
    )
    assert_eq(reply.subject, Unbound(at=InWorkspace(path="docs/guide.md")))
    assert_true(reply.parts.length() > 0)
    assert_eq(reply.problems.length(), 1)
    match reply.problems[0] {
      InputNotUsed(path~, ..) =>
        assert_eq(path, ".mission-control/resources.jsonl")
      NoOutline(..) => fail("expected InputNotUsed for symlinked binding log")
    }
  })
}

///|
async test "read_resource_view handles all five openspec/ears.yaml lexicon cases" {
  let spec_path = "openspec/specs/app/release/spec.md"
  let spec_text =
    #|# Release Specification
    #|
    #|## Purpose
    #|
    #|Release rules.
    #|
    #|## Requirements
    #|
    #|### Requirement: Release gate
    #|WHEN a score is below the floor, the gate SHALL fail.
    #|Mission Control SHALL publish one version.
    #|
    #|#### Scenario: Release
    #|- **WHEN** a release runs
    #|- **THEN** it checks the floor
    #|
  // 1. Absent lexicon -> expected-system, no problem.
  with_comments(async fn(comments) {
    comments.write(spec_path, spec_text)
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    assert_eq(reply.problems, [])
    let problems = reply.facts
      .iter()
      .filter(f => f.key == "ears-problem")
      .map(f => f.value)
      .collect()
    assert_eq(problems, ["expected-system"])
  })

  // 2. Valid lexicon -> Mission Control sentence parses as ubiquitous, no problem.
  with_comments(async fn(comments) {
    comments.write(spec_path, spec_text)
    comments.write("openspec/ears.yaml", "systems:\n  - Mission Control\n")
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    assert_eq(reply.problems, [])
    let sentence_patterns = reply.facts
      .iter()
      .filter(f => f.target is Within(..) && f.key == "ears-pattern")
      .map(f => f.value)
      .collect()
    assert_eq(sentence_patterns, ["event-driven", "ubiquitous"])
  })

  // 3. Invalid YAML lexicon -> full outline, all non-EARS facts, event-driven +
  //    roles on sentence 1, expected-system + no roles on sentence 2, one
  //    InputNotUsed problem naming openspec/ears.yaml.
  with_comments(async fn(comments) {
    comments.write(spec_path, spec_text)
    comments.write("openspec/ears.yaml", "systems: [unclosed\n")
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    assert_eq(reply.problems.length(), 1)
    match reply.problems[0] {
      InputNotUsed(path~, ..) => assert_eq(path, "openspec/ears.yaml")
      NoOutline(..) => fail("expected InputNotUsed for invalid lexicon")
    }
    assert_true(reply.parts.length() > 0)
    // Non-EARS facts intact: Purpose, Requirement, Scenario, Clause.
    assert_true(
      reply.facts.iter().any(f => f.key == "type" && f.value == "Purpose"),
    )
    assert_true(
      reply.facts.iter().any(f => f.key == "name" && f.value == "Release gate"),
    )
    assert_true(
      reply.facts.iter().any(f => f.key == "name" && f.value == "Release"),
    )
    assert_true(
      reply.facts.iter().any(f => f.key == "keyword" && f.value == "WHEN"),
    )
    // Sentence 1 has event-driven + 4 roles; sentence 2 has expected-system + 0 roles.
    let doc_text = @text.document_text(spec_text)
    let sent_patterns = reply.facts
      .iter()
      .filter(f => f.target is Within(..) && f.key == "ears-pattern")
      .map(f => f.value)
      .collect()
    let sent_problems = reply.facts
      .iter()
      .filter(f => f.target is Within(..) && f.key == "ears-problem")
      .map(f => f.value)
      .collect()
    let role_slices : Array[(String, String)] = []
    for f in reply.facts {
      if f.target is Within(start~, end~, ..) && f.key == "ears-role" {
        let r = @text.TextRange(start~, end~)
        role_slices.push((doc_text.slice(r), f.value))
      }
    }
    assert_eq(sent_patterns, ["event-driven"])
    assert_eq(sent_problems, ["expected-system"])
    assert_eq(role_slices, [
      ("WHEN a score is below the floor", "trigger"),
      ("the gate", "system"),
      ("SHALL", "modal"),
      ("fail.", "response"),
    ])
  })

  // 4. Symlinked lexicon escaping workspace -> InputNotUsed naming openspec/ears.yaml.
  with_comments(async fn(comments) {
    comments.write(spec_path, spec_text)
    let outside = below(comments.folder, "outside_ears.yaml")
    @fs.write_file(outside, "systems:\n  - Mission Control\n")
    // Only this case returns when Windows refuses the link; case 5 still runs.
    if !file_link(outside, comments.at("openspec/ears.yaml")) {
      return
    }
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    assert_eq(reply.problems.length(), 1)
    match reply.problems[0] {
      InputNotUsed(path~, ..) => assert_eq(path, "openspec/ears.yaml")
      NoOutline(..) => fail("expected InputNotUsed for escaping lexicon")
    }
    // Escaping lexicon was NOT read, so Mission Control was NOT recognized.
    let problems = reply.facts
      .iter()
      .filter(f => f.key == "ears-problem")
      .map(f => f.value)
      .collect()
    assert_eq(problems, ["expected-system"])
  })

  // 5. 3 MiB lexicon -> InputNotUsed naming openspec/ears.yaml and 2 MiB.
  with_comments(async fn(comments) {
    comments.write(spec_path, spec_text)
    comments.write("openspec/ears.yaml", " ".repeat(3 * 1024 * 1024))
    let reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    assert_eq(reply.problems.length(), 1)
    match reply.problems[0] {
      InputNotUsed(path~, reason~) => {
        assert_eq(path, "openspec/ears.yaml")
        assert_true(reason.contains("2 MiB"))
      }
      NoOutline(..) => fail("expected InputNotUsed for oversized lexicon")
    }
  })
}

///|
async test "read_resource_view preserves exact origins for guide frontmatter and deduplicated Purpose" {
  with_comments(async fn(comments) {
    comments.write(
      "docs/guide.md", "---\ntype: Guide\n---\n# Guide\n\n## Purpose\n\nGoals.\n",
    )
    let guide_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: "docs/guide.md", },
    )
    let type_guide = guide_reply.facts
      .iter()
      .filter(f => f.target is Whole && f.key == "type" && f.value == "Guide")
      .collect()
    let type_purpose = guide_reply.facts
      .iter()
      .filter(f => {
        f.target is Part(..) && f.key == "type" && f.value == "Purpose"
      })
      .collect()
    assert_eq(type_guide.length(), 1)
    assert_eq(type_guide[0].origins, [OfResource])
    assert_eq(type_purpose.length(), 1)
    assert_eq(type_purpose[0].origins, [BuiltIn])

    // Specification with ## Purpose (classified by both base pack and openspec profile):
    // appears once with single origin BuiltIn.
    let spec_path = "openspec/specs/app/guide/spec.md"
    comments.write(spec_path, "# Spec\n\n## Purpose\n\nGoals.\n")
    let spec_reply : @app.ResourceViewReply = comments.call(
      @app.read_resource_view,
      { workspace: comments.workspace, path: spec_path, },
    )
    let spec_purpose = spec_reply.facts
      .iter()
      .filter(f => {
        f.target is Part(..) && f.key == "type" && f.value == "Purpose"
      })
      .collect()
    assert_eq(spec_purpose.length(), 1)
    assert_eq(spec_purpose[0].origins, [BuiltIn])
  })
}
