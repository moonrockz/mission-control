///|
/// Immutable declarative model selection policy for a single policy layer.
#derive(Eq, Debug)
pub struct LevelPolicy {
  priv default_model : ExactModelSelector?
  priv allow : ReadOnlyArray[ModelMatcher]
  priv exclude : ReadOnlyArray[ModelMatcher]
  priv different_family_from : ReadOnlyArray[StepReference]
  priv different_model_from : ReadOnlyArray[StepReference]
  priv rego : RegoModelPolicy?
}

///|
/// Constructs an immutable `LevelPolicy`.
pub fn LevelPolicy::LevelPolicy(
  default_model? : ExactModelSelector,
  allow~ : ArrayView[ModelMatcher] = [],
  exclude~ : ArrayView[ModelMatcher] = [],
  different_family_from~ : ArrayView[StepReference] = [],
  different_model_from~ : ArrayView[StepReference] = [],
  rego? : RegoModelPolicy,
) -> LevelPolicy {
  {
    default_model,
    allow: ReadOnlyArray::from_array(allow.to_owned()),
    exclude: ReadOnlyArray::from_array(exclude.to_owned()),
    different_family_from: ReadOnlyArray::from_array(
      different_family_from.to_owned(),
    ),
    different_model_from: ReadOnlyArray::from_array(
      different_model_from.to_owned(),
    ),
    rego,
  }
}

///|
/// Returns an empty `LevelPolicy` that adds no restrictions and declares no
/// default.
pub fn LevelPolicy::empty() -> LevelPolicy {
  {
    default_model: None,
    allow: [],
    exclude: [],
    different_family_from: [],
    different_model_from: [],
    rego: None,
  }
}

///|
/// Returns the exact default model selector declared by this layer, if any.
pub fn LevelPolicy::default_model(self : LevelPolicy) -> ExactModelSelector? {
  self.default_model
}

///|
/// Returns the `allow` matchers declared by this layer.
pub fn LevelPolicy::allow(self : LevelPolicy) -> ReadOnlyArray[ModelMatcher] {
  self.allow
}

///|
/// Returns the `exclude` matchers declared by this layer.
pub fn LevelPolicy::exclude(self : LevelPolicy) -> ReadOnlyArray[ModelMatcher] {
  self.exclude
}

///|
/// Returns the prior step references for `different-family-from`.
pub fn LevelPolicy::different_family_from(
  self : LevelPolicy,
) -> ReadOnlyArray[StepReference] {
  self.different_family_from
}

///|
/// Returns the prior step references for `different-model-from`.
pub fn LevelPolicy::different_model_from(
  self : LevelPolicy,
) -> ReadOnlyArray[StepReference] {
  self.different_model_from
}

///|
/// Returns the attached strict OPA Rego policy, if any.
pub fn LevelPolicy::rego(self : LevelPolicy) -> RegoModelPolicy? {
  self.rego
}

///|
/// One named policy layer carrying provenance (`layer_id`) alongside its
/// immutable `LevelPolicy`.
#derive(Eq, Debug)
pub struct PolicyLayer {
  priv layer_id : LayerId
  priv policy : LevelPolicy
}

///|
/// Constructs an immutable `PolicyLayer`.
pub fn PolicyLayer::PolicyLayer(
  layer_id~ : LayerId,
  policy~ : LevelPolicy,
) -> PolicyLayer {
  { layer_id, policy, }
}

///|
/// Returns this layer's provenance identifier.
pub fn PolicyLayer::layer_id(self : PolicyLayer) -> LayerId {
  self.layer_id
}

///|
/// Returns this layer's `LevelPolicy`.
pub fn PolicyLayer::policy(self : PolicyLayer) -> LevelPolicy {
  self.policy
}

