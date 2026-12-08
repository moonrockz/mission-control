///|
/// One dot-separated SemVer 2.0.0 pre-release identifier.
priv enum SemVerPreId {
  Numeric(@bigint.BigInt)
  AlphaNum(String)
}

///|
/// Strict SemVer 2.0.0 parsed value (build metadata validated and ignored for
/// precedence per SemVer 2.0.0 §10).
priv struct SemVer {
  major : @bigint.BigInt
  minor : @bigint.BigInt
  patch : @bigint.BigInt
  prerelease : Array[SemVerPreId]
}

///|
fn is_ascii_digit(c : Int32) -> Bool {
  c >= 0x30 && c <= 0x39
}

///|
fn is_semver_ident_char(c : Int32) -> Bool {
  (c >= 0x30 && c <= 0x39) ||
  (c >= 0x41 && c <= 0x5A) ||
  (c >= 0x61 && c <= 0x7A) ||
  c == 0x2D
}

///|
fn parse_semver_nonneg_int(s : String) -> @bigint.BigInt? {
  if s.is_empty() {
    return None
  }
  if s.length() > 1 && s.code_unit_at(0).to_int() == 0x30 {
    return None
  }
  let mut acc = @bigint.BigInt::from_int(0)
  let ten = @bigint.BigInt::from_int(10)
  for i in 0..<s.length() {
    let c = s.code_unit_at(i).to_int()
    if !is_ascii_digit(c) {
      return None
    }
    acc = acc * ten + @bigint.BigInt::from_int(c - 0x30)
  }
  Some(acc)
}

///|
fn parse_semver(s : String) -> SemVer? {
  if s.is_empty() {
    return None
  }
  // Split optional build metadata (`+...`)
  let without_build = match s.find("+") {
    Some(plus_idx) => {
      let build = s.unsafe_substring(start=plus_idx + 1, end=s.length())
      if build.is_empty() {
        return None
      }
      for seg_view in build.split(".") {
        let seg = seg_view.to_owned()
        if seg.is_empty() {
          return None
        }
        for i in 0..<seg.length() {
          if !is_semver_ident_char(seg.code_unit_at(i).to_int()) {
            return None
          }
        }
      }
      s.unsafe_substring(start=0, end=plus_idx)
    }
    None => s
  }
  // Split optional prerelease (`-...`)
  let (core, prerelease) = match without_build.find("-") {
    Some(dash_idx) => {
      let pre_str = without_build.unsafe_substring(
        start=dash_idx + 1,
        end=without_build.length(),
      )
      if pre_str.is_empty() {
        return None
      }
      let ids : Array[SemVerPreId] = []
      for seg_view in pre_str.split(".") {
        let seg = seg_view.to_owned()
        if seg.is_empty() {
          return None
        }
        let mut all_digits = true
        for i in 0..<seg.length() {
          let c = seg.code_unit_at(i).to_int()
          if !is_semver_ident_char(c) {
            return None
          }
          if !is_ascii_digit(c) {
            all_digits = false
          }
        }
        if all_digits {
          guard parse_semver_nonneg_int(seg) is Some(n) else { return None }
          ids.push(Numeric(n))
        } else {
          ids.push(AlphaNum(seg))
        }
      }
      (without_build.unsafe_substring(start=0, end=dash_idx), ids)
    }
    None => (without_build, [])
  }
  let parts : Array[String] = []
  for p in core.split(".") {
    parts.push(p.to_owned())
  }
  if parts.length() != 3 {
    return None
  }
  guard parse_semver_nonneg_int(parts[0]) is Some(major) else { return None }
  guard parse_semver_nonneg_int(parts[1]) is Some(minor) else { return None }
  guard parse_semver_nonneg_int(parts[2]) is Some(patch) else { return None }
  Some({ major, minor, patch, prerelease, })
}

///|
fn SemVer::compare(self : SemVer, other : SemVer) -> Int32 {
  let c_maj = self.major.compare(other.major)
  if c_maj != 0 {
    return if c_maj < 0 { -1 } else { 1 }
  }
  let c_min = self.minor.compare(other.minor)
  if c_min != 0 {
    return if c_min < 0 { -1 } else { 1 }
  }
  let c_pat = self.patch.compare(other.patch)
  if c_pat != 0 {
    return if c_pat < 0 { -1 } else { 1 }
  }
  let a_pre = self.prerelease
  let b_pre = other.prerelease
  if a_pre.is_empty() && b_pre.is_empty() {
    return 0
  }
  if a_pre.is_empty() {
    return 1
  }
  if b_pre.is_empty() {
    return -1
  }
  let min_len = if a_pre.length() < b_pre.length() {
    a_pre.length()
  } else {
    b_pre.length()
  }
  for i in 0..<min_len {
    let cmp = match (a_pre[i], b_pre[i]) {
      (Numeric(x), Numeric(y)) => x.compare(y)
      (Numeric(_), AlphaNum(_)) => -1
      (AlphaNum(_), Numeric(_)) => 1
      (AlphaNum(x), AlphaNum(y)) => x.lexical_compare(y)
    }
    if cmp != 0 {
      return if cmp < 0 { -1 } else { 1 }
    }
  }
  if a_pre.length() < b_pre.length() {
    -1
  } else if a_pre.length() > b_pre.length() {
    1
  } else {
    0
  }
}

