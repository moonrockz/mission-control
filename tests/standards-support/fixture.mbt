///|
/// The same term across two releases. Only a guide and the version change.
pub let vocabulary : String =
  $|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  $|<#Reviewer> a skos:Concept ; skos:prefLabel "Reviewer" ; skos:definition "An assigned reviewer." .
  $|# �

///|
/// The absolute IRI that a project can cite across updates.
pub let reviewer : String = "https://mission-control.local/files/standards/team/policy/terms.ttl#Reviewer"

///|
/// Local definition and link to the shared concept.
pub let local_terms : String =
  $|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  $|<urn:local:reviewer> a skos:Concept ; skos:prefLabel "Reviewer" ; skos:definition "A local role." ; skos:related <\{reviewer}> .

///|
/// A directory fixture that the command and the server can read.
pub(all) struct Example {
  selection : String
  graph : @standards.Graph
  snapshot : @standards.Snapshot
}

///|
/// Build the same small graph for the in-memory CLI and real server fixtures.
pub fn example(version : String) -> Example raise {
  let id = "team/policy@" + version
  let manifest =
    $|{"format":1,"id":"\{id}","dependencies":[],"requires":["vocabulary-v1"],"exports":{"terms.ttl":"Vocabulary","guide.ttl":"Documentation"}}
  let guide =
    $|<urn:guide> <http://www.w3.org/2000/01/rdf-schema#label> "Guide for \{version}" .
  let snapshot = @standards.Snapshot([
    { path: @standards.Path("standards.json"), bytes: @utf8.encode(manifest), },
    { path: @standards.Path("terms.ttl"), bytes: @utf8.encode(vocabulary), },
    { path: @standards.Path("guide.ttl"), bytes: @utf8.encode(guide), },
  ])
  let selection =
    $|{"format":1,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"policy","sha256":"\{snapshot.digest.text()}"}]}
  guard @standards.Selection(selection).resolve([snapshot]) is Complete(graph) else {
    fail("fixture has an unresolved dependency")
  }
  { selection, graph, snapshot, }
}
