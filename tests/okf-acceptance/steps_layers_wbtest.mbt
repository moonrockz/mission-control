///|
/// The parts of one layer that a scenario gives.
struct LayerDraft {
  sources : Array[@packs.RuleSource]
  severities : Array[(@knowledge.RuleName, @knowledge.Severity)]
  disabled : Array[@knowledge.RuleName]
}

///|
fn LayerDraft::empty() -> LayerDraft {
  { sources: [], severities: [], disabled: [], }
}

///|
/// The layers of a scenario, and the plan after the merge.
struct LayerDrafts {
  root : LayerDraft
  overridable : Array[@knowledge.RuleName]
  trust_lower_facts : Array[@knowledge.RuleName]
  bundle : LayerDraft
  command_line : LayerDraft
  mut limits : @packs.RegoClassifierLimits
  mut plan : @packs.RulePlan?
}

///|
fn LayerDrafts::empty() -> LayerDrafts {
  {
    root: LayerDraft::empty(),
    overridable: [],
    trust_lower_facts: [],
    bundle: LayerDraft::empty(),
    command_line: LayerDraft::empty(),
    limits: @packs.RegoClassifierLimits::default(),
    plan: None,
  }
}

///|
fn LayerDrafts::layer(self : LayerDrafts, name : String) -> LayerDraft raise {
  match name {
    "configuration" => self.root
    "bundle" => self.bundle
    "command line" => self.command_line
    other => fail("no layer \{other}")
  }
}

///|
fn severity_named(text : String) -> @knowledge.Severity raise {
  match text {
    "error" => Error
    "warn" => Warning
    "info" => Info
    other => fail("no severity \{other}")
  }
}

///|
fn LayerDrafts::merge(
  self : LayerDrafts,
  label : @okf.BundleLabel,
) -> @packs.RulePlan {
  @packs.RulePlan::merge(
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @packs.PolicyLayer(
      sources=self.root.sources,
      severities=self.root.severities,
      disabled=self.root.disabled,
      overridable=self.overridable,
      trust_lower_facts=self.trust_lower_facts,
    ),
    [
      @packs.Layer::bundle(
        label,
        sources=self.bundle.sources,
        severities=self.bundle.severities,
        disabled=self.bundle.disabled,
      ),
      @packs.Layer::command_line(
        sources=self.command_line.sources,
        severities=self.command_line.severities,
        disabled=self.command_line.disabled,
      ),
    ],
    limits=self.limits,
  )
}

///|
fn OkfWorld::plan(self : OkfWorld) -> @packs.RulePlan raise {
  match self.layers.plan {
    Some(plan) => plan
    None => fail("this step needs merged rule layers")
  }
}

