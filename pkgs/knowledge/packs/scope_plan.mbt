///|
fn replacement_history(
  name : @knowledge.RuleName,
  history : Map[@knowledge.RuleName, Array[ScopeDecision]],
  drafts : Array[Draft],
) -> ReadOnlyArray[ScopeDecision] {
  let out = []
  let mut next = Some(name)
  for _ in 0..<drafts.length() {
    guard next is Some(n) && history.get(n) is Some(items) else { break }
    for item in items {
      if n == name || item.setting.field != Shared {
        out.push(item)
      }
    }
    next = match drafts.iter().find_first(d => d.rule.name() == n) {
      Some(d) => d.replaces
      None => None
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the effective `ScopeSetting` for each `ScopeField` in this rule's
/// scope history (last `Applied` decision per field).
pub fn PlannedRule::effective_scope(
  self : PlannedRule,
) -> ReadOnlyArray[ScopeSetting] {
  let out : Array[ScopeSetting] = []
  for i = self.scope_history.length() - 1; i >= 0; i = i - 1 {
    let item = self.scope_history[i]
    if item.outcome is Applied && !out.any(s => s.field == item.setting.field) {
      out.push(item.setting)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Reports whether this planned rule includes a candidate subject identified by
/// workspace-relative `path`, optional owning `bundle` label, and `TargetKind`.
pub fn PlannedRule::includes(
  self : PlannedRule,
  path : String,
  bundle : String?,
  kind : TargetKind,
) -> Bool {
  if self.scope_history.is_empty() {
    return true
  }
  self
  .effective_scope()
  .iter()
  .all(setting => {
    let hit = setting.selectors.iter().any(s => s.matches(path, bundle, kind))
    match setting.field {
      Targets(_) => hit
      _ => !hit
    }
  })
}

///|
fn PlannedRule::includes_document(
  self : PlannedRule,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  root : @okf.StoreDir?,
) -> Bool {
  if self.scope_history.is_empty() {
    return true
  }
  let kind = TargetKind::of_doc_kind(doc.kind())
  if root is Some(base) {
    let path = doc.store_path()
    if !base.contains(path) {
      return self.includes("", None, kind)
    }
    let count = base.segments().length()
    let relative = path.segments().exact_view(start=count).to_owned().join("/")
    let folder = bundle.root().segments()
    let label = if folder.length() <= count {
      "."
    } else {
      folder.exact_view(start=count).to_owned().join("/")
    }
    return self.includes(relative, Some(label), kind)
  }
  let label = bundle.label().to_string()
  let path = if label == "." {
    doc.path().segments().join("/")
  } else {
    label + doc.path().to_string()
  }
  self.includes(path, Some(label), kind)
}

///|
/// Reports whether this planned rule includes a stray `StorePath`, resolving
/// against `root` when present identically to `includes_document`.
fn PlannedRule::includes_stray_path(
  self : PlannedRule,
  path : @okf.StorePath,
  root : @okf.StoreDir?,
) -> Bool {
  if self.scope_history.is_empty() {
    return true
  }
  let relative = match root {
    Some(base) =>
      if base.contains(path) {
        path
        .segments()
        .exact_view(start=base.segments().length())
        .to_owned()
        .join("/")
      } else {
        ""
      }
    None => path.segments().join("/")
  }
  self.includes(relative, None, Stray)
}

///|
fn RulePlan::stray_rule(self : RulePlan) -> PlannedRule? {
  self.rule(
    @knowledge.RuleName("stray-markdown") catch {
      _ => abort("valid built-in name")
    },
  )
}

///|
/// Reports whether the workspace-relative directory `dir` can contain any stray
/// Markdown file matched by `stray-markdown`. A glob can still match at a
/// greater depth, so only discards a subtree when a literal boundary proves it.
pub fn RulePlan::may_contain_strays(self : RulePlan, dir : String) -> Bool {
  guard self.stray_rule() is Some(rule) else { return true }
  guard rule.active() else { return false }
  rule
  .effective_scope()
  .iter()
  .all(setting => {
    match setting.field {
      Targets(_) =>
        setting.selectors
        .iter()
        .any(selector => {
          match selector {
            Tree(root) =>
              root == dir ||
              root.has_prefix(dir + "/") ||
              dir.has_prefix(root + "/")
            Bundle(_) => false
            Kind(Stray) => true
            Kind(_) => false
            Path(pattern) => {
              let prefix = pattern.split("*").next().unwrap_or(""[:]).to_owned()
              prefix.has_prefix(dir + "/") || (dir + "/").has_prefix(prefix)
            }
          }
        })
      _ =>
        !setting.selectors
        .iter()
        .any(selector => {
          match selector {
            Tree(root) => root == dir || dir.has_prefix(root + "/")
            Kind(Stray) => true
            _ => false
          }
        })
    }
  })
}

///|
/// Reports whether the workspace-relative stray Markdown `path` is active and
/// included by `stray-markdown`'s effective scope.
pub fn RulePlan::includes_stray(self : RulePlan, path : String) -> Bool {
  match self.stray_rule() {
    Some(rule) => rule.active() && rule.includes(path, None, Stray)
    None => true
  }
}
