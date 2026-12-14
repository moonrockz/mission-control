///|
/// A workspace replacement and a private journal append cannot be one
/// filesystem transaction. Keep a digest of the expected replacement so a
/// retry can recognize it after a crash without writing the file again.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SaveIntent {
  key : @app.RevisionId
  payload : @app.RevisionId
  actor : @app.RevisionId
  policy : @app.RevisionId
  target : @app.RevisionId
  after : @app.RevisionId
  receipt : @app.TriggerReceipt
}

///|
pub fn Ledger::save_intent(
  self : Ledger,
  key : @app.RevisionId,
) -> (SaveIntent, Bool)? {
  self.saves.get(key)
}
