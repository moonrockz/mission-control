// Built-in read-only Mission Control intrinsic vocabulary (`mc:` at
// `<urn:mc:vocab#>`) aligned with Dublin Core Terms (`dcterms:`) (design VOC-1).
//
// Loaded into the Data Dictionary as named graph `urn:mc:dict:intrinsic` with
// `DictionaryGraphOrigin::Intrinsic`. Workspace RDF files can subclass or
// reference `mc:` terms without duplicating or overwriting them.

///|
/// Named graph IRI of the built-in read-only intrinsic vocabulary.
pub let intrinsic_graph_id : String = "urn:mc:dict:intrinsic"

///|
/// Namespace IRI for built-in Mission Control vocabulary terms.
pub let intrinsic_vocab_ns : String = "urn:mc:vocab#"

///|
/// Dublin Core Terms namespace IRI.
pub let dcterms_ns : String = "http://purl.org/dc/terms/"

///|
/// Embedded Turtle source of the built-in Mission Control `mc:` vocabulary.
pub let intrinsic_vocabulary_turtle : String =
  #|@prefix mc: <urn:mc:vocab#> .
  #|@prefix rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix dcterms: <http://purl.org/dc/terms/> .
  #|
  #|mc:FeedbackHandoff a rdfs:Class ;
  #|  rdfs:label "Feedback handoff" ;
  #|  rdfs:comment "A reviewed packet of accepted learning revisions, linked intents, selected attachments, a destination and return steps. Authorization to send it is separate from proof of delivery." .
  #|
  #|mc:FeedbackWave a rdfs:Class ;
  #|  rdfs:label "Feedback wave" ;
  #|  rdfs:comment "A voluntary collection of improvement observations and learning decisions for review together. It requires no campaign, branch, pull request or dispatch." .
  #|
  #|mc:ImprovementObservation a rdfs:Class ;
  #|  rdfs:label "Improvement observation" ;
  #|  rdfs:comment "A sourced record of a fact or feedback with its time and evidence. The context where someone noticed it can differ from the subject it concerns." .
  #|
  #|mc:Learning a rdfs:Class ;
  #|  rdfs:label "Learning" ;
  #|  rdfs:comment "A claim supported by improvement observations. A person accepts a specific revision before linking it to an intent or using it in an improvement plan." .
  #|
  #|mc:LearningRevision a rdfs:Class ;
  #|  rdfs:label "Learning revision" ;
  #|  rdfs:comment "An immutable version of a learning with its author, origin and cited observations. A human decision applies only to this version." .
  #|
  #|mc:ImprovementPlan a rdfs:Class ;
  #|  rdfs:label "Improvement plan" ;
  #|  rdfs:comment "A workflow run that uses accepted learnings to propose and evaluate a change to a workflow." .
  #|
  #|mc:Perspective a rdfs:Class ;
  #|  rdfs:label "Perspective" ;
  #|  rdfs:comment "A part of Mission Control that groups the information and actions needed for a particular kind of work." .
  #|
  #|mc:Persona a rdfs:Class ;
  #|  rdfs:label "Persona" ;
  #|  rdfs:comment "The role whose priorities order information and suggest actions within a perspective. A persona grants no permissions." .
  #|
  #|mc:DirectorOfEngineering a rdfs:Class ;
  #|  rdfs:label "Director of Engineering" ;
  #|  rdfs:comment "Coordinates engineering investment, delivery risk and policy across teams." ;
  #|  rdfs:subClassOf mc:OrganizationalRole .
  #|
  #|mc:DirectorOfProduct a rdfs:Class ;
  #|  rdfs:label "Director of Product" ;
  #|  rdfs:comment "Sets product portfolio priorities and aligns investment with strategy." ;
  #|  rdfs:subClassOf mc:OrganizationalRole .
  #|
  #|mc:TeamLead a rdfs:Class ;
  #|  rdfs:label "Team Lead" ;
  #|  rdfs:comment "Coordinates team workload, dependencies and delivery commitments." ;
  #|  rdfs:subClassOf mc:OrganizationalRole .
  #|
  #|mc:EngineeringLead a rdfs:Class ;
  #|  rdfs:label "Engineering Lead" ;
  #|  rdfs:comment "Oversees technical readiness, implementation quality and technical blockers." ;
  #|  rdfs:subClassOf mc:OrganizationalRole .
  #|
  #|mc:OrganizationalRole a rdfs:Class ;
  #|  rdfs:label "Organizational role" ;
  #|  rdfs:comment "A position that an Individual holds in a team or other group. Recording a position grants no permissions." .
  #|
  #|mc:User a rdfs:Class ;
  #|  rdfs:label "User" ;
  #|  rdfs:comment "A person using Mission Control, including before sign-in. Being a User grants no permissions." .
  #|
  #|mc:Account a rdfs:Class ;
  #|  rdfs:label "Account" ;
  #|  rdfs:comment "The record of one user in one instance. An Account can have verified external identities and can name one Individual. It needs neither." .
  #|
  #|mc:Principal a rdfs:Class ;
  #|  rdfs:label "Principal" ;
  #|  rdfs:comment "The actor whose permissions the system evaluates. A Principal can be a person, a service or an agent." .
  #|
  #|mc:VerifiedExternalIdentity a rdfs:Class ;
  #|  rdfs:label "Verified external identity" ;
  #|  rdfs:comment "A provider and stable user identifier that the provider verified at link time. A display name alone gives no proof." .
  #|
  #|mc:DefaultPersona a rdfs:Class ;
  #|  rdfs:label "Default persona" ;
  #|  rdfs:comment "The saved persona that sets priorities on Today when you return. It grants no permissions." .
  #|
  #|mc:ConfigDB a rdfs:Class ;
  #|  rdfs:label "Config DB" ;
  #|  rdfs:comment "The configuration database of reusable records and explicit relationships across projects in an instance." .
  #|
  #|mc:Company a rdfs:Class ;
  #|  rdfs:label "Company" ;
  #|  rdfs:comment "A business that can own products or contain groups." .
  #|
  #|mc:Organization a rdfs:Class ;
  #|  rdfs:label "Organization" ;
  #|  rdfs:comment "A group of people working toward a common purpose." .
  #|
  #|mc:Foundation a rdfs:Class ;
  #|  rdfs:label "Foundation" ;
  #|  rdfs:comment "An independent body that supports projects or communities." .
  #|
  #|mc:LineOfBusiness a rdfs:Class ;
  #|  rdfs:label "Line of Business (LOB)" ;
  #|  rdfs:comment "A business area responsible for a related set of products or services." .
  #|
  #|mc:Department a rdfs:Class ;
  #|  rdfs:label "Department" ;
  #|  rdfs:comment "A group responsible for an area of work." .
  #|
  #|mc:Team a rdfs:Class ;
  #|  rdfs:label "Team" ;
  #|  rdfs:comment "A group of people working together on shared goals." .
  #|
  #|mc:Individual a rdfs:Class ;
  #|  rdfs:label "Individual" ;
  #|  rdfs:comment "One person who can belong to a team or own a product." .
  #|
  #|mc:Resource a rdfs:Class ;
  #|  rdfs:label "Resource" ;
  #|  rdfs:comment "A documented resource managed inside a Mission Control workspace." .
  #|
  #|mc:SourceCode a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Source code" ;
  #|  rdfs:comment "Program text identified by its source, path and revision." .
  #|
  #|mc:Capability a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Product capability" ;
  #|  rdfs:comment "An outcome that a person or system can achieve with a product." .
  #|
  #|mc:KnowledgeBundle a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Knowledge Bundle" ;
  #|  rdfs:comment "An OKF knowledge bundle containing Markdown concepts, indices, and optional RDF vocabularies." .
  #|
  #|mc:Project a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Project" ;
  #|  rdfs:comment "A repository or folder registered in an instance and identified by its ProjectId URN." .
  #|
  #|mc:productAssociation a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:relation ;
  #|  rdfs:domain mc:Project ;
  #|  rdfs:range mc:Resource ;
  #|  rdfs:label "Product association" ;
  #|  rdfs:comment "A confirmed direct link from a Project to a Product, Product Suite or Component. It does not assign ownership." .
  #|
  #|mc:Product a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Product" ;
  #|  rdfs:comment "A declared product governed by a charter, optional requirements, and components." .
  #|
  #|mc:ProductSuite a rdfs:Class ;
  #|  rdfs:subClassOf mc:Product ;
  #|  rdfs:label "Product Suite" ;
  #|  rdfs:comment "A group of Products. Only its current active member Products count toward Project setup." .
  #|
  #|mc:Component a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Component" ;
  #|  rdfs:comment "A named part of a Product or Product Suite, such as a service or library." .
  #|
  #|mc:Charter a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Charter" ;
  #|  rdfs:comment "A statement of purpose defining why a product or component exists, who it serves, and what it does not do." .
  #|
  #|mc:RequirementsDocument a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Requirements Document" ;
  #|  rdfs:comment "A versioned or dated document recording requirements for a product, suite, or component." .
  #|
  #|mc:Connection a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Connection" ;
  #|  rdfs:comment "A typed dependency or runtime interaction between products or components." .
  #|
  #|mc:Effort a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Effort" ;
  #|  rdfs:comment "Work toward one goal that an actor of the workflow ledger registers and follows through its work items." .
  #|
  #|mc:Epic a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Epic" ;
  #|  rdfs:comment "An effort that is too large for one intent and divides its goal into smaller pieces of work." .
  #|
  #|mc:Sprint a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Sprint" ;
  #|  rdfs:comment "An effort with a fixed length and a goal that a team selects at the start." .
  #|
  #|mc:Spree a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Spree" ;
  #|  rdfs:comment "A short effort that completes many small pieces of related work." .
  #|
  #|mc:FeaturePush a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Feature push" ;
  #|  rdfs:comment "An effort that completes the work for one feature." .
  #|
  #|mc:Campaign a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Campaign" ;
  #|  rdfs:comment "An effort that applies one change or one improvement in many places." .
  #|
  #|mc:Workstream a rdfs:Class ;
  #|  rdfs:subClassOf mc:Effort ;
  #|  rdfs:label "Workstream" ;
  #|  rdfs:comment "An effort that continues with no planned end and groups related work, such as campaigns and epics." .
  #|
  #|mc:Milestone a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Milestone" ;
  #|  rdfs:comment "A target that a team wants to reach, with an owner, conditions and an optional target date. An Effort can contribute to it. A milestone is a target and not work." .
  #|
  #|mc:Roadmap a rdfs:Class ;
  #|  rdfs:subClassOf mc:Resource ;
  #|  rdfs:label "Roadmap" ;
  #|  rdfs:comment "An ordered list of milestones with the confidence of a team in each one." .
  #|
  #|mc:contributesTo a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:relation ;
  #|  rdfs:label "Contributes To" ;
  #|  rdfs:comment "Relates an effort or a piece of work to the larger effort or to the milestone that it helps to reach." .
  #|
  #|mc:version a rdf:Property ;
  #|  rdfs:label "Version" ;
  #|  rdfs:comment "Version label of a product, suite, component, or requirements document." .
  #|
  #|mc:versioningStrategy a rdf:Property ;
  #|  rdfs:label "Versioning Strategy" ;
  #|  rdfs:comment "Versioning scheme such as semver, calver, date, or a team-defined strategy." .
  #|
  #|mc:lifecycle a rdf:Property ;
  #|  rdfs:label "Lifecycle" ;
  #|  rdfs:comment "Lifecycle stage of a product, suite, or component such as experimental, active, or deprecated." .
  #|
  #|mc:owner a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:creator ;
  #|  rdfs:label "Owner" ;
  #|  rdfs:comment "Team or person accountable for a product, suite, or component." .
  #|
  #|mc:repository a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:source ;
  #|  rdfs:label "Repository" ;
  #|  rdfs:comment "Source code repository URL associated with a product or component." .
  #|
  #|mc:componentKind a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:type ;
  #|  rdfs:label "Component Kind" ;
  #|  rdfs:comment "Architectural kind of a component such as service, library, cli, or ui." .
  #|
  #|mc:date a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:date ;
  #|  rdfs:label "Date" ;
  #|  rdfs:comment "ISO date (YYYY-MM-DD or YYYY-MM) associated with a requirements document." .
  #|
  #|mc:hasCharter a rdf:Property ;
  #|  rdfs:label "Has Charter" ;
  #|  rdfs:comment "Relates a product, suite, or component to its charter." .
  #|
  #|mc:partOfProduct a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:isPartOf ;
  #|  rdfs:label "Part Of Product" ;
  #|  rdfs:comment "Relates a Component or requirements document to its owning Product or Product Suite." .
  #|
  #|mc:partOfSuite a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:isPartOf ;
  #|  rdfs:label "Part Of Suite" ;
  #|  rdfs:comment "Relates a product to its parent product suite." .
  #|
  #|mc:hasMemberProduct a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:hasPart ;
  #|  rdfs:label "Has Member Product" ;
  #|  rdfs:comment "Relates a product suite to a member product." .
  #|
  #|mc:hasRequirements a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:references ;
  #|  rdfs:label "Has Requirements" ;
  #|  rdfs:comment "Relates a product, suite, or component to a requirements document." .
  #|
  #|mc:dependsOn a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:requires ;
  #|  rdfs:label "Depends On" ;
  #|  rdfs:comment "Relates a product or component to another product or component it depends on." .
  #|
  #|mc:hasConnection a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:relation ;
  #|  rdfs:label "Has Connection" ;
  #|  rdfs:comment "Relates a product or component to a typed connection." .
  #|
  #|mc:connectionTarget a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:references ;
  #|  rdfs:label "Connection Target" ;
  #|  rdfs:comment "Target product or component of a typed connection." .
  #|
  #|mc:connectionRelation a rdf:Property ;
  #|  rdfs:subPropertyOf dcterms:type ;
  #|  rdfs:label "Connection Relation" ;
  #|  rdfs:comment "Verb describing the relationship of a typed connection." .
  #|
  #|mc:connectionProtocol a rdf:Property ;
  #|  rdfs:label "Connection Protocol" ;
  #|  rdfs:comment "Transport or wire protocol used by a typed connection." .
  #|

