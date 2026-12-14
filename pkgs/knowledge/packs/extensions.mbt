// The extensions of a rule plan (PLAN-1 and INST-1 of the change
// `add-extension-host`): the source that a caller gives, the uses that the
// plan records, the scope of its calls, and the two rules of the merge that
// report an extension that is unavailable and a call port that its host stopped.

///|
/// What a merge asks for the extensions that its rule layers use. It gives a
/// new set of extensions at each question. The merge asks for one set for each
/// rule layer that uses an extension, so each rule layer of each rule plan has
/// its own call ports.
pub struct ExtensionSource {
  priv open : () -> @extension.ExtensionSet
}

///|
/// A source from the function that makes a new set of extensions.
pub fn ExtensionSource::ExtensionSource(
  open : () -> @extension.ExtensionSet,
) -> ExtensionSource {
  { open, }
}

///|
/// The source of a caller without extensions: no extension has a name.
pub fn ExtensionSource::none() -> ExtensionSource {
  { open: () => @extension.ExtensionSet::empty(), }
}

///|
/// A use of an extension: a rule layer whose rule sources name it.
#derive(Eq, Debug)
pub struct ExtensionUse {
  name : @extension.ExtensionName
  layer : LayerOrigin
}

///|
pub fn ExtensionUse::ExtensionUse(
  name : @extension.ExtensionName,
  layer : LayerOrigin,
) -> ExtensionUse {
  { name, layer, }
}

///|
/// The extensions that a rule source names: the extensions of the classifier
/// rules of a rule pack that parsed, and then the extensions of the checks of
/// its rules, each name one time. No other kind of rule source names an
/// extension.
pub fn RuleSource::extension_names(
  self : RuleSource,
) -> ReadOnlyArray[@extension.ExtensionName] {
  match self {
    PackSource(Loaded(pack)) => pack.extension_names()
    ProfileSource(_) | PackSource(Invalid(_, _)) | RegoSource(_) => []
  }
}

///|
/// The uses of the rule sources of one rule layer: each name one time, in the
/// order of the sources. A caller gives them to `RulePlan::merge`.
pub fn extension_uses_of(
  sources : ArrayView[RuleSource],
  layer : LayerOrigin,
) -> Array[ExtensionUse] {
  let uses : Array[ExtensionUse] = []
  for source in sources {
    for name in source.extension_names() {
      let use_ = ExtensionUse(name, layer)
      if !uses.contains(use_) {
        uses.push(use_)
      }
    }
  }
  uses
}

///|
/// What a rule plan knows about an extension that it uses, without the call
/// port.
#derive(Eq, Debug)
pub(all) enum ExtensionAvailability {
  /// The extension is loaded, and the plan has its call port.
  Available
  /// A declaration names the extension, and it has no call port.
  NotAvailable(@extension.UnavailableReason)
  /// No declaration names the extension.
  NotDeclared
}

///|
/// The reason, as text for a person who reads a finding.
pub fn ExtensionAvailability::describe(self : ExtensionAvailability) -> String {
  match self {
    Available => "it is loaded"
    NotDeclared => "no declaration names it"
    NotAvailable(reason) => reason.describe()
  }
}

///|
/// An extension that a rule plan uses in one rule layer, with the answer of
/// the source for its name.
pub struct PlannedExtension {
  name : @extension.ExtensionName
  layer : LayerOrigin
  /// `None` when no declaration names the extension.
  priv state : @extension.ExtensionState?
}

///|
pub fn PlannedExtension::availability(
  self : PlannedExtension,
) -> ExtensionAvailability {
  match self.state {
    Some(Loaded(_)) => Available
    Some(Unavailable(reason)) => NotAvailable(reason)
    None => NotDeclared
  }
}

///|
/// The reason of the stop, when the host stopped the call port of this use.
pub fn PlannedExtension::stop_reason(
  self : PlannedExtension,
) -> @extension.StopReason? {
  match self.state {
    Some(Loaded(port)) => port.stop_reason()
    _ => None
  }
}

///|
/// The position of a rule layer in the order of the merge: the policy root,
/// then each bundle layer by its label, then the command line.
fn layer_rank(layer : LayerOrigin) -> (Int32, String) {
  match layer {
    PolicyRoot => (0, "")
    BundleLayer(label) => (1, label.to_string())
    CommandLine => (2, "")
  }
}

