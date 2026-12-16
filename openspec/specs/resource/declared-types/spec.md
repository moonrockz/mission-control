# resource/declared-types Specification

## Purpose

Let a workspace declare a more specific type of a built-in concept in RDF, and give each resource of that type the behavior of the built-in concept with no change to the code.

```turtle
@prefix mc: <urn:mc:vocab#> .
@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
@prefix acme: <https://acme.example/terms#> .

acme:EnterpriseSuite a rdfs:Class ;
  rdfs:label "Enterprise Suite" ;
  rdfs:subClassOf mc:ProductSuite .
```

A document with `type: Enterprise Suite` then behaves as a Product Suite, and each view shows `Enterprise Suite`.

## Requirements

### Requirement: Nearest built-in ancestor
WHEN a resource has a type that the workspace declares as a direct or indirect `rdfs:subClassOf` of a built-in concept, the system SHALL give the resource the behavior of its most specific built-in ancestor.

#### Scenario: Direct subtype
- **WHEN** a workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite` and has a document with `type: Enterprise Suite`
- **THEN** the document has the behavior of a Product Suite and not only of a Product

#### Scenario: Subtype of a subtype
- **WHEN** `Regulated Suite` is a subclass of `Enterprise Suite`, and `Enterprise Suite` is a subclass of `mc:ProductSuite` in another RDF file of the workspace
- **THEN** a document with `type: Regulated Suite` has the behavior of a Product Suite

#### Scenario: Broader term is not a supertype
- **WHEN** a concept has `skos:broader` with a built-in concept and has no `rdfs:subClassOf` statement
- **THEN** a document with the name of that concept as its type gets no built-in behavior

### Requirement: Exact type stays visible
WHERE a resource has a declared subtype, the system SHALL give the IRI and the label of the exact type together with the built-in ancestor in each reply, report and view that gives the type.

#### Scenario: Reply with both types
- **WHEN** a client reads a resource of the type `Enterprise Suite`
- **THEN** the reply has the label `Enterprise Suite`, its IRI and the built-in ancestor `Product Suite`

### Requirement: Name of a declared type
The system SHALL find a declared type by its absolute IRI, character for character, or by its `rdfs:label`, `skos:prefLabel` or `skos:altLabel` without regard to the case of the letters. The system SHALL read the name of a built-in type as that built-in type, also when a workspace declares a class with the same label.

#### Scenario: Type given as an IRI
- **WHEN** a document has `type: https://acme.example/terms#EnterpriseSuite`
- **THEN** the system finds the same type as for `type: Enterprise Suite`

#### Scenario: IRIs that differ only in case
- **WHEN** a workspace declares `https://acme.example/terms#Suite` as a subclass of `mc:ProductSuite` and `https://acme.example/terms#suite` as a subclass of `mc:Component`, with different labels
- **THEN** a document with one of these IRIs as its type gets the behavior of that class only, and the system reports no ambiguity

#### Scenario: Declared class with a built-in name
- **WHEN** a workspace declares a class with the label `Product` as a subclass of `mc:Component`
- **THEN** a document with `type: Product` is a built-in Product, and the system reports the label as taken

#### Scenario: Class with no label or with more than one
- **WHEN** a class has no label, or has labels in more than one language
- **THEN** each label finds the class, and the reply shows the English label, or else the label with no language, or else the first label in character order, or else the last part of the IRI

### Requirement: Authority of the built-in hierarchy
The system SHALL take the parents of a built-in class only from the built-in vocabulary. IF an RDF file of the workspace gives a parent to a built-in class, THEN the system SHALL ignore the statement and SHALL report it with its file.

