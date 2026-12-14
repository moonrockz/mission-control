///|
fn ex_name(text : String) -> @extension.ExtensionName {
  @extension.ExtensionName(text) catch {
    _ => abort("valid extension name: \{text}")
  }
}

///|
fn ex_label(text : String) -> @okf.BundleLabel {
  @okf.BundleLabel(text) catch {
    _ => abort("valid bundle label: \{text}")
  }
}

///|
/// A call port whose guest counts its calls in its own memory: each reply is
/// the number of the call. The test stops it with `stop`.
priv struct CountingPort {
  mut calls : Int32
  mut stop : @extension.StopReason?
  /// The calls of each port of the source, in one place.
  total : Ref[Int32]
}

///|
impl @extension.ExtensionPort for CountingPort with fn call(
  self,
  _export_name,
  _request,
) {
  if self.stop is Some(reason) {
    raise Stopped(reason)
  }
  self.calls += 1
  self.total.val += 1
  @utf8.encode(self.calls.to_string())
}

///|
impl @extension.ExtensionPort for CountingPort with fn stop_reason(self) {
  self.stop
}

///|
/// A source that counts the sets that it opens and its questions. A name of
/// `loaded` gets a new counting port at each question, a name of `unavailable`
/// has its reason, and no other name has a declaration.
priv struct CountingSource {
  loaded : Array[String]
  unavailable : Array[(String, @extension.UnavailableReason)]
  opened : Ref[Int32]
  questions : Array[String]
  ports : Array[CountingPort]
  total : Ref[Int32]
}

///|
fn CountingSource::new(
  loaded~ : Array[String] = [],
  unavailable~ : Array[(String, @extension.UnavailableReason)] = [],
) -> CountingSource {
  {
    loaded,
    unavailable,
    opened: Ref(0),
    questions: [],
    ports: [],
    total: Ref(0),
  }
}

///|
fn CountingSource::source(self : CountingSource) -> @packs.ExtensionSource {
  @packs.ExtensionSource(() => {
    self.opened.val += 1
    @extension.ExtensionSet(name => {
      self.questions.push(name.as_str())
      if self.loaded.contains(name.as_str()) {
        let port : CountingPort = { calls: 0, stop: None, total: self.total, }
        self.ports.push(port)
        Some(Loaded(port))
      } else {
        self.unavailable
        .iter()
        .find_first(pair => pair.0 == name.as_str())
        .map(pair => @extension.ExtensionState::Unavailable(pair.1))
      }
    })
  })
}

///|
fn ex_use(name : String, layer : @packs.LayerOrigin) -> @packs.ExtensionUse {
  @packs.ExtensionUse(ex_name(name), layer)
}

///|
fn ex_plan(
  source : CountingSource,
  uses : Array[@packs.ExtensionUse],
  layers~ : Array[@packs.Layer] = [],
  scope? : Array[@okf.BundleLabel],
) -> @packs.RulePlan {
  match scope {
    Some(scope) =>
      @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(),
        layers,
        extensions=source.source(),
        extension_uses=uses,
        scope~,
      )
    None =>
      @packs.RulePlan::merge(
        [],
        @packs.PolicyLayer(),
        layers,
        extensions=source.source(),
        extension_uses=uses,
      )
  }
}

///|
/// What a planned rule does, in a form that two plans can compare.
fn ex_rules(
  rules : ReadOnlyArray[@packs.PlannedRule],
) -> Array[
  (
    @knowledge.RuleName,
    @knowledge.Severity,
    @knowledge.Points,
    Bool,
    ReadOnlyArray[@packs.LayerStep],
  ),
] {
  rules
  .iter()
  .map(rule => {
    (rule.name, rule.severity, rule.weight, rule.active(), rule.steps())
  })
  .collect()
}

///|
fn ex_export() -> @extension.ExportName {
  @extension.ExportName(function="check", version=1) catch {
    _ => abort("valid export name")
  }
}