///|
/// Immutable five-level monotonic model policy stack supporting ordered nested
/// workflow chains (`outer -> inner`) and ordered ancestor-to-child run chains
/// (`ancestor -> child` and subsequent narrowing updates).
#derive(Eq, Debug)
pub struct PolicyStack {
  priv workspace : PolicyLayer?
  priv workflow_chain : ReadOnlyArray[PolicyLayer]
  priv stage : PolicyLayer?
  priv step : PolicyLayer?
  priv run_chain : ReadOnlyArray[PolicyLayer]
}

///|
/// Constructs an immutable `PolicyStack`.
pub fn PolicyStack::PolicyStack(
  workspace? : PolicyLayer,
  workflow_chain~ : ArrayView[PolicyLayer] = [],
  stage? : PolicyLayer,
  step? : PolicyLayer,
  run_chain~ : ArrayView[PolicyLayer] = [],
) -> PolicyStack {
  {
    workspace,
    workflow_chain: ReadOnlyArray::from_array(workflow_chain.to_owned()),
    stage,
    step,
    run_chain: ReadOnlyArray::from_array(run_chain.to_owned()),
  }
}

///|
/// Returns an empty `PolicyStack` with no layers configured at any level.
pub fn PolicyStack::empty() -> PolicyStack {
  {
    workspace: None,
    workflow_chain: [],
    stage: None,
    step: None,
    run_chain: [],
  }
}

///|
/// Returns the workspace policy layer, if any.
pub fn PolicyStack::workspace(self : PolicyStack) -> PolicyLayer? {
  self.workspace
}

///|
/// Returns the ordered workflow policy chain (outer to inner).
pub fn PolicyStack::workflow_chain(
  self : PolicyStack,
) -> ReadOnlyArray[PolicyLayer] {
  self.workflow_chain
}

///|
/// Returns the stage policy layer, if any.
pub fn PolicyStack::stage(self : PolicyStack) -> PolicyLayer? {
  self.stage
}

///|
/// Returns the step policy layer, if any.
pub fn PolicyStack::step(self : PolicyStack) -> PolicyLayer? {
  self.step
}

///|
/// Returns the ordered run policy chain (ancestor to child and updates).
pub fn PolicyStack::run_chain(self : PolicyStack) -> ReadOnlyArray[PolicyLayer] {
  self.run_chain
}

///|
priv enum YamlNode {
  Scalar(String, Bool, Int32)
  Seq(Array[YamlNode], Int32)
  Mapping(Array[(String, Int32, YamlNode)], Int32)
}

///|
fn YamlNode::line(self : YamlNode) -> Int32 {
  match self {
    Scalar(_, _, line) | Seq(_, line) | Mapping(_, line) => line
  }
}

///|
fn YamlNode::find_duplicate_key(self : YamlNode) -> (String, Int32)? {
  match self {
    Scalar(_, _, _) => None
    Seq(items, _) => {
      for item in items {
        if item.find_duplicate_key() is Some(found) {
          return Some(found)
        }
      }
      None
    }
    Mapping(entries, _) => {
      let seen : Set[String] = Set([])
      for entry in entries {
        let (key, line, value) = entry
        if seen.contains(key) {
          return Some((key, line))
        }
        seen.insert(key)
        if value.find_duplicate_key() is Some(found) {
          return Some(found)
        }
      }
      None
    }
  }
}

///|
priv struct YamlMapFrame {
  entries : Array[(String, Int32, YamlNode)]
  line : Int32
  mut key : (String, Int32)?
}

///|
priv enum YamlFrame {
  SeqFrame(Array[YamlNode], Int32)
  MapFrame(YamlMapFrame)
}

///|
priv struct YamlTreeBuilder {
  stack : Array[YamlFrame]
  mut root : YamlNode?
}

///|
let max_policy_yaml_depth : Int32 = 16

