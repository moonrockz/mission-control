///|
#derive(Eq, Debug)
priv struct ActionCommit {
  text : String
}

///|
fn ActionCommit::ActionCommit(
  text : String,
) -> ActionCommit raise GhOutputError {
  guard text.length() == 40 &&
    text.iter().all(c => c is ('0'..<='9' | 'a'..<='f' | 'A'..<='F')) else {
    raise GhOutputError("expected a 40-digit hexadecimal Actions commit")
  }
  { text, }
}

///|
#derive(Eq, Debug)
priv struct ActionLabel {
  text : String
}

///|
fn ActionLabel::ActionLabel(text : String) -> ActionLabel raise GhOutputError {
  guard text.iter().count() <= 256 && github_label(text) else {
    raise GhOutputError(
      "expected a GitHub workflow name of at most 256 characters",
    )
  }
  { text, }
}

///|
/// One completed failure. The run and attempt determine the pinned URL.
/// Confirmation belongs to the inspection reply, outside this observation.
#derive(Eq, Debug)
pub struct FailedAttempt {
  priv repo : String
  priv repository_id : ActionNumber
  priv run : ActionNumber
  priv attempt : ActionNumber
  priv workflow_id : ActionNumber
  priv name : ActionLabel
  priv head_sha : ActionCommit
}

///|
fn failed_attempt(
  link : ActionLocator,
  repository_id : ActionNumber,
  attempt : ActionNumber,
  workflow_id : ActionNumber,
  name : String,
  head_sha : String,
  status : String,
  conclusion : String,
) -> FailedAttempt raise GhOutputError {
  guard status == "completed" && conclusion == "failure" else {
    raise GhOutputError("expected a completed GitHub Actions failure")
  }
  let result : FailedAttempt = {
    repo: link.repo,
    repository_id,
    run: link.run,
    attempt,
    workflow_id,
    name: ActionLabel(name),
    head_sha: ActionCommit(head_sha),
  }
  guard result.url().length() <= 256 else {
    raise GhOutputError("GitHub Actions attempt URL exceeds 256 characters")
  }
  result
}

///|
/// Parse a saved or received observation. The receiving operation checks
/// whether the reply needs a confirmation.
pub fn FailedAttempt::FailedAttempt(
  row : @app.ActionSnapshot,
) -> FailedAttempt raise GhOutputError {
  guard ActionLocator::parse(row.url) is Some(link) &&
    link.attempt is Some(attempt) &&
    link.run.text == row.run_id &&
    attempt.text == row.attempt else {
    raise GhOutputError("expected the pinned URL of the GitHub Actions attempt")
  }
  failed_attempt(
    link,
    ActionNumber(row.repository_id),
    attempt,
    ActionNumber(row.workflow_id),
    row.name,
    row.head_sha,
    row.status,
    row.conclusion,
  )
}

///|
fn FailedAttempt::url(self : FailedAttempt) -> String {
  let link : ActionLocator = {
    repo: self.repo,
    run: self.run,
    attempt: Some(self.attempt),
  }
  "https://github.com/" + link.path()
}

///|
/// Export the observation without an inspection confirmation.
pub fn FailedAttempt::to_snapshot(self : FailedAttempt) -> @app.ActionSnapshot {
  {
    url: self.url(),
    repository_id: self.repository_id.text,
    run_id: self.run.text,
    attempt: self.attempt.text,
    workflow_id: self.workflow_id.text,
    name: self.name.text,
    head_sha: self.head_sha.text,
    status: "completed",
    conclusion: "failure",
    confirmation: None,
  }
}

///|
/// Numeric identity survives a node ID migration. An explicit attempt always
/// refers to the same item, including after a later attempt has succeeded.
pub fn action_work_id(
  target : @app.WorkspaceRef,
  row : FailedAttempt,
) -> @app.WorkItemRef raise {
  let key : Json = [
    "work.actions/1",
    target.to_json(),
    Json::string(row.repository_id.text),
    Json::string(row.run.text),
    Json::string(row.attempt.text),
  ]
  @app.WorkItemRef(
    "work-actions-" + @runs.sha256_hex(@utf8.encode(key.stringify())),
  )
}

///|
/// Bind a confirmation to the exact observed failure and installation.
pub fn action_reference(
  folder : InstanceFolder,
  id : @app.WorkItemRef,
  row : FailedAttempt,
) -> String {
  let fields : Json = [
    "work.actions.selection/1",
    Json::string(@runs.sha256_hex(@utf8.encode(folder.path()))),
    Json::string(id.to_string()),
    Json::string(row.url()),
    Json::string(row.workflow_id.text),
    Json::string(row.name.text),
    Json::string(row.head_sha.text),
    Json::string("completed"),
    Json::string("failure"),
  ]
  @runs.sha256_hex(@utf8.encode(fields.stringify()))
}

///|
/// A run URL can select any attempt. A pinned URL must match the exact attempt.
pub fn ActionLocator::matches(
  self : ActionLocator,
  row : FailedAttempt,
) -> Bool {
  self.repo.to_lower() == row.repo.to_lower() &&
  self.run == row.run &&
  (self.attempt is None || self.attempt == Some(row.attempt))
}
