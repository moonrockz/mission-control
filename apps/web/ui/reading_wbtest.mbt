///|
test "reading time sums sections in exact tenths and avoids early rounding drift" {
  let lines : ReadOnlyArray[String] = [
    "---", "# yaml comment inside frontmatter", "title: Sample", "status: stable",
    "---", "# Architecture", "", "## Overview", "", "One two three four five six seven eight nine ten.",
    "", "## Diagram", "", "```mermaid", "graph TD", "  A --> B", "```", "", "## Code",
    "", "```moonbit", "let a = 1", "let b = 2", "```",
  ]
  let est = estimate_markdown(lines)
  assert_eq(est.sections().length(), 3)
  let mut sum_tenths = 0
  for sec in est.sections() {
    sum_tenths = sum_tenths + sec.duration().tenths()
  }
  assert_eq(est.duration().tenths(), sum_tenths)
  assert_eq(
    est.duration().tenths(),
    est.words() * 3 + est.code_words() * 6 + est.diagrams() * 150,
  )
  // Frontmatter (including YAML comment) must not be counted; Overview heading (1) + 10 words = 11.
  assert_eq(est.sections()[0].words(), 11)
  assert_eq(est.sections()[1].diagrams(), 1)
  assert_true(est.sections()[1].duration().seconds() >= 15)
  assert_true(est.sections()[2].code_words() > 0)
  assert_eq(est.duration().document_label(), "< 1 min read")

  // 100 two-word sections = 200 prose words = 600 tenths = 60 seconds = 1 min read.
  let many : Array[String] = []
  for i = 0; i < 100; i = i + 1 {
    many.push("## S\{i}")
    many.push("word")
  }
  let many_est = estimate_markdown(ReadOnlyArray::from_array(many))
  assert_eq(many_est.words(), 200)
  assert_eq(many_est.duration().tenths(), 600)
  assert_eq(many_est.duration().seconds(), 60)
  assert_eq(many_est.duration().document_label(), "1 min read")
}

///|
test "ReadingDuration boundary formatting and overflow saturation" {
  assert_eq(ReadingDuration::of_seconds(-1).seconds(), 0)
  assert_eq(ReadingDuration::of_tenths(-5).tenths(), 0)
  assert_eq(ReadingDuration::of_seconds(0).document_label(), "< 1 min read")
  assert_eq(ReadingDuration::of_seconds(0).section_label(), "")
  assert_eq(ReadingDuration::of_seconds(1).document_label(), "< 1 min read")
  assert_eq(ReadingDuration::of_seconds(1).section_label(), "< 1 min")
  assert_eq(ReadingDuration::of_seconds(59).document_label(), "< 1 min read")
  assert_eq(ReadingDuration::of_seconds(59).section_label(), "< 1 min")
  assert_eq(ReadingDuration::of_seconds(60).document_label(), "1 min read")
  assert_eq(ReadingDuration::of_seconds(60).section_label(), "1 min")
  assert_eq(ReadingDuration::of_seconds(89).document_label(), "1 min read")
  assert_eq(ReadingDuration::of_seconds(90).document_label(), "2 min read")
  assert_eq(ReadingDuration::of_seconds(90).section_label(), "2 min")
  // Overflow-safe addition near Int32::max_value.
  let max_d = ReadingDuration::of_tenths(2147483647)
  assert_eq(max_d.add(ReadingDuration::of_tenths(10)).tenths(), 2147483647)
}

///|
test "VoiceUri, LanguageTag, and SpeechFailure smart constructors and error codes" {
  let empty_err = try {
    let _ = VoiceUri("")
    false
  } catch {
    Empty => true
    _ => false
  }
  assert_true(empty_err)
  let tab_err = try {
    let _ = VoiceUri("en\tus")
    false
  } catch {
    ContainsControlChar(_) => true
    _ => false
  }
  assert_true(tab_err)
  let valid = VoiceUri("  urn:en-us  ")
  assert_eq(valid.as_str(), "urn:en-us")
  assert_eq(VoiceChoice::of_stored(""), SystemDefault)
  assert_eq(VoiceChoice::of_stored("bad\nuri"), SystemDefault)

  // BCP-47 language tag validation.
  assert_eq(LanguageTag::of_raw("en_US").as_str(), "en-US")
  assert_eq(LanguageTag::of_raw("zh_Hans_CN").primary(), "zh")
  assert_true(LanguageTag::of_raw("123").is_empty())
  assert_true(LanguageTag::of_raw("en--US").is_empty())
  assert_true(LanguageTag::of_raw("bad tag!").is_empty())

  // Every SpeechFailure message includes its diagnostic code in parentheses.
  let codes = [
    "unsupported", "init-failed", "not-allowed", "synthesis-unavailable", "voice-unavailable",
    "audio-hardware", "audio-busy", "timeout", "start-failed", "synthesis-failed",
    "",
  ]
  for raw_code in codes {
    let f = SpeechFailure::of_code(raw_code)
    assert_true(f.message().contains("(\{f.code()})"))
  }
}

