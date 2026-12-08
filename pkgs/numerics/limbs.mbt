///|
/// Internal unsigned base-10^9 magnitude arithmetic for `Decimal`.
/// Each limb holds 9 decimal digits (`0 <= limb < 1_000_000_000`), stored
/// little-endian with no trailing zero limbs (zero is represented as `[]`).
let limb_base : UInt32 = 1000000000U

///|
let limb_base64 : UInt64 = 1000000000UL

///|
let limb_digits : Int32 = 9

///|
let small_pows10 : FixedArray[UInt32] = [
  1U, 10U, 100U, 1000U, 10000U, 100000U, 1000000U, 10000000U, 100000000U, 1000000000U,
]

///|
fn small_pow10(k : Int32) -> UInt32 {
  small_pows10[k]
}

///|
fn u32_digit_len(v : UInt32) -> Int32 {
  if v < 10U {
    1
  } else if v < 100U {
    2
  } else if v < 1000U {
    3
  } else if v < 10000U {
    4
  } else if v < 100000U {
    5
  } else if v < 1000000U {
    6
  } else if v < 10000000U {
    7
  } else if v < 100000000U {
    8
  } else {
    9
  }
}

///|
/// Exact decimal digit length of a canonical limb array. Zero has 1 digit.
fn limbs_digit_len(a : ReadOnlyArray[UInt32]) -> Int32 {
  let n = a.length()
  if n == 0 {
    1
  } else {
    (n - 1) * limb_digits + u32_digit_len(a[n - 1])
  }
}

///|
fn limbs_trim(buf : Array[UInt32]) -> ReadOnlyArray[UInt32] {
  while !buf.is_empty() && buf[buf.length() - 1] == 0U {
    ignore(buf.pop())
  }
  ReadOnlyArray::from_array(buf)
}

///|
fn limbs_from_u64(v : UInt64) -> ReadOnlyArray[UInt32] {
  if v == 0UL {
    return []
  }
  let buf : Array[UInt32] = []
  let mut cur = v
  while cur > 0UL {
    buf.push((cur % limb_base64).to_uint())
    cur = cur / limb_base64
  }
  ReadOnlyArray::from_array(buf)
}

///|
/// Compares two canonical limb arrays.
fn limbs_cmp(a : ReadOnlyArray[UInt32], b : ReadOnlyArray[UInt32]) -> Int32 {
  let la = a.length()
  let lb = b.length()
  if la != lb {
    return la.compare(lb)
  }
  let mut i = la - 1
  while i >= 0 {
    let va = a[i]
    let vb = b[i]
    if va != vb {
      return va.compare(vb)
    }
    i -= 1
  }
  0
}

