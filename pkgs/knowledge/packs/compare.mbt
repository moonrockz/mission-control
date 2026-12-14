///|
/// The findings that a test case expected and did not get, and the findings
/// of the pack rules that it got and did not expect.
#derive(Eq, Debug)
pub(all) struct TestOutcome {
  missing : ReadOnlyArray[ExpectedFinding]
  unexpected : ReadOnlyArray[ExpectedFinding]
}

///|
/// True when no finding is missing and none is unexpected.
pub fn TestOutcome::passed(self : TestOutcome) -> Bool {
  self.missing.length() == 0 && self.unexpected.length() == 0
}

///|
/// A finding about a document of a bundle, in the form a test case writes.
fn as_expected(f : @knowledge.Finding) -> ExpectedFinding? {
  match f.subject {
    InBundle(_, path) => Some({ rule: f.rule, path, line: f.line, })
    _ => None
  }
}

///|
/// True when an actual finding meets an expectation: the same rule and path,
/// and the same line when the expectation names one.
fn ExpectedFinding::meets(
  self : ExpectedFinding,
  actual : ExpectedFinding,
) -> Bool {
  self.rule == actual.rule &&
  self.path == actual.path &&
  (self.line is None || self.line == actual.line)
}

///|
/// Compares the findings of a test case run with what it expects. Only the
/// findings of the pack rules count; each actual finding meets at most one
/// expectation.
pub fn PackTest::compare(
  self : PackTest,
  pack : RulePack,
  findings : ArrayView[@knowledge.Finding],
) -> TestOutcome {
  let names = pack.rules.iter().map(r => r.name).collect()
  let actual = findings
    .iter()
    .filter(f => names.contains(f.rule))
    .filter_map(as_expected)
    .collect()
  let used = Array::make(actual.length(), false)
  let missing = []
  for e in self.expect {
    let mut found = false
    for i, a in actual {
      if !used[i] && e.meets(a) {
        used[i] = true
        found = true
        break
      }
    }
    if !found {
      missing.push(e)
    }
  }
  let unexpected = []
  for i, a in actual {
    if !used[i] {
      unexpected.push(a)
    }
  }
  {
    missing: ReadOnlyArray::from_array(missing),
    unexpected: ReadOnlyArray::from_array(unexpected),
  }
}
