///|
test "bounded score smart constructor checks both boundaries" {
  let below : Result[Score, ScoreError] = Ok(Score(-1)) catch { e => Err(e) }
  assert_eq(below, Err(BelowZero(-1)))
  assert_eq((try! Score(0)).value(), 0)
  assert_eq((try! Score(0)).grade(), F)
  assert_eq((try! Score(60)).grade(), D)
  assert_eq((try! Score(70)).grade(), C)
  assert_eq((try! Score(80)).grade(), B)
  assert_eq((try! Score(90)).grade(), A)
  assert_eq((try! Score(100)).value(), 100)
  assert_eq((try! Score(100)).grade(), A)
  let above : Result[Score, ScoreError] = Ok(Score(101)) catch { e => Err(e) }
  assert_eq(above, Err(AboveMax(101)))
  assert_eq(Score::clamped(-5).value(), 0)
  assert_eq(Score::clamped(150).value(), 100)
}

///|
test "task progress, warning count, and step number enforce invariants" {
  let neg_done : Result[TaskProgress, TaskProgressError] = Ok(
    TaskProgress(-1, 3),
  ) catch {
    e => Err(e)
  }
  assert_eq(neg_done, Err(NegativeDone(-1)))
  let neg_total : Result[TaskProgress, TaskProgressError] = Ok(
    TaskProgress(0, -1),
  ) catch {
    e => Err(e)
  }
  assert_eq(neg_total, Err(NegativeTotal(-1)))
  let exceeds : Result[TaskProgress, TaskProgressError] = Ok(TaskProgress(4, 3)) catch {
    e => Err(e)
  }
  assert_eq(exceeds, Err(DoneExceedsTotal(4, 3)))
  let tp = try! TaskProgress(2, 4)
  assert_false(tp.is_complete())
  assert_true(tp.complete_all().is_complete())
  assert_false((try! TaskProgress(0, 0)).is_complete())

  let neg_warn : Result[WarningCount, WarningCountError] = Ok(WarningCount(-1)) catch {
    e => Err(e)
  }
  assert_eq(neg_warn, Err(Negative(-1)))
  assert_true((try! WarningCount(0)).is_zero())
  assert_false((try! WarningCount(1)).is_zero())

  let zero_step : Result[StepNumber, StepNumberError] = Ok(StepNumber(0)) catch {
    e => Err(e)
  }
  assert_eq(zero_step, Err(NonPositive(0)))
  assert_eq((try! StepNumber(1)).value(), 1)
}

///|
test "concept iri smart constructor validates scheme and whitespace" {
  let empty : Result[ConceptIri, ConceptIriError] = Ok(ConceptIri("")) catch {
    e => Err(e)
  }
  assert_eq(empty, Err(Empty))
  let bad_scheme : Result[ConceptIri, ConceptIriError] = Ok(
    ConceptIri("dict#Pan"),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_scheme, Err(MissingScheme("dict#Pan")))
  let bare_scheme : Result[ConceptIri, ConceptIriError] = Ok(
    ConceptIri("https://"),
  ) catch {
    e => Err(e)
  }
  assert_eq(bare_scheme, Err(MissingScheme("https://")))
  let with_space : Result[ConceptIri, ConceptIriError] = Ok(
    ConceptIri("https://org.example/dict#Credit Card"),
  ) catch {
    e => Err(e)
  }
  assert_eq(
    with_space,
    Err(ContainsWhitespace("https://org.example/dict#Credit Card")),
  )
  assert_eq(
    (try! ConceptIri("https://org.example/dict#Pan")).as_str(),
    "https://org.example/dict#Pan",
  )
  assert_eq(
    (try! ConceptIri("urn:example:dict:pan")).as_str(),
    "urn:example:dict:pan",
  )
}

///|
test "color scheme storage round-trips and falls back on unknown values" {
  for scheme in [ColorScheme::Moonrockz, Minimal, WarmEditorial] {
    assert_eq(ColorScheme::of_stored(scheme.stored()), scheme)
  }
  assert_eq(ColorScheme::of_stored(""), Moonrockz)
  assert_eq(ColorScheme::of_stored(" unknown-theme "), Moonrockz)
  assert_eq(ColorScheme::of_stored("MINIMAL"), Moonrockz)
}

///|
test "appearance storage round-trips and falls back on unknown values" {
  for appearance in [Appearance::System, Light, Dark] {
    assert_eq(Appearance::of_stored(appearance.stored()), appearance)
  }
  assert_eq(Appearance::System.next(), Light)
  assert_eq(Appearance::Light.next(), Dark)
  assert_eq(Appearance::Dark.next(), System)
  assert_eq(Appearance::of_stored(""), System)
  assert_eq(Appearance::of_stored(" light "), System)
  assert_eq(Appearance::of_stored("DARK"), System)
}

