///|
/// A count and its noun, such as `1 product` or `3 products`. The count 1 takes
/// `singular`; each other count takes `plural`.
pub fn count_text(count : Int32, singular : String, plural : String) -> String {
  let noun = if count == 1 { singular } else { plural }
  "\{count} \{noun}"
}