///|
/// The IRI of the built-in class of all efforts. A class that a workspace
/// declares below it is a kind of effort.
pub let effort_class_iri : String = "urn:mc:vocab#Effort"

///|
/// The names of the built-in kinds of effort that a person can write, beside
/// the labels of their classes.
let effort_kind_names : ReadOnlyArray[String] = [
  "FeaturePush", "feature-push", "feature_push",
]

///|
fn parse_intrinsic_vocabulary() -> @rdf.Dataset {
  @rdf.parse_turtle(intrinsic_vocabulary_turtle) catch {
    err =>
      abort(
        "embedded intrinsic vocabulary Turtle is invalid: \{@debug.to_string(err)}",
      )
  }
}

///|
let builtin_types_memo : Ref[@types.BuiltinVocabulary?] = Ref(None)

///|
/// The built-in classes that a workspace can extend with `rdfs:subClassOf`. A
/// declared class cannot take the name of a built-in product type, planning
/// type or kind of effort.
pub fn builtin_types() -> @types.BuiltinVocabulary {
  if builtin_types_memo.val is Some(known) {
    return known
  }
  let dataset = parse_intrinsic_vocabulary()
  let plain = @types.BuiltinVocabulary::of_dataset(dataset, reserved_names=[])
  let reserved : Array[String] = [
    ..@product.ProductDocType::names(),
    ..effort_kind_names,
  ]
  for kind in @planning.PlanningDocType::all() {
    reserved.push(kind.name())
  }
  for term in @rdf.extract_vocabulary_terms(dataset) {
    let iri = term.iri().as_str()
    if @product.ProductDocType::of_class(iri) is Some(_) ||
      plain.is_a(iri, effort_class_iri) {
      reserved.push(term.label())
    }
  }
  let known = @types.BuiltinVocabulary::of_dataset(
    dataset,
    reserved_names=reserved[:],
  )
  builtin_types_memo.val = Some(known)
  known
}

