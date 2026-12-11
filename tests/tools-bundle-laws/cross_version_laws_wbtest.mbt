// Cross-version laws of design CHK-1 (task 1.6): a release A and a later release B whose bundle
// has more files, a new selection key `profile` and a new agent id `zed`.

///|
fn rules_a() -> Array[@bundle.SelectionRule] {
  [@bundle.SelectionRule("agents", ["claude", "codex"])]
}

///|
fn rules_b() -> Array[@bundle.SelectionRule] {
  [
    @bundle.SelectionRule("agents", ["claude", "codex", "zed"]),
    @bundle.SelectionRule("profile", ["scala"]),
  ]
}

///|
fn selection_b() -> @bundle.Selection {
  @bundle.Selection([("agents", ["claude", "zed"]), ("profile", ["scala"])]) catch {
    error => abort("generator selection_b: \{error}")
  }
}

///|
/// Edit a generated subset of the files that the lock records, and give the expected drift
/// lines in path order.
fn edit_some(
  disk : Map[String, Bytes],
  bundle : @bundle.Bundle,
  seed : UInt32,
) -> Array[String] {
  let edited = []
  for i, file in bundle.files() {
    if bit(seed, i) {
      disk.set(file.path().text(), replace_one_byte(file.content(), seed >> i))
      edited.push(file.path())
    }
  }
  edited.sort()
  edited.map(p => "drift \{p.text()}")
}

///|
fn factory_check(
  disk : Map[String, Bytes],
  rules : Array[@bundle.SelectionRule],
  bundle : @bundle.Bundle,
  level : @bundle.CheckLevel,
) -> Array[String] {
  let layout = @bundle.factory_layout(rules)
  codes(
    @bundle.check(
      layout~,
      bundle=_ => bundle,
      expected=Factory,
      lock=lock_of(disk, layout),
      file=p => disk.get(p.text()),
      level~,
    ),
  )
}

