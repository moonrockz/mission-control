///|
/// Compiled strict OPA Rego model policy attachment.
///
/// Enforces the `64 KiB` source size cap at construction, requires at least
/// one of `deny` or `allow` entrypoints, and always prepares
/// `@rego_policy.PreparedPolicy` with `strict_builtin_errors = true`.
pub struct RegoModelPolicy {
  priv source : String
  priv package_path : String
  priv prepared : @rego_policy.PreparedPolicy
  priv deny_entrypoint : @rego_policy.EntrypointId?
  priv allow_entrypoint : @rego_policy.EntrypointId?
}

///|
pub impl Eq for RegoModelPolicy with fn equal(self, other) {
  self.source == other.source && self.package_path == other.package_path
}

///|
pub impl Debug for RegoModelPolicy with fn to_repr(self) {
  @debug.Repr::ctor("RegoModelPolicy", [
    (Some("package_path"), Repr(self.package_path)),
    (Some("has_deny"), Repr(self.deny_entrypoint is Some(_))),
    (Some("has_allow"), Repr(self.allow_entrypoint is Some(_))),
  ])
}

///|
fn rule_head_root_name(head : @rego_ast.RuleHead) -> String? {
  let ref_head = match head {
    Complete(ref_head~, ..)
    | PartialSet(ref_head~, ..)
    | PartialObject(ref_head~, ..)
    | Function(ref_head~, ..)
    | Default(ref_head~, ..) => ref_head
  }
  match ref_head.base().kind() {
    Var(ident) => Some(ident.to_string())
    _ => None
  }
}

///|
fn package_path_to_entrypoint_prefix(
  pkg : @rego_ast.PackagePath,
) -> String raise ModelPolicyError {
  let parts : Array[String] = []
  for seg in pkg.segments() {
    match seg {
      Dot(key) => parts.push(key.to_string())
      Bracket(term) =>
        match term.kind() {
          String(s) => parts.push(s)
          _ =>
            raise InvalidRegoPolicy(
              message="Rego package path must use static string segments",
            )
        }
    }
  }
  if parts.is_empty() {
    raise InvalidRegoPolicy(message="Rego package path must not be empty")
  }
  parts.join("/")
}

///|
/// Compiles a Rego v1 model policy source with `strict_builtin_errors = true`
/// and a `64 KiB` source size cap.
pub fn RegoModelPolicy::RegoModelPolicy(
  source : String,
) -> RegoModelPolicy raise ModelPolicyError {
  let actual_bytes = utf8_byte_length(source)
  if actual_bytes > max_rego_source_bytes {
    raise RegoSourceTooLarge(max_bytes=max_rego_source_bytes, actual_bytes~)
  }
  let cst = @rego_syntax.parse_module_cst(source)
  let module_ast = @rego_ast.lower_module(cst) catch {
    err => raise InvalidRegoPolicy(message="\{err}")
  }
  let pkg_prefix = package_path_to_entrypoint_prefix(module_ast.package_path())
  let mut has_deny = false
  let mut has_allow = false
  for rule in module_ast.rules() {
    match rule_head_root_name(rule.head()) {
      Some("deny") => has_deny = true
      Some("allow") => has_allow = true
      _ => ()
    }
  }
  if !has_deny && !has_allow {
    raise InvalidRegoPolicy(
      message="Rego model policy must define at least one of `deny` or `allow`",
    )
  }
  let entrypoints : Array[@rego_policy.Entrypoint] = []
  let deny_ep_opt : @rego_policy.Entrypoint? = if has_deny {
    let ep = @rego_policy.Entrypoint("\{pkg_prefix}/deny") catch {
      err => raise InvalidRegoPolicy(message="\{err}")
    }
    entrypoints.push(ep)
    Some(ep)
  } else {
    None
  }
  let allow_ep_opt : @rego_policy.Entrypoint? = if has_allow {
    let ep = @rego_policy.Entrypoint("\{pkg_prefix}/allow") catch {
      err => raise InvalidRegoPolicy(message="\{err}")
    }
    entrypoints.push(ep)
    Some(ep)
  } else {
    None
  }
  let prepared = @rego_policy.PreparedPolicy(
    sources=[source],
    entrypoints~,
    strict_builtin_errors=true,
  ) catch {
    err => raise InvalidRegoPolicy(message="\{err}")
  }
  let deny_entrypoint = match deny_ep_opt {
    Some(ep) => prepared.entrypoint_id(ep)
    None => None
  }
  let allow_entrypoint = match allow_ep_opt {
    Some(ep) => prepared.entrypoint_id(ep)
    None => None
  }
  {
    source,
    package_path: module_ast.package_path().to_string(),
    prepared,
    deny_entrypoint,
    allow_entrypoint,
  }
}

