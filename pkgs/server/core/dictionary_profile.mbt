// Dictionary hygiene profile for server-side scoring (RULE-3).
// Reports open Prose Term Audit findings as weighted OKF validation issues on
// the audited documents and selects only documents that the audit read.

///|
/// Profile constructed by the server for one evaluation to expose open Prose
/// Term Audit findings as weighted OKF validation rules under the policy root.
pub struct DictionaryProfile {
  priv findings : ReadOnlyArray[@app.WireTermAuditFinding]
  priv audited_paths : ReadOnlyArray[String]
}

///|
/// Constructs a `DictionaryProfile` from open Prose Term Audit findings and
/// the workspace-relative paths that the audit inspected.
pub fn DictionaryProfile::DictionaryProfile(
  findings~ : ReadOnlyArray[@app.WireTermAuditFinding],
  audited_paths~ : ReadOnlyArray[String],
) -> DictionaryProfile {
  { findings, audited_paths, }
}

///|
/// Constructs a `DictionaryProfile` from a `WorkspaceDictionary` and the live
/// `WorkspaceIntent` whose packet documents the Prose Term Audit inspected.
pub fn DictionaryProfile::of_workspace(
  dict : @app.WorkspaceDictionary,
  intent : @app.WorkspaceIntent,
) -> DictionaryProfile {
  let paths : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for item in intent.items {
    for doc in item.packet.documents {
      if !seen.contains(doc.path) {
        seen[doc.path] = true
        paths.push(doc.path)
      }
    }
  }
  for f in dict.findings {
    if !seen.contains(f.document_path) {
      seen[f.document_path] = true
      paths.push(f.document_path)
    }
  }
  { findings: dict.findings, audited_paths: ReadOnlyArray::from_array(paths), }
}

///|
/// The name of the rule that reports a deprecated synonym of the Prose Term
/// Audit.
let deprecated_synonym_rule : String = "dictionary-deprecated-synonym"

///|
/// The name of the rule that reports each other finding of the Prose Term
/// Audit.
let synonym_normalization_rule : String = "dictionary-synonym-normalization"

///|
/// True when the rule is one of the two rules of the `dictionary` profile.
/// Each finding of these rules is one finding of the Prose Term Audit.
pub fn is_term_audit_rule(rule : @okf.RuleName) -> Bool {
  let name = rule.to_string()
  name == deprecated_synonym_rule || name == synonym_normalization_rule
}

///|
fn dict_rule_name(name : String) -> @okf.RuleName {
  @okf.RuleName(name) catch {
    _ => abort("invalid dictionary rule name: \{name}")
  }
}

///|
fn dict_points(text : String) -> @okf.Points {
  @okf.Points(text) catch {
    _ => abort("invalid dictionary default weight: \{text}")
  }
}

///|
fn issue_for_audit_finding(
  ctx : @okf.ValidationContext,
  finding : @app.WireTermAuditFinding,
) -> @okf.Issue? {
  let message = "Prose uses '\{finding.term}'; prefer '\{finding.suggested_label}'."
  for pair in ctx.knowledge.documents() {
    let (bundle, doc) = pair
    if doc.store_path().to_string() == finding.document_path {
      return Some(@okf.Issue::at(bundle, doc, message))
    }
  }
  match (Some(@okf.StorePath(finding.document_path)) catch { _ => None }) {
    Some(sp) => Some(@okf.Issue::stray(sp, message))
    None => None
  }
}

///|
fn dictionary_rule_set(profile : DictionaryProfile) -> @okf.RuleSet {
  let audited_set : Map[String, Bool] = Map([])
  for p in profile.audited_paths {
    audited_set[p] = true
  }
  let select_audited = (view : @view.ResourceView, _text : @text.DocumentText) => {
    let path_str = match view.subject().location() {
      InWorkspace(wp) => wp.to_text()
    }
    if audited_set.contains(path_str) {
      @okf.Selection::Resource
    } else {
      @okf.Selection::NotSelected
    }
  }
  let findings = profile.findings
  let deprecated_rule = @okf.Rule(
      dict_rule_name(deprecated_synonym_rule),
      Warning,
      ctx => {
        let out : Array[@okf.Issue] = []
        for f in findings {
          if f.kind == "deprecated_synonym" {
            if issue_for_audit_finding(ctx, f) is Some(issue) {
              out.push(issue)
            }
          }
        }
        out
      },
    )
    .with_weight(dict_points("15"))
    .with_scored_parts(select_audited)
  let normalization_rule = @okf.Rule(
      dict_rule_name(synonym_normalization_rule),
      Warning,
      ctx => {
        let out : Array[@okf.Issue] = []
        for f in findings {
          if f.kind != "deprecated_synonym" {
            if issue_for_audit_finding(ctx, f) is Some(issue) {
              out.push(issue)
            }
          }
        }
        out
      },
    )
    .with_weight(dict_points("8"))
    .with_scored_parts(select_audited)
  @okf.RuleSet("dictionary", [deprecated_rule, normalization_rule])
}

///|
pub impl @okf.Profile for DictionaryProfile with fn name(_) {
  "dictionary"
}

///|
pub impl @okf.Profile for DictionaryProfile with fn rule_sets(self) {
  [dictionary_rule_set(self)]
}

///|
pub extend DictionaryProfile with @okf.Profile::{
  name,
  treats_as_asset,
  options,
  relations,
  registers,
  templates,
  vocabulary,
  severities,
  reference_fields,
  bundle_keys,
  derive_metadata,
  rule_sets,
  classifiers,
}