///|
fn YamlTreeBuilder::push_node(
  self : YamlTreeBuilder,
  node : YamlNode,
  mark : @yaml.Marker,
) -> Unit raise @yaml.YamlError {
  match self.stack.last() {
    None =>
      if self.root is None {
        self.root = Some(node)
      } else {
        raise @yaml.YamlError(
          mark~,
          info="model policy YAML must contain a single document",
        )
      }
    Some(SeqFrame(items, _)) => items.push(node)
    Some(MapFrame(frame)) =>
      match frame.key {
        None =>
          match node {
            Scalar(text, _, line) => frame.key = Some((text, line))
            _ =>
              raise @yaml.YamlError(mark~, info="YAML mapping key must be text")
          }
        Some((key, line)) => {
          frame.entries.push((key, line, node))
          frame.key = None
        }
      }
  }
}

///|
impl @yaml.MarkedEventReceiver for YamlTreeBuilder with fn on_event(
  self,
  event,
  mark,
) {
  let line = mark.line
  match event {
    Scalar(value~, style~, ..) =>
      self.push_node(Scalar(value, style is Plain, line), mark)
    SequenceStart(..) => {
      if self.stack.length() >= max_policy_yaml_depth {
        raise @yaml.YamlError(
          mark~,
          info="YAML nesting depth exceeds limit of \{max_policy_yaml_depth}",
        )
      }
      self.stack.push(SeqFrame([], line))
    }
    MappingStart(..) => {
      if self.stack.length() >= max_policy_yaml_depth {
        raise @yaml.YamlError(
          mark~,
          info="YAML nesting depth exceeds limit of \{max_policy_yaml_depth}",
        )
      }
      self.stack.push(MapFrame({ entries: [], line, key: None, }))
    }
    SequenceEnd =>
      match self.stack.pop() {
        Some(SeqFrame(items, start)) => self.push_node(Seq(items, start), mark)
        _ => raise @yaml.YamlError(mark~, info="unbalanced sequence")
      }
    MappingEnd =>
      match self.stack.pop() {
        Some(MapFrame(frame)) =>
          self.push_node(Mapping(frame.entries, frame.line), mark)
        _ => raise @yaml.YamlError(mark~, info="unbalanced mapping")
      }
    Alias(..) =>
      raise @yaml.YamlError(
        mark~,
        info="model policy YAML cannot use YAML aliases",
      )
    StreamStart | StreamEnd | DocumentStart | DocumentEnd => ()
  }
}

///|
fn parse_yaml_tree(source : String) -> YamlNode? raise ModelPolicyError {
  let builder : YamlTreeBuilder = { stack: [], root: None, }
  @yaml.Parser::Parser(source[:]).load(builder, false) catch {
    @yaml.YamlError(mark~, info~) =>
      raise YamlSyntaxError(line=mark.line, message=info)
  }
  builder.root
}

///|
fn yaml_is_null_scalar(text : String, plain : Bool) -> Bool {
  plain && (text.is_empty() || text == "null" || text == "~")
}

