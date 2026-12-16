# Spec Delta

## ADDED Requirements

### Requirement: Effort classes in the intrinsic vocabulary
The intrinsic graph `urn:mc:dict:intrinsic` SHALL define `mc:Effort` as a subclass of `mc:Resource`, and SHALL define `mc:Epic`, `mc:Sprint`, `mc:Spree`, `mc:FeaturePush` and `mc:Campaign` as subclasses of `mc:Effort`, each with a label and a comment.

#### Scenario: Effort classes in each workspace
- **WHEN** a client calls `list_workspace_dictionary` for a workspace with no RDF files
- **THEN** the intrinsic graph has the term `Effort` and the five terms for its kinds

### Requirement: Built-in ancestor of a declared class
WHEN the server returns a dictionary entry for a declared class with a built-in ancestor, the server SHALL give the IRI of that ancestor. IF the declaration is ambiguous or circular, THEN the server SHALL give the problem in the reply.

#### Scenario: Ancestor of an enterprise suite
- **WHEN** a workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite`
- **THEN** its entry gives `urn:mc:vocab#ProductSuite` as the built-in ancestor
