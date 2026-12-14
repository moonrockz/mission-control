// Pure resource view builder and wire conversion for the server core (SRV-1).
// Reads no files and imports no I/O packages.

///|
/// The embedded base classifier pack run on every Markdown document by the
/// server: classifies any level-2 `Purpose` section (case-insensitive).
pub let base_purpose_pack_yaml : String =
  #|pack: server-base
  #|classify:
  #|  - name: base-purpose
  #|    ignore-case: true
  #|    match:
  #|      kind: section
  #|      level: 2
  #|      title: "Purpose"
  #|    assert:
  #|      type: Purpose
  #|

///|
/// Parses the server's embedded base `Purpose` classifier pack.
pub fn base_purpose_classifiers() -> Array[&@view.Classifier] {
  let origin = @packs.PackOrigin("server-base") catch {
    _ => abort("server-base pack origin is invalid")
  }
  let pack = @packs.RulePack(origin, base_purpose_pack_yaml) catch {
    e => abort("server-base pack failed to parse: \{@debug.to_string(e)}")
  }
  pack.classifiers().iter().map(r => r.to_classifier()).collect()
}

///|
/// How `resource_view_of` assembles OpenSpec classifiers relative to
/// `ViewContext.classifiers`:
/// - `DefaultForPath`: prepends built-in OpenSpec classifiers for `openspec/`
///   paths before `context.classifiers` (default for callers without a plan).
/// - `PlanOrdered`: runs `context.classifiers` in the exact order produced by
///   `RulePlan::classifiers_for`, matching `kb validate` (TIER-4) and enabling
///   native OpenSpec bundles outside `openspec/`.
#derive(Eq, Debug)
pub(all) enum ViewClassifierMode {
  DefaultForPath
  PlanOrdered
}

///|
pub extend ViewClassifierMode with Eq::{not_equal, equal}

///|
pub extend ViewClassifierMode with @debug.Debug::{to_repr}

///|
/// Prepared inputs for `resource_view_of`. Holds no file handles and performs
/// no I/O.
///
/// `registry` has the structure providers of the workspace. A registry with
/// the provider of an extension holds a set of extensions, which keeps the
/// answer of its first question, so a context is for one request: a caller
/// makes a new one for each request and keeps none.
///
/// `refused_structure` is the problem of a refused structure declaration that
/// names the file extension of the subject, when no provider of the registry
/// has that file extension. The view then has no outline, as the view of a
/// document whose provider failed.
pub struct ViewContext {
  subject : @view.Subject
  registry : @view.ProviderRegistry
  refused_structure : @extension.StructureProblem?
  classifiers : ReadOnlyArray[(&@view.Classifier, @view.FactOrigin)]
  lexicon : @ears.Lexicon?
  caller_facts : ReadOnlyArray[(@view.Fact, @view.FactOrigin)]
  limits : @packs.RegoClassifierLimits
  classifier_mode : ViewClassifierMode
}

///|
/// Constructs a `ViewContext`. The default registry has the Markdown
/// provider.
pub fn ViewContext::ViewContext(
  subject~ : @view.Subject,
  registry~ : @view.ProviderRegistry = @markdown.default_registry(),
  refused_structure? : @extension.StructureProblem,
  classifiers~ : ArrayView[(&@view.Classifier, @view.FactOrigin)] = [],
  lexicon? : @ears.Lexicon,
  caller_facts~ : ArrayView[(@view.Fact, @view.FactOrigin)] = [],
  limits~ : @packs.RegoClassifierLimits = @packs.RegoClassifierLimits::default(),
  classifier_mode~ : ViewClassifierMode = DefaultForPath,
) -> ViewContext {
  {
    subject,
    registry,
    refused_structure,
    classifiers: ReadOnlyArray::from_array(classifiers),
    lexicon,
    caller_facts: ReadOnlyArray::from_array(caller_facts),
    limits,
    classifier_mode,
  }
}

///|
/// Result of `resource_view_of`: the built `ResourceView` and any provider
/// problems (such as `NoOutline`).
#derive(Eq, Debug)
pub struct ViewOutcome {
  view : @view.ResourceView
  problems : ReadOnlyArray[@app.WireViewProblem]
}

