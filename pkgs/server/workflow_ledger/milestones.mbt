// The milestones that a new link or outcome can name (`add-planning-concepts`,
// design LED-1).
//
// Zero I/O. The server reads the planning documents before the decision and
// gives them as a `MilestoneDocuments` value.

///|
/// The largest number of identifiers in one message.
let max_named_milestones : Int32 = 20

///|
/// One milestone document of the project.
#derive(Eq, Debug)
pub(all) struct MilestoneDocument {
  id : MilestoneId
  /// The text that names the document for a person, such as
  /// `kb/plans:/beta.md`.
  name : String
  archived : Bool
}

///|
/// The active and the archived milestone documents of a project.
#derive(Eq, Debug)
pub struct MilestoneDocuments {
  priv documents : ReadOnlyArray[MilestoneDocument]
  /// The reason why the documents, or some of them, are not known.
  priv unread : String?
}

///|
/// The milestone documents that the server found. Without them, the ledger
/// accepts no milestone in a new record.
pub fn MilestoneDocuments::MilestoneDocuments(
  documents~ : ReadOnlyArray[MilestoneDocument] = [],
  unread? : String,
) -> MilestoneDocuments {
  { documents, unread, }
}

///|
/// The reason why a new record cannot name this milestone, if any. A record
/// needs exactly one document with the identifier, and the document is active.
fn MilestoneDocuments::problem(
  self : MilestoneDocuments,
  milestone_id : MilestoneId,
) -> String? {
  let found = self.documents
    .iter()
    .filter(doc => doc.id == milestone_id)
    .collect()
  match found {
    [{ archived: false, .. }] => None
    [{ name, .. }] =>
      Some(
        "The milestone '\{milestone_id}' is archived in '\{name}'. A new record needs an active milestone.",
      )
    [] => Some(self.unknown_message(milestone_id))
    _ => {
      let names = found.map(doc => {
        let mark = if doc.archived { " (archived)" } else { "" }
        "'\{doc.name}'\{mark}"
      })
      names.sort_by((a, b) => a.lexical_compare(b))
      Some(
        "More than one document has the milestone id '\{milestone_id}': \{names.join(", ")}. Give each milestone its own id.",
      )
    }
  }
}

///|
/// The message for an identifier that no document has.
fn MilestoneDocuments::unknown_message(
  self : MilestoneDocuments,
  milestone_id : MilestoneId,
) -> String {
  let ids : Array[String] = []
  for doc in self.documents {
    if !doc.archived && !ids.contains(doc.id.as_str()) {
      ids.push(doc.id.as_str())
    }
  }
  ids.sort_by((a, b) => a.lexical_compare(b))
  let known = if ids.is_empty() {
    "The project has no active milestone document."
  } else {
    let more = ids.length() - max_named_milestones
    let names = ids.iter().take(max_named_milestones).collect()
    if more > 0 {
      names.push("\{more} more")
    }
    "The milestones are: \{names.join(", ")}."
  }
  let detail = match self.unread {
    Some(reason) => " The ledger cannot read each document: \{reason}"
    None => ""
  }
  "No document in the main folder of the project has the milestone id '\{milestone_id}'. \{known}\{detail}"
}

///|
/// The milestone that a command names as the target of a link or as the subject
/// of an outcome.
pub fn LedgerLinkCommand::milestone(self : LedgerLinkCommand) -> MilestoneId? {
  match self {
    AddLink(to_ref=Milestone(milestone_id~, ..), ..)
    | RecordObservation(
      observation=OutcomeAssessed(subject=Milestone(milestone_id~, ..), ..),
      ..
    ) => Some(milestone_id)
    _ => None
  }
}

///|
/// Refuses a link that does not say that work contributes to a milestone.
fn milestone_link_error(command : LedgerLinkCommand) -> LedgerLinkRejection? {
  guard command is AddLink(from_ref~, to_ref~, relation~, ..) else {
    return None
  }
  if from_ref is Milestone(..) {
    return Some(
      InvalidMilestoneLink(
        reason="A link cannot start at '\{from_ref.display()}'. Work contributes to a milestone: use the work as the source and the milestone as the target.",
      ),
    )
  }
  guard to_ref is Milestone(..) else { return None }
  guard relation is ContributesTo else {
    return Some(
      InvalidMilestoneLink(
        reason="Work contributes to a milestone. Use the relation 'contributes-to' for a link to '\{to_ref.display()}'.",
      ),
    )
  }
  if from_ref is (Effort(..) | WorkItem(..) | PullRequest(..) | Release(..)) {
    return None
  }
  Some(
    InvalidMilestoneLink(
      reason="'\{from_ref.display()}' cannot contribute to a milestone. The source is an effort, a work item, a pull request or a release.",
    ),
  )
}

///|
/// Refuses a new record that names a milestone with no active document.
fn MilestoneDocuments::record_error(
  self : MilestoneDocuments,
  command : LedgerLinkCommand,
) -> LedgerLinkRejection? {
  guard command.milestone() is Some(milestone_id) else { return None }
  self
  .problem(milestone_id)
  .map(reason => UnknownMilestone(milestone_id~, reason~))
}
