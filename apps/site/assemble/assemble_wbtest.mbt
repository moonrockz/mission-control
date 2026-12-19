///|
/// One line of `gh api --paginate` output with `releases_filter`.
fn release_line(
  tag : String,
  assets~ : String = "",
  draft~ : Bool = false,
  prerelease~ : Bool = false,
) -> String {
  "\{tag}\t\{draft}\t\{prerelease}\t\{assets}"
}

///|
fn tags(releases : Array[Release]) -> Array[String] {
  releases.map(release => release.tag)
}

///|
test "ReleaseVersion and MinorLine enforce bounds and reject overflow or leading zeros" {
  let min_v = ReleaseVersion::from_tag("v0.0.0")
  assert_eq(min_v.minor_line().text(), "0.0")
  let max_v = ReleaseVersion::from_tag("v999999999.999999999.999999999")
  assert_eq(max_v.minor_line().text(), "999999999.999999999")
  assert_true(min_v < max_v)
  for
    bad in [
      "0.3.0", "v0.3", "v0.3.0.1", "v0.3.", "v0.03.0", "v01.0.0", "v0.3.00", "v0.3.4294967296",
      "v1000000000.0.0", "v0.3.-1", "tools-v0.3.0",
    ] {
    let rejected = try {
      ignore(ReleaseVersion::from_tag(bad))
      false
    } catch {
      InvalidVersion(_, _) => true
    }
    assert_true(rejected, msg=bad)
  }
  assert_eq(MinorLine("0.3").asset_name(), "site-0.3.tar.gz")
  assert_eq(MinorLine("0.3").tree_path(), "v/0.3/")
  for
    bad in ["", "0", "0.3.0", "01.3", "0.03", "0.1000000000", "a.3", "0.", ".3"] {
    let rejected = try {
      ignore(MinorLine(bad))
      false
    } catch {
      InvalidVersion(_, _) => true
    }
    assert_true(rejected, msg=bad)
  }
}

///|
test "overflowing release tags are ignored during release selection" {
  let text = [
    release_line("v0.3.4294967296", assets="site-0.3.tar.gz"),
    release_line("v0.3.2", assets="site-0.3.tar.gz"),
  ].join("\n")
  assert_eq(tags(select_releases(parse_releases(text), MinorLine("0.3"))), [
    "v0.3.2",
  ])
}

///|
test "Patch release" {
  let text = [
    release_line("v0.3.3", assets="site-0.3.tar.gz"),
    release_line("v0.3.2", assets="site-0.3.tar.gz"),
  ].join("\n")
  assert_eq(tags(select_releases(parse_releases(text), MinorLine("0.3"))), [
    "v0.3.3",
  ])
}

///|
test "Release before site assets" {
  let text = [
    release_line("v0.2.0"),
    release_line("v0.1.0"),
    release_line("tools-v0.1.3"),
  ].join("\n")
  assert_eq(select_releases(parse_releases(text), MinorLine("0.3")), [])
}

///|
test "More than 30 releases" {
  let lines = []
  for patch = 38; patch >= 0; patch = patch - 1 {
    lines.push(release_line("v0.5.\{patch}", assets="site-0.5.tar.gz"))
  }
  for patch = 5; patch >= 0; patch = patch - 1 {
    lines.push(release_line("v0.3.\{patch}", assets="site-0.3.tar.gz"))
  }
  assert_eq(lines.length(), 45)
  let selected = select_releases(
    parse_releases(lines.join("\n")),
    MinorLine("0.3"),
  )
  assert_eq(tags(selected), ["v0.5.38", "v0.3.5"])
}

///|
test "drafts, prereleases, tools tags and other tags are left out" {
  let text = [
    release_line("v0.4.0", draft=true),
    release_line("v0.4.0-rc.1", prerelease=true),
    release_line("v0.3.1", prerelease=true),
    release_line("tools-v0.3.0", assets="site-0.3.tar.gz"),
    release_line("v0.3.0", assets="checksums.txt,site-0.3.tar.gz"),
    release_line("nightly"),
  ].join("\n")
  let selected = select_releases(parse_releases(text), MinorLine("0.3"))
  assert_eq(tags(selected), ["v0.3.0"])
  assert_eq(selected[0].assets, ["checksums.txt", "site-0.3.tar.gz"])
  assert_eq(missing_assets(selected), [])
}

///|
test "Missing asset" {
  let text = [
    release_line("v0.4.0"),
    release_line("v0.3.0", assets="site-0.3.tar.gz"),
  ].join("\n")
  let selected = select_releases(parse_releases(text), MinorLine("0.3"))
  assert_eq(missing_assets(selected).map(p => p.render()), [
    "v0.4.0: the release has no site asset `site-0.4.tar.gz`",
  ])
}