///|
fn configure_rule_layers(world : OkfWorld, setup : @moonspec.Setup) -> Unit {
  setup.given3("the {string} layer uses the rule pack {string}:", (
    layer : String,
    path : String,
    doc : @moonspec.DocString,
  ) => {
    world.layers.layer(layer).sources.push(
      PackSource(@packs.PackLoad::read(@packs.PackOrigin(path), doc.content)),
    )
  })
  setup.given3("the {string} layer uses the Rego policy {string}:", (
    layer : String,
    path : String,
    doc : @moonspec.DocString,
  ) => {
    world.layers.layer(layer).sources.push(
      RegoSource(
        @packs.RegoPolicyLoad::read(@packs.PackOrigin(path), doc.content),
      ),
    )
  })
  setup.given3("the {string} layer sets {string} to {string}", (
    layer : String,
    rule : String,
    severity : String,
  ) => {
    world.layers.layer(layer).severities.push(
      (@knowledge.RuleName(rule), severity_named(severity)),
    )
  })
  setup.given2("the {string} layer turns off {string}", (
    layer : String,
    rule : String,
  ) => world.layers.layer(layer).disabled.push(@knowledge.RuleName(rule)))
  setup.given1("the configuration marks {string} as overridable", (
    rule : String,
  ) => world.layers.overridable.push(@knowledge.RuleName(rule)))
  setup.given1("the configuration trusts lower facts for {string}", (
    rule : String,
  ) => world.layers.trust_lower_facts.push(@knowledge.RuleName(rule)))
  setup.given1("the host limit for one Rego classifier is {int} steps", (
    steps : Int32,
  ) => {
    world.layers.limits = @packs.RegoClassifierLimits(
      per_classifier_steps=steps,
      total_view_steps=world.layers.limits.total_view_steps(),
      max_fact_objects_base=world.layers.limits.max_fact_objects_base(),
      max_code_points_base=world.layers.limits.max_code_points_base(),
    )
  })
  setup.given1("the host total limit for one view is {int} steps", (
    steps : Int32,
  ) => {
    world.layers.limits = @packs.RegoClassifierLimits(
      per_classifier_steps=world.layers.limits.per_classifier_steps(),
      total_view_steps=steps.to_int64(),
      max_fact_objects_base=world.layers.limits.max_fact_objects_base(),
      max_code_points_base=world.layers.limits.max_code_points_base(),
    )
  })
  setup.then3("the view of {string} has {int} parts of type {string}", (
    doc_ref : String,
    expected : Int32,
    part_type : String,
  ) => {
    let (b, d) = world.doc(doc_ref)
    let v = world.plan().view_of(b, d).view()
    @expect.expect(v.parts_with(type_=part_type).length()).to_equal(expected)
  })
  setup.when1("the knowledge at {string} is validated with the rule layers", (
    root : String,
  ) => {
    let knowledge = @okf.Knowledge(
      [
        @knowledge.load_bundle(
          world.set(),
          root=@okf.StoreDir(root),
          options=world.options,
          profiles=world.profiles,
        ),
      ],
      options=world.options,
    )
    let plan = world.layers.merge(knowledge.bundles()[0].label())
    world.layers.plan = Some(plan)
    world.knowledge = Some(knowledge)
    world.report = Some(
      @knowledge.validate(
        knowledge,
        plan.rule_sets(),
        world.clock,
        config=plan.config(),
        profiles=world.profiles + plan.profiles(),
      ),
    )
  })
  setup.then2("the effective severity of {string} is {string}", (
    rule : String,
    severity : String,
  ) => {
    let planned = world.plan().rule(@knowledge.RuleName(rule))
    @expect.expect(planned.map(r => r.severity.to_string())).to_equal(
      Some(severity),
    )
  })
  setup.then1("the rule {string} does not run", (rule : String) => {
    let planned = world.plan().rule(@knowledge.RuleName(rule))
    @expect.expect(planned.map(r => r.active())).to_equal(Some(false))
    @expect.expect(
      world.validated().of_rule(@knowledge.RuleName(rule)).length(),
    ).to_equal(0)
  })
  setup.then1("the rule {string} runs", (rule : String) => {
    let planned = world.plan().rule(@knowledge.RuleName(rule))
    @expect.expect(planned.map(r => r.active())).to_equal(Some(true))
  })
  setup.then2("the rule {string} reports {string}", (
    rule : String,
    message : String,
  ) => {
    let messages = world
      .validated()
      .of_rule(@knowledge.RuleName(rule))
      .map(f => f.message)
    @expect.expect(messages).to_equal([message])
  })
  setup.then1("the rule {string} reports no finding", (rule : String) => {
    @expect.expect(
      world.validated().of_rule(@knowledge.RuleName(rule)).length(),
    ).to_equal(0)
  })
  setup.then2("the rule {string} reports a finding not mentioning {string}", (
    rule : String,
    fragment : String,
  ) => {
    let findings = world.validated().of_rule(@knowledge.RuleName(rule))
    @expect.expect(findings.length() > 0).to_equal(true)
    let matched = findings.any(f => f.message.contains(fragment))
    @expect.expect(matched).to_equal(false)
  })
  setup.then2("the rule {string} reports a finding mentioning {string}", (
    rule : String,
    fragment : String,
  ) => {
    let matched = world
      .validated()
      .of_rule(@knowledge.RuleName(rule))
      .any(f => f.message.contains(fragment))
    @expect.expect(matched).to_equal(true)
  })
  setup.then3(
    "the rule {string} reports an {string} finding mentioning {string}",
    (rule : String, severity : String, fragment : String) => {
      let want_sev = severity_named(severity)
      let matched = world
        .validated()
        .of_rule(@knowledge.RuleName(rule))
        .any(f => f.severity == want_sev && f.message.contains(fragment))
      @expect.expect(matched).to_equal(true)
    },
  )
  setup.then2("the rule {string} replaces {string}", (
    rule : String,
    old : String,
  ) => {
    let planned = world.plan().rule(@knowledge.RuleName(rule))
    @expect.expect(planned.bind(r => r.replaces).map(n => n.to_string())).to_equal(
      Some(old),
    )
  })
  setup.then0("merging the same layers again gives the same rules", () => {
    let label = world.loaded().bundles()[0].label()
    let again = world.layers.merge(label)
    let summary = (plan : @packs.RulePlan) => {
      plan
      .rules()
      .iter()
      .map(r => (r.name.to_string(), r.severity.to_string(), r.active()))
      .collect()
    }
    @expect.expect(summary(again)).to_equal(summary(world.plan()))
  })
}
