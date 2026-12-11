///|
/// Run a command line through the parser and the host, as `main` does.
async fn run_line(args : Array[String]) -> Outcome {
  let command = parse(args[:]) catch { error => return usage_outcome(error) }
  execute(command) catch {
    @host.SchemaCheckFailed(problems) =>
      failure_outcome(problems.map(p => p.message()))
    error => failure_outcome(["\{error}"])
  }
}

///|
async test "a fresh moonrockz-design install writes the schema, the config and a lock that names it" {
  let root = @async_fs.tmpdir(prefix="tools-moonrockz")
  defer @async_fs.rmdir(root, recursive=true)
  let installed = run_line([
    "openspec", "install", "--schema", "moonrockz-design", root,
  ])
  let lock = @async_fs.read_file("\{root}/openspec/extensions.lock.json").text()
  let config = @async_fs.read_file("\{root}/openspec/config.yaml").text()
  let checked = run_line(["openspec", "check", "--bundle", root])
  assert_eq(installed.stdout, [
    "moonrockz-design: OK (mission-control-tools \{tools_version})",
  ])
  assert_true(lock.contains("\"extension\": \"moonrockz-design\""))
  assert_true(config.has_prefix("schema: moonrockz-design\n"))
  assert_eq(checked.stdout, ["moonrockz-design snapshot: OK"])
}

///|
async test "an install without the option keeps the schema of the lock, then of the config" {
  let root = @async_fs.tmpdir(prefix="tools-schema-order")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = run_line(["openspec", "install", "--schema", "moonrockz-design", root])
  let update = run_line(["openspec", "install", root])
  let other = @async_fs.tmpdir(prefix="tools-schema-config")
  defer @async_fs.rmdir(other, recursive=true)
  @async_fs.mkdir("\{other}/openspec")
  @async_fs.write_file(
    "\{other}/openspec/config.yaml",
    "schema: moonrockz-design\ncontext: x\n",
  )
  let from_config = run_line(["openspec", "install", other])
  let config = @async_fs.read_file("\{other}/openspec/config.yaml").text()
  let third = @async_fs.tmpdir(prefix="tools-schema-default")
  defer @async_fs.rmdir(third, recursive=true)
  @async_fs.mkdir("\{third}/openspec")
  @async_fs.write_file("\{third}/openspec/config.yaml", "schema: spec-driven\n")
  let default = run_line(["openspec", "install", third])
  let selected = @async_fs.read_file("\{third}/openspec/config.yaml").text()
  assert_true(update.stdout[0].has_prefix("moonrockz-design: OK"))
  assert_true(from_config.stdout[0].has_prefix("moonrockz-design: OK"))
  assert_eq(config, "schema: moonrockz-design\ncontext: x\n")
  assert_true(default.stdout[0].has_prefix("html-design: OK"))
  assert_eq(selected, "schema: html-design\n")
}

///|
async test "an install refuses a change of the schema and writes nothing" {
  let root = @async_fs.tmpdir(prefix="tools-schema-change")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = run_line(["openspec", "install", root])
  let lock = @async_fs.read_file("\{root}/openspec/extensions.lock.json").text()
  let refused = run_line([
    "openspec", "install", "--schema", "moonrockz-design", root,
  ])
  assert_true(refused.exit_code is Failure)
  assert_eq(refused.stderr, [
    "openspec-ext: Lock records html-design; this install selects moonrockz-design. Remove openspec/extensions.lock.json and the files of html-design first to change the schema.",
  ])
  assert_eq(
    @async_fs.read_file("\{root}/openspec/extensions.lock.json").text(),
    lock,
  )
  assert_false(@async_fs.exists("\{root}/openspec/schemas/moonrockz-design"))
}

///|
async test "a moonrockz-design repository without a supported lock checks moonrockz-design" {
  let root = @async_fs.tmpdir(prefix="tools-schema-nolock")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = run_line(["openspec", "install", "--schema", "moonrockz-design", root])
  @async_fs.remove("\{root}/openspec/extensions.lock.json")
  let missing = run_line(["openspec", "check", root])
  @async_fs.write_file("\{root}/openspec/extensions.lock.json", "{}")
  let unsupported = run_line(["openspec", "check", root])
  assert_eq(missing.stderr, [
    "openspec-ext: Missing file: openspec/extensions.lock.json",
  ])
  assert_eq(unsupported.stderr, ["openspec-ext: Unsupported extension lock"])
}

///|
async test "a hand-edited copy is refused with the local-file message" {
  let root = @async_fs.tmpdir(prefix="tools-hand-edit")
  defer @async_fs.rmdir(root, recursive=true)
  let _ = run_line(["openspec", "install", "--schema", "moonrockz-design", root])
  @async_fs.remove("\{root}/openspec/extensions.lock.json")
  @async_fs.write_file(
    "\{root}/openspec/schemas/moonrockz-design/schema.yaml",
    "name: moonrockz-design\n# local\n",
  )
  let refused = run_line([
    "openspec", "install", "--schema", "moonrockz-design", root,
  ])
  assert_true(refused.exit_code is Failure)
  assert_eq(refused.stderr, [
    "openspec-ext: Local or unmanaged file: openspec/schemas/moonrockz-design/schema.yaml. Review and move it aside before installing.",
  ])
  assert_false(@async_fs.exists("\{root}/openspec/extensions.lock.json"))
}

///|
async test "a check of a linked file names the link as a path" {
  let root = @async_fs.tmpdir(prefix="tools-check-link")
  defer @async_fs.rmdir(root, recursive=true)
  let outside = @async_fs.tmpdir(prefix="tools-check-outside")
  defer @async_fs.rmdir(outside, recursive=true)
  let _ = run_line(["openspec", "install", "--schema", "moonrockz-design", root])
  @async_fs.write_file("\{outside}/x", "x")
  let linked = "\{root}/openspec/schemas/moonrockz-design/NOTICE"
  @async_fs.remove(linked)
  if file_link("\{outside}/x", linked) {
    let checked = run_line(["openspec", "check", root])
    assert_true(checked.exit_code is Failure)
    let sep = if @async.platform is Windows { "\\" } else { "/" }
    assert_eq(
      checked.stderr[0],
      "openspec-ext: Refusing symlink path: \{@async_fs.realpath(root)}\{sep}openspec\{sep}schemas\{sep}moonrockz-design\{sep}NOTICE",
    )
  }
}
