Feature: Link a GitHub Project to tracked work

@P42
Scenario: Two boards disagree about one reminder fix
  Given calendar issue 42 is open and tracked once with no verified merge
  And its release board says "Done" and support says "In progress"
  When I inspect its GitHub Projects and confirm each selection
  And I restart Mission Control without GitHub access
  Then the same work item has exactly two saved project links
  And release says "Done" and support says "In progress"
  And the work list still has one open issue and delivery is unverified
