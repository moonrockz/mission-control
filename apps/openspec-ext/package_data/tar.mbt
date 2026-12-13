///|
/// A tar field is left-padded with spaces or zeros. Reject base-256 sizes,
/// embedded separators and values that cannot fit in the bounded input.
fn octal(field : BytesView) -> Int32 raise @standards.Problem {
  let mut value = 0
  let mut digits = false
  let mut ended = false
  for byte in field {
    if byte == 0 || byte == b' ' {
      ended = ended || digits || byte == 0
    } else {
      guard !ended && byte >= b'0' && byte <= b'7' && value <= max_expanded else {
        raise @standards.Invalid("invalid tar number")
      }
      digits = true
      value = value * 8 + byte.to_int() - 48
    }
  }
  guard digits && value <= max_expanded else {
    raise @standards.Invalid("missing or excessive tar number")
  }
  value
}

///|
fn field_text(field : BytesView) -> String raise @standards.Problem {
  let end = field.find(b"\x00").unwrap_or(field.length())
  guard field[end:].iter().all(b => b == 0) else {
    raise @standards.Invalid("invalid tar name padding")
  }
  @utf8.decode(field[:end]) catch {
    _ => raise @standards.Invalid("invalid tar name")
  }
}

///|
/// Read fixed-size POSIX headers and the regular-file subset of GNU tar.
/// Extension records could change the name or size of a later member.
fn read_tar(
  bytes : Bytes,
  contents : Contents,
) -> Unit raise @standards.Problem {
  let mut pos = 0
  while pos + 512 <= bytes.length() {
    let header = bytes[pos:pos + 512]
    if header.iter().all(b => b == 0) {
      guard pos + 1024 <= bytes.length() &&
        bytes.length() % 512 == 0 &&
        bytes[pos:].iter().all(b => b == 0) else {
        raise @standards.Invalid("invalid tar end")
      }
      return
    }
    let mut checksum = 0
    for i, b in header {
      checksum += if i >= 148 && i < 156 { 32 } else { b.to_int() }
    }
    guard checksum == octal(header[148:156]) else {
      raise @standards.Invalid("tar header checksum mismatch")
    }
    let size = octal(header[124:136])
    let marker = header[156]
    guard marker is (0 | b'0' | b'5') && header[157:257].iter().all(b => b == 0) else {
      raise @standards.Invalid("refused tar link or unsupported entry")
    }
    let prefix = if header[257:263] == b"ustar\x00" {
      field_text(header[345:500])
    } else if header[257:265] == b"ustar  \x00" {
      ""
    } else {
      raise @standards.Invalid("expected a ustar header")
    }
    let leaf = field_text(header[:100])
    guard !leaf.is_empty() else { raise @standards.Invalid("empty tar name") }
    let name = if prefix.is_empty() { leaf } else { prefix + "/" + leaf }
    let start = pos + 512
    let end = start + size
    pos = start + (size + 511) / 512 * 512
    guard pos <= bytes.length() && bytes[end:pos].iter().all(b => b == 0) else {
      raise @standards.Invalid("truncated tar data or invalid padding")
    }
    contents.add(name, bytes[start:end], directory=marker == b'5')
  }
  raise @standards.Invalid("missing tar end")
}
