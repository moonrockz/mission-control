///|
/// Host limits passed to profile Rego classifiers during view construction
/// (mirrors `LIMIT-1` without introducing a dependency on `moonrockz/mission-control-knowledge/packs`).
#derive(Eq, Debug)
pub(all) struct ClassifierHostLimits {
  per_classifier_steps : Int32
  total_view_steps : Int64
  max_fact_objects_base : Int32
  max_code_points_base : Int32
}

///|
pub extend ClassifierHostLimits with Eq::{not_equal, equal}

///|
pub extend ClassifierHostLimits with @debug.Debug::{to_repr}

///|
/// A profile extends OKF with conventions: vocabulary, derived metadata,
/// registers, references, templates and rules. Every method has a default, so
/// a profile implements only what it adds. The methods that define keys,
/// registers, references, templates, rules and severities can raise
/// typed errors. Validation reports each invalid profile.
pub(open) trait Profile {
  /// The profile name, used in reports.
  fn name(Self) -> String
  /// Concept frontmatter keys that this profile defines.
  fn vocabulary(Self) -> Array[@okf.KeyDefinition] raise @okf.ValueError = _
  /// Root index frontmatter keys that turn on profile behavior for a bundle.
  fn bundle_keys(Self) -> Array[@okf.KeyDefinition] raise @okf.ValueError = _
  /// Keep a Markdown file as an opaque asset. Any profile returning true wins.
  fn treats_as_asset(Self, @okf.BundlePath) -> Bool = _
  /// Metadata for a document without frontmatter, from its path and body.
  fn derive_metadata(Self, @okf.Document) -> @okf.Fields? = _
  /// Typed views of concepts of one type.
  fn registers(Self) -> Array[@okf.Register] raise @okf.ValueError = _
  /// Frontmatter fields whose values name documents.
  fn reference_fields(Self) -> Array[@okf.ReferenceField] raise @okf.ValueError = _
  /// Templates for new concepts.
  fn templates(Self) -> Array[@okf.Template] raise @okf.ValueError = _
  /// Rule sets that validation runs.
  fn rule_sets(Self) -> Array[RuleSet] raise RuleDefinitionError = _
  /// Options that this profile prefers. The caller's options win.
  fn options(Self) -> @okf.Options? = _
  /// Links that the profile adds to the graph for a document, such as links
  /// that its path or frontmatter implies.
  fn relations(Self, @okf.Bundle, @okf.Document) -> Array[@okf.Link] = _
  /// Rule severities that this profile prefers. The caller's config wins.
  fn severities(Self) -> Array[(RuleName, Severity)] raise RuleDefinitionError = _
  /// Classifiers that this profile provides for resource views.
  fn classifiers(Self) -> Array[&@view.Classifier] = _
  /// Classifiers that this profile provides for resource views under explicit
  /// caller host limits (`LIMIT-1`). Defaults to `self.classifiers()`.
  fn classifiers_with_limits(Self, ClassifierHostLimits) -> Array[
    &@view.Classifier,
  ] = _
}

///|
impl Profile with fn treats_as_asset(_, _) {
  false
}

///|
impl Profile with fn relations(_, _, _) {
  []
}

///|
impl Profile with fn vocabulary(_) {
  []
}

///|
impl Profile with fn bundle_keys(_) {
  []
}

///|
impl Profile with fn derive_metadata(_, _) {
  None
}

///|
impl Profile with fn registers(_) {
  []
}

///|
impl Profile with fn reference_fields(_) {
  []
}

///|
impl Profile with fn templates(_) {
  []
}

///|
impl Profile with fn rule_sets(_) {
  []
}

///|
impl Profile with fn options(_) {
  None
}

///|
impl Profile with fn classifiers_with_limits(self, _limits) {
  self.classifiers()
}

///|
/// The first derived metadata from `profiles`, in order.
fn derive_with(
  profiles : ArrayView[&Profile],
  doc : @okf.Document,
) -> @okf.Fields? {
  for profile in profiles {
    match profile.derive_metadata(doc) {
      Some(fields) => return Some(fields)
      None => ()
    }
  }
  None
}

