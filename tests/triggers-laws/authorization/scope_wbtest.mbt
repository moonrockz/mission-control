///|
test "effective action policy always preserves stricter limits and destination identity" {
  // Shrinking the unsigned seed leaves a valid role and two distinct projects.
  @expect.for_all(
    (seed : UInt32) => {
      let worker : @auth.Principal = {
        kind: Agent,
        issuer: @auth.Issuer::parse("host"),
        subject: @auth.Subject::parse("worker"),
      }
      let tenant = @auth.Tenant::parse("team")
      let project = @app.ProjectId("urn:mc:proj:a-\{seed}")
      let other = @app.ProjectId("urn:mc:proj:b-\{seed}")
      let id = @execution.Reference("trigger-\{seed}")
      let destination = @execution.Reference("delivery-manager")
      let key = @policy.resource(tenant, project, Trigger(id))
      @expect.expect(key == @policy.resource(tenant, other, Trigger(id))).to_equal(
        false,
      )
      @expect.expect(key == @policy.resource(tenant, project, Repository(id))).to_equal(
        false,
      )
      let modes : Array[@execution.Policy] = [
        Automatic,
        Notify,
        Approval,
        Prohibited,
      ]
      let declared = (seed % 4U).reinterpret_as_int()
      let owner = (seed / 4U % 4U).reinterpret_as_int()
      let cases : Array[(@execution.Action, @policy.Capability, Int32)] = [
        (RunCheck(destination), ReadOnly, 0),
        (EnlistAgent(destination), BudgetedVerdict, 0),
        (CreateActionItem("Review"), ReadOnly, 0),
        (EnlistAgent(destination), ReadOnly, 1),
        (RunCheck(destination), WorkspaceWrite, 2),
        (OpenIssue(destination, "Report"), ReadOnly, 2),
        (DraftImprovement(id), ReadOnly, 2),
        (DraftImprovement(id), Forbidden, 3),
        (RunCheck(destination), Forbidden, 3),
        (OpenIssue(destination, "Report"), BudgetedVerdict, 3),
      ]
      for (action, capability, level) in cases {
        let rule = @execution.Rule(
          id~,
          revision=id,
          source=id,
          action~,
          policy=modes[declared],
          cooldown_ms=0L,
        )
        let request : @execution.Request = {
          id,
          run: @app.LiveRunId("run"),
          workflow: id,
          binding_generation: 1L,
          rule,
          conditions: Match,
          observation: {
            observed: @app.UnixMillis::zero(),
            occurrence: id,
            inputs: [],
            event: Active,
            cause: Independent,
          },
        }
        let scope = @policy.Scope(tenant~, project~, request~, worker~, limits={
          capability,
          floor: modes[owner],
          arguments: @app.RevisionId("a".repeat(64)),
          disclosure: None,
        })
        let minimum = if declared > owner { declared } else { owner }
        let expected = if minimum > level { minimum } else { level }
        @expect.expect(scope.policy()).to_equal(Some(modes[expected]))
      }
    },
    seed=11841,
    count=96,
    max_size=24,
    max_shrinks=48,
  )
}

///|
test "a revoked exception never comes back after replay and clock changes" {
  @expect.for_all(
    (seed : UInt32) => {
      let now = @app.UnixMillis(
        (seed % 100000U).reinterpret_as_int().to_int64(),
      )
      let until = @app.UnixMillis(now.to_int64() + 100L)
      let run = @app.LiveRunId("run")
      let id = @execution.Reference("rule")
      let rule = @execution.Rule(
        id~,
        revision=id,
        source=id,
        action=RunCheck(id),
        policy=Approval,
        cooldown_ms=0L,
      )
      let owner = @app.RevisionId("1".repeat(64))
      let grant : @execution.Grant = {
        id: @app.RevisionId("2".repeat(64)),
        run,
        rule: id,
        revision: id,
        owner,
        actor: @app.RevisionId("3".repeat(64)),
        resource: @app.RevisionId("4".repeat(64)),
        scope: @app.RevisionId("5".repeat(64)),
        issued: now,
        expires: until,
      }
      let entries : Array[@execution.Event] = [
        Bound(run, id, 1L, [rule]),
        GrantChanged(Issued(grant)),
        GrantChanged(Revoked(grant.id, owner, now)),
      ]
      let events = entries.map(e => @execution.decode(@execution.encode(e)))
      let active = @execution.replay(events[:2])
      @expect.expect(active.active_grant(grant.scope, now)).to_equal(
        Some(grant),
      )
      @expect.expect(active.active_grant(grant.scope, until)).to_equal(None)
      let revoked = @execution.replay(events[:])
      @expect.expect(revoked.active_grant(grant.scope, now)).to_equal(None)
      try @execution.replay([..events, events[1]]) catch {
        InvalidTransition => ()
        err => raise err
      } noraise {
        _ => fail("reused revoked identity")
      }
    },
    seed=11842,
    count=64,
    max_size=32,
    max_shrinks=64,
  )
}

///|
test "an exact grant grants only its own operation, tenant and project" {
  let operations : Array[@policy.Operation] = [
    Inspect,
    Edit,
    Adopt,
    Evaluate,
    Delegate,
    Approve,
    Respond,
    ReadAudit,
    Pause,
    Resume,
    Observe,
    Disclose,
    RunCheck,
    EnlistAgent,
    CreateActionItem,
    OpenIssue,
    WriteWorkspace,
  ]
  let issuer = @auth.Issuer::parse("host")
  let audience = @auth.Audience::parse("triggers")
  let profile : @auth.Profile = { issuer, audience, }
  let actor : @auth.Principal = {
    issuer,
    kind: Person,
    subject: @auth.Subject::parse("editor"),
  }
  let caller = @auth.Verification::Verified(
    profile.from_verified(actor~, audience~, start=1L, expiry=100L),
  )
  let rights = operations.map(op => @auth.Entitlement::parse(op.name()))
  @expect.for_all(
    (seed : UInt32) => {
      let i = (seed % operations.length().reinterpret_as_uint()).reinterpret_as_int()
      let tenant = @auth.Tenant::parse("one")
      let project = @app.ProjectId("urn:mc:proj:selected-\{seed}")
      let other = @app.ProjectId("urn:mc:proj:other-\{seed}")
      let target = @policy.Target::Trigger(@execution.Reference("rule"))
      let resource = @policy.resource(tenant, project, target)
      let policy = @auth.Policy::new(
        profile,
        @auth.Revision::parse("grant"),
        entitlements=rights,
        resources=[(resource, None)],
        grants=[
          @auth.Grant::new(
            @auth.GrantId::parse("single"),
            actor~,
            resource~,
            entitlement=rights[i],
          ),
        ],
      )
      for
        (org, selected) in [
          (tenant, project),
          (tenant, other),
          (@auth.Tenant::parse("two"), project),
        ] {
        let ctx = @policy.Context(
          tenant=org,
          project=selected,
          owner=actor,
          owner_access=caller,
          authority=Current(policy),
          caller~,
          now=@app.UnixMillis(10000L),
        )
        for n, op in operations {
          @expect.expect(ctx.decide(op, target).allowed()).to_equal(
            n == i && selected == project && org == tenant,
          )
        }
      }
    },
    seed=11843,
    count=96,
    max_size=32,
    max_shrinks=48,
  )
}