///|
test "frontmatter documents keep identical section indices across views, estimates, and speech" {
  let lines : ReadOnlyArray[String] = [
    "---", "# author metadata comment", "title: Sample Spec", "okf_version: 0.3",
    "---", "# Sample Spec", "", "## Why", "", "Alpha body.", "", "## What", "", "Beta body.",
  ]
  assert_eq(frontmatter_body_line(lines), 6)
  let reading = analyze_markdown(
    doc_key="doc:fm",
    doc_title="Sample Spec",
    lines~,
    has_frontmatter=true,
  )
  let sections = reading.sections()
  let script = reading.script()
  let est = reading.estimate()
  assert_eq(sections.length(), 2)
  assert_eq(script.sections().length(), 2)
  assert_eq(est.sections().length(), 2)
  assert_eq(sections[0].index().as_int(), 0)
  assert_eq(sections[0].title(), "Why")
  assert_eq(sections[1].index().as_int(), 1)
  assert_eq(sections[1].title(), "What")
  assert_eq(script.sections()[0].index(), sections[0].index())
  assert_eq(script.sections()[1].index(), sections[1].index())

  let struct_html = render_md_structured_sections(
    sections,
    "fm",
    show_section_times=Shown,
    narration=Ready(
      active_section=Some(SectionIndex::of_non_negative(1)),
      speakable_sections=script.speakable_sections(),
      on_read_section=_ => @cmd.none,
    ),
    section_estimates=est.sections(),
  ).render_to_string()
  assert_true(struct_html.contains("data-speech-section=\"0\""))
  assert_true(struct_html.contains("data-speech-section=\"1\""))
  assert_false(struct_html.contains("data-speech-section=\"2\""))
  assert_false(struct_html.contains("okf_version"))
  assert_true(struct_html.contains("aria-current=\"true\""))
  assert_true(struct_html.contains("Reading What aloud"))

  let preview_html = render_md_preview_reading(
    reading,
    "fm-prev",
    show_section_times=Shown,
    narration=Ready(
      active_section=Some(SectionIndex::of_non_negative(0)),
      speakable_sections=script.speakable_sections(),
      on_read_section=_ => @cmd.none,
    ),
  ).render_to_string()
  assert_true(preview_html.contains("data-speech-section=\"0\""))
  assert_true(preview_html.contains("data-speech-section=\"1\""))
  assert_false(preview_html.contains("okf_version"))
  assert_true(preview_html.contains("mc-md-h2-row speaking"))
  assert_true(preview_html.contains("Reading Why aloud"))
}

///|
test "leading horizontal rules and non-YAML prose between rules are preserved, and non-speakable cards hide play buttons" {
  let lines : ReadOnlyArray[String] = [
    "---", "Opening prose that is not YAML.", "Note: still prose.", "---", "## Kept",
    "", "Body that must remain.", "", "## Empty Heading", "## Next", "", "Second section.",
  ]
  let reading = analyze_markdown(
    doc_key="doc:hr",
    doc_title="Rule",
    lines~,
    has_frontmatter=true,
  )
  let titles = reading.sections().map(s => s.title())
  assert_true(titles.contains("Kept"))
  assert_true(titles.contains("Empty Heading"))
  assert_true(titles.contains("Next"))
  assert_true(
    reading
    .script()
    .chunks()
    .iter()
    .any(c => c.text().contains("Opening prose that is not YAML")),
  )
  assert_true(
    reading
    .script()
    .chunks()
    .iter()
    .any(c => c.text().contains("Body that must remain")),
  )

  // A leading `---` directly before `## First` creates a non-speakable Overview card
  // whose play button must not be rendered.
  let hr_only : ReadOnlyArray[String] = ["---", "## First", "", "Spoken body."]
  let hr_reading = analyze_markdown(
    doc_key="doc:hr-only",
    doc_title="HR",
    lines=hr_only,
    has_frontmatter=false,
  )
  assert_false(
    hr_reading.script().speakable_sections().contains(SectionIndex::zero()),
  )
  let html = render_md_structured_sections(
    hr_reading.sections(),
    "hr",
    narration=Ready(
      active_section=None,
      speakable_sections=hr_reading.script().speakable_sections(),
      on_read_section=_ => @cmd.none,
    ),
  ).render_to_string()
  assert_false(html.contains("Read Overview aloud"))
  assert_true(html.contains("Read First aloud"))
}

///|
test "speech script strips inline HTML, preserves prose after comments, handles parenthesized links, and enforces 240 UTF-16 unit limit" {
  let emoji_heading = StringBuilder()
  for i = 0; i < 130; i = i + 1 {
    let _ = i
    emoji_heading.write_char('🚀')
  }
  let huge_lang = StringBuilder()
  for i = 0; i < 250; i = i + 1 {
    let _ = i
    huge_lang.write_char('x')
  }
  let lines : ReadOnlyArray[String] = [
    "---",
    "okf_version: 0.3",
    "---",
    "# Title",
    "",
    "<!-- hidden author note --> Real prose stays.",
    "## <em>Purpose</em> with **bold**",
    "",
    "Read **[Mission Control](https://en.wikipedia.org/wiki/Mission_(control))** with <span class=\"note\">note</span> and __strong__ and ~~old~~ text<br>and [mail](mailto:ops@example.com).",
    "",
    "- [x] Finish design",
    "- [ ] Ship release",
    "",
    "~~~mermaid",
    "flowchart LR",
    "  A --> B",
    "~~~",
    "",
    "````" + huge_lang.to_string(),
    "fn main() {}",
    "```",
    "````",
    "",
    "## " + emoji_heading.to_string(),
    "",
    "Tail sentence.",
  ]
  let script = build_speech_script(
    doc_key="doc:sample",
    doc_title="Sample",
    lines~,
  )
  let texts = script.chunks().map(c => c.text())
  assert_true(texts.contains("Real prose stays."))
  assert_true(texts.contains("Purpose with bold"))
  assert_true(
    texts.contains(
      "Read Mission Control with note and strong and old text and mail.",
    ),
  )
  assert_true(texts.contains("Completed: Finish design"))
  assert_true(texts.contains("Open: Ship release"))
  assert_true(texts.contains("Mermaid diagram."))
  assert_true(texts.contains("Code block skipped."))
  assert_false(texts.iter().any(t => t.contains("okf_version")))
  assert_false(texts.iter().any(t => t.contains("hidden author note")))
  assert_false(texts.iter().any(t => t.contains("<em>")))
  assert_false(texts.iter().any(t => t.contains("<span")))
  assert_false(texts.iter().any(t => t.contains(")")))
  assert_false(texts.iter().any(t => t.contains("fn main")))
  // Every chunk stays strictly within 240 UTF-16 code units.
  assert_true(script.chunks().iter().all(c => c.text().length() <= 240))
}

