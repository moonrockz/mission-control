///|
/// Private loopback protocol only. Neither the PAT nor a review handle
/// belongs in an intent, a setup report or a generic command invocation.
#derive(Eq, Debug)
pub(all) enum GitHubIntent {
  PrepareReads(GitHubReadPlan)
  CheckReads
  Storage
  Cleanup
  Device
  Poll
  Token
  Cli
  Reuse(String)
  Disconnect(String)
  Select(Party, existing~ : Bool, remember~ : Bool)
  /// Link to an Account that has no Individual.
  SelectAccount(remember~ : Bool)
  Reselect
  Confirm(existing~ : Bool, remember~ : Bool)
  Cancel
}

///|
/// Encode the operation fields for the private Account HTTP protocol. The transport adds protected input separately.
pub fn GitHubIntent::body(self : GitHubIntent) -> Json {
  match self {
    PrepareReads(plan) =>
      { "operation": "prepare_reads", "plan": ToJson::to_json(plan) }
    CheckReads => { "operation": "check_reads" }
    Storage => { "operation": "storage" }
    Cleanup => { "operation": "retry_cleanup" }
    Device => { "operation": "verify", "method": "device" }
    Poll => { "operation": "poll" }
    Token => { "operation": "verify", "method": "pat" }
    Cli => { "operation": "verify", "method": "gh" }
    Reuse(id) =>
      { "operation": "verify", "method": "saved", "id": Json::string(id) }
    Disconnect(id) => { "operation": "disconnect", "id": Json::string(id) }
    Select(person, existing~, remember~) =>
      {
        "operation": "select",
        "person": ToJson::to_json(person),
        "existing": ToJson::to_json(existing),
        "remember": ToJson::to_json(remember),
      }
    SelectAccount(remember~) =>
      {
        "operation": "select",
        "person": Json::null(),
        "remember": ToJson::to_json(remember),
      }
    Reselect => { "operation": "reselect" }
    Confirm(existing~, remember~) =>
      {
        "operation": "confirm",
        "this_is_me": ToJson::to_json(existing),
        "remember": ToJson::to_json(remember),
      }
    Cancel => { "operation": "cancel" }
  }
}

///|
/// Private loopback transport state. Never include it in the Account view.
#derive(Eq)
pub struct GitHubReviewHandle {
  priv value : String
}

///|
pub impl @debug.Debug for GitHubReviewHandle with fn to_repr(_) {
  @debug.Repr::literal("<GitHub review handle>")
}

///|
pub fn GitHubReviewHandle::parse(json : Json) -> GitHubReviewHandle raise {
  guard json is { "handle": String(handle), .. } &&
    handle.length() == 43 &&
    handle
    .iter()
    .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_')) else {
    fail("Invalid Account review.")
  }
  { value: handle, }
}

///|
/// Only for the private X-Mission-Control-Review header.
pub fn GitHubReviewHandle::header(self : GitHubReviewHandle) -> String {
  self.value
}

///|
pub fn GitHubReviewHandle::reselect(
  self : GitHubReviewHandle,
  json : Json,
) -> (GitHubReviewHandle, GitHubAnswer) raise {
  let handle = GitHubReviewHandle::parse(json)
  guard handle != self && json is { "selection": selection, .. } else {
    fail("Invalid replacement review.")
  }
  let answer = GitHubAnswer::parse(selection)
  guard answer is Select(_) else { fail("Invalid Account selection.") }
  (handle, answer)
}

///|
/// Storage status for the current instance. Subject IDs are decimal strings on the wire.
#derive(Eq, Debug)
pub(all) struct GitHubStorage {
  available : Bool
  saved : ReadOnlyArray[String]
  missing : ReadOnlyArray[String]
  unavailable : ReadOnlyArray[String]
  cleanup : Bool
}

///|
/// Verified identity and directory snapshot for choosing an Individual.
#derive(Eq, Debug)
pub(all) struct GitHubSelection {
  identity : GitHubIdentity
  account : PersonalAccount?
  records : ReadOnlyArray[PartyLink]
  /// False for an Account that links without an Individual.
  needs_individual : Bool
  can_remember : Bool
}

///|
/// Server review fields shown before a link or disconnect can be confirmed.
#derive(Eq, Debug)
pub(all) struct GitHubConfirmation {
  identity : GitHubIdentity
  /// Absent for an Account without an Individual.
  person : Party?
  relationships : ReadOnlyArray[PartyLink]
  existing : Bool
  remember : Bool
  disconnect : Bool
}

///|
/// Short-lived user prompt with redacted debug output.
#derive(Eq)
pub struct GitHubUserCode {
  priv text : String
}

///|
pub impl @debug.Debug for GitHubUserCode with fn to_repr(_) {
  @debug.Repr::literal("<GitHub user code>")
}

///|
/// Display only in the initiating view while waiting for device approval.
pub fn GitHubUserCode::display(self : GitHubUserCode) -> String {
  self.text
}

