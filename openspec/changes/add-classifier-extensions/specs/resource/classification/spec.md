# Spec Delta

## MODIFIED Requirements

### Requirement: Classifier order
The view builder SHALL run the classifiers in the order that the caller gives. The view builder SHALL give each classifier only those facts of the caller and of the classifiers before it that the origin of the classifier trusts. The view builder SHALL give equal views for an equal subject, an equal text, equal facts of the caller and equal classifiers with equal origins that each give equal facts for equal inputs.

#### Scenario: Second classifier reads the first
- **WHEN** the first classifier gives the fact `type: Requirement` about the part `0.0`, the second classifier marks sentences only in parts of the type `Requirement`, and the two classifiers have the built-in origin
- **THEN** the second classifier gives facts about ranges in the part `0.0`

#### Scenario: Classifier of the policy root does not read a fact of a bundle
- **WHEN** a classifier with the origin of the bundle layer of `team-x` gives the fact `type: Scenario` about the part `0.0.1`, and a later classifier with the origin of the policy root gives a fact to each part of the type `Scenario`
- **THEN** the later classifier gives no fact about the part `0.0.1`

#### Scenario: Classifier of a lower layer changes nothing for a higher layer
- **WHEN** a caller makes one view with a classifier of the command line and one view without it
- **THEN** the facts that the policy root trusts, with their origins, are equal in the two views

#### Scenario: Classifier that counts its calls
- **WHEN** a caller makes two views of one text with one classifier, and that classifier gives the number of its earlier calls as the value of a fact about the full resource
- **THEN** the two views have different values of that fact, and each other fact of the two views is equal