///|
test "brand identity smart constructors validate, round-trip storage, and reject untrusted image URLs" {
  assert_eq(BrandTitle::parse(""), None)
  assert_eq(BrandTitle::parse("   "), None)
  assert_eq(BrandTitle::parse("Line1\nLine2"), None)
  assert_eq(
    BrandTitle::parse("  Acme Control  ").map(t => t.as_str()),
    Some("Acme Control"),
  )

  assert_eq(BrandMonogram::parse(""), None)
  assert_eq(BrandMonogram::parse("ABCD"), None)
  assert_eq(BrandMonogram::parse("A!"), None)
  assert_eq(BrandMonogram::parse(" ac ").map(m => m.as_str()), Some("AC"))

  assert_eq(BrandEmoji::parse(""), None)
  assert_eq(BrandEmoji::parse("a\nb"), None)
  assert_eq(BrandEmoji::parse("🚀").map(e => e.as_str()), Some("🚀"))

  let png_data = "data:image/png;base64,iVBORw0KGgo="
  assert_eq(BrandImageUrl::parse(png_data).map(u => u.as_str()), Some(png_data))
  assert_eq(BrandImageUrl::parse("https://evil.example/a.png"), None)
  assert_eq(BrandImageUrl::parse("javascript:alert(1)"), None)
  assert_eq(BrandImageUrl::parse("data:image/svg+xml;base64,PHN2Zz4="), None)
  assert_eq(BrandImageUrl::parse("data:image/png;base64,not valid!"), None)

  let samples : Array[BrandConfig] = [
    BrandConfig::default(),
    {
      mark: Monogram(BrandMonogram::parse("ac").unwrap()),
      title: BrandTitle::parse("Acme Control").unwrap(),
    },
    {
      mark: Emoji(BrandEmoji::parse("🛰️").unwrap()),
      title: BrandTitle::parse("Orbital Ops").unwrap(),
    },
    {
      mark: CustomImage(BrandImageUrl::parse(png_data).unwrap()),
      title: BrandTitle::parse("Custom Lab").unwrap(),
    },
  ]
  for config in samples {
    assert_eq(BrandConfig::of_stored(config.stored()), config)
  }
  // Untrusted stored image URL falls back cleanly to Moonrockz mark while preserving valid title.
  let untrusted = BrandConfig::of_stored(
    "v1\nAcme Control\nimage\nhttps://evil.example/icon.png",
  )
  assert_eq(untrusted.mark, Moonrockz)
  assert_eq(untrusted.title.as_str(), "Acme Control")
  assert_eq(BrandConfig::of_stored("corrupt"), BrandConfig::default())
}

///|
fn nav_target(
  project : @app.ProjectId?,
  perspective : Perspective,
  plan_view~ : PlanView = Board,
  review_doc~ : ReviewDocId = Spec,
) -> NavTarget {
  let route : Route = match project {
    Some(pid) => ProjectRoute(pid)
    None => NoRoute
  }
  NavTarget(route~, perspective~, plan_view~, review_doc~)
}

///|
test "navigation history pushes, goes back, goes forward, and clears forward on branch" {
  let t1 = nav_target(Some(id(1)), Plan)
  let t2 = nav_target(Some(id(1)), Review)
  let t3 = nav_target(Some(id(2)), Build)
  let h0 = NavHistory(t1)
  assert_false(h0.can_go_back())
  assert_false(h0.can_go_forward())
  assert_eq(h0.go_back(), None)
  assert_eq(h0.go_forward(), None)
  assert_eq(h0.push(t1), h0)

  let h1 = h0.push(t2).push(t3)
  assert_eq(h1.current(), t3)
  assert_eq(h1.back_len(), 2)
  assert_false(h1.can_go_forward())

  let (h2, got2) = h1.go_back().unwrap()
  assert_eq(got2, t2)
  assert_true(h2.can_go_back())
  assert_true(h2.can_go_forward())

  let (h3, got3) = h2.go_forward().unwrap()
  assert_eq(got3, t3)
  assert_false(h3.can_go_forward())

  let t4 = nav_target(Some(id(1)), Plan, plan_view=Bpmn)
  let h4 = h2.push(t4)
  assert_eq(h4.current(), t4)
  assert_false(h4.can_go_forward())
  assert_eq(h4.back_len(), 2)
}