///|
test "structured cards show section times and read buttons only when enabled and sanitize aria labels" {
  let lines : ReadOnlyArray[String] = [
    "## <em>Goals</em> and `code`", "", "Fast and calm reading.",
  ]
  let reading = analyze_markdown(doc_key="doc:goals", doc_title="Goals", lines~)
  let hidden_html = render_md_structured_sections(
    reading.sections(),
    "doc",
    show_section_times=Hidden,
    narration=Hidden,
  ).render_to_string()
  assert_false(hidden_html.contains("mc-section-time-badge"))
  assert_false(hidden_html.contains("mc-section-speak-btn"))

  let shown_html = render_md_structured_sections(
    reading.sections(),
    "doc",
    show_section_times=Shown,
    narration=Ready(
      active_section=Some(SectionIndex::zero()),
      speakable_sections=reading.script().speakable_sections(),
      on_read_section=_ => @cmd.none,
    ),
  ).render_to_string()
  assert_true(shown_html.contains("mc-section-time-badge"))
  assert_true(shown_html.contains("&lt; 1 min"))
  assert_true(shown_html.contains("mc-section-speak-btn"))
  assert_true(shown_html.contains("mc-struct-section speaking"))
  assert_true(
    shown_html.contains("aria-label=\"Reading Goals and code aloud\""),
  )
}

///|
test "reading_controls_bar uses fixed toggle label and shows coded unavailable notice only when enabled" {
  let est = estimate_markdown(["## Intro", "", "Hello world."])
  let unavail_html = reading_controls_bar(
    est,
    show_section_times=Shown,
    on_toggle_section_times=@cmd.none,
    voice_narration=Enabled,
    speech_availability=Unavailable(Unsupported),
    narration_status=Idle,
    narration_error=None,
    rate=Rate100,
    has_speakable_content=true,
    on_start=@cmd.none,
    on_pause=@cmd.none,
    on_resume=@cmd.none,
    on_stop=@cmd.none,
    on_prev_section=@cmd.none,
    on_next_section=@cmd.none,
    on_cycle_rate=@cmd.none,
  ).render_to_string()
  assert_true(unavail_html.contains("aria-pressed=\"true\""))
  assert_true(unavail_html.contains(">Section times<"))
  assert_true(unavail_html.contains("(unsupported)"))

  let disabled_html = reading_controls_bar(
    est,
    show_section_times=Hidden,
    on_toggle_section_times=@cmd.none,
    voice_narration=Disabled,
    speech_availability=Unavailable(Unsupported),
    narration_status=Idle,
    narration_error=Some(StartTimeout),
    rate=Rate100,
    has_speakable_content=true,
    on_start=@cmd.none,
    on_pause=@cmd.none,
    on_resume=@cmd.none,
    on_stop=@cmd.none,
    on_prev_section=@cmd.none,
    on_next_section=@cmd.none,
    on_cycle_rate=@cmd.none,
  ).render_to_string()
  assert_false(disabled_html.contains("Listen"))
  assert_false(disabled_html.contains("(unsupported)"))
  assert_false(disabled_html.contains("(timeout)"))
}

///|
test "curate_speech_voices preserves default across duplicate URIs and retains all base voices above 300 entries" {
  let raw : Array[SpeechVoiceInfo] = []
  for i = 0; i < 320; i = i + 1 {
    match
      SpeechVoiceInfo::of_raw(
        uri="base-\{i}",
        name="Base Voice \{i}",
        lang="fr-FR",
        is_default=false,
      ) {
      Some(v) => raw.push(v)
      None => ()
    }
  }
  // Later duplicate of base-319 carries is_default=true.
  match
    SpeechVoiceInfo::of_raw(
      uri="base-319",
      name="Base Voice 319",
      lang="fr-FR",
      is_default=true,
    ) {
    Some(v) => raw.push(v)
    None => ()
  }
  for i = 0; i < 80; i = i + 1 {
    match
      SpeechVoiceInfo::of_raw(
        uri="var-\{i}",
        name="English+m\{i}",
        lang="en-US",
        is_default=false,
      ) {
      Some(v) => raw.push(v)
      None => ()
    }
  }
  let saved_uri = try! VoiceUri("var-75")
  let curated = curate_speech_voices(
    ReadOnlyArray::from_array(raw),
    browser_lang=LanguageTag::of_raw("en-US"),
    saved=NamedVoice(saved_uri),
  )
  assert_true(curated.length() >= 321)
  assert_true(curated.iter().any(v => v.uri().as_str() == "base-0"))
  assert_true(curated.iter().any(v => v.uri() == saved_uri))
  assert_eq(curated[0].uri().as_str(), "base-319")
  assert_true(curated[0].is_default())
}

///|
test "filter_speech_voices enforces strict cap while retaining selected voice" {
  let voices : ReadOnlyArray[SpeechVoiceInfo] = ReadOnlyArray::from_array(
    [
      SpeechVoiceInfo::of_raw(
        uri="en-us",
        name="English (America)",
        lang="en-US",
        is_default=true,
      ),
      SpeechVoiceInfo::of_raw(
        uri="en-gb",
        name="English (Great Britain)",
        lang="en-GB",
        is_default=false,
      ),
      SpeechVoiceInfo::of_raw(
        uri="es-es",
        name="Spanish",
        lang="es-ES",
        is_default=false,
      ),
      SpeechVoiceInfo::of_raw(
        uri="fr-fr",
        name="French",
        lang="fr-FR",
        is_default=false,
      ),
    ].filter_map(x => x),
  )
  let en_us = LanguageTag::of_raw("en-US")
  let fr_uri = try! VoiceUri("fr-fr")
  let (capped, cap_total) = filter_speech_voices(
    voices,
    browser_lang=en_us,
    lang_filter=AllLanguages,
    query="",
    selected=NamedVoice(fr_uri),
    limit=2,
  )
  assert_eq(cap_total, 4)
  assert_eq(capped.length(), 2)
  assert_true(capped.iter().any(v => v.uri() == fr_uri))
}

