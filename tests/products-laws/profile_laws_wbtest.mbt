// Property-based laws for `moonrockz/mission-control-knowledge/product` (`ProductProfile`) and
// `BuiltinProfile::Product` across all four targets (Task 2.2).

///|
fn profile_knowledge(files : Array[(String, String)]) -> @okf.Knowledge raise {
  let set = @okf.DocumentSet::of_texts(files)
  let profile : &@knowledge.Profile = @product.ProductProfile()
  @knowledge.discover(set, profiles=[profile])
}

///|
test "law: BuiltinProfile::Product parses and round-trips through RuleSourceRef" {
  let parsed = @packs.RuleSourceRef::parse("product")
  @expect.expect(parsed).to_equal(Builtin(Product))
  @expect.expect(@packs.BuiltinProfile::Product.name()).to_equal("product")
  @expect.expect(@packs.builtin_profiles.contains(Product)).to_equal(true)
}

///|
test "law: folder containment is deterministic and explicit links always override it" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let sub = dice.pick(["billing", "core", "payments"])
      let nested = dice.pick(["api", "ledger", "worker"])
      let files : Array[(String, String)] = [
        ("kb/p/index.md", "---\nokf_version: \"0.3\"\ntitle: P\n---\n"),
        (
          "kb/p/\{sub}/product.md",
          "---\ntype: Product\ntitle: Enclosing\n---\n\n## Charter\n\nEnclosing.\n",
        ),
        (
          "kb/p/other/product.md", "---\ntype: Product\ntitle: Explicit\n---\n\n## Charter\n\nExplicit.\n",
        ),
        (
          "kb/p/\{sub}/\{nested}/implicit.md",
          "---\ntype: Component\ntitle: Implicit\n---\n\n## Charter\n\nImplicit.\n",
        ),
        (
          "kb/p/\{sub}/\{nested}/explicit.md",
          "---\ntype: Component\ntitle: Explicit Comp\nproduct: /other/product.md\n---\n\n## Charter\n\nExplicit.\n",
        ),
      ]
      let k1 = profile_knowledge(files)
      let reversed = files.copy()
      reversed.rev_in_place()
      let k2 = profile_knowledge(reversed)
      let b1 = k1.bundles()[0]
      let b2 = k2.bundles()[0]
      let imp_path = @okf.BundlePath("/\{sub}/\{nested}/implicit.md")
      let exp_path = @okf.BundlePath("/\{sub}/\{nested}/explicit.md")
      let imp1 = @product.resolve_component_product(
        k1,
        b1,
        b1.document(imp_path).unwrap(),
      )
      let imp2 = @product.resolve_component_product(
        k2,
        b2,
        b2.document(imp_path).unwrap(),
      )
      let exp1 = @product.resolve_component_product(
        k1,
        b1,
        b1.document(exp_path).unwrap(),
      )
      // Note: because implicit.md and explicit.md are BOTH components in the same
      // nested folder, that nested folder is Ambiguous -> implicit.md must NOT guess,
      // while explicit.md MUST still resolve to `/other/product.md`!
      @expect.expect_all(s => {
        s.expect(imp1, label="deterministic").to_equal(imp2)
        s
        .expect(imp1, label="two components in folder -> no guess")
        .to_equal(Ok(None))
        s
        .expect(exp1, label="explicit overrides folder")
        .to_equal(
          Ok(
            Some(@okf.DocKey::{
              bundle: b1.label(),
              path: @okf.BundlePath("/other/product.md"),
            }),
          ),
        )
      })
    },
    count=100U,
    max_size=12U,
    seed=0x50524410UL,
  )
}