///|
test "navigation history caps back stack size at the configured limit" {
  let mut h = NavHistory(nav_target(None, Plan))
  for i = 0; i < nav_history_limit + 15; i = i + 1 {
    h = h.push(nav_target(Some(id(i + 1)), Plan))
  }
  assert_eq(h.back_len(), nav_history_limit)
}

///|
test "navigation history prunes deleted projects and collapses adjacent duplicates" {
  let p1 = id(1)
  let p2 = id(2)
  let h = NavHistory(nav_target(Some(p2), Build))
    .push(nav_target(Some(p1), Plan))
    .push(nav_target(Some(p2), Build))
  // Removing p1 leaves back=[p2/Build], current=p2/Build -> deduplicated to back=[].
  let pruned = h.prune_project(p1)
  assert_eq(pruned.back_len(), 0)
  assert_eq(pruned.current(), nav_target(Some(p2), Build))

  // retain_projects prunes projects missing from a fresh server list.
  let retained = h.retain_projects(ReadOnlyArray::from_array([project(2, "b")]))
  assert_eq(retained.back_len(), 0)
  assert_eq(retained.current(), nav_target(Some(p2), Build))

  let cleared = pruned.prune_project(p2)
  assert_eq(cleared.current().project(), None)
}

///|
test "shortcuts handle perspective keys, Alt+Arrows, Escape, and Settings guard" {
  assert_eq(
    Shortcut::of_key(
      key="ArrowLeft",
      code="ArrowLeft",
      ctrl=false,
      alt=true,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
    ),
    Some(GoBack),
  )
  assert_eq(
    Shortcut::of_key(
      key="ArrowRight",
      code="ArrowRight",
      ctrl=false,
      alt=true,
      meta=false,
      shift=false,
      composing=false,
      mac=true,
    ),
    Some(GoForward),
  )
  assert_eq(
    Shortcut::of_key(
      key="3",
      code="Digit3",
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
    ),
    Some(SwitchPerspective(Review)),
  )
  assert_eq(
    Shortcut::of_key(
      key="4",
      code="Digit4",
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
    ),
    Some(SwitchPerspective(Knowledge)),
  )
  // LocalConceptId boundary checks (positive 1-based IDs only).
  let bad_zero_id : Result[LocalConceptId, LocalConceptIdError] = Ok(
    LocalConceptId(0),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_zero_id, Err(NonPositive(0)))
  let bad_neg_id : Result[LocalConceptId, LocalConceptIdError] = Ok(
    LocalConceptId(-3),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_neg_id, Err(NonPositive(-3)))
  assert_eq((try! LocalConceptId(1)).value(), 1)

  // ConceptLabel boundary checks: empty, 1 char, 60 chars, 61 chars, control chars.
  let empty_label : Result[ConceptLabel, ConceptLabelError] = Ok(
    ConceptLabel("   "),
  ) catch {
    e => Err(e)
  }
  assert_eq(empty_label, Err(Empty))
  assert_eq((try! ConceptLabel("A")).as_str(), "A")
  assert_eq((try! ConceptLabel("  Merchant Id  ")).as_str(), "Merchant Id")
  let label_60 = String::make(60, 'x')
  assert_eq((try! ConceptLabel(label_60)).as_str(), label_60)
  let label_61 : Result[ConceptLabel, ConceptLabelError] = Ok(
    ConceptLabel(String::make(61, 'x')),
  ) catch {
    e => Err(e)
  }
  assert_eq(label_61, Err(TooLong(61)))
  for bad in ["Card\nNumber", "Card\tNumber", "Card\u{7f}Number"] {
    let res : Result[ConceptLabel, ConceptLabelError] = Ok(ConceptLabel(bad)) catch {
      e => Err(e)
    }
    assert_true(res is Err(ContainsControlChar(_)))
  }

  // ConceptDefinition boundary checks: empty, 1 char, 240 chars, 241 chars, control chars.
  let empty_def : Result[ConceptDefinition, ConceptDefinitionError] = Ok(
    ConceptDefinition("   "),
  ) catch {
    e => Err(e)
  }
  assert_eq(empty_def, Err(Empty))
  assert_eq((try! ConceptDefinition("X")).as_str(), "X")
  assert_eq(
    (try! ConceptDefinition("Unique processor identifier.")).as_str(),
    "Unique processor identifier.",
  )
  let def_240 = String::make(240, 'd')
  assert_eq((try! ConceptDefinition(def_240)).as_str(), def_240)
  let def_241 : Result[ConceptDefinition, ConceptDefinitionError] = Ok(
    ConceptDefinition(String::make(241, 'd')),
  ) catch {
    e => Err(e)
  }
  assert_eq(def_241, Err(TooLong(241)))
  for bad in ["Line1\nLine2", "Tab\there", "Del\u{7f}char"] {
    let res : Result[ConceptDefinition, ConceptDefinitionError] = Ok(
      ConceptDefinition(bad),
    ) catch {
      e => Err(e)
    }
    assert_true(res is Err(ContainsControlChar(_)))
  }
  assert_eq(
    Shortcut::of_key(
      key="1",
      code="Digit1",
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
      typing=true,
    ),
    None,
  )
  assert_eq(
    Shortcut::of_key(
      key="ArrowLeft",
      code="ArrowLeft",
      ctrl=false,
      alt=true,
      meta=false,
      shift=false,
      composing=false,
      mac=true,
      typing=true,
    ),
    None,
  )
  assert_eq(
    Shortcut::of_key(
      key="ArrowRight",
      code="ArrowRight",
      ctrl=false,
      alt=true,
      meta=false,
      shift=false,
      composing=false,
      mac=true,
      typing=true,
    ),
    None,
  )
  assert_eq(
    Shortcut::of_key(
      key="Escape",
      code="Escape",
      ctrl=false,
      alt=false,
      meta=false,
      shift=false,
      composing=false,
      mac=false,
      typing=true,
    ),
    Some(DismissOverlay),
  )
}