///|
test "plain Markdown links with balanced parentheses keep full href and clean speech" {
  let lines : ReadOnlyArray[String] = [
    "Read [Mission Control](https://example.org/Mission_(control)) today.",
  ]
  let inlines = parse_md_inlines(lines[0])
  match inlines {
    [
      Plain("Read "),
      Link(
        label="Mission Control",
        href="https://example.org/Mission_(control)",
      ),
      Plain(" today."),
    ] => ()
    _ => fail("expected balanced-parenthesis link inline")
  }
  let reading = analyze_markdown(
    doc_key="doc:balanced-link",
    doc_title="Balanced Link",
    lines~,
  )
  let preview_html = render_md_preview_reading(reading, "balanced-link", on_copy=(
    _,
    _,
  ) => @cmd.none).render_to_string()
  assert_true(
    preview_html.contains("href=\"https://example.org/Mission_(control)\""),
  )
  let script = reading.script()
  assert_eq(script.chunks().length(), 1)
  assert_eq(script.chunks()[0].text(), "Read Mission Control today.")
}

///|
test "multiline inline HTML comments hide inner headings and keep trailing text" {
  let lines : ReadOnlyArray[String] = [
    "First <!-- hidden", "## Private heading", "--> Real prose", "Code keeps `<!--` literal.",
  ]
  let reading = analyze_markdown(
    doc_key="doc:multiline-comment",
    doc_title="Comment Test",
    lines~,
  )
  assert_eq(reading.sections().length(), 1)
  let joined = reading
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(joined.contains("First"))
  assert_true(joined.contains("Real prose"))
  assert_true(joined.contains("Code keeps"))
  assert_false(joined.contains("Private heading"))
  assert_false(joined.contains("hidden"))
  assert_false(joined.contains("-->"))
}

///|
test "closed_header_body_line matches OKF header split even on invalid YAML" {
  let invalid_yaml : ReadOnlyArray[String] = [
    "---", "title: [Invalid", "---", "## Heading",
  ]
  assert_eq(frontmatter_body_line(invalid_yaml), 1)
  assert_eq(closed_header_body_line(invalid_yaml), 4)
  let no_close : ReadOnlyArray[String] = ["---", "## Heading"]
  assert_eq(closed_header_body_line(no_close), 1)
}

///|
test "LanguageTag enforces RFC 5646 langtag, grandfathered, and privateuse grammar" {
  for
    valid in [
      "en", "en-US", "zh-Hans-CN", "es-419", "sl-rozaj-biske", "de-CH-1996", "en-u-ca-gregory",
      "en-US-x-twain", "x-example", "x-a-b", "i-klingon", "en-GB-oed", "zh-min-nan",
    ] {
    assert_eq(LanguageTag::of_raw(valid).as_str(), valid)
  }
  for
    invalid in [
      "", "en-a", "en-a-x-foo", "x", "en--US", "123", "en-u-a", "en-u-ca-u-tz", "de-DE-1901-1901",
    ] {
    assert_true(LanguageTag::of_raw(invalid).is_empty())
  }
}

///|
test "HTML comment scanner handles multi-backtick spans, unmatched backticks, inline code, and table comments" {
  // 1. Multi-backtick inline code `before ``<!--`` after` keeps all prose intact.
  let multi = analyze_markdown(doc_key="doc:multi-tick", doc_title="Multi", lines=[
    "before ``<!--`` after",
  ])
  let multi_html = render_md_preview_reading(multi, "multi-tick", on_copy=(_, _) => {
    @cmd.none
  }).render_to_string()
  assert_true(multi_html.contains("after"))
  let multi_speech = multi.script().chunks()[0].text()
  assert_eq(multi_speech, "before <!-- after")

  // 2. Single-backtick `<!--` preserves trailing words in speech.
  let single = analyze_markdown(doc_key="doc:single-tick", doc_title="Single", lines=[
    "Code keeps `<!--` literal words.",
  ])
  assert_eq(
    single.script().chunks()[0].text(),
    "Code keeps <!-- literal words.",
  )

  // 3. Unmatched backtick before real comment does not leak hidden heading.
  let unmatched = analyze_markdown(
    doc_key="doc:unmatched-tick",
    doc_title="Unmatched",
    lines=["unmatched ` before <!-- hidden", "## Hidden", "--> visible tail"],
  )
  assert_eq(unmatched.sections().length(), 1)
  let unmatched_speech = unmatched
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_false(unmatched_speech.contains("Hidden"))
  assert_true(unmatched_speech.contains("visible tail"))

  // 4. Inline comment inside a table row keeps that row and following rows inside the table.
  let tbl = analyze_markdown(doc_key="doc:table-comment", doc_title="Table", lines=[
    "| A | B |", "| --- | --- |", "| 1 | <!-- note --> 2 |", "| 3 | 4 |",
  ])
  let tbl_blocks = parse_md_blocks([
    "| A | B |", "| --- | --- |", "| 1 | <!-- note --> 2 |", "| 3 | 4 |",
  ])
  assert_eq(tbl_blocks.length(), 1)
  match tbl_blocks[0].block {
    Table(rows~, ..) => assert_eq(rows.length(), 2)
    _ => fail("expected single Table block with 2 rows")
  }
  assert_true(tbl.script().chunks().length() >= 1)
}

///|
test "inline link scanner stays linear on many unmatched brackets" {
  let buf = StringBuilder()
  for _i = 0; _i < 40000; _i = _i + 1 {
    buf.write_char('[')
  }
  let line = buf.to_string()
  let inlines = parse_md_inlines(line)
  assert_eq(inlines.length(), 1)
  let stripped = strip_residual_markdown_markers_protected(
    line.to_array(),
    Array::make(line.length(), false),
  )
  assert_eq(stripped.length(), 40000)

  // Repeated `[x](` and `<a ` with a trailing unmatched quote also stay O(N).
  let link_buf = StringBuilder()
  let html_buf = StringBuilder()
  for _i = 0; _i < 8000; _i = _i + 1 {
    link_buf.write_string("[x](")
    html_buf.write_string("<a ")
  }
  html_buf.write_char('"')
  let repeated_links = link_buf.to_string()
  assert_eq(parse_md_inlines(repeated_links).length(), 1)
  assert_eq(
    strip_residual_markdown_markers_protected(
      repeated_links.to_array(),
      Array::make(repeated_links.length(), false),
    ).length(),
    repeated_links.length(),
  )
  assert_eq(strip_inline_html(html_buf.to_string()).length(), 8000 * 3 + 1)
}