///|
let units_max_exp : Int32 = 32768

///|

///|
priv enum UnitParseError {
  Message(String)
  DigitLimit(Int64)
}

///|
fn parse_unit_number_and_suffix(
  raw : String,
  bytes_mode : Bool,
) -> Result[(@value.Decimal, String), UnitParseError] {
  // Reject spaces anywhere in the resource string.
  for ch in raw {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      return Err(Message("spaces not allowed in resource strings"))
    }
  }
  // Strip surrounding double quotes matching OPA's `strings.Trim(s, "\"")`.
  let mut start = 0
  let mut end = raw.length()
  while start < end && raw.code_unit_at(start).to_int() == 0x22 {
    start += 1
  }
  while end > start && raw.code_unit_at(end - 1).to_int() == 0x22 {
    end -= 1
  }
  let s = raw.unsafe_substring(start~, end~)
  let n = s.length()
  if n == 0 {
    return Err(
      Message(
        if bytes_mode {
          "no byte amount provided"
        } else {
          "no amount provided"
        },
      ),
    )
  }
  // Scan numeric prefix: optional sign, digits/dots, optional scientific `e`/`E`
  // ONLY when followed by optional sign + at least one digit.
  let mut i = 0
  if i < n &&
    (s.code_unit_at(i).to_int() == 0x2B || s.code_unit_at(i).to_int() == 0x2D) {
    i += 1
  }
  let mut has_digit = false
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if is_ascii_digit(c) {
      has_digit = true
      i += 1
    } else if c == 0x2E {
      i += 1
    } else {
      break
    }
  }
  if !has_digit {
    return Err(
      Message(
        if bytes_mode {
          "no byte amount provided"
        } else {
          "no amount provided"
        },
      ),
    )
  }
  // Check for scientific notation exponent (`e`/`E` followed by optional +/- and digits).
  if i < n &&
    (s.code_unit_at(i).to_int() == 0x65 || s.code_unit_at(i).to_int() == 0x45) {
    let mut j = i + 1
    if j < n &&
      (s.code_unit_at(j).to_int() == 0x2B || s.code_unit_at(j).to_int() == 0x2D) {
      j += 1
    }
    let exp_digits_start = j
    while j < n && is_ascii_digit(s.code_unit_at(j).to_int()) {
      j += 1
    }
    if j > exp_digits_start {
      i = j
    }
  }
  let num_raw = s.unsafe_substring(start=0, end=i)
  let suffix = s.unsafe_substring(start=i, end=n)

  // Validate numeric string structure & check effective exponent bound before
  // constructing Decimal so huge mantissas/exponents fail cleanly.
  let mut p = 0
  let num_len = num_raw.length()
  let mut neg = false
  if p < num_len {
    let c0 = num_raw.code_unit_at(p).to_int()
    if c0 == 0x2D {
      neg = true
      p += 1
    } else if c0 == 0x2B {
      p += 1
    }
  }
  let int_start = p
  while p < num_len && is_ascii_digit(num_raw.code_unit_at(p).to_int()) {
    p += 1
  }
  let int_part = num_raw.unsafe_substring(start=int_start, end=p)
  let mut frac_part = ""
  if p < num_len && num_raw.code_unit_at(p).to_int() == 0x2E {
    p += 1
    let frac_start = p
    while p < num_len && is_ascii_digit(num_raw.code_unit_at(p).to_int()) {
      p += 1
    }
    frac_part = num_raw.unsafe_substring(start=frac_start, end=p)
  }
  let mut exp_val : Int64 = 0L
  if p < num_len &&
    (
      num_raw.code_unit_at(p).to_int() == 0x65 ||
      num_raw.code_unit_at(p).to_int() == 0x45
    ) {
    p += 1
    let mut exp_neg = false
    if p < num_len {
      let sc = num_raw.code_unit_at(p).to_int()
      if sc == 0x2D {
        exp_neg = true
        p += 1
      } else if sc == 0x2B {
        p += 1
      }
    }
    let mut e_acc : Int64 = 0L
    let mut overflow = false
    while p < num_len && is_ascii_digit(num_raw.code_unit_at(p).to_int()) {
      let d = (num_raw.code_unit_at(p).to_int() - 0x30).to_int64()
      if e_acc <= 1_000_000_000L {
        e_acc = e_acc * 10L + d
      } else {
        overflow = true
      }
      p += 1
    }
    if overflow || e_acc > units_max_exp.to_int64() {
      return Err(Message("exponent too large"))
    }
    exp_val = if exp_neg { -e_acc } else { e_acc }
  }
  if p != num_len || (int_part.is_empty() && frac_part.is_empty()) {
    return Err(
      Message(
        if bytes_mode {
          "could not parse byte amount to a number"
        } else {
          "could not parse amount to a number"
        },
      ),
    )
  }
  // Trim leading zeros from int_part and trailing zeros from frac_part to
  // compute exact effective exponent and prevent huge-mantissa DoS.
  let mut int_nz = 0
  while int_nz < int_part.length() &&
        int_part.code_unit_at(int_nz).to_int() == 0x30 {
    int_nz += 1
  }
  let sig_int = int_part.unsafe_substring(start=int_nz, end=int_part.length())
  let mut frac_end = frac_part.length()
  while frac_end > 0 && frac_part.code_unit_at(frac_end - 1).to_int() == 0x30 {
    frac_end -= 1
  }
  let sig_frac = frac_part.unsafe_substring(start=0, end=frac_end)
  if sig_int.is_empty() && sig_frac.is_empty() {
    return Ok((@value.Decimal::zero(), suffix))
  }
  // Effective order of magnitude = (sig_int.length() - 1) + exp_val (if sig_int non-empty),
  // or -(leading_frac_zeros + 1) + exp_val.
  let eff_exp : Int64 = if !sig_int.is_empty() {
    (sig_int.length() - 1).to_int64() + exp_val
  } else {
    let mut lz = 0
    while lz < sig_frac.length() && sig_frac.code_unit_at(lz).to_int() == 0x30 {
      lz += 1
    }
    -(lz + 1).to_int64() + exp_val
  }
  if eff_exp > units_max_exp.to_int64() || eff_exp < -units_max_exp.to_int64() {
    return Err(Message("exponent too large"))
  }
  // Build canonical Decimal text from trimmed components (leading "0" for `.5`).
  let norm = StringBuilder()
  if neg {
    norm.write_char('-')
  }
  if sig_int.is_empty() {
    norm.write_char('0')
  } else {
    norm.write_string(sig_int)
  }
  if !sig_frac.is_empty() {
    norm.write_char('.')
    norm.write_string(sig_frac)
  }
  if exp_val != 0L {
    norm.write_char('e')
    norm.write_string(exp_val.to_string())
  }
  let dec = @value.Decimal(norm.to_string()) catch {
    @value.DecimalError::TooManyDigits(digits~) =>
      return Err(DigitLimit(digits))
    _ =>
      return Err(
        Message(
          if bytes_mode {
            "could not parse byte amount to a number"
          } else {
            "could not parse amount to a number"
          },
        ),
      )
  }
  Ok((dec, suffix))
}