///|
fn workspace_path_of(subject : @view.Subject) -> @resource.WorkspacePath {
  match subject.location() {
    InWorkspace(path) => path
  }
}

///|
fn metadata_facts_for_text(
  raw_path : String,
  raw_text : String,
  is_openspec : Bool,
) -> ReadOnlyArray[(@view.Fact, @view.FactOrigin)] {
  let store_path = @okf.StorePath(raw_path) catch { _ => return [] }
  let rel = if is_openspec {
    raw_path["openspec/".length():].to_owned()
  } else {
    raw_path
  }
  let bundle_path = @okf.BundlePath("/" + rel) catch { _ => return [] }
  let mut doc = @okf.Document(bundle_path, store_path, raw_text)
  if is_openspec && !doc.has_frontmatter_block() {
    if @openspec.derived_fields(doc) is Some(fields) {
      doc = doc.with_derived(fields)
    }
  }
  @knowledge.metadata_facts(doc)
}

///|
/// Pure function that builds the `ResourceView` of `text` from a prepared
/// `ViewContext`. Reads no files.
///
/// Uses the provider registry of the context, metadata facts (frontmatter or derived
/// OpenSpec fields), the embedded base `Purpose` rule pack, OpenSpec profile
/// classifiers with `context.lexicon` for documents in the `openspec/` tree,
/// and any extra classifiers and caller facts in `context`.
pub fn resource_view_of(
  text : @text.DocumentText,
  context : ViewContext,
) -> ViewOutcome raise @view.ViewError {
  let ws_path = workspace_path_of(context.subject)
  let raw_path = ws_path.to_text()
  let is_openspec = raw_path.has_prefix("openspec/")
  let registry = context.registry
  let metadata = metadata_facts_for_text(raw_path, text.as_str(), is_openspec)
  let classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = []
  for c in base_purpose_classifiers() {
    classifiers.push(
      (@packs.without_classifier_problems(c), @view.FactOrigin::BuiltIn),
    )
  }
  if context.classifier_mode is DefaultForPath && is_openspec {
    let profile = @openspec.OpenSpecProfile(lexicon?=context.lexicon)
    for
      c in @openspec.openspec_classifiers(
        dialects=profile.dialects()[:],
        limits=context.limits,
      ) {
      classifiers.push((c, @view.FactOrigin::BuiltIn))
    }
  }
  for pair in context.classifiers {
    classifiers.push((@packs.without_classifier_problems(pair.0), pair.1))
  }
  let (outline, problems) : (@view.Outline, Array[@app.WireViewProblem]) = match
    context.refused_structure {
    // No provider has the file extension, and a refused declaration names it. This is one
    // path with a provider that failed, so the view has no fact of a classifier either.
    Some(refused) =>
      (@view.Outline::empty_for(text), [NoOutline(reason=refused.message())])
    None =>
      try registry.outline_for_workspace_path(ws_path, text) catch {
        ParseFailed(message~, ..) =>
          (@view.Outline::empty_for(text), [NoOutline(reason=message)])
        InvalidOutline(error) =>
          (
            @view.Outline::empty_for(text),
            [NoOutline(reason=@debug.to_string(error))],
          )
      } noraise {
        ol => (ol, [])
      }
  }
  let active_classifiers : Array[(&@view.Classifier, @view.FactOrigin)] = if problems.is_empty() {
    classifiers
  } else {
    []
  }
  let effective_caller_facts : Array[(@view.Fact, @view.FactOrigin)] = if problems.is_empty() {
    context.caller_facts.iter().collect()
  } else {
    context.caller_facts
    .iter()
    .filter(pair => pair.0.target() is Whole)
    .collect()
  }
  let view = @view.build_view(
    subject=context.subject,
    text~,
    outline~,
    metadata_facts=metadata[:],
    caller_facts=effective_caller_facts[:],
    classifiers=active_classifiers[:],
  )
  { view, problems: ReadOnlyArray::from_array(problems[:]), }
}

///|
fn location_to_wire(loc : @resource.Location) -> @app.WireLocation {
  match loc {
    InWorkspace(path) => InWorkspace(path=path.to_text())
  }
}