///|
fn parse_yaml_default(
  node : YamlNode,
) -> ExactModelSelector raise ModelPolicyError {
  match node {
    Scalar(text, plain, line) => {
      if yaml_is_null_scalar(text, plain) {
        raise InvalidYamlField(
          field="default",
          line~,
          message="default requires an exact (provider, id) selector",
        )
      }
      ExactModelSelector::parse_shorthand(text)
    }
    Mapping(entries, line) => {
      let mut provider_raw : String? = None
      let mut id_raw : String? = None
      for entry in entries {
        let (k, k_line, v) = entry
        match k {
          "provider" =>
            match v {
              Scalar(s, plain, _) if !yaml_is_null_scalar(s, plain) =>
                provider_raw = Some(s)
              _ =>
                raise InvalidYamlField(
                  field="default.provider",
                  line=v.line(),
                  message="expected non-empty string",
                )
            }
          "id" =>
            match v {
              Scalar(s, plain, _) if !yaml_is_null_scalar(s, plain) =>
                id_raw = Some(s)
              _ =>
                raise InvalidYamlField(
                  field="default.id",
                  line=v.line(),
                  message="expected non-empty string",
                )
            }
          "family" | "version" =>
            raise InvalidDefaultSelector(
              input=k,
              reason="line \{k_line}: default requires an exact (provider, id) selector and cannot specify `\{k}`",
            )
          other => raise UnknownYamlKey(key=other, line=k_line)
        }
      }
      guard provider_raw is Some(p_str) else {
        raise InvalidDefaultSelector(
          input="default",
          reason="line \{line}: default requires an exact (provider, id) selector with `provider`",
        )
      }
      guard id_raw is Some(i_str) else {
        raise InvalidDefaultSelector(
          input="default",
          reason="line \{line}: default requires an exact (provider, id) selector with `id`",
        )
      }
      if contains_glob_wildcard(p_str) || contains_glob_wildcard(i_str) {
        raise InvalidDefaultSelector(
          input="\{p_str}/\{i_str}",
          reason="default requires an exact (provider, id) selector without wildcards",
        )
      }
      let provider = @agents_core.ProviderId(p_str) catch {
        err =>
          raise InvalidDefaultSelector(
            input=p_str,
            reason="invalid provider: \{Repr(err)}",
          )
      }
      let id = @agents_core.ModelName(i_str) catch {
        err =>
          raise InvalidDefaultSelector(
            input=i_str,
            reason="invalid id: \{Repr(err)}",
          )
      }
      ExactModelSelector(provider~, id~)
    }
    Seq(_, line) =>
      raise InvalidYamlField(
        field="default",
        line~,
        message="default requires an exact (provider, id) selector, not a sequence",
      )
  }
}

///|
fn parse_yaml_matcher(node : YamlNode) -> ModelMatcher raise ModelPolicyError {
  match node {
    Mapping(entries, line) => {
      let mut provider : String? = None
      let mut family : String? = None
      let mut version : String? = None
      let mut id : String? = None
      for entry in entries {
        let (k, k_line, v) = entry
        let text = match v {
          Scalar(s, plain, v_line) =>
            if yaml_is_null_scalar(s, plain) {
              raise InvalidMatcherField(
                field=k,
                line=Some(v_line),
                reason="expected string glob pattern, got null",
              )
            } else {
              s
            }
          _ =>
            raise InvalidMatcherField(
              field=k,
              line=Some(v.line()),
              reason="expected string glob pattern",
            )
        }
        match k {
          "provider" => provider = Some(text)
          "family" => family = Some(text)
          "version" => version = Some(text)
          "id" => id = Some(text)
          other => raise UnknownYamlKey(key=other, line=k_line)
        }
      }
      make_matcher_at_line(provider, family, version, id, line)
    }
    _ =>
      raise InvalidYamlField(
        field="matcher",
        line=node.line(),
        message="expected mapping with at least one of provider, family, version, or id",
      )
  }
}

///|
fn parse_yaml_matcher_list(
  field : String,
  node : YamlNode,
) -> Array[ModelMatcher] raise ModelPolicyError {
  match node {
    Seq(items, _) => {
      let out : Array[ModelMatcher] = []
      for item in items {
        out.push(parse_yaml_matcher(item))
      }
      out
    }
    Scalar(s, plain, _) if yaml_is_null_scalar(s, plain) => []
    _ =>
      raise InvalidYamlField(
        field~,
        line=node.line(),
        message="expected a YAML sequence of model matchers",
      )
  }
}

///|
fn parse_yaml_step_refs(
  field : String,
  node : YamlNode,
) -> Array[StepReference] raise ModelPolicyError {
  match node {
    Scalar(s, plain, line) =>
      if yaml_is_null_scalar(s, plain) {
        raise InvalidYamlField(
          field~,
          line~,
          message="expected non-empty step reference string or sequence",
        )
      } else {
        [StepReference(s)]
      }
    Seq(items, line) => {
      if items.is_empty() {
        raise InvalidYamlField(
          field~,
          line~,
          message="step reference list must not be empty",
        )
      }
      let out : Array[StepReference] = []
      for item in items {
        match item {
          Scalar(s, plain, _) if !yaml_is_null_scalar(s, plain) =>
            out.push(StepReference(s))
          _ =>
            raise InvalidYamlField(
              field~,
              line=item.line(),
              message="expected non-empty step reference string",
            )
        }
      }
      out
    }
    Mapping(_, line) =>
      raise InvalidYamlField(
        field~,
        line~,
        message="expected step reference string or sequence",
      )
  }
}