///|
fn unit_multiplier(suffix : String) -> @value.Decimal? {
  match suffix {
    "" => Some(@value.Decimal::one())
    "m" => Some(@value.Decimal("0.001") catch { _ => @value.Decimal::one() })
    "k" | "K" => Some(@value.Decimal::from_int64(1_000L))
    "ki" | "Ki" | "KI" => Some(@value.Decimal::from_int64(1_024L))
    "M" => Some(@value.Decimal::from_int64(1_000_000L))
    "mi" | "Mi" | "MI" => Some(@value.Decimal::from_int64(1_048_576L))
    "g" | "G" => Some(@value.Decimal::from_int64(1_000_000_000L))
    "gi" | "Gi" | "GI" => Some(@value.Decimal::from_int64(1_073_741_824L))
    "t" | "T" => Some(@value.Decimal::from_int64(1_000_000_000_000L))
    "ti" | "Ti" | "TI" => Some(@value.Decimal::from_int64(1_099_511_627_776L))
    "p" | "P" => Some(@value.Decimal::from_int64(1_000_000_000_000_000L))
    "pi" | "Pi" | "PI" =>
      Some(@value.Decimal::from_int64(1_125_899_906_842_624L))
    "e" | "E" => Some(@value.Decimal::from_int64(1_000_000_000_000_000_000L))
    "ei" | "Ei" | "EI" =>
      Some(@value.Decimal::from_int64(1_152_921_504_606_846_976L))
    _ => None
  }
}