///|
/// The reply of a call, or the name of each other end.
fn ex_call(
  plan : @packs.RulePlan,
  name : String,
  layer : @packs.LayerOrigin,
  bundle : String,
) -> String {
  match
    plan.call_extension(
      ex_name(name),
      layer,
      ex_label(bundle),
      ex_export(),
      b"{}",
    ) {
    OutOfScope => "out of scope"
    NoPort => "no port"
    Stopped => "stopped"
    Replied(reply) => @utf8.decode_lossy(reply)
    Failed(_) => "failed"
  }
}

///|
test "Extensions that a rule plan uses: one extension that is loaded and one that is not" {
  let source = CountingSource::new(loaded=["team-notes"], unavailable=[
    ("team-score", NoHost),
  ])
  let plan = ex_plan(source, [
    ex_use("team-score", PolicyRoot),
    ex_use("team-notes", PolicyRoot),
  ])
  @expect.expect_all(s => {
    s
    .expect(
      plan
      .extensions()
      .map(planned => (planned.name.as_str(), planned.availability())),
    )
    .to_equal([("team-notes", Available), ("team-score", NotAvailable(NoHost))])
    s.expect(source.opened.val).to_equal(1)
    s.expect(source.questions).to_equal(["team-notes", "team-score"])
  })
}

///|
test "Extensions that a rule plan uses: source without extensions" {
  let plain = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(),
    [],
  )
  let source = CountingSource::new(loaded=["team-notes"])
  let with_source = @packs.RulePlan::merge(
    [@knowledge.advisory()],
    @packs.PolicyLayer(),
    [],
    extensions=source.source(),
  )
  @expect.expect_all(s => {
    s.expect(plain.extensions().length()).to_equal(0)
    s.expect(with_source.extensions().length()).to_equal(0)
    s.expect(ex_rules(with_source.rules())).to_equal(ex_rules(plain.rules()))
    s
    .expect(ex_rules(with_source.merge_rules()))
    .to_equal(ex_rules(plain.merge_rules()))
    s.expect(with_source.problems()).to_equal(plain.problems())
    s.expect(with_source.issues()).to_equal(plain.issues())
    s.expect(with_source.plan_problems()).to_equal(plain.plan_problems())
    s.expect(plain.plan_problems()).to_equal([])
    s.expect(source.opened.val).to_equal(0)
    s.expect(source.questions).to_equal([])
  })
}

///|
test "Extensions that a rule plan uses: extension without a declaration" {
  let source = CountingSource::new()
  let plan = ex_plan(source, [ex_use("team-links", PolicyRoot)])
  @expect.expect_all(s => {
    s
    .expect(plan.extensions().map(planned => planned.availability()))
    .to_equal([NotDeclared])
    s
    .expect(plan.unusable_extensions())
    .to_equal([NotUsable(ex_name("team-links"), NotDeclared)])
    s
    .expect(ex_call(plan, "team-links", PolicyRoot, "design"))
    .to_equal("no port")
  })
}

///|
test "Call ports of a rule plan: policy root and a bundle use one extension" {
  let design = @packs.LayerOrigin::BundleLayer(ex_label("design"))
  let source = CountingSource::new(loaded=["team-facts"])
  let plan = ex_plan(
    source,
    [ex_use("team-facts", design), ex_use("team-facts", PolicyRoot)],
    layers=[@packs.Layer::bundle(ex_label("design"))],
  )
  let replies = []
  for _ in 0..<3 {
    replies.push(ex_call(plan, "team-facts", design, "design"))
  }
  replies.push(ex_call(plan, "team-facts", PolicyRoot, "design"))
  @expect.expect_all(s => {
    // The guest of the call for the policy root counts one call.
    s.expect(replies).to_equal(["1", "2", "3", "1"])
    s.expect(source.opened.val).to_equal(2)
    s.expect(source.questions).to_equal(["team-facts", "team-facts"])
    s
    .expect(plan.extensions().map(planned => planned.layer))
    .to_equal([PolicyRoot, design])
  })
}

