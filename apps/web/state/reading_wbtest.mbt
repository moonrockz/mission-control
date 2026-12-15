///|
fn sample_speech_script() -> @ui.SpeechScript {
  @ui.build_speech_script(doc_key="review:proposal", doc_title="Proposal", lines=[
    "## Goals", "", "Ship reading time estimates.", "", "## Design", "", "Use guarded browser speech synthesis.",
  ])
}

///|
test "narration starts from section, advances chunks, ignores stale callbacks, and stops cleanly" {
  let view = connected_view()
  let script = sample_speech_script()
  view.send(SpeechAvailabilityReported(Available([])))
  view.send(
    NarrationStartRequested(
      script,
      FromSection(@ui.SectionIndex::of_non_negative(1)),
    ),
  )
  guard view.model.narration.playback.session_id() is Some(sid) &&
    view.model.narration.playback.chunk_index() is Some(start_idx) else {
    fail("expected Speaking playback state")
  }
  assert_eq(
    view.model.active_narration_section(script.doc_key()),
    Some(@ui.SectionIndex::of_non_negative(1)),
  )
  // Stale session and stale chunk callbacks (end and fail) must be ignored.
  let stale_sid = sid.next()
  view.send(SpeechChunkEnded(stale_sid, start_idx))
  view.send(
    SpeechChunkFailed(
      stale_sid,
      start_idx,
      @ui.SpeechFailure::of_code("synthesis-failed"),
    ),
  )
  guard start_idx.next() is Some(next_idx) else {
    fail("expected valid next chunk index")
  }
  view.send(
    SpeechChunkFailed(
      sid,
      next_idx,
      @ui.SpeechFailure::of_code("synthesis-failed"),
    ),
  )
  assert_true(view.model.narration.playback.is_speaking())
  assert_eq(view.model.narration.last_error, None)
  // Advancing through section 1 chunks finishes cleanly and emits KeepFocusOn
  // so focus is not dropped when the playback bar unmounts.
  view.send(SpeechChunkEnded(sid, start_idx))
  let (finished, finish_fx) = step(view.model, SpeechChunkEnded(sid, next_idx))
  assert_true(finished.narration.playback.is_stopped())
  assert_eq(finish_fx, [KeepFocusOn(ReaderListenButton)])
}

///|
test "FromSection on a non-speakable section is a no-op instead of jumping to chunk 0" {
  let view = connected_view()
  let script = @ui.build_speech_script(
    doc_key="doc:hr",
    doc_title="HR",
    lines=["---", "## Real", "", "Spoken text."],
    has_frontmatter=false,
  )
  let (next, fx) = step(
    view.model,
    NarrationStartRequested(script, FromSection(@ui.SectionIndex::zero())),
  )
  assert_true(next.narration.playback.is_stopped())
  assert_eq(fx.length(), 0)
  // Document-level Listen still starts at chunk 0.
  let (started, start_fx) = step(
    next,
    NarrationStartRequested(script, FromDocument),
  )
  assert_true(started.narration.playback.is_speaking())
  assert_true(start_fx.iter().any(e => e is SpeakChunk(..)))
}

///|
test "pause, resume, and section stepping respect bounds and preserve chunk index" {
  let view = connected_view()
  let script = sample_speech_script()
  view.send(NarrationStartRequested(script, FromDocument))
  guard view.model.narration.playback.chunk_index() is Some(initial_chunk) else {
    fail("expected Speaking")
  }
  let (paused, pause_fx) = step(view.model, NarrationPauseRequested)
  assert_true(pause_fx.contains(StopSpeech))
  assert_true(paused.narration.playback.is_paused())
  assert_eq(paused.narration.playback.chunk_index(), Some(initial_chunk))
  // Step forward while paused moves to section 1 and stays paused.
  let (stepped_fwd, fwd_fx) = step(paused, NarrationStepSection(Next))
  assert_eq(
    stepped_fwd.active_narration_section(script.doc_key()),
    Some(@ui.SectionIndex::of_non_negative(1)),
  )
  assert_true(stepped_fwd.narration.playback.is_paused())
  assert_true(
    fwd_fx.contains(ScrollToSpeechSection(@ui.SectionIndex::of_non_negative(1))),
  )
  // Stepping past last section clamps to section 1.
  let (clamped_fwd, _) = step(stepped_fwd, NarrationStepSection(Next))
  assert_eq(
    clamped_fwd.active_narration_section(script.doc_key()),
    Some(@ui.SectionIndex::of_non_negative(1)),
  )
  // Resume speaks from retained section 1 chunk.
  let (resumed, res_fx) = step(clamped_fwd, NarrationResumeRequested)
  assert_true(resumed.narration.playback.is_speaking())
  assert_true(res_fx.iter().any(e => e is SpeakChunk(..)))
  // Step back while speaking moves to section 0 and restarts speech.
  let (back, back_fx) = step(resumed, NarrationStepSection(Previous))
  assert_eq(
    back.active_narration_section(script.doc_key()),
    Some(@ui.SectionIndex::zero()),
  )
  assert_true(back_fx.iter().any(e => e is SpeakChunk(..)))
}

