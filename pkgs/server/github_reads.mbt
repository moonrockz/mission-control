///|
/// Bind the exact credential approved by the user. A vault can replace a
/// token for the same subject without changing the local directory revision.
priv struct GitHubReadReview {
  identity : @app.GitHubIdentity
  setup : StoredSetup
  proof : GitHubProof
  plan : @app.GitHubReadPlan
  fingerprint : String
}

///|
async fn App::github_read_current(
  self : App,
  setup : StoredSetup,
  plan : @app.GitHubReadPlan,
  proof : GitHubProof?,
  current : () -> Bool,
) -> Bool {
  guard current() &&
    setup.data.account is Some(owner) &&
    owner.identities.iter().any(i => i.id == plan.subject.to_string()) else {
    return false
  }
  let live = read_stored_setup(self.folder.file("setup.json"))
  guard current() &&
    live.account_id() == setup.account_id() &&
    live.data.account == setup.data.account &&
    live.revision(plan.subject) == setup.revision(plan.subject) else {
    return false
  }
  match (proof, plan.credential) {
    (Some(Saved(id, entry)), Saved) =>
      Some(id) == live.account_id() &&
      entry.subject == plan.subject &&
      live.entries.contains(entry)
    (Some(PersonalToken(_)), Pat) | (Some(DeviceApproval(_)) | None, Device) =>
      true
    _ => false
  }
}

///|
/// Reserve time for all three independent reads after a vault lookup and /user.
async fn GitHubTransport::probe(
  self : GitHubTransport,
  repo : @app.WireRepositorySlug,
  list : @app.GitHubList,
  value : @device.Credential,
  deadline : Int64,
) -> @app.GitHubReadOutcome {
  let start = (self.now)()
  guard start >= 0L && start < deadline else { return Unavailable }
  let budget = @cmp.minimum(4000L, deadline - start)
  let (code, bytes) = @async.with_timeout(budget.to_int(), () => {
    (self.send)(ReadList(value.expose(), repo, list))
  }) catch {
    _ => return Unavailable
  }
  let finish = (self.now)()
  guard finish >= start &&
    finish - start < budget &&
    bytes.length() <= github_response_limit else {
    return Unavailable
  }
  let text = @utf8.decode(bytes) catch { _ => return Unavailable }
  @core.github_list_outcome(repo, list, code, text)
}

///|
async fn App::check_github_reads(
  self : App,
  review : GitHubReadReview,
  transport : GitHubTransport,
  deadline : Int64,
  current : () -> Bool,
) -> Reply {
  let { identity, setup, proof, plan, fingerprint, } = review
  let valid = async fn() {
    self.github_read_current(setup, plan, Some(proof), current)
  }
  guard valid() else { return Reply(Refused) }
  let (user, token) = self.verified_github_identity(
    proof,
    transport,
    deadline,
    current,
    fingerprint~,
  )
  guard user == identity &&
    user.id == plan.subject.to_string() &&
    token is Some(value) &&
    valid() else {
    return Reply(Refused)
  }
  let rows : Array[@app.GitHubReadOutcome] = []
  for list in @app.GitHubList::all() {
    if plan.lists.contains(list) {
      rows.push(transport.probe(plan.repository, list, value, deadline))
      guard valid() else { return Reply(Refused) }
    } else {
      rows.push(Omitted)
    }
  }
  let report : @app.GitHubReadReport = {
    identity: user,
    repository: plan.repository,
    checked: @app.UnixMillis((transport.now)()),
    issues: rows[0],
    discussions: rows[1],
    pulls: rows[2],
  }
  Reply::json(Success, {
    "state": "read_result",
    "report": ToJson::to_json(report),
  })
}
