///|
/// Locate the existing declaration from the exact selected bytes. The caller
/// confirms the before and after versions as part of the complete review.
pub fn draft_patch(
  source : Bytes,
  workflow : @workflows.WorkflowName,
  create~ : Bool,
  rule : @workflows.Trigger,
) -> Patch raise EditError {
  if create {
    return preview(source, workflow, Create, rule)
  }
  let text = @utf8.decode(source) catch { _ => raise InvalidEncoding }
  guard declaration(read_pack(text), rule.id) is Some(prior) else {
    raise Conflict
  }
  guard rule.revision() != prior.rule.revision() else { raise IneffectiveEdit }
  preview(source, workflow, Replace(prior.rule.revision()), rule)
}

///|
/// Used only for the server's in-memory overlay before the full resolver
/// runs. A save must still confirm the resulting review under the lock.
pub fn Patch::overlay(self : Patch, source : Bytes) -> String raise EditError {
  let next = self.apply(source)
  @utf8.decode(next) catch {
    _ => raise InvalidEncoding
  }
}
