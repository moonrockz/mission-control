///|
/// Scoring hierarchy level for one rubric formula line.
#derive(Eq, Debug)
pub(all) enum FormulaLevel {
  Part
  Document
  Container
}

///|
/// Returns the display label for this scoring level (`Part`, `Document`, or `Container`).
pub fn FormulaLevel::to_string(self : FormulaLevel) -> String {
  match self {
    Part => "Part"
    Document => "Document"
    Container => "Container"
  }
}

///|
pub impl Show for FormulaLevel with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// One line describing the scoring formula at a given level (Part, Document,
/// or Container).
#derive(Eq, Debug)
pub struct FormulaLine {
  level : FormulaLevel
  text : String
}

///|
/// The canonical formula lines of Mission Control scoring (RUB-1).
pub fn default_formula_lines() -> ReadOnlyArray[FormulaLine] {
  [
    { level: Part, text: "100 minus the points of its findings, not below 0", },
    {
      level: Document,
      text: "mean of its scored parts, to two decimal places, minus the points of its own findings, not below 0",
    },
    {
      level: Container,
      text: "mean of its scored members, to two decimal places, minus the points of its own findings, not below 0",
    },
  ]
}

///|
/// One scoring rule in a rubric, with its effective weight, default weight,
/// source, defining layer, and weight-setting layer.
#derive(Eq, Debug)
pub struct WeightedRule {
  rule : @knowledge.RuleName
  weight : @knowledge.Points
  default_weight : @knowledge.Points
  source : String
  defined_in : @packs.LayerOrigin
  weight_layer : @packs.LayerOrigin?
}

///|
/// A 64-bit FNV-1a digest of a rubric in the form `fnv1a64:<16 hex digits>`.
///
/// **Human label only:** This digest is a label for people showing the
/// formula, grade bands, and the names and weights of the scoring rules.
/// Two rubrics with different selectors or checks can share the same digest if
/// their rule names and weights match. It is NOT a cache key and NOT a
/// security value (RUB-1).
#derive(Eq, Compare, Hash, Debug)
struct RubricDigest {
  text : String
}

///|
/// Returns the digest text (`fnv1a64:<16 lowercase hex digits>`).
pub fn RubricDigest::as_str(self : RubricDigest) -> String {
  self.text
}

///|
/// Returns the digest text (`fnv1a64:<16 lowercase hex digits>`).
pub fn RubricDigest::to_string(self : RubricDigest) -> String {
  self.text
}

///|
pub impl Show for RubricDigest with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
let hex_chars : ReadOnlyArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
fn fnv1a64_digest(input : String) -> RubricDigest {
  let bytes = @okf.encode_utf8(input)
  let mut hash : UInt64 = 0xcbf29ce484222325UL
  let prime : UInt64 = 0x100000001b3UL
  for i in 0..<bytes.length() {
    hash = hash ^ bytes[i].to_uint64()
    hash = hash * prime
  }
  let buf = StringBuilder(capacity=24)
  buf.write_string("fnv1a64:")
  let mut shift = 60
  while shift >= 0 {
    let nibble = ((hash >> shift) & 0xFUL).to_int()
    buf.write_char(hex_chars[nibble])
    shift -= 4
  }
  { text: buf.to_string(), }
}

///|
/// How scores and grades are computed for one rule plan (RUB-1).
#derive(Eq, Debug)
struct Rubric {
  base : Score
  bands : ReadOnlyArray[GradeBand]
  formula : ReadOnlyArray[FormulaLine]
  rules : ReadOnlyArray[WeightedRule]
  digest_text : String
  digest : RubricDigest
}

///|
fn build_digest_input(
  base : Score,
  bands : ReadOnlyArray[GradeBand],
  formula : ReadOnlyArray[FormulaLine],
  rules : ReadOnlyArray[WeightedRule],
) -> String {
  let buf = StringBuilder()
  buf.write_string("base:\{base}\n")
  for b in bands {
    buf.write_string("band:\{b.grade}:\{b.min_score}\n")
  }
  for line in formula {
    buf.write_string("formula:\{line.level}:\{line.text}\n")
  }
  // Rules are sorted by rule name so definition order never changes the digest.
  let sorted = rules.iter().collect()
  sorted.sort_by((a, b) => a.rule.compare(b.rule))
  for r in sorted {
    buf.write_string("rule:\{r.rule}:\{r.weight}\n")
  }
  buf.to_string()
}

///|
/// Builds the rubric for `plan`, listing every active scoring rule
/// (`plan.scoring_rules()`). Rules with weight zero and rules of the merge
/// itself are excluded.
pub fn Rubric::of_plan(plan : @packs.RulePlan) -> Rubric {
  let base = Score::base()
  let bands = default_grade_bands()
  let formula = default_formula_lines()
  let rules_arr : Array[WeightedRule] = plan
    .scoring_rules()
    .iter()
    .map(r => {
      rule: r.name,
      weight: r.weight,
      default_weight: r.default_weight,
      source: r.source,
      defined_in: r.defined_in,
      weight_layer: r.weight_layer,
    })
    .collect()
  let rules = ReadOnlyArray::from_array(rules_arr)
  let digest_text = build_digest_input(base, bands, formula, rules)
  let digest = fnv1a64_digest(digest_text)
  { base, bands, formula, rules, digest_text, digest, }
}

///|
/// The base score (100).
pub fn Rubric::base(self : Rubric) -> Score {
  self.base
}

///|
/// The grade bands of this rubric.
pub fn Rubric::bands(self : Rubric) -> ReadOnlyArray[GradeBand] {
  self.bands
}

///|
/// The formula lines for Part, Document, and Container.
pub fn Rubric::formula(self : Rubric) -> ReadOnlyArray[FormulaLine] {
  self.formula
}

///|
/// The active scoring rules in this rubric.
pub fn Rubric::rules(self : Rubric) -> ReadOnlyArray[WeightedRule] {
  self.rules
}

///|
/// The canonical text hashed to produce `digest()`. Exposed for testing
/// digest-input invariants (TEST-1).
pub fn Rubric::canonical_digest_text(self : Rubric) -> String {
  self.digest_text
}

///|
/// The human-readable label digest of this rubric (`fnv1a64:<hex>`).
/// Not a cache key and not a security value.
pub fn Rubric::digest(self : Rubric) -> RubricDigest {
  self.digest
}

///|
pub extend FormulaLine with Eq::{not_equal, equal}

///|
pub extend WeightedRule with Eq::{not_equal, equal}

///|
pub extend RubricDigest with Eq::{not_equal, equal}

///|
pub extend RubricDigest with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend RubricDigest with Hash::{hash, hash_combine}

///|
pub extend Rubric with Eq::{not_equal, equal}