///|
test "versions.since comes from site.json" {
  assert_eq(
    versions_since("{\"versions\": {\"since\": \"0.3\"}}"),
    MinorLine("0.3"),
  )
  for
    bad in [
      "{}", "{\"versions\": {\"since\": \"0.03\"}}", "{\"versions\": {\"since\": \"0.4294967296\"}}",
    ] {
    let message = try versions_since(bad) catch {
      @model.Invalid(problems) => problems[0].render()
    } noraise {
      _ => ""
    }
    assert_eq(
      message, "site/site.json: `versions.since` must be a minor line, such as \"0.3\"",
    )
  }
}

///|
async fn test_dir(name : String) -> String {
  let dir = "_build/assemble-\{name}"
  if @fs.exists(dir) {
    @fs.rmdir(dir, recursive=true)
  }
  @fs.mkdir(dir, recursive=true)
  dir
}

///|
async test "fixture archive unpacks, and a corrupt one names the release" {
  let dir = test_dir("archive")
  write_text("\{dir}/tree/index.html", "<p>0.3</p>")
  let (code, _, _) = @process.collect_output("tar", [
    "-czf",
    "\{dir}/site-0.3.tar.gz",
    "-C",
    "\{dir}/tree",
    ".",
  ])
  assert_eq(code, 0)
  unpack("v0.3.0", "\{dir}/site-0.3.tar.gz", "\{dir}/out")
  assert_eq(@fs.read_file("\{dir}/out/index.html").text(), "<p>0.3</p>")
  write_text("\{dir}/bad.tar.gz", "not an archive")
  let message = try unpack("v0.3.1", "\{dir}/bad.tar.gz", "\{dir}/bad") catch {
    @model.Invalid(problems) => problems[0].file
    _ => "another error"
  } noraise {
    _ => "no error"
  }
  assert_eq(message, "v0.3.1")
}

///|
fn tree_page(base : String, link : String) -> String {
  "<!DOCTYPE html><html data-base=\"\{base}\" data-site-root=\"/mc/\"><head><title>T</title><link href=\"\{base}assets/site.css\" rel=\"stylesheet\"></head><body><div class=\"version-banner\"></div><a href=\"\{base}\{link}\">x</a></body></html>"
}

///|
async fn write_tree(
  dir : String,
  path : String,
  routes : Array[String],
) -> Unit {
  let base = "/mc/\{path}"
  for route in routes {
    write_text("\{dir}/\{path}\{route}index.html", tree_page(base, route))
  }
  write_text("\{dir}/\{path}assets/site.css", "a{}")
  write_text("\{dir}/\{path}search-index.json", "[{\"route\":\"/docs/\"}]")
}

///|
async test "No release" {
  let dir = test_dir("no-release")
  write_tree(dir, "next/", ["", "docs/"])
  assemble_site(dir, { base: "/mc/", site_url: "https://e.org/mc/", lines: [], })
  let root = @fs.read_file("\{dir}/index.html").text()
  assert_true(root.contains("data-base=\"/mc/\""))
  assert_true(root.contains("href=\"/mc/assets/site.css\""))
  assert_true(
    root.contains(
      "<div class=\"version-banner\"><p>Pre-release docs. No versioned site release is published yet. These pages show <code>main</code>.</p></div>",
    ),
  )
  assert_false(root.contains("rel=\"canonical\""))
  let next = @fs.read_file("\{dir}/next/docs/index.html").text()
  assert_true(next.contains("Pre-release docs."))
  assert_true(next.contains("href=\"/mc/next/docs/\""))
  assert_false(@fs.exists("\{dir}/latest"))
  assert_eq(
    @fs.read_file("\{dir}/versions.json").text(),
    "{ \"latest\": null, \"next\": true, \"versions\": [] }\n",
  )
}

