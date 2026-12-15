///|
test "context and exact subject survive journal replay and a deferred claim still requires a person" {
  @expect.for_all(
    (seed : UInt32) => {
      let id = @evidence.Reference("item-\{seed}")
      let editor = @evidence.Author::{ issuer: id, subject: id, }
      let project = @app.ProjectId("urn:mc:proj:host-\{seed}")
      let scope = @app.ProjectId("urn:mc:proj:subject-\{seed}")
      let subjects : ReadOnlyArray[@evidence.Subject] = [
        General,
        Project(id),
        Component(id),
        Capability(id),
        Journey(id),
        Workflow(id),
        Practice(id),
        Intent(id),
        Product(@app.RunProductRef(id.text)),
        Run(@app.LiveRunId(id.text)),
        Work(@app.WorkItemRef(id.text)),
        Step({
          run: @app.LiveRunId(id.text),
          stage: @app.WireStageId("review"),
          step: @app.WireStepId("verify"),
        }),
      ]
      for subject in subjects {
        let key : @evidence.Key = {
          project,
          source: if seed % 2U == 0U {
            Agent(editor)
          } else {
            Person(editor)
          },
          subject,
          occurrence: id,
        }
        let record : @evidence.Record = {
          key,
          at: @app.UnixMillis::zero(),
          trial: None,
          evidence: id,
          fact: Reported(
            @evidence.Feedback("Original\nwording", supporting=[id], capture={
              context: Some("Plan"),
              scope: Some(scope),
              build: Some(id),
              environment: Some(id),
            }),
          ),
        }
        let observation = @improvements.Observation(
          @json.from_json(ToJson::to_json(record)),
        )
        @expect.expect(observation.record).to_equal(record)
        @expect.expect(
          @improvements.additions(project, [observation], [observation]).length(),
        ).to_equal(0)
        let claim = @improvements.propose([], id, id, [key], editor, Person)
        let next = @evidence.Reference("next-\{seed}")
        let deferred = @improvements.decide(
          [claim],
          id,
          Defer,
          Some(editor),
          next,
        )
        @expect.expect(deferred[0].status).to_equal(Deferred)
        let denied = try {
          ignore(@improvements.decide(deferred, id, Accept, None, next))
          false
        } catch {
          @evidence.Conflict => true
          err => raise err
        }
        @expect.expect(denied).to_equal(true)
        @expect.expect(
          @improvements.decide(deferred, id, Accept, Some(editor), next)[0].status,
        ).to_equal(Accepted)
      }
    },
    seed=11906,
    count=64,
    max_size=32,
    max_shrinks=48,
  )
}

///|
test "reports and observations made before feedback context remain readable" {
  let old : @evidence.Feedback = @json.from_json({
    "text": "The old wording",
    "supporting": ["issue"],
  })
  @expect.expect(old.capture).to_equal(None)
  @expect.expect(old.supporting[0].text).to_equal("issue")
  let report : @app.ImprovementReport = @json.from_json({
    "schema_version": 1,
    "project": "urn:mc:proj:older",
    "operation": "overview",
    "request": "read",
    "preview": Json::null(),
    "rows": [],
  })
  @expect.expect(report.feedback.length()).to_equal(0)
}
