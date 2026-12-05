///|
/// Raised when raw text or random bytes cannot form an 8-digit access code.
/// It never contains the candidate code text.
#derive(Eq, Debug)
pub(all) suberror AccessCodeError {
  /// The random input had fewer than 32 bytes.
  TooFewBytes(Int32)
  /// The input text did not contain 8 decimal digits (after optional `-` or spaces).
  InvalidFormat
}

///|
/// A short-lived 8-digit numeric access code formatted as `XXXX-XXXX` for
/// browser reconnection.
///
/// Like `Secret`, an access code has no `Show` and no JSON form, and its debug
/// representation is always `<access-code>` so logs or test failures never
/// disclose it.
struct AccessCode {
  /// Exactly 8 ASCII digits (`'0'`..`'9'`).
  digits : String
}

///|
/// Number of digits in a reconnect access code.
let access_code_digits : Int32 = 8

///|
/// How long an issued access code remains valid: 5 minutes.
pub let access_code_life_seconds : Int32 = 300

///|
let access_code_life_millis : Int64 = 300_000L

///|
/// Maximum consecutive failed redemption attempts before active codes are
/// invalidated to prevent guessing.
let access_code_max_failures : Int32 = 5

///|
/// Builds an 8-digit access code from 32 or more cryptographically random bytes.
/// Each digit consumes 4 bytes (`u32 % 10`) so modulo bias is below 1e-9.
pub fn AccessCode::of_bytes(bytes : Bytes) -> AccessCode raise AccessCodeError {
  guard bytes.length() >= 32 else { raise TooFewBytes(bytes.length()) }
  let buf = StringBuilder()
  for i = 0; i < access_code_digits; i = i + 1 {
    let base = i * 4
    let word : UInt32 = (bytes[base].to_uint() << 24) |
      (bytes[base + 1].to_uint() << 16) |
      (bytes[base + 2].to_uint() << 8) |
      bytes[base + 3].to_uint()
    let digit = (word % 10U).reinterpret_as_int()
    buf.write_char(Int32::unsafe_to_char(48 + digit))
  }
  { digits: buf.to_string(), }
}

///|
/// Parses an 8-digit access code from user input, allowing optional hyphens
/// (`-`) and ASCII whitespace separators such as `4829-1037` or `4829 1037`.
pub fn AccessCode::AccessCode(
  text : String,
) -> AccessCode raise AccessCodeError {
  let buf = StringBuilder()
  let mut count = 0
  for ch in text {
    if ch is ('0'..<='9') {
      buf.write_char(ch)
      count = count + 1
    } else if ch == '-' || ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      continue
    } else {
      raise InvalidFormat
    }
  }
  guard count == access_code_digits else { raise InvalidFormat }
  { digits: buf.to_string(), }
}

///|
/// Returns the formatted `XXXX-XXXX` code for display or clipboard copy.
pub fn AccessCode::to_text(self : AccessCode) -> String {
  let first = self.digits[:4].to_owned()
  let second = self.digits[4:].to_owned()
  "\{first}-\{second}"
}

///|
/// Returns the unformatted 8-digit string (`XXXXXXXX`).
pub fn AccessCode::compact(self : AccessCode) -> String {
  self.digits
}

///|
/// Constant-time equality comparison against another `AccessCode`.
pub fn AccessCode::matches(self : AccessCode, other : AccessCode) -> Bool {
  let mut difference = 0
  for i in 0..<access_code_digits {
    difference = difference |
      (
        self.digits.code_unit_at(i).to_int() ^
        other.digits.code_unit_at(i).to_int()
      )
  }
  difference == 0
}

///|
pub impl Eq for AccessCode with fn equal(self, other) {
  self.matches(other)
}

///|
pub impl @debug.Debug for AccessCode with fn to_repr(_self) {
  @debug.Repr::literal("<access-code>")
}

///|
#derive(Eq, Debug)
priv struct IssuedCode {
  code : AccessCode
  grant : Grant
  issued : @app.UnixMillis
}

///|
fn IssuedCode::is_live(self : IssuedCode, now : @app.UnixMillis) -> Bool {
  (now.to_int64() - self.issued.to_int64()).abs() < access_code_life_millis
}

///|
/// Outcome of attempting to redeem a short-lived reconnect access code.
#derive(Eq, Debug)
pub(all) enum AccessCodeRedeem {
  /// The code matched a live single-use grant and has been consumed.
  Redeemed(Grant, AccessCodes)
  /// No live code matched; the failure counter incremented.
  Rejected(AccessCodes)
  /// Too many failed attempts occurred; all active codes were cleared.
  LockedOut(AccessCodes)
}

///|
/// Immutable store of active single-use reconnect access codes.
#derive(Eq, Debug)
struct AccessCodes {
  codes : Array[IssuedCode]
  failed_attempts : Int32
}

///|
/// An empty store with no active codes and zero failed attempts.
pub fn AccessCodes::empty() -> AccessCodes {
  { codes: [], failed_attempts: 0, }
}

///|
/// Adds a newly issued single-use code, pruning expired codes and resetting the
/// failed-attempt counter because the local CLI just authorized a fresh code.
pub fn AccessCodes::issue(
  self : AccessCodes,
  code : AccessCode,
  grant : Grant,
  now : @app.UnixMillis,
) -> AccessCodes {
  let live = self.codes.filter(item => item.is_live(now))
  { codes: [..live, { code, grant, issued: now, }], failed_attempts: 0, }
}

///|
/// Attempts to redeem `candidate` at `now`.
///
/// A matching live code is consumed once and resets `failed_attempts`. Every
/// entry is compared so timing does not reveal which slot matched. Reaching
/// `access_code_max_failures` consecutive rejections clears all active codes.
pub fn AccessCodes::redeem(
  self : AccessCodes,
  candidate : AccessCode,
  now : @app.UnixMillis,
) -> AccessCodeRedeem {
  let mut matched_grant : Grant? = None
  let remaining : Array[IssuedCode] = []
  for item in self.codes {
    let is_match = item.code.matches(candidate)
    let live = item.is_live(now)
    if is_match && live && matched_grant is None {
      matched_grant = Some(item.grant)
    } else if live {
      remaining.push(item)
    }
  }
  match matched_grant {
    Some(grant) => Redeemed(grant, { codes: remaining, failed_attempts: 0, })
    None => {
      let next_failures = self.failed_attempts + 1
      if next_failures >= access_code_max_failures {
        LockedOut({ codes: [], failed_attempts: 0, })
      } else {
        Rejected({ codes: remaining, failed_attempts: next_failures, })
      }
    }
  }
}

///|
pub extend AccessCodeError with Eq::{not_equal, equal}

///|
pub extend AccessCodeError with @debug.Debug::{to_repr}

///|
pub extend AccessCode with Eq::{not_equal, equal}

///|
pub extend AccessCode with @debug.Debug::{to_repr}

///|
pub extend AccessCodeRedeem with Eq::{not_equal, equal}

///|
pub extend AccessCodeRedeem with @debug.Debug::{to_repr}

///|
pub extend AccessCodes with Eq::{not_equal, equal}

///|
pub extend AccessCodes with @debug.Debug::{to_repr}
