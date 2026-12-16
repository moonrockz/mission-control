// The scenarios of `resource/declared-types` for the pure index.

///|
let prefixes : String =
  #|@prefix mc: <urn:mc:vocab#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
  #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  #|@prefix acme: <https://acme.example/terms#> .
  #|

///|
let mc : String = "urn:mc:vocab#"

///|
let acme : String = "https://acme.example/terms#"

///|
fn builtins() -> @types.BuiltinVocabulary raise {
  let vocabulary = prefixes +
    (
      #|mc:Resource a rdfs:Class .
      #|mc:Product a rdfs:Class ; rdfs:subClassOf mc:Resource .
      #|mc:ProductSuite a rdfs:Class ; rdfs:subClassOf mc:Product .
      #|mc:Component a rdfs:Class ; rdfs:subClassOf mc:Resource .
      #|
    )
  @types.BuiltinVocabulary::of_dataset(@rdf.parse_turtle(vocabulary), reserved_names=[
    "Product", "Product Suite", "Component",
  ])
}

///|
fn file(
  turtle : String,
  rank~ : @types.SourceRank = LocalDictionary,
  name~ : String = "terms.ttl",
) -> @types.ClassStatements raise {
  @types.ClassStatements::of_dataset(
    @rdf.parse_turtle(prefixes + turtle),
    rank~,
    file=name,
  )
}

///|
fn index_of(
  files : Array[@types.ClassStatements],
  limit~ : Int32 = @types.max_class_statements,
) -> @types.TypeIndex raise {
  @types.TypeIndex(builtins=builtins(), files~, limit~)
}

///|
fn ancestor(index : @types.TypeIndex, text : String) -> String? {
  index.resolve(text).map(t => t.ancestor())
}

///|
let suite_turtle : String =
  #|acme:EnterpriseSuite a rdfs:Class ;
  #|  rdfs:label "Enterprise Suite" ;
  #|  skos:altLabel "Portfolio" ;
  #|  rdfs:subClassOf mc:ProductSuite .
  #|

///|
test "a direct subtype has the most specific built-in ancestor" {
  let index = index_of([file(suite_turtle)])
  guard index.resolve("Enterprise Suite") is Some(found) else {
    fail("not found")
  }
  assert_eq(found.iri(), acme + "EnterpriseSuite")
  assert_eq(found.label(), "Enterprise Suite")
  assert_eq(found.ancestor(), mc + "ProductSuite")
  assert_eq(index.problems().length(), 0)
}

///|
test "a subtype of a subtype in a different file has the same ancestor" {
  let index = index_of([
    file(suite_turtle, name="a.ttl"),
    file(
      (
        #|acme:RegulatedSuite rdfs:subClassOf acme:EnterpriseSuite ;
        #|  rdfs:label "Regulated Suite" .
      ),
      name="b.ttl",
    ),
  ])
  assert_eq(ancestor(index, "Regulated Suite"), Some(mc + "ProductSuite"))
}

///|
test "a name is a label without regard to case, or an exact IRI" {
  let index = index_of([
    file(
      suite_turtle +
      (
        #|acme:Suite rdfs:subClassOf mc:ProductSuite ; rdfs:label "Big Suite" .
        #|acme:suite rdfs:subClassOf mc:Component ; rdfs:label "Small Suite" .
      ),
    ),
  ])
  assert_eq(ancestor(index, " enterprise SUITE "), Some(mc + "ProductSuite"))
  assert_eq(ancestor(index, "portfolio"), Some(mc + "ProductSuite"))
  assert_eq(
    ancestor(index, acme + "EnterpriseSuite"),
    Some(mc + "ProductSuite"),
  )
  assert_eq(ancestor(index, acme + "ENTERPRISESUITE"), None)
  assert_eq(ancestor(index, acme + "Suite"), Some(mc + "ProductSuite"))
  assert_eq(ancestor(index, acme + "suite"), Some(mc + "Component"))
  assert_eq(index.problems().length(), 0)
}

///|
test "a broader term, an unknown type and an unrelated class give nothing" {
  let index = index_of([
    file(
      suite_turtle +
      (
        #|acme:Track a skos:Concept ; skos:prefLabel "Track" ; skos:broader mc:Product .
        #|acme:Invoice a rdfs:Class ; rdfs:label "Invoice" .
      ),
    ),
  ])
  assert_eq(ancestor(index, "Track"), None)
  assert_eq(ancestor(index, "Invoice"), None)
  assert_eq(ancestor(index, "Nothing"), None)
  assert_eq(ancestor(index, ""), None)
  assert_eq(index.problems().length(), 0)
}

