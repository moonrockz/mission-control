///|
/// Keep the exact local selection with the untrusted reply until review ends.
priv struct IssueTurn {
  usage : @app.ClaudeMethod
  host : String
  guided : Bool
  context : @app.IssueContext
  stamp : String
  items : ReadOnlyArray[@app.IssueSuggestion]
}

///|
async fn IssueSession::explain(
  self : IssueSession,
  id : @app.WorkItemRef,
  decision : @app.IssueDecision,
  candidate~ : String = "",
) -> Unit raise LaunchFailure {
  guard self.suggest(id, decision, candidate~) is Some(turn) &&
    self.recheck(id, turn) else {
    return
  }
  self.say("Explanation only · Check the underlying records.")
  for suggestion in turn.items {
    self.say(suggestion.text + "\nEvidence · " + suggestion.evidence)
  }
}

///|
async fn IssueSession::recheck(
  self : IssueSession,
  id : @app.WorkItemRef,
  turn : IssueTurn,
) -> Bool noraise {
  if (try self.request(Recheck(id, turn.context, turn.stamp)) catch {
      _ => None
    } noraise {
      result => Some(result)
    })
    is Some(reply) &&
    reply.stamp == turn.stamp &&
    reply.usage == Some(turn.usage) &&
    reply.host == turn.host &&
    reply.guided == turn.guided &&
    reply.notice is None {
    return true
  }
  self.say(
    "Sources or permissions changed. Reopen assistance for a fresh comparison. Your edits remain unchanged.",
  )
  false
}

///|
async fn IssueSession::suggest(
  self : IssueSession,
  id : @app.WorkItemRef,
  decision : @app.IssueDecision,
  candidate~ : String = "",
  draft~ : String = "",
) -> IssueTurn? raise LaunchFailure {
  let excerpt = if decision is (Draft | Scope) &&
    self.confirm("Include an optional temporary excerpt?") {
    self.ask("Permitted text only. Enter leaves the excerpt out.")
  } else {
    ""
  }
  if self.ended {
    return None
  }
  let context : @app.IssueContext = { decision, candidate, excerpt, }
  let offer = self.request(Sources(id, context)) catch {
    failure => {
      self.say(assist_problem(failure))
      return None
    }
  }
  guard offer.usage is Some(usage) &&
    valid_connection(usage, offer.guided) &&
    offer.notice is None else {
    self.say(assist_problem(Refused(offer.notice.unwrap_or(""))))
    return None
  }
  guard !offer.stamp.is_empty() && !offer.sources.is_empty() else {
    self.say("No permitted sources. Continue manually.")
    return None
  }
  let turn : IssueTurn = {
    context,
    usage,
    host: offer.host,
    guided: offer.guided,
    stamp: offer.stamp,
    items: [],
  }
  self.say("Review the selected sources · " + usage_label(usage))
  for source in offer.sources {
    self.say(source.reference + " · " + source.text)
  }
  let reply = if !offer.guided {
    guard self.confirm("Request suggestions using only this selection?") else {
      return None
    }
    guard self.api_suggestions(id, turn) is Some(result) else { return None }
    if result.notice is Some(_) ||
      result.usage != Some(usage) ||
      result.guided ||
      result.host != offer.host {
      self.say(assist_unavailable)
      return None
    }
    result
  } else {
    let request = @app.issue_handoff(offer, decision, draft) catch {
      _ => {
        self.say("No safe request for this selection. Review the sources.")
        return None
      }
    }
    guard self.host.guided_response(usage, request, () => self.recheck(id, turn))
      is Some(response) else {
      return None
    }
    @app.issue_return(offer, decision, draft, response) catch {
      _ => {
        self.say(bad_return)
        return None
      }
    }
  }
  let checked = @app.issue_suggestions(
    decision,
    offer.sources,
    ToJson::to_json(reply.suggestions),
  ) catch {
    _ => []
  }
  guard reply.stamp == offer.stamp && !checked.is_empty() else {
    self.say(
      "No supported suggestions for the selected sources. Review them again or continue manually.",
    )
    return None
  }
  Some({ ..turn, items: checked, })
}

///|
async fn IssueSession::api_suggestions(
  self : IssueSession,
  id : @app.WorkItemRef,
  turn : IssueTurn,
) -> @app.IssuePlanReply? noraise {
  let send = async fn() raise LaunchFailure {
    self.request(Suggest(id, turn.context, turn.stamp))
  }
  let result = self.host.launcher.wait_for_issue(
    send,
    self.host.read_stdin_line,
  ) catch {
    failure => {
      ignore(self.request(Cancel(turn.stamp))) catch {
        _ => ()
      }
      self.say(assist_problem(failure))
      return None
    }
  }
  if result is None {
    ignore(self.request(Cancel(turn.stamp))) catch {
      _ => ()
    }
    self.say("Request cancelled. Your edits remain unchanged.")
  }
  result
}
