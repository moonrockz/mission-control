///|
/// Only the server can construct these calls. Ordinary inquiries remain read-only.
priv enum MilestoneCall {
  Viewer
  Repository(@app.WireRepositorySlug)
  Publish(@app.WireRepositorySlug, PublicationFields)
}

///|
fn MilestoneCall::args(self : MilestoneCall) -> Array[String] {
  let api = "https://api.github.com"
  let args = ["api", "--hostname", "github.com"]
  match self {
    Viewer => args.push(api + "/user")
    Repository(repo) => args.push("\{api}/repos/\{repo}")
    Publish(repo, _) =>
      args.append([
        "--method",
        "POST",
        "--input",
        "-",
        "\{api}/repos/\{repo}/milestones",
      ])
  }
  args
}

///|
fn MilestoneCall::body(self : MilestoneCall) -> String {
  guard self is Publish(_, fields) else { return "" }
  let obj : Map[String, Json] = {
    "title": Json::string(fields.title),
    "state": Json::string("open"),
  }
  if fields.description != "" {
    obj["description"] = Json::string(fields.description)
  }
  if fields.due != "" {
    obj["due_on"] = Json::string(fields.due + "T00:00:00Z")
  }
  Json::object(obj).stringify()
}

///|
/// Use the instance folder, never a checkout. Bound both output pipes and keep
/// diagnostics, headers and user text out of arguments and error reports.
async fn run_milestone_api(cwd : String, call : MilestoneCall) -> String {
  // Three reads and one publication must fit inside the CLI's 60s deadline.
  let limit = if call is Publish(_, _) { 20000 } else { 10000 }
  @async.with_timeout(limit, () => {
    let (input, writer) = @process.write_to_process()
    let (out, output) = @process.read_from_process()
    let (err, errors) = @process.read_from_process()
    @async.with_task_group(group => {
      let child = group.spawn(() => {
        @process.run(
          "gh",
          call.args(),
          cwd~,
          stdin=input,
          stdout=output,
          stderr=errors,
          extra_env={ "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1" },
          no_console_window=true,
        )
      })
      let stdout = group.spawn(() => read_work_pipe(out, limit=131072))
      let stderr = group.spawn(() => read_work_pipe(err))
      {
        defer writer.close()
        let body = call.body()
        if body != "" {
          writer.write(@utf8.encode(body))
        }
      }
      let code = child.wait()
      ignore(stderr.wait())
      guard code == 0 else { fail("GitHub did not confirm the request.") }
      @utf8.decode(stdout.wait())
    })
  })
}

///|
/// Keep only the digest of the approved inputs. Nothing survives a restart.
priv struct MilestoneReview {
  client : @core.ClientId?
  digest : String
  expires : Int64
}

///|
fn milestone_fields(
  text : String,
  request : @app.CreateGitHubMilestone,
  document : @app.PlanningDocument,
) -> @app.GitHubMilestoneFields raise {
  guard @okf.split_header(text).shape is Block(raw~) else {
    fail("Missing fields.")
  }
  let metadata = @okf.Metadata(raw)
  let fields : @app.GitHubMilestoneFields = {
    title: request.title.unwrap_or(document.title).trim().to_owned(),
    description: request.description.unwrap_or(
      metadata.text("description").unwrap_or(""),
    ),
    due: request.due
    .unwrap_or(metadata.text("target").unwrap_or(""))
    .trim()
    .to_owned(),
  }
  fields
}

///|
priv struct PublicationFields {
  title : String
  description : String
  due : String
}

///|
priv enum PublicationProblem {
  InvalidTitle
  InvalidDescription
  InvalidDate
}

///|
fn PublicationProblem::message(self : PublicationProblem) -> String {
  match self {
    InvalidTitle => "Enter a title of 1 to 256 characters on one line."
    InvalidDescription =>
      "Enter a description of at most 8,192 characters without control codes."
    InvalidDate =>
      "GitHub needs a full date. Enter YYYY-MM-DD or clear the due date."
  }
}

///|
fn PublicationFields::parse(
  fields : @app.GitHubMilestoneFields,
) -> Result[PublicationFields, PublicationProblem] {
  if fields.title == "" ||
    fields.title.length() > 256 ||
    fields.title.iter().any(c => c < ' ' || c == '\u007f') {
    return Err(InvalidTitle)
  }
  if fields.description.length() > 8192 ||
    fields.description
    .iter()
    .any(c => (c < ' ' && !(c is ('\n' | '\r' | '\t'))) || c == '\u007f') {
    return Err(InvalidDescription)
  }
  if fields.due != "" &&
    (fields.due.length() != 10 || !@app.is_valid_iso_date(fields.due)) {
    return Err(InvalidDate)
  }
  Ok({ title: fields.title, description: fields.description, due: fields.due, })
}

///|
fn checked_repository(
  text : String,
  repo : @app.WireRepositorySlug,
) -> String raise {
  guard @json.parse(text, reject_duplicate_keys=true)
    is { "full_name": String(name), "node_id": String(id), .. } &&
    name.to_lower() == repo.to_string().to_lower() &&
    !id.is_empty() else {
    fail("Check the repository name.")
  }
  id
}

