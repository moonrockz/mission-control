///|
test "closed evidence values round trip and refuse unknown status names" {
  for
    fact in [
      @improvements.Fact::Budget(Commits),
      Budget(RequirementLines),
      Verdict(Continue),
      Verdict(CutScope),
      Verdict(AskOwner),
      ChecksChanged(Pending),
      ChecksChanged(Passed),
      ChecksChanged(Failed),
      ChecksChanged(Cancelled),
      ChecksChanged(Skipped),
      Outcome(Agent),
      Outcome(Item),
      Outcome(Issue),
      Outcome(Failed),
      Outcome(Unavailable),
      Outcome(Forbidden),
      Outcome(Obsolete),
      Outcome(InvalidResponse),
    ] {
    let decoded : @improvements.Fact = @json.from_json(ToJson::to_json(fact))
    assert_true(fact == decoded)
  }
  for name in ["Budget", "Verdict", "ChecksChanged", "Outcome"] {
    let bad = try {
      let _ : @improvements.Fact = @json.from_json(
        Json::object(Map::from_array([(name, Json::string("unknown"))])),
      )
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
}

///|
test "reject blank identifiers, controls and empty feedback at the wire boundary" {
  for value in ["", " ", "x\n", "\u007f"] {
    let bad = try {
      ignore(@improvements.Reference(value))
      false
    } catch {
      @improvements.InvalidReference => true
      err => raise err
    }
    assert_true(bad)
  }
  assert_eq(@improvements.Reference("work item").text, "work item")
  let bad = try {
    ignore(@improvements.Feedback(" \n"))
    false
  } catch {
    @improvements.EmptyFeedback => true
    err => raise err
  }
  assert_true(bad)
  assert_eq(@improvements.Feedback("one").text, "one")
  for j in [Json::object({ "text": "", "supporting": [] }), Json::string("bad")] {
    let bad = try {
      let _ : @improvements.Feedback = @json.from_json(j)
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
}
