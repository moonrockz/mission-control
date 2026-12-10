// Tests for the rules for the labels of a dictionary.

///|
fn rule_term(
  iri : String,
  label : String,
  alt_labels : Array[String],
  deprecated~ : Bool = false,
  audited~ : Bool = true,
) -> @core.AuditTerm {
  {
    iri,
    label,
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    deprecated,
    audited,
    replaced_by: [],
    related: [],
  }
}

///|
fn rule_problems(
  terms : Array[@core.AuditTerm],
) -> Array[@core.LabelRuleProblem] {
  @core.label_rule_problems(ReadOnlyArray::from_array(terms)).iter().collect()
}

///|
test "labels of two words that no other term has break no rule" {
  let terms = [
    rule_term("urn:t:stage", "Stage", ["workflow state", "workflow node"]),
    rule_term("urn:t:work-item", "Work item", ["workflow item"]),
    rule_term("urn:t:spec-delta", "Spec Delta", [], deprecated=true),
  ]
  assert_true(rule_problems(terms).is_empty())
}

///|
test "a non-preferred label of one word breaks the rule of two words" {
  let terms = [rule_term("urn:t:stage", "Stage", ["state", " node "])]
  assert_eq(rule_problems(terms), [
    OneWord(iri="urn:t:stage", label="state"),
    OneWord(iri="urn:t:stage", label="node"),
  ])
}

///|
test "each label of a deprecated term needs two words" {
  let terms = [
    rule_term(
      "urn:t:sprint",
      "Sprint",
      ["time box", "iteration"],
      deprecated=true,
    ),
  ]
  assert_eq(rule_problems(terms), [
    OneWord(iri="urn:t:sprint", label="Sprint"),
    OneWord(iri="urn:t:sprint", label="iteration"),
  ])
}

///|
test "the preferred label of a term that is not deprecated can have one word" {
  let terms = [rule_term("urn:t:stage", "Stage", [])]
  assert_true(rule_problems(terms).is_empty())
}

///|
test "a non-preferred label that is a label of a different term breaks a rule" {
  let terms = [
    rule_term("urn:t:stage", "Stage", ["Work Item", "task list"]),
    rule_term("urn:t:work-item", "Work item", []),
    rule_term("urn:t:tasks", "Tasks", ["Task List"]),
  ]
  assert_eq(rule_problems(terms), [
    LabelOfOtherTerm(
      iri="urn:t:stage",
      label="Work Item",
      other="urn:t:work-item",
    ),
    LabelOfOtherTerm(iri="urn:t:stage", label="task list", other="urn:t:tasks"),
    LabelOfOtherTerm(iri="urn:t:tasks", label="Task List", other="urn:t:stage"),
  ])
}

///|
test "a non-preferred label that contains the preferred label breaks a rule" {
  let terms = [rule_term("urn:t:stage", "Stage", ["workflow stage"])]
  assert_eq(rule_problems(terms), [
    ContainsPreferred(
      iri="urn:t:stage",
      label="workflow stage",
      preferred="Stage",
    ),
  ])
}

///|
test "a term of the intrinsic vocabulary breaks no rule, and its labels count" {
  let terms = [
    rule_term("urn:mc:vocab#Product", "Product", ["thing"], audited=false),
    rule_term("urn:t:offer", "Offer", ["product"]),
  ]
  assert_eq(rule_problems(terms), [
    OneWord(iri="urn:t:offer", label="product"),
    LabelOfOtherTerm(
      iri="urn:t:offer",
      label="product",
      other="urn:mc:vocab#Product",
    ),
  ])
}

///|
test "the message of a problem names the label and the term" {
  let one : @core.LabelRuleProblem = OneWord(iri="urn:t:stage", label="state")
  let other : @core.LabelRuleProblem = LabelOfOtherTerm(
    iri="urn:t:stage",
    label="work item",
    other="urn:t:work-item",
  )
  let preferred : @core.LabelRuleProblem = ContainsPreferred(
    iri="urn:t:stage",
    label="workflow stage",
    preferred="Stage",
  )
  assert_eq(
    one.message(),
    "the label 'state' of <urn:t:stage> has one word. A non-preferred label and a label of a deprecated term need two or more words.",
  )
  assert_eq(
    other.message(),
    "the non-preferred label 'work item' of <urn:t:stage> is a label of the term <urn:t:work-item>.",
  )
  assert_eq(
    preferred.message(),
    "the non-preferred label 'workflow stage' of <urn:t:stage> contains the preferred label 'Stage', so the audit never reports it.",
  )
}
