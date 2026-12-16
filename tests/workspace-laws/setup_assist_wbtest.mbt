///|
test "law: advice is independent of repeated or foreign picks and cannot change saved setup" {
  @expect.for_all(
    (n : UInt32) => {
      let personas = @app.setup_personas()
      let key = personas[(n % personas.length().reinterpret_as_uint()).reinterpret_as_int()].0
      let id = "persona-" + key
      let report : @app.SetupReport = {
        project: None,
        workspace: None,
        first_use: true,
        verified: None,
        data: @app.SetupData::empty(),
        discovery: "",
        catalog: [],
        overviews: [],
        creation: None,
        repo_setup: None,
        factory_preview: None,
        notice: None,
      }
      let offer : @app.SetupAssistOffer = {
        report,
        stamp: n.to_string(),
        providers: ["example"],
        readme: [],
        picks: [id],
        notice: None,
      }
      let request = { ..offer.initial_selection(), work: "I work as a " + key, }
      let repeated = { ..offer, picks: [id, "foreign-" + n.to_string(), id], }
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