///|
/// One private Account response. Pending carries the remaining lifetime in milliseconds.
#derive(Eq, Debug)
pub(all) enum GitHubAnswer {
  ReadReview(GitHubIdentity, GitHubReadPlan)
  ReadResult(GitHubReadReport)
  Storage(GitHubStorage)
  Pending(GitHubUserCode, Int32)
  Select(GitHubSelection)
  Review(GitHubConfirmation)
  Finished(String)
  Cancelled
}

///|
/// Decode the private Account endpoint response without exposing raw provider data.
pub fn GitHubAnswer::parse(json : Json) -> GitHubAnswer raise {
  match json {
    { "state": "read_review", "identity": identity, "plan": plan, .. } =>
      ReadReview(@json.from_json(identity), GitHubReadPlan::parse(plan))
    { "state": "read_result", "report": report, .. } =>
      ReadResult(@json.from_json(report))
    {
      "storage_available": available,
      "saved_ids": saved,
      "missing_ids": missing,
      "unavailable_ids": unavailable,
      "cleanup_pending": cleanup,
      ..
    } =>
      Storage({
        available: @json.from_json(available),
        saved: ReadOnlyArray::from_array(@json.from_json(saved)),
        missing: ReadOnlyArray::from_array(@json.from_json(missing)),
        unavailable: ReadOnlyArray::from_array(@json.from_json(unavailable)),
        cleanup: @json.from_json(cleanup),
      })
    {
      "state": "pending",
      "verification_uri": "https://github.com/login/device",
      "user_code": String(code),
      "remaining_ms": remaining,
      ..
    } => {
      let ms : Int32 = @json.from_json(remaining)
      guard ms > 0 &&
        ms <= 900000 &&
        !code.is_empty() &&
        code.length() <= 64 &&
        code.iter().all(c => c is ('!'..<='~')) else {
        fail("Invalid GitHub prompt.")
      }
      Pending({ text: code, }, ms)
    }
    {
      "state": "select",
      "identity": identity,
      "directory": records,
      "account": account,
      "needs_individual": needs_individual,
      "can_remember": available,
      ..
    } =>
      Select({
        identity: @json.from_json(identity),
        account: @json.from_json(account),
        records: ReadOnlyArray::from_array(@json.from_json(records)),
        needs_individual: @json.from_json(needs_individual),
        can_remember: @json.from_json(available),
      })
    {
      "state": "review",
      "identity": identity,
      "person": person,
      "relationships": relationships,
      "existing": existing,
      "remember": remember,
      "disconnect": disconnect,
      ..
    } =>
      Review({
        identity: @json.from_json(identity),
        person: if person is Null {
          None
        } else {
          Some(@json.from_json(person))
        },
        relationships: ReadOnlyArray::from_array(@json.from_json(relationships)),
        existing: @json.from_json(existing),
        remember: @json.from_json(remember),
        disconnect: @json.from_json(disconnect),
      })
    { "state": "superseded", .. } =>
      Finished(
        "The link changed in another window. Review the current Account.",
      )
    {
      "state": "saved",
      "storage": String(storage),
      "cleanup_pending": cleanup,
      ..
    } => {
      let text = match storage {
        "saved" => "Identity linked. Credential saved securely."
        "temporary" => "Identity linked. No credential was saved."
        "failed" =>
          "Identity linked. Credential save failed. Unlock the store and verify again."
        "disconnected" =>
          "Identity disconnected locally. Your Individual and relationships are unchanged."
        _ => "Account saved. Check the credential status again."
      }
      Finished(
        if cleanup is True {
          text + " Cleanup pending. Unlock the store and retry removal."
        } else {
          text
        },
      )
    }
    _ => fail("Unexpected GitHub verification response.")
  }
}

///|
/// Individuals eligible for review in this directory snapshot.
pub fn GitHubSelection::people(self : GitHubSelection) -> Array[Party] {
  let data = { ..SetupData::empty(), records: self.records, }
  data.parties().filter(p => p.kind is Individual)
}

///|
/// Explain availability for a subject ID from the current Account response.
pub fn GitHubStorage::label(self : GitHubStorage, id : String) -> String {
  if self.saved.contains(id) {
    "Saved securely"
  } else if self.missing.contains(id) {
    "Credential missing. Verify again."
  } else if self.unavailable.contains(id) {
    "Unlock the store and retry."
  } else {
    "No saved credential"
  }
}

///|
/// Explain the reviewed change to local credential storage.
pub fn GitHubConfirmation::effect(self : GitHubConfirmation) -> String {
  if self.disconnect {
    if self.person is Some(_) {
      "Remove the local link and its saved credential. Keep the Individual and relationships. GitHub access is not revoked."
    } else {
      "Remove the local link and its saved credential. GitHub access is not revoked."
    }
  } else if self.remember {
    "Save this credential in the secure store for this instance. Permissions stay the same."
  } else {
    "Use once and remove any previous saved credential for this link. Permissions stay the same."
  }
}

///|
/// Label the exact action that requires personal confirmation.
pub fn GitHubConfirmation::confirmation(self : GitHubConfirmation) -> String {
  if self.disconnect {
    "Disconnect locally"
  } else if self.person is None {
    "Link GitHub to my Account"
  } else if self.existing {
    "This is me · Link GitHub"
  } else {
    "Create my Individual and link GitHub"
  }
}
