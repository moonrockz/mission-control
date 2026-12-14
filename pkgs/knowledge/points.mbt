///|
/// Why a text is not a valid points value.
#derive(Eq, Debug)
pub(all) enum PointsRule {
  /// The text is empty.
  Empty
  /// A leading or embedded sign (`+` or `-`) is not allowed.
  SignNotAllowed
  /// Scientific exponent notation (`e` or `E`) is not allowed.
  ExponentNotAllowed
  /// The text starts or ends with a decimal point (such as `.5` or `5.`).
  LeadingOrTrailingDot
  /// More than 6 digits appear after the decimal point.
  TooManyDecimalPlaces
  /// The value exceeds the maximum of 100 points.
  ExceedsMaximum
  /// The text has more digits than the decimal representation allows.
  TooManyDigits
  /// The text contains characters or structure outside the points grammar.
  InvalidSyntax
}

///|
/// Raised when constructing `Points` from a text that breaks the points rules.
#derive(Eq, Debug)
pub(all) suberror PointsError {
  InvalidPoints(text~ : String, rule~ : PointsRule)
}

///|
pub impl Show for PointsError with fn output(self, logger) {
  let InvalidPoints(text~, rule~) = self
  let preview = if text.length() > 64 {
    text[:64].to_owned() + "..."
  } else {
    text
  }
  let reason = match rule {
    Empty => "must not be empty"
    SignNotAllowed => "must not have a sign"
    ExponentNotAllowed => "must not use exponent notation"
    LeadingOrTrailingDot => "must not start or end with a decimal point"
    TooManyDecimalPlaces => "must have at most 6 decimal places"
    ExceedsMaximum => "must be at most 100"
    TooManyDigits => "has too many digits"
    InvalidSyntax => "must be digits with an optional decimal point"
  }
  logger.write_string("invalid points `\{preview}`: \{reason}")
}

///|
let max_points_decimal : @numerics.Decimal = @numerics.Decimal::from_int(100)

///|
/// A number of points. Exact. From 0 through 100, with at most 6 decimal
/// places. Has no `ToJson`; wire mappers convert it explicitly.
#derive(Eq, Compare, Hash, Debug)
struct Points {
  value : @numerics.Decimal
}

///|
/// Parses a points value from plain decimal text: one or more ASCII digits,
/// optionally followed by a decimal point and one to six ASCII digits, with
/// value at most 100.
pub fn Points::Points(text : String) -> Points raise PointsError {
  let len = text.length()
  if len == 0 {
    raise InvalidPoints(text~, rule=Empty)
  }
  let first = text.code_unit_at(0).to_int()
  if first == 0x2B || first == 0x2D {
    raise InvalidPoints(text~, rule=SignNotAllowed)
  }
  if first == 0x2E {
    raise InvalidPoints(text~, rule=LeadingOrTrailingDot)
  }
  let mut dot_pos = -1
  for i in 0..<len {
    let c = text.code_unit_at(i).to_int()
    if c >= 0x30 && c <= 0x39 {
      continue
    } else if c == 0x2E {
      if dot_pos >= 0 {
        raise InvalidPoints(text~, rule=InvalidSyntax)
      }
      dot_pos = i
    } else if c == 0x65 || c == 0x45 {
      raise InvalidPoints(text~, rule=ExponentNotAllowed)
    } else if c == 0x2B || c == 0x2D {
      raise InvalidPoints(text~, rule=SignNotAllowed)
    } else {
      raise InvalidPoints(text~, rule=InvalidSyntax)
    }
  }
  let mut total_digits = len
  if dot_pos >= 0 {
    if dot_pos == len - 1 {
      raise InvalidPoints(text~, rule=LeadingOrTrailingDot)
    }
    let frac_digits = len - dot_pos - 1
    if frac_digits > 6 {
      raise InvalidPoints(text~, rule=TooManyDecimalPlaces)
    }
    total_digits = len - 1
  }
  if total_digits > @numerics.max_digits {
    raise InvalidPoints(text~, rule=TooManyDigits)
  }
  let value = @numerics.Decimal::Decimal(text) catch {
    @numerics.TooManyDigits(..) =>
      raise InvalidPoints(text~, rule=TooManyDigits)
    _ => raise InvalidPoints(text~, rule=InvalidSyntax)
  }
  if value > max_points_decimal {
    raise InvalidPoints(text~, rule=ExceedsMaximum)
  }
  { value, }
}

