// Tests of the batched `git rev-list --parents --timestamp --stdin` parser
// and commit graph queries.

///|
fn rev_id(n : Int32) -> @app.RevisionId raise {
  @app.RevisionId::RevisionId(rev(n))
}

///|
test "rev_list_stdin deduplicates tips and appends negated base" {
  let base = rev_id(1)
  let t1 = rev_id(2)
  let t2 = rev_id(3)
  let stdin = @runs.rev_list_stdin(base, [t1, t2, t1])
  assert_eq(stdin, "\{t1}\n\{t2}\n^\{base}\n")
  assert_eq(@runs.rev_list_arguments(), [
    "rev-list", "--parents", "--timestamp", "--stdin",
  ])
}

///|
test "parse_rev_list handles empty output and CRLF line endings" {
  let empty = @runs.parse_rev_list("")
  assert_false(empty.has_merge_base(rev_id(2)))
  assert_eq(empty.non_merge_commits_in_date_order(rev_id(2)), [])
  let base = rev_id(1)
  let tip = rev_id(2)
  let graph = @runs.parse_rev_list("1796839100 \{tip} \{base}\r\n\r\n")
  assert_true(graph.has_merge_base(tip))
  assert_eq(graph.non_merge_commits_in_date_order(tip), [tip])
}

///|
test "parse_rev_list detects orphan branches and branches sharing orphan history" {
  let base = rev_id(1)
  let ok_tip = rev_id(2)
  let orphan_root = rev_id(10)
  let orphan_a = rev_id(11)
  let orphan_b = rev_id(12)
  let graph = @runs.parse_rev_list(
    "1796839200 \{ok_tip} \{base}\n" +
    "1796839300 \{orphan_a} \{orphan_root}\n" +
    "1796839400 \{orphan_b} \{orphan_root}\n" +
    "1796839100 \{orphan_root}\n",
  )
  assert_true(graph.has_merge_base(ok_tip))
  assert_false(graph.has_merge_base(orphan_root))
  assert_false(graph.has_merge_base(orphan_a))
  assert_false(graph.has_merge_base(orphan_b))
}

///|
test "branch merging an orphan into base has a merge base and keeps non-merge commits" {
  let base = rev_id(1)
  let c1 = rev_id(2)
  let orphan = rev_id(3)
  let merge = rev_id(4)
  let graph = @runs.parse_rev_list(
    "1796839400 \{merge} \{c1} \{orphan}\n" +
    "1796839300 \{c1} \{base}\n" +
    "1796839200 \{orphan}\n",
  )
  assert_true(graph.has_merge_base(merge))
  assert_eq(graph.non_merge_commits_in_date_order(merge), [c1, orphan])
}

///|
test "merge-commit-only branch has merge base but zero non-merge commits" {
  let base = rev_id(1)
  let other_base = rev_id(2)
  let merge_only = rev_id(3)
  let graph = @runs.parse_rev_list(
    "1796839500 \{merge_only} \{base} \{other_base}\n",
  )
  assert_true(graph.has_merge_base(merge_only))
  assert_eq(graph.non_merge_commits_in_date_order(merge_only), [])
}

///|
test "degenerate merge commit with duplicate parents is still treated as a merge" {
  let base = rev_id(1)
  let c1 = rev_id(2)
  let dup_merge = rev_id(3)
  let graph = @runs.parse_rev_list(
    "1796839500 \{dup_merge} \{c1} \{c1}\n1796839400 \{c1} \{base}\n",
  )
  assert_true(graph.has_merge_base(dup_merge))
  assert_eq(graph.non_merge_commits_in_date_order(dup_merge), [c1])
}

///|
test "per-branch date-order ignores blocking commits from unrelated branches" {
  // Branch 1 merges X (t=100) and Y (t=200) at M1 (t=250).
  // Branch 2 adds Z (t=50) on top of Y (t=200).
  // In a global --date-order walk of M1 and Z, X (t=100) would appear before
  // Y (t=200) because Z blocks Y. Per-branch --date-order for M1 MUST place
  // Y (t=200) before X (t=100).
  let base = rev_id(1)
  let x = rev_id(2)
  let y = rev_id(3)
  let m1 = rev_id(4)
  let z = rev_id(5)
  let graph = @runs.parse_rev_list(
    "250 \{m1} \{x} \{y}\n" +
    "100 \{x} \{base}\n" +
    "50 \{z} \{y}\n" +
    "200 \{y} \{base}\n",
  )
  assert_eq(graph.non_merge_commits_in_date_order(m1), [y, x])
  assert_eq(graph.non_merge_commits_in_date_order(z), [z, y])
}

///|
test "equal-timestamp ties follow branch-local parent order regardless of other branches" {
  // A and B share base and committer timestamp (t=100).
  // M merges A (first parent) then B (second parent) at t=200.
  // Branch Z descends from B at t=300, causing a batched `rev-list` to emit
  // Z, B, M, A (placing B ahead of A globally).
  // Per-branch `--date-order` for M MUST still return [A, B], independent of Z.
  let base = rev_id(1)
  let a = rev_id(2)
  let b = rev_id(3)
  let m = rev_id(4)
  let z = rev_id(5)
  let graph_with_z = @runs.parse_rev_list(
    "300 \{z} \{b}\n" +
    "100 \{b} \{base}\n" +
    "200 \{m} \{a} \{b}\n" +
    "100 \{a} \{base}\n",
  )
  let graph_without_z = @runs.parse_rev_list(
    "200 \{m} \{a} \{b}\n" + "100 \{a} \{base}\n" + "100 \{b} \{base}\n",
  )
  assert_eq(graph_with_z.non_merge_commits_in_date_order(m), [a, b])
  assert_eq(
    graph_with_z.non_merge_commits_in_date_order(m),
    graph_without_z.non_merge_commits_in_date_order(m),
  )
  assert_eq(graph_with_z.non_merge_commits_in_date_order(z), [z, b])
}

///|
test "stacked branches share commits cleanly and preserve topological order under clock skew" {
  // Child has older timestamp than parent (clock skew): topological order MUST
  // still emit child before parent.
  let base = rev_id(1)
  let parent = rev_id(2)
  let child = rev_id(3)
  let graph = @runs.parse_rev_list(
    "100 \{child} \{parent}\n500 \{parent} \{base}\n",
  )
  assert_eq(graph.non_merge_commits_in_date_order(child), [child, parent])
  assert_eq(graph.non_merge_commits_in_date_order(parent), [parent])
}

///|
test "parse_rev_list accepts zero and negative timestamps and rejects malformed lines" {
  let base = rev_id(1)
  let t0 = rev_id(2)
  let tneg = rev_id(3)
  let graph = @runs.parse_rev_list("0 \{t0} \{base}\n-10 \{tneg} \{base}\n")
  assert_true(graph.has_merge_base(t0))
  assert_true(graph.has_merge_base(tneg))
  for
    bad in [
      "1796839100\n",
      "not-a-time \{t0}\n",
      "1796839100 not-a-sha\n",
      "1796839100 \{t0} bad-parent\n",
      "1234567890123 \{t0}\n",
    ] {
    let refused = try {
      ignore(@runs.parse_rev_list(bad))
      false
    } catch {
      _ => true
    }
    assert_true(refused, msg=bad)
  }
}