///|
test "Call ports of a rule plan: two rule plans" {
  let source = CountingSource::new(loaded=["team-facts"])
  let first = ex_plan(source, [ex_use("team-facts", PolicyRoot)])
  let second = ex_plan(source, [ex_use("team-facts", PolicyRoot)])
  let replies = [
    ex_call(first, "team-facts", PolicyRoot, "design"),
    ex_call(first, "team-facts", PolicyRoot, "design"),
    ex_call(second, "team-facts", PolicyRoot, "design"),
  ]
  @expect.expect_all(s => {
    s.expect(source.questions).to_equal(["team-facts", "team-facts"])
    s.expect(source.ports.length()).to_equal(2)
    s.expect(replies).to_equal(["1", "2", "1"])
  })
}

///|
test "Call ports of a rule plan: one question for a pair that the caller names two times" {
  let source = CountingSource::new(loaded=["team-facts"])
  let plan = ex_plan(source, [
    ex_use("team-facts", PolicyRoot),
    ex_use("team-facts", PolicyRoot),
  ])
  @expect.expect_all(s => {
    s.expect(source.questions).to_equal(["team-facts"])
    s.expect(plan.extensions().length()).to_equal(1)
  })
}

///|
test "Call ports of a rule plan: extension that no rule layer uses" {
  let source = CountingSource::new(loaded=["team-notes", "team-score"])
  let plan = ex_plan(source, [ex_use("team-notes", PolicyRoot)])
  @expect.expect_all(s => {
    s.expect(source.questions).to_equal(["team-notes"])
    s
    .expect(ex_call(plan, "team-score", PolicyRoot, "design"))
    .to_equal("no port")
    // A port is for the calls of its rule layer only.
    s
    .expect(
      ex_call(plan, "team-notes", BundleLayer(ex_label("design")), "design"),
    )
    .to_equal("no port")
    s.expect(source.total.val).to_equal(0)
  })
}

///|
test "Scope of the extension calls of a rule plan: knowledge of five bundles" {
  let bundles = ["api", "design", "ops", "research", "web"]
  let source = CountingSource::new(loaded=["team-checks"])
  // The rule of the policy root selects one document, in the bundle `ops`.
  let outcomes = bundles.map(bundle => {
    let plan = ex_plan(source, [ex_use("team-checks", PolicyRoot)], scope=[
      ex_label(bundle),
    ])
    ex_call(plan, "team-checks", PolicyRoot, "ops")
  })
  @expect.expect_all(s => {
    s
    .expect(outcomes)
    .to_equal([
      "out of scope", "out of scope", "1", "out of scope", "out of scope",
    ])
    s.expect(source.total.val).to_equal(1)
  })
}

///|
test "Scope of the extension calls of a rule plan: plan without a scope" {
  let source = CountingSource::new(loaded=["team-checks"])
  let plan = ex_plan(source, [ex_use("team-checks", PolicyRoot)])
  let outcomes = [
    ex_call(plan, "team-checks", PolicyRoot, "design"),
    ex_call(plan, "team-checks", PolicyRoot, "ops"),
  ]
  @expect.expect_all(s => {
    s.expect(plan.scope()).to_equal(None)
    s.expect(outcomes).to_equal(["1", "2"])
    s.expect(source.total.val).to_equal(2)
  })
}

///|
test "Extension that the host stopped: a stopped call gives no result" {
  let source = CountingSource::new(loaded=["team-checks"])
  let plan = ex_plan(source, [ex_use("team-checks", PolicyRoot)])
  let before = ex_call(plan, "team-checks", PolicyRoot, "ops")
  source.ports[0].stop = Some(FailedCalls)
  let after = ex_call(plan, "team-checks", PolicyRoot, "ops")
  @expect.expect_all(s => {
    s.expect(before).to_equal("1")
    s.expect(after).to_equal("stopped")
    s.expect(source.total.val).to_equal(1)
    s
    .expect(plan.stopped_extensions())
    .to_equal([PortStopped(ex_name("team-checks"), PolicyRoot, FailedCalls)])
    s
    .expect(plan.plan_problems())
    .to_equal([
      @packs.PlanProblem(
        file="extension team-checks",
        reason="the host stopped it in the configuration: four of its calls failed",
      ),
    ])
  })
}