///|
test "rate and voice changes restart active speech immediately" {
  let view = connected_view()
  let script = sample_speech_script()
  view.send(NarrationStartRequested(script, FromDocument))
  let (faster, rate_fx) = step(view.model, SpeechRateChosen(Rate150))
  assert_eq(faster.speech_rate, Rate150)
  assert_true(rate_fx.contains(StoreSpeechRate(Rate150)))
  assert_true(rate_fx.iter().any(e => e is SpeakChunk(rate=Rate150, ..)))
  let uri = try! @ui.VoiceUri("urn:voice:en")
  let (voiced, voice_fx) = step(faster, VoiceChoiceChosen(NamedVoice(uri)))
  assert_eq(voiced.voice_choice, NamedVoice(uri))
  assert_true(voice_fx.contains(StoreVoiceChoice(NamedVoice(uri))))
  assert_true(
    voice_fx
    .iter()
    .any(e => e is SpeakChunk(voice=NamedVoice(u), ..) && u == uri),
  )
}

///|
test "disabling voice narration stops active speech and prevents restart" {
  let view = connected_view()
  let script = sample_speech_script()
  view.send(NarrationStartRequested(script, FromDocument))
  assert_true(view.model.narration.is_active())
  let (next, effects) = step(
    view.model,
    ActionChosen(ToggleVoiceNarration(Disabled)),
  )
  assert_eq(next.voice_narration, Disabled)
  assert_true(next.narration.playback.is_stopped())
  assert_eq(effects, [
    StoreVoiceNarration(Disabled),
    StopSpeech,
    KeepFocusOn(ReaderListenButton),
  ])
  let (after_try, try_effects) = step(
    next,
    NarrationStartRequested(script, FromDocument),
  )
  assert_true(after_try.narration.playback.is_stopped())
  assert_eq(try_effects.length(), 0)
}

///|
test "Settings voice preview stops when Settings closes or switches tab" {
  let view = connected_view()
  view.send(OpenSettingsTab(Reading))
  let preview = @ui.build_speech_script(
    doc_key="settings:voice-preview",
    doc_title="Preview",
    lines=["Testing voice."],
    has_frontmatter=false,
  )
  view.send(NarrationStartRequested(preview, VoicePreview))
  assert_true(view.model.narration.is_active())
  let (closed, close_fx) = step(view.model, CloseSettings)
  assert_true(closed.narration.playback.is_stopped())
  assert_true(close_fx.contains(StopSpeech))

  // Switching Settings tab away from Reading also stops the preview.
  let view2 = connected_view()
  view2.send(OpenSettingsTab(Reading))
  view2.send(NarrationStartRequested(preview, VoicePreview))
  let (switched, switch_fx) = step(view2.model, SettingsTabChosen(Perspectives))
  assert_true(switched.narration.playback.is_stopped())
  assert_true(switch_fx.contains(StopSpeech))
  assert_true(switch_fx.contains(KeepFocusOn(SettingsTestVoiceButton)))

  // Settings preview natural completion, failure, and direct disable all
  // recover focus inside Settings (never the inert workspace).
  let view3 = connected_view()
  view3.send(OpenSettingsTab(Reading))
  view3.send(NarrationStartRequested(preview, VoicePreview))
  guard view3.model.narration.playback.session_id() is Some(psid) &&
    view3.model.narration.playback.chunk_index() is Some(pidx) else {
    fail("expected active preview")
  }
  let (done_preview, done_fx) = step(view3.model, SpeechChunkEnded(psid, pidx))
  assert_true(done_preview.narration.playback.is_stopped())
  assert_eq(done_fx, [KeepFocusOn(SettingsTestVoiceButton)])

  let (fail_preview, fail_fx) = step(
    view3.model,
    SpeechChunkFailed(
      psid,
      pidx,
      @ui.SpeechFailure::of_code("synthesis-failed"),
    ),
  )
  assert_true(fail_preview.narration.playback.is_stopped())
  assert_eq(fail_fx, [StopSpeech, KeepFocusOn(SettingsTestVoiceButton)])

  let (disabled_preview, disable_fx) = step(
    view3.model,
    ActionChosen(ToggleVoiceNarration(Disabled)),
  )
  assert_true(disabled_preview.narration.playback.is_stopped())
  assert_eq(disable_fx, [
    StoreVoiceNarration(Disabled),
    StopSpeech,
    KeepFocusOn(SettingsTestVoiceButton),
  ])
}

