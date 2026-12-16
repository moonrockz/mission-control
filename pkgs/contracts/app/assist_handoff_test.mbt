///|
fn guided_setup_offer() -> @app.SetupAssistOffer raise {
  { ..moonbase_offer(), guided: true, usage: Some(Subscription), }
}

///|
test "only a current guided connection can export a reviewed handoff" {
  let setup = guided_setup_offer()
  let issue = issue_offer()
  for
    candidate in [
      moonbase_offer(),
      { ..setup, usage: Some(ApiKey), },
      { ..setup, notice: Some("Unavailable"), },
    ] {
    assert_true(
      handoff_refused(() => {
        @app.setup_handoff(candidate, candidate.initial_selection(), "")
      }),
    )
  }
  for
    candidate in [
      { ..issue, guided: false, },
      { ..issue, usage: None, },
      { ..issue, notice: Some("Unavailable"), },
    ] {
    assert_true(handoff_refused(() => @app.issue_handoff(candidate, Draft, "")))
  }
}

///|
fn handoff_stamp(packet : String) -> String raise {
  guard @json.parse(packet) is Object(fields) &&
    fields.get("stamp") is Some(String(stamp)) else {
    fail("The handoff needs a stamp")
  }
  @expect.expect(stamp.length()).to_equal(64)
  stamp
}

///|
fn[T] handoff_refused(call : () -> T raise @app.HandoffError) -> Bool {
  ignore(call()) catch {
    _ => return true
  }
  false
}

///|
test "setup handoff discloses only anonymous candidates and binds even local-only inputs" {
  let offer = guided_setup_offer()
  let input = {
    ..offer.initial_selection(),
    sources: ["repository"],
    work: "Private responsibilities",
    title: "Local title",
  }
  let packet = @app.setup_handoff(offer, input, "private draft")
  let stamp = handoff_stamp(packet)
  let reply : Json = {
    "stamp": Json::string(stamp),
    "picks": ["repository", "create"],
  }
  let response = reply.stringify()
  let result = @app.setup_return(offer, input, "private draft", response)
  guard @json.parse(packet) is Object(fields) else {
    fail("Expected a JSON request")
  }
  @expect.expect_all(s => {
    s.expect(fields.length()).to_equal(4)
    s.expect(fields.get("work")).to_equal(Some(Json::string(input.work)))
    s
    .expect(fields.get("candidates"))
    .to_equal(Some(ToJson::to_json(input.disclosure(offer).candidates)))
    for
      hidden in [
        offer.stamp,
        input.title,
        "private draft",
        "Moonbase",
        "/private",
        "product-0",
        "owner-0",
      ] {
      s.expect(packet.contains(hidden)).to_be_false()
    }
    s.expect(result.stamp).to_equal(offer.stamp)
    s.expect(result.picks).to_equal(["repository", "create"])
    s
    .expect(result.review(input).map(row => row.step()))
    .to_equal(["product", "repository"])
    for
      changed in [
        { ..input, title: "Renamed", },
        { ..input, work: "Other responsibilities", },
        input.toggle("readme"),
        { ..input, stamp: "old", },
        { ..input, sources: ["repository", "repository"], },
      ] {
      s
      .expect(
        handoff_refused(() => {
          @app.setup_return(offer, changed, "private draft", response)
        }),
      )
      .to_be_true()
    }
    s
    .expect(
      handoff_refused(() => @app.setup_return(offer, input, "edited", response)),
    )
    .to_be_true()
    s
    .expect(
      handoff_refused(() => {
        @app.setup_handoff(offer, { ..input, sources: ["invented"], }, "")
      }),
    )
    .to_be_true()
  })
}

///|
test "setup handoff works without an API provider and preserves the original capability list" {
  let offer = { ..guided_setup_offer(), providers: [], }
  let input = { ..offer.initial_selection(), provider: "claude", }
  let stamp = handoff_stamp(@app.setup_handoff(offer, input, ""))
  let reply : Json = { "stamp": Json::string(stamp), "picks": ["product-0"] }
  let result = @app.setup_return(offer, input, "", reply.stringify())
  @expect.expect_all(s => {
    s.expect(input.manual_disclosure(offer).problem).to_equal(None)
    s.expect(input.manual_disclosure(offer).sources).to_equal(offer.sources())
    s.expect(result.providers.is_empty()).to_be_true()
    s.expect(result.review(input).is_empty()).to_be_true()
    s.expect(result.manual_review(input).length()).to_equal(1)
    s
    .expect(
      handoff_refused(() => {
        @app.setup_handoff(offer, { ..input, provider: "unknown", }, "")
      }),
    )
    .to_be_true()
    s
    .expect(
      handoff_refused(() => {
        @app.setup_handoff(offer, input.toggle("factory"), "")
      }),
    )
    .to_be_true()
  })
}

