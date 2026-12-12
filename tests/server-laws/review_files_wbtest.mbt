///|
test "law: review snapshots depend on bytes but ignore discovery order and duplicate links" {
  let owner = @core.AuthoringRelPath(
    "openspec/changes/demo/proposal.md",
    Windows,
  )
  @expect.for_all(
    (codes : ReadOnlyArray[UInt32]) => {
      let files : Array[@app.ReviewFile] = codes
        .iter()
        .map(code => {
          let name = code % 16U
          @app.ReviewFile::{
            path: "openspec/changes/demo/assets/\{name}.png",
            media_type: "image/png",
            fingerprint: "sample-\{name}",
            content: None,
          }
        })
        .collect()
      let alternate = files.copy()
      alternate.rev_in_place()
      for file in files {
        alternate.push(file)
      }
      let snapshot = @core.review_snapshot_id(owner, b"example", files[:])
      @expect.expect_all(s => {
        s
        .expect(@core.review_snapshot_id(owner, b"example", alternate[:]))
        .to_equal(snapshot)
        s
        .expect(
          @core.review_snapshot_id(owner, b"changed", files[:]) != snapshot,
        )
        .to_equal(true)
      })
    },
    count=250,
    max_size=32,
    max_shrinks=100,
    seed=1841,
  )
}

///|
test "law: the schema selection is independent of file order" {
  @expect.for_all(
    (raw : (Bool, Bool, Bool)) => {
      let html = "openspec/changes/demo/design.html"
      let md = "openspec/changes/demo/design.md"
      let files : Array[(String, String)] = []
      if raw.0 {
        files.push((html, ""))
      }
      if raw.1 {
        files.push((md, ""))
      }
      if raw.2 {
        files.push(
          ("openspec/changes/demo/.openspec.yaml", "schema: html-design\n"),
        )
      }
      let forward = @core.DesignSelection(files.iter())
      files.rev_in_place()
      let backward = @core.DesignSelection(files.iter())
      @expect.expect_all(s => {
        s.expect(forward.is_related(html)).to_equal(raw.0 && raw.1 && !raw.2)
        s.expect(forward.is_related(md)).to_equal(raw.0 && raw.1 && raw.2)
        s.expect(forward.is_related(md)).to_equal(backward.is_related(md))
        s.expect(forward.is_related(html)).to_equal(backward.is_related(html))
      })
    },
    count=120,
    max_size=8,
    max_shrinks=40,
    seed=1842,
  )
}
