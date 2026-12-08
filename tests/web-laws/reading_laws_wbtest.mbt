///|
/// Generated multi-section Markdown document for reading-time and speech-script laws.
#derive(Debug)
priv struct ReadingDocCase {
  has_frontmatter : Bool
  use_non_bmp : Bool
  long_fence_info : Bool
  section_word_counts : Array[UInt32]
  section_code_counts : Array[UInt32]
  section_diagrams : Array[Bool]
}

///|
impl @quickcheck.Arbitrary for ReadingDocCase with fn arbitrary(size, state) {
  let (has_frontmatter, use_non_bmp, long_fence_info, raw_n) : (
    Bool,
    Bool,
    Bool,
    UInt32,
  ) = @quickcheck.Arbitrary::arbitrary(size, state)
  let n = (raw_n % 5U + 1U).reinterpret_as_int()
  let section_word_counts : Array[UInt32] = []
  let section_code_counts : Array[UInt32] = []
  let section_diagrams : Array[Bool] = []
  for i = 0; i < n; i = i + 1 {
    let (w, c, d) : (UInt32, UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(
      size, state,
    )
    section_word_counts.push(w % 80U + 1U)
    section_code_counts.push(c % 30U)
    section_diagrams.push(d)
  }
  {
    has_frontmatter,
    use_non_bmp,
    long_fence_info,
    section_word_counts,
    section_code_counts,
    section_diagrams,
  }
}

///|
impl @shrink.Shrink for ReadingDocCase with fn shrink(self) {
  if self.section_word_counts.length() <= 1 {
    return Iter::empty()
  }
  let shorter_w = self.section_word_counts[:self.section_word_counts.length() -
  1].to_owned()
  let shorter_c = self.section_code_counts[:self.section_code_counts.length() -
  1].to_owned()
  let shorter_d = self.section_diagrams[:self.section_diagrams.length() - 1].to_owned()
  [
    {
      ..self,
      section_word_counts: shorter_w,
      section_code_counts: shorter_c,
      section_diagrams: shorter_d,
    },
  ].iter()
}

///|
fn build_doc_lines(
  case_ : ReadingDocCase,
  include_frontmatter~ : Bool,
) -> ReadOnlyArray[String] {
  let lines : Array[String] = []
  if include_frontmatter {
    lines.push("---")
    lines.push("# generated yaml comment")
    lines.push("title: Generated Doc")
    lines.push("fm_secret_token: should_never_be_counted")
    lines.push("---")
  }
  lines.push("# Generated Document")
  let long_lang = if case_.long_fence_info {
    let buf = StringBuilder()
    for k = 0; k < 260; k = k + 1 {
      let _ = k
      buf.write_char('l')
    }
    buf.to_string()
  } else {
    "moonbit"
  }
  for i = 0; i < case_.section_word_counts.length(); i = i + 1 {
    lines.push("")
    if case_.use_non_bmp && i == 0 {
      let em = StringBuilder()
      for k = 0; k < 130; k = k + 1 {
        let _ = k
        em.write_char('🚀')
      }
      lines.push("## Section \{i + 1} " + em.to_string())
    } else {
      lines.push("## Section \{i + 1}")
    }
    lines.push("")
    let words : Array[String] = []
    let w_count = case_.section_word_counts[i].reinterpret_as_int()
    for k = 0; k < w_count; k = k + 1 {
      words.push(if case_.use_non_bmp { "🚀w\{k}" } else { "word\{k}" })
    }
    lines.push(words.join(" ") + ".")
    let c_count = case_.section_code_counts[i].reinterpret_as_int()
    if c_count > 0 {
      lines.push("")
      lines.push("```" + long_lang)
      let code_words : Array[String] = []
      for k = 0; k < c_count; k = k + 1 {
        code_words.push("tok\{k}")
      }
      lines.push(code_words.join(" "))
      lines.push("```")
    }
    if case_.section_diagrams[i] {
      lines.push("")
      lines.push("```mermaid")
      lines.push("graph TD")
      lines.push("  A --> B")
      lines.push("```")
    }
  }
  ReadOnlyArray::from_array(lines)
}

///|
test "law: document reading time satisfies exact weighted tenths formula, section additivity, and frontmatter invariance" {
  @expect.for_all(
    (case_ : ReadingDocCase) => {
      let plain_lines = build_doc_lines(case_, include_frontmatter=false)
      let fm_lines = build_doc_lines(case_, include_frontmatter=true)
      let plain_est = @ui.estimate_markdown(plain_lines)
      let fm_est = @ui.estimate_markdown(fm_lines)
      let mut sum_tenths = 0
      let mut sum_words = 0
      let mut sum_code = 0
      let mut sum_diags = 0
      for sec in plain_est.sections() {
        sum_tenths = sum_tenths + sec.duration().tenths()
        sum_words = sum_words + sec.words()
        sum_code = sum_code + sec.code_words()
        sum_diags = sum_diags + sec.diagrams()
      }
      let expected_tenths = plain_est.words() * 3 +
        plain_est.code_words() * 6 +
        plain_est.diagrams() * 150
      @expect.expect_all(s => {
        s
        .expect(plain_est.duration().tenths(), label="sum of section tenths")
        .to_equal(sum_tenths)
        s
        .expect(plain_est.duration().tenths(), label="weighted formula tenths")
        .to_equal(expected_tenths)
        s
        .expect(plain_est.words(), label="sum of prose words")
        .to_equal(sum_words)
        s
        .expect(plain_est.code_words(), label="sum of code words")
        .to_equal(sum_code)
        s
        .expect(plain_est.diagrams(), label="sum of diagrams")
        .to_equal(sum_diags)
        s
        .expect(fm_est.duration(), label="frontmatter duration invariance")
        .to_equal(plain_est.duration())
        s
        .expect(fm_est.words(), label="frontmatter word invariance")
        .to_equal(plain_est.words())
        s
        .expect(
          !plain_est.duration().document_label().has_prefix("0 "),
          label="never zero minutes label",
        )
        .to_be_true()
      })
    },
    count=120,
    max_size=25,
    max_shrinks=20,
    seed=2026120710UL,
  )
}

///|
test "law: reading and narration preferences and VoiceUri round-trip cleanly" {
  let valid_uri = try! @ui.VoiceUri("urn:voice:en-us")
  @expect.expect_all(s => {
    for mode in [@ui.SectionReadingTime::Hidden, Shown] {
      s
      .expect(
        @ui.SectionReadingTime::of_stored(mode.stored()),
        label="section reading time round-trip",
      )
      .to_equal(mode)
    }
    for mode in [@ui.VoiceNarration::Enabled, Disabled] {
      s
      .expect(
        @ui.VoiceNarration::of_stored(mode.stored()),
        label="voice narration round-trip",
      )
      .to_equal(mode)
    }
    let mut prev_factor = 0.0
    for rate in @ui.SpeechRate::all() {
      s
      .expect(
        @ui.SpeechRate::of_stored(rate.stored()),
        label="speech rate round-trip",
      )
      .to_equal(rate)
      s
      .expect(
        rate.factor() > prev_factor,
        label="speech rates strictly increasing",
      )
      .to_be_true()
      prev_factor = rate.factor()
    }
    s
    .expect(
      @ui.VoiceChoice::of_stored(@ui.VoiceChoice::SystemDefault.stored()),
      label="system default voice round-trip",
    )
    .to_equal(SystemDefault)
    s
    .expect(
      @ui.VoiceChoice::of_stored(
        @ui.VoiceChoice::NamedVoice(valid_uri).stored(),
      ),
      label="named voice round-trip",
    )
    .to_equal(NamedVoice(valid_uri))
    s
    .expect(
      @ui.VoiceChoice::of_stored("invalid\nuri"),
      label="control char falls back to SystemDefault",
    )
    .to_equal(SystemDefault)
  })
}

///|
test "law: speech script chunks stay within 240 UTF-16 units, non-empty, aligned with rendered sections, and free of frontmatter" {
  @expect.for_all(
    (case_ : ReadingDocCase) => {
      let lines = build_doc_lines(
        case_,
        include_frontmatter=case_.has_frontmatter,
      )
      let reading = @ui.analyze_markdown(
        doc_key="law:doc",
        doc_title="Generated Document",
        lines~,
        has_frontmatter=true,
      )
      let script = reading.script()
      let md_sections = reading.sections()
      @expect.expect_all(s => {
        s
        .expect(
          script.sections().length(),
          label="script and rendered section counts agree",
        )
        .to_equal(md_sections.length())
        s
        .expect(
          script
          .chunks()
          .iter()
          .all(c => !c.text().is_empty() && c.text().length() <= 240),
          label="chunks non-empty and <= 240 UTF-16 units",
        )
        .to_be_true()
        s
        .expect(
          script.chunks().iter().all(c => !c.text().contains("fm_secret_token")),
          label="frontmatter excluded from speech",
        )
        .to_be_true()
        s
        .expect(
          script
          .sections()
          .iter()
          .all(sec => {
            sec.first_chunk() >= 0 &&
            sec.first_chunk() + sec.chunk_count() <= script.chunks().length() &&
            (
              sec.chunk_count() == 0 ||
              script.first_chunk_of_section(sec.index()) ==
              Some(sec.first_chunk())
            )
          }),
          label="section chunk bounds and lookup",
        )
        .to_be_true()
      })
    },
    count=120,
    max_size=25,
    max_shrinks=20,
    seed=2026120711UL,
  )
}

///|
#derive(Debug)
priv struct VoiceFilterCase {
  voice_count : UInt32
  selected_index : UInt32?
  limit : UInt32
  all_langs : Bool
}

///|
impl @quickcheck.Arbitrary for VoiceFilterCase with fn arbitrary(size, state) {
  let (vc, sel, lim, all_langs) : (UInt32, UInt32?, UInt32, Bool) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let voice_count = vc % 40U + 1U
  {
    voice_count,
    selected_index: sel.map(i => i % voice_count),
    limit: lim % 15U + 1U,
    all_langs,
  }
}

///|
impl @shrink.Shrink for VoiceFilterCase with fn shrink(self) {
  if self.voice_count <= 1U {
    return Iter::empty()
  }
  let next_count = self.voice_count - 1U
  [
    {
      ..self,
      voice_count: next_count,
      selected_index: self.selected_index.map(i => i % next_count),
    },
  ].iter()
}

///|
test "law: voice filter enforces strict cap and always retains a matching selected voice" {
  let langs = ["en-US", "en-GB", "es-ES", "fr-FR", "de-DE"]
  let en_us = @ui.LanguageTag::of_raw("en-US")
  @expect.for_all(
    (case_ : VoiceFilterCase) => {
      let voices : Array[@ui.SpeechVoiceInfo] = []
      let n = case_.voice_count.reinterpret_as_int()
      for i = 0; i < n; i = i + 1 {
        let lang = langs[i % langs.length()]
        match
          @ui.SpeechVoiceInfo::of_raw(
            uri="voice-\{i}",
            name="Voice \{i}",
            lang~,
            is_default=i == 0,
          ) {
          Some(v) => voices.push(v)
          None => ()
        }
      }
      let selected : @ui.VoiceChoice = match case_.selected_index {
        Some(idx) =>
          NamedVoice(try! @ui.VoiceUri("voice-\{idx.reinterpret_as_int()}"))
        None => SystemDefault
      }
      let limit = case_.limit.reinterpret_as_int()
      let (visible, total) = @ui.filter_speech_voices(
        ReadOnlyArray::from_array(voices),
        browser_lang=en_us,
        lang_filter=if case_.all_langs {
          AllLanguages
        } else {
          PreferredLanguage
        },
        query="",
        selected~,
        limit~,
      )
      @expect.expect_all(s => {
        s
        .expect(visible.length() <= total, label="visible <= total")
        .to_be_true()
        s
        .expect(visible.length() <= limit, label="visible strictly <= limit")
        .to_be_true()
        match selected {
          NamedVoice(uri) =>
            s
            .expect(
              visible.iter().any(v => v.uri() == uri),
              label="selected voice retained",
            )
            .to_be_true()
          SystemDefault => ()
        }
      })
    },
    count=120,
    max_size=25,
    max_shrinks=20,
    seed=2026120712UL,
  )
}

///|
#derive(Debug)
priv struct VoiceCurationCase {
  base_count : UInt32
  variant_count : UInt32
  saved_variant : UInt32
}

///|
impl @quickcheck.Arbitrary for VoiceCurationCase with fn arbitrary(size, state) {
  let (b, v, sv) : (UInt32, UInt32, UInt32) = @quickcheck.Arbitrary::arbitrary(
    size, state,
  )
  let variant_count = v % 80U + 1U
  {
    base_count: b % 350U + 1U,
    variant_count,
    saved_variant: sv % variant_count,
  }
}

///|
impl @shrink.Shrink for VoiceCurationCase with fn shrink(self) {
  if self.base_count <= 1U {
    return Iter::empty()
  }
  [{ ..self, base_count: self.base_count / 2U, }].iter()
}

///|
test "law: curate_speech_voices deduplicates, preserves default across duplicates, and keeps saved and all base voices" {
  let en_us = @ui.LanguageTag::of_raw("en-US")
  @expect.for_all(
    (case_ : VoiceCurationCase) => {
      let raw : Array[@ui.SpeechVoiceInfo] = []
      let b_n = case_.base_count.reinterpret_as_int()
      for i = 0; i < b_n; i = i + 1 {
        match
          @ui.SpeechVoiceInfo::of_raw(
            uri="base-\{i}",
            name="Base \{i}",
            lang=if i % 2 == 0 { "fr-FR" } else { "en-GB" },
            is_default=false,
          ) {
          Some(v) => raw.push(v)
          None => ()
        }
      }
      // Later duplicate of last base voice carries is_default=true.
      match
        @ui.SpeechVoiceInfo::of_raw(
          uri="base-\{b_n - 1}",
          name="Base \{b_n - 1}",
          lang="fr-FR",
          is_default=true,
        ) {
        Some(v) => raw.push(v)
        None => ()
      }
      let v_n = case_.variant_count.reinterpret_as_int()
      for i = 0; i < v_n; i = i + 1 {
        match
          @ui.SpeechVoiceInfo::of_raw(
            uri="var-\{i}",
            name="English+m\{i}",
            lang="en-US",
            is_default=false,
          ) {
          Some(v) => raw.push(v)
          None => ()
        }
      }
      let saved_uri = try! @ui.VoiceUri(
        "var-\{case_.saved_variant.reinterpret_as_int()}",
      )
      let curated = @ui.curate_speech_voices(
        ReadOnlyArray::from_array(raw),
        browser_lang=en_us,
        saved=NamedVoice(saved_uri),
      )
      let seen : Map[String, Bool] = Map([])
      let mut unique = true
      for v in curated {
        if seen.contains(v.uri().as_str()) {
          unique = false
        }
        seen[v.uri().as_str()] = true
      }
      let mut all_bases_kept = true
      for i = 0; i < b_n; i = i + 1 {
        if !seen.contains("base-\{i}") {
          all_bases_kept = false
          break
        }
      }
      @expect.expect_all(s => {
        s.expect(unique, label="curated URIs unique").to_be_true()
        s.expect(all_bases_kept, label="all base voices kept").to_be_true()
        s
        .expect(seen.contains(saved_uri.as_str()), label="saved voice kept")
        .to_be_true()
        s
        .expect(curated[0].is_default(), label="default voice ranked first")
        .to_be_true()
      })
    },
    count=60,
    max_size=20,
    max_shrinks=10,
    seed=2026120713UL,
  )
}

///|
#derive(Debug)
priv enum NarrationOp {
  StartDoc
  StartSec(UInt32)
  Pause
  Resume
  Stop
  StepPrev
  StepNext
  EndCurrent
  EndStale
  FailCurrent
  FailStale
  CycleRate
  DisableVoice
  EnableVoice
  ReportUnavailable
  ReportAvailable
}

///|
impl @quickcheck.Arbitrary for NarrationOp with fn arbitrary(size, state) {
  let raw : UInt32 = @quickcheck.Arbitrary::arbitrary(size, state)
  match raw % 16U {
    0U => StartDoc
    1U => StartSec(raw / 16U % 3U)
    2U => Pause
    3U => Resume
    4U => Stop
    5U => StepPrev
    6U => StepNext
    7U => EndCurrent
    8U => EndStale
    9U => FailCurrent
    10U => FailStale
    11U => CycleRate
    12U => DisableVoice
    13U => EnableVoice
    14U => ReportUnavailable
    _ => ReportAvailable
  }
}

///|
impl @shrink.Shrink for NarrationOp with fn shrink(_self) {
  Iter::empty()
}

///|
test "law: narration state machine preserves session monotonicity, chunk bounds, stale isolation, and StopSpeech emission" {
  let script = @ui.build_speech_script(
    doc_key="law:narration",
    doc_title="Narration",
    lines=[
      "## Alpha", "", "First sentence. Second sentence.", "", "## Beta", "", "Third sentence.",
    ],
  )
  @expect.for_all(
    (ops : Array[NarrationOp]) => {
      let mut model = @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=@state.Shown,
        window=@state.Wide,
      )
      let mut monotonic = true
      let mut bounds_ok = true
      let mut stale_noop = true
      let mut stop_emitted_ok = true
      for op in ops {
        let prev_session = model.narration.next_session
        let was_active = model.narration.is_active()
        let (msg, is_stale, is_natural_end) : (@state.Msg, Bool, Bool) = match
          op {
          StartDoc =>
            (NarrationStartRequested(script, FromDocument), false, false)
          StartSec(sec) =>
            (
              NarrationStartRequested(
                script,
                FromSection(
                  @ui.SectionIndex::of_non_negative(sec.reinterpret_as_int()),
                ),
              ),
              false,
              false,
            )
          Pause => (NarrationPauseRequested, false, false)
          Resume => (NarrationResumeRequested, false, false)
          Stop => (NarrationStopRequested, false, false)
          StepPrev => (NarrationStepSection(Previous), false, false)
          StepNext => (NarrationStepSection(Next), false, false)
          EndCurrent =>
            if model.narration.playback.is_speaking() {
              match
                (
                  model.narration.playback.session_id(),
                  model.narration.playback.chunk_index(),
                  model.narration.playback.script(),
                ) {
                (Some(sid), Some(cidx), Some(s)) =>
                  (
                    SpeechChunkEnded(sid, cidx),
                    false,
                    cidx.as_int() + 1 >= s.chunks().length(),
                  )
                _ =>
                  (
                    SpeechChunkEnded(
                      model.narration.next_session.next(),
                      @ui.ChunkIndex::zero(),
                    ),
                    true,
                    false,
                  )
              }
            } else {
              (
                SpeechChunkEnded(
                  model.narration.next_session.next(),
                  @ui.ChunkIndex::zero(),
                ),
                true,
                false,
              )
            }
          EndStale =>
            (
              SpeechChunkEnded(
                model.narration.next_session.next(),
                @ui.ChunkIndex::zero(),
              ),
              true,
              false,
            )
          FailCurrent =>
            match
              (
                model.narration.playback.session_id(),
                model.narration.playback.chunk_index(),
              ) {
              (Some(sid), Some(cidx)) =>
                (
                  SpeechChunkFailed(
                    sid,
                    cidx,
                    @ui.SpeechFailure::of_code("synthesis-failed"),
                  ),
                  false,
                  false,
                )
              _ =>
                (
                  SpeechChunkFailed(
                    model.narration.next_session.next(),
                    @ui.ChunkIndex::zero(),
                    @ui.SpeechFailure::of_code("synthesis-failed"),
                  ),
                  true,
                  false,
                )
            }
          FailStale =>
            (
              SpeechChunkFailed(
                model.narration.next_session.next(),
                @ui.ChunkIndex::zero(),
                @ui.SpeechFailure::of_code("synthesis-failed"),
              ),
              true,
              false,
            )
          CycleRate =>
            (SpeechRateChosen(model.speech_rate.next()), false, false)
          DisableVoice =>
            (ActionChosen(ToggleVoiceNarration(Disabled)), false, false)
          EnableVoice =>
            (ActionChosen(ToggleVoiceNarration(Enabled)), false, false)
          ReportUnavailable =>
            (
              SpeechAvailabilityReported(
                Unavailable(@ui.SpeechFailure::Unsupported),
              ),
              false,
              false,
            )
          ReportAvailable =>
            (SpeechAvailabilityReported(Available([])), false, false)
        }
        let (next, effects) = @state.step(model, msg)
        if next.narration.next_session.as_int() < prev_session.as_int() {
          monotonic = false
        }
        if is_stale {
          if next != model || !effects.is_empty() {
            stale_noop = false
          }
        }
        if next.narration.playback.is_speaking() ||
          next.narration.playback.is_paused() {
          match
            (
              next.narration.playback.script(),
              next.narration.playback.chunk_index(),
            ) {
            (Some(s), Some(chunk_index)) =>
              if chunk_index.as_int() < 0 ||
                chunk_index.as_int() >= s.chunks().length() ||
                !next.voice_narration.is_enabled() ||
                next.narration.availability is Unavailable(_) {
                bounds_ok = false
              }
            _ => bounds_ok = false
          }
        } else if was_active && !is_natural_end && !effects.contains(StopSpeech) {
          stop_emitted_ok = false
        }
        model = next
      }
      @expect.expect_all(s => {
        s.expect(monotonic, label="next_session monotonic").to_be_true()
        s.expect(bounds_ok, label="active playback invariants").to_be_true()
        s.expect(stale_noop, label="stale callbacks no-op").to_be_true()
        s
        .expect(stop_emitted_ok, label="active -> Stopped emits StopSpeech")
        .to_be_true()
      })
    },
    count=120,
    max_size=25,
    max_shrinks=20,
    seed=2026120714UL,
  )
}