///|
test "law: each release checks the lock of the other with no problem at the snapshot level and one tool-version line at the bundle level" {
  @expect.for_all(
    (s : Seeds) => {
      // Guarantee that release B strictly adds at least one path that release A does not have.
      let extra = pick(s.c, path_pool.length())
      let extra_bit = 1U << extra
      let raw_a = s.a & extra_bit.lnot() & 0xFFU
      let mask_a = if raw_a == 0U {
        1U << ((extra + 1) % path_pool.length())
      } else {
        raw_a
      }
      let mask_b = mask_a | s.c | extra_bit
      let a = generated_bundle(Factory, mask_a, s.b, 0)
      let b = generated_bundle(Factory, mask_b, s.b, 1)
      let extra_path = mpath(path_pool[extra])
      let tool_a = tool("0.3.0")
      let tool_b = tool("0.4.0")
      // Release A installed, release B checks.
      let disk_a = disk_of([])
      apply(
        disk_a,
        @bundle.factory_layout(rules_a()),
        install(
          disk_a,
          @bundle.factory_layout(rules_a()),
          a,
          tool_a,
          agents(["claude"]),
        ),
      )
      let clean_b_on_a = factory_check(disk_a, rules_b(), b, SnapshotLevel)
      let clean_bundle_b_on_a = factory_check(
        disk_a,
        rules_b(),
        b,
        BundleLevel(tool_b),
      )
      let drift_a = edit_some(disk_a, a, s.d)
      let edited_b_on_a = factory_check(
        disk_a,
        rules_b(),
        b,
        BundleLevel(tool_b),
      )
      // Release B installed, release A checks.
      let disk_b = disk_of([])
      apply(
        disk_b,
        @bundle.factory_layout(rules_b()),
        install(
          disk_b,
          @bundle.factory_layout(rules_b()),
          b,
          tool_b,
          selection_b(),
        ),
      )
      let clean_a_on_b = factory_check(disk_b, rules_a(), a, SnapshotLevel)
      let clean_bundle_a_on_b = factory_check(
        disk_b,
        rules_a(),
        a,
        BundleLevel(tool_a),
      )
      let drift_b = edit_some(disk_b, b, s.d)
      let edited_a_on_b = factory_check(
        disk_b,
        rules_a(),
        a,
        BundleLevel(tool_a),
      )
      @expect.expect_all(e => {
        e.expect(a.file(extra_path) is None).to_be_true()
        e.expect(b.file(extra_path) is Some(_)).to_be_true()
        e.expect(b.files().length() > a.files().length()).to_be_true()
        e.expect(clean_b_on_a).to_equal([])
        e.expect(clean_bundle_b_on_a).to_equal(["tool-version"])
        e.expect(edited_b_on_a).to_equal(["tool-version", ..drift_a])
        e.expect(clean_a_on_b).to_equal([])
        e.expect(clean_bundle_a_on_b).to_equal(["tool-version"])
        e.expect(edited_a_on_b).to_equal(["tool-version", ..drift_b])
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0006UL,
  )
}

///|
test "law: a bundle check of the same version with an unknown key or agent id gives only unsupported-lock" {
  @expect.for_all(
    (s : Seeds) => {
      let layout = @bundle.factory_layout(rules_a())
      let a = generated_bundle(Factory, s.a, s.b, 0)
      let t = tool("0.3.0")
      let disk = disk_of([])
      apply(disk, layout, install(disk, layout, a, t, agents(["claude"])))
      let _ = edit_some(disk, a, s.d)
      let lock = lock_of(disk, layout).unwrap()
      let results = []
      for
        edited in [
          lock.replace(
            old="\"selection\": {",
            new="\"selection\": {\n    \"profile\": [],",
          ),
          lock.replace(old="\"claude\"", new="\"claude\",\n      \"zed\""),
        ] {
        disk.set(layout.path().text(), @utf8.encode(edited))
        results.push(factory_check(disk, rules_a(), a, BundleLevel(t)))
      }
      @expect.expect_all(e => {
        for r in results {
          e.expect(r).to_equal(["unsupported-lock"])
        }
      })
    },
    count=60U,
    max_size=20U,
    seed=0xB0D1_0007UL,
  )
}

///|
fn profile_rules() -> Array[@bundle.SelectionRule] {
  [
    @bundle.SelectionRule("agents", ["claude", "codex"]),
    @bundle.SelectionRule::single("profile", [
      "moonbit", "scala3-sbt-kyo", "custom",
    ]),
  ]
}

///|
fn agents_and_profile(
  ids : Array[String],
  profile : String,
) -> @bundle.Selection {
  @bundle.Selection([("agents", ids), ("profile", [profile])]) catch {
    error => abort("generator agents_and_profile: \{error}")
  }
}

///|
test "law: a single-valued profile rule stays compatible with 0.3.0 locks and rejects malformed same-version locks with zero reads" {
  @expect.for_all(
    (s : Seeds) => {
      let layout_030 = @bundle.factory_layout(rules_a())
      let layout_040 = @bundle.factory_layout(profile_rules())
      let b = generated_bundle(Factory, s.a, s.b, 0)
      let tool_030 = tool("0.3.0")
      let tool_040 = tool("0.4.0")
      // 0.3.0 lock without profile: snapshot passes, cross-version bundle reports only
      // tool-version + local drift.
      let disk_030 = disk_of([])
      apply(
        disk_030,
        layout_030,
        install(disk_030, layout_030, b, tool_030, agents(["claude"])),
      )
      let snap_ok = factory_check(disk_030, profile_rules(), b, SnapshotLevel)
      let drift = edit_some(disk_030, b, s.d)
      let cross_problems = factory_check(
        disk_030,
        profile_rules(),
        b,
        BundleLevel(tool_040),
      )
      // Same-version 0.4.0 locks omitting profile, with 0 profiles, or with 2 profiles
      // report only unsupported-lock and perform zero file reads.
      let disk_040 = disk_of([])
      apply(
        disk_040,
        layout_040,
        install(
          disk_040,
          layout_040,
          b,
          tool_040,
          agents_and_profile(["claude"], "moonbit"),
        ),
      )
      let _ = edit_some(disk_040, b, s.c)
      let valid_040 = lock_of(disk_040, layout_040).unwrap()
      let omitted = @bundle.lock_text(
        target_of(layout_030, b, agents(["claude"])),
        tool_040,
      )
      let empty_profile = valid_040.replace(old="\"moonbit\"", new="")
      let two_profiles = valid_040.replace(
        old="\"moonbit\"",
        new="\"moonbit\", \"custom\"",
      )
      let bad_results = []
      let bad_read_counts = []
      let bad_planned_counts = []
      for bad_lock in [omitted, empty_profile, two_profiles] {
        let reads = []
        let problems = @bundle.check(
          layout=layout_040,
          bundle=_ => b,
          expected=Factory,
          lock=Some(bad_lock),
          file=p => {
            reads.push(p.text())
            disk_040.get(p.text())
          },
          level=BundleLevel(tool_040),
        )
        let planned = @bundle.check_reads(
          layout=layout_040,
          bundle=_ => b,
          expected=Factory,
          lock=Some(bad_lock),
          level=BundleLevel(tool_040),
        )
        bad_results.push(codes(problems))
        bad_read_counts.push(reads.length())
        bad_planned_counts.push(planned.length())
      }
      @expect.expect_all(e => {
        e.expect(snap_ok).to_equal([])
        e.expect(cross_problems).to_equal(["tool-version", ..drift])
        for i in 0..<bad_results.length() {
          e.expect(bad_results[i]).to_equal(["unsupported-lock"])
          e.expect(bad_read_counts[i]).to_equal(0)
          e.expect(bad_planned_counts[i]).to_equal(0)
        }
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0008UL,
  )
}

///|
test "law: switching from a named profile to custom retires an unedited profile.md and refuses an edited one" {
  let profile_path = mpath(".agents/factory/profile.md")
  @expect.for_all(
    (s : Seeds) => {
      let layout = @bundle.factory_layout(profile_rules())
      let tool_040 = tool("0.4.0")
      let base = generated_bundle(Factory, s.a, s.b, 0)
      let profile_bytes = @utf8.encode(
        content_pool[pick(s.c, content_pool.length())],
      )
      let known = [..base.known(), profile_path]
      let named_files = [
        ..base.files(),
        @bundle.ManagedFile(profile_path, profile_bytes),
      ]
      let named_bundle = @bundle.Bundle(Factory, files=named_files, known~) catch {
        error => abort("generator named_bundle: \{error}")
      }
      let custom_bundle = @bundle.Bundle(Factory, files=base.files(), known~) catch {
        error => abort("generator custom_bundle: \{error}")
      }
      let disk = disk_of([])
      apply(
        disk,
        layout,
        install(
          disk,
          layout,
          named_bundle,
          tool_040,
          agents_and_profile(["claude"], "scala3-sbt-kyo"),
        ),
      )
      // Unedited profile.md is retired on switch to custom.
      let unedited_disk = disk.copy()
      let plan = install(
        unedited_disk,
        layout,
        custom_bundle,
        tool_040,
        agents_and_profile(["claude"], "custom"),
      )
      let deleted_paths = plan.deletes().map(p => p.text())
      apply(unedited_disk, layout, plan)
      let retired_absent = unedited_disk.get(profile_path.text()) is None
      // Edited profile.md causes EditedRetired refusal.
      let edited_disk = disk.copy()
      edited_disk.set(profile_path.text(), replace_one_byte(profile_bytes, s.d))
      let refused = try {
        let _ = install(
          edited_disk,
          layout,
          custom_bundle,
          tool_040,
          agents_and_profile(["claude"], "custom"),
        )
        None
      } catch {
        error => Some(error)
      }
      let is_edited_retired = match refused {
        Some(EditedRetired(p)) => p == profile_path
        _ => false
      }
      @expect.expect_all(e => {
        e.expect(deleted_paths).to_equal([".agents/factory/profile.md"])
        e.expect(retired_absent).to_be_true()
        e.expect(is_edited_retired).to_be_true()
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0009UL,
  )
}