///|
test "setup handoff rejects the entire return for unsupported, duplicate or conflicting picks" {
  let base = guided_setup_offer()
  let product = base.report.catalog[0]
  let offer = {
    ..base,
    report: { ..base.report, catalog: [product, product], },
  }
  let input = offer.initial_selection()
  let stamp = handoff_stamp(@app.setup_handoff(offer, input, ""))
  let answer = (picks : Json) => {
    Json::object({ "stamp": Json::string(stamp), "picks": picks }).stringify()
  }
  let accepted = @app.setup_return(
    offer,
    input,
    "",
    answer(["product-0", "owner-0"]),
  )
  @expect.expect(accepted.picks).to_equal(["product-0", "owner-0"])
  @expect.expect_all(s => {
    let rejected : Array[Json] = [
      [],
      "product-0",
      ["product-0", null],
      ["product-0", "product-0"],
      ["product-0", "repository"],
      ["product-0", "product-1"],
      ["product-0", "https://invented.example"],
    ]
    for picks in rejected {
      s
      .expect(
        handoff_refused(() => @app.setup_return(offer, input, "", answer(picks))),
      )
      .to_be_true()
    }
  })
}

///|
fn issue_offer() -> @app.IssuePlanReply {
  {
    guided: true,
    usage: Some(Subscription),
    host: "private-host",
    rows: [],
    candidates: ["private-change"],
    bundles: ["private-bundle"],
    preview: Some("unselected preview"),
    stamp: "local-request",
    sources: [{ reference: "s1", text: "Keep reminders when events move", }],
    suggestions: [],
    notice: None,
  }
}

///|
fn issue_answer(
  field : String,
  text : String,
  evidence~ : String = "s1",
) -> Json {
  {
    "field": Json::string(field),
    "text": Json::string(text),
    "evidence": Json::string(evidence),
  }
}

///|
test "issue handoff binds the source contents, decision, request and local draft" {
  let offer = issue_offer()
  let draft = "My edits"
  let packet = @app.issue_handoff(offer, ExplainChanges, draft)
  let stamp = handoff_stamp(packet)
  let row = issue_answer("explanation", "The change keeps the previous offset.")
  let reply : Json = { "stamp": Json::string(stamp), "suggestions": [row] }
  let response = reply.stringify()
  let result = @app.issue_return(offer, ExplainChanges, draft, response)
  guard @json.parse(packet) is Object(fields) else {
    fail("Expected a JSON request")
  }
  let original = offer.sources[0]
  @expect.expect_all(s => {
    s
    .expect(fields.get("sources"))
    .to_equal(Some(ToJson::to_json(offer.sources)))
    for
      hidden in [
        offer.stamp,
        draft,
        offer.host,
        "private-change",
        "private-bundle",
        "unselected preview",
      ] {
      s.expect(packet.contains(hidden)).to_be_false()
    }
    s.expect(result.stamp).to_equal(offer.stamp)
    s.expect(result.sources).to_equal(offer.sources)
    s.expect(ToJson::to_json(result.suggestions)).to_equal(Json::array([row]))
    for
      changed in [
        { ..offer, stamp: "other-request", },
        { ..offer, sources: [{ ..original, text: "Changed", }], },
        { ..offer, sources: [{ ..original, reference: "s2", }], },
        { ..offer, sources: [original, { reference: "s2", text: "Added", }], },
      ] {
      s
      .expect(
        handoff_refused(() => {
          @app.issue_return(changed, ExplainChanges, draft, response)
        }),
      )
      .to_be_true()
    }
    s
    .expect(
      handoff_refused(() => {
        @app.issue_return(offer, ExplainChecks, draft, response)
      }),
    )
    .to_be_true()
    s
    .expect(
      handoff_refused(() => {
        @app.issue_return(offer, ExplainChanges, "edited", response)
      }),
    )
    .to_be_true()
  })
}