///|
/// Adds two canonical limb arrays (`a + b`).
fn limbs_add(
  a : ReadOnlyArray[UInt32],
  b : ReadOnlyArray[UInt32],
) -> ReadOnlyArray[UInt32] {
  let la = a.length()
  let lb = b.length()
  if la == 0 {
    return b
  }
  if lb == 0 {
    return a
  }
  let max_len = if la > lb { la } else { lb }
  let out : Array[UInt32] = Array(capacity=max_len + 1)
  let mut carry = 0U
  for i in 0..<max_len {
    let va = if i < la { a[i] } else { 0U }
    let vb = if i < lb { b[i] } else { 0U }
    let sum = va + vb + carry
    if sum >= limb_base {
      out.push(sum - limb_base)
      carry = 1U
    } else {
      out.push(sum)
      carry = 0U
    }
  }
  if carry > 0U {
    out.push(carry)
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Adds a single limb `d` (`0 <= d < BASE`) to `a`.
fn limbs_add_u32(
  a : ReadOnlyArray[UInt32],
  d : UInt32,
) -> ReadOnlyArray[UInt32] {
  if d == 0U {
    return a
  }
  if a.is_empty() {
    return [d]
  }
  let out : Array[UInt32] = Array(capacity=a.length() + 1)
  let mut carry = d
  for i in 0..<a.length() {
    let sum = a[i] + carry
    if sum >= limb_base {
      out.push(sum - limb_base)
      carry = 1U
    } else {
      out.push(sum)
      carry = 0U
    }
  }
  if carry > 0U {
    out.push(carry)
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Subtracts canonical limb arrays (`a - b`), requiring `a >= b`.
fn limbs_sub(
  a : ReadOnlyArray[UInt32],
  b : ReadOnlyArray[UInt32],
) -> ReadOnlyArray[UInt32] {
  let la = a.length()
  let lb = b.length()
  if lb == 0 {
    return a
  }
  let out : Array[UInt32] = Array(capacity=la)
  let mut borrow = 0U
  for i in 0..<la {
    let va = a[i]
    let vb = (if i < lb { b[i] } else { 0U }) + borrow
    if va < vb {
      out.push(va + limb_base - vb)
      borrow = 1U
    } else {
      out.push(va - vb)
      borrow = 0U
    }
  }
  limbs_trim(out)
}

///|
/// Multiplies `a` by a single limb `m` (`0 <= m < BASE`).
fn limbs_mul_u32(
  a : ReadOnlyArray[UInt32],
  m : UInt32,
) -> ReadOnlyArray[UInt32] {
  if a.is_empty() || m == 0U {
    return []
  }
  if m == 1U {
    return a
  }
  let m64 = m.to_uint64()
  let out : Array[UInt32] = Array(capacity=a.length() + 1)
  let mut carry = 0UL
  for i in 0..<a.length() {
    let prod = a[i].to_uint64() * m64 + carry
    out.push((prod % limb_base64).to_uint())
    carry = prod / limb_base64
  }
  if carry > 0UL {
    out.push(carry.to_uint())
  }
  ReadOnlyArray::from_array(out)
}

///|
fn limbs_schoolbook_mul(
  a : ReadOnlyArray[UInt32],
  b : ReadOnlyArray[UInt32],
) -> ReadOnlyArray[UInt32] {
  let la = a.length()
  let lb = b.length()
  let out : Array[UInt32] = Array::make(la + lb, 0U)
  for i in 0..<la {
    let ai = a[i].to_uint64()
    if ai == 0UL {
      continue
    }
    let mut carry = 0UL
    for j in 0..<lb {
      let idx = i + j
      let prod = ai * b[j].to_uint64() + out[idx].to_uint64() + carry
      out[idx] = (prod % limb_base64).to_uint()
      carry = prod / limb_base64
    }
    if carry > 0UL {
      out[i + lb] = (out[i + lb].to_uint64() + carry).to_uint()
    }
  }
  limbs_trim(out)
}

///|
fn limbs_slice(
  a : ReadOnlyArray[UInt32],
  start : Int32,
  end : Int32,
) -> ReadOnlyArray[UInt32] {
  let hi = if end > a.length() { a.length() } else { end }
  if start >= hi {
    return []
  }
  let out : Array[UInt32] = Array(capacity=hi - start)
  for i in start..<hi {
    out.push(a[i])
  }
  limbs_trim(out)
}

///|
fn limbs_shift_words(
  a : ReadOnlyArray[UInt32],
  words : Int32,
) -> ReadOnlyArray[UInt32] {
  if a.is_empty() || words <= 0 {
    return a
  }
  let out : Array[UInt32] = Array::make(words + a.length(), 0U)
  for i in 0..<a.length() {
    out[words + i] = a[i]
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Multiplies two canonical limb arrays (Karatsuba for large operands).
fn limbs_mul(
  a : ReadOnlyArray[UInt32],
  b : ReadOnlyArray[UInt32],
) -> ReadOnlyArray[UInt32] {
  let la = a.length()
  let lb = b.length()
  if la == 0 || lb == 0 {
    return []
  }
  if la == 1 {
    return limbs_mul_u32(b, a[0])
  }
  if lb == 1 {
    return limbs_mul_u32(a, b[0])
  }
  let min_len = if la < lb { la } else { lb }
  if min_len <= 48 {
    return limbs_schoolbook_mul(a, b)
  }
  let max_len = if la > lb { la } else { lb }
  let m = max_len / 2
  let a0 = limbs_slice(a, 0, m)
  let a1 = limbs_slice(a, m, la)
  let b0 = limbs_slice(b, 0, m)
  let b1 = limbs_slice(b, m, lb)
  let z0 = limbs_mul(a0, b0)
  let z2 = limbs_mul(a1, b1)
  let z1 = limbs_sub(
    limbs_sub(limbs_mul(limbs_add(a0, a1), limbs_add(b0, b1)), z0),
    z2,
  )
  limbs_add(
    limbs_add(z0, limbs_shift_words(z1, m)),
    limbs_shift_words(z2, m * 2),
  )
}

///|
/// Multiplies `a` by `10^k` (`k >= 0`) in O(N) time.
fn limbs_shift_left_digits(
  a : ReadOnlyArray[UInt32],
  k : Int32,
) -> ReadOnlyArray[UInt32] {
  if a.is_empty() || k <= 0 {
    return a
  }
  let words = k / limb_digits
  let rem = k % limb_digits
  let scaled = if rem > 0 { limbs_mul_u32(a, small_pow10(rem)) } else { a }
  if words > 0 {
    limbs_shift_words(scaled, words)
  } else {
    scaled
  }
}

///|
/// Divides `a` by `10^k` (`k >= 0`), returning the truncated quotient in O(N)
/// time.
fn limbs_div_pow10(
  a : ReadOnlyArray[UInt32],
  k : Int32,
) -> ReadOnlyArray[UInt32] {
  if a.is_empty() || k <= 0 {
    return a
  }
  let words = k / limb_digits
  if words >= a.length() {
    return []
  }
  let rem = k % limb_digits
  let n = a.length() - words
  if rem == 0 {
    let out : Array[UInt32] = Array(capacity=n)
    for i in words..<a.length() {
      out.push(a[i])
    }
    return ReadOnlyArray::from_array(out)
  }
  let div = small_pow10(rem)
  let mul = small_pow10(limb_digits - rem)
  let out : Array[UInt32] = Array(capacity=n)
  for i in 0..<n {
    let lo_part = a[words + i] / div
    let hi_part = if words + i + 1 < a.length() {
      a[words + i + 1] % div * mul
    } else {
      0U
    }
    out.push(lo_part + hi_part)
  }
  limbs_trim(out)
}

///|
/// Reports whether `a % 10^k != 0` (`k > 0`) in O(k / 9) time.
fn limbs_has_nonzero_low_digits(a : ReadOnlyArray[UInt32], k : Int32) -> Bool {
  if a.is_empty() || k <= 0 {
    return false
  }
  let words = k / limb_digits
  let check_words = if words < a.length() { words } else { a.length() }
  for i in 0..<check_words {
    if a[i] != 0U {
      return true
    }
  }
  if words >= a.length() {
    return false
  }
  let rem = k % limb_digits
  if rem > 0 {
    a[words] % small_pow10(rem) != 0U
  } else {
    false
  }
}

///|
/// Returns the decimal digit at 0-based position `pos` (from least significant
/// digit) of `a` in O(1) time.
fn limbs_digit_at(a : ReadOnlyArray[UInt32], pos : Int32) -> UInt32 {
  if pos < 0 {
    return 0U
  }
  let word = pos / limb_digits
  if word >= a.length() {
    return 0U
  }
  let rem = pos % limb_digits
  a[word] / small_pow10(rem) % 10U
}

///|
/// Strips trailing decimal zeros from `a`, returning `(stripped, count)` in
/// O(N) time.
fn limbs_strip_trailing_zeros(
  a : ReadOnlyArray[UInt32],
) -> (ReadOnlyArray[UInt32], Int32) {
  let n = a.length()
  if n == 0 {
    return ([], 0)
  }
  let mut z = 0
  while z < n && a[z] == 0U {
    z += 1
  }
  let mut first = a[z]
  let mut r = 0
  while first % 10U == 0U {
    first = first / 10U
    r += 1
  }
  let total = z * limb_digits + r
  if total == 0 {
    return (a, 0)
  }
  (limbs_div_pow10(a, total), total)
}

///|
/// Divides `a` by a single limb `d` (`1 <= d < BASE`), returning
/// `(quotient, remainder)`.
fn limbs_div_mod_u32(
  a : ReadOnlyArray[UInt32],
  d : UInt32,
) -> (ReadOnlyArray[UInt32], UInt32) {
  let n = a.length()
  if n == 0 {
    return ([], 0U)
  }
  if d == 1U {
    return (a, 0U)
  }
  let d64 = d.to_uint64()
  let q : Array[UInt32] = Array::make(n, 0U)
  let mut rem = 0UL
  let mut i = n - 1
  while i >= 0 {
    let cur = rem * limb_base64 + a[i].to_uint64()
    q[i] = (cur / d64).to_uint()
    rem = cur % d64
    i -= 1
  }
  (limbs_trim(q), rem.to_uint())
}

///|
/// Divides canonical `u` by non-zero canonical `v` using Knuth Algorithm D in
/// base 10^9, returning `(quotient, remainder)`.
fn limbs_div_mod(
  u : ReadOnlyArray[UInt32],
  v : ReadOnlyArray[UInt32],
) -> (ReadOnlyArray[UInt32], ReadOnlyArray[UInt32]) {
  let cmp = limbs_cmp(u, v)
  if cmp < 0 {
    return ([], u)
  }
  if cmp == 0 {
    return ([1U], [])
  }
  let n = v.length()
  if n == 1 {
    let (q, r) = limbs_div_mod_u32(u, v[0])
    return (q, if r == 0U { [] } else { [r] })
  }
  let m = u.length() - n
  // Normalization factor so vn[n - 1] >= BASE / 2.
  let f = (limb_base64 / (v[n - 1].to_uint64() + 1UL)).to_uint()
  let f64 = f.to_uint64()
  let un_arr : Array[UInt32] = Array::make(u.length() + 1, 0U)
  let vn_arr : Array[UInt32] = Array::make(n, 0U)
  if f == 1U {
    for i in 0..<u.length() {
      un_arr[i] = u[i]
    }
    for i in 0..<n {
      vn_arr[i] = v[i]
    }
  } else {
    let mut carry = 0UL
    for i in 0..<u.length() {
      let prod = u[i].to_uint64() * f64 + carry
      un_arr[i] = (prod % limb_base64).to_uint()
      carry = prod / limb_base64
    }
    un_arr[u.length()] = carry.to_uint()
    let mut vcarry = 0UL
    for i in 0..<n {
      let prod = v[i].to_uint64() * f64 + vcarry
      vn_arr[i] = (prod % limb_base64).to_uint()
      vcarry = prod / limb_base64
    }
  }
  let q_arr : Array[UInt32] = Array::make(m + 1, 0U)
  let v1 = vn_arr[n - 1].to_uint64()
  let v0 = vn_arr[n - 2].to_uint64()
  let mut j = m
  while j >= 0 {
    let u2 = un_arr[j + n].to_uint64()
    let u1 = un_arr[j + n - 1].to_uint64()
    let u0 = un_arr[j + n - 2].to_uint64()
    let num2 = u2 * limb_base64 + u1
    let mut qhat = num2 / v1
    let mut rhat = num2 % v1
    if qhat >= limb_base64 {
      qhat = limb_base64 - 1UL
      rhat = num2 - qhat * v1
    }
    while rhat < limb_base64 && qhat * v0 > rhat * limb_base64 + u0 {
      qhat -= 1UL
      rhat += v1
    }
    // Multiply and subtract: un[j..=j+n] -= qhat * vn[0..<n]
    let mut borrow = 0UL
    for i in 0..<n {
      let prod = qhat * vn_arr[i].to_uint64() + borrow
      let sub = prod % limb_base64
      borrow = prod / limb_base64
      let cur = un_arr[j + i].to_uint64()
      if cur < sub {
        un_arr[j + i] = (cur + limb_base64 - sub).to_uint()
        borrow += 1UL
      } else {
        un_arr[j + i] = (cur - sub).to_uint()
      }
    }
    let top_cur = un_arr[j + n].to_uint64()
    if top_cur < borrow {
      // qhat was 1 too large: add back vn
      qhat -= 1UL
      let mut carry = 0UL
      for i in 0..<n {
        let sum = un_arr[j + i].to_uint64() + vn_arr[i].to_uint64() + carry
        if sum >= limb_base64 {
          un_arr[j + i] = (sum - limb_base64).to_uint()
          carry = 1UL
        } else {
          un_arr[j + i] = sum.to_uint()
          carry = 0UL
        }
      }
      un_arr[j + n] = (top_cur + carry - borrow).to_uint()
    } else {
      un_arr[j + n] = (top_cur - borrow).to_uint()
    }
    q_arr[j] = qhat.to_uint()
    j -= 1
  }
  // Unnormalize remainder
  let rem_slice : Array[UInt32] = Array(capacity=n)
  for i in 0..<n {
    rem_slice.push(un_arr[i])
  }
  let rem_trimmed = limbs_trim(rem_slice)
  let rem = if f == 1U {
    rem_trimmed
  } else {
    limbs_div_mod_u32(rem_trimmed, f).0
  }
  (limbs_trim(q_arr), rem)
}

///|
/// Strips all factors of 2 from a positive limb array, returning
/// `(reduced, count)`.
fn limbs_strip_twos(
  a : ReadOnlyArray[UInt32],
) -> (ReadOnlyArray[UInt32], Int32) {
  if a.is_empty() || (a[0] & 1U) == 1U {
    return (a, 0)
  }
  let chunk2 : UInt32 = 536870912U // 2^29 < 10^9
  let mut cur = a
  let mut count = 0
  while !cur.is_empty() && (cur[0] & 1U) == 0U {
    let (q, r) = limbs_div_mod_u32(cur, chunk2)
    if r == 0U {
      cur = q
      count += 29
    } else {
      let mut bits = 0
      let mut rr = r
      while (rr & 1U) == 0U {
        rr = rr >> 1
        bits += 1
      }
      let (q2, _) = limbs_div_mod_u32(cur, 1U << bits)
      cur = q2
      count += bits
      break
    }
  }
  (cur, count)
}

///|
/// Strips up to `limit` factors of 2 from a positive limb array.
fn limbs_strip_twos_capped(
  a : ReadOnlyArray[UInt32],
  limit : Int32,
) -> (ReadOnlyArray[UInt32], Int32) {
  if limit <= 0 || a.is_empty() || (a[0] & 1U) == 1U {
    return (a, 0)
  }
  let chunk2 : UInt32 = 536870912U // 2^29
  let mut cur = a
  let mut count = 0
  while count < limit && !cur.is_empty() && (cur[0] & 1U) == 0U {
    let rem_lim = limit - count
    let step = if rem_lim >= 29 { 29 } else { rem_lim }
    let divisor = if step == 29 { chunk2 } else { 1U << step }
    let (q, r) = limbs_div_mod_u32(cur, divisor)
    if r == 0U {
      cur = q
      count += step
    } else {
      let mut bits = 0
      let mut rr = r
      while bits < step && (rr & 1U) == 0U {
        rr = rr >> 1
        bits += 1
      }
      let (q2, _) = limbs_div_mod_u32(cur, 1U << bits)
      cur = q2
      count += bits
      break
    }
  }
  (cur, count)
}

///|
/// Strips all factors of 5 from a positive limb array, returning
/// `(reduced, count)`.
fn limbs_strip_fives(
  a : ReadOnlyArray[UInt32],
) -> (ReadOnlyArray[UInt32], Int32) {
  if a.is_empty() || a[0] % 5U != 0U {
    return (a, 0)
  }
  let chunk5 : UInt32 = 244140625U // 5^12 < 10^9
  let mut cur = a
  let mut count = 0
  while !cur.is_empty() && cur[0] % 5U == 0U {
    let (q, r) = limbs_div_mod_u32(cur, chunk5)
    if r == 0U {
      cur = q
      count += 12
    } else {
      let mut steps = 0
      let mut div = 1U
      let mut rr = r
      while rr % 5U == 0U {
        rr = rr / 5U
        div = div * 5U
        steps += 1
      }
      let (q2, _) = limbs_div_mod_u32(cur, div)
      cur = q2
      count += steps
      break
    }
  }
  (cur, count)
}

///|
/// Strips up to `limit` factors of 5 from a positive limb array.
fn limbs_strip_fives_capped(
  a : ReadOnlyArray[UInt32],
  limit : Int32,
) -> (ReadOnlyArray[UInt32], Int32) {
  if limit <= 0 || a.is_empty() || a[0] % 5U != 0U {
    return (a, 0)
  }
  let pow5_table : FixedArray[UInt32] = [
    1U, 5U, 25U, 125U, 625U, 3125U, 15625U, 78125U, 390625U, 1953125U, 9765625U,
    48828125U, 244140625U,
  ]
  let mut cur = a
  let mut count = 0
  while count < limit && !cur.is_empty() && cur[0] % 5U == 0U {
    let rem_lim = limit - count
    let step = if rem_lim >= 12 { 12 } else { rem_lim }
    let divisor = pow5_table[step]
    let (q, r) = limbs_div_mod_u32(cur, divisor)
    if r == 0U {
      cur = q
      count += step
    } else {
      let mut steps = 0
      let mut rr = r
      while steps < step && rr % 5U == 0U {
        rr = rr / 5U
        steps += 1
      }
      let (q2, _) = limbs_div_mod_u32(cur, pow5_table[steps])
      cur = q2
      count += steps
      break
    }
  }
  (cur, count)
}

///|
/// Computes `base^exp` as canonical base-10^9 limbs (`base` is 2 or 5).
fn limbs_pow_u32(base : UInt32, exp : Int32) -> ReadOnlyArray[UInt32] {
  if exp <= 0 {
    return [1U]
  }
  let mut top = 30
  while top > 0 && ((exp >> top) & 1) == 0 {
    top -= 1
  }
  let mut result : ReadOnlyArray[UInt32] = [1U]
  let mut bit = top
  while bit >= 0 {
    result = limbs_mul(result, result)
    if ((exp >> bit) & 1) == 1 {
      result = limbs_mul_u32(result, base)
    }
    bit -= 1
  }
  result
}

///|
/// Parses ASCII digits from two slices `text[int_start:int_end]` and
/// `text[frac_start:frac_end]` directly into base-10^9 limbs in O(N) time.
fn limbs_from_digit_slices(
  text : String,
  int_start : Int32,
  int_end : Int32,
  frac_start : Int32,
  frac_end : Int32,
) -> ReadOnlyArray[UInt32] {
  let int_len = int_end - int_start
  let frac_len = frac_end - frac_start
  let total = int_len + frac_len
  if total == 0 {
    return []
  }
  let num_limbs = (total + limb_digits - 1) / limb_digits
  let out : Array[UInt32] = Array(capacity=num_limbs)
  // Helper to read digit at logical index `idx` in `0..<total`.
  let mut end = total
  while end > 0 {
    let start = if end > limb_digits { end - limb_digits } else { 0 }
    let mut val = 0U
    for pos in start..<end {
      let ch = if pos < int_len {
        text.code_unit_at(int_start + pos).to_int()
      } else {
        text.code_unit_at(frac_start + (pos - int_len)).to_int()
      }
      val = val * 10U + (ch - 0x30).reinterpret_as_uint()
    }
    out.push(val)
    end = start
  }
  limbs_trim(out)
}

///|
/// Formats canonical limbs as a decimal digit string (`"0"` for empty) in O(N).
fn limbs_to_digit_string(a : ReadOnlyArray[UInt32]) -> String {
  if a.is_empty() {
    return "0"
  }
  let buf = StringBuilder(capacity=limbs_digit_len(a))
  limbs_write_digits(a, buf)
  buf.to_string()
}

///|
/// Writes `a` directly into `buf` as decimal digits (`"0"` for empty).
fn limbs_write_digits(a : ReadOnlyArray[UInt32], buf : StringBuilder) -> Unit {
  let n = a.length()
  if n == 0 {
    buf.write_char('0')
    return
  }
  buf.write_string(a[n - 1].to_string())
  let mut i = n - 2
  while i >= 0 {
    let mut v = a[i]
    let mut p = 100000000U
    for _ in 0..<limb_digits {
      let digit = v / p
      v = v % p
      p = p / 10U
      buf.write_char((0x30 + digit.reinterpret_as_int()).unsafe_to_char())
    }
    i -= 1
  }
}

///|
/// Converts canonical limbs to `@bigint.BigInt` using divide-and-conquer
/// merging.
fn limbs_to_bigint(a : ReadOnlyArray[UInt32]) -> @bigint.BigInt {
  let n = a.length()
  if n == 0 {
    return big_zero
  }
  if n == 1 {
    return @bigint.BigInt::from_uint(a[0])
  }
  let mut nodes : Array[@bigint.BigInt] = Array(capacity=n)
  for i in 0..<n {
    nodes.push(@bigint.BigInt::from_uint(a[i]))
  }
  let mut factor = @bigint.BigInt::from_uint(limb_base)
  while nodes.length() > 1 {
    let next : Array[@bigint.BigInt] = Array(capacity=(nodes.length() + 1) / 2)
    let mut i = 0
    while i + 1 < nodes.length() {
      next.push(nodes[i + 1] * factor + nodes[i])
      i += 2
    }
    if i < nodes.length() {
      next.push(nodes[i])
    }
    nodes = next
    if nodes.length() > 1 {
      factor = factor * factor
    }
  }
  nodes[0]
}