///|
test "an OWL restriction as a parent is not an ancestor" {
  let index = index_of([
    file(
      (
        #|acme:Suite a owl:Class ; rdfs:label "Suite" ;
        #|  rdfs:subClassOf mc:ProductSuite , [ a owl:Restriction ] .
      ),
    ),
  ])
  assert_eq(ancestor(index, "Suite"), Some(mc + "ProductSuite"))
}

///|
test "the shown label is English, then without a language, then in order" {
  let label = turtle => {
    index_of([file(turtle)]).find(acme + "S").map(t => t.label())
  }
  let base = "acme:S rdfs:subClassOf mc:Product "
  assert_eq(
    label(base + "; rdfs:label \"Suite\"@fr , \"Bundle\"@en , \"Plain\" ."),
    Some("Bundle"),
  )
  assert_eq(
    label(base + "; rdfs:label \"Suite\"@fr , \"Plain\" ."),
    Some("Plain"),
  )
  // English of a region is English.
  assert_eq(
    label(base + "; rdfs:label \"Anzug\"@de , \"Suite\"@en-GB ."),
    Some("Suite"),
  )
  assert_eq(
    label(base + "; rdfs:label \"Zett\"@de , \"Suite\"@fr ."),
    Some("Suite"),
  )
  assert_eq(
    label(base + "; skos:altLabel \"Alias\"@en ; rdfs:label \"Nom\"@fr ."),
    Some("Nom"),
  )
  assert_eq(label(base + "."), Some("S"))
}

///|
test "a built-in name stays a built-in type and the label is taken" {
  let index = index_of([
    file(
      suite_turtle +
      (
        #|acme:Thing rdfs:subClassOf mc:Component ; rdfs:label "Product" .
      ),
    ),
  ])
  assert_eq(ancestor(index, "Product"), None)
  assert_eq(ancestor(index, acme + "Thing"), Some(mc + "Component"))
  assert_eq(index.problems(), [
    LabelTaken(label="Product", class_iri=acme + "Thing", files=["terms.ttl"]),
  ])
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
}

///|
test "two classes of one rank with one label are ambiguous" {
  let index = index_of([
    file(suite_turtle, name="a.ttl"),
    file(
      (
        #|acme:Other rdfs:subClassOf mc:Component ; rdfs:label "enterprise suite" .
        #|acme:Pipe rdfs:subClassOf mc:Component ; rdfs:label "Data Pipeline" .
      ),
      name="b.ttl",
    ),
  ])
  assert_eq(ancestor(index, "Enterprise Suite"), None)
  assert_eq(index.problems(), [
    AmbiguousLabel(
      label="Enterprise Suite",
      classes=[acme + "EnterpriseSuite", acme + "Other"],
      files=["a.ttl", "b.ttl"],
    ),
  ])
  assert_eq(ancestor(index, "Data Pipeline"), Some(mc + "Component"))
}

///|
test "a circle in two files gives one report with both files" {
  let index = index_of([
    file("acme:A rdfs:subClassOf acme:B .", rank=Mount, name="m:a.ttl"),
    file("acme:B rdfs:subClassOf acme:A .", rank=Mount, name="m:b.ttl"),
    file(suite_turtle),
    // A class below a circle has no ancestor and no report of its own.
    file("acme:C rdfs:subClassOf acme:A , mc:Product ."),
  ])
  assert_eq(index.problems(), [
    Circle(classes=[acme + "A", acme + "B"], files=["m:a.ttl", "m:b.ttl"]),
  ])
  assert_eq(ancestor(index, acme + "C"), None)
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
}

///|
test "a class that is a subclass of itself is correct" {
  let index = index_of([file("acme:A rdfs:subClassOf acme:A , mc:Product .")])
  assert_eq(ancestor(index, acme + "A"), Some(mc + "Product"))
  assert_eq(index.problems().length(), 0)
}

///|
test "two unrelated built-in ancestors give no behavior and one report" {
  let index = index_of([
    file(
      suite_turtle +
      (
        #|acme:Both rdfs:subClassOf mc:Product , mc:Component ; rdfs:label "Both" .
        #|acme:Child rdfs:subClassOf acme:Both .
        #|acme:Fine rdfs:subClassOf mc:Resource , mc:Product , mc:ProductSuite .
      ),
    ),
  ])
  assert_eq(ancestor(index, "Both"), None)
  assert_eq(ancestor(index, acme + "Child"), None)
  assert_eq(ancestor(index, acme + "Fine"), Some(mc + "ProductSuite"))
  assert_eq(index.problems(), [
    UnrelatedAncestors(
      class_iri=acme + "Both",
      ancestors=[mc + "Component", mc + "Product"],
      files=["terms.ttl"],
    ),
  ])
}

