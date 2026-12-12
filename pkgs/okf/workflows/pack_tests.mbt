// The run of the tests of a pack (PACK-4).

///|
/// One difference between a test of a pack and the evaluation.
#derive(Eq, Debug)
pub(all) enum TestFailure {
  /// The status of the kind is not the expected status.
  StatusDiffers(
    test_name~ : String,
    list~ : ContractList,
    kind~ : ArtifactKind,
    expected~ : ContractStatus,
    actual~ : ContractStatus,
  )
  /// The test expects a status for a kind that the list of the stage does not
  /// have, or that is waived.
  KindNotInContract(
    test_name~ : String,
    list~ : ContractList,
    kind~ : ArtifactKind,
  )
  /// The workflow does not have the stage of the test, or the stage is off.
  TestStageNotInWorkflow(test_name~ : String, stage~ : StageId)
}

///|
/// A sentence for the difference.
pub fn TestFailure::message(self : TestFailure) -> String {
  match self {
    StatusDiffers(test_name~, list~, kind~, expected~, actual~) =>
      "test `\{test_name}`: `\{kind.pack_text()}` of `\{list.key()}` has the status \{actual.key()}, and the test expects \{expected.key()}"
    KindNotInContract(test_name~, list~, kind~) =>
      "test `\{test_name}`: `\{list.key()}` of the stage has no entry `\{kind.pack_text()}`"
    TestStageNotInWorkflow(test_name~, stage~) =>
      "test `\{test_name}`: the workflow does not have the stage `\{stage}`, or the stage is off"
  }
}

///|
/// An IRI that the library makes from parts that are valid by construction.
fn mechanical_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => abort("a mechanical workflow IRI must be valid: \{text}")
  }
}

///|
/// Runs tests of a pack in an effective workflow, and gives each difference.
/// Each test is for one work item. A fact with `stale` is not valid at the
/// time of the test. Each kind of the contract is tracked, but not a kind that
/// the test lists as not tracked.
pub fn run_tests(
  workflow : EffectiveWorkflow,
  tests : ArrayView[PackTest],
) -> Array[TestFailure] {
  let work_item = mechanical_iri("urn:mc:workflow-test:item")
  let observed = @okf.Instant::of_millis(0L)
  let stale_at = @okf.Instant::of_millis(500L)
  let time = @okf.Instant::of_millis(1000L)
  let failures : Array[TestFailure] = []
  for test_case in tests {
    guard workflow.stage(test_case.stage) is Some(stage) && stage.enabled else {
      failures.push(
        TestStageNotInWorkflow(test_name=test_case.name, stage=test_case.stage),
      )
      continue
    }
    let facts : Array[ArtifactFact] = []
    for i, fact in test_case.facts {
      facts.push({
        artifact: mechanical_iri("urn:mc:workflow-test:artifact:\{i}"),
        kind: fact.kind,
        work_item,
        producer: fact.producer,
        origin: BuiltIn,
        observed,
        valid_until: if fact.stale {
          Some(stale_at)
        } else {
          None
        },
      })
    }
    let tracked : Array[ArtifactKind] = []
    for list in [stage.requires, stage.produces] {
      for entry in list {
        if !test_case.not_tracked.contains(entry.kind) &&
          !tracked.contains(entry.kind) {
          tracked.push(entry.kind)
        }
      }
    }
    guard workflow.evaluate(
        test_case.stage,
        work_item~,
        facts~,
        tracked~,
        time~,
      )
      is Evaluated(statuses) else {
      continue
    }
    let lists : Array[
      (ContractList, ReadOnlyArray[(ArtifactKind, ContractStatus)]),
    ] = [
      (Requires, test_case.expect_requires),
      (Produces, test_case.expect_produces),
    ]
    for pair in lists {
      let (list, expected) = pair
      for expectation in expected {
        let (kind, status) = expectation
        match statuses.entries(list).iter().find_first(s => s.kind == kind) {
          Some(found) =>
            if found.status != status {
              failures.push(
                StatusDiffers(
                  test_name=test_case.name,
                  list~,
                  kind~,
                  expected=status,
                  actual=found.status,
                ),
              )
            }
          None =>
            failures.push(
              KindNotInContract(test_name=test_case.name, list~, kind~),
            )
        }
      }
    }
  }
  failures
}

///|
/// Runs the tests of a definition in the effective workflow of that
/// definition with no other layer.
pub fn Definition::run_tests(self : Definition) -> Array[TestFailure] {
  run_tests(self.effective(), self.tests.iter().collect())
}
