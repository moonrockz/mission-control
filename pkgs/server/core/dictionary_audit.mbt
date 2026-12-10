// The Prose Term Audit: one function for the server and for the command
// `mission-control dictionary audit`.

///|
/// One term of the Data Dictionary, with the facts that the audit reads.
#derive(Eq, Debug)
pub(all) struct AuditTerm {
  iri : String
  /// The preferred label.
  label : String
  /// The non-preferred labels (`skos:altLabel`).
  alt_labels : ReadOnlyArray[String]
  deprecated : Bool
  /// False for a term of the intrinsic vocabulary. The audit reports no label
  /// of such a term, but the term can be the preferred term of a finding.
  audited : Bool
  /// The IRI objects of `dcterms:isReplacedBy`, in dataset order.
  replaced_by : ReadOnlyArray[String]
  /// The IRI objects of `skos:related`, in dataset order.
  related : ReadOnlyArray[String]
}

///|
/// One document for the audit: its path as the caller names it, and its lines.
/// The first line has the number 1.
#derive(Eq, Debug)
pub(all) struct AuditDocument {
  path : String
  lines : ReadOnlyArray[String]
}

///|
/// Why the audit reports a label.
#derive(Eq, Debug)
pub(all) enum TermOccurrenceKind {
  /// The label is a label of a deprecated term.
  Deprecated
  /// The label is a non-preferred label of a term that is not deprecated.
  NonPreferred
}

///|
/// The term that a writer uses in place of a reported label.
#derive(Eq, Debug)
pub(all) struct PreferredTerm {
  label : String
  iri : String
}

///|
/// Why a number is not the number of a line.
#derive(Eq, Debug)
pub(all) suberror LineNumberError {
  /// The number is less than 1.
  NotALineNumber(Int32)
}

///|
/// The number of a line of a document. The first line has the number 1.
#derive(Eq, Compare, Debug)
pub struct LineNumber {
  priv value : Int32
}

///|
/// Reads the number of a line from a number that a different program gives.
pub fn LineNumber::LineNumber(
  value : Int32,
) -> LineNumber raise LineNumberError {
  guard value >= 1 else { raise NotALineNumber(value) }
  { value, }
}

///|
/// The number of the first line of a document.
pub fn LineNumber::first() -> LineNumber {
  { value: 1, }
}

///|
/// The number of the line after this line.
pub fn LineNumber::next(self : LineNumber) -> LineNumber {
  { value: self.value + 1, }
}

///|
pub fn LineNumber::to_int(self : LineNumber) -> Int32 {
  self.value
}

///|
/// One line of a document that has a label that the audit reports.
#derive(Eq, Debug)
pub(all) struct TermOccurrence {
  /// The path of the document.
  path : String
  line : LineNumber
  /// The label in the spelling of the dictionary.
  label : String
  kind : TermOccurrenceKind
  /// The IRI of the term that has the label.
  iri : String
  /// The preferred label of the term that has the label.
  term_label : String
  /// The term to use. `None` for a deprecated term that has no replacement
  /// and no related term in the dictionary.
  preferred : PreferredTerm?
  /// The line without the space at its ends, with at most 160 characters.
  excerpt : String
}

///|
/// The audit terms of the concepts of a loaded dictionary. `replaced_by` gives
/// the replacements of a term by its IRI, because the wire type does not have
/// them.
pub fn audit_terms(
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
  replaced_by~ : Map[String, ReadOnlyArray[String]] = Map([]),
) -> ReadOnlyArray[AuditTerm] {
  ReadOnlyArray::from_array(
    concepts
    .iter()
    .map(c => {
      iri: c.iri,
      label: c.pref_label,
      alt_labels: c.alt_labels,
      deprecated: c.deprecated,
      audited: c.origin != Intrinsic,
      replaced_by: replaced_by.get(c.iri).unwrap_or([]),
      related: c.related,
    })
    .collect(),
  )
}

///|
/// The labels of one term that the audit looks for, each with its lower-case
/// form. The audit computes them one time for each term. A label must have two
/// or more characters after the trim.
priv enum AuditLabels {
  /// A deprecated term: its preferred label and its non-preferred labels.
  DeprecatedLabels(Array[(String, String)])
  /// A term that is not deprecated: the lower-case preferred label, and the
  /// non-preferred labels.
  AltLabels(pref_lower~ : String, alts~ : Array[(String, String)])
}

///|
/// Each label that has two or more characters after the trim, with its
/// lower-case form.
fn audit_labels(labels : Array[String]) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for label in labels {
    let clean = label.trim().to_owned()
    if clean.length() >= 2 {
      out.push((clean, ascii_lower(clean)))
    }
  }
  out
}

