// Laws of the workflow wire types of `moonrockz/mission-control-contracts`.
// The contracts cannot import `moonrockz/okf`, so each smart constructor of the
// wire has its own check. These laws compare each check with the check of the
// package that owns the rule.

///|
/// The characters of a name, and characters that a name cannot have.
let name_characters : ReadOnlyArray[Char] = [
  'a', 'b', 'z', '0', '9', '-', 'A', '_', ' ', '.', 'é', ':', '/', '#',
]

///|
/// The characters that each position of a name after the first can have.
let valid_name_characters : ReadOnlyArray[Char] = ['a', 'm', 'z', '0', '9', '-']

///|
/// The characters of an IRI, and characters that an IRI cannot have.
let iri_characters : ReadOnlyArray[Char] = [
  'h', 't', 'p', 's', 'Z', '4', ':', '/', '#', '.', '+', '-', '%', '?', '=', 'é',
  ' ', '\t', '<', '>', '"', '{', '}', '|', '^', '`', '\\', '\u{7f}', '\u{01}',
]

///|
/// A text with one character of the alphabet for each code, and then the
/// letter `a` for each unit of the pad.
fn text_of_codes(
  alphabet : ReadOnlyArray[Char],
  codes : ReadOnlyArray[UInt32],
  pad : Int32,
) -> String {
  let out = StringBuilder()
  let count = alphabet.length().reinterpret_as_uint()
  for code in codes {
    out.write_char(alphabet[(code % count).reinterpret_as_int()])
  }
  for _ in 0..<pad {
    out.write_char('a')
  }
  out.to_string()
}

///|
/// A text that is a name in about one half of the cases. The pad makes texts
/// of 0 through 69 more characters, on each side of the limit of 64.
fn name_like_text(
  mode : UInt32,
  codes : ReadOnlyArray[UInt32],
  pad : UInt32,
) -> String {
  let alphabet = if mode % 2U == 0U {
    valid_name_characters
  } else {
    name_characters
  }
  let pad = if mode % 3U == 0U { (pad % 70U).reinterpret_as_int() } else { 0 }
  text_of_codes(alphabet, codes, pad)
}

///|
/// A text that is an absolute IRI in a part of the cases.
fn iri_like_text(mode : UInt32, codes : ReadOnlyArray[UInt32]) -> String {
  let rest = text_of_codes(iri_characters, codes, 0)
  match (mode % 4U).reinterpret_as_int() {
    0 => "https://mission-control.local/ns/artifact-kind#" + rest
    1 => "urn:" + rest
    _ => rest
  }
}

///|
test "law: the contracts and the workflow package accept the same workflow names" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32], UInt32)) => {
      let text = name_like_text(raw.0, raw.1, raw.2)
      let wire : String? = Some(
        @app.WireWorkflowName::WireWorkflowName(text).to_string(),
      ) catch {
        _ => None
      }
      let owner : String? = Some(
        @workflows.WorkflowName::WorkflowName(text).to_string(),
      ) catch {
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(wire, label="workflow name `\{text}`").to_equal(owner)
        s
        .expect(wire is None || wire == Some(text), label="text of the name")
        .to_equal(true)
      })
    },
    count=600,
    max_size=12,
    max_shrinks=200,
    seed=4101,
  )
}

///|
test "law: the contracts and the workflow package accept the same stage identifiers" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32], UInt32)) => {
      let text = name_like_text(raw.0, raw.1, raw.2)
      let wire : String? = Some(@app.WireStageId::WireStageId(text).to_string()) catch {
        _ => None
      }
      let owner : String? = Some(@workflows.StageId::StageId(text).to_string()) catch {
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(wire, label="stage identifier `\{text}`").to_equal(owner)
        s
        .expect(wire is None || wire == Some(text), label="text of the id")
        .to_equal(true)
      })
    },
    count=600,
    max_size=12,
    max_shrinks=200,
    seed=4102,
  )
}

///|
test "law: the contracts and the workflow package accept the same score floors" {
  @expect.for_all(
    (raw : (UInt32, Int32)) => {
      // A number near the range in one half of the cases.
      let value = if raw.0 % 2U == 0U {
        (raw.0 / 2U % 140U).reinterpret_as_int() - 20
      } else {
        raw.1
      }
      let wire : Int32? = Some(
        @app.WireScoreFloor::WireScoreFloor(value).to_int(),
      ) catch {
        _ => None
      }
      let owner : Int32? = Some(
        @workflows.ScoreFloor::ScoreFloor(value).to_int(),
      ) catch {
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(wire, label="score floor \{value}").to_equal(owner)
      })
    },
    count=600,
    max_size=12,
    max_shrinks=200,
    seed=4103,
  )
}

///|
test "law: the contracts and the RDF package accept the same absolute IRIs" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32])) => {
      let text = iri_like_text(raw.0, raw.1)
      let wire : String? = Some(@app.WireIri::WireIri(text).to_string()) catch {
        _ => None
      }
      let owner : String? = Some(@rdf.Iri::Iri(text).as_str()) catch {
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(wire, label="IRI `\{text}`").to_equal(owner)
        s
        .expect(wire is None || wire == Some(text), label="text of the IRI")
        .to_equal(true)
      })
    },
    count=800,
    max_size=16,
    max_shrinks=200,
    seed=4104,
  )
}

