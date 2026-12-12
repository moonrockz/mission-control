///|
/// The pull request of a run in a `delivery.run` record (design REC-2). The
/// record has no field for the state of the pull requests of the project, so
/// this union holds the state and the open pull request of the run together.
priv enum RunPullRequest {
  /// The server does not know the pull requests. The text is the reason.
  Unknown(String)
  /// The server knows the pull requests, and the run has no open pull request.
  NotOpen
  /// The open pull request of the branch of the run.
  Open(@app.PullRequest)
}

///|
/// The pull request of the run of a record. The state `Unknown` has
/// precedence: a run with a pull request then gives `Unknown`, as the reply of
/// `list_runs` cannot have that pull request.
fn RunPullRequest::of_record(record : DeliveryRunRecord) -> RunPullRequest {
  match (record.pull_requests, record.run.pull_request) {
    (Unknown(reason), _) => Unknown(reason)
    (Known(_), None) => NotOpen
    (Known(_), Some(pull_request)) => Open(pull_request)
  }
}

///|
/// Whether the server knows the pull requests, and the open pull request of the
/// run. `GhCli` is the only source of pull requests.
fn RunPullRequest::facts(
  self : RunPullRequest,
) -> (@app.PullRequestState, @app.PullRequest?) {
  match self {
    Unknown(reason) => (Unknown(reason), None)
    NotOpen => (Known(GhCli), None)
    Open(pull_request) => (Known(GhCli), Some(pull_request))
  }
}

///|
/// The wrapper form: `{"Unknown":"<reason>"}`, `"NotOpen"`, or `{"Open":{...}}`
/// with `number`, `title`, `draft` and `url`. The object of `Open` has no head
/// branch, because it is always the `branch` of the record (design REC-3).
fn RunPullRequest::to_json(self : RunPullRequest) -> Json {
  match self {
    Unknown(reason) => Json::object({ "Unknown": Json::string(reason) })
    NotOpen => Json::string("NotOpen")
    Open(pull_request) =>
      Json::object({
        "Open": Json::object({
          "number": pull_request.number.to_json(),
          "title": Json::string(pull_request.title),
          "draft": Json::boolean(pull_request.draft),
          "url": Json::string(pull_request.url),
        }),
      })
  }
}
