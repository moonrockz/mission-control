///|
test "a tar number cannot resume after the terminator" {
  @expect.expect_call(() => ignore(octal(b"\x00 5"))).to_raise()
}

///|
fn approval(bytes : Bytes, location : String) -> @standards.PackageSource raise {
  let checksum = @managed.Digest::of(bytes).text()
  let id = "team/example@1.0.0"
  let channel = if location.has_suffix(".zip") { "Zip" } else { "TarGz" }
  let selection =
    $|{"format":2,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"data","sha256":"\{checksum}","source":{"\{channel}":{"location":"\{location}","sha256":"\{checksum}"}}}]}
  guard @standards.Selection(selection).resolve([]) is Need(pin) &&
    pin.source is Package(pkg) else {
    fail("missing package")
  }
  pkg
}

///|
fn sample_zip(extra : String) -> Bytes raise {
  let archive = @zip.Archive()
  archive.insert(
    "data/standards.json", b"{\"format\":1,\"id\":\"team/example@1.0.0\",\"dependencies\":[],\"requires\":[],\"exports\":{}}",
  )
  archive.insert(extra, b"")
  @zip.write(archive)
}

///|
test "ZIP checks each path, package identity and selected directory" {
  let root = @standards.Path("data")
  let ok = sample_zip("metadata")
  let pkg = approval(ok, "example.zip")
  let snapshot = unpack(pkg, root, ok)
  @expect.expect(snapshot.files.length()).to_equal(1)
  @expect.expect_call(() => ignore(unpack(pkg, root, ok + b"x"))).to_raise(
    containing="SHA-256",
  )
  @expect.expect_call(() => ignore(unpack(pkg, @standards.Path("dat"), ok))).to_raise(
    containing="missing",
  )
  for
    entry in ["../outside", "Data/extra", "data", "d/../x", "a\\b", "AUX/file"] {
    let bytes = sample_zip(entry)
    let named = approval(bytes, "example.zip")
    @expect.expect_call(() => ignore(unpack(named, root, bytes))).to_raise()
  }
}

///|
test "ZIP rejects Unix links, duplicate directories and excessive entry counts" {
  let ok = sample_zip("metadata")
  guard ok[:].rev_find(b"PK\x01\x02") is Some(offset) else {
    fail("central directory")
  }
  let link = ok[:offset + 38].to_owned() +
    b"\xff\xa1" +
    ok[offset + 40:].to_owned()
  let root = @standards.Path("data")
  let pkg = approval(link, "example.zip")
  @expect.expect_call(() => ignore(unpack(pkg, root, link))).to_raise(
    containing="link",
  )
  let data : Contents = { folders: [], files: [], }
  data.add("dir/", b"", directory=true)
  data.add("dir/", b"", directory=true)
  @expect.expect_call(() => ignore(data.select(root))).to_raise(
    containing="collision",
  )
  for i in 2..<max_entries {
    data.add("meta/\{i}", b"", directory=false)
  }
  @expect.expect_call(() => data.add("overflow", b"", directory=false)).to_raise(
    containing="too many",
  )
}

///|
fn empty_record(name : String, marker : Byte) -> Bytes {
  let buf : FixedArray[Byte] = FixedArray::make(512, 0)
  buf.blit_from_bytesview(0, @utf8.encode(name))
  buf.blit_from_bytesview(124, b"00000000000")
  buf.blit_from_bytesview(148, b"        ")
  buf[156] = marker
  buf.blit_from_bytesview(257, b"ustar\x0000")
  let sum = buf.iter().fold(init=0, (n, b) => n + b.to_int()).to_string(radix=8)
  buf.blit_from_bytesview(
    148,
    @utf8.encode("0".repeat(6 - sum.length()) + sum + "\u0000 "),
  )
  Bytes::from_array(buf[:])
}

///|
test "tar refuses links, unsupported records, invalid lengths, checksums and endings" {
  let end = Bytes::make(1024, 0)
  let valid = empty_record("empty", b'0')
  let data : Contents = { folders: [], files: [], }
  read_tar(valid + end, data)
  @expect.expect(data.files.length()).to_equal(1)
  for
    raw in [
      empty_record("link", b'2') + end,
      empty_record("link", b'1') + end,
      empty_record("extension", b'x') + end,
      empty_record("../missing", b'0') + end,
      b"X" + valid[1:].to_owned() + end,
      valid + Bytes::make(512, 0),
      valid + end + valid,
    ] {
    let bytes = @gzip.compress(raw)
    let pkg = approval(bytes, "example.tar.gz")
    let root = @standards.Path("data")
    @expect.expect_call(() => ignore(unpack(pkg, root, bytes))).to_raise()
    @expect.expect_call(() => read_tar(raw, { folders: [], files: [], })).to_raise()
  }
  for field in [b"77777777777", b"0 1", b"\x008", b" "] {
    @expect.expect_call(() => ignore(octal(field))).to_raise()
  }
  @expect.expect(octal(b"200000000")).to_equal(max_expanded)
  @expect.expect_call(() => ignore(octal(b"200000001"))).to_raise()
}

///|
test "readers enforce expansion limits before selecting files" {
  let zip = sample_zip("metadata")
  let tar = empty_record("empty", b'0') + Bytes::make(1024, 0)
  let gzip = @gzip.compress(tar)
  fn fresh() -> Contents {
    { folders: [], files: [], }
  }
  let data = fresh()
  read_zip(zip, data)
  let size = data.files[0].bytes.length()
  read_zip(zip, fresh(), limit=size)
  read_gzip(gzip, fresh(), limit=tar.length())
  @expect.expect_call(() => read_zip(zip, fresh(), limit=size - 1)).to_raise(
    containing="ZIP",
  )
  @expect.expect_call(() => read_gzip(gzip, fresh(), limit=tar.length() - 1)).to_raise(
    containing="gzip",
  )
  @expect.expect_call(() => {
    read_gzip(gzip[:gzip.length() - 1].to_owned(), fresh())
  }).to_raise()
}
