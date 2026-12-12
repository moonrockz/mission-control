///|
test "a count of one takes the singular noun" {
  assert_eq(count_text(1, "product", "products"), "1 product")
  assert_eq(count_text(1, "suite", "suites"), "1 suite")
}

///|
test "each other count takes the plural noun" {
  assert_eq(count_text(0, "product", "products"), "0 products")
  assert_eq(count_text(2, "connection", "connections"), "2 connections")
  assert_eq(count_text(-1, "component", "components"), "-1 components")
}
