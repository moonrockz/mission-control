Feature: Rego v1 Tier-2 standard library and pure test runner

  Scenario: Evaluate Tier-2 encoding, URI, semver, units, regex, glob, template and AST built-ins
    Given the Rego v1 policy module:
      """rego
      package stdlib_demo

      summary := {
        "b64": base64.decode(base64.encode("hello")),
        "hex": hex.decode(hex.encode("ok")),
        "uri_host": uri.parse("https://example.com:8443/p?q=1#f").hostname,
        "semver": semver.compare("1.10.0", "1.2.0"),
        "bytes": units.parse_bytes("2KiB"),
        "regex": regex.replace("a1b2", "[0-9]", "X"),
        "glob": glob.match("docs/**/*.{md,yaml}", ["/"], "docs/adr/001.md"),
        "tmpl": strings.render_template("hi {{.name}}", {"name": "ada"}),
        "ast_pkg": rego.parse_module("x.rego", "package foo.bar\np := 1\n")["package"].path[1].value,
      }
      """
    When the query "data.stdlib_demo.summary" is evaluated
    Then the first result JSON equals "{\"ast_pkg\":\"foo\",\"b64\":\"hello\",\"bytes\":2048,\"glob\":true,\"hex\":\"ok\",\"regex\":\"aXbX\",\"semver\":1,\"tmpl\":\"hi ada\",\"uri_host\":\"example.com\"}"

  Scenario: Injected Clock and RandomSeed control time, rand and uuid deterministically
    Given the Rego v1 policy module:
      """rego
      package det_demo

      out := {
        "now": time.now_ns(),
        "next_month": time.date(time.add_date(time.parse_rfc3339_ns("2024-01-31T12:00:00Z"), 0, 1, 0)),
        "rand_same": rand.intn("k", 100) == rand.intn("k", 100),
        "uuid_same": uuid.rfc4122("k") == uuid.rfc4122("k"),
        "uuid_ver": uuid.parse(uuid.rfc4122("k")).version,
      }
      """
    And the engine clock is set to "1700000000000000000" nanoseconds and random seed 77
    When the query "data.det_demo.out" is evaluated
    Then the first result JSON equals "{\"next_month\":[2024,3,2],\"now\":1700000000000000000,\"rand_same\":true,\"uuid_same\":true,\"uuid_ver\":4}"

  Scenario: Pure run_tests discovers, filters and classifies Rego test rules
    Given the Rego v1 policy module:
      """rego
      package suite_test

      test_pass if {
        semver.is_valid("1.2.3-rc.1")
      }

      test_fail if {
        1 == 2
      }

      todo_test_skip if {
        false
      }

      test_conflict := 1 if { true }
      test_conflict := 2 if { true }
      """
    When pure Rego tests are run with filter ""
    Then the test report has 1 passed, 1 failed, 1 skipped and 1 error
    When pure Rego tests are run with filter "data.suite_test.test_pass"
    Then the test report has 1 passed, 0 failed, 0 skipped and 0 error
