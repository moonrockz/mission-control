// The parse of `git cat-file --batch` raw byte output for reading multiple
// `tasks.md` blobs in a single Git process. This package has no I/O.

///|
/// A request to read `tasks.md` of one change at one commit.
#derive(Eq, Hash, Debug)
pub(all) struct TasksFileKey {
  commit : @app.RevisionId
  change : @app.ChangeName
}

///|
/// The arguments of `git` (with no program name) that read object contents in
/// batch mode from standard input.
pub fn cat_file_batch_arguments() -> Array[String] {
  ["cat-file", "--batch"]
}

///|
/// Standard input for `git cat-file --batch`: one `<commit>:<tasks_path>` line
/// per requested `tasks.md` file.
pub fn cat_file_batch_stdin(requests : ArrayView[TasksFileKey]) -> String {
  let buf = StringBuilder()
  for req in requests {
    buf.write_string(req.commit.to_string())
    buf.write_char(':')
    buf.write_string(tasks_path(req.change))
    buf.write_char('\n')
  }
  buf.to_string()
}

///|
/// Raised when the raw byte output of `git cat-file --batch` is malformed.
#derive(Eq, Debug)
pub(all) suberror CatFileError {
  /// A header line is missing its trailing newline or has an unexpected format.
  BadHeader(String)
  /// The stream ended before reading the declared object byte size.
  TruncatedBody(expected~ : Int32, remaining~ : Int32)
  /// An object body was not followed by the required newline separator.
  MissingTrailingNewline
  /// The number of parsed responses did not match the number of requests.
  CountMismatch(expected~ : Int32, actual~ : Int32)
}

///|
/// Parses a non-negative byte size (1 to 9 ASCII digits).
fn parse_object_size(text : StringView) -> Int32? {
  guard !text.is_empty() &&
    text.length() <= 9 &&
    text.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  Some(text.iter().fold(init=0, (sum, c) => sum * 10 + (c.to_int() - '0')))
}

///|
/// Parses the raw byte output of `git cat-file --batch` for `expected_count`
/// requests, in request order. Each `blob` object yields `Some(text)` decoded
/// lossily as UTF-8 from its exact byte slice; missing paths and non-blob
/// objects (such as a directory named `tasks.md`) yield `None`.
pub fn parse_cat_file_batch(
  data : Bytes,
  expected_count~ : Int32,
) -> Array[String?] raise CatFileError {
  let len = data.length()
  let mut pos = 0
  let results : Array[String?] = []
  while pos < len {
    let mut nl = pos
    while nl < len && data[nl] != b'\n' {
      nl += 1
    }
    guard nl < len else { raise BadHeader(@utf8.decode_lossy(data[pos:len])) }
    let header = @utf8.decode_lossy(data[pos:nl])
    pos = nl + 1
    if header.has_suffix(" missing") {
      results.push(None)
      continue
    }
    guard header.split(" ").collect() is [oid, obj_type, size_text] &&
      parse_object_size(size_text) is Some(size) else {
      raise BadHeader(header)
    }
    let _ = @app.RevisionId::RevisionId(oid.to_owned()) catch {
      _ => raise BadHeader(header)
    }
    let remaining = len - pos
    guard size <= remaining else {
      raise TruncatedBody(expected=size, remaining~)
    }
    if obj_type == "blob" {
      results.push(Some(@utf8.decode_lossy(data[pos:pos + size])))
    } else {
      results.push(None)
    }
    pos += size
    guard pos < len && data[pos] == b'\n' else { raise MissingTrailingNewline }
    pos += 1
  }
  guard results.length() == expected_count else {
    raise CountMismatch(expected=expected_count, actual=results.length())
  }
  results
}