///|
test "unavailable speech synthesis degrades safely with typed failure code" {
  let view = connected_view()
  let script = sample_speech_script()
  let failure = @ui.SpeechFailure::Unsupported
  view.send(NarrationStartRequested(script, FromDocument))
  let (stopped, fx) = step(
    view.model,
    SpeechAvailabilityReported(Unavailable(failure)),
  )
  assert_false(stopped.narration.can_speak())
  assert_true(stopped.narration.playback.is_stopped())
  assert_eq(stopped.narration.last_error, Some(failure))
  assert_eq(fx, [StopSpeech, KeepFocusOn(ReaderListenButton)])
  let (retry, retry_fx) = step(
    stopped,
    NarrationStartRequested(script, FromDocument),
  )
  assert_true(retry.narration.playback.is_stopped())
  assert_eq(retry_fx.length(), 0)
}

///|
test "switching perspective stops active narration and clears stale reader errors" {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(ReviewSurfaceChosen(ReviewReader))
  let script = sample_speech_script()
  view.send(NarrationStartRequested(script, FromDocument))
  assert_true(view.model.narration.is_active())
  let (next, effects) = step(view.model, ActionChosen(SetPerspective(Plan)))
  assert_true(next.narration.playback.is_stopped())
  assert_true(effects.contains(StopSpeech))

  // Navigating also clears a stale last_error when already Stopped.
  let view2 = connected_view()
  view2.send(HashChanged(ProjectRoute(id(1))))
  view2.send(ActionChosen(SetPerspective(Review)))
  view2.send(ReviewSurfaceChosen(ReviewReader))
  view2.send(NarrationStartRequested(script, FromDocument))
  guard view2.model.narration.playback.session_id() is Some(sid) &&
    view2.model.narration.playback.chunk_index() is Some(cidx) else {
    fail("expected Speaking")
  }
  view2.send(
    SpeechChunkFailed(sid, cidx, @ui.SpeechFailure::of_code("synthesis-failed")),
  )
  assert_true(view2.model.narration.playback.is_stopped())
  assert_true(view2.model.narration.last_error is Some(_))
  let (nav_next, _) = step(view2.model, ActionChosen(SetPerspective(Knowledge)))
  assert_eq(nav_next.narration.last_error, None)
}

///|
test "switching mockup Review or KB documents stops narration even from Landing surface" {
  // Mockup Review renders directly without requiring ReviewReader surface.
  let rev = connected_view()
  rev.send(HashChanged(ProjectRoute(id(1))))
  rev.send(ActionChosen(SetPerspective(Review)))
  assert_true(rev.model.review_surface is ReviewLanding)
  let script = sample_speech_script()
  rev.send(NarrationStartRequested(script, FromDocument))
  assert_true(rev.model.narration.is_active())
  let (rev_switched, rev_fx) = step(rev.model, ReviewDocChosen(Design))
  assert_true(rev_switched.narration.playback.is_stopped())
  assert_true(rev_fx.contains(StopSpeech))

  // Mockup Knowledge Base renders directly without requiring KbReader surface.
  let kb = connected_view()
  kb.send(HashChanged(ProjectRoute(id(1))))
  kb.send(ActionChosen(SetPerspective(Knowledge)))
  kb.send(ActionChosen(SetKnowledgeView(KnowledgeBase)))
  assert_true(kb.model.kb_surface is KbLanding)
  kb.send(NarrationStartRequested(script, FromDocument))
  assert_true(kb.model.narration.is_active())
  let (kb_switched, kb_fx) = step(kb.model, KbDocChosen(KbAdrMasking))
  assert_true(kb_switched.narration.playback.is_stopped())
  assert_true(kb_fx.contains(StopSpeech))
}

///|
test "stale SpeechChunkFailed does not record diagnostics, while accepted failure does" {
  let view = connected_view()
  let script = sample_speech_script()
  view.send(SpeechAvailabilityReported(Available([])))
  view.send(NarrationStartRequested(script, FromDocument))
  guard view.model.narration.playback.session_id() is Some(sid) &&
    view.model.narration.playback.chunk_index() is Some(cidx) else {
    fail("expected Speaking")
  }
  let diag_count_before = view.model.diagnostics.visible_rows().length()
  // Stale session failure must be ignored AND produce no diagnostic warning.
  view.send(
    SpeechChunkFailed(
      sid.next(),
      cidx,
      @ui.SpeechFailure::of_code("synthesis-failed"),
    ),
  )
  assert_true(view.model.narration.is_active())
  assert_eq(view.model.diagnostics.visible_rows().length(), diag_count_before)
  // Accepted failure stops narration, preserves focus, and records a diagnostic warning.
  let (failed_model, fail_fx) = step(
    view.model,
    SpeechChunkFailed(sid, cidx, @ui.SpeechFailure::of_code("synthesis-failed")),
  )
  assert_true(failed_model.narration.playback.is_stopped())
  assert_eq(fail_fx, [StopSpeech, KeepFocusOn(ReaderListenButton)])
  assert_eq(
    failed_model.diagnostics.visible_rows().length(),
    diag_count_before + 1,
  )
}

