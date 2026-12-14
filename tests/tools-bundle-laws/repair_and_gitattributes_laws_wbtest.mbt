// Property-based laws for InstallPolicy repair modes and .gitattributes LF rule merging.

///|
fn pick_agents(seed : UInt32) -> Array[@factory_bundle.Agent] {
  let out : Array[@factory_bundle.Agent] = []
  let all = @factory_bundle.Agent::all()
  for i, agent in all {
    if ((seed >> i) & 1U) == 1U {
      out.push(agent)
    }
  }
  out
}

///|
fn pick_schema(seed : UInt32) -> @extension.SchemaName? {
  match pick(seed, 3) {
    0 => None
    1 => Some(MoonrockzDesign)
    _ => Some(HtmlDesign)
  }
}

///|
fn random_gitattributes_content(seed : UInt32) -> String? {
  match pick(seed, 5) {
    0 => None
    1 => Some("")
    2 => Some("* text=auto\n")
    3 => {
      let existing = @factory_bundle.required_lf_rules([Claude])
      let lines : Array[String] = ["# Existing header", "*.png binary"]
      if pick(seed >> 3, 2) == 0 && existing.length() > 0 {
        lines.push(existing[0].line())
      }
      if pick(seed >> 4, 2) == 0 {
        Some(lines.join("\r\n"))
      } else {
        Some(lines.join("\n"))
      }
    }
    _ => {
      let all = @factory_bundle.required_lf_rules(
        @factory_bundle.Agent::all(),
        openspec_schema=Some(MoonrockzDesign),
      )
      Some(all.map(fn(r) { r.line() }).join("\n") + "\n")
    }
  }
}

///|
test "law: merge_lf_rules is idempotent, preserves existing lines, and satisfies missing_lf_rules" {
  @expect.for_all(
    (s : Seeds) => {
      let include_factory = pick(s.a, 2) == 0
      let selected_agents = pick_agents(s.a >> 1)
      let openspec_schema = pick_schema(s.b)
      let rules = @factory_bundle.required_lf_rules(
        selected_agents,
        openspec_schema~,
        include_factory~,
      )
      let original = random_gitattributes_content(s.c)
      let merged = match @factory_bundle.merge_lf_rules(original, rules) {
        Some(next) => Some(next)
        None => original
      }
      let second = @factory_bundle.merge_lf_rules(merged, rules)
      let remaining = @factory_bundle.missing_lf_rules(merged, rules)
      let original_lines = match original {
        None => []
        Some(text) =>
          text
          .split("\n")
          .map(fn(line) { line.trim_end(chars="\r").to_owned() })
          .filter(fn(line) { line.length() > 0 })
          .collect()
      }
      let merged_text = merged.unwrap_or("")
      let preserved = original_lines
        .iter()
        .all(fn(line) { merged_text.contains(line) })
      @expect.expect_all(e => {
        e.expect(second).to_equal(None)
        e.expect(remaining).to_equal([])
        e.expect(preserved).to_be_true()
      })
    },
    count=100U,
    max_size=20U,
    seed=0xB0D1_1001UL,
  )
}

///|
test "law: InstallPolicy SafeRepair heals CRLF and missing files while refusing real local edits, and ForceRepair always converges" {
  @expect.for_all(
    (s : Seeds) => {
      let layout = layout_for(true)
      let old = generated_bundle(Factory, s.a, s.b, 0)
      let next = generated_bundle(Factory, s.c, s.b, 1)
      let disk = disk_of([])
      apply(
        disk,
        layout,
        install(disk, layout, old, tool("0.3.0"), agents(["claude"])),
      )
      let mut has_real_edit = false
      let mut has_crlf_only = false
      for i, f in old.files() {
        let key = f.path().text()
        match pick(s.d >> (2 * i), 4) {
          0 => () // unchanged
          1 => ignore(disk.remove(key)) // missing
          2 => {
            // CRLF-only drift
            let drifted = crlf(f.content())
            if drifted != f.content() {
              has_crlf_only = true
            }
            disk.set(key, drifted)
          }
          _ => {
            // Genuine non-CRLF local edit
            let edited = replace_one_byte(
              f.content(),
              s.a + i.reinterpret_as_uint(),
            )
            if edited != f.content() {
              has_real_edit = true
            }
            disk.set(key, edited)
          }
        }
      }
      let previous = @bundle.read_lock(layout, lock_of(disk, layout))
      let target = target_of(layout, next, agents(["claude"]))
      let t = tool("0.4.0")
      let safe_refused = try {
        let _ = @bundle.plan_install(
          target~,
          tool=t,
          previous~,
          current=p => disk.get(p.text()),
          policy=SafeRepair,
        )
        false
      } catch {
        _ => true
      }
      let strict_refused = try {
        let _ = @bundle.plan_install(
          target~,
          tool=t,
          previous~,
          current=p => disk.get(p.text()),
          policy=Strict,
        )
        false
      } catch {
        _ => true
      }
      let forced_plan = @bundle.plan_install(
        target~,
        tool=t,
        previous~,
        current=p => disk.get(p.text()),
        policy=ForceRepair,
      ) catch {
        _ => fail("ForceRepair must not refuse")
      }
      apply(disk, layout, forced_plan)
      let after_force = check_all(disk, layout, next, BundleLevel(t))
      @expect.expect_all(e => {
        e.expect(safe_refused).to_equal(has_real_edit)
        if has_crlf_only && !has_real_edit {
          e.expect(strict_refused).to_be_true()
          e.expect(safe_refused).to_be_false()
        }
        e.expect(after_force).to_equal([])
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_1002UL,
  )
}