///|
fn compare_uses(a : ExtensionUse, b : ExtensionUse) -> Int32 {
  let by_name = a.name.compare(b.name)
  guard by_name == 0 else { return by_name }
  let (rank_a, label_a) = layer_rank(a.layer)
  let (rank_b, label_b) = layer_rank(b.layer)
  guard rank_a == rank_b else { return rank_a.compare(rank_b) }
  @okf.lexical_compare(label_a, label_b)
}

///|
/// The uses of a rule plan: the uses that the caller gave and the uses of the
/// rule packs that the merge admitted, without each use that only a refused
/// rule pack has.
fn uses_of_plan(
  given : ArrayView[ExtensionUse],
  admitted : ArrayView[ExtensionUse],
  refused : ArrayView[ExtensionUse],
) -> Array[ExtensionUse] {
  let uses : Array[ExtensionUse] = []
  for use_ in given {
    if admitted.contains(use_) || !refused.contains(use_) {
      uses.push(use_)
    }
  }
  for use_ in admitted {
    uses.push(use_)
  }
  uses
}

///|
/// Asks the source for each use, one time for each pair of a name and a rule
/// layer, through one set for each rule layer. The answers are in the order of
/// the names, and then in the order of the layers.
fn plan_extensions(
  source : ExtensionSource,
  uses : ArrayView[ExtensionUse],
) -> ReadOnlyArray[PlannedExtension] {
  let distinct : Array[ExtensionUse] = []
  for use_ in uses {
    if !distinct.contains(use_) {
      distinct.push(use_)
    }
  }
  distinct.sort_by(compare_uses)
  let sets : Array[(LayerOrigin, @extension.ExtensionSet)] = []
  let set_of = (layer : LayerOrigin) => {
    match sets.iter().find_first(pair => pair.0 == layer) {
      Some(pair) => pair.1
      None => {
        let set = (source.open)()
        sets.push((layer, set))
        set
      }
    }
  }
  ReadOnlyArray::from_iter(
    distinct
    .iter()
    .map(use_ => {
      name: use_.name,
      layer: use_.layer,
      state: set_of(use_.layer).get(use_.name),
    }),
  )
}

///|
/// The rule that reports an extension that a rule plan uses and that is
/// unavailable or has no declaration.
pub fn rule_extension_unavailable() -> @knowledge.RuleName {
  builtin_name("extension-unavailable")
}

///|
/// The rule that reports a call port that its host stopped.
pub fn rule_extension_stopped() -> @knowledge.RuleName {
  builtin_name("extension-stopped")
}

///|
/// The reason of a stop, as text for a person who reads a finding.
pub fn describe_stop(reason : @extension.StopReason) -> String {
  reason.describe()
}

///|
/// A problem with an extension of a rule plan.
#derive(Eq, Debug)
pub(all) enum ExtensionProblem {
  /// The extension is unavailable or has no declaration.
  NotUsable(@extension.ExtensionName, ExtensionAvailability)
  /// The host stopped the call port of the extension in a rule layer.
  PortStopped(@extension.ExtensionName, LayerOrigin, @extension.StopReason)
}

///|
/// The extension of the problem.
pub fn ExtensionProblem::extension(
  self : ExtensionProblem,
) -> @extension.ExtensionName {
  match self {
    NotUsable(name, _) | PortStopped(name, _, _) => name
  }
}

///|
/// The reason, as text for a person. It does not have the name of the
/// extension.
pub fn ExtensionProblem::reason(self : ExtensionProblem) -> String {
  match self {
    NotUsable(_, availability) => availability.describe()
    PortStopped(_, layer, reason) =>
      "the host stopped it in \{layer.describe()}: \{describe_stop(reason)}"
  }
}

///|
/// The message of the finding for the problem.
pub fn ExtensionProblem::message(self : ExtensionProblem) -> String {
  match self {
    NotUsable(name, _) =>
      "the extension `\{name}` is unavailable: \{self.reason()}"
    PortStopped(name, _, _) => "the extension `\{name}`: \{self.reason()}"
  }
}

