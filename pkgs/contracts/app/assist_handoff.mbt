///|
/// A refusal contains no part of the private request or untrusted response.
#derive(Eq, Debug)
pub(all) suberror HandoffError {
  InvalidSelection
  TooLarge
  InvalidResponse
  WrongStamp
  UnknownReference
  ConflictingSuggestions
}

///|
/// Keep the subscription handoff separate from the local permission check.
/// Only the client can recheck access and supply the current draft.
priv struct HandoffRequest {
  stamp : String
  packet : String
}

///|
const HandoffByteLimit = 65536

///|
fn bounded_handoff(text : String) -> String raise HandoffError {
  guard text.length() <= HandoffByteLimit &&
    @utf8.encode(text).length() <= HandoffByteLimit else {
    raise TooLarge
  }
  text
}

///|
/// Hash an unambiguous JSON tuple. The local selection, server stamp and
/// draft never enter the packet. Only a recheck establishes current access.
fn HandoffRequest::HandoffRequest(
  selection : Json,
  draft : String,
  fields : Map[String, Json],
) -> HandoffRequest raise HandoffError {
  let binding = Json::array([
    selection,
    Json::string(draft),
    Json::object(fields),
  ])
  let stamp = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode(binding.stringify())),
  )
  let packet = fields.copy()
  packet["stamp"] = Json::string(stamp)
  { stamp, packet: bounded_handoff(Json::object(packet).stringify()), }
}

///|
fn HandoffRequest::answer(
  self : HandoffRequest,
  response : String,
  key : String,
) -> Json raise HandoffError {
  let text = bounded_handoff(response)
  guard !json_text_exceeds_depth(text, 3) else { raise InvalidResponse }
  let value = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => raise InvalidResponse
  }
  guard value is Object(fields) &&
    fields.length() == 2 &&
    fields.get("stamp") is Some(String(stamp)) &&
    fields.get(key) is Some(answer) else {
    raise InvalidResponse
  }
  guard stamp == self.stamp else { raise WrongStamp }
  answer
}

///|
fn setup_request(
  offer : SetupAssistOffer,
  selection : SetupAssistSelection,
  draft : String,
) -> HandoffRequest raise HandoffError {
  guard offer.guided &&
    offer.notice is None &&
    offer.usage is Some(Subscription | ExistingConnection) else {
    raise InvalidSelection
  }
  guard selection.provider is ("" | "claude") else { raise InvalidSelection }
  let disclosure = selection.manual_disclosure(offer)
  guard disclosure.problem is None else { raise InvalidSelection }
  HandoffRequest(ToJson::to_json(selection), draft, {
    "instructions": Json::string(
      "Suggest setup choices from these anonymous facts only. Do not use tools or infer membership. Return only a one-line JSON object with the same stamp and picks, an array of supported candidate IDs. Choose at most one ID per setup step. Omit unsupported choices.",
    ),
    "work": Json::string(selection.work),
    "candidates": ToJson::to_json(disclosure.candidates),
  })
}

///|
/// Prepare the selected anonymous setup facts for an external session.
/// Recheck the offer immediately before each export.
pub fn setup_handoff(
  offer : SetupAssistOffer,
  selection : SetupAssistSelection,
  draft : String,
) -> String raise HandoffError {
  setup_request(offer, selection, draft).packet
}

///|
/// Match the response to the rechecked selection and current draft. Resolve
/// all picks locally before returning any of them for review.
pub fn setup_return(
  offer : SetupAssistOffer,
  selection : SetupAssistSelection,
  draft : String,
  response : String,
) -> SetupAssistOffer raise HandoffError {
  let request = setup_request(offer, selection, draft)
  guard request.answer(response, "picks") is Array(items) &&
    !items.is_empty() &&
    items.length() <= 256 else {
    raise InvalidResponse
  }
  let picks = []
  for item in items {
    guard item is String(id) else { raise InvalidResponse }
    guard !picks.contains(id) else { raise ConflictingSuggestions }
    picks.push(id)
  }
  let result = {
    ..offer,
    picks: ReadOnlyArray::from_array(picks),
    notice: None,
  }
  let rows = result.manual_review(selection)
  guard rows.length() == picks.length() else { raise UnknownReference }
  let steps : Map[String, Bool] = Map([])
  for row in rows {
    guard !steps.contains(row.step()) else { raise ConflictingSuggestions }
    steps[row.step()] = true
  }
  result
}
