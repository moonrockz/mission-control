// Imperative shell wrapper executing the pure `CTX-1` evidence collection
// `Inquiry` over `&Machine` for a registered workspace.

///|
/// Runs bounded `CTX-1` workspace evidence collection against `machine`.
pub async fn collect_form_assist_evidence(
  input : @core.FormEvidenceCollectionInput,
  machine : &Machine,
  is_cancelled~ : () -> Bool = () => false,
) -> Result[@core.CollectedFormEvidence, @core.FormEvidenceError] noraise {
  let mut step = @core.collect_form_assist_evidence_inquiry(
    input,
    is_cancelled~,
  )
  while true {
    match step {
      EvidenceDone(result) => return result
      ResolveEvidencePath(path, next) => step = next(machine.real_path(path))
      ReadPrefix(path, limit, next) =>
        step = next(machine.read_prefix(path, limit))
    }
  }
  panic()
}