///|
test "multiline code spans, HTML tag attributes, long RFC 5646 tags, checked ChunkIndex, and section counters" {
  // 1. Multiline inline code span protects `<!--` across consecutive lines.
  let multi_code = analyze_markdown(
    doc_key="doc:multi-code",
    doc_title="MultiCode",
    lines=["Before `literal", "marker <!--` after", "", "Next paragraph."],
  )
  let mc_speech = multi_code
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(mc_speech.contains("after"))
  assert_true(mc_speech.contains("Next paragraph."))

  // 2. HTML tags are tokenized before Markdown emphasis and protect `<!--` in attributes.
  let attr_emphasis = analyze_markdown(
    doc_key="doc:html-attr",
    doc_title="HtmlAttr",
    lines=[
      "<span title=\"**note**\">visible</span> and <span title=\"<!--\">tail</span>",
    ],
  )
  assert_eq(attr_emphasis.script().chunks()[0].text(), "visible and tail")

  // 3. Long well-formed RFC 5646 tag (>64 chars) is accepted.
  let long_tag = "en-x-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh-abcdefgh"
  assert_eq(LanguageTag::of_raw(long_tag).as_str(), long_tag)

  // 4. Checked ChunkIndex advancement prevents Int32 overflow, and CompletionTimeout has distinct copy.
  assert_eq(ChunkIndex::of_int(2147483647).bind(c => c.next()), None)
  let ct = SpeechFailure::of_code("completion-timeout")
  assert_eq(ct, CompletionTimeout)
  assert_true(ct.message().contains("(completion-timeout)"))
  assert_false(ct.message().contains("did not start"))

  // 5. Checklist counter ignores fenced sample tasks; requirement counter splits repeated headings.
  let tasks_reading = analyze_markdown(doc_key="doc:tasks", doc_title="Tasks", lines=[
    "## Setup", "```markdown", "- [ ] sample inside fence", "```", "- [x] 1.1 Real setup",
    "", "## Verify", "- [ ] 2.1 Real verify",
  ])
  assert_eq(tasks_reading.sections().length(), 2)
  assert_eq(tasks_reading.sections()[0].checklist_item_count(), 1)
  assert_eq(tasks_reading.sections()[1].checklist_item_count(), 1)

  let dup_reqs = analyze_markdown(doc_key="doc:dup-reqs", doc_title="DupReqs", lines=[
    "## ADDED Requirements", "### Requirement: Alpha", "Shall A.", "", "## ADDED Requirements",
    "### Requirement: Beta", "Shall B.",
  ])
  assert_eq(dup_reqs.sections().length(), 2)
  assert_eq(dup_reqs.sections()[0].requirement_count(), 1)
  assert_eq(dup_reqs.sections()[1].requirement_count(), 1)
}

///|
test "bounded HTML pre-pass, unsafe link scheme O(N), emphasis wrapping HTML attrs, inline code checklists, and LanguageTag smart constructor" {
  // 1. Repeated `<a ` across a blank line before `>` stays strictly linear.
  let cross_block_buf = StringBuilder()
  for _i = 0; _i < 400; _i = _i + 1 {
    cross_block_buf.write_string("<a ")
  }
  let cross_block_reading = analyze_markdown(
    doc_key="doc:cross-block-html",
    doc_title="CrossBlock",
    lines=[cross_block_buf.to_string(), "", ">", "", "After block."],
  )
  assert_true(
    cross_block_reading
    .script()
    .chunks()
    .iter()
    .any(c => c.text().contains("After block.")),
  )

  // 2. Repeated `[` before an unsafe scheme destination stays strictly linear.
  let unsafe_link_buf = StringBuilder()
  for _i = 0; _i < 2000; _i = _i + 1 {
    unsafe_link_buf.write_char('[')
  }
  unsafe_link_buf.write_string("x](ftp:")
  for _i = 0; _i < 2000; _i = _i + 1 {
    unsafe_link_buf.write_char('y')
  }
  unsafe_link_buf.write_char(')')
  assert_eq(parse_md_inlines(unsafe_link_buf.to_string()).length(), 1)

  // 3. Emphasis wrapping an HTML tag whose attribute contains `**` or `*` narrates cleanly.
  let wrapped_bold = analyze_markdown(
    doc_key="doc:wrapped-bold",
    doc_title="WrappedBold",
    lines=["**<span title=\"**note**\">visible</span>**"],
  )
  assert_eq(wrapped_bold.script().chunks()[0].text(), "visible")

  let wrapped_em = analyze_markdown(
    doc_key="doc:wrapped-em",
    doc_title="WrappedEm",
    lines=["*<span title=\"*note*\">italic</span>*"],
  )
  assert_eq(wrapped_em.script().chunks()[0].text(), "italic")

  // 4. Unclosed quote in one block cannot bleed across a blank line to expose `<!--` in the next block's attribute.
  let unclosed_attr = analyze_markdown(
    doc_key="doc:unclosed-attr",
    doc_title="UnclosedAttr",
    lines=[
      "<a title=\"unfinished", "", "<span title=\"<!--\">visible</span>", "", "Tail prose.",
    ],
  )
  let ua_text = unclosed_attr
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(ua_text.contains("visible"))
  assert_true(ua_text.contains("Tail prose."))

  // 5. Backtick-quoted `[x]` bullet is not counted as a real checklist item.
  let inline_code_bullet = analyze_markdown(
    doc_key="doc:code-bullet",
    doc_title="CodeBullet",
    lines=["## Notes", "- `[x]` sample code bullet", "- [x] 1.1 Real task"],
  )
  assert_eq(inline_code_bullet.sections()[0].checklist_item_count(), 1)

  // 6. LanguageTag smart constructor raises typed LanguageTagError variants.
  let parse_tag = (raw : String) => {
    Ok(LanguageTag::LanguageTag(raw)) catch {
      err => Err(err)
    }
  }
  assert_eq(parse_tag("en-US"), Ok(LanguageTag::of_raw("en-US")))
  assert_true(parse_tag("   ") is Err(EmptyTag))
  assert_true(parse_tag("123-bad") is Err(InvalidSyntax(_)))
  assert_true(parse_tag("en-scotland-scotland") is Err(DuplicateVariant(_)))
  assert_true(
    parse_tag("en-u-ca-gregory-u-nu-latn")
    is Err(DuplicateExtensionSingleton(_)),
  )
}