///|
test "a mount cannot change the parents of a built-in class" {
  let index = index_of([
    file(suite_turtle),
    file(
      (
        #|mc:ProductSuite rdfs:subClassOf mc:Component , mc:Product , mc:Resource .
        #|mc:Product rdfs:subClassOf acme:EnterpriseSuite .
      ),
      rank=Mount,
      name="m:evil.ttl",
    ),
  ])
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
  assert_eq(index.problems(), [
    BuiltinParent(
      class_iri=mc + "Product",
      parent=acme + "EnterpriseSuite",
      file="m:evil.ttl",
    ),
    BuiltinParent(
      class_iri=mc + "ProductSuite",
      parent=mc + "Component",
      file="m:evil.ttl",
    ),
  ])
}

///|
test "a lower rank cannot change a class or a label of a higher rank" {
  let index = index_of([
    file(
      (
        #|acme:EnterpriseSuite rdfs:subClassOf mc:Component .
        #|acme:Copy rdfs:subClassOf mc:Component ; rdfs:label "Enterprise Suite" .
        #|acme:Pipe rdfs:subClassOf mc:Component ; rdfs:label "Data Pipeline" .
      ),
      rank=Mount,
      name="m:terms.ttl",
    ),
    file(suite_turtle),
  ])
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
  assert_eq(ancestor(index, "Data Pipeline"), Some(mc + "Component"))
  assert_eq(index.problems(), [
    ParentOverruled(
      class_iri=acme + "EnterpriseSuite",
      parent=mc + "Component",
      file="m:terms.ttl",
    ),
    LabelOverruled(
      label="Enterprise Suite",
      class_iri=acme + "Copy",
      used_by=acme + "EnterpriseSuite",
      files=["m:terms.ttl"],
    ),
  ])
}

///|
test "a lower rank that repeats a declaration gives no report" {
  let index = index_of([
    file(suite_turtle),
    file(suite_turtle, rank=Mount, name="m:terms.ttl"),
    file(
      "acme:EnterpriseSuite rdfs:subClassOf mc:Product .",
      rank=WorkspaceBundle,
      name="kb/terms.ttl",
    ),
  ])
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
  assert_eq(index.problems().length(), 0)
}

///|
test "two files of one rank add to each other" {
  let index = index_of([
    file("acme:S rdfs:label \"Suite of suites\" .", name="labels.ttl"),
    file("acme:S rdfs:subClassOf mc:ProductSuite .", name="classes.ttl"),
  ])
  assert_eq(ancestor(index, "Suite of suites"), Some(mc + "ProductSuite"))
}

///|
test "a rank over the limit is dropped with the ranks below it" {
  let index = index_of(
    [
      file(suite_turtle),
      file(
        (
          #|acme:A rdfs:subClassOf mc:Product .
          #|acme:B rdfs:subClassOf mc:Product .
        ),
        rank=Mount,
        name="m:a.ttl",
      ),
    ],
    limit=5,
  )
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
  assert_eq(ancestor(index, acme + "A"), None)
  assert_eq(index.problems(), [TooManyStatements(rank=Mount, limit=5)])
}

///|
test "labels of terms that are not classes do not count for the limit" {
  let glossary = StringBuilder()
  for i in 0..<50 {
    glossary.write_string(
      "acme:t\{i} a skos:Concept ; skos:prefLabel \"Term \{i}\" .\n",
    )
  }
  let index = index_of([file(suite_turtle + glossary.to_string())], limit=4)
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
}

///|
test "labels count for the limit when a lower rank makes their class" {
  // Four statements about the suite and three labels of `acme:A`.
  let labels = file(
    suite_turtle +
    (
      #|acme:A rdfs:label "A" ; skos:altLabel "First", "Primary" .
    ),
  )
  let parent = file(
    "acme:A rdfs:subClassOf mc:Product .",
    rank=Mount,
    name="m:a.ttl",
  )
  let complete = index_of([labels, parent], limit=8)
  assert_eq(complete.problems(), [])
  assert_eq(ancestor(complete, "Primary"), Some(mc + "Product"))
  let dropped = index_of([labels, parent], limit=7)
  assert_eq(dropped.problems(), [TooManyStatements(rank=Mount, limit=7)])
  assert_eq(ancestor(dropped, "Primary"), None)
  assert_eq(ancestor(dropped, "Enterprise Suite"), Some(mc + "ProductSuite"))
}

///|
test "a class with no parent and no label counts for the limit" {
  let turtle = StringBuilder()
  for i in 0..<5 {
    turtle.write_string("acme:t\{i} a rdfs:Class .\n")
  }
  let bare = file(turtle.to_string(), rank=Mount, name="m:bare.ttl")
  assert_eq(index_of([bare], limit=5).problems(), [])
  assert_eq(index_of([bare], limit=4).problems(), [
    TooManyStatements(rank=Mount, limit=4),
  ])
}

