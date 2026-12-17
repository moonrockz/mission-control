///|
test "law: advice is independent of repeated or foreign picks and cannot change saved setup" {
  @expect.for_all(
    (n : UInt32) => {
      let personas = @app.setup_personas()
      let key = personas[(n % personas.length().reinterpret_as_uint()).reinterpret_as_int()].0
      let id = "persona-" + key
      let source : @app.CatalogSource = {
        target: {
          project: @app.ProjectId("urn:mc:proj:fixture-\{n}"),
          workspace: @app.WorkspaceId("urn:mc:ws:fixture-\{n}"),
        },
        bundle: "kb",
        document: "/hidden-\{n}.md",
      }
      let hidden : @app.SetupProduct = {
        name: "private-\{n}",
        source: Some(source),
      }
      let report : @app.SetupReport = {
        associations: {
          ..@app.AssociationCatalog::empty(),
          unavailable: [source],
        },
        project: None,
        workspace: None,
        first_use: true,
        verified: None,
        data: @app.SetupData::empty(),
        discovery: "",
        catalog: [hidden],
        overviews: [
          {
            source,
            description: hidden.name,
            components: [],
            owner: None,
            github_repositories: [],
          },
        ],
        creation: None,
        repo_setup: None,
        factory_preview: None,
        notice: None,
      }
      let offer : @app.SetupAssistOffer = {
        report,
        stamp: n.to_string(),
        guided: false,
        usage: Some(ApiKey),
        host: "Linux",
        providers: ["example"],
        readme: [],
        picks: [id],
        notice: None,
      }
      let request = { ..offer.initial_selection(), work: "I work as a " + key, }
      let repeated = {
        ..offer,
        picks: [id, "foreign-" + n.to_string(), id, "product-0"],
      }
      let rows = offer.review(request)
      let action : @app.SetupAssistAction = Suggest(request)
      let decoded : @app.SetupAssistAction = @json.from_json(
        ToJson::to_json(action),
      )
      let reply : @app.SetupAssistOffer = @json.from_json(
        ToJson::to_json(repeated),
      )
      let saved = @core.apply_setup(report.data, Persona(key))
      let changed = { ..offer, report: { ..report, data: saved, }, }
      @expect.expect_all(s => {
        s.expect(decoded).to_equal(action)
        s.expect(reply).to_equal(repeated)
        s.expect(rows.length()).to_equal(1)
        s.expect(reply.review(request)).to_equal(rows)
        s.expect(request.sources.is_empty()).to_be_true()
        s
        .expect(request.toggle("product-0").problem(offer) is Some(_))
        .to_be_true()
        s.expect(changed.review(request).is_empty()).to_equal(true)
        s
        .expect(offer.review({ ..request, work: "", }).is_empty())
        .to_equal(true)
        s.expect(offer.report.data).to_equal(@app.SetupData::empty())
      })
    },
    count=100,
    max_size=24,
    seed=0x5e7702UL,
  )
}

///|
test "law: a suggestion must cite one of this selection's evidence references" {
  @expect.for_all(
    (n : UInt32) => {
      let selected = "s" + n.to_string()
      let other = "other" + n.to_string()
      let sources : ReadOnlyArray[@app.IssueExcerpt] = [
        { reference: selected, text: "User selected", },
      ]
      let value = fn(ref_id : String) -> Json {
        [
          {
            "field": "why",
            "text": "Selected evidence",
            "evidence": Json::string(ref_id),
          },
        ]
      }
      let valid = @app.issue_suggestions(Draft, sources, value(selected))
      let rejected = (Some(@app.issue_suggestions(Draft, sources, value(other))) catch {
          _ => None
        })
        is None
      @expect.expect_all(s => {
        s.expect(valid[0].evidence).to_equal(selected)
        s.expect(rejected).to_be_true()
      })
    },
    count=100,
    max_size=24,
    seed=0x1aa527UL,
  )
}