///|
test "law: mixed Product and Component in the same folder never guesses ownership or charter" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.c)
      let dir = dice.pick(["", "sub/"])
      let files : Array[(String, String)] = [
        ("kb/m/index.md", "---\nokf_version: \"0.3\"\ntitle: M\n---\n"),
        ("kb/m/\{dir}product.md", "---\ntype: Product\ntitle: P\n---\n\n# P\n"),
        ("kb/m/\{dir}comp.md", "---\ntype: Component\ntitle: C\n---\n\n# C\n"),
        ("kb/m/\{dir}req.md", "---\ntype: Requirements\ntitle: R\n---\n\n# R\n"),
        (
          "kb/m/\{dir}charter.md",
          "---\ntype: Charter\ntitle: Ch\n---\n\nText.\n",
        ),
      ]
      let k = profile_knowledge(files)
      let b = k.bundles()[0]
      let prod = b.document(@okf.BundlePath("/\{dir}product.md")).unwrap()
      let comp = b.document(@okf.BundlePath("/\{dir}comp.md")).unwrap()
      let req = b.document(@okf.BundlePath("/\{dir}req.md")).unwrap()
      @expect.expect_all(s => {
        s
        .expect(@product.resolve_enclosing_product(b, req), label="req product")
        .to_equal(None)
        s
        .expect(
          @product.resolve_enclosing_component(b, req),
          label="req component",
        )
        .to_equal(None)
        s
        .expect(@product.resolve_charter(k, b, prod), label="prod charter")
        .to_equal(Missing)
        s
        .expect(@product.resolve_charter(k, b, comp), label="comp charter")
        .to_equal(Missing)
      })
    },
    count=60U,
    max_size=10U,
    seed=0x50524411UL,
  )
}

///|
test "law: suite cycle detection terminates and validation produces no duplicate findings" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b ^ seeds.c)
      let n = dice.roll(4) + 2
      let files : Array[(String, String)] = [
        ("kb/c/index.md", "---\nokf_version: \"0.3\"\ntitle: C\n---\n"),
      ]
      for i in 0..<n {
        let target = dice.roll(n)
        let has_suite = dice.roll(3) != 0
        let suite_line = if has_suite { "suite: /p\{target}.md\n" } else { "" }
        let broken_req = if dice.roll(2) == 0 {
          "requirements: [/missing.md, /missing.md]\n"
        } else {
          ""
        }
        files.push(
          (
            "kb/c/p\{i}.md",
            "---\ntype: Product Suite\ntitle: P\{i}\n\{suite_line}\{broken_req}---\n\n## Charter\n\nBody.\n",
          ),
        )
      }
      let k = profile_knowledge(files)
      let cycles = @product.detect_suite_cycles(k)
      let profile : &@knowledge.Profile = @product.ProductProfile()
      let report = @knowledge.validate(
        k,
        [@knowledge.okf_v03_conformance()],
        @okf.FixedClock::at("2026-12-09"),
        profiles=[profile],
      )
      // Verify no duplicate (subject, rule, message) findings.
      let seen : Array[(String, String, String)] = []
      let mut dup = false
      for f in report.findings() {
        let key = (
          f.subject.path_text().unwrap_or(""),
          f.rule.to_string(),
          f.message,
        )
        if seen.contains(key) {
          dup = true
        } else {
          seen.push(key)
        }
      }
      @expect.expect_all(s => {
        s.expect(dup, label="no duplicate findings").to_equal(false)
        s.expect(cycles.length() <= n, label="bounded cycle set").to_equal(true)
      })
    },
    count=120U,
    max_size=12U,
    seed=0x50524412UL,
  )
}

///|
test "law: SemVer validation accepts canonical MAJOR.MINOR.PATCH and rejects malformed forms" {
  @expect.for_all(
    (seeds : Seeds) => {
      let dice = Dice(seeds.a ^ seeds.b)
      let major = dice.roll(20)
      let minor = dice.roll(20)
      let patch = dice.roll(20)
      let pre = dice.pick(["", "-alpha.1", "-rc.0", "-beta"])
      let build = dice.pick(["", "+build.42", "+exp.sha"])
      let valid = "\{major}.\{minor}.\{patch}\{pre}\{build}"
      let leading_zero = "01.\{minor}.\{patch}"
      let two_parts = "\{major}.\{minor}"
      let non_numeric = "v\{major}.\{minor}.\{patch}"
      @expect.expect_all(s => {
        s.expect(@product.is_valid_semver(valid), label=valid).to_equal(true)
        s
        .expect(@product.is_valid_semver(leading_zero), label=leading_zero)
        .to_equal(false)
        s
        .expect(@product.is_valid_semver(two_parts), label=two_parts)
        .to_equal(false)
        s
        .expect(@product.is_valid_semver(non_numeric), label=non_numeric)
        .to_equal(false)
      })
    },
    count=200U,
    max_size=12U,
    seed=0x50524413UL,
  )
}
