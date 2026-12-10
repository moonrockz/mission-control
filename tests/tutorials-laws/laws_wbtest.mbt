///|
/// The lines of an output. The lines come from a small set, so an output often has
/// repeated lines, which a first match of `...` does not handle.
let alphabet : Array[String] = ["A", "B", "C", "", "A A", "error: B"]

///|
/// A generated output and the choices of a law: the start and the length of a run of lines
/// that the expected text changes to `...`, a line that it changes, and the line ends and
/// the spaces at the end of the lines.
#derive(Debug)
priv struct OutputCase {
  choices : ReadOnlyArray[UInt32]
  start : UInt32
  length : UInt32
  changed : UInt32
}

///|
impl @quickcheck.Arbitrary for OutputCase with fn arbitrary(size, state) {
  let (choices, start, length, changed) : (
    ReadOnlyArray[UInt32],
    UInt32,
    UInt32,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  { choices, start, length, changed, }
}

///|
impl @shrink.Shrink for OutputCase with fn shrink(self) {
  @shrink.Shrink::shrink((self.choices, self.start, self.length, self.changed)).map(parts => {
      let (choices, start, length, changed) = parts
      { choices, start, length, changed, }
    },
  )
}

///|
fn OutputCase::lines(self : OutputCase) -> Array[String] {
  self.choices
  .iter()
  .map(choice => {
    alphabet[(choice % alphabet.length().reinterpret_as_uint()).reinterpret_as_int()]
  })
  .collect()
}

///|
/// The output as a command can write it: with LF or CRLF line ends, and with spaces at the
/// end of some lines.
fn OutputCase::written(self : OutputCase) -> String {
  let out = StringBuilder()
  for i, line in self.lines() {
    let choice = self.choices[i]
    out.write_string(line)
    if choice % 7 == 3 {
      out.write_string("  ")
    }
    out.write_string(if choice % 5 == 1 { "\r\n" } else { "\n" })
  }
  out.to_string()
}

///|
/// The expected text: the lines of the output as a tutorial shows them, with the lines from
/// `start` for `length` lines changed to one line `...`.
fn OutputCase::with_wildcard(self : OutputCase) -> String {
  let lines = @support.normalize(self.written()).iter().collect()
  let n = lines.length().reinterpret_as_uint()
  let start = (self.start % (n + 1)).reinterpret_as_int()
  let rest = lines.length() - start
  let length = (self.length % (rest + 1).reinterpret_as_uint()).reinterpret_as_int()
  [..lines[:start], "...", ..lines[start + length:]].join("\n")
}

///|
/// True when an expected text matches an actual output on Linux.
fn matches(
  expected : String,
  actual : String,
  compare~ : (ReadOnlyArray[@support.ExpectedLine], ReadOnlyArray[String]) -> Bool = @support.output_matches,
) -> Bool {
  compare(
    @support.expected_lines(expected),
    @support.actual_lines(actual, Linux),
  )
}

///|
/// A comparison that takes the first match of each `...` and does not go back: a line `...`
/// takes lines up to the first line that matches the next expected line. The law of `...`
/// must find its fault.
fn first_match(
  expected : ReadOnlyArray[@support.ExpectedLine],
  actual : ReadOnlyArray[String],
) -> Bool {
  let mut j = 0
  for i in 0..<expected.length() {
    match expected[i] {
      AnyLines =>
        match expected.get(i + 1) {
          None => return true
          Some(AnyLines) => ()
          Some(next) => {
            let one = ReadOnlyArray::from_array([next][:])
            while j < actual.length() &&
                  !@support.output_matches(
                    one,
                    ReadOnlyArray::from_array([actual[j]][:]),
                  ) {
              j += 1
            }
          }
        }
      line => {
        let one = ReadOnlyArray::from_array([line][:])
        guard j < actual.length() &&
          @support.output_matches(
            one,
            ReadOnlyArray::from_array([actual[j]][:]),
          ) else {
          return false
        }
        j += 1
      }
    }
  }
  j == actual.length()
}

///|
/// The law that a run of lines changed to `...` matches, with a comparison.
fn wildcard_law(
  compare : (ReadOnlyArray[@support.ExpectedLine], ReadOnlyArray[String]) -> Bool,
) -> Unit raise {
  @expect.for_all(
    (input : OutputCase) => {
      @expect.expect(matches(input.with_wildcard(), input.written(), compare~)).to_be_true()
    },
    count=300,
    max_size=10,
    max_shrinks=200,
    seed=4207,
  )
}

///|
test "law: an expected text equal to the output matches" {
  @expect.for_all(
    (input : OutputCase) => {
      @expect.expect(matches(input.lines().join("\n"), input.written())).to_be_true()
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=4201,
  )
}

///|
test "law: a run of lines changed to `...` matches" {
  wildcard_law(@support.output_matches)
}

///|
test "law: the law of `...` finds the fault of a first match" {
  let failed = try wildcard_law(first_match) catch {
    _ => true
  } noraise {
    _ => false
  }
  @expect.expect(failed).to_be_true()
}

///|
/// The characters of a generated line. Two letters give repeated text, which a first match
/// of `...` in a line does not handle.
let letters : Array[Char] = ['a', 'b', '-']

///|
/// One line of the characters of `letters`.
fn OutputCase::line(self : OutputCase) -> String {
  let out = StringBuilder()
  for choice in self.choices {
    out.write_char(
      letters[(choice % letters.length().reinterpret_as_uint()).reinterpret_as_int()],
    )
  }
  out.to_string()
}

///|
/// The expected line: the line with the characters from `start` for `length` characters
/// changed to `...`.
fn OutputCase::with_inline_wildcard(self : OutputCase) -> String {
  let chars = self.line().to_array()
  let n = chars.length().reinterpret_as_uint()
  let start = (self.start % (n + 1)).reinterpret_as_int()
  let rest = chars.length() - start
  let length = (self.length % (rest + 1).reinterpret_as_uint()).reinterpret_as_int()
  String::from_array(chars[:start]) +
  "..." +
  String::from_array(chars[start + length:])
}

///|
/// True when the pieces of an expected line match a line, with the first match of each
/// `...` and no return. The law of `...` in a line must find its fault.
fn first_match_in_line(
  pieces : ReadOnlyArray[@support.Piece],
  text : String,
) -> Bool {
  let chars = text.to_array()
  let mut at = 0
  let mut i = 0
  let starts_with = (from : Int32, literal : String) => {
    let wanted = literal.to_array()
    from + wanted.length() <= chars.length() &&
    wanted.mapi((k, c) => chars[from + k] == c).iter().all(same => same)
  }
  while i < pieces.length() {
    match pieces[i] {
      Literal(literal) => {
        guard starts_with(at, literal) else { return false }
        at += literal.length()
        i += 1
      }
      Any =>
        match pieces.get(i + 1) {
          None => return true
          Some(Any) => i += 1
          Some(Literal(literal)) => {
            while at <= chars.length() && !starts_with(at, literal) {
              at += 1
            }
            guard at <= chars.length() else { return false }
            i += 1
          }
        }
    }
  }
  at == chars.length()
}

///|
/// A comparison of one line that takes the first match of each `...` in the line.
fn first_match_of_line(
  expected : ReadOnlyArray[@support.ExpectedLine],
  actual : ReadOnlyArray[String],
) -> Bool {
  match (expected.get(0), actual.get(0)) {
    (Some(Text(pieces)), Some(line)) if expected.length() == 1 &&
      actual.length() == 1 => first_match_in_line(pieces, line)
    _ => @support.output_matches(expected, actual)
  }
}

///|
/// The law that a run of characters of a line changed to `...` matches, with a comparison.
fn inline_wildcard_law(
  compare : (ReadOnlyArray[@support.ExpectedLine], ReadOnlyArray[String]) -> Bool,
) -> Unit raise {
  @expect.for_all(
    (input : OutputCase) => {
      @expect.expect(
        matches(input.with_inline_wildcard(), input.line(), compare~),
      ).to_be_true()
    },
    count=300,
    max_size=10,
    max_shrinks=200,
    seed=4223,
  )
}

///|
test "law: a run of characters of a line changed to `...` matches" {
  inline_wildcard_law(@support.output_matches)
}

///|
test "law: the law of `...` in a line finds the fault of a first match" {
  let failed = try inline_wildcard_law(first_match_of_line) catch {
    _ => true
  } noraise {
    _ => false
  }
  @expect.expect(failed).to_be_true()
}

///|
test "law: one changed literal line does not match" {
  @expect.for_all(
    (input : OutputCase) => {
      let lines = input.lines()
      guard !lines.is_empty() else { return }
      let k = (input.changed % lines.length().reinterpret_as_uint()).reinterpret_as_int()
      lines[k] = "Z changed"
      @expect.expect(matches(lines.join("\n"), input.written())).to_be_false()
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=4211,
  )
}

///|
test "law: the normalization gives the same text when it runs two times" {
  @expect.for_all(
    (input : OutputCase) => {
      let once = @support.normalize(input.written())
      let twice = @support.normalize(once.join("\n"))
      @expect.expect(twice).to_equal(once)
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=4219,
  )
}
