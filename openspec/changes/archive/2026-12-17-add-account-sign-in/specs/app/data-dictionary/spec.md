# Spec Delta

## ADDED Requirements

### Requirement: Documents of a declared type

WHERE a workspace declares a class below a built-in class, the Knowledge view SHALL show the declared label and the built-in type of each document that has the declared type, and SHALL find the document with a query or a type filter for either one.

#### Scenario: Find a declared type by its built-in type

- **WHEN** a workspace declares `Enterprise Suite` as a subclass of `mc:ProductSuite`, has a document of that type, and the user filters Knowledge by `Product Suite`
- **THEN** the list has the document with the labels `Enterprise Suite` and `Product Suite`

#### Scenario: A broader concept is not a built-in type

- **WHEN** a term names `mc:ProductSuite` only with `skos:broader`
- **THEN** a filter for `Product Suite` does not find a document with that term as its type