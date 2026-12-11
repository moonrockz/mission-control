// Tests of the byte-exact `git cat-file --batch` parser.

///|
fn bytes_concat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}

///|
fn blob_entry(oid : String, body : Bytes) -> Bytes {
  bytes_concat([@utf8.encode("\{oid} blob \{body.length()}\n"), body, b"\n"])
}

///|
test "cat_file_batch_stdin formats commit:tasks_path lines" {
  let c1 = @app.RevisionId::RevisionId(rev(1))
  let ch1 = @app.ChangeName::ChangeName("add-alpha")
  let ch2 = @app.ChangeName::ChangeName("café")
  let stdin = @runs.cat_file_batch_stdin([
    { commit: c1, change: ch1, },
    { commit: c1, change: ch2, },
  ])
  assert_eq(
    stdin,
    "\{c1}:openspec/changes/add-alpha/tasks.md\n\{c1}:openspec/changes/café/tasks.md\n",
  )
  assert_eq(@runs.cat_file_batch_arguments(), ["cat-file", "--batch"])
}

///|
test "parse_cat_file_batch handles empty batch" {
  assert_eq(@runs.parse_cat_file_batch(b"", expected_count=0), [])
}

///|
test "parse_cat_file_batch handles UTF-8, CRLF, empty blobs, missing paths, trees, and binary NUL bytes" {
  let oid1 = rev(1)
  let oid2 = rev(2)
  let oid3 = rev(3)
  let oid4 = rev(4)
  let utf8_crlf = @utf8.encode("- [x] café — 🚀\r\n- [ ] open\r\n")
  let binary_body = Bytes::from_array([
    b'\xff', b'\xfe', b'\x00', b'\n', b'-', b' ', b'[', b'x', b']', b' ', b'o', b'k',
    b'\n',
  ])
  let tree_body = bytes_concat([b"100644 tasks.md\x00", b"01234567890123456789"])
  let stream = bytes_concat([
    blob_entry(oid1, utf8_crlf),
    @utf8.encode("\{oid1}:openspec/changes/missing/tasks.md missing\n"),
    @utf8.encode("\{oid2} tree \{tree_body.length()}\n"),
    tree_body,
    b"\n",
    blob_entry(oid3, b""),
    blob_entry(oid4, binary_body),
  ])
  let parsed = @runs.parse_cat_file_batch(stream, expected_count=5)
  assert_eq(parsed.length(), 5)
  assert_eq(parsed[0], Some("- [x] café — 🚀\r\n- [ ] open\r\n"))
  assert_eq(parsed[1], None)
  assert_eq(parsed[2], None)
  assert_eq(parsed[3], Some(""))
  guard parsed[4] is Some(bin_text) else {
    fail("expected decoded binary text")
  }
  assert_true(bin_text.contains("- [x] ok"))
  // Verify task counting on CRLF + UTF-8 and binary-prefixed files.
  let ch = @app.ChangeName::ChangeName("add-a")
  let counts_crlf = @runs.count_tasks(ch, parsed[0])
  assert_eq((counts_crlf.ticked, counts_crlf.total), (1, 2))
  let counts_bin = @runs.count_tasks(ch, parsed[4])
  assert_eq((counts_bin.ticked, counts_bin.total), (1, 1))
}

///|
test "parse_cat_file_batch rejects malformed headers, truncation, missing newline, and count mismatch" {
  let oid = rev(1)
  // Missing header newline
  let no_nl = try {
    ignore(
      @runs.parse_cat_file_batch(
        @utf8.encode("\{oid} blob 0"),
        expected_count=1,
      ),
    )
    false
  } catch {
    @runs.BadHeader(_) => true
    _ => false
  }
  assert_true(no_nl)
  // Bad header format
  let bad_hdr = try {
    ignore(
      @runs.parse_cat_file_batch(
        @utf8.encode("not-a-sha blob 0\n\n"),
        expected_count=1,
      ),
    )
    false
  } catch {
    @runs.BadHeader(_) => true
    _ => false
  }
  assert_true(bad_hdr)
  // Truncated body
  let truncated = try {
    ignore(
      @runs.parse_cat_file_batch(
        @utf8.encode("\{oid} blob 10\nabc"),
        expected_count=1,
      ),
    )
    false
  } catch {
    @runs.TruncatedBody(expected=10, remaining=3) => true
    _ => false
  }
  assert_true(truncated)
  // Missing trailing newline after body
  let missing_trail = try {
    ignore(
      @runs.parse_cat_file_batch(
        @utf8.encode("\{oid} blob 3\nabcX"),
        expected_count=1,
      ),
    )
    false
  } catch {
    @runs.MissingTrailingNewline => true
    _ => false
  }
  assert_true(missing_trail)
  // Count mismatch
  let mismatch = try {
    ignore(@runs.parse_cat_file_batch(blob_entry(oid, b"hi"), expected_count=2))
    false
  } catch {
    @runs.CountMismatch(expected=2, actual=1) => true
    _ => false
  }
  assert_true(mismatch)
}
