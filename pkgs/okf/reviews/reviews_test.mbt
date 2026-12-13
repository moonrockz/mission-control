// Unit tests for `pkgs/okf/reviews` smart constructors and core invariants.

///|
test "review smart constructors reject empty strings and control characters" {
  let empty_actor = try {
    let _ = @reviews.ActorId("   ")
    false
  } catch {
    EmptyReviewValue(field="actor_id") => true
    _ => false
  }
  assert_true(empty_actor)

  let ctrl_key = try {
    let _ = @reviews.IdempotencyKey("k1\n")
    false
  } catch {
    InvalidReviewValue(field="idempotency_key", ..) => true
    _ => false
  }
  assert_true(ctrl_key)

  let empty_proof = try {
    let _ = @reviews.ProofRef("")
    false
  } catch {
    EmptyReviewValue(field="proof_ref") => true
    _ => false
  }
  assert_true(empty_proof)

  assert_eq(@reviews.ActorId("  ada  ").to_string(), "ada")
  assert_eq(@reviews.ProofRef("iso-1").to_string(), "iso-1")
}
