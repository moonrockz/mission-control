///|
/// Discovery uses the server's configuration snapshot. It never opens an AWS
/// profile, starts a helper, checks a login or contacts an AWS service.
priv struct ClaudeBedrock {
  region : String
  model : String
  guided : Bool
  shared : Bool
  binding : String
}

///|
let claude_route_conflict = "Conflicting or unsupported Claude Code routes. Keep only one approved Amazon Bedrock connection on this host and reload settings."

///|
/// A region can be shown in a notice only after parsing the region code.
/// No claim is made about model access or regional service availability.
fn claude_region(raw : String) -> String? {
  guard raw.length() <= 32 else { return None }
  let parts = raw.split("-").collect()
  guard parts.length() >= 3 &&
    parts[0].length() == 2 &&
    parts[parts.length() - 1] is ['1'..<='9', ..] else {
    return None
  }
  for i, part in parts {
    if part.is_empty() {
      return None
    }
    if i == parts.length() - 1 {
      if !part.iter().all(c => c is ('0'..<='9')) {
        return None
      }
    } else if !part.iter().all(c => c is ('a'..<='z')) {
      return None
    }
  }
  Some(raw)
}

///|
/// Keep only route selectors and the presence of credential variables.
/// A profile can select a role or SSO session. The external user must verify it.
fn claude_bedrock(
  host : @core.HostEnv,
  model : String?,
) -> Result[ClaudeBedrock, String] {
  let seen : Set[String] = Set([])
  let selectors : Map[String, String] = Map([])
  for (name, value) in host.env_vars {
    let key = name.to_upper()
    if !(key.has_prefix("AWS_") ||
      key.has_prefix("ANTHROPIC_") ||
      key.has_prefix("CLAUDE_CODE_")) {
      continue
    }
    if seen.contains(key) {
      return Err(claude_route_conflict)
    }
    seen.insert(key)
    match key {
      "AWS_REGION"
      | "AWS_PROFILE"
      | "ANTHROPIC_MODEL"
      | "CLAUDE_CODE_USE_BEDROCK" => {
        if name != key || value.trim().is_empty() {
          return Err(claude_route_conflict)
        }
        selectors[key] = value
      }
      "AWS_ACCESS_KEY_ID" | "AWS_SECRET_ACCESS_KEY" | "AWS_SESSION_TOKEN" =>
        if name != key || value.is_empty() {
          return Err(claude_route_conflict)
        }
      "ANTHROPIC_API_KEY"
      | "ANTHROPIC_AUTH_TOKEN"
      | "ANTHROPIC_CUSTOM_HEADERS"
      | "CLAUDE_CODE_API_KEY_HELPER"
      | "CLAUDE_CODE_OAUTH_TOKEN"
      | "CLAUDE_CODE_SKIP_BEDROCK_AUTH"
      | "AWS_BEARER_TOKEN_BEDROCK"
      | "AWS_DEFAULT_PROFILE"
      | "AWS_DEFAULT_REGION"
      | "AWS_ROLE_ARN"
      | "AWS_WEB_IDENTITY_TOKEN_FILE"
      | "AWS_CONFIG_FILE"
      | "AWS_SHARED_CREDENTIALS_FILE"
      | "AWS_CONTAINER_CREDENTIALS_RELATIVE_URI"
      | "AWS_CONTAINER_CREDENTIALS_FULL_URI" =>
        return Err(claude_route_conflict)
      _ =>
        if key.has_prefix("CLAUDE_CODE_USE_") ||
          key.has_prefix("AWS_ENDPOINT_URL") ||
          (key.has_prefix("ANTHROPIC_") && key.has_suffix("_BASE_URL")) {
          return Err(claude_route_conflict)
        }
    }
  }
  guard selectors.get("CLAUDE_CODE_USE_BEDROCK") == Some("1") else {
    return Err(
      "No supported existing connection detected. Set CLAUDE_CODE_USE_BEDROCK=1 on the provider host or continue manually.",
    )
  }
  guard selectors.get("AWS_REGION") is Some(raw) &&
    claude_region(raw) is Some(region) else {
    return Err(
      "Set AWS_REGION to the approved Amazon Bedrock region on the provider host.",
    )
  }
  let selected = selectors.get("ANTHROPIC_MODEL")
  if model is Some(trusted) && selected is Some(other) && trusted != other {
    return Err(claude_route_conflict)
  }
  let name = model.unwrap_or(selected.unwrap_or(""))
  guard name is ['a'..<='z', ..] &&
    name
    .iter()
    .all(c => {
      c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | ':' | '-' | '_' | '/')
    }) &&
    (Some(@agents_core.ModelName(name)) catch { _ => None }) is Some(_) else {
    return Err(
      "Select an approved Amazon Bedrock model in trusted Claude Code settings or set ANTHROPIC_MODEL.",
    )
  }
  let profile = selectors.get("AWS_PROFILE")
  let access = seen.contains("AWS_ACCESS_KEY_ID")
  let secret = seen.contains("AWS_SECRET_ACCESS_KEY")
  let session = seen.contains("AWS_SESSION_TOKEN")
  if profile is Some(_) && (access || secret || session) {
    return Err(claude_route_conflict)
  }
  if profile is None && !(access && secret) {
    return Err(
      "Amazon Bedrock needs a complete AWS credential pair or a named AWS_PROFILE for a guided handoff. Check the server environment.",
    )
  }
  let route : Json = {
    "provider": "bedrock",
    "region": Json::string(region),
    "model": Json::string(name),
    "profile": ToJson::to_json(profile),
    "session": Json::boolean(session),
  }
  Ok({
    region,
    model: name,
    guided: profile is Some(_),
    shared: false,
    binding: intake_hash(route.stringify()),
  })
}

