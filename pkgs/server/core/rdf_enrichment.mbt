// Pure four-target RDF-1 schema description enrichment for workspace-bound
// product preview parameters and `AssistForm` field contracts.
//
// Invariants:
// - Built-in `urn:mc:vocab#` terms resolve EXCLUSIVELY from the intrinsic
//   vocabulary (`intrinsic_vocabulary_terms`), never shadowed by workspace graphs.
// - Other referenced IRIs resolve ONLY when the bound workspace's permitted
//   Data Dictionary supplies exactly one unambiguous non-deprecated definition.
// - Unbound projections (`dictionary == None`) return `None` with zero scan.
// - Enriches a fresh copy of `ParamSchema` descriptions only, within a bounded
//   UTF-8 byte budget, leaving validation rules, allowed values, required keys,
//   policy, exposure, and the shared `tool_registry` immutable.

///|
/// Maximum UTF-8 bytes appended for any single RDF-enriched parameter
/// description (`RDF-1`).
pub let max_rdf_description_bytes : Int32 = 384

///|
fn format_attributed_rdf_note(
  source_label : String,
  iri : String,
  pref_label : String,
  definition : String,
  max_bytes : Int32,
) -> String? {
  let clean_def = sanitize_untrusted_text(definition).trim().to_owned()
  if clean_def.is_empty() {
    return None
  }
  let clean_label = sanitize_untrusted_text(pref_label).trim().to_owned()
  let clean_src = sanitize_untrusted_text(source_label).trim().to_owned()
  let full = if clean_label.is_empty() {
    "[\{clean_src} \{iri}] \{clean_def}"
  } else {
    "[\{clean_src} \{iri}] \{clean_label}: \{clean_def}"
  }
  let (bounded, _) = truncate_utf8_safe(full, max_bytes)
  if bounded.trim().is_empty() {
    None
  } else {
    Some(bounded)
  }
}

///|
/// Resolves one RDF term IRI for a workspace-bound projection (`RDF-1`).
///
/// - Returns `None` immediately when `dictionary` is `None` (unbound).
/// - Resolves `urn:mc:vocab#` exclusively from `intrinsic_vocabulary_terms()`.
/// - Resolves any other IRI only from `dictionary.concepts` when exactly one
///   unambiguous non-deprecated non-empty definition exists.
pub fn resolve_rdf_term_description(
  iri : String,
  dictionary : @app.WorkspaceDictionary?,
  max_bytes~ : Int32 = max_rdf_description_bytes,
) -> String? {
  let dict = match dictionary {
    Some(d) => d
    None => return None
  }
  let clean_iri = iri.trim().to_owned()
  if clean_iri.is_empty() {
    return None
  }
  if clean_iri.has_prefix(intrinsic_vocab_ns) {
    for term in intrinsic_vocabulary_terms() {
      if term.iri().as_str() == clean_iri && !term.deprecated() {
        return format_attributed_rdf_note(
          "Intrinsic vocabulary",
          clean_iri,
          term.label(),
          term.definition(),
          max_bytes,
        )
      }
    }
    return None
  }
  // Non-intrinsic IRI: collect non-deprecated non-empty definitions from this
  // workspace's permitted dictionary and require an unambiguous match.
  let matches : Array[@app.WireDictionaryConcept] = []
  let distinct_defs : Array[String] = []
  for concept in dict.concepts {
    if concept.iri == clean_iri &&
      !concept.deprecated &&
      !concept.definition.trim().is_empty() {
      matches.push(concept)
      let norm_def = concept.definition.trim().to_owned()
      if !distinct_defs.contains(norm_def) {
        distinct_defs.push(norm_def)
      }
    }
  }
  if distinct_defs.length() != 1 || matches.is_empty() {
    return None
  }
  let chosen = matches[0]
  let src = if chosen.graph_name.trim().is_empty() {
    chosen.graph_id
  } else {
    chosen.graph_name
  }
  format_attributed_rdf_note(
    src,
    clean_iri,
    chosen.pref_label,
    chosen.definition,
    max_bytes,
  )
}

///|
/// Enriches a fresh copy of `schema` using `dictionary` (`RDF-1`). Returns
/// `schema` unchanged when `dictionary` is `None`.
pub fn enrich_param_schema_with_rdf(
  schema : @app.ParamSchema,
  dictionary : @app.WorkspaceDictionary?,
  max_bytes~ : Int32 = max_rdf_description_bytes,
) -> @app.ParamSchema {
  if dictionary is None {
    return schema
  }
  schema.enrich_descriptions(iri => {
    resolve_rdf_term_description(iri, dictionary, max_bytes~)
  })
}

///|
/// Enriches a fresh copy of `spec` for a workspace-bound describe call (`RDF-1`).
/// Never mutates the shared `tool_registry` and leaves validation, exposure,
/// effect, and scope untouched.
pub fn enrich_tool_spec_with_rdf(
  spec : @app.ToolSpec,
  dictionary : @app.WorkspaceDictionary?,
  max_bytes~ : Int32 = max_rdf_description_bytes,
) -> @app.ToolSpec {
  if dictionary is None {
    return spec
  }
  spec.with_enriched_descriptions(iri => {
    resolve_rdf_term_description(iri, dictionary, max_bytes~)
  })
}

///|
/// Returns the canonical built-in `urn:mc:vocab#` IRI for a `ProductFormFieldId`,
/// if any.
pub fn product_form_field_rdf_term(field : @app.ProductFormFieldId) -> String? {
  match field {
    Owner => Some("urn:mc:vocab#owner")
    Version => Some("urn:mc:vocab#version")
    VersioningStrategy => Some("urn:mc:vocab#versioningStrategy")
    Lifecycle => Some("urn:mc:vocab#lifecycle")
    ComponentKind => Some("urn:mc:vocab#componentKind")
    Repositories => Some("urn:mc:vocab#repository")
    CharterPreamble | CharterWhy | CharterWho | CharterNot =>
      Some("urn:mc:vocab#hasCharter")
    _ => None
  }
}

///|
/// Projects bounded, attributed RDF descriptions for every eligible field in
/// `eligibility` using the shared `RDF-1` resolver (passed into
/// `pack_form_assist_context`).
pub fn project_form_field_rdf_descriptions(
  eligibility : ComputedFormEligibility,
  dictionary : @app.WorkspaceDictionary?,
  extra_field_terms~ : Map[String, String] = Map([]),
  max_bytes~ : Int32 = max_rdf_description_bytes,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  if dictionary is None {
    return out
  }
  for field in eligibility.eligible_fields {
    let wire_key = field.to_json().stringify()
    let term_opt = match product_form_field_rdf_term(field) {
      Some(iri) => Some(iri)
      None =>
        match field {
          CustomAttribute(key~) => extra_field_terms.get(key)
          _ => extra_field_terms.get(wire_key)
        }
    }
    if term_opt is Some(iri) {
      if resolve_rdf_term_description(iri, dictionary, max_bytes~) is Some(desc) {
        out[wire_key] = desc
      }
    }
  }
  out
}