///|
fn subject_to_wire(subject : @view.Subject) -> @app.WireSubject {
  match subject {
    Bound(id~, at~) => {
      let wire_id = @app.ResourceId(id.to_text()) catch {
        _ => abort("resource id is not a valid contract resource URN")
      }
      Bound(id=wire_id, at=location_to_wire(at))
    }
    Unbound(at~) => Unbound(at=location_to_wire(at))
  }
}

///|
fn part_kind_to_wire(kind : @view.PartKind) -> @app.WirePartKind {
  match kind {
    Section(level~) => Section(level~)
    Heading(level~) => Heading(level~)
    Paragraph => Paragraph
    List => List
    ListItem => ListItem
    Table => Table
    CodeBlock => CodeBlock
    Quote => Quote
    Custom(name) => Custom(name~)
  }
}

///|
fn selector_to_wire(sel : @view.Selector) -> @app.WireSelector {
  match sel {
    TextSpan(r) => TextSpan(start=r.start(), end=r.end())
    Scheme(scheme, value) => Scheme(scheme=scheme.as_str(), value~)
  }
}

///|
fn target_to_wire(target : @view.Target) -> @app.WireFactTarget {
  match target {
    Whole => Whole
    Part(key) => Part(key=key.as_str())
    Within(key, r) => Within(key=key.as_str(), start=r.start(), end=r.end())
  }
}

///|
fn origin_to_wire(origin : @view.FactOrigin) -> @app.WireFactOrigin {
  match origin {
    OfResource => OfResource
    BuiltIn => BuiltIn
    PolicyRoot => PolicyRoot
    BundleLayer(label) => BundleLayer(label=label.as_str())
    CommandLine => CommandLine
  }
}

///|
/// Converts a `ViewOutcome` (plus any shell-side `InputNotUsed` problems) into
/// the wire `ResourceViewReply`, preserving every fact once with all its
/// origins and asserted origins.
pub fn resource_view_to_wire(
  outcome : ViewOutcome,
  extra_problems~ : ArrayView[@app.WireViewProblem] = [],
) -> @app.ResourceViewReply {
  let view = outcome.view
  let parts : Array[@app.WirePart] = []
  for p in view.outline().all_parts() {
    parts.push({
      key: p.key().as_str(),
      kind: part_kind_to_wire(p.kind()),
      title: p.title(),
      selector: selector_to_wire(p.selector()),
    })
  }
  let facts : Array[@app.WireFact] = []
  for entry in view.classification().fact_entries() {
    let f = entry.fact()
    facts.push({
      target: target_to_wire(f.target()),
      key: f.key().as_str(),
      value: f.value(),
      origins: ReadOnlyArray::from_array(
        entry.origins().iter().map(origin_to_wire).collect(),
      ),
      asserted: ReadOnlyArray::from_array(
        entry.asserted_origins().iter().map(origin_to_wire).collect(),
      ),
    })
  }
  let problems : Array[@app.WireViewProblem] = outcome.problems.iter().collect()
  for p in extra_problems {
    problems.push(p)
  }
  {
    subject: subject_to_wire(view.subject()),
    fingerprint: view.fingerprint().as_str(),
    parts: ReadOnlyArray::from_array(parts[:]),
    facts: ReadOnlyArray::from_array(facts[:]),
    problems: ReadOnlyArray::from_array(problems[:]),
  }
}

///|
/// Raised when a wire `ResourceViewReply` violates a domain rule of
/// `moonrockz/resource/view`.
#derive(Eq, Debug)
pub(all) suberror WireViewError {
  InvalidWireView(reason~ : String)
}

///|
fn origin_from_wire(
  o : @app.WireFactOrigin,
) -> @view.FactOrigin raise WireViewError {
  match o {
    OfResource => OfResource
    BuiltIn => BuiltIn
    PolicyRoot => PolicyRoot
    BundleLayer(label~) => {
      let l = @view.LayerLabel(label) catch {
        e => raise InvalidWireView(reason=@debug.to_string(e))
      }
      BundleLayer(l)
    }
    CommandLine => CommandLine
  }
}