///|
fn parse_yaml_rego(node : YamlNode) -> RegoModelPolicy raise ModelPolicyError {
  match node {
    Scalar(src, plain, line) =>
      if yaml_is_null_scalar(src, plain) {
        raise InvalidYamlField(
          field="rego",
          line~,
          message="rego source must not be empty",
        )
      } else {
        RegoModelPolicy(src)
      }
    Mapping(entries, line) => {
      let mut source : String? = None
      for entry in entries {
        let (k, k_line, v) = entry
        match k {
          "source" =>
            match v {
              Scalar(s, plain, _) if !yaml_is_null_scalar(s, plain) =>
                source = Some(s)
              _ =>
                raise InvalidYamlField(
                  field="rego.source",
                  line=v.line(),
                  message="expected Rego source string",
                )
            }
          other => raise UnknownYamlKey(key=other, line=k_line)
        }
      }
      guard source is Some(src) else {
        raise InvalidYamlField(
          field="rego",
          line~,
          message="rego mapping requires a `source` field",
        )
      }
      RegoModelPolicy(src)
    }
    Seq(_, line) =>
      raise InvalidYamlField(
        field="rego",
        line~,
        message="expected Rego source string or `{ source: ... }` mapping",
      )
  }
}

///|
/// Parses a declarative YAML model policy for a single level without I/O.
///
/// Accepts `default` (exact `(provider, id)` selector only), `allow`,
/// `exclude`, `different-family-from`, `different-model-from`, and `rego`.
/// Rejects unknown keys, duplicate keys, empty matchers, wildcard or
/// `family`/`version` defaults, invalid globs, and Rego sources over `64 KiB`.
pub fn parse_level_policy_yaml(
  source : String,
) -> LevelPolicy raise ModelPolicyError {
  guard parse_yaml_tree(source) is Some(root) else {
    return LevelPolicy::empty()
  }
  if root.find_duplicate_key() is Some((dup_key, dup_line)) {
    raise DuplicateYamlKey(key=dup_key, line=dup_line)
  }
  match root {
    Scalar(s, plain, _) if yaml_is_null_scalar(s, plain) => LevelPolicy::empty()
    Mapping(entries, _) => {
      let mut default_model : ExactModelSelector? = None
      let mut allow : Array[ModelMatcher] = []
      let mut exclude : Array[ModelMatcher] = []
      let mut different_family_from : Array[StepReference] = []
      let mut different_model_from : Array[StepReference] = []
      let mut rego : RegoModelPolicy? = None
      for entry in entries {
        let (key, line, value) = entry
        match key {
          "default" => default_model = Some(parse_yaml_default(value))
          "allow" => allow = parse_yaml_matcher_list("allow", value)
          "exclude" => exclude = parse_yaml_matcher_list("exclude", value)
          "different-family-from" =>
            different_family_from = parse_yaml_step_refs(
              "different-family-from", value,
            )
          "different-model-from" =>
            different_model_from = parse_yaml_step_refs(
              "different-model-from", value,
            )
          "rego" => rego = Some(parse_yaml_rego(value))
          other => raise UnknownYamlKey(key=other, line~)
        }
      }
      {
        default_model,
        allow: ReadOnlyArray::from_array(allow),
        exclude: ReadOnlyArray::from_array(exclude),
        different_family_from: ReadOnlyArray::from_array(different_family_from),
        different_model_from: ReadOnlyArray::from_array(different_model_from),
        rego,
      }
    }
    _ =>
      raise InvalidYamlField(
        field="policy",
        line=root.line(),
        message="model policy root must be a YAML mapping",
      )
  }
}
