// The built-in profile `planning`: the keys, the links and the rules of
// milestones, workstreams and roadmaps.

///|
/// The profile for milestones, workstreams and roadmaps.
pub struct PlanningProfile {
  priv types : @types.TypeIndex
  priv workspace : PlanningWorkspace?
}

///|
/// Makes the profile. `types` has the declared types of the workspace.
/// `workspace` has each bundle of the workspace, when a run reports on only some
/// of them: the rules find the target of a link and a repeated identifier there.
pub fn PlanningProfile::PlanningProfile(
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
  workspace? : PlanningWorkspace,
) -> PlanningProfile {
  { types, workspace, }
}

///|
pub impl @knowledge.Profile for PlanningProfile with fn name(_) {
  "planning"
}

///|
pub impl @knowledge.Profile for PlanningProfile with fn vocabulary(_) {
  [
    @okf.KeyDefinition(
      @okf.FieldKey("id"),
      description="Permanent identifier of a milestone or of a workstream.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("owner"),
      description="Owning team or person.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("target"),
      description="Day (YYYY-MM-DD) or month (YYYY-MM) when the team expects to reach a milestone.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("workstream"),
      description="Path link to the workstream of a milestone.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("products"),
      description="Path links to products.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey(maps_to_key),
      description="Addresses of the equivalents of a milestone on outside platforms, such as a GitHub milestone. Optional.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("milestones"),
      description="Ordered entries of a roadmap, each with a milestone path and an optional confidence.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived"),
      description="Boolean flag marking an archived historical record.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived_at"),
      description="ISO date (YYYY-MM-DD or YYYY-MM) when the resource was archived.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived_note"),
      description="Short note recording why the resource was archived.",
    ),
  ]
}

///|
pub impl @knowledge.Profile for PlanningProfile with fn relations(
  self,
  bundle,
  doc,
) {
  let out : Array[@okf.Link] = []
  let add = (label : String, target : String) => {
    if self.link(bundle, doc, label, target) is Some(link) &&
      !out.contains(link) {
      out.push(link)
    }
  }
  match doc_type(doc, types=self.types) {
    Some(Milestone) => {
      let milestone = Milestone::of_document(doc)
      if milestone.workstream is Some(target) {
        add("workstream", target)
      }
      for target in milestone.products {
        add("products", target)
      }
    }
    Some(Roadmap) =>
      for entry in Roadmap::of_document(doc).entries {
        add("milestones", entry.target)
      }
    Some(Workstream) | None => ()
  }
  out
}

///|
/// The link of the graph for a path in a field. A target that is not there gives
/// no link, because `planning-invalid-link` and `roadmap-invalid-milestone`
/// report it. With a workspace, a target in a bundle that the run does not have
/// also gives none: the graph would report it as a broken link.
fn PlanningProfile::link(
  self : PlanningProfile,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  label : String,
  target : String,
) -> @okf.Link? {
  match self.workspace_document(doc) {
    None => @product.field_link(bundle, doc, label, target)
    Some((workspace, (own_bundle, own))) =>
      workspace
      .resolve(own_bundle, own, target)
      .bind(pair => workspace.run_path(doc, own_bundle, pair.0, pair.1))
      .map(path => @okf.Link(label, path))
  }
}

///|
pub impl @knowledge.Profile for PlanningProfile with fn rule_sets(self) {
  let rule = (
    name : String,
    check : (PlanningProfile, @knowledge.ValidationContext) -> Array[
      @knowledge.Issue,
    ],
  ) => {
    @knowledge.Rule(@knowledge.RuleName(name), Warning, ctx => check(self, ctx))
  }
  [
    @knowledge.RuleSet("planning", [
      rule("milestone-missing-owner", check_missing_owner),
      rule("milestone-missing-conditions", check_missing_conditions),
      rule("milestone-invalid-target", check_invalid_target),
      rule("milestone-invalid-mapping", check_invalid_mapping),
      rule("planning-invalid-id", check_invalid_id),
      rule("planning-duplicate-id", check_duplicate_id),
      rule("planning-invalid-link", check_invalid_link),
      rule("roadmap-invalid-milestone", check_roadmap_entries),
    ]),
  ]
}

///|
/// The active planning documents of the run.
fn PlanningProfile::active(
  self : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[(@okf.Bundle, @okf.Document, PlanningDocType)] {
  let out : Array[(@okf.Bundle, @okf.Document, PlanningDocType)] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    if doc_type(doc, types=self.types) is Some(kind) &&
      !@product.is_archived(doc) {
      out.push((bundle, doc, kind))
    }
  }
  out
}

