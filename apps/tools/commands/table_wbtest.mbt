///|
test "each path of the table is unique" {
  let names = table().map(row => row.name())
  for i, name in names {
    assert_false(names[i + 1:].contains(name), msg=name)
  }
}

///|
test "the longest path wins and help aliases give the help rows" {
  let name = (words : Array[String]) => {
    longest_path(words[:]).map(row => row.name())
  }
  assert_eq(
    name(["factory", "install", "--agents", "all"]),
    Some("factory install"),
  )
  assert_eq(name(["openspec", "-h"]), Some("openspec help"))
  assert_eq(name(["factory", "--help"]), Some("factory help"))
  assert_eq(name(["--help"]), Some("help"))
  assert_eq(name(["factory", "open", "install"]), Some("factory open"))
  assert_eq(name(["factory", "converge"]), Some("factory converge"))
  assert_eq(name(["port", "help"]), Some("port help"))
  assert_eq(name(["port", "--help"]), Some("port help"))
  assert_eq(name(["port", "-h"]), Some("port help"))
  assert_eq(name(["port", "status"]), Some("port status"))
  assert_eq(name(["port", "check", "--source", "../src"]), Some("port check"))
  assert_eq(name(["factory", "unknown"]), None)
  assert_eq(name(["deploy"]), None)
}

///|
test "the factory help has one section for the bundle and one for the ledger" {
  let help = factory_help()
  let bundle = help.find("Factory bundle:").unwrap()
  let ledger = help.find("Factory ledger:").unwrap()
  let checks = help.find("Factory checks:").unwrap()
  assert_true(bundle < ledger)
  assert_true(ledger < checks)
  let bundle_part = help[bundle:ledger].to_owned()
  let ledger_part = help[ledger:checks].to_owned()
  let checks_part = help[checks:].to_owned()
  assert_true(
    bundle_part.contains(
      "  install [--agents LIST] [--profile PROFILE] [--repo PATH]",
    ),
  )
  assert_true(bundle_part.contains("  check [--bundle] [--json] [--repo PATH]"))
  assert_true(
    checks_part.contains(
      "  converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]",
    ),
  )
  for row in table() {
    if row.section() is FactoryLedger {
      assert_true(ledger_part.contains("  \{row.path()[1]} "), msg=row.name())
      assert_false(bundle_part.contains("  \{row.path()[1]} "), msg=row.name())
    }
  }
  assert_false(ledger_part.contains("  install "))
}

///|
test "the usage lists each command that is not a help row" {
  let text = usage()
  for row in table() {
    if row.section()
      is (Main | OpenSpec | Standards | FactoryBundle | FactoryCheck | Port) &&
      row.path()[row.path().length() - 1] != "help" {
      assert_true(text.contains("  \{row.name()}"), msg=row.name())
    }
  }
}

///|
test "port help lists status and check with their options" {
  let help = port_help()
  assert_true(
    help.contains("  status [--repo PATH] [--manifest PATH] [--json]"),
    msg=help,
  )
  assert_true(
    help.contains(
      "  check [--source PATH] [--compare REV] [--repo PATH] [--manifest PATH] [--json]",
    ),
    msg=help,
  )
}
