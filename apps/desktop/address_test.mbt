///|
fn proxy_error(text : String) -> @desktop.ProxyAddressError? {
  (@desktop.ProxyAddress::parse(text) |> ignore) catch {
    error => return Some(error)
  }
  None
}

///|
fn address_error(text : String) -> @desktop.FileAddressError? {
  (@desktop.FileAddress::parse(text) |> ignore) catch {
    error => return Some(error)
  }
  None
}

///|
test "the name of a host has its rules" {
  for
    item in [
      ("Example.COM", "example.com"),
      ("example.com.", "example.com"),
      ("a_b-c", "a_b-c"),
      ("10.0.0.1", "10.0.0.1"),
      ("[::1]", "[::1]"),
      ("a".repeat(253), "a".repeat(253)),
    ] {
    assert_eq(@desktop.HostName(item.0).to_string(), item.1)
  }
  for
    text in [
      "",
      ".",
      "..",
      ".a",
      "a..b",
      "a b",
      "a/b",
      "a:1",
      "a@b",
      "[]",
      "[1]",
      "[::1",
      "ä",
      "a".repeat(254),
    ] {
    let name = Some(@desktop.HostName(text)) catch { _ => None }
    assert_eq(name, None)
  }
}

///|
test "a loopback host is always this machine" {
  for
    item in [
      ("localhost", true),
      ("LOCALHOST", true),
      ("127.0.0.1", true),
      ("127.1.2.3", true),
      ("[::1]", true),
      ("127.0.0.1.example.com", false),
      ("127.example.com", false),
      ("localhost.example.com", false),
      ("128.0.0.1", false),
    ] {
    assert_eq(@desktop.HostName(item.0).is_loopback(), item.1, msg=item.0)
  }
}

///|
test "a rule is for a host and its subdomains" {
  let cases = [
    ("example.com", "example.com", true),
    ("example.com", "mirror.example.com", true),
    ("example.com", "notexample.com", false),
    ("example.com", "example.com.evil.org", false),
    (".example.com", "mirror.example.com", true),
    ("*.example.com", "mirror.example.com", true),
    ("*", "anything.org", true),
  ]
  for item in cases {
    let (rule, host, expected) = item
    assert_eq(
      @desktop.HostRule::parse(rule).matches(@desktop.HostName(host)),
      expected,
      msg="\{rule} \{host}",
    )
  }
  for text in ["", "**", "*.", ".", "10.0.0.0/8", "example.com:443"] {
    let rule = Some(@desktop.HostRule::parse(text)) catch { _ => None }
    assert_eq(rule, None)
  }
}

///|
test "the address of a proxy has a host and a port" {
  for
    item in [
      ("http://proxy.example.com:8080", "http://proxy.example.com:8080"),
      ("HTTP://Proxy:8080/", "http://proxy:8080"),
      ("http://proxy", "http://proxy"),
      ("https://proxy:443", "https://proxy"),
      ("https://proxy:80", "https://proxy:80"),
      ("http://[::1]:3128", "http://[::1]:3128"),
    ] {
    assert_eq(@desktop.ProxyAddress::parse(item.0).to_string(), item.1)
  }
  for
    text in [
      "", "proxy", "proxy:8080", "http://", "http://:80", "http://a:", "http://a:0",
      "http://a:65536", "http://a:8x", "http://a/b", "http://a?b", "http://[::1]x",
    ] {
    assert_true(proxy_error(text) is Some(NotProxyAddress(_)), msg=text)
  }
  assert_eq(
    proxy_error("socks5://127.0.0.1:1080"),
    Some(OtherProxyType("socks5://127.0.0.1:1080")),
  )
}

///|
test "no error of a proxy has a login" {
  for
    text in [
      "http://ana:secret@proxy:8080", "http://ana@proxy", "ana:secret@proxy", "http://ana:sec@ret@proxy",
      "socks5://ana:secret@proxy",
    ] {
    assert_eq(proxy_error(text), Some(LoginInAddress), msg=text)
  }
  let login = @desktop.ProxyLogin::parse("ana:secret")
  assert_eq(@debug.to_string(login).contains("secret"), false)
  assert_eq(@debug.to_string(Some(login)).contains("ana"), false)
  assert_eq(login.expose(), "ana:secret")
}

///|
test "a login has a user name and a password" {
  for text in ["ana:secret", "ana:", "ana:a:b", "ä:ö"] {
    assert_eq(@desktop.ProxyLogin::parse(text).expose(), text)
  }
  for text in ["", "ana", ":secret", "ana:a\nb", "ana:\u{7f}"] {
    let login = Some(@desktop.ProxyLogin::parse(text)) catch { _ => None }
    assert_eq(login, None)
  }
}

