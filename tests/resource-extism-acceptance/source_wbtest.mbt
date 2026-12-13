///|
priv struct AnalysisWorld {
  mut report : Json
}

///|
impl @moonspec.World for AnalysisWorld with fn configure(self, setup) {
  setup.when0("the notes module analyzes two sources", () => {
    let guest = guest_module("notes")
    let adapter = @analysis.wasm_provider(
      @host.ExtismHost(),
      guest,
      sha256_digest(guest),
    )
    let input =
      #|{"format":1,"provider":"notes@1","files":[{"side":"candidate","repo":"a","revision":"2","id":"urn:mc:res:01jf2m00000000000000000000","path":"a.mbt","language":"moonbit","package_name":"p","targets":["js"],"text":"pub fn a() { 1 }"},{"side":"candidate","repo":"a","revision":"2","id":"urn:mc:res:01jf2m00000000000000000001","path":"b.mbt","language":"moonbit","package_name":"p","targets":["js"],"text":"fn b() { a() }"}]}
    self.report = @analysis.Collection::parse(@utf8.encode(input)).assess(
      provider=adapter,
    )
  })
  setup.then0("the first definition cites a caller in the second file", () => {
    guard self.report
      is {
        "symbols": [
          {
            "provider": "notes@1",
            "caller_count": 1,
            "uses": [{ "file": 1, "start": 9, "end": 10, .. }],
            ..
          },
          _,
        ],
        "diagnostic": Null,
        ..
      } else {
      fail(self.report.stringify())
    }
  })
}

///|
test "acceptance: WebAssembly collection provider" {
  let feature =
    #|Feature: Analysis of a collection
    #|  Scenario: Cross-file reference
    #|    When the notes module analyzes two sources
    #|    Then the first definition cites a caller in the second file
  @moonspec.run_or_fail_sync(
    () => AnalysisWorld::{ report: Json::null(), },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::Text("source.feature", feature),
    ]),
  )
}