///|
test "step switches perspectives, records navigation history, guards settings shortcuts, and persists theme" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  assert_eq(view.model.perspective, Plan)
  assert_false(NavigateBack.enabled(view.model))

  view.send(ActionChosen(SetPerspective(Review)))
  assert_eq(view.model.perspective, Review)
  assert_true(NavigateBack.enabled(view.model))
  assert_false(NavigateForward.enabled(view.model))

  // Normalizing CC# in Review updates the live mockup state seen in Build and Plan.
  view.send(NormalizeDeprecatedTerm)
  assert_eq(view.model.active_mockup().selected().unwrap().score.value(), 94)

  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.perspective, Plan)
  assert_true(NavigateForward.enabled(view.model))
  assert_eq(view.model.active_mockup().selected().unwrap().score.value(), 94)

  view.send(ActionChosen(NavigateForward))
  assert_eq(view.model.perspective, Review)

  // Settings open focuses Back button and blocks background shortcuts.
  view.take_page() |> ignore
  view.send(ActionChosen(OpenSettings))
  assert_eq(view.model.settings, Open(Workflow))
  assert_eq(view.take_page(), [FocusSettingsBack])
  assert_true(view.model.shortcut_msg(ChangePrimarySidebar) is None)
  assert_true(view.model.shortcut_msg(GoBack) is None)
  assert_true(view.model.shortcut_msg(GoForward) is None)
  assert_true(view.model.shortcut_msg(DismissOverlay) is Some(CloseSettings))

  // Settings controls update project preview workflow state.
  view.send(PresetChosen(LightweightRfcV1))
  assert_eq(view.model.active_mockup().preset(), LightweightRfcV1)
  view.send(MinScorecardChosen(Score::clamped(90)))
  assert_eq(view.model.active_mockup().min_scorecard().value(), 90)
  view.send(ToggleSecurityGate)
  assert_true(view.model.active_mockup().has_security_gate())
  view.send(StudioStageChosen(SecurityGate))
  assert_eq(view.model.active_mockup().studio_stage(), SecurityGate)
  view.send(StudioExtraInputToggled(SecurityGate, ThreatModel))
  assert_true(
    view.model.active_mockup().has_extra_input(SecurityGate, ThreatModel),
  )
  view.send(
    StudioSourceEdited(
      "stateDiagram-v2\n  Explore --> Propose\n  Propose --> Implement\n  Implement --> Archived",
    ),
  )
  assert_eq(view.model.active_mockup().studio_error(), None)
  assert_eq(view.model.active_mockup().stages().length(), 4)
  view.send(StudioSourceEdited("invalid diagram"))
  assert_true(view.model.active_mockup().studio_error() is Some(_))

  view.send(CloseSettings)
  assert_eq(view.model.settings, Closed)

  // ProjectsListed prunes removed projects from history and mockups.
  view.send(ProjectsListed(ReadOnlyArray::from_array([project(2, "beta")])))
  assert_eq(view.model.history.current().project(), None)
  assert_eq(view.model.mockups.length(), 0)

  // Theme selection emits storage effects.
  view.take_page() |> ignore
  view.send(ColorSchemeChosen(WarmEditorial))
  view.send(AppearanceChosen(Light))
  assert_eq(view.model.color_scheme, WarmEditorial)
  assert_eq(view.model.appearance, Light)
  assert_eq(view.take_page(), [
    StoreColorScheme(WarmEditorial),
    StoreAppearance(Light),
  ])
}