#### Scenario: Mounted file changes a built-in class
- **WHEN** a mounted bundle has the statement `mc:ProductSuite rdfs:subClassOf mc:Component` and the workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite`
- **THEN** a document with `type: Enterprise Suite` has the behavior of a Product Suite, and the report names the statement and its file

### Requirement: Order of the sources
WHEN more than one source gives parents to the same declared class, or gives the same label to different classes, the system SHALL use the source with the highest rank. The local dictionary SHALL have the highest rank, then the knowledge bundles of the workspace, then the mounts and the installed standards. The system SHALL report each ignored statement that gives a different result.

#### Scenario: Mount declares the same class
- **WHEN** the local dictionary declares `acme:EnterpriseSuite` as a subclass of `mc:ProductSuite`, and a mount declares the same IRI as a subclass of `mc:Component`
- **THEN** a document of that type has the behavior of a Product Suite, and the report names the file of the mount

#### Scenario: Two files of one rank
- **WHEN** one file of the local dictionary gives the label of a class and a different file gives its parent
- **THEN** the system uses both statements

### Requirement: Ambiguous and circular declarations
IF a type name matches two declared classes of the same rank, or its ancestors form a circle, or it has two built-in ancestors of which neither is an ancestor of the other, THEN the system SHALL report the problem with the classes and their files, and SHALL give the resource no built-in behavior. The system SHALL make one report for each group of classes that are ancestors of each other.

#### Scenario: Two unrelated ancestors
- **WHEN** a class is a subclass of `mc:Product` and of `mc:Component`
- **THEN** the report names the class and both ancestors, and a document of that type is in no catalog

#### Scenario: Circle
- **WHEN** class A is a subclass of class B and class B is a subclass of class A
- **THEN** the system reports the circle one time and continues with the other types

#### Scenario: Circle in two files of one mount
- **WHEN** `a.ttl` of a mounted bundle makes A a subclass of B, and `b.ttl` of the same bundle makes B a subclass of A
- **THEN** one report names A, B, `a.ttl` and `b.ttl`

### Requirement: Limits of declared types
The system SHALL use no more than 100,000 statements about declared classes. IF the statements of a rank go over this limit, THEN the system SHALL ignore the statements of that rank and of each lower rank, SHALL keep the higher ranks, and SHALL report the limit. The system SHALL report no more than 100 problems of declared types, and SHALL give the number of the others.

#### Scenario: Mount with too many classes
- **WHEN** a mount has 200,000 subclass statements and the local dictionary declares `Enterprise Suite`
- **THEN** a document with `type: Enterprise Suite` is a Product Suite, and the report names the limit

#### Scenario: Deep and dense hierarchies
- **WHEN** the workspace has a chain of 10,000 classes below `mc:Product`, or 10,000 classes that each have ten parents
- **THEN** the system finds the built-in ancestor of each class and does not stop with an error

### Requirement: Unknown types are kept
IF a resource has a type that the system cannot relate to a built-in concept, THEN the system SHALL keep the resource and its type text unchanged and SHALL treat it as a resource with no built-in behavior.

#### Scenario: Declaration is removed
- **WHEN** a user deletes the RDF file that declares `Enterprise Suite`
- **THEN** the document stays in its bundle with `type: Enterprise Suite`, and the catalog does not list it as a suite

### Requirement: One source of declarations
The system SHALL read declared types from the RDF files that the data dictionary of the workspace reads. WHEN one of these files changes, the next answer SHALL use the new declarations.

#### Scenario: New declaration without a restart
- **WHEN** a user adds the declaration of `Enterprise Suite` while the server runs and reads the catalog again
- **THEN** the document with that type is in the catalog

### Requirement: Built-in rules hold for subtypes
WHERE a rule of a built-in type is active, the system SHALL apply the rule to a resource of a declared subtype with the severity that the rule has for the built-in type in that workspace. A declaration in RDF SHALL NOT turn a rule on or off and SHALL NOT change its severity.

#### Scenario: Subtype without a charter
- **WHEN** a document with `type: Enterprise Suite` has no charter
- **THEN** validation with the product profile reports `product-missing-charter` with the severity that a Product Suite gets

#### Scenario: Rule that the workspace turned off
- **WHEN** the workspace turns off `product-missing-charter`
- **THEN** validation reports it for no Product Suite and for no document with `type: Enterprise Suite`
