///|
/// Declaration order does not affect the linked policy. Imports, including
/// repeated aliases, select modules in order of first use.
test "law: library selection depends only on direct imports" {
  @expect.for_all(
    (choices : Array[UInt32]) => {
      let declarations = ["alpha", "beta", "gamma"]
      let selected : Array[String] = []
      let imports = StringBuilder()
      for i, choice in choices {
        let name = declarations[(choice % 3U).reinterpret_as_int()]
        if !selected.contains(name) {
          selected.push(name)
        }
        let path = if choice % 2U == 0U {
          "data.lib.\{name}"
        } else {
          "data[\"lib\"][\"\{name}\"]"
        }
        imports.write_string("      import \{path} as alias_\{i}\n")
      }
      fn read(names : Array[String]) -> @packs.Check raise {
        let yaml = StringBuilder()
        yaml.write_string("pack: example\nrego-libraries:\n")
        for name in names {
          yaml.write_string(
            "  - |\n    package lib.\{name}\n    enabled := true\n",
          )
        }
        yaml.write_string(
          "rules:\n  - name: sample\n    rego: |\n      package check\n",
        )
        yaml.write_string(imports.to_string())
        yaml.write_string("      deny := []\n")
        let pack = @packs.RulePack(
          @packs.PackOrigin("sample.yaml"),
          yaml.to_string(),
        )
        pack.rules()[0].check()
      }
      let first = read(declarations)
      let second = read(["gamma", "beta", "alpha"])
      guard first is Rego(check) else { fail("expected Rego") }
      let expected = selected.map(name => {
        "package lib.\{name}\nenabled := true\n"
      })
      @expect.expect_all(s => {
        s.expect(check.library_sources().iter().collect()).to_equal(expected)
        s.expect(first).to_equal(second)
      })
    },
    count=32,
    max_size=9,
    max_shrinks=50,
    seed=2026,
  )
}
