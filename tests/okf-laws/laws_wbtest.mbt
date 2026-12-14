///|
/// The `status` key, as a typed frontmatter key.
let status_key : @okf.FieldKey = @okf.FieldKey("status") catch { _ => panic() }

///|
test "law: loading keeps every frontmatter key in order and every scalar as written" {
  @expect.for_all(
    (input : BundleCase) => {
      let b = input.bundle()
      @expect.expect_all(s => {
        for i, p in input.paths() {
          guard b.document(@okf.BundlePath(p)) is Some(doc) else {
            s.expect(p, label="missing").to_equal("")
            continue
          }
          let extras = input.extras(i)
          let expected_keys = ["type", "title", "description"] +
            extras.map(kv => kv.0)
          s
          .expect(doc.metadata().keys(), label="keys of \{p}")
          .to_equal(expected_keys)
          for kv in extras {
            s
            .expect(doc.metadata().text(kv.0), label="\{kv.0} of \{p}")
            .to_equal(Some(kv.1))
          }
        }
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=2001,
  )
}

///|
test "law: a Concept ID and its path convert both ways" {
  @expect.for_all(
    (input : BundleCase) => {
      @expect.expect_all(s => {
        for p in input.paths() {
          let path = @okf.BundlePath(p) catch { _ => panic() }
          guard @okf.ConceptId::of_path(path) is Some(id) else { panic() }
          s.expect(id.to_path(), label="path").to_equal(path)
          s
          .expect(
            @okf.ConceptId(id.to_string()) catch {
              _ => panic()
            },
            label="id",
          )
          .to_equal(id)
        }
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=2002,
  )
}

///|
test "law: each resolved link has exactly one matching backlink" {
  @expect.for_all(
    (input : BundleCase) => {
      let k = @okf.Knowledge([input.bundle()])
      let g = @okf.Graph::build(k)
      @expect.expect_all(s => {
        let mut resolved = 0
        for e in g.edges() {
          match e.target {
            Doc(key) => {
              resolved += 1
              let matches = g.backlinks(key).iter().filter(b => b == e).count()
              s
              .expect(matches, label="backlinks of \{key.to_string()}")
              .to_equal(1)
            }
            _ => ()
          }
        }
        let total = k
          .documents()
          .fold(init=0, (acc, pair) => {
            acc + g.backlinks(@okf.DocKey::of(pair.0, pair.1)).length()
          })
        s.expect(total, label="backlink count").to_equal(resolved)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=2003,
  )
}

///|
test "law: a key edit changes only the key line, and repeating it changes nothing" {
  @expect.for_all(
    (input : BundleCase) => {
      @expect.expect_all(s => {
        for i, _ in input.paths() {
          let text = input.concept_text(i)
          let r = @edit.set_key(text, status_key, "draft") catch {
            _ => panic()
          }
          let before = @okf.split_lines(text).map(l => l.text)
          let after = @okf.split_lines(r.text).map(l => l.text)
          s
          .expect(after.length(), label="one added line")
          .to_equal(before.length() + 1)
          s
          .expect(after.filter(l => !before.contains(l)), label="new lines")
          .to_equal(["status: draft"])
          s
          .expect(@okf.detect_line_ending(r.text), label="line ending")
          .to_equal(@okf.detect_line_ending(text))
          let again = @edit.set_key(r.text, status_key, "draft") catch {
            _ => panic()
          }
          s.expect(again.changed, label="idempotent").to_equal(false)
          let removed = @edit.remove_key(r.text, status_key) catch {
            _ => panic()
          }
          s.expect(removed.text, label="remove restores").to_equal(text)
        }
      })
    },
    count=300,
    max_size=12,
    max_shrinks=200,
    seed=2004,
  )
}

///|
test "law: a formatted index entry preserves the raw destination and description" {
  @expect.for_all(
    (input : BundleCase) => {
      @expect.expect_all(s => {
        for i, path in input.paths() {
          let raw = "a:b (v1)/%20#?\{path}"
          let description = if input.crlf { None } else { Some("Metric \{i}.") }
          let line = @okf.index_entry_markdown(
            "Metric ](x) \{i} [\\\{input.newline()}",
            @okf.BundlePath::root_index(),
            @okf.BundlePath(raw),
            FileDirectory,
            description,
          )
          s.expect(@okf.split_lines(line).length()).to_equal(1)
          let entry = @okf.parse_index_entry(line).unwrap()
          let link = @okf.Link(entry.text, entry.destination)
          s.expect(link.kind).to_equal(Relative)
          s.expect(@okf.percent_decode(link.path_part())).to_equal(raw)
          s.expect(entry.description).to_equal(description)
        }
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2200,
  )
}

///|
test "law: a generated index lists every concept of its directory" {
  @expect.for_all(
    (input : BundleCase) => {
      let b = input.bundle()
      @expect.expect_all(s => {
        for d in ["", "tables", "metrics", "metrics/daily"] {
          let dir = if d == "" {
            []
          } else {
            d.split("/").map(x => x.to_owned()).collect()
          }
          let store_dir = @okf.StoreDir(d) catch { _ => panic() }
          let text = @okf.generate_index(b, dir=store_dir)
          for doc in b.concepts() {
            if doc.path().directory() == dir {
              s
              .expect(
                text.contains("](\{doc.path().name()})"),
                label="\{doc.path()} in \{d}",
              )
              .to_equal(true)
            }
          }
        }
      })
    },
    count=200,
    max_size=12,
    max_shrinks=200,
    seed=2005,
  )
}

///|
/// A random supersession graph over records 1..n: each record may name a
/// successor and may list predecessors.
#derive(Debug)
priv struct SupersessionCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for SupersessionCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for SupersessionCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn law_register() -> @okf.Register raise @okf.ValueError {
  @okf.Register(
    @okf.RegisterName("decision"),
    @okf.ConceptType("Decision Record"),
    state_key=@okf.FieldKey("state"),
    supersedes_key=@okf.FieldKey("supersedes"),
    superseded_by_key=@okf.FieldKey("superseded_by"),
  )
}

///|
test "law: supersession is reported as not mutual exactly when one side is missing" {
  @expect.for_all(
    (input : SupersessionCase) => {
      let n = 4
      let pick = (i : Int32, m : Int32) => {
        if input.choices.is_empty() {
          0
        } else {
          (input.choices[i % input.choices.length()] % m.reinterpret_as_uint()).reinterpret_as_int()
        }
      }
      // successor[i] in 0..n (0 = none); predecessors via a bit mask.
      let successor = Array::makei(n, i => pick(i, n + 1))
      let preds = Array::makei(n, i => pick(i + n, 1 << n))
      let files = []
      for i in 0..<n {
        let id = i + 1
        let lines = ["---", "type: Decision Record", "state: Accepted"]
        if successor[i] > 0 && successor[i] != id {
          lines.push("superseded_by: \"\{successor[i]}\"")
        }
        let list = []
        for j in 0..<n {
          if ((preds[i] >> j) & 1) == 1 && j + 1 != id {
            list.push("\"\{j + 1}\"")
          }
        }
        if !list.is_empty() {
          lines.push("supersedes: [" + list.join(", ") + "]")
        }
        lines.push("---")
        files.push(("000\{id}-d.md", lines.join("\n") + "\n"))
      }
      let set = @okf.DocumentSet::of_texts(files) catch { _ => panic() }
      let law_register = law_register() catch { _ => panic() }
      let records = law_register.records(@okf.load_bundle(set))
      let names = (r : @okf.Record, key : String) => {
        r.metadata().texts(key).map(t => law_register.parse_id(t))
      }
      let id_text = (r : @okf.Record) => {
        r.id.map(i => i.to_string()).unwrap_or("")
      }
      // The model: a pair (a, b) is one-sided when a names b as successor and
      // b does not list a, or b lists a and a does not name b.
      let expected = []
      for a in records {
        for b in records {
          let a_names_b = b.id is Some(_) &&
            names(a, "superseded_by").contains(b.id)
          let b_lists_a = a.id is Some(_) &&
            names(b, "supersedes").contains(a.id)
          if a_names_b != b_lists_a {
            expected.push((id_text(a), id_text(b)))
          }
        }
      }
      let actual = []
      for i in law_register.supersession_issues(records) {
        match i {
          NotMutual(a, b) => {
            let pair = (id_text(a), id_text(b))
            if !actual.contains(pair) {
              actual.push(pair)
            }
          }
          _ => ()
        }
      }
      expected.sort()
      actual.sort()
      @expect.expect(actual).to_equal(expected)
    },
    count=300,
    max_size=16,
    max_shrinks=200,
    seed=2006,
  )
}

///|
test "law: importing OpenSpec and exporting it again keeps every file" {
  @expect.for_all(
    (input : BundleCase) => {
      let files = [("openspec/config.yaml", "schema: spec-driven\n")]
      for i, p in input.paths() {
        let cap = p.replace_all(old=".md", new="").replace_all(old="/", new="-")
        let reqs = []
        for j in 0..<(1 + input.pick(i + 3, 3)) {
          reqs.push(
            "### Requirement: R\{j}\nThe system SHALL do \{j}.\n\n#### Scenario: S\{j}\n- **WHEN** \{j}\n- **THEN** done\n",
          )
        }
        files.push(
          (
            "openspec/specs/\{cap}/spec.md",
            "# \{cap} Specification\n\n## Purpose\n\nPurpose \{i}.\n\n## Requirements\n\n" +
            reqs.join("\n"),
          ),
        )
      }
      let original = @okf.DocumentSet::of_texts(files) catch { _ => panic() }
      let (openspec_dir, kb_dir, date) = (
        @okf.StoreDir("openspec"),
        @okf.StoreDir("kb"),
        @okf.LogDate("2026-10-23"),
      ) catch {
        _ => panic()
      }
      let imported = (@openspec.import_openspec(
        original, openspec_dir, kb_dir, date,
      ) catch {
        _ => panic()
      }).apply_to(@okf.DocumentSet([]))
      let exported = (@openspec.export_openspec(imported, kb_dir, openspec_dir) catch {
        _ => panic()
      }).apply_to(@okf.DocumentSet([]))
      @expect.expect(
        exported.entries().map(e => (e.path.to_string(), e.content.text())),
      ).to_equal(
        original.entries().map(e => (e.path.to_string(), e.content.text())),
      )
    },
    count=150,
    max_size=10,
    max_shrinks=100,
    seed=2007,
  )
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn pad4(n : Int32) -> String {
  let s = n.to_string()
  let mut out = s
  while out.length() < 4 {
    out = "0" + out
  }
  out
}

///|
/// A valid RFC 3339 date-time with offset, built by construction.
#derive(Debug)
priv struct Rfc3339Case {
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  second : Int32
  offset_sign : Int32
  offset_hour : Int32
  offset_minute : Int32
}

///|
fn days_in_month_law(year : Int32, month : Int32) -> Int32 {
  match month {
    2 =>
      if (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 {
        29
      } else {
        28
      }
    4 | 6 | 9 | 11 => 30
    _ => 31
  }
}

///|
impl @quickcheck.Arbitrary for Rfc3339Case with fn arbitrary(size, state) {
  let u : Array[UInt32] = @quickcheck.Arbitrary::arbitrary(size + 9, state)
  let pick = (i : Int32, m : Int32) => {
    if u.is_empty() {
      0
    } else {
      (u[i % u.length()] % m.reinterpret_as_uint()).reinterpret_as_int()
    }
  }
  let year = 1970 + pick(0, 100)
  let month = 1 + pick(1, 12)
  let day = 1 + pick(2, days_in_month_law(year, month))
  {
    year,
    month,
    day,
    hour: pick(3, 24),
    minute: pick(4, 60),
    second: pick(5, 60),
    offset_sign: if pick(6, 2) == 0 {
      1
    } else {
      -1
    },
    offset_hour: pick(7, 24),
    offset_minute: pick(8, 60),
  }
}

///|
impl @shrink.Shrink for Rfc3339Case with fn shrink(self) {
  let out : Array[Rfc3339Case] = []
  if self.offset_hour > 0 || self.offset_minute > 0 {
    out.push({ ..self, offset_hour: 0, offset_minute: 0, })
  }
  if self.hour > 0 || self.minute > 0 || self.second > 0 {
    out.push({ ..self, hour: 0, minute: 0, second: 0, })
  }
  out.iter()
}

///|
test "law: RFC 3339 date-time offsets match UTC arithmetic and date-only equals midnight UTC" {
  @expect.for_all(
    (c : Rfc3339Case) => {
      let date = "\{pad4(c.year)}-\{pad2(c.month)}-\{pad2(c.day)}"
      let sign = if c.offset_sign < 0 { "-" } else { "+" }
      let offset = "\{sign}\{pad2(c.offset_hour)}:\{pad2(c.offset_minute)}"
      let with_offset = "\{date}T\{pad2(c.hour)}:\{pad2(c.minute)}:\{pad2(c.second)}\{offset}"
      let utc = "\{date}T\{pad2(c.hour)}:\{pad2(c.minute)}:\{pad2(c.second)}Z"
      let midnight = "\{date}T00:00:00Z"
      let no_offset = "\{date}T\{pad2(c.hour)}:\{pad2(c.minute)}:\{pad2(c.second)}"
      let expected_shift = (c.offset_sign *
        (c.offset_hour * 60 + c.offset_minute)).to_int64() *
        60000L
      @expect.expect_all(s => {
        guard @okf.Instant::parse(with_offset) is Some(parsed) &&
          @okf.Instant::parse(utc) is Some(utc_inst) &&
          @okf.Instant::parse(date, date_only=true) is Some(date_inst) &&
          @okf.Instant::parse(midnight) is Some(mid_inst) else {
          s.expect(false, label="parse valid RFC 3339").to_equal(true)
          return
        }
        s
        .expect(utc_inst.millis() - parsed.millis(), label="offset shift")
        .to_equal(expected_shift)
        s.expect(date_inst, label="date equals midnight UTC").to_equal(mid_inst)
        s
        .expect(@okf.Instant::is_date_only(date), label="is_date_only date")
        .to_equal(true)
        s
        .expect(
          @okf.Instant::is_date_only(with_offset),
          label="is_date_only datetime",
        )
        .to_equal(false)
        s
        .expect(
          @okf.Instant::parse(no_offset, date_only=true) is None,
          label="missing offset rejected",
        )
        .to_equal(true)
      })
    },
    count=300,
    max_size=12,
    max_shrinks=100,
    seed=2008,
  )
}

///|
/// A pair of ordered-or-equal timestamps and an actor kind for trust tier laws.
#derive(Debug)
priv struct TrustTierCase {
  gen_day : Int32
  ver_day : Int32
  actor_kind : Int32
}

///|
impl @quickcheck.Arbitrary for TrustTierCase with fn arbitrary(size, state) {
  let u : Array[UInt32] = @quickcheck.Arbitrary::arbitrary(size + 3, state)
  let pick = (i : Int32, m : Int32) => {
    if u.is_empty() {
      0
    } else {
      (u[i % u.length()] % m.reinterpret_as_uint()).reinterpret_as_int()
    }
  }
  {
    gen_day: 1 + pick(0, 28),
    ver_day: 1 + pick(1, 28),
    actor_kind: pick(2, 4),
  }
}

///|
impl @shrink.Shrink for TrustTierCase with fn shrink(self) {
  let out : Array[TrustTierCase] = []
  if self.gen_day > 1 {
    out.push({ ..self, gen_day: 1, })
  }
  if self.ver_day > 1 {
    out.push({ ..self, ver_day: 1, })
  }
  out.iter()
}

///|
test "law: trust tier depends only on current verifications and human: is the sole human scheme" {
  @expect.for_all(
    (c : TrustTierCase) => {
      let actor = match c.actor_kind {
        0 => "human:alice"
        1 => "team:finance"
        2 => "process:nightly"
        _ => "agent/1.0"
      }
      let gen_ts = "2026-06-\{pad2(c.gen_day)}T12:00:00Z"
      let ver_ts = "2026-06-\{pad2(c.ver_day)}T12:00:00Z"
      let raw = "type: Metric\ngenerated: { by: \"agent/1.0\", at: \"\{gen_ts}\" }\nverified: { by: \"\{actor}\", at: \"\{ver_ts}\" }\n"
      let m = @okf.Metadata(raw) catch { _ => panic() }
      let expected : @okf.TrustTier = if c.ver_day < c.gen_day {
        Unverified
      } else if c.actor_kind == 0 {
        HumanReviewed
      } else {
        MachineConfirmed
      }
      @expect.expect_all(s => {
        s.expect(m.trust_tier(), label="trust tier").to_equal(expected)
        s
        .expect(m.current_verifications().length(), label="current count")
        .to_equal(if c.ver_day < c.gen_day { 0 } else { 1 })
        s
        .expect(m.historical_verifications().length(), label="historical count")
        .to_equal(if c.ver_day < c.gen_day { 1 } else { 0 })
      })
    },
    count=300,
    max_size=12,
    max_shrinks=100,
    seed=2009,
  )
}

///|
test "law: malformed stale_after is never fresh and is_stale agrees with freshness" {
  @expect.for_all(
    (c : Rfc3339Case) => {
      let now = @okf.Instant::parse("2026-06-15T00:00:00Z").unwrap()
      let valid_date = "\{pad4(c.year)}-\{pad2(c.month)}-\{pad2(c.day)}"
      let bad_value = "not-a-timestamp-\{c.year}"
      let m_valid = @okf.Metadata(
        "type: Metric\nstale_after: \"\{valid_date}\"\n",
      ) catch {
        _ => panic()
      }
      let m_bad = @okf.Metadata("type: Metric\nstale_after: \"\{bad_value}\"\n") catch {
        _ => panic()
      }
      @expect.expect_all(s => {
        let fv = m_valid.freshness(now)
        let expected_stale = fv is (Stale(_) | Malformed(_))
        s
        .expect(m_valid.is_stale(now), label="valid agrees")
        .to_equal(expected_stale)
        s
        .expect(m_bad.freshness(now), label="bad is malformed")
        .to_equal(Malformed(bad_value))
        s.expect(m_bad.is_stale(now), label="malformed is stale").to_equal(true)
      })
    },
    count=200,
    max_size=12,
    max_shrinks=100,
    seed=2010,
  )
}

///|
test "law: regenerating the root index preserves all existing root frontmatter verbatim" {
  @expect.for_all(
    (input : BundleCase) => {
      let extra_key = "x-prop-" + (1 + input.pick(0, 99)).to_string()
      let root_fm = "---\nokf_version: \"0.3\"\ntitle: Bundle \{input.pick(1, 50)}\nlicense: CC-BY-4.0\n# comment\n\{extra_key}: keep\n---\n"
      let files = [("index.md", root_fm + "# Old\n"), ("README.md", "# Skip\n")]
      for i, p in input.paths() {
        files.push((p, input.concept_text(i)))
      }
      let set = @okf.DocumentSet::of_texts(files) catch { _ => panic() }
      let b = @okf.load_bundle(set)
      let generated = @okf.generate_index(b)
      @expect.expect_all(s => {
        s
        .expect(generated.has_prefix(root_fm + "\n"), label="frontmatter kept")
        .to_equal(true)
        s
        .expect(generated.contains("README.md"), label="non-concept excluded")
        .to_equal(false)
      })
    },
    count=200,
    max_size=12,
    max_shrinks=100,
    seed=2011,
  )
}

///|
test "law: percent-encoding spaces in a bundle link resolves to the original document" {
  @expect.for_all(
    (input : BundleCase) => {
      let word = "part " + (1 + input.pick(0, 50)).to_string()
      let target_path = "notes/\{word}.md"
      let encoded = "notes/part%20" +
        (1 + input.pick(0, 50)).to_string() +
        ".md"
      let files = [
        ("index.md", "---\nokf_version: \"0.3\"\n---\n"),
        (target_path, "---\ntype: Note\n---\n"),
        ("ref.md", "---\ntype: Note\n---\nSee [target](\{encoded}).\n"),
      ]
      let set = @okf.DocumentSet::of_texts(files) catch { _ => panic() }
      let b = @okf.load_bundle(set)
      let ref_doc = b.document(@okf.BundlePath("/ref.md")).unwrap()
      let links = ref_doc.links()
      let expected_store = @okf.StorePath(target_path) catch { _ => panic() }
      @expect.expect_all(s => {
        s.expect(links.length(), label="one link").to_equal(1)
        s
        .expect(links[0].destination, label="raw destination kept")
        .to_equal(encoded)
        s
        .expect(
          @okf.resolve_link(b, ref_doc, links[0]),
          label="resolved target",
        )
        .to_equal(
          StoreTarget(path=expected_store, fragment=None, escapes=false),
        )
      })
    },
    count=200,
    max_size=12,
    max_shrinks=100,
    seed=2012,
  )
}