///|
/// Parses a points value from a finite floating-point number (such as a TOML
/// number) through the shortest plain decimal text that represents the same
/// IEEE-754 value.
pub fn Points::from_double(n : Double) -> Points raise PointsError {
  let dec = @numerics.Decimal::from_double(n) catch {
    _ => raise InvalidPoints(text=n.to_string(), rule=InvalidSyntax)
  }
  Points::Points(dec.to_string())
}

///|
/// Zero points (`0`).
pub fn Points::zero() -> Points {
  { value: @numerics.Decimal::zero(), }
}

///|
/// True when the points value is zero.
pub fn Points::is_zero(self : Points) -> Bool {
  self.value.is_zero()
}

///|
/// True when the points value is strictly greater than zero.
pub fn Points::is_positive(self : Points) -> Bool {
  !self.value.is_zero()
}

///|
/// The exact `Decimal` value of these points.
pub fn Points::to_decimal(self : Points) -> @numerics.Decimal {
  self.value
}

///|
/// The canonical plain decimal text of these points (for example `0.5`,
/// `0.000001`, `100`).
pub fn Points::to_string(self : Points) -> String {
  self.value.to_string()
}

///|
pub impl Show for Points with fn output(self, logger) {
  logger.write_string(self.to_string())
}

///|
/// One or more part keys. Opaque: no value is empty, and a caller cannot
/// change the keys after construction.
#derive(Eq, Debug)
struct PartKeys {
  first : @view.PartKey
  rest : ReadOnlyArray[@view.PartKey]
}

///|
/// Creates a non-empty list of part keys, copying `rest` so later mutations by
/// the caller do not affect this value.
pub fn PartKeys::PartKeys(
  first : @view.PartKey,
  rest~ : ArrayView[@view.PartKey] = [],
) -> PartKeys {
  { first, rest: ReadOnlyArray::from_array(rest.to_owned()), }
}

///|
/// The first part key.
pub fn PartKeys::first(self : PartKeys) -> @view.PartKey {
  self.first
}

///|
/// The remaining part keys after `first`.
pub fn PartKeys::rest(self : PartKeys) -> ReadOnlyArray[@view.PartKey] {
  self.rest
}

///|
/// All part keys in order, as a fresh array.
pub fn PartKeys::to_array(self : PartKeys) -> Array[@view.PartKey] {
  let out : Array[@view.PartKey] = [self.first]
  for key in self.rest {
    out.push(key)
  }
  out
}

///|
/// The number of part keys (always at least 1).
pub fn PartKeys::length(self : PartKeys) -> Int32 {
  1 + self.rest.length()
}

///|
/// True when `key` is among these part keys.
pub fn PartKeys::contains(self : PartKeys, key : @view.PartKey) -> Bool {
  self.first == key || self.rest.iter().any(k => k == key)
}

///|
/// What a rule looks at in one resource.
#derive(Eq, Debug)
pub(all) enum Selection {
  /// The rule does not apply to this resource (or its part selector matched no part).
  NotSelected
  /// The rule selects the full resource as its one target.
  Resource
  /// The rule selects one or more specific parts of the resource.
  Parts(PartKeys)
}

///|
/// The selection that one scoring rule used for a resource in a validation run.
#derive(Eq, Debug)
pub struct RuleSelection {
  rule : RuleName
  selection : Selection
}

///|
pub fn RuleSelection::RuleSelection(
  rule~ : RuleName,
  selection~ : Selection,
) -> RuleSelection {
  { rule, selection, }
}

///|
pub extend RuleSelection with Eq::{not_equal, equal}

///|
pub extend RuleSelection with @debug.Debug::{to_repr}

///|
pub extend PointsRule with Eq::{not_equal, equal}

///|
pub extend PointsRule with @debug.Debug::{to_repr}

///|
pub extend PointsError with Eq::{not_equal, equal}

///|
pub extend PointsError with @debug.Debug::{to_repr}

///|
pub extend Points with Eq::{not_equal, equal}

///|
pub extend Points with Compare::{op_lt, op_le, op_ge, compare, op_gt}

///|
pub extend Points with Hash::{hash, hash_combine}

///|
pub extend Points with @debug.Debug::{to_repr}

///|
pub extend PartKeys with Eq::{not_equal, equal}

///|
pub extend PartKeys with @debug.Debug::{to_repr}

///|
pub extend Selection with Eq::{not_equal, equal}

///|
pub extend Selection with @debug.Debug::{to_repr}