///|
/// Returns the raw Rego v1 source text.
pub fn RegoModelPolicy::source(self : RegoModelPolicy) -> String {
  self.source
}

///|
/// Returns the declared Rego package path (for example `model.policy`).
pub fn RegoModelPolicy::package_path(self : RegoModelPolicy) -> String {
  self.package_path
}

///|
/// Reports whether this Rego policy defines a `deny` entrypoint.
pub fn RegoModelPolicy::has_deny(self : RegoModelPolicy) -> Bool {
  self.deny_entrypoint is Some(_)
}

///|
/// Reports whether this Rego policy defines an `allow` entrypoint.
pub fn RegoModelPolicy::has_allow(self : RegoModelPolicy) -> Bool {
  self.allow_entrypoint is Some(_)
}

///|
/// Reports whether strict built-in error mode is active on the prepared policy
/// (always `true`).
pub fn RegoModelPolicy::strict_builtin_errors(self : RegoModelPolicy) -> Bool {
  self.prepared.strict_builtin_errors()
}

///|
fn opt_string_rego_value(opt : String?) -> @rego_value.Value {
  match opt {
    Some(s) => @rego_value.Value::String(s)
    None => @rego_value.Value::Null
  }
}

///|
fn descriptor_to_rego_value(
  descriptor : @agents_core.ModelDescriptor,
) -> @rego_value.Value {
  @rego_value.Value::string_object([
    ("provider", @rego_value.Value::String(descriptor.provider().as_string())),
    (
      "family",
      opt_string_rego_value(descriptor.family().map(f => f.as_string())),
    ),
    (
      "version",
      opt_string_rego_value(descriptor.version().map(v => v.as_string())),
    ),
    ("id", @rego_value.Value::String(descriptor.id().as_string())),
  ])
}

///|
fn build_rego_input(
  candidate : @agents_core.ModelDescriptor,
  level : PolicyLevel,
  context : ResolutionContext,
  prior_steps : ArrayView[PriorStepSelection],
) -> @rego_value.Value {
  let prior_arr : Array[@rego_value.Value] = []
  for ps in prior_steps {
    let d = ps.descriptor()
    prior_arr.push(
      @rego_value.Value::string_object([
        ("step", @rego_value.Value::String(ps.reference().as_string())),
        ("provider", @rego_value.Value::String(d.provider().as_string())),
        ("family", opt_string_rego_value(d.family().map(f => f.as_string()))),
        ("version", opt_string_rego_value(d.version().map(v => v.as_string()))),
        ("id", @rego_value.Value::String(d.id().as_string())),
      ]),
    )
  }
  @rego_value.Value::string_object([
    ("candidate", descriptor_to_rego_value(candidate)),
    ("level", @rego_value.Value::String(level.label())),
    ("stage", opt_string_rego_value(context.stage_id().map(s => s.as_string()))),
    ("step", opt_string_rego_value(context.step_id().map(s => s.as_string()))),
    ("run", opt_string_rego_value(context.run_id().map(s => s.as_string()))),
    ("prior_steps", @rego_value.Value::array(prior_arr)),
  ])
}

///|
fn rego_value_kind(value : @rego_value.Value) -> String {
  match value {
    Null => "null"
    Bool(_) => "boolean"
    Number(_) => "number"
    String(_) => "string"
    Array(_) => "array"
    Set(_) => "set"
    Object(_) => "object"
  }
}

///|
priv enum RegoCandidateDecision {
  Allowed
  Denied(Array[String])
  Failed(RegoEvalErrorDetail)
}

