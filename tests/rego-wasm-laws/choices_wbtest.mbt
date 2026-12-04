///|
/// Numbers that a law turns into its domain input. Each list of numbers gives a
/// valid input, so each smaller list that the shrinker makes is valid too.
#derive(Debug)
priv struct Choices {
  numbers : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for Choices with fn arbitrary(size, state) {
  { numbers: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for Choices with fn shrink(self) {
  @shrink.Shrink::shrink(self.numbers).map(numbers => { numbers, })
}

///|
/// Reads the numbers one time, from the start. After the end, each number is 0.
priv struct Chooser {
  numbers : ReadOnlyArray[UInt32]
  mut next : Int32
}

///|
fn Choices::chooser(self : Choices) -> Chooser {
  { numbers: self.numbers, next: 0, }
}

///|
/// A number from 0 that is less than `limit`.
fn Chooser::below(self : Chooser, limit : Int32) -> Int32 {
  if self.next >= self.numbers.length() {
    return 0
  }
  let number = self.numbers[self.next]
  self.next += 1
  (number % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn Chooser::string(self : Chooser) -> String {
  let samples = [
    "", "a", "b", "key", "line\nbreak", "quote\"slash\\/", "\u{0}\u{1f}\u{7f}", "é",
    "日本語", "😀", "\u{2028}", "a/b~c",
  ]
  samples[self.below(samples.length())]
}

///|
fn Chooser::number(self : Chooser) -> @value.Decimal {
  let samples = [
    "0", "1", "-1", "7", "0.1", "-2.5", "100", "1e3", "1e-9", "2147483647", "-2147483648",
    "2147483648", "9223372036854775807", "9223372036854775808", "-9223372036854775808",
    "-9223372036854775809", "123456789012345678901234567890", "0.30000000000000004",
  ]
  @value.Decimal(samples[self.below(samples.length())]) catch {
    _ => @value.Decimal::zero()
  }
}

///|
/// A value with sets, and with object keys of each type.
fn Chooser::value(self : Chooser, depth~ : Int32 = 3) -> @value.Value {
  match self.below(if depth > 0 { 7 } else { 4 }) {
    0 => Null
    1 => Bool(self.below(2) == 1)
    2 => Number(self.number())
    3 => String(self.string())
    4 => @value.Value::array(self.values(depth - 1))
    5 => @value.Value::set(self.values(depth - 1))
    _ =>
      @value.Value::object(
        Array::makei(self.below(4), _ => {
          (self.value(depth=depth - 1), self.value(depth=depth - 1))
        }),
      )
  }
}

///|
fn Chooser::values(self : Chooser, depth : Int32) -> Array[@value.Value] {
  Array::makei(self.below(4), _ => self.value(depth~))
}

///|
/// A value that JSON text can have: no set, and only strings as object keys.
fn Chooser::json(self : Chooser, depth~ : Int32 = 3) -> @value.Value {
  match self.below(if depth > 0 { 6 } else { 4 }) {
    0 => Null
    1 => Bool(self.below(2) == 1)
    2 => Number(self.number())
    3 => String(self.string())
    4 =>
      @value.Value::array(
        Array::makei(self.below(4), _ => self.json(depth=depth - 1)),
      )
    _ => Object(self.json_object(depth=depth - 1))
  }
}

///|
fn Chooser::json_object(
  self : Chooser,
  depth~ : Int32 = 2,
) -> @value.RegoObject {
  @value.RegoObject::from_strings(
    Array::makei(self.below(4), _ => (self.string(), self.json(depth~))),
  )
}