///|
fn bytes_multiplier(suffix_lower : String) -> @value.Decimal? {
  match suffix_lower {
    "" | "b" => Some(@value.Decimal::one())
    "k" | "kb" => Some(@value.Decimal::from_int64(1_000L))
    "ki" | "kib" => Some(@value.Decimal::from_int64(1_024L))
    "m" | "mb" => Some(@value.Decimal::from_int64(1_000_000L))
    "mi" | "mib" => Some(@value.Decimal::from_int64(1_048_576L))
    "g" | "gb" => Some(@value.Decimal::from_int64(1_000_000_000L))
    "gi" | "gib" => Some(@value.Decimal::from_int64(1_073_741_824L))
    "t" | "tb" => Some(@value.Decimal::from_int64(1_000_000_000_000L))
    "ti" | "tib" => Some(@value.Decimal::from_int64(1_099_511_627_776L))
    "p" | "pb" => Some(@value.Decimal::from_int64(1_000_000_000_000_000L))
    "pi" | "pib" => Some(@value.Decimal::from_int64(1_125_899_906_842_624L))
    "e" | "eb" => Some(@value.Decimal::from_int64(1_000_000_000_000_000_000L))
    "ei" | "eib" => Some(@value.Decimal::from_int64(1_152_921_504_606_846_976L))
    _ => None
  }
}

///|
fn register_semver_units_builtins(list : Array[(String, BuiltinEntry)]) -> Unit {
  add_fn(list, "semver.is_valid", 1, fn(args, _) {
    match args[0] {
      String(s) => Ok(Some(@value.Value::Bool(parse_semver(s) is Some(_))))
      _ => Ok(Some(@value.Value::Bool(false)))
    }
  })

  add_fn(list, "semver.compare", 2, fn(args, _) {
    guard args[0] is String(a_str) else {
      return Err(
        EvalFailure(name="semver.compare", message="operand 1 must be string"),
      )
    }
    guard args[1] is String(b_str) else {
      return Err(
        EvalFailure(name="semver.compare", message="operand 2 must be string"),
      )
    }
    guard parse_semver(a_str) is Some(a) else {
      return Err(
        EvalFailure(
          name="semver.compare",
          message="operand 1: string \"\{a_str}\" is not a valid SemVer",
        ),
      )
    }
    guard parse_semver(b_str) is Some(b) else {
      return Err(
        EvalFailure(
          name="semver.compare",
          message="operand 2: string \"\{b_str}\" is not a valid SemVer",
        ),
      )
    }
    Ok(Some(@value.Value::int(a.compare(b))))
  })

  add_fn(list, "units.parse", 1, fn(args, _) {
    guard args[0] is String(s) else {
      return Err(
        EvalFailure(name="units.parse", message="operand 1 must be string"),
      )
    }
    match parse_unit_number_and_suffix(s, false) {
      Err(Message(msg)) => Err(EvalFailure(name="units.parse", message=msg))
      Err(DigitLimit(digits)) => Err(DecimalLimit(name="units.parse", digits~))
      Ok((num, suffix)) =>
        match unit_multiplier(suffix) {
          Some(mult) => {
            let res = num.mul(mult) catch {
              err =>
                return Err(
                  decimal_err_to_builtin("units.parse", err, "invalid unit"),
                )
            }
            Ok(Some(@value.Value::Number(res)))
          }
          None =>
            Err(
              EvalFailure(
                name="units.parse",
                message="unknown unit \"\{suffix}\"",
              ),
            )
        }
    }
  })

  add_fn(list, "units.parse_bytes", 1, fn(args, _) {
    guard args[0] is String(s) else {
      return Err(
        EvalFailure(
          name="units.parse_bytes",
          message="operand 1 must be string",
        ),
      )
    }
    match parse_unit_number_and_suffix(s, true) {
      Err(Message(msg)) =>
        Err(EvalFailure(name="units.parse_bytes", message=msg))
      Err(DigitLimit(digits)) =>
        Err(DecimalLimit(name="units.parse_bytes", digits~))
      Ok((num, suffix)) =>
        match bytes_multiplier(suffix.to_lower()) {
          Some(mult) => {
            let res = num.mul(mult) catch {
              err =>
                return Err(
                  decimal_err_to_builtin(
                    "units.parse_bytes", err, "invalid unit",
                  ),
                )
            }
            Ok(Some(@value.Value::Number(res.round())))
          }
          None =>
            Err(
              EvalFailure(
                name="units.parse_bytes",
                message="unknown unit \"\{suffix}\"",
              ),
            )
        }
    }
  })
}