///|
test "Extension that the host stopped: a second plan of the same rule sources reports the stops of the first plan" {
  let design = @packs.LayerOrigin::BundleLayer(ex_label("design"))
  let source = CountingSource::new(loaded=["team-checks"])
  let uses = [ex_use("team-checks", PolicyRoot), ex_use("team-checks", design)]
  let layers = [@packs.Layer::bundle(ex_label("design"))]
  let root_stop = @packs.ExtensionProblem::PortStopped(
    ex_name("team-checks"),
    PolicyRoot,
    FailedCalls,
  )
  let design_stop = (reason : @extension.StopReason) => {
    @packs.ExtensionProblem::PortStopped(ex_name("team-checks"), design, reason)
  }
  // The ports of the first plan are `ports[0]` for the policy root and
  // `ports[1]` for the bundle layer, and the second plan has the next two.
  let first = ex_plan(source, uses, layers~)
  source.ports[1].stop = Some(TotalTime)
  let second = ex_plan(source, uses, layers~)
  let reports = second.with_stops_of(first)
  let alone = second.stopped_extensions()
  let of_first = reports.stopped_extensions()
  // The plan keeps the reasons as values: a later stop of a port of the first
  // plan changes nothing, and the port of the second plan for that pair still
  // gives a reply. The pair that the first plan stopped before gets no call.
  source.ports[0].stop = Some(FailedCalls)
  let after_late_stop = reports.stopped_extensions()
  let call = ex_call(reports, "team-checks", PolicyRoot, "design")
  let stopped_call = ex_call(reports, "team-checks", design, "design")
  let calls_of_stopped_pair = source.ports[3].calls
  // The second plan alone has no stop, so it calls its own port for that pair.
  let alone_call = ex_call(second, "team-checks", design, "design")
  // A stop of a port of the second plan itself is in the same list.
  source.ports[2].stop = Some(FailedCalls)
  let with_own = reports.stopped_extensions()
  // One problem for a pair that both plans stopped, with the reason of the
  // port of the plan itself.
  source.ports[3].stop = Some(FailedCalls)
  let same_pair = reports.stopped_extensions()
  @expect.expect_all(s => {
    s.expect(source.ports.length()).to_equal(4)
    s.expect(alone).to_equal([])
    s.expect(of_first).to_equal([design_stop(TotalTime)])
    s.expect(after_late_stop).to_equal([design_stop(TotalTime)])
    s.expect(call).to_equal("1")
    s.expect(stopped_call).to_equal("stopped")
    s.expect(calls_of_stopped_pair).to_equal(0)
    s.expect(alone_call).to_equal("1")
    s.expect(with_own).to_equal([root_stop, design_stop(TotalTime)])
    s.expect(same_pair).to_equal([root_stop, design_stop(FailedCalls)])
    // The same stops two times give each problem one time.
    s
    .expect(
      reports.with_stops_of(first).with_stops_of(reports).stopped_extensions(),
    )
    .to_equal(same_pair)
    s
    .expect(reports.plan_problems().map(problem => problem.reason))
    .to_equal([
      "the host stopped it in the configuration: four of its calls failed", "the host stopped it in the bundle design: four of its calls failed",
    ])
  })
}

///|
test "Extension of a rule plan that is unavailable: one problem for an extension of two rule layers" {
  let design = @packs.LayerOrigin::BundleLayer(ex_label("design"))
  let source = CountingSource::new(unavailable=[
    ("team-notes", NoPermit("the user configuration does not have the permit")),
  ])
  let plan = ex_plan(
    source,
    [ex_use("team-notes", PolicyRoot), ex_use("team-notes", design)],
    layers=[@packs.Layer::bundle(ex_label("design"))],
  )
  @expect.expect_all(s => {
    s.expect(plan.extensions().length()).to_equal(2)
    s.expect(plan.unusable_extensions().length()).to_equal(1)
    s
    .expect(plan.plan_problems())
    .to_equal([
      @packs.PlanProblem(
        file="extension team-notes",
        reason="the user configuration does not have the permit",
      ),
    ])
  })
}