///|
/// The audit labels of a term, or `None` when the term can give no finding.
fn audit_labels_of(term : AuditTerm) -> AuditLabels? {
  if term.deprecated {
    let labels = [term.label]
    for alt in term.alt_labels {
      labels.push(alt)
    }
    let found = audit_labels(labels)
    if found.is_empty() {
      None
    } else {
      Some(DeprecatedLabels(found))
    }
  } else {
    let alts = audit_labels(term.alt_labels.iter().collect())
    if alts.is_empty() {
      None
    } else {
      Some(AltLabels(pref_lower=ascii_lower(term.label), alts~))
    }
  }
}

///|
/// The term to use in place of a deprecated term: the first replacement
/// (`dcterms:isReplacedBy`) that is a term of the dictionary, or else the
/// first related term (`skos:related`) when it is a term of the dictionary.
/// A dictionary from before the replacement statement thus gives the term that
/// it gave before.
fn replacement_of(
  term : AuditTerm,
  by_iri : Map[String, AuditTerm],
) -> PreferredTerm? {
  for iri in term.replaced_by {
    if by_iri.get(iri) is Some(target) {
      return Some({ label: target.label, iri: target.iri, })
    }
  }
  term.related
  .get(0)
  .bind(iri => by_iri.get(iri))
  .map(target => { label: target.label, iri: target.iri, })
}

///|
/// The Prose Term Audit. It gives each line of each document that has a label
/// of a deprecated term, or a non-preferred label of a term when the line does
/// not also have the preferred label of that term. The search ignores the case
/// of ASCII letters and looks for the label as a part of the line, so it also
/// finds a label inside a longer word.
///
/// The order is: the documents, the lines of a document, the terms, and the
/// labels of a term. One line can give more than one occurrence.
pub fn audit_prose(
  terms : ReadOnlyArray[AuditTerm],
  documents : ReadOnlyArray[AuditDocument],
) -> ReadOnlyArray[TermOccurrence] {
  let by_iri : Map[String, AuditTerm] = Map([])
  for term in terms {
    by_iri[term.iri] = term
  }
  let audited : Array[(AuditTerm, AuditLabels)] = []
  for term in terms {
    if term.audited && audit_labels_of(term) is Some(labels) {
      audited.push((term, labels))
    }
  }
  let found : Array[TermOccurrence] = []
  for document in documents {
    let mut next_line = LineNumber::first()
    for text in document.lines {
      let line = next_line
      next_line = line.next()
      let trimmed = text.trim().to_owned()
      if trimmed.is_empty() {
        continue
      }
      let lower_line = ascii_lower(trimmed)
      for entry in audited {
        let (term, labels) = entry
        match labels {
          DeprecatedLabels(labels) =>
            for label in labels {
              if lower_line.contains(label.1) {
                found.push({
                  path: document.path,
                  line,
                  label: label.0,
                  kind: Deprecated,
                  iri: term.iri,
                  term_label: term.label,
                  preferred: replacement_of(term, by_iri),
                  excerpt: truncate_chars(trimmed, 160),
                })
              }
            }
          AltLabels(pref_lower~, alts~) =>
            for alt in alts {
              if lower_line.contains(alt.1) && !lower_line.contains(pref_lower) {
                found.push({
                  path: document.path,
                  line,
                  label: alt.0,
                  kind: NonPreferred,
                  iri: term.iri,
                  term_label: term.label,
                  preferred: Some({ label: term.label, iri: term.iri, }),
                  excerpt: truncate_chars(trimmed, 160),
                })
              }
            }
        }
      }
    }
  }
  ReadOnlyArray::from_array(found)
}

///|
pub extend AuditTerm with Eq::{not_equal, equal}

///|
pub extend AuditTerm with @debug.Debug::{to_repr}

///|
pub extend AuditDocument with Eq::{not_equal, equal}

///|
pub extend AuditDocument with @debug.Debug::{to_repr}

///|
pub extend LineNumberError with Eq::{not_equal, equal}

///|
pub extend LineNumberError with @debug.Debug::{to_repr}

///|
pub extend LineNumber with Eq::{not_equal, equal}

///|
pub extend LineNumber with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend LineNumber with @debug.Debug::{to_repr}

///|
pub extend TermOccurrenceKind with Eq::{not_equal, equal}

///|
pub extend TermOccurrenceKind with @debug.Debug::{to_repr}

///|
pub extend PreferredTerm with Eq::{not_equal, equal}

///|
pub extend PreferredTerm with @debug.Debug::{to_repr}

///|
pub extend TermOccurrence with Eq::{not_equal, equal}

///|
pub extend TermOccurrence with @debug.Debug::{to_repr}