///|
fn created_milestone(
  text : String,
  repo : @app.WireRepositorySlug,
  fields : @app.GitHubMilestoneFields,
) -> String raise {
  guard @json.parse(text, reject_duplicate_keys=true, preserve_number_repr=true)
    is {
      "number": Number(_, repr=Some(number)),
      "title": String(title),
      "state": String("open"),
      "url": String(url),
      ..
    } &&
    title == fields.title &&
    number.length() <= 9 &&
    !number.is_empty() &&
    !number.has_prefix("0") &&
    number.iter().all(c => c is ('0'..<='9')) &&
    url.to_lower() ==
    "https://api.github.com/repos/\{repo}/milestones/\{number}".to_lower() else {
    fail("Unconfirmed milestone.")
  }
  "https://github.com/\{repo}/milestone/\{number}".to_lower()
}

///|
async fn App::create_github_milestone(
  self : App,
  request : @app.CreateGitHubMilestone,
) -> @app.GitHubMilestoneReply noraise {
  let stale = "This review is no longer valid. Check GitHub before you review again."
  // Take the review before the first suspension, including for invalid requests.
  let approved = match request.confirm {
    None => None
    Some(token) => {
      guard self.milestone_reviews.get(token) is Some(review) else {
        return Refused(stale)
      }
      if review.client != self.milestone_client {
        return Refused(stale)
      }
      self.milestone_reviews.remove(token)
      if review.expires <= (self.now)().to_int64() {
        return Refused(stale)
      }
      Some(review)
    }
  }
  let project = request.workspace.project
  let revision = self.entry_of(project).membership_revision() catch {
      Refusal(reason) => return Refused(reason)
    }
  let change : @app.MilestoneMappingRequest = {
    workspace: request.workspace,
    milestone: request.milestone,
    add: [],
    remove: [],
  }
  let target = match self.mapping_target(change) {
    Ok(value) => value
    Err(reason) => return Refused(reason)
  }
  let file = match self.mapping_file(request.workspace, target) {
    Ok(value) => value
    Err(reason) => return Refused(reason)
  }
  let (text, fingerprint) = match mapping_text(target.root, file) {
    Ok(value) => value
    Err(reason) => return Refused(reason)
  }
  let fields = milestone_fields(text, request, target.document) catch {
    _ => return Refused("Check the milestone document fields.")
  }
  guard request.repository is Some(name) else {
    if approved is Some(_) {
      return Refused(stale)
    }
    return Draft(fields)
  }
  let publication = match PublicationFields::parse(fields) {
    Ok(value) => value
    Err(problem) => return Refused(problem.message())
  }
  let repo = @app.WireRepositorySlug(name) catch {
    _ => return Refused("Enter the GitHub repository as owner/name.")
  }
  if name.split("/").any(part => part.length() > 100) ||
    name.to_lower().has_suffix(".git") {
    return Refused("Enter the GitHub repository as owner/name without .git.")
  }
  if self.host_env.env_vars.iter().any(pair => github_override(pair.0)) {
    return Refused(
      "Use a personal GitHub CLI login without automation credentials or debug output.",
    )
  }
  let (user, repository_id) = try {
    let user = @core.github_rest_user((self.milestone_api)(Viewer))
    let id = checked_repository((self.milestone_api)(Repository(repo)), repo)
    (user, id)
  } catch {
    _ => return Refused("Check your GitHub CLI login and access to \{name}.")
  }
  let digest = @runs.sha256_hex(
    @utf8.encode(
      Json::array([
        request.workspace.to_json(),
        Json::string(revision),
        Json::string(request.milestone),
        Json::string(target.root.to_string()),
        Json::string(file.as_str()),
        Json::string(fingerprint),
        ToJson::to_json(user),
        Json::string(repository_id),
        Json::string(name),
        fields.to_json(),
      ]).stringify(),
    ),
  )
  let now = (self.now)().to_int64()
  guard approved is Some(review) else {
    let token = new_secret().to_text() catch {
      _ => return Refused("Could not prepare the review.")
    }
    let expired = self.milestone_reviews
      .iter()
      .filter(fn(pair) { pair.1.expires <= now || pair.1.digest == digest })
      .map(pair => pair.0)
      .collect()
    for key in expired {
      self.milestone_reviews.remove(key)
    }
    if self.milestone_reviews.length() >= 128 {
      return Refused("Too many pending reviews. Try again in five minutes.")
    }
    if !(self.milestone_active)(project, revision) {
      return Refused(stale)
    }
    self.milestone_reviews[token] = {
      digest,
      client: self.milestone_client,
      expires: now + 300000L,
    }
    return Review({
      repository: name,
      login: user.login,
      fields,
      confirmation: token,
    })
  }
  guard review.digest == digest && now < review.expires else {
    return Refused(stale)
  }
  // gh reads the active account per command. Detect a switch during lookup.
  let active = @core.github_rest_user((self.milestone_api)(Viewer)) catch {
    _ => return Refused(stale)
  }
  // Recheck access and bytes after all network reads.
  guard active == user &&
    self.mapping_target(change) is Ok(current) &&
    current.root == target.root &&
    self.mapping_file(request.workspace, current) is Ok(path) &&
    path == file &&
    mapping_text(current.root, path) is Ok((_, latest)) &&
    latest == fingerprint &&
    (self.now)().to_int64() < review.expires &&
    (self.milestone_active)(project, revision) else {
    return Refused(stale)
  }
  try {
    let reply = (self.milestone_api)(Publish(repo, publication))
    Created(created_milestone(reply, repo, fields))
  } catch {
    _ =>
      Uncertain(
        "Creation was not confirmed. Check \{name} on GitHub before trying again. Check that you can create milestones there.",
      )
  }
}