///|
/// Converts a wire `ResourceViewReply` into a validated `@view.ResourceView`
/// against `text_length` (the code-point length of the paired text).
pub fn resource_view_from_wire(
  reply : @app.ResourceViewReply,
  text_length : Int32,
) -> @view.ResourceView raise WireViewError {
  let loc_of = (wl : @app.WireLocation) => {
    match wl {
      InWorkspace(path~) => {
        let wp = @resource.WorkspacePath(path) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        @resource.Location::InWorkspace(wp)
      }
    }
  }
  let subject : @view.Subject = match reply.subject {
    Bound(id~, at~) => {
      let rid = @resource.ResourceId(id.to_string()) catch {
        e => raise InvalidWireView(reason=@debug.to_string(e))
      }
      Bound(id=rid, at=loc_of(at))
    }
    Unbound(at~) => Unbound(at=loc_of(at))
  }
  let fingerprint = @text.Fingerprint(reply.fingerprint) catch {
    e => raise InvalidWireView(reason=@debug.to_string(e))
  }
  let flat_parts : Array[@view.FlatPart] = []
  for wp in reply.parts {
    let key = @view.PartKey(wp.key) catch {
      e => raise InvalidWireView(reason=@debug.to_string(e))
    }
    let kind : @view.PartKind = match wp.kind {
      Section(level~) => Section(level~)
      Heading(level~) => Heading(level~)
      Paragraph => Paragraph
      List => List
      ListItem => ListItem
      Table => Table
      CodeBlock => CodeBlock
      Quote => Quote
      Custom(name~) => Custom(name)
    }
    let selector : @view.Selector = match wp.selector {
      TextSpan(start~, end~) => {
        let r = @text.TextRange(start~, end~) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        TextSpan(r)
      }
      Scheme(scheme~, value~) => {
        let sc = @view.SelectorScheme(scheme) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        Scheme(sc, value)
      }
    }
    flat_parts.push(@view.FlatPart(key~, kind~, title?=wp.title, selector~))
  }
  let outline = @view.Outline::from_flat(text_length~, flat_parts=flat_parts[:]) catch {
    e => raise InvalidWireView(reason=@debug.to_string(e))
  }
  let mut classification = @view.Classification::empty(
    subject~,
    fingerprint~,
    outline=outline.digest(),
  )
  for wf in reply.facts {
    if wf.origins.is_empty() {
      raise InvalidWireView(reason="fact must have at least one origin")
    }
    if !(wf.target is Whole) && !wf.asserted.is_empty() {
      raise InvalidWireView(
        reason="asserted origins are only allowed for Whole facts",
      )
    }
    for ao in wf.asserted {
      if !wf.origins.contains(ao) {
        raise InvalidWireView(
          reason="asserted origin must also appear in origins",
        )
      }
    }
    let target : @view.Target = match wf.target {
      Whole => Whole
      Part(key~) => {
        let pk = @view.PartKey(key) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        @view.Target::Part(pk)
      }
      Within(key~, start~, end~) => {
        let pk = @view.PartKey(key) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        let r = @text.TextRange(start~, end~) catch {
          e => raise InvalidWireView(reason=@debug.to_string(e))
        }
        Within(pk, r)
      }
    }
    let fk = @view.FactKey(wf.key) catch {
      e => raise InvalidWireView(reason=@debug.to_string(e))
    }
    let fact = @view.Fact(target~, key=fk, value=wf.value)
    for wo in wf.origins {
      let origin = origin_from_wire(wo)
      let is_asserted = wf.target is Whole && wf.asserted.contains(wo)
      classification = classification.with_fact(
        fact,
        origin,
        asserted=is_asserted,
      )
    }
  }
  @view.ResourceView(subject~, fingerprint~, outline~, classification~) catch {
    e => raise InvalidWireView(reason=@debug.to_string(e))
  }
}

///|
pub extend ViewOutcome with Eq::{not_equal, equal}

///|
pub extend ViewOutcome with @debug.Debug::{to_repr}

///|
pub extend WireViewError with Eq::{not_equal, equal}

///|
pub extend WireViewError with @debug.Debug::{to_repr}