///|
fn map_eval_error(
  err : @rego_policy.EvaluateError,
  initial_limit : Int32,
  total_consumed : Int32,
) -> RegoEvalErrorDetail {
  match err {
    @rego_policy.EvaluateError::UnknownEntrypoint(id) =>
      InvalidOutputShape(
        entrypoint="id(\{id.to_int()})",
        expected="registered entrypoint",
        actual="unknown entrypoint",
      )
    @rego_policy.EvaluateError::EvaluationFailed(vm_err) =>
      match vm_err {
        @rego_vm.EvalError::BudgetExceeded(..) =>
          BudgetExceeded(limit=initial_limit, consumed=total_consumed)
        @rego_vm.EvalError::BuiltinFailure(name~, message~) =>
          BuiltinFailure(name~, message~)
        @rego_vm.EvalError::Conflict(path~, message~) =>
          VmConflict(path~, message~)
        @rego_vm.EvalError::DecimalLimit(name~, digits~) =>
          DecimalLimit(name~, digits~)
      }
  }
}

///|
fn evaluate_rego_candidate(
  policy : RegoModelPolicy,
  candidate : @agents_core.ModelDescriptor,
  level : PolicyLevel,
  context : ResolutionContext,
  prior_steps : ArrayView[PriorStepSelection],
  initial_limit : Int32,
  remaining_steps : Ref[Int32],
  total_consumed : Ref[Int32],
  layer_steps : Ref[Int32],
) -> RegoCandidateDecision {
  let input = build_rego_input(candidate, level, context, prior_steps)
  if policy.deny_entrypoint is Some(deny_ep) {
    if remaining_steps.val <= 0 {
      return Failed(
        BudgetExceeded(limit=initial_limit, consumed=total_consumed.val),
      )
    }
    let step_budget = @rego_vm.StepBudget(remaining_steps.val) catch {
      _ =>
        return Failed(
          BudgetExceeded(limit=initial_limit, consumed=total_consumed.val),
        )
    }
    let (res, used) = policy.prepared.evaluate_counted(
      deny_ep,
      input~,
      step_budget~,
    )
    total_consumed.val += used
    layer_steps.val += used
    remaining_steps.val -= used
    match res {
      Err(err) =>
        return Failed(map_eval_error(err, initial_limit, total_consumed.val))
      Ok(None) => ()
      Ok(Some(@rego_value.Value::Set(items))) => {
        let reasons : Array[String] = []
        for item in items.items() {
          match item {
            @rego_value.Value::String(msg) => reasons.push(msg)
            other =>
              return Failed(
                InvalidOutputShape(
                  entrypoint="deny",
                  expected="set[string]",
                  actual="set[\{rego_value_kind(other)}]",
                ),
              )
          }
        }
        if !reasons.is_empty() {
          return Denied(reasons)
        }
      }
      Ok(Some(other)) =>
        return Failed(
          InvalidOutputShape(
            entrypoint="deny",
            expected="set[string]",
            actual=rego_value_kind(other),
          ),
        )
    }
  }
  if policy.allow_entrypoint is Some(allow_ep) {
    if remaining_steps.val <= 0 {
      return Failed(
        BudgetExceeded(limit=initial_limit, consumed=total_consumed.val),
      )
    }
    let step_budget = @rego_vm.StepBudget(remaining_steps.val) catch {
      _ =>
        return Failed(
          BudgetExceeded(limit=initial_limit, consumed=total_consumed.val),
        )
    }
    let (res, used) = policy.prepared.evaluate_counted(
      allow_ep,
      input~,
      step_budget~,
    )
    total_consumed.val += used
    layer_steps.val += used
    remaining_steps.val -= used
    match res {
      Err(err) =>
        return Failed(map_eval_error(err, initial_limit, total_consumed.val))
      Ok(Some(@rego_value.Value::Bool(true))) => ()
      Ok(Some(@rego_value.Value::Bool(false))) | Ok(None) =>
        return Denied(["rego allow evaluated to false/undefined"])
      Ok(Some(other)) =>
        return Failed(
          InvalidOutputShape(
            entrypoint="allow",
            expected="boolean",
            actual=rego_value_kind(other),
          ),
        )
    }
  }
  Allowed
}