///|
/// The extensions that the plan uses, with the answer of the source for each
/// pair of a name and a rule layer, in the order of the names.
pub fn RulePlan::extensions(self : RulePlan) -> ReadOnlyArray[PlannedExtension] {
  self.extensions
}

///|
/// The uses of the plan: each pair of an extension and a rule layer for which
/// the merge asked its source. A rule with an extension check that a layer
/// turned off or replaced is no use, and a rule pack that the merge refused
/// has none.
///
/// The uses do not depend on the source. A caller that must read the file of
/// an extension before the merge thus makes a first merge with
/// `ExtensionSource::none()`, reads the files of these uses, and then makes
/// the merge with its source.
pub fn RulePlan::extension_uses(self : RulePlan) -> Array[ExtensionUse] {
  self.extensions
  .iter()
  .map(planned => ExtensionUse(planned.name, planned.layer))
  .collect()
}

///|
/// The bundles of the scope, or `None` for a plan without a scope.
pub fn RulePlan::scope(self : RulePlan) -> ReadOnlyArray[@okf.BundleLabel]? {
  self.scope
}

///|
/// True when the plan calls an extension for a document of `bundle`.
pub fn RulePlan::in_scope(self : RulePlan, bundle : @okf.BundleLabel) -> Bool {
  match self.scope {
    None => true
    Some(labels) => labels.contains(bundle)
  }
}

