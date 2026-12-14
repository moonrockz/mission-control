// The run of one test case of a rule pack (the change
// `run-extensions-in-rule-tests`): the fixture rule plan of a pack that names
// an extension, the extension loads and the faults of a test case.

///|
/// The most faults that the run of one test case keeps (RUN-1). The run counts
/// the faults after them in `PackTestRun::more_faults`.
pub let pack_test_max_faults : Int32 = 8

///|
/// The cause of an extension fault of a test case (RUN-5).
#derive(Eq, Debug)
pub(all) enum ExtensionFaultCause {
  /// An extension that the pack names is unavailable or has no declaration
  /// (the finding `extension-unavailable`).
  Unavailable
  /// The host stopped a call port (the finding `extension-stopped`).
  Stopped
  /// A call of an extension check failed or gave a reply that is not valid
  /// (a finding about the pack of a rule with an extension check).
  CheckFailed
  /// A classifier of the pack failed: an extension classifier or a Rego
  /// classifier (the finding `rego-classifier-failed`).
  ClassifierFailed
  /// The rule plan refused the pack (the finding `rule-pack-invalid`).
  PackRefused
}

///|
pub extend ExtensionFaultCause with Eq::{not_equal, equal}

///|
pub extend ExtensionFaultCause with @debug.Debug::{to_repr}

///|
/// A fault of a test case of a pack that names an extension: the extension did
/// not run, or a part of the run that the extension needs failed. A test case
/// with a fault does not pass.
#derive(Eq, Debug)
pub struct ExtensionFault {
  cause : ExtensionFaultCause
  /// The message of the finding that reports the cause. It is free text for a
  /// person: the runner reads the cause from the rule and the subject of the
  /// finding, and never from this text.
  message : String
}

///|
pub extend ExtensionFault with Eq::{not_equal, equal}

///|
pub extend ExtensionFault with @debug.Debug::{to_repr}

///|
/// The result of one test case of a pack (RUN-1).
#derive(Eq, Debug)
pub struct PackTestRun {
  /// The comparison of the findings of the rules of the pack with the
  /// findings that the test case expects.
  outcome : TestOutcome
  /// At most 8 faults, in the order of the findings of the run.
  faults : ReadOnlyArray[ExtensionFault]
  /// The number of the faults after the first 8.
  more_faults : Int32
  /// The extension loads of the test case: the uses of its fixture plan. It is
  /// 0 for a pack that names no extension and for a pack that the merge
  /// refused.
  loads : Int32
}

///|
pub extend PackTestRun with Eq::{not_equal, equal}

///|
pub extend PackTestRun with @debug.Debug::{to_repr}

///|
/// True when the comparison has no missing and no unexpected finding, and the
/// test case has no fault.
pub fn PackTestRun::passed(self : PackTestRun) -> Bool {
  self.outcome.passed() && self.faults.is_empty() && self.more_faults == 0
}

///|
/// The messages of the faults, in their order, and then the text `12 more
/// faults` (or `1 more fault`) when the run counted faults after the first 8.
/// A program shows each one as an error of the test case.
pub fn PackTestRun::fault_messages(self : PackTestRun) -> Array[String] {
  let out = self.faults.iter().map(fault => fault.message).collect()
  if self.more_faults == 1 {
    out.push("1 more fault")
  } else if self.more_faults > 1 {
    out.push("\{self.more_faults} more faults")
  }
  out
}

///|
/// The rule plan of a test case of a pack that names an extension (RUN-2): no
/// built-in rule set, the pack alone in the policy root without settings, no
/// other rule layer, no scope and no facts of the caller. Each call makes a new
/// plan, and so the merge asks `extensions` for new call ports (RUN-3). The Rego
/// rule checks and the Rego classifiers of the plan share `step_budget` (RUN-4).
fn fixture_plan(
  pack : RulePack,
  extensions : ExtensionSource,
  limits : RegoClassifierLimits,
  step_budget? : PackStepBudget,
) -> RulePlan {
  let sources = [RuleSource::PackSource(Loaded(pack))]
  let plan = RulePlan::merge(
    [],
    PolicyLayer(sources~),
    [],
    limits~,
    extensions~,
    extension_uses=extension_uses_of(sources[:], PolicyRoot),
  )
  // The public merge takes no step budget (RUN-4).
  { ..plan, step_budget, }
}