///|
test "live content refresh stops active narration when text changes and preserves it when unchanged" {
  let view = connected_view()
  let p1 = project(1, "/code/demo")
  let w1 = sample_workspace(1, "main", "/code/demo", branch="main")
  let ws_id = w1.id
  view.send(HashChanged(ProjectRoute(p1.id)))
  view.reply("open_project", p1)
  view.reply(
    "list_workspaces",
    @app.ProjectWorkspaces::Populated(@app.WorkspaceSet([w1], default_id=ws_id)),
  )
  let make_intent = (body_line : String) => {
    let doc : @app.WirePacketDocument = {
      step: 0,
      role: Proposal,
      title: "Demo Proposal",
      path: "openspec/changes/demo/proposal.md",
      summary: "",
      review: None,
      source_lines: ["## Why", body_line],
      requirements: [],
      tasks: [],
    }
    let item : @app.WireIntentItem = {
      id: "urn:mc:intent:demo-11111111",
      slug: "demo",
      title: "Demo Change",
      adapter: @app.AdapterId::openspec(),
      stage: "propose",
      status: Active,
      origin_path: "openspec/changes/demo",
      task_progress: { completed: 0, total: 0, },
      packet: { documents: [doc], },
    }
    (
      { workspace: ws_id, items: [item], specs: [], diagnostics: [], } :
      @app.WorkspaceIntent)
  }
  view.send(IntentListed(ws_id, make_intent("Original proposal text.")))
  view.send(ActionChosen(SetPerspective(Review)))
  view.send(LiveIntentSelected("urn:mc:intent:demo-11111111"))
  view.send(ReviewSurfaceChosen(ReviewReader))
  view.send(FocusChanged(EnterZen))
  view.send(FocusChanged(EnterReading))
  @expect.expect(view.model.focus_mode).to_equal(Reading(Zen))
  for _ in 0..<12 {
    view.send(FocusChanged(Larger))
  }
  @expect.expect(view.model.reading_style.size).to_equal(24)
  for _ in 0..<12 {
    view.send(FocusChanged(Smaller))
  }
  @expect.expect(view.model.reading_style.size).to_equal(15)
  view.send(FocusChanged(ResetText))
  @expect.expect(view.model.reading_style.size).to_equal(18)
  view.send(FocusChanged(Leave))
  @expect.expect(view.model.focus_mode).to_equal(Work(Zen))
  view.send(FocusChanged(Leave))
  @expect.expect(view.model.focus_mode).to_equal(Work(Workspace))
  let reading = view.model.document_reading(
    doc_key="review-change:urn:mc:intent:demo-11111111:openspec/changes/demo/proposal.md",
    doc_title="Demo Proposal",
    lines=["## Why", "Original proposal text."],
    has_frontmatter=true,
  )
  view.send(SpeechAvailabilityReported(Available([])))
  view.send(NarrationStartRequested(reading.script(), FromDocument))
  assert_true(view.model.narration.is_active())

  // Identical refresh keeps narration active.
  let (same_next, same_fx) = step(
    view.model,
    IntentListed(ws_id, make_intent("Original proposal text.")),
  )
  assert_true(same_next.narration.is_active())
  assert_false(same_fx.contains(StopSpeech))

  // Changed prose at the same document path stops narration, cancels speech,
  // and emits KeepFocusOn when the playback bar unmounts.
  let (changed_next, changed_fx) = step(
    same_next,
    IntentListed(ws_id, make_intent("Updated proposal text.")),
  )
  assert_true(changed_next.narration.playback.is_stopped())
  assert_true(changed_fx.contains(StopSpeech))
  assert_true(changed_fx.contains(KeepFocusOn(ReaderListenButton)))

  // Stopping from the reader playback bar restores focus to Listen; stopping
  // from Settings Reading restores focus to Test Voice.
  let (restarted, _) = step(
    view.model,
    NarrationStartRequested(reading.script(), FromDocument),
  )
  let (stopped_reader, reader_fx) = step(restarted, NarrationStopRequested)
  assert_true(stopped_reader.narration.playback.is_stopped())
  assert_eq(reader_fx, [StopSpeech, Focus(ReaderListenButton)])

  let settings_model : Model = { ..restarted, settings: Open(Reading), }
  let (stopped_settings, settings_fx) = step(
    settings_model,
    NarrationStopRequested,
  )
  assert_true(stopped_settings.narration.playback.is_stopped())
  assert_eq(settings_fx, [StopSpeech, Focus(SettingsTestVoiceButton)])
}
