///|
fn configure_documents(world : OkfWorld, setup : @moonspec.Setup) -> Unit {
  setup.then1("the documents are:", (table : @moonspec.DataTable) => {
    let b = world.only_bundle()
    let actual = b
      .documents()
      .map(d => [d.path().to_string(), kind_name(d.kind())])
      .iter()
      .collect()
    @expect.expect(actual).to_equal(table_rows(table, ["path", "kind"]))
  })
  setup.then1("the documents include {string}", (path : String) => {
    let b = world.only_bundle()
    @expect.expect(b.document(@okf.BundlePath(path)) is Some(_)).to_equal(true)
  })
  setup.then1("the assets are {string}", (list : String) => {
    let b = world.only_bundle()
    @expect.expect(b.assets().map(p => p.to_string()).iter().collect()).to_equal(
      items(list),
    )
  })
  setup.then2("the Concept ID of {string} is {string}", (
    path : String,
    id : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.concept_id().map(c => c.to_string())).to_equal(Some(id))
  })
  setup.then1("the OKF version is {string}", (version : String) => {
    let b = match world.loaded().bundles().iter().collect() {
      [b, ..] => b
      [] => fail("no bundle")
    }
    @expect.expect(b.okf_version().map(v => v.to_string())).to_equal(
      Some(version),
    )
  })
  setup.then0("the OKF version is known", () => {
    let b = match world.loaded().bundles().iter().collect() {
      [b, ..] => b
      [] => fail("no bundle")
    }
    @expect.expect(b.knows_version()).to_equal(true)
  })
  setup.then0("the OKF version is unknown", () => {
    let b = match world.loaded().bundles().iter().collect() {
      [b, ..] => b
      [] => fail("no bundle")
    }
    @expect.expect(b.knows_version()).to_equal(false)
  })
  setup.then2("the tags of {string} are single tag {string}", (
    path : String,
    tag : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata().tags()).to_equal([tag])
  })
  setup.then2("the list field {string} of {string} is empty", (
    key : String,
    path : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata().texts(key)).to_equal([])
  })
  setup.then2("the keys of {string} are {string}", (
    path : String,
    keys : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata().keys()).to_equal(items(keys))
  })
  setup.then3("the field {string} of {string} is {string}", (
    key : String,
    path : String,
    value : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata().text(key)).to_equal(Some(value))
  })
  setup.then2("the source ids of {string} are {string}", (
    path : String,
    ids : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata().sources().map(s => s.id.unwrap_or(""))).to_equal(
      items(ids),
    )
  })
  setup.then2("the trust tier of {string} is {string}", (
    path : String,
    tier : String,
  ) => {
    let (b, d) = world.doc(path)
    @expect.expect(tier_name(d.metadata().trust_tier(options=b.options()))).to_equal(
      tier,
    )
  })
  setup.then2("{string} has {int} historical verification", (
    path : String,
    count : Int32,
  ) => {
    let (b, d) = world.doc(path)
    @expect.expect(
      d.metadata().historical_verifications(options=b.options()).length(),
    ).to_equal(count)
  })
  setup.then3("the freshness of {string} at {string} is {string}", (
    path : String,
    at : String,
    expected : String,
  ) => {
    let (b, d) = world.doc(path)
    let now = @okf.FixedClock::at(at).instant
    let actual = match d.metadata().freshness(now, options=b.options()) {
      NoExpiry => "no-expiry"
      Fresh(_) => "fresh"
      Stale(_) => "stale"
      Malformed(_) => "malformed"
    }
    @expect.expect(actual).to_equal(expected)
  })
  setup.then1("the current concepts are {string}", (list : String) => {
    let actual = world
      .loaded()
      .filter([Current])
      .map(p => p.1.path().to_string())
    @expect.expect(actual).to_equal(items(list))
  })
  setup.then2("the replacement of {string} is {string}", (
    path : String,
    expected : String,
  ) => {
    let (b, d) = world.doc(path)
    @expect.expect(b.replacement_of(d).map(r => r.path().to_string())).to_equal(
      Some(expected),
    )
  })
  setup.then1("{string} has no replacement", (path : String) => {
    let (b, d) = world.doc(path)
    @expect.expect(b.replacement_of(d) is None).to_equal(true)
  })
  setup.then1("the bundle title is {string}", (title : String) => {
    @expect.expect(world.only_bundle().title()).to_equal(Some(title))
  })
  setup.then1("the bundle description is {string}", (desc : String) => {
    @expect.expect(world.only_bundle().description()).to_equal(Some(desc))
  })
  setup.then1("the bundle license is {string}", (license : String) => {
    @expect.expect(world.only_bundle().license()).to_equal(Some(license))
  })
  setup.then2("{string} is attestable with {int} parameter", (
    path : String,
    count : Int32,
  ) => {
    let (b, d) = world.doc(path)
    match b.attestability(d) {
      Attestable(parameters~, ..) =>
        @expect.expect(parameters.length()).to_equal(count)
      NotAttestable(problems) =>
        fail("expected attestable, got \{@debug.to_string(problems)}")
    }
  })
  setup.then1("{string} is not attestable", (path : String) => {
    let (b, d) = world.doc(path)
    @expect.expect(b.attestability(d).is_attestable()).to_equal(false)
  })
  setup.then2("the display title of {string} is {string}", (
    path : String,
    title : String,
  ) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.display_title()).to_equal(title)
  })
  setup.then2("{string} is stale at {string}", (path : String, at : String) => {
    let (b, d) = world.doc(path)
    let now = @okf.FixedClock::at(at).instant
    @expect.expect(d.metadata().is_stale(now, options=b.options())).to_equal(
      true,
    )
  })
  setup.then2("{string} is not stale at {string}", (path : String, at : String) => {
    let (b, d) = world.doc(path)
    let now = @okf.FixedClock::at(at).instant
    @expect.expect(d.metadata().is_stale(now, options=b.options())).to_equal(
      false,
    )
  })
  setup.then2("the effective status of {string} is {string}", (
    path : String,
    status : String,
  ) => {
    let (b, d) = world.doc(path)
    let actual = match d.metadata().effective_status(options=b.options()) {
      Some(s) => s.to_string()
      None => ""
    }
    @expect.expect(actual).to_equal(status)
  })
  setup.then1("{string} has a frontmatter error", (path : String) => {
    let (_, d) = world.doc(path)
    @expect.expect(d.metadata_error() is Some(_)).to_equal(true)
  })
  setup.then1("{string} has no frontmatter and no error", (path : String) => {
    let (_, d) = world.doc(path)
    @expect.expect((d.has_frontmatter_block(), d.metadata_error() is Some(_))).to_equal(
      (false, false),
    )
  })
  setup.then1("the bundles are:", (table : @moonspec.DataTable) => {
    let actual = world
      .loaded()
      .bundles()
      .map(b => [b.label().to_string(), b.group().join("/")])
      .iter()
      .collect()
    @expect.expect(actual).to_equal(table_rows(table, ["label", "group"]))
  })
  setup.then1("the strays are {string}", (list : String) => {
    @expect.expect(
      world.loaded().strays().map(p => p.to_string()).iter().collect(),
    ).to_equal(items(list))
  })
}