///|
/// The document that a path of a planning document names, when it is active,
/// and the name of that document.
fn PlanningProfile::active_target(
  self : PlanningProfile,
  ctx : @knowledge.ValidationContext,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  target : String,
) -> (String, @okf.Document)? {
  let found = match self.workspace_document(doc) {
    Some((workspace, (own_bundle, own))) =>
      workspace
      .resolve(own_bundle, own, target)
      .map(pair => (workspace.document_name(pair.0, pair.1), pair.1))
    None =>
      @product.resolve_path_ref(self.scope_of(ctx, bundle), bundle, doc, target).map(pair => {
          (@okf.DocKey::of(pair.0, pair.1).to_string(), pair.1)
        },
      )
  }
  found.filter(pair => !@product.is_archived(pair.1))
}

///|
/// The bundles of the run in which a document of `bundle` can find others. With
/// a workspace this is only its own bundle: a command can check more bundles in
/// one run than the server, and both must give the same findings.
fn PlanningProfile::scope_of(
  self : PlanningProfile,
  ctx : @knowledge.ValidationContext,
  bundle : @okf.Bundle,
) -> @okf.Knowledge {
  if self.workspace is None {
    ctx.knowledge
  } else {
    @okf.Knowledge([bundle])
  }
}

///|
/// The workspace, and the document of it that is the same file as `doc`.
fn PlanningProfile::workspace_document(
  self : PlanningProfile,
  doc : @okf.Document,
) -> (PlanningWorkspace, (@okf.Bundle, @okf.Document))? {
  self.workspace.bind(workspace => {
    workspace.same_document(doc).map(pair => (workspace, pair))
  })
}

///|
/// The name of a document of the run in a message.
fn PlanningProfile::name_of(
  self : PlanningProfile,
  bundle : @okf.Bundle,
  doc : @okf.Document,
) -> String {
  match self.workspace_document(doc) {
    Some((workspace, (own_bundle, own))) =>
      workspace.document_name(own_bundle, own)
    None => @okf.DocKey::of(bundle, doc).to_string()
  }
}

///|
fn check_missing_owner(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    if kind is Milestone && Milestone::of_document(doc).owner is None {
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          "milestone `\{doc.display_title()}` has no `owner`",
          line?=doc.metadata().line_of("owner"),
        ),
      )
    }
  }
  out
}

///|
fn check_missing_conditions(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    if kind is Milestone && Milestone::of_document(doc).conditions.is_empty() {
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          "milestone `\{doc.display_title()}` has no list item in a section `Conditions`",
          hint="Add `## Conditions` with one list item for each fact that is true when the milestone is reached.",
        ),
      )
    }
  }
  out
}

///|
fn check_invalid_target(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    guard kind is Milestone && doc.metadata().contains("target") else {
      continue
    }
    let written = field_text(doc, "target")
    // An empty field is the same as no field.
    if written is None && doc.metadata().get("target") is Some(Null | Scalar(_)) {
      continue
    }
    if written.bind(TargetDate::parse) is None {
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          "target `\{written.unwrap_or("<not a text>")}` is not a day `YYYY-MM-DD` or a month `YYYY-MM`",
          line?=doc.metadata().line_of("target"),
        ),
      )
    }
  }
  out
}

///|
/// Checks the form of the addresses only. A platform that Mission Control
/// cannot read is not a fault.
fn check_invalid_mapping(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    guard kind is Milestone else { continue }
    let entries = match doc.metadata().get(maps_to_key) {
      None | Some(Null) => []
      Some(Scalar(text)) if text.trim().is_empty() => []
      Some(Seq(items)) => items.iter().collect()
      Some(value) => [value]
    }
    for item in entries {
      let written = match item {
        Scalar(text) => {
          if MappedAddress::parse(text) is Some(_) {
            continue
          }
          text
        }
        _ => "<not a text>"
      }
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          "maps_to `\{written}` is not an `https` address with a host and a path",
          line?=doc.metadata().line_of(maps_to_key),
          hint="Copy the address from the browser, such as `https://github.com/acme/billing/milestone/7`.",
        ),
      )
    }
  }
  out
}

///|
fn check_invalid_id(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    guard kind is (Milestone | Workstream) && document_id(doc) is None else {
      continue
    }
    let name = kind.name().to_lower()
    let message = match field_text(doc, "id") {
      Some(id) =>
        "id `\{id}` of a \{name} is not 1 to 64 ASCII letters, digits, `-` or `_` with a letter or a digit first"
      None => "\{name} `\{doc.display_title()}` has no `id`"
    }
    out.push(
      @knowledge.Issue::at(
        bundle,
        doc,
        message,
        line?=doc.metadata().line_of("id"),
        hint="The workflow ledger uses the `id` to link work. Do not change it later.",
      ),
    )
  }
  out
}