///|
test "issue handoff accepts exactly one bounded JSON return without extra or repeated keys" {
  let offer = issue_offer()
  let stamp = handoff_stamp(@app.issue_handoff(offer, Draft, ""))
  let row = issue_answer("why", "Reminders must stay useful.").stringify()
  let prefix = "{\"stamp\":\"" + stamp + "\",\"suggestions\":"
  let response = prefix + "[" + row + "]}"
  let full = response + " ".repeat(65536 - response.length())
  let accepted = @app.issue_return(offer, Draft, "", full)
  @expect.expect(accepted.suggestions.length()).to_equal(1)
  @expect.expect_all(s => {
    for
      invalid in [
        full + " ",
        full.replace_all(old="useful", new="uséful"),
        " ".repeat(65537),
        "not JSON",
        "null",
        response + response,
        prefix + "[" + row + "],\"unknown\":false}",
        prefix + "[" + row + "],\"st\\u0061mp\":\"" + stamp + "\"}",
        prefix +
        "[{\"field\":\"why\",\"field\":\"why\",\"text\":\"ok\",\"evidence\":\"s1\"}]}",
        prefix + "[[[[" + row + "]]]]}",
        prefix + "[{\"field\":\"why\",\"text\":\"ok\",\"evidence\":\"s2\"}]}",
        "{\"suggestions\":[" + row + "]}",
      ] {
      s
      .expect(
        handoff_refused(() => @app.issue_return(offer, Draft, "", invalid)),
      )
      .to_be_true()
    }
  })
}

///|
test "each issue decision permits only its own fields through the shared API validator" {
  let sources = issue_offer().sources
  let cases : Array[(@app.IssueDecision, Array[String])] = [
    (Draft, ["why", "changes", "examples", "questions"]),
    (Scope, ["purpose", "scope"]),
    (Related, ["related"]),
    (ExplainChanges, ["explanation"]),
    (NextAction, ["explanation"]),
    (ExplainChecks, ["explanation"]),
  ]
  for pair in cases {
    let (decision, allowed) = pair
    let rows = allowed.map(field => {
      issue_answer(field, "Use this " + field + ".")
    })
    let checked = @app.issue_suggestions(decision, sources, Json::array(rows))
    @expect.expect(ToJson::to_json(checked)).to_equal(Json::array(rows))
    @expect.expect_all(s => {
      for
        field in [
          "why", "changes", "examples", "questions", "purpose", "scope", "explanation",
          "related", "command",
        ] {
        let row = issue_answer(field, "Keep the offset.")
        s
        .expect(
          handoff_refused(() => @app.issue_suggestions(decision, sources, [row])),
        )
        .to_equal(!allowed.contains(field))
      }
    })
  }
}

///|
test "issue suggestions reject ambiguous evidence, unsafe prose, duplicates and partial answers" {
  let offer = issue_offer()
  let sources = offer.sources
  let source = sources[0]
  let valid = issue_answer("why", "a".repeat(4096))
  let checked = @app.issue_suggestions(Draft, sources, [valid])
  @expect.expect(checked.length()).to_equal(1)
  @expect.expect_all(s => {
    let malformed : Array[Json] = [
      [],
      null,
      valid,
      [null],
      [valid, valid],
      [valid, issue_answer("why", "Conflicting answer")],
      [valid, issue_answer("changes", "Text", evidence=" s1")],
      [valid, issue_answer("changes", "Text", evidence="s2")],
      [{ "field": "why", "text": "Text", "evidence": ["s1"] }],
      [{ "field": "why", "text": "Text", "evidence": "s1", "link": "unknown" }],
      [{ "field": "why", "text": "Text" }],
    ]
    for invalid in malformed {
      s
      .expect(
        handoff_refused(() => @app.issue_suggestions(Draft, sources, invalid)),
      )
      .to_be_true()
    }
    for
      text in [
        "",
        "  ",
        "a".repeat(4097),
        "line\rreplace",
        "hidden\u{1b}",
        "a\u{202e}b",
        "HTTPS://invented.example",
        "See //unknown",
        "Link to example.org",
        "[see](relative)",
        "<a href='other'>",
        "mailto:someone",
        "See #123",
      ] {
      s
      .expect(
        handoff_refused(() => {
          @app.issue_suggestions(Draft, sources, [issue_answer("why", text)])
        }),
      )
      .to_be_true()
    }
    let bad_sources : Array[ReadOnlyArray[@app.IssueExcerpt]] = [
      [],
      [source, source],
      [{ ..source, reference: "", }],
      [{ ..source, text: " ", }],
      [{ ..source, reference: "s".repeat(129), }],
      [{ ..source, reference: "https://invented.example", }],
      [{ ..source, text: "界".repeat(22000), }],
    ]
    for invalid in bad_sources {
      s
      .expect(
        handoff_refused(() => {
          @app.issue_handoff({ ..offer, sources: invalid, }, Draft, "")
        }),
      )
      .to_be_true()
    }
  })
}