///|
test "a file comes from an encrypted connection or from this machine" {
  let address = @desktop.FileAddress::parse(
    "https://Files.example.com/a/b.tar.gz?token=secret#part",
  )
  assert_eq(address.origin(), "https://files.example.com")
  assert_eq(address.target(), "/a/b.tar.gz?token=secret")
  assert_eq(address.shown(), "https://files.example.com/a/b.tar.gz")
  assert_eq(
    @desktop.FileAddress::parse("http://127.0.0.1:8080?a").target(),
    "/?a",
  )
  assert_eq(
    address_error("http://files.example.com/a?token=secret"),
    Some(NotEncrypted("http://files.example.com/a")),
  )
  assert_eq(
    address_error("ftp://files.example.com/a"),
    Some(NotEncrypted("ftp://files.example.com/a")),
  )
  assert_eq(
    address_error("https://ana:secret@files.example.com/a"),
    Some(NotFileAddress("https://files.example.com/a")),
  )
  for text in ["", "files", "https://a/b c", "https://a/\r\nb", "https://"] {
    assert_true(address_error(text) is Some(NotFileAddress(_)), msg=text)
  }
}

///|
test "a redirect has the rules of an address" {
  let address = @desktop.FileAddress::parse("https://a.example.com:8443/x/y")
  for
    item in [
      ("/z?t", "https://a.example.com:8443/z"),
      ("https://b.example.com/z", "https://b.example.com/z"),
      ("//c.example.com/z", "https://c.example.com/z"),
    ] {
    assert_eq(address.redirect(item.0).shown(), item.1)
  }
  for text in ["ftp://b.example.com/z", "http:z", "a:b", "a b", "../\r\nb"] {
    let found = Some(address.redirect(text)) catch { _ => None }
    assert_true(found is None, msg=text)
  }
  let error = Some(address.redirect("http://files.example.com/app.tar.gz")) catch {
    NotEncrypted(text) => {
      assert_eq(text, "http://files.example.com/app.tar.gz")
      None
    }
    NotFileAddress(_) => fail("another error")
  }
  assert_true(error is None)
}

///|
test "a relative redirect starts at the folder of the file" {
  let address = @desktop.FileAddress::parse(
    "https://a.example.com/m/latest/app.tar.gz?old",
  )
  for
    item in [
      ("b.tar.gz", "/m/latest/b.tar.gz"),
      ("b.tar.gz?token=x", "/m/latest/b.tar.gz?token=x"),
      ("./b.tar.gz", "/m/latest/b.tar.gz"),
      ("../files/b.tar.gz", "/m/files/b.tar.gz"),
      ("../../../../b.tar.gz", "/b.tar.gz"),
      ("..", "/m/"),
      (".", "/m/latest/"),
      ("../", "/m/"),
      ("/x/../b.tar.gz?a=/../c", "/b.tar.gz?a=/../c"),
      ("files/a:b", "/m/latest/files/a:b"),
      ("?token=x", "/m/latest/app.tar.gz?token=x"),
      ("b#part", "/m/latest/b"),
      ("#part", "/m/latest/app.tar.gz?old"),
      ("", "/m/latest/app.tar.gz?old"),
    ] {
    let next = address.redirect(item.0)
    assert_eq(next.target(), item.1, msg=item.0)
    assert_eq(next.origin(), "https://a.example.com")
  }
  let root = @desktop.FileAddress::parse("https://a.example.com")
  assert_eq(root.redirect("b").target(), "/b")
}

///|
test "a mirror has a folder for each release" {
  for
    item in [
      (
        "https://mirror.example.com/mission-control/", "https://mirror.example.com/mission-control",
      ),
      ("https://mirror.example.com", "https://mirror.example.com"),
      ("http://localhost:8080/m", "http://localhost:8080/m"),
    ] {
    assert_eq(@desktop.SourceAddress::parse(item.0).to_string(), item.1)
  }
  for
    text in [
      "http://mirror.example.com", "https://mirror.example.com/?a=b", "https://mirror.example.com/#a",
      "https://ana:secret@mirror.example.com", "mirror",
    ] {
    let source = Some(@desktop.SourceAddress::parse(text)) catch { _ => None }
    assert_eq(source, None)
  }
}

///|
test "each site has a folder for a release" {
  let list = @desktop.FileName(@desktop.release_list_file)
  let version = @desktop.VersionFolder(@contracts.Version::Version("0.6.0"))
  let channel = @desktop.ChannelFolder(Insiders)
  let build = @desktop.BuildFolder(
    @contracts.FastBuildIdentity(Insiders, 42L, "a".repeat(40)),
  )
  let mirror = @desktop.Mirror(
    @desktop.SourceAddress::parse("https://mirror.example.com/m"),
  )
  for
    item in [
      (
        mirror,
        @desktop.LatestFolder,
        "https://mirror.example.com/m/latest/desktop.json",
      ),
      (mirror, version, "https://mirror.example.com/m/v0.6.0/desktop.json"),
      (mirror, channel, "https://mirror.example.com/m/insiders/desktop.json"),
      (mirror, build, "https://mirror.example.com/m/insiders-42/desktop.json"),
      (
        GitHub,
        LatestFolder,
        "https://github.com/moonrockz/mission-control/releases/latest/download/desktop.json",
      ),
      (
        GitHub,
        version,
        "https://github.com/moonrockz/mission-control/releases/download/v0.6.0/desktop.json",
      ),
      (
        GitHub,
        channel,
        "https://github.com/moonrockz/mission-control/releases/download/insiders/desktop.json",
      ),
      (
        GitHub,
        build,
        "https://github.com/moonrockz/mission-control/releases/download/insiders-42/desktop.json",
      ),
    ] {
    assert_eq(item.0.file(item.1, list).shown(), item.2)
  }
}
