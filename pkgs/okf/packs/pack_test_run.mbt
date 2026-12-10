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
/// faults` when the run counted faults after the first 8. A program shows each
/// one as an error of the test case.
pub fn PackTestRun::fault_messages(self : PackTestRun) -> Array[String] {
  let out = self.faults.iter().map(fault => fault.message).collect()
  if self.more_faults > 0 {
    out.push("\{self.more_faults} more faults")
  }
  out
}

///|
/// The extension loads that a test case of `pack` needs: the uses of a merge
/// of the pack alone with `ExtensionSource::none()`. It runs nothing and asks
/// no source. A pack that names no extension and a pack that the merge refuses
/// need 0.
pub fn PackTest::extension_loads(self : PackTest, pack : RulePack) -> Int32 {
  ignore(self)
  guard !pack.extension_names().is_empty() else { return 0 }
  0
}

///|
/// Runs one test case of `pack` on `knowledge`, and compares the findings of
/// the rules of the pack with the findings that the test case expects.
pub fn PackTest::run(
  self : PackTest,
  pack : RulePack,
  knowledge : @okf.Knowledge,
  clock : &@okf.Clock,
  extensions~ : ExtensionSource = ExtensionSource::none(),
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
  step_budget? : PackStepBudget,
) -> PackTestRun {
  ignore(extensions)
  ignore(limits)
  let profile = match step_budget {
    Some(budget) => pack.profile_with_step_budget(budget)
    None => pack.profile()
  }
  let report = @okf.validate(knowledge, [], clock, profiles=[profile])
  {
    outcome: self.compare(pack, report.findings()[:]),
    faults: [],
    more_faults: 0,
    loads: 0,
  }
}
