Feature: Describe an invitation in a workspace

  A workspace can describe an invitation to a person or a partner. The
  description helps people find it. It never gives access to the instance.

  @invitation_vocabulary
  Scenario: A partner invitation
    Given Sam has a workspace that describes a partner invitation as "Partner Invitation"
    When Sam looks for invitations in Knowledge
    Then Knowledge shows the partner invitation with its own type
    And the instance still has Sam as its one Account and no invitation
    And Knowledge shows no private record of the instance
