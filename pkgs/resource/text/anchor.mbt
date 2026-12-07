// `anchor`, which finds the range of a comment in the text of a document again.

///|
/// The result of `anchor`.
#derive(Eq, Debug)
pub(all) enum Anchor {
  /// The range of the selected text in the text of the document at this time.
  Anchored(TextRange)
  /// The selected text is not in the text of the document.
  Orphaned
}

///|
pub extend Anchor with Eq::{equal, not_equal}

///|
pub extend Anchor with @debug.Debug::{to_repr}

///|
/// A place of the selected text: its UTF-16 start and its code point start.
priv struct Place {
  utf16 : Int32
  code_point : Int32
}

///|
/// Each place of `exact` in `text`, also the places that overlap, in the order
/// of the text.
fn places_of(text : String, exact : String) -> Array[Place] {
  let places : Array[Place] = []
  let length = text.length()
  // `walked` and `count` keep the code point position of a UTF-16 position,
  // so that the function reads the text one time.
  for from = 0, walked = 0, count = 0; from <= length; {
    match text[from:].find(exact[:]) {
      None => break
      Some(offset) => {
        let at = from + offset
        let mut walked = walked
        let mut count = count
        while walked < at {
          walked = walked + code_point_width(text, walked)
          count = count + 1
        }
        places.push({ utf16: at, code_point: count, })
        if at >= length {
          break
        }
        let next = at + code_point_width(text, at)
        continue next, next, count + 1
      }
    }
  }
  places
}

///|
fn has_context(text : String, place : Place, quote : TextQuote) -> Bool {
  let before = text[:place.utf16]
  let after = text[place.utf16 + quote.exact.length():]
  before.has_suffix(quote.prefix[:]) && after.has_prefix(quote.suffix[:])
}

///|
/// Finds the range of a comment in `text` again, from its selectors.
///
/// - The places of the selected text include places that overlap. When the
///   text has none, the result is `Orphaned`.
/// - The pool is the places with the prefix immediately before and the suffix
///   immediately after them. When no place has both, the pool is all the
///   places.
/// - The result is the place of the pool whose start is nearest to the start
///   of the position. When two are equally near, or when the selectors have
///   no position, it is the first of them in the text.
///
/// The position never anchors alone: it only selects between places that are
/// equal in their text. When two places have the same quote, prefix and
/// suffix, nothing in the comment tells them apart, and the nearest place can be
/// the wrong one after an edit.
pub fn anchor(text : DocumentText, selectors : RangeSelectors) -> Anchor {
  let source = text.as_str()
  let quote = selectors.quote
  let places = places_of(source, quote.exact)
  if places.is_empty() {
    return Orphaned
  }
  let with_context = places.filter(place => has_context(source, place, quote))
  let pool = if with_context.is_empty() { places } else { with_context }
  let target = match selectors.position {
    Some(position) => position.start()
    None => pool[0].code_point
  }
  let best = pool.fold(init=pool[0], (best, place) => {
    let distance = (place.code_point - target).abs()
    let best_distance = (best.code_point - target).abs()
    if distance < best_distance {
      place
    } else {
      best
    }
  })
  let start = best.code_point
  let end = start + count_code_points(quote.exact)
  Anchored({ start, end, })
}