///|
/// Two profiles that define the same key or register differently.
#derive(Eq, Debug)
pub(all) enum ProfileConflict {
  /// Two profiles define the frontmatter key with different values.
  KeyConflict(key~ : @okf.FieldKey, first~ : String, second~ : String)
  /// Two profiles define a register for the same concept type differently.
  RegisterConflict(
    concept_type~ : @okf.ConceptType,
    first~ : String,
    second~ : String,
  )
  /// A profile definition breaks a rule of a value type.
  ProfileInvalid(profile~ : String, error~ : @okf.ValueError)
  InvalidProfileRule(profile~ : String, error~ : RuleDefinitionError)
}

///|
fn same_register(a : @okf.Register, b : @okf.Register) -> Bool {
  a.name() == b.name() &&
  a.id_rule() == b.id_rule() &&
  a.state_key() == b.state_key() &&
  a.states() == b.states() &&
  a.supersedes_key() == b.supersedes_key() &&
  a.superseded_by_key() == b.superseded_by_key() &&
  a.bundle_flag() == b.bundle_flag()
}

///|
/// The conflicts between `profiles`, and the profiles whose definitions break
/// a rule. The library never selects one definition in silence; a caller
/// reports the conflicts or removes a profile.
pub fn profile_conflicts(
  profiles : ArrayView[&Profile],
) -> Array[ProfileConflict] {
  let out = []
  let keys : Map[@okf.FieldKey, (String, @okf.KeyDefinition)] = Map([])
  let registers : Map[@okf.ConceptType, (String, @okf.Register)] = Map([])
  let register_names : Array[@okf.RegisterName] = []
  let references : Array[(String, @okf.ReferenceField)] = []
  for profile in profiles {
    let name = profile.name()
    try {
      for def in profile.vocabulary() {
        match keys.get(def.key) {
          Some((first, other)) if other.values != def.values =>
            out.push(KeyConflict(key=def.key, first~, second=name))
          Some(_) => ()
          None => keys[def.key] = (name, def)
        }
      }
      for register in profile.registers() {
        register_names.push(register.name())
        match registers.get(register.concept_type()) {
          Some((first, other)) if !same_register(other, register) =>
            out.push(
              RegisterConflict(
                concept_type=register.concept_type(),
                first~,
                second=name,
              ),
            )
          Some(_) => ()
          None => registers[register.concept_type()] = (name, register)
        }
      }
      for field in profile.reference_fields() {
        references.push((name, field))
      }
      profile.bundle_keys() |> ignore
      profile.templates() |> ignore
      try {
        profile.rule_sets() |> ignore
        profile.severities() |> ignore
      } catch {
        e => out.push(InvalidProfileRule(profile=name, error=e))
      }
    } catch {
      e => out.push(ProfileInvalid(profile=name, error=e))
    }
  }
  // A reference field must name a register that some profile defines.
  for pair in references {
    match pair.1.kind {
      RecordRef(register~) if !register_names.contains(register) =>
        out.push(
          ProfileInvalid(
            profile=pair.0,
            error=UnknownRegister(register=register.to_string()),
          ),
        )
      _ => ()
    }
  }
  out
}

///|
/// The options to load with: the caller's options when given, else the
/// options of the first profile that has some, else the OKF v0.3 defaults.
pub fn effective_options(
  profiles : ArrayView[&Profile],
  caller? : @okf.Options,
) -> @okf.Options {
  match caller {
    Some(o) => o
    None => {
      for profile in profiles {
        match profile.options() {
          Some(o) => return o
          None => ()
        }
      }
      @okf.Options::default()
    }
  }
}

///|
/// Every register of `profiles`. A profile whose registers raise adds none;
/// `validate` reports it, and the registers of the other profiles stay.
pub fn registers_of(profiles : ArrayView[&Profile]) -> Array[@okf.Register] {
  let out = []
  for profile in profiles {
    let registers = profile.registers() catch { _ => [] }
    for r in registers {
      out.push(r)
    }
  }
  out
}

///|
pub extend ProfileConflict with Eq::{not_equal, equal}

///|
pub extend ProfileConflict with @debug.Debug::{to_repr}

///|
impl Profile with fn severities(_) {
  []
}

///|
impl Profile with fn classifiers(_) {
  []
}