///|
test "a source that cannot be read is the first problem" {
  let circle = file(
    "acme:A rdfs:subClassOf acme:B . acme:B rdfs:subClassOf acme:A .",
  )
  let index = @types.TypeIndex(builtins=builtins(), files=[circle], unread=[
    "b.ttl: cannot read", "a.ttl: cannot read",
  ])
  assert_eq(index.problems().length(), 3)
  assert_eq(index.problems()[0], Unread(text="a.ttl: cannot read"))
  assert_eq(index.problems()[1], Unread(text="b.ttl: cannot read"))
  assert_eq(
    index.problems()[0].message(),
    "a.ttl: cannot read. The types that it declares are not known",
  )
  assert_true(index != index_of([circle]))
}

///|
test "the problems have a limit and the number of the others" {
  let turtle = StringBuilder()
  for i in 0..<130 {
    turtle.write_string(
      "acme:t\{i} rdfs:subClassOf mc:Product , mc:Component .\n",
    )
  }
  let index = index_of([file(turtle.to_string())])
  assert_eq(index.problems().length(), @types.max_type_problems)
  assert_eq(index.more_problems(), 30)
}

///|
test "below gives the declared types of one built-in class" {
  let index = index_of([
    file(
      suite_turtle +
      (
        #|acme:Pipe rdfs:subClassOf mc:Component .
        #|acme:App rdfs:subClassOf mc:Product .
      ),
    ),
  ])
  assert_eq(index.below(mc + "Product").map(t => t.iri()), [
    acme + "App",
    acme + "EnterpriseSuite",
  ])
  assert_eq(index.below(mc + "ProductSuite").length(), 1)
  assert_eq(@types.TypeIndex::empty().below(mc + "Product").length(), 0)
}

///|
/// The quads of a generated hierarchy. The test makes them without a Turtle
/// text, so that the time is the time of the index.
fn edges(
  count : Int32,
  parents : (Int32) -> Array[String],
) -> @types.ClassStatements raise {
  let quads : Array[@rdf.Quad] = []
  for i in 0..<count {
    let subject = @rdf.IriSubject(@rdf.Iri("\{acme}c\{i}"))
    for parent in parents(i) {
      quads.push(
        @rdf.Quad(
          graph=DefaultGraph,
          subject~,
          predicate=@rdf.Iri::rdfs_sub_class_of(),
          object=IriObject(@rdf.Iri(parent)),
        ),
      )
    }
  }
  @types.ClassStatements::of_dataset(
    @rdf.Dataset(quads),
    rank=Mount,
    file="m:generated.ttl",
  )
}

///|
/// The limit of 30 s only stops a test that hangs. It is not a speed target.
fn timed_index(generated : @types.ClassStatements) -> @types.TypeIndex raise {
  let files = [file(suite_turtle), generated]
  let start = @env.now()
  let index = index_of(files)
  let millis = @env.now() - start
  assert_true(millis < 30_000UL, msg="the index took \{millis} ms")
  assert_eq(ancestor(index, "Enterprise Suite"), Some(mc + "ProductSuite"))
  index
}

///|
test "limits: a chain of 10,000 classes" {
  let index = timed_index(
    edges(10_000, i => {
      [if i == 0 { mc + "Product" } else { "\{acme}c\{i - 1}" }]
    }),
  )
  assert_eq(ancestor(index, acme + "c9999"), Some(mc + "Product"))
  assert_eq(index.problems().length(), 0)
}

///|
test "limits: 10,000 classes with ten parents each" {
  let index = timed_index(
    edges(10_000, i => {
      if i < 10 {
        [mc + "Product"]
      } else {
        Array::makei(10, k => "\{acme}c\{i - 1 - k}")
      }
    }),
  )
  assert_eq(ancestor(index, acme + "c9999"), Some(mc + "Product"))
  assert_eq(index.problems().length(), 0)
}

///|
test "limits: one group of 2,000 classes with many circles" {
  let index = timed_index(
    edges(2_000, i => {
      Array::makei(10, k => "\{acme}c\{(i * 7 + k * 131 + 1) % 2_000}")
    }),
  )
  assert_eq(index.problems().length(), 1)
  guard index.problems()[0] is Circle(classes~, files~) else {
    fail("not a circle")
  }
  assert_true(classes.length() > 1_000)
  assert_eq(files, ["m:generated.ttl"])
}

///|
test "limits: 200,000 statements of a mount do not remove the local types" {
  let index = timed_index(
    edges(100_000, _ => [mc + "Product", mc + "ProductSuite"]),
  )
  assert_eq(index.problems(), [
    TooManyStatements(rank=Mount, limit=@types.max_class_statements),
  ])
}
