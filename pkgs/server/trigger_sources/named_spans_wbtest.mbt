///|
test "all registry names resolve to the offset on both sides of each transition" {
  let names = @tz.Tz::all_names()
  @expect.expect(names.length()).to_equal(597)
  for name in names {
    guard named_spans(name) is Some(spans) else { fail("missing " + name) }
    for i, entry in spans.rest_compact {
      @expect.expect(stored_offset(spans, entry.0 - 1L)).to_equal(
        spans.offset_at(i),
      )
      @expect.expect(stored_offset(spans, entry.0)).to_equal(
        spans.offset_at(i + 1),
      )
    }
  }
}

///|
/// Keep the original enum comparison out of native compilation, including tests.
#cfg(target="wasm")
test "every IANA name and alias selects the same table as chrono_tz" {
  for name in @tz.Tz::all_names() {
    guard @tz.Tz::from_str(name) is Some(region) &&
      named_spans(name) is Some(spans) &&
      physical_equal(spans, region.timespans()) else {
      fail("wrong transition table for " + name)
    }
  }
}