///|
/// The report of the validation of `knowledge` with the fixture plan, as
/// `kb validate` validates with a rule plan.
fn fixture_report(
  plan : RulePlan,
  knowledge : @okf.Knowledge,
  clock : &@okf.Clock,
) -> @knowledge.Report {
  @knowledge.validate(
    knowledge,
    plan.rule_sets(),
    clock,
    config=plan.config(),
    profiles=plan.profiles(),
  )
}

///|
/// The fault that a finding of the fixture plan reports (RUN-5), from the rule
/// and the subject of the finding. `check_rules` are the rules of the pack
/// with an extension check.
fn fault_of(
  finding : @knowledge.Finding,
  check_rules : ArrayView[@knowledge.RuleName],
) -> ExtensionFault? {
  let rule = finding.rule
  let cause : ExtensionFaultCause? = if rule == rule_extension_unavailable() {
    Some(Unavailable)
  } else if rule == rule_extension_stopped() {
    Some(Stopped)
  } else if rule == rule_rego_classifier_failed() {
    Some(ClassifierFailed)
  } else if rule == rule_pack_invalid() {
    Some(PackRefused)
  } else if finding.subject is PackSubject(_) && check_rules.contains(rule) {
    Some(CheckFailed)
  } else {
    None
  }
  cause.map(cause => { cause, message: finding.message, })
}

///|
/// The extension loads that a test case of `pack` needs: the uses of a merge
/// of the pack alone with `ExtensionSource::none()`. It runs nothing and asks
/// no source. A pack that names no extension and a pack that the merge refuses
/// need 0.
pub fn PackTest::extension_loads(self : PackTest, pack : RulePack) -> Int32 {
  ignore(self)
  guard !pack.extension_names().is_empty() else { return 0 }
  fixture_plan(pack, ExtensionSource::none(), RegoClassifierLimits::default())
  .extensions()
  .length()
}

///|
/// Runs one test case of `pack` on `knowledge`, and compares the findings of
/// the rules of the pack with the findings that the test case expects.
///
/// A pack that names no extension runs as a profile, with `step_budget` when
/// the caller gives one, and the run asks `extensions` nothing. A pack that
/// names an extension runs in a new rule plan of the pack alone (RUN-2), with
/// the Rego classifier limits `limits` and new call ports from `extensions`
/// (RUN-3). Each finding of that plan that shows that an extension did not run
/// or failed is a fault (RUN-5). The run keeps the first 8 faults and counts
/// the others.
pub fn PackTest::run(
  self : PackTest,
  pack : RulePack,
  knowledge : @okf.Knowledge,
  clock : &@okf.Clock,
  extensions~ : ExtensionSource = ExtensionSource::none(),
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
  step_budget? : PackStepBudget,
) -> PackTestRun {
  guard !pack.extension_names().is_empty() else {
    let profile = match step_budget {
      Some(budget) => pack.profile_with_step_budget(budget)
      None => pack.profile()
    }
    let report = @knowledge.validate(knowledge, [], clock, profiles=[profile])
    return {
      outcome: self.compare(pack, report.findings()[:]),
      faults: [],
      more_faults: 0,
      loads: 0,
    }
  }
  let plan = fixture_plan(pack, extensions, limits, step_budget?)
  let report = fixture_report(plan, knowledge, clock)
  let check_rules = pack.rules
    .iter()
    .filter(rule => rule.extension_name() is Some(_))
    .map(rule => rule.name)
    .collect()
  let all : Array[ExtensionFault] = []
  for finding in report.findings() {
    if fault_of(finding, check_rules[:]) is Some(fault) && !all.contains(fault) {
      all.push(fault)
    }
  }
  let kept = if all.length() > pack_test_max_faults {
    all[:pack_test_max_faults].to_owned()
  } else {
    all
  }
  {
    outcome: self.compare(pack, report.findings()[:]),
    faults: ReadOnlyArray::from_array(kept),
    more_faults: all.length() - kept.length(),
    loads: plan.extensions().length(),
  }
}