///|
async test "Old version page and Page in latest" {
  let dir = test_dir("two-trees")
  write_tree(dir, "next/", ["", "docs/design/overview/"])
  write_tree(dir, "v/0.4/", ["", "docs/design/overview/"])
  write_tree(dir, "v/0.3/", ["", "docs/design/overview/", "docs/old/"])
  assemble_site(dir, {
    base: "/mc/",
    site_url: "https://e.org/mc/",
    lines: [MinorLine("0.4"), MinorLine("0.3")],
  })
  let old = @fs.read_file("\{dir}/v/0.3/docs/design/overview/index.html").text()
  assert_true(
    old.contains(
      "<p>You are reading 0.3 docs. The latest is 0.4. <a href=\"/mc/latest/docs/design/overview/\">Open the latest docs</a>.</p>",
    ),
  )
  assert_true(
    old.contains(
      "<link rel=\"canonical\" href=\"https://e.org/mc/latest/docs/design/overview/\"></head>",
    ),
  )
  let gone = @fs.read_file("\{dir}/v/0.3/docs/old/index.html").text()
  assert_true(gone.contains("<a href=\"/mc/latest/\">Open the latest docs</a>"))
  assert_false(gone.contains("rel=\"canonical\""))
  let newest = @fs.read_file("\{dir}/v/0.4/index.html").text()
  assert_true(newest.contains("<div class=\"version-banner\"></div>"))
  assert_true(newest.contains("href=\"https://e.org/mc/latest/\""))
  let latest = @fs.read_file("\{dir}/latest/docs/design/overview/index.html").text()
  assert_true(latest.contains("data-base=\"/mc/latest/\""))
  assert_true(latest.contains("href=\"/mc/latest/docs/design/overview/\""))
  assert_false(latest.contains("rel=\"canonical\""))
  let root = @fs.read_file("\{dir}/docs/design/overview/index.html").text()
  assert_true(root.contains("data-base=\"/mc/\""))
  assert_true(root.contains("<div class=\"version-banner\"></div>"))
  assert_true(
    root.contains(
      "<link rel=\"canonical\" href=\"https://e.org/mc/latest/docs/design/overview/\">",
    ),
  )
  let next = @fs.read_file("\{dir}/next/index.html").text()
  assert_true(
    next.contains(
      "<p>You are reading docs for <code>main</code>, which is not released. The latest is 0.4.</p>",
    ),
  )
  assert_eq(
    @fs.read_file("\{dir}/versions.json").text(),
    "{ \"latest\": \"0.4\", \"next\": true, \"versions\": [\"0.4\", \"0.3\"] }\n",
  )
}

///|
async test "a later release advances stable content without replacing the main homepage" {
  let dir = test_dir("homepage")
  let routes = ["", "docs/", "api/"]
  write_tree(dir, "next/", routes)
  let main = tree_page("/mc/next/", "docs/").replace(
    old="</body>",
    new=(
      #|<h1>Main story</h1><a href="/mc/next/api/">API</a>
      #|<link rel="stylesheet" href="/mc/next/assets/landing.css">
      #|<picture><source srcset="assets/front-page/phone.webp"><img src="/mc/next/assets/front-page/full.webp"></picture></body>
    ),
  )
  write_text(dir + "/next/index.html", main)
  for
    file in [
      "landing.css", "fonts/font.woff2", "front-page/phone.webp", "front-page/full.webp",
      "screenshots/shared.png",
    ] {
    write_text(dir + "/next/assets/" + file, "main")
  }
  let lines = []
  for version in ["0.19", "0.20"] {
    let line = MinorLine(version)
    lines.insert(0, line)
    let path = line.tree_path()
    write_tree(dir, path, routes)
    for route in routes {
      write_text(
        dir + "/" + path + route + "index.html",
        tree_page("/mc/" + path, route).replace(
          old=">x</a>",
          new=">\{version}</a>",
        ),
      )
    }
    for file in ["landing.css", "site.css", "screenshots/shared.png"] {
      write_text(dir + "/" + path + "assets/" + file, version)
    }
    write_text(dir + "/" + path + "search-index.json", "[\"\{version}\"]")
    assemble_site(dir, { base: "/mc/", site_url: "https://e.org/mc/", lines, })
    assert_eq(@host.check(dir, "/mc/"), [])
    let root = @fs.read_file(dir + "/index.html").text()
    let latest = @fs.read_file(dir + "/latest/index.html").text()
    let archive = @fs.read_file(dir + "/" + path + "index.html").text()
    let next = @fs.read_file(dir + "/next/index.html").text()
    let search = @fs.read_file(dir + "/search-index.json").text()
    let docs = @fs.read_file(dir + "/docs/index.html").text()
    let api = @fs.read_file(dir + "/api/index.html").text()
    let shared = @fs.exists(dir + "/homepage/screenshots")
    @expect.expect_all(s => {
      s.expect(root).to_contain("Main story")
      s.expect(root).to_contain("data-base=\"/mc/\"")
      s.expect(root).to_contain("href=\"/mc/docs/\"")
      s.expect(root).to_contain("href=\"/mc/api/\"")
      s.expect(root).to_contain("srcset=\"/mc/homepage/front-page/phone.webp\"")
      s.expect(root).to_contain("src=\"/mc/homepage/front-page/full.webp\"")
      s.expect(root).to_contain("href=\"/mc/homepage/landing.css\"")
      s
      .expect(root)
      .to_contain("<link rel=\"canonical\" href=\"https://e.org/mc/\">")
      s.expect(root.contains("latest/")).to_be_false()
      s.expect(root.contains("next/")).to_be_false()
      s.expect(root).to_contain(@model.banner_start + "</div>")
      s.expect(shared).to_be_false()
      s.expect(next).to_contain("which is not released")
      s.expect(latest).to_contain(">\{version}</a>")
      s.expect(archive).to_contain(">\{version}</a>")
      s.expect(search).to_equal("[\"\{version}\"]")
      s.expect(docs).to_contain(">\{version}</a>")
      s.expect(api).to_contain(">\{version}</a>")
    })
    for file in ["landing.css", "site.css", "screenshots/shared.png"] {
      assert_eq(@fs.read_file(dir + "/assets/" + file).text(), version)
    }
    assert_eq(@fs.read_file(dir + "/homepage/fonts/font.woff2").text(), "main")
  }
}

