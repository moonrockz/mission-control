///|
/// A rule identifier must use lower-case kebab case.
#derive(Eq, Debug)
pub(all) suberror RuleDefinitionError {
  InvalidRuleName(String)
  InvalidRuleValue(@okf.ValueError)
}

///|
/// The name of a validation rule, in lower-case kebab case, such as `link-broken`.
#derive(Eq, Hash, Debug)
struct RuleName {
  text : String
}

///|
pub fn RuleName::to_string(self : RuleName) -> String {
  self.text
}

///|
pub impl Show for RuleName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl Compare for RuleName with fn compare(self, other) {
  @okf.lexical_compare(self.text, other.text)
}

///|
pub extend RuleName with Eq::{not_equal, equal}

///|
pub extend RuleName with Hash::{hash, hash_combine}

///|
pub extend RuleName with @debug.Debug::{to_repr}

///|
pub extend RuleName with Show::{output}

///|
pub extend RuleName with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub fn RuleName::RuleName(text : String) -> RuleName raise RuleDefinitionError {
  let ok = text.length() > 0 &&
    !text.has_prefix("-") &&
    !text.has_suffix("-") &&
    !text.contains("--") &&
    text
    .iter()
    .all(c => (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')
  if !ok {
    raise InvalidRuleName(text)
  }
  { text, }
}
