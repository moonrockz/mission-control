///|
test "StepId accepts 1..64 lower-case names starting with a letter and rejects boundary violations" {
  let one = @workflows.StepId("a")
  let sixty_four = @workflows.StepId("a" + "b".repeat(63))
  let dashed = @workflows.StepId("adversarial-review-1")
  @expect.expect_all(s => {
    s.expect(one.to_string(), label="len 1").to_equal("a")
    s.expect(sixty_four.to_string().length(), label="len 64").to_equal(64)
    s
    .expect(dashed.to_string(), label="dashed")
    .to_equal("adversarial-review-1")
  })
  let bad = [
    "",
    "1step",
    "-step",
    "Step",
    "step_one",
    "step one",
    "a" + "b".repeat(64),
  ]
  for text in bad {
    let err : @workflows.WorkflowValueError? = try
      @workflows.StepId(text)
    catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    @expect.expect(err, label=text).to_equal(Some(InvalidStepId(text)))
  }
}

///|
test "GateId accepts 1..64 lower-case names starting with a letter and rejects boundary violations" {
  let ready = @workflows.GateId("ready")
  let sixty_four = @workflows.GateId("g" + "0".repeat(63))
  @expect.expect_all(s => {
    s.expect(ready.to_string(), label="ready").to_equal("ready")
    s.expect(sixty_four.to_string().length(), label="len 64").to_equal(64)
  })
  let bad = [
    "",
    "0ready",
    "-ready",
    "Ready",
    "Ready Gate",
    "ready_gate",
    "g" + "0".repeat(64),
  ]
  for text in bad {
    let err : @workflows.WorkflowValueError? = try
      @workflows.GateId(text)
    catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    @expect.expect(err, label=text).to_equal(Some(InvalidGateId(text)))
  }
}

///|
test "Role resolves local names in role_namespace, accepts absolute IRIs, and rejects invalid text" {
  let local_role = @workflows.Role("product-owner")
  let external_role = @workflows.Role(
    "https://example.org/roles#compliance-officer",
  )
  let from_iri = @workflows.Role::of_iri(
    iri("https://mission-control.local/ns/role#security-reviewer"),
  )
  @expect.expect_all(s => {
    s
    .expect(local_role.to_string(), label="local IRI")
    .to_equal("https://mission-control.local/ns/role#product-owner")
    s
    .expect(local_role.pack_text(), label="local pack_text")
    .to_equal("product-owner")
    s
    .expect(local_role.default_label(), label="local default_label")
    .to_equal("Product owner")
    s
    .expect(external_role.to_string(), label="external IRI")
    .to_equal("https://example.org/roles#compliance-officer")
    s
    .expect(external_role.pack_text(), label="external pack_text")
    .to_equal("https://example.org/roles#compliance-officer")
    s
    .expect(external_role.default_label(), label="external default_label")
    .to_equal("Compliance officer")
    s
    .expect(from_iri.pack_text(), label="of_iri pack_text")
    .to_equal("security-reviewer")
  })
  let bad = ["", "Product Owner", "product_owner", "Not An Iri", "   "]
  for text in bad {
    let err : @workflows.WorkflowValueError? = try @workflows.Role(text) catch {
      e => Some(e)
    } noraise {
      _ => None
    }
    @expect.expect(err, label=text).to_equal(Some(InvalidRole(text)))
  }
}
