// The selectors of a comment on a range of text, and `select`, which makes them.

///|
/// The largest number of code points in the selected text of a range.
pub let max_exact_code_points : Int32 = 4096

///|
/// The largest number of code points in the text before or after a range.
pub let max_context_code_points : Int32 = 32

///|
/// The part of a text quote selector that broke a rule.
#derive(Eq, Debug)
pub(all) enum QuotePart {
  Exact
  Prefix
  Suffix
}

///|
pub extend QuotePart with Eq::{equal, not_equal}

///|
pub extend QuotePart with @debug.Debug::{to_repr}

///|
/// The rule that a part of a text quote selector broke.
#derive(Eq, Debug)
pub(all) enum QuoteRule {
  /// The selected text is empty.
  EmptyExact
  /// The part has more code points than its limit.
  TooLong
  /// The part has a surrogate that is not in a pair, which is not a Unicode
  /// character.
  LoneSurrogate
}

///|
pub extend QuoteRule with Eq::{equal, not_equal}

///|
pub extend QuoteRule with @debug.Debug::{to_repr}

///|
/// A text quote selector broke a rule.
#derive(Eq, Debug)
pub suberror QuoteError {
  InvalidQuote(part~ : QuotePart, rule~ : QuoteRule)
}

///|
pub extend QuoteError with Eq::{equal, not_equal}

///|
pub extend QuoteError with @debug.Debug::{to_repr}

///|
/// The `TextQuoteSelector` of the W3C Web Annotation model: the selected text
/// (`exact`) and the text immediately before (`prefix`) and after (`suffix`)
/// it.
///
/// `exact` has 1 to 4096 code points. `prefix` and `suffix` each have at most
/// 32 code points, and are empty at the start or the end of a document.
#derive(Eq, Compare, Hash, Debug)
pub struct TextQuote {
  priv exact : String
  priv prefix : String
  priv suffix : String
}

///|
pub extend TextQuote with Eq::{equal, not_equal}

///|
pub extend TextQuote with Compare::{compare}

///|
pub extend TextQuote with Hash::{hash_combine}

///|
pub extend TextQuote with @debug.Debug::{to_repr}

///|
fn has_lone_surrogate(text : String) -> Bool {
  let length = text.length()
  for index = 0; index < length; {
    let unit = text.code_unit_at(index)
    if is_high_surrogate(unit) {
      if index + 1 < length && is_low_surrogate(text.code_unit_at(index + 1)) {
        continue index + 2
      }
      return true
    }
    if is_low_surrogate(unit) {
      return true
    }
    continue index + 1
  } nobreak {
    false
  }
}

///|
fn check_quote_part(
  part : QuotePart,
  text : String,
  limit : Int32,
) -> Unit raise QuoteError {
  if has_lone_surrogate(text) {
    raise InvalidQuote(part~, rule=LoneSurrogate)
  }
  if count_code_points(text) > limit {
    raise InvalidQuote(part~, rule=TooLong)
  }
}

///|
/// Makes a text quote selector. An omitted `prefix` or `suffix` is the empty
/// text.
pub fn TextQuote::TextQuote(
  exact~ : String,
  prefix~ : String = "",
  suffix~ : String = "",
) -> TextQuote raise QuoteError {
  if exact.is_empty() {
    raise InvalidQuote(part=Exact, rule=EmptyExact)
  }
  check_quote_part(Exact, exact, max_exact_code_points)
  check_quote_part(Prefix, prefix, max_context_code_points)
  check_quote_part(Suffix, suffix, max_context_code_points)
  { exact, prefix, suffix, }
}

///|
/// The selected text.
pub fn TextQuote::exact(self : TextQuote) -> String {
  self.exact
}

///|
/// The text immediately before the selected text.
pub fn TextQuote::prefix(self : TextQuote) -> String {
  self.prefix
}

///|
/// The text immediately after the selected text.
pub fn TextQuote::suffix(self : TextQuote) -> String {
  self.suffix
}

///|
/// The selectors of a comment on a range of text: a text quote selector, which
/// is necessary, and the position of the range when the comment was written,
/// which can be absent.
///
/// The quote decides where the range is. The position only selects between
/// places with the same text (`anchor`).
#derive(Eq, Compare, Hash, Debug)
pub struct RangeSelectors {
  priv quote : TextQuote
  priv position : TextRange?
}

///|
pub extend RangeSelectors with Eq::{equal, not_equal}

///|
pub extend RangeSelectors with Compare::{compare}

///|
pub extend RangeSelectors with Hash::{hash_combine}

///|
pub extend RangeSelectors with @debug.Debug::{to_repr}

///|
/// Makes the selectors from a quote and an optional position.
pub fn RangeSelectors::RangeSelectors(
  quote~ : TextQuote,
  position? : TextRange,
) -> RangeSelectors {
  { quote, position, }
}

///|
/// The text quote selector.
pub fn RangeSelectors::quote(self : RangeSelectors) -> TextQuote {
  self.quote
}

///|
/// The position of the range when the comment was written, if the comment has it.
pub fn RangeSelectors::position(self : RangeSelectors) -> TextRange? {
  self.position
}

///|
/// The rule that a range broke for `select`.
#derive(Eq, Debug)
pub(all) enum SelectRule {
  /// The range is empty.
  EmptyRange
  /// The range has more than 4096 code points.
  RangeTooLong
  /// The range is not in the text.
  OutsideText
}

///|
pub extend SelectRule with Eq::{equal, not_equal}

///|
pub extend SelectRule with @debug.Debug::{to_repr}

///|
/// `select` cannot make selectors for a range.
#derive(Eq, Debug)
pub suberror SelectError {
  CannotSelect(range~ : TextRange, rule~ : SelectRule)
}

///|
pub extend SelectError with Eq::{equal, not_equal}

///|
pub extend SelectError with @debug.Debug::{to_repr}

///|
/// Makes the selectors for `range` of `text`: the selected text, at most 32
/// code points of text before and after it, and the position of the range.
///
/// The range has 1 to 4096 code points and is in the text.
pub fn select(
  text : DocumentText,
  range : TextRange,
) -> RangeSelectors raise SelectError {
  if range.length() == 0 {
    raise CannotSelect(range~, rule=EmptyRange)
  }
  if range.length() > max_exact_code_points {
    raise CannotSelect(range~, rule=RangeTooLong)
  }
  let total = text.length()
  if range.end() > total {
    raise CannotSelect(range~, rule=OutsideText)
  }
  let before = TextRange(
    start=if range.start() > max_context_code_points {
      range.start() - max_context_code_points
    } else {
      0
    },
    end=range.start(),
  ) catch {
    _ => abort("a range before a valid range is valid")
  }
  let after = TextRange(
    start=range.end(),
    end=if total - range.end() > max_context_code_points {
      range.end() + max_context_code_points
    } else {
      total
    },
  ) catch {
    _ => abort("a range after a valid range is valid")
  }
  let quote = TextQuote(
    exact=text.slice(range),
    prefix=text.slice(before),
    suffix=text.slice(after),
  ) catch {
    // The text of a document from a server has no lone surrogate. A `String`
    // from a different source can have one.
    _ => raise CannotSelect(range~, rule=OutsideText)
  }
  { quote, position: Some(range), }
}
