///|
/// The labels of two host names. Each number is one label, so each name is valid, and
/// shrinking keeps it valid.
#derive(Debug)
priv struct HostCase {
  rule : ReadOnlyArray[UInt32]
  front : ReadOnlyArray[UInt32]
}

///|
/// Short labels, so that two names often have the same end. `a.b` and `ba.b` are similar, and
/// not the same domain.
let labels : ReadOnlyArray[String] = ["a", "b", "ba", "A", "x-1", "1", "com"]

///|
/// A host name has at most 253 characters.
let max_labels : Int32 = 10

///|
impl @quickcheck.Arbitrary for HostCase with fn arbitrary(size, state) {
  let (first, rule, front) : (UInt32, Array[UInt32], Array[UInt32]) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  {
    rule: ReadOnlyArray::from_iter([first, ..rule].iter().take(max_labels)),
    front: ReadOnlyArray::from_iter(front.iter().take(max_labels)),
  }
}

///|
impl @shrink.Shrink for HostCase with fn shrink(self) {
  let rules = @shrink.Shrink::shrink(self.rule).filter(rule => !rule.is_empty())
  let fronts = @shrink.Shrink::shrink(self.front)
  rules
  .map(rule => { ..self, rule, })
  .concat(fronts.map(front => { ..self, front, }))
}

///|
fn name_of(choices : ReadOnlyArray[UInt32]) -> String {
  choices.map(choice => labels[pick(choice, labels.length())]).join(".")
}

///|
test "a rule is for its host and its subdomains, and for no similar name" {
  @expect.for_all(
    (value : HostCase) => {
      let domain = name_of(value.rule)
      let host = if value.front.is_empty() {
        domain
      } else {
        "\{name_of(value.front)}.\{domain}"
      }
      let rule = @desktop.HostRule::parse(domain)
      @expect.expect_all(s => {
        for text in [host, host.to_upper(), "\{host}."] {
          s.expect(rule.matches(@desktop.HostName(text))).to_equal(true)
        }
        // One more letter at the start of the domain is another domain.
        s.expect(rule.matches(@desktop.HostName("z\{domain}"))).to_equal(false)
        s.expect(rule.matches(@desktop.HostName("\{host}.z"))).to_equal(false)
        s
        .expect(@desktop.HostRule::parse("*").matches(@desktop.HostName(host)))
        .to_equal(true)
      })
    },
    seed=20261204UL,
    max_size=20,
  )
}

///|
test "the text of a host name is the same name" {
  @expect.for_all(
    (value : HostCase) => {
      let host = @desktop.HostName(name_of(value.rule))
      @expect.expect(@desktop.HostName(host.to_string())).to_equal(host)
    },
    seed=20261204UL,
    max_size=20,
  )
}
