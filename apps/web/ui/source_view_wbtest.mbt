///|
fn range_of(start : Int32, end : Int32) -> @text.TextRange {
  @text.TextRange(start~, end~) catch {
    _ => abort("test range must be valid")
  }
}

///|
fn view_html(
  text : @text.DocumentText,
  lang~ : CodeLanguage = Markdown,
  marks~ : ReadOnlyArray[SourceMark] = [],
  selection? : @text.TextRange,
  on_add_comment? : (@text.TextRange) -> @cmd.Cmd,
  composer? : (@text.TextRange, @html.Html),
) -> String {
  source_view(
    text,
    lang~,
    label="Source",
    copy_id="mc-copy-test",
    word_wrap=NoWrap,
    on_toggle_wrap=@cmd.none,
    root_id="mc-source-test",
    marks~,
    selection?,
    on_add_comment?,
    composer?,
  ).render_to_string()
}

///|
fn count_of(haystack : String, needle : String) -> Int32 {
  let mut count = 0
  let mut rest = haystack[:]
  while rest.find(needle) is Some(at) {
    count += 1
    rest = rest[at + needle.length():]
  }
  count
}

///|
/// "ab\n🚀cd\nef": code points a0 b1 \n2 🚀3 c4 d5 \n6 e7 f8, and the
/// rocket is two UTF-16 code units.
let rocket_text : @text.DocumentText = @text.document_text("ab\n🚀cd\nef")

///|
test "source_selection_range converts UTF-16 columns after a non-BMP character to code points" {
  let cd = SourceSelectionPoints::of_columns(
    start_line=1,
    start_column=2,
    end_line=1,
    end_column=4,
  )
  assert_eq(source_selection_range(rocket_text, cd), Some(range_of(4, 6)))
  let across = SourceSelectionPoints::of_columns(
    start_line=0,
    start_column=1,
    end_line=2,
    end_column=1,
  )
  assert_eq(source_selection_range(rocket_text, across), Some(range_of(1, 8)))
}

///|
test "source_selection_range orders reversed points and refuses empty, split, or outside points" {
  let reversed = SourceSelectionPoints::of_columns(
    start_line=1,
    start_column=4,
    end_line=1,
    end_column=0,
  )
  assert_eq(source_selection_range(rocket_text, reversed), Some(range_of(3, 6)))
  let empty = SourceSelectionPoints::of_columns(
    start_line=1,
    start_column=2,
    end_line=1,
    end_column=2,
  )
  assert_eq(source_selection_range(rocket_text, empty), None)
  let inside_pair = SourceSelectionPoints::of_columns(
    start_line=1,
    start_column=1,
    end_line=1,
    end_column=4,
  )
  assert_eq(source_selection_range(rocket_text, inside_pair), None)
  let past_line = SourceSelectionPoints::of_columns(
    start_line=0,
    start_column=0,
    end_line=0,
    end_column=3,
  )
  assert_eq(source_selection_range(rocket_text, past_line), None)
  let past_text = SourceSelectionPoints::of_columns(
    start_line=0,
    start_column=0,
    end_line=3,
    end_column=0,
  )
  assert_eq(source_selection_range(rocket_text, past_text), None)
}

///|
test "source_mark_segments splits a mark across lines in UTF-16 columns" {
  let a = SourceMarkId("a")
  let b = SourceMarkId("b")
  let segments = source_mark_segments(rocket_text, [
    SourceMark(id=a, range=range_of(1, 5), selected=true),
    SourceMark(id=b, range=range_of(0, 3)),
  ])
  assert_eq(
    segments.get(0),
    Some([
      { id: a, selected: true, start: 1, end: 2, },
      { id: b, selected: false, start: 0, end: 2, },
    ]),
  )
  // `b` ends at the start of line 1, so it has no segment there.
  assert_eq(
    segments.get(1),
    Some([{ id: a, selected: true, start: 0, end: 3, }]),
  )
  assert_eq(segments.get(2), None)
}

///|
test "source_mark_segments skips a mark outside the text" {
  let segments = source_mark_segments(rocket_text, [
    SourceMark(id=SourceMarkId("far"), range=range_of(5, 40)),
  ])
  assert_true(segments.is_empty())
}

///|
test "source_line_pieces cuts tokens at the edges of mark segments" {
  let m = SourceMarkId("m")
  let tokens : Array[SourceToken] = [
    { start: 0, end: 3, class_name: "mtk3", },
    { start: 3, end: 6, class_name: "mtk5", },
  ]
  let pieces = source_line_pieces(6, tokens, [
    { id: m, selected: false, start: 2, end: 4, },
  ])
  let shape = pieces.map(p => (p.start, p.end, p.class_name, p.marks.length()))
  assert_eq(shape, [
    (0, 2, Some("mtk3"), 0),
    (2, 3, Some("mtk3"), 1),
    (3, 4, Some("mtk5"), 1),
    (4, 6, Some("mtk5"), 0),
  ])
}