///|
async test "preview labels follow the released pictures and guide section" {
  let dir = test_dir("previews")
  let plan = {
    base: "/mc/",
    site_url: "https://e.org/mc/",
    lines: [MinorLine("0.19")],
  }
  let page =
    #|<!-- preview:home --><!-- preview:review -->
    #|<a href="/mc/docs/guides/review-documents/#delivery-checks">Checks</a>
    #|<!-- preview:delivery -->
  let guide = dir + "/docs/guides/review-documents/index.html"
  write_text(
    guide, "<h2 id=\"decision-and-dry-in-review\">Decision and DRY</h2>",
  )
  let before = label_previews(dir, plan, page)
  @expect.expect_all(s => {
    s.expect(before).to_contain("Unreleased preview")
    s
    .expect(before)
    .to_contain("href=\"https://e.org/mc/next/docs/guides/home/\"")
    s
    .expect(before)
    .to_contain("href=\"https://e.org/mc/next/docs/guides/review-documents/\"")
    s
    .expect(before)
    .to_contain(
      "href=\"https://e.org/mc/next/docs/guides/review-documents/#delivery-checks\"",
    )
    s
    .expect(before)
    .to_contain(
      "href=\"/mc/docs/guides/review-documents/#decision-and-dry-in-review\"",
    )
  })
  write_text(guide, "<h2 id=\"delivery-checks\">Delivery checks</h2>")
  for name in ["home", "review"] {
    for variant in ["light", "dark", "phone-light", "phone-dark"] {
      let path = "/assets/front-page/\{name}-\{variant}.webp"
      write_text(dir + path, "same")
      write_text(dir + "/next" + path, "same")
    }
  }
  assert_eq(label_previews(dir, plan, page), page)
  write_text(dir + "/next/assets/front-page/review-phone-dark.webp", "changed")
  let changed = label_previews(dir, plan, page)
  @expect.expect_all(s => {
    s.expect(changed).to_contain("Review in the development version")
    s.expect(changed.contains("Home in the development version")).to_be_false()
    s
    .expect(changed)
    .to_contain("href=\"/mc/docs/guides/review-documents/#delivery-checks\"")
  })
}

///|
async test "a release asset at the homepage destination stops assembly" {
  let dir = test_dir("collision")
  write_tree(dir, "next/", [""])
  write_tree(dir, "v/0.19/", [""])
  write_text(dir + "/v/0.19/homepage/site.css", "release")
  let rejected = try {
    assemble_site(dir, {
      base: "/mc/",
      site_url: "https://e.org/mc/",
      lines: [MinorLine("0.19")],
    })
    false
  } catch {
    @model.Invalid(problems) => problems[0].file == dir + "/homepage"
    error => raise error
  }
  assert_true(rejected)
  assert_eq(@fs.read_file(dir + "/homepage/site.css").text(), "release")
}

///|
async test "main supplies Releases and older docs link to it before a new stable release" {
  let dir = test_dir("release-catalog")
  write_tree(dir, "next/", ["", "releases/"])
  write_tree(dir, "v/0.19/", ["", "docs/"])
  write_text(dir + "/next/assets/releases.js", "/* recent */")
  write_text(
    dir + "/next/releases/index.html",
    tree_page("/mc/next/", "").replace(
      old="</body>",
      new="<script src=\"/mc/next/assets/releases.js\"></script></body>",
    ),
  )
  write_text(
    dir + "/v/0.19/docs/index.html",
    tree_page("/mc/v/0.19/", "").replace(
      old="</body>",
      new="<nav id=\"site-links\"><a>Articles</a></nav></body>",
    ),
  )
  assemble_site(dir, {
    base: "/mc/",
    site_url: "https://e.org/mc/",
    lines: [MinorLine("0.19")],
  })
  assert_eq(@host.check(dir, "/mc/"), [])
  let html = @fs.read_file(dir + "/releases/index.html").text()
  let docs = @fs.read_file(dir + "/docs/index.html").text()
  @expect.expect_all(s => {
    s.expect(html).to_contain("href=\"https://e.org/mc/releases/\"")
    s.expect(html).to_contain("src=\"/mc/homepage/releases.js\"")
    s.expect(docs).to_contain("href=\"/mc/releases/\"")
  })
}