///|
test "table ends before pipe-containing headings and narration strips delimiters spanning nested inline nodes" {
  // 1. A table followed immediately by `### Requirement: A | B` (no blank line)
  // must stop at the heading so `requirement_count()` counts it in that section.
  let table_req = analyze_markdown(
    doc_key="doc:table-req",
    doc_title="TableReq",
    lines=[
      "## ADDED Requirements", "| Col | Val |", "| --- | --- |", "| k | v |", "### Requirement: A | B",
      "The system SHALL handle A | B.", "", "## Requirements", "### Requirement: C",
      "The system SHALL handle C.",
    ],
  )
  assert_eq(table_req.sections().length(), 2)
  assert_eq(table_req.sections()[0].requirement_count(), 1)
  assert_eq(table_req.sections()[1].requirement_count(), 1)

  // 2. Narration pairs `__` and `~~` delimiters across nested links/code while
  // keeping inline-code contents verbatim.
  let nested = analyze_markdown(
    doc_key="doc:nested-delims",
    doc_title="NestedDelims",
    lines=[
      "__Read [the guide](https://example.com)__", "", "~~Removed [the guide](https://example.com)~~",
      "", "__Use `__init__` and ~~old~~ [guide](https://example.com)__",
    ],
  )
  let chunks = nested.script().chunks().iter().map(c => c.text()).collect()
  assert_eq(chunks[0], "Read the guide")
  assert_eq(chunks[1], "Removed the guide")
  assert_eq(chunks[2], "Use __init__ and old guide")

  // 3. Links containing inline code brackets/parens and emphasis wrapping links
  // whose URLs contain `*` or `**` preserve code verbatim and strip markers.
  let code_and_url_emph = analyze_markdown(
    doc_key="doc:code-link-url-emph",
    doc_title="CodeLinkUrlEmph",
    lines=[
      "See [the `array[i](x)` example](https://example.com).", "", "*[the guide](https://example.com/a*b)*",
      "", "**[the guide](https://example.com/a**b)**", "", "*[the guide](ftp://example.com/a*b)*",
      "", "See *[the `array[i](x)` example](https://example.com/a*b)*.",
    ],
  )
  let c2 = code_and_url_emph
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
  assert_eq(c2[0], "See the array[i](x) example.")
  assert_eq(c2[1], "the guide")
  assert_eq(c2[2], "the guide")
  assert_eq(c2[3], "the guide")
  assert_eq(c2[4], "See the array[i](x) example.")

  // 4. Rejected link destination cannot open emphasis for a following `*...*`,
  // and deeply nested rejected destinations stay strictly O(N).
  let rejected_dest_open = analyze_markdown(
    doc_key="doc:rejected-dest-open",
    doc_title="RejectedDestOpen",
    lines=["See [the guide](ftp://example.com/a*b) (*more*)."],
  )
  assert_eq(
    rejected_dest_open.script().chunks()[0].text(),
    "See the guide (more).",
  )

  let nested_ftp = StringBuilder()
  for _i = 0; _i < 4000; _i = _i + 1 {
    nested_ftp.write_string("[a](ftp:")
  }
  nested_ftp.write_char('x')
  for _i = 0; _i < 4000; _i = _i + 1 {
    nested_ftp.write_char(')')
  }
  assert_eq(parse_md_inlines(nested_ftp.to_string()).length(), 1)

  // 5. A checklist line containing `|` followed by `| --- | --- |` stays a
  // checklist task instead of being swallowed as a table header.
  let pipe_task = analyze_markdown(
    doc_key="doc:pipe-task",
    doc_title="PipeTask",
    lines=[
      "## 1. First", "- [ ] Update A | B", "| --- | --- |", "", "## 2. Second", "- [ ] Next task",
    ],
  )
  assert_eq(pipe_task.sections().length(), 2)
  assert_eq(pipe_task.sections()[0].checklist_item_count(), 1)
  assert_eq(
    pipe_task.sections()[0].checklist_tasks()[0].label(),
    "Update A | B",
  )
  assert_eq(pipe_task.sections()[1].checklist_item_count(), 1)
  assert_eq(pipe_task.sections()[1].checklist_tasks()[0].label(), "Next task")

  // 6. Fenced code inside a blockquote is parsed as a code block (counted as
  // code words and given a code cue instead of being read aloud as prose).
  let quoted_fence = analyze_markdown(
    doc_key="doc:quoted-fence",
    doc_title="QuotedFence",
    lines=["> ```sh", "> echo hello", "> ```"],
  )
  assert_eq(quoted_fence.estimate().code_words(), 2)
  assert_eq(quoted_fence.estimate().words(), 0)
  let qf_speech = quoted_fence
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_false(qf_speech.contains("echo hello"))
  assert_eq(qf_speech, "sh code block skipped.")

  // 7. Escaped pipes in table cells keep columns aligned in narration.
  let escaped_pipe_table = analyze_markdown(
    doc_key="doc:escaped-pipe-table",
    doc_title="EscapedPipeTable",
    lines=["| Key | Value |", "| --- | --- |", "| A \\| B | C |"],
  )
  assert_eq(
    escaped_pipe_table.script().chunks()[0].text(),
    "Key: A | B, Value: C.",
  )

  // 8. Single-underscore emphasis and image syntax strip cleanly in narration
  // while preserving snake_case identifiers verbatim.
  let emph_and_img = analyze_markdown(
    doc_key="doc:emph-and-img",
    doc_title="EmphAndImg",
    lines=[
      "Read _this guide_.", "", "See ![diagram](diagram.png).", "", "Use snake_case_identifier and _foo_bar_.",
    ],
  )
  let ei = emph_and_img.script().chunks().iter().map(c => c.text()).collect()
  assert_eq(ei[0], "Read this guide.")
  assert_eq(ei[1], "See diagram.")
  assert_eq(ei[2], "Use snake_case_identifier and foo_bar.")

  // 9. Quoted fences protect `<!--` from swallowing following prose and handle
  // nested `> >` blockquotes; double-backslash pipes split table columns;
  // Unicode intraword underscores and balanced image brackets stay intact.
  let quoted_comment_fence = analyze_markdown(
    doc_key="doc:quoted-comment-fence",
    doc_title="QuotedCommentFence",
    lines=["> ~~~html", "> <!--", "> ~~~", "After code."],
  )
  let qcf = quoted_comment_fence
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(qcf.contains("html code block skipped."))
  assert_true(qcf.contains("After code."))

  let nested_quoted_fence = analyze_markdown(
    doc_key="doc:nested-quoted-fence",
    doc_title="NestedQuotedFence",
    lines=["> > ```sh", "> > echo hello", "> > ```"],
  )
  assert_eq(nested_quoted_fence.estimate().code_words(), 2)
  assert_eq(
    nested_quoted_fence.script().chunks()[0].text(),
    "sh code block skipped.",
  )

  let double_bs_table = analyze_markdown(
    doc_key="doc:double-bs-table",
    doc_title="DoubleBsTable",
    lines=["| Key | Value |", "| --- | --- |", "| A \\\\| B |"],
  )
  assert_eq(double_bs_table.script().chunks()[0].text(), "Key: A \\, Value: B.")

  let unicode_and_nested_img = analyze_markdown(
    doc_key="doc:unicode-and-img",
    doc_title="UnicodeAndImg",
    lines=["価格_税込_円", "", "See ![diagram [v2]](diagram.png)."],
  )
  let ui_chunks = unicode_and_nested_img
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
  assert_eq(ui_chunks[0], "価格_税込_円")
  assert_eq(ui_chunks[1], "See diagram [v2].")

  // 10. Normalized fence opener protects literal `<!--` inside its body,
  // quoted fence preserves `  >>log`, deeply nested image labels resolve in
  // linear O(N) time, and Unicode guillemets bound `_emphasis_`.
  let norm_fence_comment = analyze_markdown(
    doc_key="doc:norm-fence-comment",
    doc_title="NormFenceComment",
    lines=[
      "## ADDED Requirements", "```markdown <!-- ` -->", "<!--", "### Requirement: Example",
      "```", "### Requirement: Actual", "The system SHALL keep Actual.",
    ],
  )
  assert_eq(norm_fence_comment.sections()[0].requirement_titles(), ["Actual"])

  let redirect_blocks = parse_md_blocks(["> ```sh", ">   >>log", "> ```"])
  assert_eq(redirect_blocks.length(), 1)
  match redirect_blocks[0].block {
    CodeBlock(lang~, code~) => {
      assert_eq(lang, "sh")
      assert_eq(code, "  >>log")
    }
    _ => fail("expected CodeBlock preserving >>log")
  }

  let nested_img_buf = StringBuilder()
  for _i = 0; _i < 1000; _i = _i + 1 {
    nested_img_buf.write_string("![")
  }
  nested_img_buf.write_char('x')
  for _i = 0; _i < 1000; _i = _i + 1 {
    nested_img_buf.write_string("](a)")
  }
  let nested_img_reading = analyze_markdown(
    doc_key="doc:nested-img-linear",
    doc_title="NestedImgLinear",
    lines=[nested_img_buf.to_string()],
  )
  assert_eq(nested_img_reading.script().chunks()[0].text(), "x")

  let guillemet_emph = analyze_markdown(
    doc_key="doc:guillemet-emph",
    doc_title="GuillemetEmph",
    lines=["«_this guide_» and “_quoted_”"],
  )
  assert_eq(
    guillemet_emph.script().chunks()[0].text(),
    "«this guide» and “quoted”",
  )

  // 11. Preceding unmatched backtick before comment-normalized fence opener,
  // Katakana middle dot (`・`) & CJK Extension B (`𠀀_𠀁_𠀂`) underscore bounds,
  // whitespace-only lines preserved inside fenced code blocks, and O(1)
  // speakable_set lookup.
  let pre_tick_norm = analyze_markdown(
    doc_key="doc:pre-tick-norm",
    doc_title="PreTickNorm",
    lines=[
      "## ADDED Requirements", "Preceding inline ` code", "```markdown <!-- ` -->",
      "inline ```code``` inside", "<!--", "### Requirement: Example", "```", "### Requirement: Actual",
      "The system SHALL keep Actual.",
    ],
  )
  assert_eq(pre_tick_norm.sections()[0].requirement_titles(), ["Actual"])

  let unicode_bounds = analyze_markdown(
    doc_key="doc:unicode-bounds",
    doc_title="UnicodeBounds",
    lines=["・_guide_・", "", "𠀀_𠀁_𠀂", "", "⳹_guide_⳹"],
  )
  assert_eq(unicode_bounds.script().chunks()[0].text(), "・guide・")
  assert_eq(unicode_bounds.script().chunks()[1].text(), "𠀀_𠀁_𠀂")
  assert_eq(unicode_bounds.script().chunks()[2].text(), "⳹guide⳹")

  // 12. Unicode whitespace (NBSP U+00A0, ideographic space U+3000) separates
  // words accurately for reading-time estimation.
  let nbsp_words = StringBuilder()
  let ideo_words = StringBuilder()
  for k = 0; k < 400; k = k + 1 {
    if k > 0 {
      nbsp_words.write_char('\u{00a0}')
      ideo_words.write_char('\u{3000}')
    }
    nbsp_words.write_string("word")
    ideo_words.write_string("word")
  }
  let nbsp_est = estimate_markdown([nbsp_words.to_string()])
  let ideo_est = estimate_markdown([ideo_words.to_string()])
  assert_eq(nbsp_est.words(), 400)
  assert_eq(nbsp_est.duration().document_label(), "2 min read")
  assert_eq(ideo_est.words(), 400)
  assert_eq(ideo_est.duration().document_label(), "2 min read")

  let ws_fence_blocks = parse_md_blocks(["```", "top", "   ", "bottom", "```"])
  assert_eq(ws_fence_blocks.length(), 1)
  match ws_fence_blocks[0].block {
    CodeBlock(code~, ..) => assert_eq(code, "top\n   \nbottom")
    _ => fail("expected CodeBlock preserving whitespace-only line")
  }

  let speakable_narration : SectionNarration = Ready(
    active_section=None,
    speakable_sections=pre_tick_norm.script().speakable_sections(),
    on_read_section=_ => @cmd.none,
  )
  let sset = speakable_narration.speakable_set()
  assert_true(sset.contains(0))
  assert_false(sset.contains(99))

  // 13. A literal `<!--` inside a four-space indented code block does not hide
  // subsequent sections, requirements, or narration, and parses as a CodeBlock.
  let indented_comment = analyze_markdown(
    doc_key="doc:indented-comment",
    doc_title="IndentedComment",
    lines=[
      "## ADDED Requirements", "", "    <!-- literal comment opener", "    ### Requirement: Example",
      "", "### Requirement: Actual", "The system SHALL keep Actual.", "", "## Next Section",
      "Visible prose stays spoken.",
    ],
  )
  assert_eq(indented_comment.sections().length(), 2)
  assert_eq(indented_comment.sections()[0].requirement_titles(), ["Actual"])
  assert_eq(indented_comment.sections()[1].title(), "Next Section")
  let ind_spoken = indented_comment
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(ind_spoken.contains("Next Section"))
  assert_true(ind_spoken.contains("Visible prose stays spoken."))
  assert_false(ind_spoken.contains("Requirement: Example"))

  // 14. Quoted indented code after a paragraph (`>     <!-- literal`),
  // top-level indented code containing literal `>` (`    > <!-- literal`),
  // and four-space nested checklist subtasks after a blank line preserve
  // subsequent sections, checklist items, and spoken narration.
  let quote_after_para = analyze_markdown(
    doc_key="doc:quote-after-para",
    doc_title="QuoteAfterPara",
    lines=[
      "## Intro", "", "Prose line", ">     <!-- literal", "", "## Next", "Visible after quote.",
    ],
  )
  assert_eq(quote_after_para.sections().length(), 2)
  assert_eq(quote_after_para.sections()[1].title(), "Next")
  let qap_spoken = quote_after_para
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(qap_spoken.contains("Visible after quote."))

  let indented_literal_gt = analyze_markdown(
    doc_key="doc:indented-literal-gt",
    doc_title="IndentedLiteralGt",
    lines=[
      "## Intro", "", "    > <!-- literal", "", "## Next", "Visible after gt.",
    ],
  )
  assert_eq(indented_literal_gt.sections().length(), 2)
  assert_eq(indented_literal_gt.sections()[1].title(), "Next")
  let ilg_spoken = indented_literal_gt
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(ilg_spoken.contains("Visible after gt."))

  let loose_nested_tasks = analyze_markdown(
    doc_key="doc:loose-nested-tasks",
    doc_title="LooseNestedTasks",
    lines=[
      "## 1. Tasks", "", "- [x] 1.1 First done", "- [x] 1.2 Second done", "", "    - [ ] 1.2.1 Nested open subtask",
    ],
  )
  assert_eq(loose_nested_tasks.sections().length(), 1)
  assert_eq(loose_nested_tasks.sections()[0].checklist_item_count(), 3)
  let lnt_spoken = loose_nested_tasks
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(lnt_spoken.contains("1.2.1 Nested open subtask"))
  assert_false(lnt_spoken.contains("Code block skipped."))

  // 15. Container-stack regressions: quote inside list item with indented
  // `<!--`, unclosed HTML comment ending when its quote closes, 4-space ```
  // inside a fence not closing it early, and unclosed fence inside a list item
  // closing when the sibling task begins.
  let list_quote_indented = analyze_markdown(
    doc_key="doc:list-quote-indented",
    doc_title="ListQuoteIndented",
    lines=[
      "## Tasks", "", "- [x] 1.1 Done", "", "    >     <!-- literal", "", "- [ ] 1.2 Open",
      "", "## After", "Visible after list quote.",
    ],
  )
  assert_eq(list_quote_indented.sections().length(), 2)
  assert_eq(list_quote_indented.sections()[0].checklist_item_count(), 2)
  assert_eq(list_quote_indented.sections()[1].title(), "After")

  let quote_unclosed_comment = analyze_markdown(
    doc_key="doc:quote-unclosed-comment",
    doc_title="QuoteUnclosedComment",
    lines=[
      "## Intro", "", "> <!-- unclosed comment", "", "## Next", "Visible after quote comment.",
    ],
  )
  assert_eq(quote_unclosed_comment.sections().length(), 2)
  assert_eq(quote_unclosed_comment.sections()[1].title(), "Next")
  let quc_spoken = quote_unclosed_comment
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_true(quc_spoken.contains("Visible after quote comment."))

  let fence_4space_and_list = analyze_markdown(
    doc_key="doc:fence-4space",
    doc_title="Fence4Space",
    lines=[
      "## Code", "", "```", "first line", "    ```", "literal code line", "```",
      "", "- [x] 1.1 Done", "", "  ```md", "  unclosed inside list", "- [ ] 1.2 Sibling open",
      "", "## Tail", "Visible tail.",
    ],
  )
  assert_eq(fence_4space_and_list.sections().length(), 2)
  assert_eq(fence_4space_and_list.sections()[0].checklist_item_count(), 2)
  assert_eq(fence_4space_and_list.sections()[1].title(), "Tail")
  let f4_spoken = fence_4space_and_list
    .script()
    .chunks()
    .iter()
    .map(c => c.text())
    .collect()
    .join(" ")
  assert_false(f4_spoken.contains("literal code line"))
  assert_true(f4_spoken.contains("1.2 Sibling open"))
  assert_true(f4_spoken.contains("Visible tail."))
}