///|
test "source_line_pieces keeps text that no token covers" {
  let pieces = source_line_pieces(
    5,
    [{ start: 0, end: 2, class_name: "mtk1", }],
    [],
  )
  let shape = pieces.map(p => (p.start, p.end, p.class_name))
  assert_eq(shape, [(0, 2, Some("mtk1")), (2, 5, None)])
}

///|
fn fragmentless(html : String) -> String {
  html.replace_all(old="<!--[-->", new="").replace_all(old="<!--]-->", new="")
}

///|
/// Removes the `data-line` attributes that the Source view adds to the rows
/// of `@ed_html.numbered_source`, and the fragment markers, which render no
/// node: the editor wraps the tokens of each line in a fragment.
fn without_line_attributes(html : String, lines : Int32) -> String {
  let mut out = fragmentless(html)
  for index in 0..<lines {
    out = out.replace(old=" data-line=\"\{index}\"", new="")
  }
  out
}

///|
test "source rows without marks render the same rows as numbered_source plus data-line" {
  let samples : Array[(CodeLanguage, String)] = [
    (Markdown, "# Heading 🚀\n\n- **WHEN** ready\n- **THEN** `ok`\n"),
    (Yaml, "workflow:\n  preset: \"openspec\"\n  floor: 90"),
    (Mermaid, "stateDiagram-v2\n  [*] --> Explore"),
    (MoonBit, "fn main {\n  println(\"hi\") // done\n}"),
    (Markdown, ""),
  ]
  for sample in samples {
    let (lang, source) = sample
    let text = @text.document_text(source)
    let rows = source_rows(text, lang, [], _ => @cmd.none, None).render_to_string()
    assert_true(rows.contains("data-line=\"0\""))
    assert_eq(
      without_line_attributes(rows, text.lines().length()),
      fragmentless(highlighted_numbered_source(source, lang).render_to_string()),
    )
  }
}

///|
test "source rows keep the clamp of numbered_source past 501 lines" {
  let source = Array::makei(620, i => "- line \{i}").join("\n")
  let text = @text.document_text(source)
  let rows = source_rows(text, Markdown, [], _ => @cmd.none, None).render_to_string()
  assert_true(rows.contains("120 lines skipped"))
  assert_true(rows.contains("data-line=\"399\""))
  assert_false(rows.contains("data-line=\"400\""))
  assert_false(rows.contains("data-line=\"519\""))
  assert_true(rows.contains("data-line=\"520\""))
  assert_eq(
    without_line_attributes(rows, 620),
    fragmentless(
      highlighted_numbered_source(source, Markdown).render_to_string(),
    ),
  )
}

///|
test "source view with no marks matches code_viewer except for the body attributes" {
  let source = "# Title\n\nThe score SHALL be at least 80.\n"
  let html = view_html(@text.document_text(source))
  assert_true(html.contains("id=\"mc-source-test\""))
  assert_true(html.contains("data-source-view=\"true\""))
  assert_true(html.contains("4 lines"))
  assert_false(html.contains("<mark"))
  assert_false(html.contains("mc-source-add-comment"))
}

///|
test "a mark over tokens and lines renders one mark element for each run with its id" {
  let text = @text.document_text(
    "# Title 🚀 ok\nThe score SHALL be at least 80.\n",
  )
  // From "🚀" on line 0 to "score" on line 1.
  let start = text.position_of(line=0, utf16_column=8) catch {
    _ => abort("start")
  }
  let end = text.position_of(line=1, utf16_column=9) catch { _ => abort("end") }
  let id = SourceMarkId("thread-1")
  let html = view_html(text, marks=[
    SourceMark(id~, range=range_of(start, end), selected=true),
  ])
  assert_eq(count_of(html, "data-mark-id=\"thread-1\""), 2)
  assert_eq(count_of(html, "data-selected=\"true\""), 2)
  // Only the first element of the mark takes the focus.
  assert_eq(count_of(html, "role=\"button\""), 1)
  assert_true(html.contains("🚀 ok"))
  assert_true(html.contains("The score"))
}

