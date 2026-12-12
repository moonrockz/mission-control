// The rules for the labels of a dictionary. The Prose Term Audit looks for a
// label as a part of a line, so a label that breaks a rule gives findings that
// are not true, or gives no finding at all.

///|
/// A label of a term that breaks a rule for the labels.
#derive(Eq, Debug)
pub(all) enum LabelRuleProblem {
  /// A non-preferred label, or a label of a deprecated term, has one word. A
  /// common word is in many correct lines.
  OneWord(iri~ : String, label~ : String)
  /// A non-preferred label is, without regard to the case of ASCII letters, a
  /// label of the term `other`. The audit then reports a correct use of that
  /// term.
  LabelOfOtherTerm(iri~ : String, label~ : String, other~ : String)
  /// A non-preferred label contains the preferred label of its term. The audit
  /// skips a line that has the preferred label, so it never reports the label.
  ContainsPreferred(iri~ : String, label~ : String, preferred~ : String)
}

///|
/// The sentence that tells a user which label breaks which rule.
pub fn LabelRuleProblem::message(self : LabelRuleProblem) -> String {
  match self {
    OneWord(iri~, label~) =>
      "the label '\{label}' of <\{iri}> has one word. A non-preferred label and a label of a deprecated term need two or more words."
    LabelOfOtherTerm(iri~, label~, other~) =>
      "the non-preferred label '\{label}' of <\{iri}> is a label of the term <\{other}>."
    ContainsPreferred(iri~, label~, preferred~) =>
      "the non-preferred label '\{label}' of <\{iri}> contains the preferred label '\{preferred}', so the audit never reports it."
  }
}

///|
/// The number of words of a label. Space characters separate the words.
fn word_count(label : String) -> Int32 {
  let mut count = 0
  let mut in_word = false
  for ch in label {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      in_word = false
    } else if !in_word {
      in_word = true
      count += 1
    }
  }
  count
}

///|
/// The labels of the terms that break a rule for the labels, in the order of
/// the terms and of the labels of a term:
///
/// 1. A non-preferred label, and each label of a deprecated term, has two or
///    more words.
/// 2. A non-preferred label is not a preferred label or a non-preferred label
///    of a different term.
/// 3. A non-preferred label does not contain the preferred label of its term.
///
/// The rules compare labels as the audit does: without the space at the ends,
/// and without regard to the case of ASCII letters. A term of the intrinsic
/// vocabulary (`audited` is false) breaks no rule, because the audit reports no
/// label of it, but its labels count for rule 2.
pub fn label_rule_problems(
  terms : ReadOnlyArray[AuditTerm],
) -> ReadOnlyArray[LabelRuleProblem] {
  // The first term of each label, by the lower-case label.
  let owners : Map[String, Array[String]] = Map([])
  let note = (label : String, iri : String) => {
    let key = ascii_lower(label.trim().to_owned())
    match owners.get(key) {
      Some(iris) => if !iris.contains(iri) { iris.push(iri) }
      None => owners[key] = [iri]
    }
  }
  for term in terms {
    note(term.label, term.iri)
    for alt in term.alt_labels {
      note(alt, term.iri)
    }
  }
  let out : Array[LabelRuleProblem] = []
  for term in terms {
    guard term.audited else { continue }
    let preferred = term.label.trim().to_owned()
    if term.deprecated && word_count(preferred) < 2 {
      out.push(OneWord(iri=term.iri, label=preferred))
    }
    for alt in term.alt_labels {
      let label = alt.trim().to_owned()
      let lower = ascii_lower(label)
      if word_count(label) < 2 {
        out.push(OneWord(iri=term.iri, label~))
      }
      if owners.get(lower) is Some(iris) &&
        iris.iter().find_first(iri => iri != term.iri) is Some(other) {
        out.push(LabelOfOtherTerm(iri=term.iri, label~, other~))
      }
      if !preferred.is_empty() && lower.contains(ascii_lower(preferred)) {
        out.push(ContainsPreferred(iri=term.iri, label~, preferred~))
      }
    }
  }
  ReadOnlyArray::from_array(out)
}
