///|
priv struct SourceWorld {
  mut selected : @analysis.Collection?
}

///|
impl @moonspec.World for SourceWorld with fn configure(self, setup) {
  setup.when0("an authorized binding moves and a generated file is excluded", () => {
    let input =
      #|{"format":1,"withheld":1,"files":[
      #|{"side":"base","repo":"a","revision":"1","id":"urn:mc:res:01jf2m00000000000000000000","path":"a.mbt","language":"moonbit","package_name":"p","targets":["js"],"text":"fn a() {}"},
      #|{"side":"candidate","repo":"a","revision":"2","id":"urn:mc:res:01jf2m00000000000000000000","path":"b.mbt","language":"moonbit","package_name":"p","targets":["js"],"text":"fn a() {}"},
      #|{"side":"reference","repo":"b","revision":"x","id":"urn:mc:res:01jf2m00000000000000000001","path":"g.mbt","language":"moonbit","package_name":"g","targets":["js"],"text":"EXCLUDED","exclude":"generated"}]}
    self.selected = Some(@analysis.Collection::parse(@utf8.encode(input)))
  })
  setup.then0("the provider sees only the two authorized versions", () => {
    guard self.selected is Some(collection) else { fail("missing collection") }
    let files = collection.sources
    @expect.expect(files.length()).to_equal(2)
    @expect.expect(collection.withheld_count()).to_equal(1)
    @expect.expect(files[0].id).to_equal(files[1].id)
    @expect.expect(files[0].fingerprint).to_equal(files[1].fingerprint)
    @expect.expect(files[0].path.to_text()).to_equal("a.mbt")
    @expect.expect(files[1].path.to_text()).to_equal("b.mbt")
    @expect.expect(@utf8.decode(collection.request()).contains("EXCLUDED")).to_equal(
      false,
    )
  })
}

///|
async test "source scope and bindings" {
  let feature =
    #|Feature: Selected sources
    #|  Scenario: Preserve resource identity across a move
    #|    When an authorized binding moves and a generated file is excluded
    #|    Then the provider sees only the two authorized versions
  @moonspec.run_or_fail(
    () => SourceWorld::{ selected: None, },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::Text("source.feature", feature),
    ]),
  )
}
