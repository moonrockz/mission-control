// The statements of a classification, grouped for lookup by target.

///|
/// The statements of one classification, grouped by the IRI text of their
/// subject term. A group keeps the order of the dataset.
///
/// A query for the facts of one target reads one group. It does not read each
/// statement of the dataset, so a caller can ask about each part of an outline
/// in a time that does not grow with the number of the other parts.
///
/// Each statement of a classification comes from `fact_quad`. Thus the IRI
/// text of its subject term is `Target::iri_text` of its target, and a lookup
/// by that text gives the same statements as a scan of the dataset for that
/// subject term.
priv struct FactGroups {
  /// The statements about each target, by the IRI text of the target.
  by_target : Map[String, Array[@rdf.Quad]]
  /// The statements about a range in a part, by the IRI text of the part.
  ranges_by_part : Map[String, Array[@rdf.Quad]]
}

///|
fn add_to_group(
  groups : Map[String, Array[@rdf.Quad]],
  key : String,
  quad : @rdf.Quad,
) -> Unit {
  match groups.get(key) {
    Some(group) => group.push(quad)
    None => groups[key] = [quad]
  }
}

///|
/// Groups `statements` for a subject whose IRI has the text `subject_iri`.
///
/// A statement is about a range in a part when the text after
/// `<subject_iri>#part=` has `&char=`. This is the rule of `decode_target`, so
/// `ranges_by_part` has each statement that `decode_target` reads as
/// `Target::Within` of that part.
fn FactGroups::of(
  statements : @rdf.Dataset,
  subject_iri : String,
) -> FactGroups {
  let by_target : Map[String, Array[@rdf.Quad]] = Map([])
  let ranges_by_part : Map[String, Array[@rdf.Quad]] = Map([])
  let part_prefix = subject_iri + part_marker
  for quad in statements.quads() {
    guard quad.subject() is IriSubject(iri) else { continue }
    let text = iri.as_str()
    add_to_group(by_target, text, quad)
    guard text.has_prefix(part_prefix) else { continue }
    let rest = text.unsafe_substring(
      start=part_prefix.length(),
      end=text.length(),
    )
    if rest.find(range_marker) is Some(at) {
      let part_text = text.unsafe_substring(
        start=0,
        end=part_prefix.length() + at,
      )
      add_to_group(ranges_by_part, part_text, quad)
    }
  }
  { by_target, ranges_by_part, }
}

///|
/// The statements whose subject term has the IRI text `target_iri`, in the
/// order of the dataset. The caller must not change the result.
fn FactGroups::about(
  self : FactGroups,
  target_iri : String,
) -> Array[@rdf.Quad] {
  self.by_target.get(target_iri).unwrap_or([])
}

///|
/// The statements about a range in the part whose IRI has the text
/// `part_iri`, in the order of the dataset. The caller must not change the
/// result.
fn FactGroups::ranges_in(
  self : FactGroups,
  part_iri : String,
) -> Array[@rdf.Quad] {
  self.ranges_by_part.get(part_iri).unwrap_or([])
}