///|
let builtin_labels_memo : Ref[Map[String, String]?] = Ref(None)

///|
/// The label of a built-in class, such as `Product Suite`.
pub fn builtin_type_label(iri : String) -> String? {
  let labels = match builtin_labels_memo.val {
    Some(known) => known
    None => {
      let labels : Map[String, String] = Map([])
      for term in intrinsic_vocabulary_terms() {
        labels[term.iri().as_str()] = term.label()
      }
      builtin_labels_memo.val = Some(labels)
      labels
    }
  }
  labels.get(iri)
}

///|
/// Prefix bindings used for Turtle and JSON-LD rendering across the Data
/// Dictionary, including `mc:`, `dcterms:`, and `local:`.
pub fn dictionary_prefixes() -> Array[(String, @rdf.Iri)] {
  let base = @rdf.standard_prefixes()
  let add_prefix = (prefix : String, iri_text : String) => {
    if !base.iter().any(p => p.0 == prefix) {
      match (Some(@rdf.Iri(iri_text)) catch { _ => None }) {
        Some(iri) => base.push((prefix, iri))
        None => ()
      }
    }
  }
  add_prefix("mc", intrinsic_vocab_ns)
  add_prefix("dcterms", dcterms_ns)
  add_prefix("local", "https://mission-control.local/dict/")
  base
}