///|
/// Only the restricted runner calls this, after approval. Its environment
/// starts with the private scratch paths. Never pass through the host environment.
fn ClaudeBedrock::apply(
  self : ClaudeBedrock,
  host : @core.HostEnv,
  env : Map[String, String],
) -> Unit raise Refusal {
  guard !self.guided &&
    claude_bedrock(host, Some(self.model)) is Ok(latest) &&
    latest.binding == self.binding else {
    raise Refusal(
      "Check the Amazon Bedrock connection in Claude Code settings before sending.",
    )
  }
  env["CLAUDE_CODE_USE_BEDROCK"] = "1"
  env["AWS_EC2_METADATA_DISABLED"] = "true"
  env["AWS_REGION"] = self.region
  env["ANTHROPIC_MODEL"] = self.model
  for (key, value) in host.env_vars {
    if key
      is ("AWS_ACCESS_KEY_ID" | "AWS_SECRET_ACCESS_KEY" | "AWS_SESSION_TOKEN") {
      env[key] = value
    }
  }
}

///|
/// The trusted server model and the explicit environment selection must agree.
/// This check only reads local configuration. No program runs.
async fn App::claude_existing_route(
  self : App,
) -> Result[ClaudeBedrock, String] noraise {
  if !self.host_env.env_vars
    .iter()
    .any(pair => pair.0 == "CLAUDE_CODE_USE_BEDROCK") {
    return claude_bedrock(self.host_env, None)
  }
  let config = load_agents_config_from_disk(None, self.host_env)
  guard restricted_config(config, existing=true) else {
    return Err(
      "Check the trusted Claude Code policy with your administrator before using Amazon Bedrock.",
    )
  }
  let provider = config.trusted.provider("claude")
  match claude_bedrock(self.host_env, provider.model) {
    Err(reason) => Err(reason)
    Ok(route) =>
      Ok({
        ..route,
        shared: claude_launcher_matches(self.host_env, provider, route),
      })
  }
}

///|
/// Compare the effective ordinary launcher with the isolated route without
/// reading any credentials. Only the presence of each AWS credential matters.
fn claude_launcher_matches(
  host : @core.HostEnv,
  provider : @core.AgentProviderConfig,
  route : ClaudeBedrock,
) -> Bool {
  let markers : Map[String, String] = Map([])
  for (name, _) in host.env_vars {
    markers[name] = "present"
  }
  let allowed = @agent_common.build_child_env(
    markers,
    provider.env_passthrough,
    agent_host_platform(host.platform),
  )
  if !allowed.contains("CLAUDE_CODE_USE_BEDROCK") ||
    !allowed.contains("AWS_REGION") ||
    (provider.model is None && !allowed.contains("ANTHROPIC_MODEL")) {
    return false
  }
  if route.guided {
    return allowed.contains("AWS_PROFILE")
  }
  allowed.contains("AWS_ACCESS_KEY_ID") &&
  allowed.contains("AWS_SECRET_ACCESS_KEY") &&
  (
    !markers.contains("AWS_SESSION_TOKEN") ||
    allowed.contains("AWS_SESSION_TOKEN")
  )
}

///|
fn ClaudeBedrock::notice(self : ClaudeBedrock) -> String {
  let location = "Amazon Bedrock · " + self.region + ". "
  if self.guided {
    location +
    "Use a guided handoff only if your organization permits it. Verify the AWS profile, SSO login and model in your own Claude Code session. External permissions and billing are unverified."
  } else {
    location +
    "AWS credentials configured. Check IAM permissions and model access with your administrator. This local check cannot verify access or AWS charges."
  }
}
