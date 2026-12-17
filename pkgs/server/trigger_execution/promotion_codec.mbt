///|
/// Stable evidence for a reviewed result even when its request ID did not change.
pub fn Status::review_value(self : Status) -> Json {
  match self {
    Suppressed(reason) => { "Suppressed": ToJson::to_json(reason) }
    Reserved => "Reserved"
    Pending => "Pending"
    Started => "Started"
    Uncertain => "Uncertain"
    Closed(outcome) => { "Closed": encode_outcome(outcome) }
  }
}

///|
/// Bind approval and persistence to exactly the same ordered decision data.
pub fn promotion_payload(
  decision : PromotionDecision,
  runs : ReadOnlyArray[RunImpact],
) -> Json {
  [ToJson::to_json(decision), ToJson::to_json(runs)]
}

///|
fn PromotionEvent::json(self : PromotionEvent) -> Json {
  match self {
    Authorized(batch) =>
      {
        "Authorized": [
          batch.id.to_json(),
          promotion_payload(batch.decision, batch.runs),
          batch.approved.to_json(),
        ],
      }
    Verified(proof) => { "Verified": ToJson::to_json(proof) }
    Evaluated(record, rule) =>
      {
        "Evaluated": [
          ToJson::to_json(record),
          match rule {
            None => Json::null()
            Some(r) => encode_rule(r)
          },
        ],
      }
  }
}

///|
fn decode_promotion(value : Json) -> PromotionEvent raise ExecutionError {
  match value {
    { "Authorized": [id, [decision, runs], at], .. } =>
      Authorized({
        id: read(id),
        decision: read(decision),
        runs: decode_list(runs, r => read(r)),
        approved: read(at),
      })
    { "Verified": proof, .. } => Verified(read(proof))
    { "Evaluated": [record, rule], .. } =>
      Evaluated(
        read(record),
        if rule is Null {
          None
        } else {
          Some(decode_rule(rule))
        },
      )
    _ => raise MalformedRecord
  }
}