///|
/// An identifier is permanent, so an archived document keeps its own.
fn check_duplicate_id(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let key_of = (doc : @okf.Document) => {
    match (doc_type(doc, types=profile.types), document_id(doc)) {
      (Some(Milestone), Some(id)) => Some("milestone:\{id.to_string()}")
      (Some(Workstream), Some(id)) => Some("workstream:\{id.to_string()}")
      _ => None
    }
  }
  // The names of the documents for each type and identifier.
  let names_in = (
    documents : Array[(@okf.Bundle, @okf.Document)],
    name_of : (@okf.Bundle, @okf.Document) -> String,
  ) => {
    let names : Map[String, Array[String]] = Map([])
    for pair in documents {
      if key_of(pair.1) is Some(key) {
        names.get_or_init(key, () => []).push(name_of(pair.0, pair.1))
      }
    }
    names
  }
  let in_workspace = match profile.workspace {
    Some(workspace) =>
      names_in(workspace.concepts(), (bundle, doc) => {
        workspace.document_name(bundle, doc)
      })
    None => Map([])
  }
  let in_run = (knowledge : @okf.Knowledge) => {
    names_in(knowledge.concepts(), (bundle, doc) => profile.name_of(bundle, doc))
  }
  let shared = if profile.workspace is None {
    Some(in_run(ctx.knowledge))
  } else {
    None
  }
  let out : Array[@knowledge.Issue] = []
  for bundle in ctx.knowledge.bundles() {
    let nearby = shared.unwrap_or_else(() => {
      in_run(profile.scope_of(ctx, bundle))
    })
    for doc in bundle.concepts() {
      guard key_of(doc) is Some(key) && document_id(doc) is Some(id) else {
        continue
      }
      let own = profile.name_of(bundle, doc)
      let others : Array[String] = []
      for names in [in_workspace, nearby] {
        for name in names.get(key).unwrap_or([]) {
          if name != own && !others.contains(name) {
            others.push(name)
          }
        }
      }
      if others.is_empty() {
        continue
      }
      others.sort_by((a, b) => a.lexical_compare(b))
      out.push(
        @knowledge.Issue::at(
          bundle,
          doc,
          "id `\{id.to_string()}` is also the id of `\{others.join("`, `")}`",
          line?=doc.metadata().line_of("id"),
          hint="An id is permanent, also for an archived document. Give the newer document a different id.",
        ),
      )
    }
  }
  out
}

///|
fn check_invalid_link(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    guard kind is Milestone else { continue }
    let milestone = Milestone::of_document(doc)
    if milestone.workstream is Some(target) {
      let valid = match profile.active_target(ctx, bundle, doc, target) {
        Some((_, found)) =>
          doc_type(found, types=profile.types) is Some(Workstream)
        None => false
      }
      if !valid {
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "workstream link `\{target}` does not resolve to an active `type: Workstream` document",
            line?=doc.metadata().line_of("workstream"),
          ),
        )
      }
    }
    for target in milestone.products {
      let valid = match profile.active_target(ctx, bundle, doc, target) {
        Some((_, found)) =>
          @product.doc_type(found, types=profile.types)
          is Some(Product | ProductSuite)
        None => false
      }
      if !valid {
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "products link `\{target}` does not resolve to an active `type: Product` or `type: Product Suite` document",
            line?=doc.metadata().line_of("products"),
          ),
        )
      }
    }
  }
  out
}

///|
fn check_roadmap_entries(
  profile : PlanningProfile,
  ctx : @knowledge.ValidationContext,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for entry in profile.active(ctx) {
    let (bundle, doc, kind) = entry
    guard kind is Roadmap else { continue }
    let seen : Array[String] = []
    let line = doc.metadata().line_of("milestones")
    for i, item in Roadmap::of_document(doc).entries {
      let target = item.target
      let message = if target.is_empty() {
        Some("entry \{i + 1} of `milestones` names no milestone")
      } else {
        match profile.active_target(ctx, bundle, doc, target) {
          Some((name, found)) if doc_type(found, types=profile.types)
            is Some(Milestone) =>
            if seen.contains(name) {
              Some("milestone `\{target}` is on the roadmap more than one time")
            } else {
              seen.push(name)
              None
            }
          _ =>
            Some(
              "milestone `\{target}` does not resolve to an active `type: Milestone` document",
            )
        }
      }
      if message is Some(text) {
        out.push(@knowledge.Issue::at(bundle, doc, text, line?))
      }
    }
  }
  out
}

///|
pub extend PlanningProfile with @knowledge.Profile::{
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
