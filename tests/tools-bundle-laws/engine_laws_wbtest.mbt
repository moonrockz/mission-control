// Laws of the install engine of `moonrockz/openspec-ext/bundle` (tasks 1.5 and 1.6).

///|
let laws_layouts : ReadOnlyArray[(@bundle.BundleName, Bool)] = [
  (Factory, true),
  (HtmlDesign, false),
]

///|
fn layout_for(factory : Bool) -> @bundle.LockLayout {
  if factory {
    @bundle.factory_layout(factory_rules())
  } else {
    @bundle.openspec_layout()
  }
}

///|
fn selection_for(factory : Bool) -> @bundle.Selection {
  if factory {
    agents(["claude"])
  } else {
    @bundle.Selection::empty()
  }
}

///|
fn check_all(
  disk : Map[String, Bytes],
  layout : @bundle.LockLayout,
  bundle : @bundle.Bundle,
  level : @bundle.CheckLevel,
) -> Array[String] {
  codes(
    @bundle.check(
      layout~,
      bundle=_ => bundle,
      expected=bundle.name(),
      lock=lock_of(disk, layout),
      file=p => disk.get(p.text()),
      level~,
    ),
  )
}

///|
test "law: install then check gives no problem, and a second install plans no write" {
  @expect.for_all(
    (s : Seeds) => {
      for case in laws_layouts {
        let (name, factory) = case
        let layout = layout_for(factory)
        let bundle = generated_bundle(name, s.a, s.b, 0)
        let t = tool("0.3.0")
        let disk = disk_of([])
        let first = install(disk, layout, bundle, t, selection_for(factory))
        apply(disk, layout, first)
        let second = install(disk, layout, bundle, t, selection_for(factory))
        @expect.expect_all(e => {
          e.expect(check_all(disk, layout, bundle, SnapshotLevel)).to_equal([])
          e.expect(check_all(disk, layout, bundle, BundleLevel(t))).to_equal([])
          e.expect(second.writes().length()).to_equal(0)
          e.expect(second.deletes().length()).to_equal(0)
          e.expect(second.lock()).to_equal(first.lock())
        })
      }
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0001UL,
  )
}

///|
test "law: an install refuses exactly when a destination is a local edit, and reads only its paths" {
  @expect.for_all(
    (s : Seeds) => {
      let layout = layout_for(true)
      let bundle = generated_bundle(Factory, s.a, s.b, 0)
      let disk = disk_of([])
      for i, file in bundle.files() {
        match pick(s.c >> (2 * i), 4) {
          0 => ()
          1 => disk.set(file.path().text(), file.content())
          2 =>
            disk.set(
              file.path().text(),
              replace_one_byte(file.content(), s.d >> i),
            )
          _ => disk.set(file.path().text(), crlf(file.content()))
        }
      }
      let edited = bundle
        .files()
        .iter()
        .any(f => disk.get(f.path().text()) is Some(b) && b != f.content())
      let read = []
      let previous = @bundle.read_lock(layout, None)
      let target = target_of(layout, bundle, agents(["codex"]))
      let refused = try {
        let _ = @bundle.plan_install(target~, tool=tool("0.3.0"), previous~, current=p => {
          read.push(p)
          disk.get(p.text())
        })
        false
      } catch {
        _ => true
      }
      let allowed = @bundle.install_reads(bundle, previous)
      @expect.expect_all(e => {
        e.expect(refused).to_equal(edited)
        e.expect(read.iter().all(p => allowed.contains(p))).to_be_true()
      })
    },
    count=100U,
    max_size=20U,
    seed=0xB0D1_0002UL,
  )
}

///|
test "law: no planned delete is outside the known paths, and the lock depends only on the tool and the selection" {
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
      let known = next.known()
      let plan = install(disk, layout, next, tool("0.4.0"), agents(["claude"]))
      let clean = disk_of([])
      let fresh = install(
        clean,
        layout,
        next,
        tool("0.4.0"),
        agents(["claude"]),
      )
      @expect.expect_all(e => {
        e.expect(plan.deletes().iter().all(p => known.contains(p))).to_be_true()
        e.expect(plan.lock()).to_equal(fresh.lock())
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0003UL,
  )
}

///|
test "law: the CRLF form of a file gives line-endings, and a one-byte replacement gives drift" {
  @expect.for_all(
    (s : Seeds) => {
      for case in laws_layouts {
        let (name, factory) = case
        let layout = layout_for(factory)
        let bundle = generated_bundle(name, s.a, s.b, 0)
        let t = tool("0.3.0")
        let disk = disk_of([])
        apply(
          disk,
          layout,
          install(disk, layout, bundle, t, selection_for(factory)),
        )
        let files = bundle.files()
        let file = files[pick(s.c, files.length())]
        let path = file.path().text()
        disk.set(path, crlf(file.content()))
        let line_endings = check_all(disk, layout, bundle, SnapshotLevel)
        disk.set(path, replace_one_byte(file.content(), s.d))
        let drift = check_all(disk, layout, bundle, SnapshotLevel)
        @expect.expect_all(e => {
          e.expect(line_endings).to_equal(["line-endings \{path}"])
          e.expect(drift).to_equal(["drift \{path}"])
        })
      }
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0004UL,
  )
}

///|
/// Texts that are not managed paths, made from a generated segment.
fn forbidden_forms(segment : String) -> Array[String] {
  [
    "",
    "/" + segment,
    segment + "/",
    segment + "//" + segment,
    "./" + segment,
    "../" + segment,
    segment + "/../" + segment,
    segment + "\\" + segment,
    "C:" + segment,
    segment + ":" + segment,
    segment + "<" + segment,
    segment + ">" + segment,
    segment + "\"" + segment,
    segment + "|" + segment,
    segment + "?" + segment,
    segment + "*" + segment,
    segment + "\u{0}",
    segment + "\t" + segment,
    segment + "\r" + segment,
    segment + "\n" + segment,
    segment + " ",
    segment + ".",
    segment + " /" + segment,
    "CON",
    "nul.txt",
    segment + "/COM1",
    segment + "/COM\u{b9}.txt",
    segment + "/com\u{b3}.md",
    segment + "/lpt9.md",
    segment + "/LPT\u{b2}",
    ".git",
    ".GIT/config",
    ".git/HEAD",
    ".gitattributes",
    ".gitignore",
    ".gitkeep",
    "GIT~1",
    "git~2.txt",
    segment + "/GIT~12/config",
    segment + "\u{80}" + segment,
    segment + "\u{9f}" + segment,
    segment + "\u{061c}" + segment,
    segment + "\u{200e}" + segment,
    segment + "\u{200f}" + segment,
    segment + "\u{2028}" + segment,
    segment + "\u{2029}" + segment,
    segment + "\u{202a}" + segment,
    segment + "\u{202e}" + segment,
    segment + "\u{2066}" + segment,
    segment + "\u{2069}" + segment,
    ".",
    "..",
  ]
}

///|
test "law: a managed path refuses each forbidden form, and a lock with such a key is unsupported and reads no path" {
  @expect.for_all(
    (s : Seeds) => {
      let segment = ["a", "skills", "x.md", "SKILL.md", "-", "_x"][pick(s.a, 6)]
      let layout = layout_for(true)
      let bundle = generated_bundle(Factory, s.b, s.c, 0)
      let target = target_of(layout, bundle, agents(["claude"]))
      let results = []
      for text in forbidden_forms(segment) {
        let parses = try {
          let _ = @bundle.ManagedPath(text)
          true
        } catch {
          _ => false
        }
        let files = Json::object(
          Map::from_array([(text, Json::string("0".repeat(64)))]),
        )
        let lock : Json = {
          "format": 1,
          "bundle": "factory",
          "tool": "moonrockz/mission-control-tools",
          "version": "0.3.0",
          "selection": { "agents": ["claude"] },
          "files": files,
        }
        let previous = @bundle.read_lock(layout, Some(lock.stringify()))
        let reads = []
        let refusal = try {
          let _ = @bundle.plan_install(target~, tool=tool("0.3.0"), previous~, current=p => {
            reads.push(p)
            None
          })
          false
        } catch {
          UnsupportedLock(_) => true
          _ => false
        }
        let checked = check_all(
          disk_of([(layout.path().text(), @utf8.encode(lock.stringify()))]),
          layout,
          bundle,
          SnapshotLevel,
        )
        results.push((parses, refusal, reads.length(), checked))
      }
      @expect.expect_all(e => {
        for r in results {
          e.expect(r.0).to_be_false()
          e.expect(r.1).to_be_true()
          e.expect(r.2).to_equal(0)
          e.expect(r.3).to_equal(["unsupported-lock"])
        }
      })
    },
    count=40U,
    max_size=20U,
    seed=0xB0D1_0005UL,
  )
}

///|
test "law: any lock written from a valid LockTarget round-trips through read_lock and passes same-version Bundle check" {
  let known_agents : ReadOnlyArray[String] = ["claude", "codex", "cursor"]
  let known_profiles : ReadOnlyArray[String] = ["scala", "moonbit"]
  let writer_rules : Array[@bundle.SelectionRule] = [
    @bundle.SelectionRule("agents", ["claude", "codex", "cursor"]),
    @bundle.SelectionRule("profile", ["scala", "moonbit"]),
  ]
  @expect.for_all(
    (s : Seeds) => {
      let version = "\{pick(s.d, 5)}.\{pick(s.d >> 4, 10)}.\{pick(s.d >> 8, 10)}"
      let t = tool(version)
      // 1. OpenSpec layout with HtmlDesign or MoonrockzDesign.
      let schema_name : @bundle.BundleName = if bit(s.a, 0) {
        HtmlDesign
      } else {
        MoonrockzDesign
      }
      let os_layout = @bundle.openspec_layout()
      let os_bundle = generated_bundle(schema_name, s.a, s.b, 0)
      let os_target = @bundle.LockTarget(
        os_layout,
        os_bundle,
        @bundle.Selection::empty(),
      )
      let os_text = @bundle.lock_text(os_target, t)
      let os_parsed = @bundle.read_lock(os_layout, Some(os_text))
      let os_disk = disk_of(
        os_bundle.files().map(f => (f.path().text(), f.content())),
      )
      os_disk.set(os_layout.path().text(), @utf8.encode(os_text))
      let os_bundle_problems = check_all(
        os_disk,
        os_layout,
        os_bundle,
        BundleLevel(t),
      )
      // 2. Factory layout with non-empty unique known agents and optional known extra key.
      let chosen_agents = []
      for i, id in known_agents {
        if bit(s.c, i) {
          chosen_agents.push(id)
        }
      }
      if chosen_agents.is_empty() {
        chosen_agents.push(known_agents[pick(s.c >> 4, known_agents.length())])
      }
      let entries : Array[(String, Array[String])] = [("agents", chosen_agents)]
      if bit(s.c, 5) {
        let profile = known_profiles[pick(s.c >> 6, known_profiles.length())]
        entries.push(("profile", [profile]))
      }
      let fac_selection = @bundle.Selection(entries)
      let fac_layout = @bundle.factory_layout(writer_rules)
      let fac_bundle = generated_bundle(Factory, s.b, s.a, 1)
      let fac_target = @bundle.LockTarget(fac_layout, fac_bundle, fac_selection)
      let fac_text = @bundle.lock_text(fac_target, t)
      let fac_parsed = @bundle.read_lock(fac_layout, Some(fac_text))
      let fac_disk = disk_of(
        fac_bundle.files().map(f => (f.path().text(), f.content())),
      )
      fac_disk.set(fac_layout.path().text(), @utf8.encode(fac_text))
      let fac_bundle_problems = check_all(
        fac_disk,
        fac_layout,
        fac_bundle,
        BundleLevel(t),
      )
      // 3. Mismatched layout/bundle, unknown selection key/value, and duplicate keys are rejected.
      let wrong_os = try {
        let _ = @bundle.LockTarget(
          os_layout,
          fac_bundle,
          @bundle.Selection::empty(),
        )
        false
      } catch {
        WrongBundle(Factory) => true
        _ => false
      }
      let bad_key_selection = @bundle.Selection([
        ("agents", ["claude"]),
        ("unknown", ["x"]),
      ])
      let unknown_key = try {
        let _ = @bundle.LockTarget(fac_layout, fac_bundle, bad_key_selection)
        false
      } catch {
        UnknownTargetChoice(Key("unknown")) => true
        _ => false
      }
      let unknown_agent = try {
        let _ = @bundle.LockTarget(fac_layout, fac_bundle, agents(["zed"]))
        false
      } catch {
        UnknownTargetChoice(Value(key="agents", value="zed")) => true
        _ => false
      }
      let dup_key = try {
        let _ = @bundle.Selection([
          ("agents", ["claude"]),
          ("agents", ["codex"]),
        ])
        false
      } catch {
        DuplicateKey("agents") => true
        _ => false
      }
      @expect.expect_all(e => {
        e
        .expect(
          os_parsed is Locked(lock) &&
          lock.name() == schema_name &&
          lock.writer() is WrittenBy(w) &&
          w == t &&
          lock.selection() == @bundle.Selection::empty() &&
          lock.unknown().is_empty() &&
          lock.files().map(x => x.0) == os_bundle.files().map(f => f.path()),
        )
        .to_be_true()
        e.expect(os_bundle_problems).to_equal([])
        e
        .expect(
          fac_parsed is Locked(lock) &&
          lock.name() == Factory &&
          lock.writer() is WrittenBy(w) &&
          w == t &&
          lock.selection() == fac_selection &&
          lock.unknown().is_empty() &&
          lock.files().map(x => x.0) == fac_bundle.files().map(f => f.path()),
        )
        .to_be_true()
        e.expect(fac_bundle_problems).to_equal([])
        e.expect(wrong_os).to_be_true()
        e.expect(unknown_key).to_be_true()
        e.expect(unknown_agent).to_be_true()
        e.expect(dup_key).to_be_true()
      })
    },
    count=80U,
    max_size=20U,
    seed=0xB0D1_0008UL,
  )
}

///|
test "law: a lock with an unknown top-level field gives UnsupportedLock on install (writing nothing) and unsupported-lock on check" {
  let unknown_keys : ReadOnlyArray[String] = [
    "profile", "extra", "metadata", "signature", "selection_v2",
  ]
  @expect.for_all(
    (s : Seeds) => {
      let extra_key = unknown_keys[pick(s.a, unknown_keys.length())]
      let t = tool("0.3.0")
      for case in laws_layouts {
        let (name, factory) = case
        let layout = layout_for(factory)
        let bundle = generated_bundle(name, s.b, s.c, 0)
        let selection = selection_for(factory)
        let target = target_of(layout, bundle, selection)
        let base_lock = @bundle.lock_text(target, t)
        let injected = base_lock.replace(
          old="{\n",
          new="{\n  \"\{extra_key}\": 1,\n",
        )
        let previous = @bundle.read_lock(layout, Some(injected))
        let reads : Array[@bundle.ManagedPath] = []
        let refusal = try {
          let _ = @bundle.plan_install(target~, tool=t, previous~, current=p => {
            reads.push(p)
            None
          })
          None
        } catch {
          error => Some(error)
        }
        let disk = disk_of(
          bundle.files().map(f => (f.path().text(), f.content())),
        )
        disk.set(layout.path().text(), @utf8.encode(injected))
        let snapshot_codes = check_all(disk, layout, bundle, SnapshotLevel)
        let bundle_codes = check_all(disk, layout, bundle, BundleLevel(t))
        @expect.expect_all(e => {
          e
          .expect(
            previous is Unsupported(UnknownTopLevelField(k)) && k == extra_key,
          )
          .to_be_true()
          e
          .expect(
            refusal is Some(UnsupportedLock(UnknownTopLevelField(k))) &&
            k == extra_key,
          )
          .to_be_true()
          e.expect(reads.length()).to_equal(0)
          e.expect(snapshot_codes).to_equal(["unsupported-lock"])
          e.expect(bundle_codes).to_equal(["unsupported-lock"])
        })
      }
    },
    count=60U,
    max_size=20U,
    seed=0xB0D1_0009UL,
  )
}
