///|
priv struct CollectionWorld {
  mut report : Json
}

///|
impl @moonspec.World for CollectionWorld with fn configure(self, setup) {
  setup.when1("the provider gives a reply with {string}", (fault : String) => {
    let input =
      #|{"format":1,"provider":"demo@1","files":[{"side":"candidate","repo":"test","revision":"b","id":"urn:mc:res:01jf2m00000000000000000000","path":"a.mbt","language":"moonbit","package_name":"a","targets":["js"],"text":"fn a() {}"}]}
    let data = @analysis.Collection::parse(@utf8.encode(input))
    guard @json.parse(@utf8.decode(data.request()))
      is { "scope": String(scope), .. } else {
      fail("scope")
    }
    let valid : Json = {
      "file": 0,
      "name": "a",
      "start": 3,
      "body": 7,
      "end": 9,
      "visible": false,
      "complete": true,
      "uses": [],
    }
    let defs : Array[Json] = [valid]
    if fault == "bad range" || fault == "unknown file" {
      defs.push({
        "file": if fault == "unknown file" {
          1
        } else {
          0
        },
        "name": "a",
        "start": 3,
        "body": 7,
        "end": 10,
        "visible": false,
        "complete": true,
        "uses": [],
      })
    }
    let reply : Json = {
      "format": if fault == "wrong version" {
        2
      } else {
        1
      },
      "provider": if fault == "wrong origin" {
        "other@1"
      } else {
        "demo@1"
      },
      "scope": if fault == "wrong revision" {
        "stale"
      } else {
        scope
      },
      "definitions": defs,
    }
    self.report = data.assess(
      provider=@analysis.Adapter(_ => {
        if fault == "excess bytes" {
          Bytes::make(@analysis.MAX_REPLY + 1, b' ')
        } else {
          @utf8.encode(reply.stringify())
        }
      }),
    )
  })
  setup.then0("the independent definition survives without a caller count", () => {
    guard self.report
      is {
        "diagnostic": String(_),
        "coverage": "partial",
        "symbols": [
          {
            "definition": { "name": "a", .. },
            "caller_count": Null,
            "provider": "moonbit/lexical@1",
            ..
          },
        ],
        ..
      } else {
      fail(self.report.stringify())
    }
  })
}

///|
test "acceptance: bad provider replies cannot certify zero callers" {
  let feature =
    #|Feature: Validate source relationships
    #|  Scenario Outline: Preserve other evidence
    #|    When the provider gives a reply with "<fault>"
    #|    Then the independent definition survives without a caller count
    #|    Examples:
    #|      | fault          |
    #|      | bad range      |
    #|      | unknown file   |
    #|      | wrong origin   |
    #|      | wrong revision |
    #|      | wrong version  |
    #|      | excess bytes   |
  @moonspec.run_or_fail_sync(
    () => CollectionWorld::{ report: Json::null(), },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::Text("provider.feature", feature),
    ]),
  )
}