///|
test "overlapping marks nest in the run that both cover" {
  let text = @text.document_text("abcdefgh")
  let html = view_html(text, marks=[
    SourceMark(id=SourceMarkId("outer"), range=range_of(0, 6)),
    SourceMark(id=SourceMarkId("inner"), range=range_of(3, 8)),
  ])
  assert_eq(count_of(html, "data-mark-id=\"outer\""), 2)
  assert_eq(count_of(html, "data-mark-id=\"inner\""), 2)
  assert_eq(count_of(html, "role=\"button\""), 2)
}

///|
test "the add-comment control shows only with a selection and a handler, at the end line" {
  let text = @text.document_text("first\nsecond\nthird")
  let selection = range_of(2, 12)
  let without = view_html(text, selection~)
  assert_false(without.contains("mc-source-add-comment"))
  let with_control = view_html(text, selection~, on_add_comment=_ => @cmd.none)
  assert_eq(count_of(with_control, "class=\"mc-source-add-comment\""), 1)
  assert_true(with_control.contains("Add comment"))
  assert_eq(add_comment_line(text, selection), Some(1))
  // A range that ends at the start of a line puts the control on the line before.
  assert_eq(add_comment_line(text, range_of(0, 6)), Some(0))
}

///|
test "a mark on a line break alone has an empty end-of-line segment and a focusable marker" {
  let text = @text.document_text("ab\n\ncd")
  let id = SourceMarkId("eol")
  // Only the line break after "ab".
  let only_break = source_mark_segments(text, [
    SourceMark(id~, range=range_of(2, 3)),
  ])
  assert_eq(
    only_break.get(0),
    Some([{ id, selected: false, start: 2, end: 2, }]),
  )
  assert_eq(only_break.get(1), None)
  // The empty line inside a range has a marker for its line break.
  let across = source_mark_segments(text, [
    SourceMark(id~, range=range_of(1, 5)),
  ])
  assert_eq(across.get(0), Some([{ id, selected: false, start: 1, end: 2, }]))
  assert_eq(across.get(1), Some([{ id, selected: false, start: 0, end: 0, }]))
  assert_eq(across.get(2), Some([{ id, selected: false, start: 0, end: 1, }]))
  let html = view_html(text, marks=[SourceMark(id~, range=range_of(2, 3))])
  assert_eq(count_of(html, "data-mark-id=\"eol\""), 1)
  assert_eq(count_of(html, "role=\"button\""), 1)
  // The marker has no text node, so the selection reader counts no column
  // for it, and the text of the line stays "ab".
  assert_true(html.contains("mc-source-mark mc-source-mark-eol"))
  let at = html.find("mc-source-mark-eol").unwrap()
  let rest = html[at:]
  let close = rest.find(">").unwrap()
  assert_true(rest[close + 1:].has_prefix("</mark>"))
}

///|
test "the composer row stands below the last line of its range and is not a source line" {
  let text = @text.document_text("first\nsecond\nthird\nfourth")
  let form = @html.p("composer form")
  let html = view_html(
    text,
    selection=range_of(14, 17),
    on_add_comment=_ => @cmd.none,
    composer=(range_of(2, 12), form),
  )
  guard html.find("data-line=\"1\"") is Some(second_at) &&
    html.find("mc-source-composer-row") is Some(row_at) &&
    html.find("data-line=\"2\"") is Some(third_at) else {
    fail("the composer row or a line is missing")
  }
  assert_true(second_at < row_at && row_at < third_at)
  assert_true(html.contains("composer form"))
  // The row has no line index and is not a line of the selection reader.
  guard html[row_at:].find("</div>") is Some(row_length) else {
    fail("the composer row has no end")
  }
  let row = html[row_at:row_at + row_length].to_owned()
  assert_false(row.contains("data-line"))
  assert_false(row.contains("moonbit-line"))
  // The add-comment control of a new selection stays, on its own line.
  assert_eq(count_of(html, "class=\"mc-source-add-comment\""), 1)
  // The lines keep their indexes: the row adds no line.
  assert_eq(count_of(html, "data-line="), 4)
}

///|
test "the clamp of a long text keeps the line of the composer" {
  let source = Array::makei(620, i => "- line \{i}").join("\n")
  let text = @text.document_text(source)
  // The text is ASCII, so the code point of the start of line 450 is the sum
  // of the lengths of the lines before it and of their line breaks.
  let mut start = 0
  for index in 0..<450 {
    start += "- line \{index}".length() + 1
  }
  let html = view_html(
    text,
    composer=(range_of(start, start + 4), @html.p("composer form")),
  )
  assert_true(html.contains("data-line=\"450\""))
  assert_true(html.contains("composer form"))
  assert_eq(
    source_kept_lines(620, [], Some(450)).map(flags => flags[450]),
    Some(true),
  )
}
