///|
/// The names of the builtins that the rules of a policy can call. A builtin
/// that takes the place of another one with `with` is a part of them.
fn called_builtins(policy : @compile.CompiledPolicy) -> Set[String] {
  let names : Set[String] = Set([])
  visit_node(policy.root(), names)
  names
}

///|
fn visit_node(node : @compile.CompiledRuleNode, names : Set[String]) -> Unit {
  match node {
    Package(children~) =>
      for child in children {
        visit_node(child.1, names)
      }
    Complete(clauses~, default_value=_, default_branch~) => {
      visit_clauses(clauses, names)
      if default_branch is Some(branch) {
        visit_branch(branch, names)
      }
    }
    PartialSet(clauses~) => visit_clauses(clauses, names)
    VirtualObject(static_children~, dynamic_clauses~) => {
      for child in static_children {
        visit_node(child.1, names)
      }
      visit_clauses(dynamic_clauses, names)
    }
    Function(arity=_, clauses~, default_value=_) =>
      visit_clauses(clauses, names)
  }
}

///|
fn visit_clauses(
  clauses : ReadOnlyArray[@compile.CompiledClause],
  names : Set[String],
) -> Unit {
  for clause in clauses {
    visit_body(clause.body, names)
    for branch in clause.else_branches {
      visit_branch(branch, names)
    }
  }
}

///|
fn visit_branch(branch : @compile.CompiledBranch, names : Set[String]) -> Unit {
  visit_body(branch.body, names)
}

///|
/// The match names each statement, so a new one that can have a call stops the
/// compilation here.
fn visit_body(body : ReadOnlyArray[@compile.Stmt], names : Set[String]) -> Unit {
  for stmt in body {
    match stmt {
      CallBuiltin(name~, ..) => names.insert(name.to_string())
      Block(inner)
      | Not(inner)
      | BuildArrayComp(body=inner, ..)
      | BuildSetComp(body=inner, ..)
      | BuildObjectComp(body=inner, ..) => visit_body(inner, names)
      With(overlays~, body=inner) => {
        for overlay in overlays {
          if overlay.value is WithBuiltinName(name) {
            names.insert(name.to_string())
          }
        }
        visit_body(inner, names)
      }
      ElseChain(branches~, dst=_) =>
        for branch in branches {
          visit_branch(branch, names)
        }
      FormatTemplate(parts~, dst=_) =>
        for part in parts {
          if part is Interp(stmts~, slot=_) {
            visit_body(stmts, names)
          }
        }
      Break(_)
      | AssertTruthy(_)
      | AssertCollection(_)
      | Assign(..)
      | Equal(..)
      | Unify(..)
      | EvalRef(..)
      | Scan(..)
      | WalkScan(..)
      | CallRule(..)
      | CallFunc(..)
      | MakeArray(..)
      | ArrayPush(..)
      | MakeSet(..)
      | SetAdd(..)
      | MakeObject(..)
      | ObjectInsert(..)
      | ResultSetAdd(..) => ()
    }
  }
}