///|
test "law: each artifact kind of the workflow package has an IRI that the contracts accept" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32], UInt32)) => {
      let text = name_like_text(raw.0, raw.1, raw.2)
      let kind : String? = Some(
        @workflows.ArtifactKind::ArtifactKind(text).to_string(),
      ) catch {
        _ => None
      }
      let wire : String? = match kind {
        None => None
        Some(iri) =>
          Some(@app.WireIri::WireIri(iri).to_string()) catch {
            _ => Some("the contracts refuse `\{iri}`")
          }
      }
      @expect.expect_all(s => {
        s.expect(wire, label="artifact kind `\{text}`").to_equal(kind)
      })
    },
    count=400,
    max_size=12,
    max_shrinks=200,
    seed=4105,
  )
}

///|
test "law: the contracts and the workflow package accept the same step and gate identifiers" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32], UInt32)) => {
      let text = name_like_text(raw.0, raw.1, raw.2)
      let wire_step : String? = Some(
        @app.WireStepId::WireStepId(text).to_string(),
      ) catch {
        _ => None
      }
      let owner_step : String? = Some(
        @workflows.StepId::StepId(text).to_string(),
      ) catch {
        _ => None
      }
      let wire_gate : String? = Some(
        @app.WireGateId::WireGateId(text).to_string(),
      ) catch {
        _ => None
      }
      let owner_gate : String? = Some(
        @workflows.GateId::GateId(text).to_string(),
      ) catch {
        _ => None
      }
      @expect.expect_all(s => {
        s.expect(wire_step, label="step id `\{text}`").to_equal(owner_step)
        s.expect(wire_gate, label="gate id `\{text}`").to_equal(owner_gate)
      })
    },
    count=400,
    max_size=12,
    max_shrinks=100,
    seed=4106,
  )
}

///|
test "law: each role of the workflow package has an IRI that the contracts accept" {
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32], UInt32)) => {
      let text = name_like_text(raw.0, raw.1, raw.2)
      let role : String? = Some(@workflows.Role::Role(text).to_string()) catch {
        _ => None
      }
      let wire : String? = match role {
        None => None
        Some(iri) =>
          Some(@app.WireIri::WireIri(iri).to_string()) catch {
            _ => Some("the contracts refuse `\{iri}`")
          }
      }
      @expect.expect_all(s => {
        s.expect(wire, label="role `\{text}`").to_equal(role)
      })
    },
    count=400,
    max_size=12,
    max_shrinks=100,
    seed=4107,
  )
}

///|
test "law: unrecognized non-empty WireWorkflowProblemCode strings decode to Unknown and round-trip" {
  let known = [
    "OverrideRefused", "ChangeRefused", "ChangeNotApplied", "NameConflict", "NotUsable",
    "PolicyNotApplied", "PackInvalid", "NestedWorkflowUnknown", "NestedWorkflowCycle",
    "NestedWorkflowLimitExceeded",
  ]
  @expect.for_all(
    (raw : (UInt32, ReadOnlyArray[UInt32])) => {
      let suffix = text_of_codes(valid_name_characters, raw.1, 0)
      let code_text = if suffix.is_empty() {
        "FutureCode\{raw.0 % 100U}"
      } else {
        "Future-\{suffix}"
      }
      guard !known.contains(code_text) else { return }
      let decoded : @app.WireWorkflowProblemCode = @json.from_json(
        Json::string(code_text),
      )
      @expect.expect_all(s => {
        s.expect(decoded, label="decoded").to_equal(Unknown(code_text))
        s
        .expect(decoded.to_json(), label="re-encoded")
        .to_equal(Json::string(code_text))
      })
    },
    count=200,
    max_size=16,
    max_shrinks=50,
    seed=4108,
  )
}

///|
test "law: WireEffectiveWorkflow::from_json rejects non-normalized nested child JSON at any depth >= 2" {
  @expect.for_all(
    (raw : UInt32) => {
      let depth = 2 + (raw % 24U).reinterpret_as_int()
      fn node_json(name : String, children : Array[Json]) -> Json {
        Json::object({
          "name": Json::string(name),
          "title": Json::string(name),
          "score_floor": Json::object({
            "value": Json::number(85.0),
            "overridable": Json::boolean(true),
            "steps": Json::array([]),
          }),
          "stages": Json::array([]),
          "transitions": Json::array([]),
          "gates": Json::array([]),
          "problems": Json::array([]),
          "children": Json::array(children),
        })
      }
      let mut cur = node_json("w\{depth}", [])
      for d = depth - 1; d >= 0; d = d - 1 {
        cur = node_json("w\{d}", [
          Json::object({ "name": Json::string("w\{d + 1}"), "workflow": cur }),
        ])
      }
      let ok = try {
        let _ : @app.WireEffectiveWorkflow = @json.from_json(cur)
        true
      } catch {
        _ => false
      }
      @expect.expect(ok, label="depth \{depth}").to_equal(false)
    },
    count=50,
    max_size=10,
    max_shrinks=10,
    seed=4109,
  )
}
