// Tests for the expansion of simple internal entities.

///|
test "simple entities expand in attribute values and text, not in the DTD" {
  let text = "<!DOCTYPE r [<!ENTITY e \"E1\"><!ENTITY e \"E2\"><!ENTITY m \"<b/>\">]><r a=\"&e;\">&e;&m;&#38;&unknown;</r>"
  assert_eq(
    expand_simple_entities(text),
    "<!DOCTYPE r [<!ENTITY e \"E1\"><!ENTITY e \"E2\"><!ENTITY m \"<b/>\">]><r a=\"E1\">E1&m;&#38;&unknown;</r>",
  )
}

///|
test "a subset that the expansion does not know leaves the text as it is" {
  let texts = [
    "<!DOCTYPE r [<!ENTITY % p \"x\"><!ENTITY e \"E\">]><r>&e;</r>", "<!DOCTYPE r [%p;<!ENTITY e \"E\">]><r>&e;</r>",
    "<!DOCTYPE r [<!ENTITY e SYSTEM \"e.txt\"><!ENTITY f \"F\">]><r>&f;</r>", "<!DOCTYPE r SYSTEM \"r.dtd\"><r>&e;</r>",
    "<r>&e;</r>",
  ]
  for text in texts {
    assert_eq(expand_simple_entities(text), text)
  }
}

///|
test "an internal subset with comments, ATTLIST and an external identifier" {
  let text = "<?xml version=\"1.0\"?>\n<!-- c -->\n<!DOCTYPE r PUBLIC \"-//x//[y]//EN\" \"r.dtd\" [\n  <!-- &e; -->\n  <!ATTLIST r a CDATA \"&e;>\">\n  <!ENTITY e 'E'>\n]>\n<r>&e;</r>"
  assert_eq(
    expand_simple_entities(text),
    "<?xml version=\"1.0\"?>\n<!-- c -->\n<!DOCTYPE r PUBLIC \"-//x//[y]//EN\" \"r.dtd\" [\n  <!-- &e; -->\n  <!ATTLIST r a CDATA \"&e;>\">\n  <!ENTITY e 'E'>\n]>\n<r>E</r>",
  )
}

///|
test "an expansion over the growth limit leaves the text as it is" {
  let text = "<!DOCTYPE r [<!ENTITY e \"12345678\">]><r>&e;&e;</r>"
  // Each reference adds 8 - 3 = 5 code units.
  assert_eq(
    expand_simple_entities(text, max_growth=10),
    "<!DOCTYPE r [<!ENTITY e \"12345678\">]><r>1234567812345678</r>",
  )
  assert_eq(expand_simple_entities(text, max_growth=9), text)
}
