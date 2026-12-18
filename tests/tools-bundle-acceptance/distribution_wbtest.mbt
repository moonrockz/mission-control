///|
let asset_url = "https://github.com/team/standards/releases/download/v1/rules.zip"

///|
async fn artifact(name : String) -> Bytes {
  @fs.read_file("tools-bundle-acceptance/fixtures/" + name).binary()
}

///|
async fn try_package(channel : String) -> String {
  let base = @fs.tmpdir(prefix="standards-package")
  defer @fs.rmdir(base, recursive=true)
  let origin = @extension.RepositoryPath(base + "/publisher")
  let repo = @extension.RepositoryPath(base + "/consumer")
  let (file, dir, checksum) = match channel {
    "Zip" | "GitHub" =>
      (
        "rules.zip", "governance", "7075d6b62758a1ad96c2f183a3fdcf90b881bd95789665625713208576715723",
      )
    "Maven" => ("rules.jar", @sample.jar_root, @sample.jar_digest)
    "Npm" =>
      (
        "governance-0.2.0.tgz", "package/governance", "c01a04f72c8966b15d2aa6e958dc7875068743c25a13c14a197ce8ba1c26cbfe",
      )
    "TarGz" =>
      (
        "rules.tar.gz", "governance", "3fbf6e6ecf57b737c25c3ea4fde8c5f02e77105a709e8969704fd78a5de196cf",
      )
    _ => fail("unknown fixture")
  }
  let location = if channel == "GitHub" { asset_url } else { file }
  let id = @sample.governance_id
  let digest = @sample.governance_digest
  let pin =
    $|{"id":"\{id}","directory":"\{dir}","sha256":"\{digest}","source":{"\{channel}":{"location":"\{location}","sha256":"\{checksum}"}}}
  write_text(origin.text(), "selection.json", @sample.governance_selection(pin))
  write_text(repo.text(), ".mission-control/dictionary/local.ttl", "# local")
  let data = artifact(file)
  @expect.expect(@managed.Digest::of(data).text()).to_equal(checksum)
  let requests = []
  let mut response = data
  let download : async (@standards.ArtifactUrl) -> Bytes = url => {
    requests.push(url.text())
    response
  }
  let path = origin.text() + "/" + file
  if channel != "GitHub" {
    @fs.write_file(path, data)
  }
  let lock = @host.standards(repo, Install(Some(origin)), download~)
  let installed = lock.nodes[0].pin
  let expected = "\{channel} \{location} sha256=\{checksum} directory=\{dir}"
  @expect.expect_all(e => {
    e.expect(installed.origin()).to_equal(expected)
    e.expect(installed.digest.text()).to_equal(digest)
    e
    .expect(requests)
    .to_equal(if channel == "GitHub" { [asset_url] } else { [] })
  })
  if channel == "Npm" {
    @fs.write_file(origin.text() + "/rules.jar", artifact("rules.jar"))
    write_text(
      origin.text(),
      "selection.json",
      @sample.governance_selection(@sample.jar_pin),
    )
    let updated = @host.standards(repo, Update(origin))
    let next = updated.nodes[0].pin
    @expect.expect_all(e => {
      e.expect(next.digest.text()).to_equal(installed.digest.text())
      e.expect(next.origin().contains(@sample.jar_digest)).to_be_true()
      e.expect(checksum == @sample.jar_digest).to_be_false()
    })
    write_text(
      origin.text(),
      "selection.json",
      @sample.governance_selection(pin),
    )
  }
  let before = snapshot(repo.text())
  @expect.expect(
    before
    .keys()
    .any(p => p.has_suffix("executed") || p.has_suffix("package.json")),
  ).to_be_false()
  @expect.expect(@fs.exists(origin.text() + "/executed")).to_be_false()
  if channel == "GitHub" {
    let failure = try {
      ignore(
        @host.standards(repo, Update(origin), download=_ => {
          fail("transfer interrupted")
        }),
      )
      ""
    } catch {
      err => "\{err}"
    }
    @expect.expect(
      failure.contains("transfer interrupted") && failure.contains(asset_url),
      label=failure,
    ).to_be_true()
    let unchanged = snapshot(repo.text())
    @expect.expect(unchanged == before).to_be_true()
  }
  response = data + b"other metadata"
  if channel != "GitHub" {
    @fs.write_file(path, response, create_mode=CreateOrTruncate)
  }
  let problem = try {
    ignore(@host.standards(repo, Update(origin), download~))
    ""
  } catch {
    err => "\{err}"
  }
  @expect.expect(problem.contains("package SHA-256 mismatch"), label=problem).to_be_true()
  @fs.rmdir(origin.text(), recursive=true)
  let count = requests.length()
  ignore(@host.standards(repo, Install(Some(origin)), download~))
  ignore(@host.standards(repo, Check, download~))
  let after = snapshot(repo.text())
  @expect.expect_all(e => {
    e.expect(before == after).to_be_true()
    e.expect(requests.length()).to_equal(count)
  })
  expected + " verified"
}