///|
/// Parses the embedded `mc:` vocabulary Turtle into a named-graph RDF dataset
/// and projects all intrinsic `VocabularyTerm` items.
pub fn intrinsic_vocabulary_terms() -> ReadOnlyArray[@rdf.VocabularyTerm] {
  let parsed = parse_intrinsic_vocabulary()
  let graph_iri = @rdf.Iri(intrinsic_graph_id) catch {
    _ => abort("intrinsic_graph_id is a valid IRI")
  }
  let graph = @rdf.GraphName::NamedGraph(graph_iri)
  let quads : Array[@rdf.Quad] = parsed
    .quads()
    .iter()
    .map(q => {
      @rdf.Quad::Quad(
        graph~,
        subject=q.subject(),
        predicate=q.predicate(),
        object=q.object(),
      )
    })
    .collect()
  @rdf.extract_vocabulary_terms(@rdf.Dataset(quads))
}

///|
/// Renders the read-only `urn:mc:dict:intrinsic` graph summary and all
/// intrinsic vocabulary concepts with `origin: Intrinsic`.
pub fn intrinsic_dictionary_entries() -> (
  @app.WireDictionaryGraph,
  Array[@app.WireDictionaryConcept],
) {
  let terms = intrinsic_vocabulary_terms()
  let prefixes = dictionary_prefixes()
  let concepts : Array[@app.WireDictionaryConcept] = []
  for term in terms {
    let triples : Array[@rdf.Triple] = term
      .to_quads()
      .iter()
      .map(q => q.triple())
      .collect()
    let ro_triples = ReadOnlyArray::from_array(triples)
    let turtle = @rdf.serialize_turtle(ro_triples, prefixes~)
    let jsonld = @rdf.serialize_jsonld(ro_triples, prefixes~)
    concepts.push({
      iri: term.iri().as_str(),
      kind: term_kind_wire(term.kind()),
      source_graph: None,
      graph_id: intrinsic_graph_id,
      graph_name: "Mission Control Intrinsic",
      origin: Intrinsic,
      access: ReadOnly,
      pref_label: term.label(),
      definition: term.definition(),
      alt_labels: term.alt_labels(),
      deprecated: term.deprecated(),
      broader: ReadOnlyArray::from_array(
        term.broader().iter().map(i => i.as_str()).collect(),
      ),
      narrower: ReadOnlyArray::from_array(
        term.narrower().iter().map(i => i.as_str()).collect(),
      ),
      related: ReadOnlyArray::from_array(
        term.related().iter().map(i => i.as_str()).collect(),
      ),
      exact_matches: [],
      different_from: [],
      builtin_ancestor: None,
      constraints: ReadOnlyArray::from_array(
        term.constraints().iter().map(c => c.summary()).collect(),
      ),
      turtle,
      jsonld,
    })
  }
  let graph : @app.WireDictionaryGraph = {
    id: intrinsic_graph_id,
    name: "Mission Control Intrinsic",
    origin: Intrinsic,
    access: ReadOnly,
    origin_path: "built-in:mc",
    concept_count: concepts.length(),
  }
  (graph, concepts)
}
