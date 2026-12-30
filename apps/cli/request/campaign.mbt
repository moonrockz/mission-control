///|
/// Options for `mission-control campaign briefing`.
#derive(Eq, Debug)
pub(all) struct CampaignBriefingCliRequest {
  path : String?
  briefing_format : String
}

///|
pub extend CampaignBriefingCliRequest with Eq::{not_equal, equal}

///|
pub extend CampaignBriefingCliRequest with @debug.Debug::{to_repr}

///|
fn parse_campaign_briefing(
  args : ArrayView[String],
) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut path : String? = None
  let mut briefing_format = "slack-json"
  while r.next() is Some((arg, inline)) {
    match arg {
      "--path" => {
        let v = r.value(arg, inline)
        if v.trim().is_empty() {
          raise InvalidValue(arg, v, "path must not be empty")
        }
        path = Some(v)
      }
      "--format" => {
        let v = r.value(arg, inline).trim().to_lower().to_owned()
        match v {
          "slack-json" | "json" | "markdown" | "md" => briefing_format = v
          _ =>
            raise InvalidValue(
              arg, v, "use 'slack-json', 'json', or 'markdown'",
            )
        }
      }
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ =>
        if path is None {
          path = Some(arg)
        } else {
          raise UnexpectedArgument(arg)
        }
    }
  }
  CampaignBriefing({ path, briefing_format, })
}