///|
async fn fixture_git(path : String, args : Array[String]) -> String {
  guard @host.resolve_executable(@host.ProgramName("git")) is Some(git) else {
    fail("Git required for standards tests")
  }
  let env = @env.get_env_vars()
  for key in env.keys().collect() {
    if key.to_upper().has_prefix("GIT_") {
      env.remove(key)
    }
  }
  env["GIT_CONFIG_GLOBAL"] = path + "/no-config"
  env["GIT_CONFIG_NOSYSTEM"] = "1"
  env["GIT_ATTR_NOSYSTEM"] = "1"
  let (code, out, err) = @process.collect_output(
    git.text(),
    args,
    cwd=path,
    inherit_env=false,
    extra_env=env,
    no_console_window=true,
  )
  guard code == 0 else { fail("git \{args.join(" ")}: \{err.text()}") }
  out.text().trim().to_owned()
}

///|
async test "pinned Git objects and JAR dependencies survive moved tags and offline replay" {
  let base = @fs.tmpdir(prefix="standards git")
  defer @host.remove_tree(@extension.RepositoryPath(base))
  let repo = @extension.RepositoryPath(base + "/consumer")
  let origin = @extension.RepositoryPath(base + "/publisher")
  let git = origin.text() + "/project"
  let id = "team/rules@1.0.0"
  let manifest =
    $|{"id":"\{id}","format":1,"requires":[],"dependencies":["\{@sample.governance_id}"],"exports":{"guide.txt":"Documentation"}}
  write_text(git, "rules/standards.json", manifest)
  write_text(git, "rules/guide.txt", "preserve\r\n")
  write_text(repo.text(), ".mission-control/dictionary/local.ttl", "# local")
  let digest = @host.inspect_standards(
    @extension.RepositoryPath(git + "/rules"),
  ).digest.text()
  @fs.write_file(origin.text() + "/rules.jar", artifact("rules.jar"))
  ignore(fixture_git(git, ["init", "--quiet", "--template="]))
  for setting in @core.isolated_git_settings() {
    ignore(fixture_git(git, ["config", setting.name, setting.value]))
  }
  ignore(fixture_git(git, ["add", "rules"]))
  ignore(fixture_git(git, ["commit", "-qm", "release"]))
  let commit = fixture_git(git, ["rev-parse", "HEAD"])
  ignore(fixture_git(git, ["tag", "-a", "annotated", "-m", "release"]))
  ignore(fixture_git(git, ["tag", "simple"]))
  write_text(git, "rules/guide.txt", "working tree edit")
  for tag in ["", "simple", "annotated"] {
    let suffix = if tag == "" { "" } else { ",\"tag\":\"\{tag}\"" }
    let selection =
      $|{"format":2,"roots":["\{id}"],"sources":[{"id":"\{id}","directory":"rules","sha256":"\{digest}","source":{"Git":{"location":"project","commit":"\{commit}"\{suffix}}}},\{@sample.jar_pin}]}
    write_text(origin.text(), "selection.json", selection)
    let action : @host.StandardsAction = if tag == "" {
      Install(Some(origin))
    } else {
      Update(origin)
    }
    let lock = @host.standards(repo, action)
    guard lock.nodes.iter().find_first(n => n.pin.id.text() == id)
      is Some(project) &&
      lock.nodes
      .iter()
      .find_first(n => n.pin.id.text() == @sample.governance_id)
      is Some(dependency) else {
      fail("missing locked dependency")
    }
    @expect.expect_all(e => {
      e.expect(lock.nodes.length()).to_equal(2)
      e.expect(project.pin.origin().contains(commit)).to_be_true()
      e.expect(dependency.pin.digest.text()).to_equal(@sample.governance_digest)
    })
  }
  let before = snapshot(repo.text())
  ignore(fixture_git(git, ["commit", "--allow-empty", "-qm", "move tag"]))
  ignore(fixture_git(git, ["tag", "-f", "annotated"]))
  let moved = try {
    ignore(@host.standards(repo, Update(origin)))
    ""
  } catch {
    err => "\{err}"
  }
  @expect.expect(moved.contains("expected commit"), label=moved).to_be_true()
  @host.remove_tree(@extension.RepositoryPath(git))
  let unavailable = try {
    ignore(@host.standards(repo, Update(origin)))
    ""
  } catch {
    err => "\{err}"
  }
  @expect.expect(unavailable.contains("project")).to_be_true()
  @host.remove_tree(origin)
  ignore(@host.standards(repo, Install(Some(origin))))
  ignore(@host.standards(repo, Check))
  let after = snapshot(repo.text())
  @expect.expect(after == before).to_be_true()
}
