// Gherkin acceptance scenarios for `mission-control-tools port` (`features/port_parity.feature`).
// Real-Git and filesystem security scenarios live in `git_wbtest.mbt`.

///|
fn scenario_tool() -> @extension.Tool raise {
  @extension.Tool(
    "moonrockz/mission-control-tools",
    @contracts.Version("0.4.0"),
  )
}

///|
priv struct PortWorld {
  mut manifest : @port.PortManifest?
  present_targets : Array[@port.CapabilityId]
  mut pinned_caps : Array[@port.CapabilityId]
  mut compare_commit : @port.CommitSha?
  mut compared_caps : Array[@port.CapabilityId]
  changed_paths : Array[String]
  mut report : @port.PortReport?
}

///|
fn PortWorld::measured(self : PortWorld) -> @port.PortReport raise {
  guard self.report is Some(report) else { fail("report was not evaluated") }
  report
}

///|
fn parse_cap_csv(csv : String) -> Array[@port.CapabilityId] raise {
  let out : Array[@port.CapabilityId] = []
  for part in csv.split(",") {
    let trimmed = part.trim().to_owned()
    if !trimmed.is_empty() {
      out.push(@port.CapabilityId(trimmed))
    }
  }
  out
}

///|
impl @moonspec.World for PortWorld with fn configure(self, setup) {
  setup.given2("a port manifest pinning commit {string} with entries:", fn(
    sha : String,
    table : @moonspec.DataTable,
  ) raise {
    let entries : Array[@port.ParityEntry] = []
    for row in table.as_maps() {
      let source = @port.CapabilityId(row.get("source").unwrap_or(""))
      let raw_target = row.get("target").unwrap_or("").trim().to_owned()
      let target : @port.CapabilityId? = if raw_target.is_empty() {
        None
      } else {
        Some(@port.CapabilityId(raw_target))
      }
      let raw_note = row.get("note").unwrap_or("").trim().to_owned()
      let opt_note : String? = if raw_note.is_empty() {
        None
      } else {
        Some(raw_note)
      }
      let status : @port.ParityStatus = match row.get("status").unwrap_or("") {
        "not-started" => NotStarted(target~, note=opt_note)
        "in-progress" => InProgress(target~, note=opt_note)
        "ported" => Ported(target=target.unwrap(), note=opt_note)
        "partial" =>
          Partial(target=target.unwrap(), note=@port.NonEmptyNote(raw_note))
        "out-of-scope" => OutOfScope(target~, note=@port.NonEmptyNote(raw_note))
        other => fail("unknown status in table: \{other}")
      }
      entries.push(@port.ParityEntry(source~, status~))
    }
    let pin = @port.SourcePin(
      repository=@port.SourceRepository("https://github.com/moonrockz/eventing"),
      tag=Some(@port.SourceTag("v0.5.0")),
      commit=@port.CommitSha(sha),
    )
    self.manifest = Some(
      @port.PortManifest(
        format=@port.PortFormat::v1(),
        source=pin,
        capabilities=ReadOnlyArray::from_array(entries),
      ),
    )
  })
  setup.given1("target spec {string} exists", fn(cap : String) raise {
    self.present_targets.push(@port.CapabilityId(cap))
  })
  setup.given1("the pinned source commit has capabilities {string}", fn(
    csv : String,
  ) raise {
    self.pinned_caps = parse_cap_csv(csv)
  })
  setup.given2(
    "the compared source commit {string} has capabilities {string}",
    fn(sha : String, csv : String) raise {
      self.compare_commit = Some(@port.CommitSha(sha))
      self.compared_caps = parse_cap_csv(csv)
    },
  )
  setup.given1("the changed source paths are:", fn(
    table : @moonspec.DataTable,
  ) {
    for row in table.as_maps() {
      if row.get("path") is Some(p) {
        self.changed_paths.push(p)
      }
    }
  })
  setup.when0("offline port status is evaluated", fn() raise {
    guard self.manifest is Some(manifest) else { fail("missing manifest") }
    self.report = Some(
      @port.evaluate_status(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=ReadOnlyArray::from_array(self.present_targets),
      ),
    )
  })
  setup.when0("port check is evaluated", fn() raise {
    guard self.manifest is Some(manifest) else { fail("missing manifest") }
    self.report = Some(
      @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=ReadOnlyArray::from_array(self.present_targets),
        pinned_source_caps=ReadOnlyArray::from_array(self.pinned_caps),
      ),
    )
  })
  setup.when1("port check is evaluated against compare ref {string}", fn(
    rev : String,
  ) raise {
    guard self.manifest is Some(manifest) else { fail("missing manifest") }
    guard self.compare_commit is Some(cmp_sha) else {
      fail("missing compare commit")
    }
    let info = @port.CompareInfo(
      rev=@port.CompareRef(rev),
      commit=cmp_sha,
      pinned=manifest.source().commit(),
    )
    self.report = Some(
      @port.evaluate_check(
        repository="/repo",
        manifest_path=@port.ManifestPath::default(),
        manifest~,
        present_target_specs=ReadOnlyArray::from_array(self.present_targets),
        pinned_source_caps=ReadOnlyArray::from_array(self.pinned_caps),
        compare=Some(
          @port.CompareSnapshot(
            info~,
            compared_caps=ReadOnlyArray::from_array(self.compared_caps),
            changed_paths=ReadOnlyArray::from_array(self.changed_paths),
          ),
        ),
      ),
    )
  })
  setup.then0("the report is ok", fn() raise {
    let report = self.measured()
    @expect.expect(report.ok(), label=@port.render_text(report)).to_equal(true)
  })
  setup.then0("the report is not ok", fn() raise {
    let report = self.measured()
    @expect.expect(report.ok(), label=@port.render_text(report)).to_equal(false)
  })
  setup.then6(
    "the report counts are total {int}, ported {int}, partial {int}, in_progress {int}, not_started {int}, out_of_scope {int}",
    fn(
      total : Int32,
      ported : Int32,
      partial : Int32,
      in_progress : Int32,
      not_started : Int32,
      out_of_scope : Int32,
    ) raise {
      let c = self.measured().counts()
      @expect.expect_all(s => {
        s.expect(c.total()).to_equal(total)
        s.expect(c.ported()).to_equal(ported)
        s.expect(c.partial()).to_equal(partial)
        s.expect(c.in_progress()).to_equal(in_progress)
        s.expect(c.not_started()).to_equal(not_started)
        s.expect(c.out_of_scope()).to_equal(out_of_scope)
      })
    },
  )
  setup.then2("the report has problem {string} for {string}", fn(
    code : String,
    cap : String,
  ) raise {
    let probs = self
      .measured()
      .problems()
      .iter()
      .map(p => (p.code(), p.capability().text()))
      .collect()
    @expect.expect(
      probs.contains((code, cap)),
      label="expected (\{code}, \{cap})",
    ).to_equal(true)
  })
  setup.then1("the report drift is:", fn(table : @moonspec.DataTable) raise {
    let expected = table
      .as_maps()
      .map(row => {
        (row.get("capability").unwrap_or(""), row.get("change").unwrap_or(""))
      })
    let actual = self
      .measured()
      .drift()
      .iter()
      .map(d => (d.capability().text(), d.change().as_str()))
      .collect()
    @expect.expect(actual).to_equal(expected)
  })
  setup.then1("the JSON report is one line containing:", fn(
    doc : @moonspec.DocString,
  ) raise {
    let line = @port.render_json(self.measured(), scenario_tool()).stringify()
    @expect.expect_all(s => {
      s.expect(line.contains("\n"), label=line).to_equal(false)
      for part in doc.content.split("\n") {
        let trimmed = part.trim().to_owned()
        guard !trimmed.is_empty() else { continue }
        s
        .expect(line.contains(trimmed), label="\{trimmed} in \{line}")
        .to_equal(true)
      }
    })
  })
}

///|
async test "port parity feature" {
  @moonspec.run_or_fail(
    () => PortWorld::{
      manifest: None,
      present_targets: [],
      pinned_caps: [],
      compare_commit: None,
      compared_caps: [],
      changed_paths: [],
      report: None,
    },
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "port-parity-acceptance/features/port_parity.feature",
      ),
    ]),
  )
  |> ignore
}
