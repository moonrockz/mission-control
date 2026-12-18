///|
/// Omitted fields take their values from the plan. Empty optional fields clear them.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct CreateGitHubMilestone {
  workspace : WorkspaceRef
  milestone : String
  repository : String?
  title : String?
  description : String?
  due : String?
  confirm : String?
}

///|
/// Only these fields can be sent to GitHub. A month needs a day before review.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GitHubMilestoneFields {
  title : String
  description : String
  due : String
}

///|
/// The single-use confirmation belongs to this review on the active server.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct GitHubMilestoneReview {
  repository : String
  login : String
  fields : GitHubMilestoneFields
  confirmation : String
}

///|
#derive(Eq, Debug)
pub(all) enum GitHubMilestoneReply {
  Draft(GitHubMilestoneFields)
  Review(GitHubMilestoneReview)
  Created(String)
  Refused(String)
  Uncertain(String)
}

///|
pub impl ToJson for GitHubMilestoneReply with fn to_json(self) {
  match self {
    Draft(v) => union_variant("Draft", v.to_json())
    Review(v) => union_variant("Review", v.to_json())
    Created(url) => union_variant("Created", Json::string(url))
    Refused(why) => union_variant("Refused", Json::string(why))
    Uncertain(why) => union_variant("Uncertain", Json::string(why))
  }
}

///|
pub impl @json.FromJson for GitHubMilestoneReply with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Draft" => Draft(@json.from_json(payload, path=at))
    "Review" => Review(@json.from_json(payload, path=at))
    "Created" => Created(@json.from_json(payload, path=at))
    "Refused" => Refused(@json.from_json(payload, path=at))
    "Uncertain" => Uncertain(@json.from_json(payload, path=at))
    _ => raise at.error("Unknown GitHub milestone reply.")
  }
}

///|
pub let create_github_milestone : @proton_contract.Command[
  CreateGitHubMilestone,
  GitHubMilestoneReply,
] = @proton_contract.command("create_github_milestone")

///|
pub extend CreateGitHubMilestone with Eq::{equal, not_equal}

///|
pub extend CreateGitHubMilestone with @debug.Debug::{to_repr}

///|
pub extend CreateGitHubMilestone with ToJson::{to_json}

///|
pub extend CreateGitHubMilestone with @json.FromJson::{from_json}

///|
pub extend GitHubMilestoneFields with Eq::{equal, not_equal}

///|
pub extend GitHubMilestoneFields with @debug.Debug::{to_repr}

///|
pub extend GitHubMilestoneFields with ToJson::{to_json}

///|
pub extend GitHubMilestoneFields with @json.FromJson::{from_json}

///|
pub extend GitHubMilestoneReview with Eq::{equal, not_equal}

///|
pub extend GitHubMilestoneReview with @debug.Debug::{to_repr}

///|
pub extend GitHubMilestoneReview with ToJson::{to_json}

///|
pub extend GitHubMilestoneReview with @json.FromJson::{from_json}

///|
pub extend GitHubMilestoneReply with Eq::{equal, not_equal}

///|
pub extend GitHubMilestoneReply with @debug.Debug::{to_repr}

///|
pub extend GitHubMilestoneReply with ToJson::{to_json}

///|
pub extend GitHubMilestoneReply with @json.FromJson::{from_json}
