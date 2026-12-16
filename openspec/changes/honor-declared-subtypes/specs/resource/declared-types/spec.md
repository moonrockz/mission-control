# Spec Delta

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

## ADDED Requirements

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

### Requirement: Ambiguous and circular declarations
IF a type name matches two declared classes, or its ancestors form a circle, or it has two built-in ancestors of which neither is an ancestor of the other, THEN the system SHALL report the problem with the classes and their files, and SHALL give the resource no built-in behavior.

#### Scenario: Two unrelated ancestors
- **WHEN** a class is a subclass of `mc:Product` and of `mc:Component`
- **THEN** the report names the class and both ancestors, and a document of that type is in no catalog

#### Scenario: Circle
- **WHEN** class A is a subclass of class B and class B is a subclass of class A
- **THEN** the system reports the circle one time and continues with the other types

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
The system SHALL apply each rule of the built-in ancestor to a resource of a declared subtype with the same severity. A declaration in RDF SHALL NOT turn off a rule or lower its severity.

#### Scenario: Subtype without a charter
- **WHEN** a document with `type: Enterprise Suite` has no charter
- **THEN** validation reports `product-missing-charter` with the severity that a Product Suite gets