///|
/// One problem for each used extension that is unavailable or has no
/// declaration, in the order of the names. An extension that two rule layers
/// use has one problem.
pub fn RulePlan::unusable_extensions(
  self : RulePlan,
) -> ReadOnlyArray[ExtensionProblem] {
  let out : Array[ExtensionProblem] = []
  for planned in self.extensions {
    let availability = planned.availability()
    guard !(availability is Available) &&
      !out.iter().any(problem => problem.extension() == planned.name) else {
      continue
    }
    out.push(NotUsable(planned.name, availability))
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The stops that the plan reports: each call port of the plan that its host
/// stopped, and then each stop of an earlier plan for a pair of an extension
/// and a rule layer that is not yet in the list.
fn RulePlan::stops(
  self : RulePlan,
) -> Array[(ExtensionUse, @extension.StopReason)] {
  let out : Array[(ExtensionUse, @extension.StopReason)] = []
  for planned in self.extensions {
    if planned.stop_reason() is Some(reason) {
      out.push((ExtensionUse(planned.name, planned.layer), reason))
    }
  }
  for stop in self.earlier_stops {
    if !out.iter().any(pair => pair.0 == stop.0) {
      out.push(stop)
    }
  }
  out
}

///|
/// One problem for each call port of the plan that its host stopped, and one
/// for each stop that `RulePlan::with_stops_of` gave, in the order of the
/// names and then of the rule layers. A pair of an extension and a rule layer
/// has one problem.
pub fn RulePlan::stopped_extensions(
  self : RulePlan,
) -> ReadOnlyArray[ExtensionProblem] {
  let stops = self.stops()
  // Each pair is in the list one time, so the order does not depend on the
  // sort.
  stops.sort_by((a, b) => compare_uses(a.0, b.0))
  ReadOnlyArray::from_iter(
    stops
    .iter()
    .map(stop => {
      ExtensionProblem::PortStopped(stop.0.name, stop.0.layer, stop.1)
    }),
  )
}

///|
/// A copy of the plan that also reports each call port that its host stopped
/// in `earlier`.
///
/// A caller that makes the views of a request with one rule plan, and then
/// validates with a second rule plan of the same rule sources, calls this for
/// the second plan after the calls of the first. The second plan has its own
/// call ports, so without this the stop of a call port of the first plan has
/// no finding `extension-stopped`, and a check of the second plan calls an
/// extension that the host stopped for its classifier.
///
/// The copy makes no call for a pair of an extension and a rule layer that
/// `earlier` stopped: such a call ends as a call through a stopped call port.
/// The plan keeps the reasons as values: it does not keep or call a call port
/// of `earlier`, and a later stop of such a port changes nothing.
pub fn RulePlan::with_stops_of(self : RulePlan, earlier : RulePlan) -> RulePlan {
  let stops = self.earlier_stops.iter().collect()
  for stop in earlier.stops() {
    if !stops.iter().any(pair => pair.0 == stop.0) {
      stops.push(stop)
    }
  }
  { ..self, earlier_stops: ReadOnlyArray::from_array(stops), }
}

///|
/// The end of a call of an extension through a rule plan.
pub(all) enum ExtensionCallOutcome {
  /// The plan has a scope, and the bundle of the document is not in it. The
  /// plan called nothing.
  OutOfScope
  /// The plan has no call port for the extension in that rule layer. The
  /// finding `extension-unavailable` reports the cause one time.
  NoPort
  /// The host stopped the call port. A caller uses no result and reports
  /// nothing for this call: the finding `extension-stopped` reports the stop
  /// one time.
  Stopped
  Replied(Bytes)
  Failed(@extension.ExtensionCallError)
}

///|
/// Calls the extension `name` through the call port of the rule layer `layer`,
/// for a document of `bundle`. A plan with a scope calls nothing for a
/// document of a bundle outside the scope.
pub fn RulePlan::call_extension(
  self : RulePlan,
  name : @extension.ExtensionName,
  layer : LayerOrigin,
  bundle : @okf.BundleLabel,
  export_name : @extension.ExportName,
  request : BytesView,
) -> ExtensionCallOutcome {
  self.call_extension_for(name, layer, Some(bundle), export_name, () => {
    request.to_owned()
  })
}

///|
/// The call port of the extension `name` in the rule layer `layer` for a
/// document of `bundle`, or the outcome of a call that the plan does not make:
/// the document is outside the scope, the plan has no call port, or the host
/// stopped the call port, in this plan or in an earlier plan whose stops the
/// plan has (`RulePlan::with_stops_of`). A plan with a scope has no call for a
/// document without a bundle.
fn RulePlan::ready_port(
  self : RulePlan,
  name : @extension.ExtensionName,
  layer : LayerOrigin,
  bundle : @okf.BundleLabel?,
) -> Result[&@extension.ExtensionPort, ExtensionCallOutcome] {
  let in_scope = match (self.scope, bundle) {
    (None, _) => true
    (Some(labels), Some(label)) => labels.contains(label)
    (Some(_), None) => false
  }
  guard in_scope else { return Err(OutOfScope) }
  guard self.extensions
    .iter()
    .find_first(planned => planned.name == name && planned.layer == layer)
    is Some({ state: Some(Loaded(port)), .. }) else {
    return Err(NoPort)
  }
  let stopped_earlier = self.earlier_stops
    .iter()
    .any(stop => stop.0.name == name && stop.0.layer == layer)
  guard port.stop_reason() is None && !stopped_earlier else {
    return Err(Stopped)
  }
  Ok(port)
}

///|
/// The outcome of one call of a call port that `RulePlan::ready_port` gave.
fn call_ready_port(
  port : &@extension.ExtensionPort,
  export_name : @extension.ExportName,
  request : Bytes,
) -> ExtensionCallOutcome {
  try port.call(export_name, request) catch {
    Stopped(_) => ExtensionCallOutcome::Stopped
    error => Failed(error)
  } noraise {
    reply => Replied(reply)
  }
}

///|
/// The call of `RulePlan::call_extension` for a document that can be outside
/// each bundle, with a request that the plan makes only when it calls. A plan
/// with a scope calls nothing for a document without a bundle. The plan makes
/// no request for a call port that its host stopped.
fn RulePlan::call_extension_for(
  self : RulePlan,
  name : @extension.ExtensionName,
  layer : LayerOrigin,
  bundle : @okf.BundleLabel?,
  export_name : @extension.ExportName,
  request : () -> Bytes,
) -> ExtensionCallOutcome {
  match self.ready_port(name, layer, bundle) {
    Err(outcome) => outcome
    Ok(port) => call_ready_port(port, export_name, request())
  }
}

///|
pub extend ExtensionUse with Eq::{not_equal, equal}

///|
pub extend ExtensionUse with @debug.Debug::{to_repr}

///|
pub extend ExtensionAvailability with Eq::{not_equal, equal}

///|
pub extend ExtensionAvailability with @debug.Debug::{to_repr}

///|
pub extend ExtensionProblem with Eq::{not_equal, equal}

///|
pub extend ExtensionProblem with @debug.Debug::{to_repr}
