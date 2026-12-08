// The Source view of a document. It renders the numbered lines of the text
// itself, instead of `@ed_html.numbered_source`, so that each line carries its
// index (`data-line`) for the selection reader of `apps/web/browser`, and so
// that a mark can cover a range of the text across lines and tokens. Zero
// browser FFI: a click, a selection and the add-comment control call injected
// `@cmd.Cmd` callbacks.

///|
/// The identifier of a mark in the Source view, such as the identifier of the
/// comment thread that the mark shows.
#derive(Eq, Hash, Debug)
pub struct SourceMarkId {
  priv value : String
}

///|
pub extend SourceMarkId with Eq::{equal, not_equal}

///|
pub extend SourceMarkId with Hash::{hash_combine}

///|
pub extend SourceMarkId with @debug.Debug::{to_repr}

///|
/// Wraps the identifier of a mark.
pub fn SourceMarkId::SourceMarkId(value : String) -> SourceMarkId {
  { value, }
}

///|
/// The text of the identifier, as the `data-mark-id` attribute has it.
pub fn SourceMarkId::as_str(self : SourceMarkId) -> String {
  self.value
}

///|
/// A mark on a range of the text of the Source view. `range` counts Unicode
/// code points of the `@text.DocumentText` that the view shows. `selected`
/// shows the mark of the thread that is open.
#derive(Eq, Debug)
pub struct SourceMark {
  id : SourceMarkId
  range : @text.TextRange
  selected : Bool
}

///|
pub extend SourceMark with Eq::{equal, not_equal}

///|
pub extend SourceMark with @debug.Debug::{to_repr}

///|
/// Makes a mark on `range` of the text.
pub fn SourceMark::SourceMark(
  id~ : SourceMarkId,
  range~ : @text.TextRange,
  selected~ : Bool = false,
) -> SourceMark {
  { id, range, selected, }
}

///|
/// The start and the end of a selection in the Source view, as the selection
/// reader of `apps/web/browser` gives them: a line from 0 and the UTF-16 code
/// units from the start of that line.
#derive(Eq, Debug)
pub(all) struct SourceSelectionPoints {
  start : @text.LineColumn
  end : @text.LineColumn
}

///|
pub extend SourceSelectionPoints with Eq::{equal, not_equal}

///|
pub extend SourceSelectionPoints with @debug.Debug::{to_repr}

///|
/// Makes the points of a selection from lines and UTF-16 columns.
pub fn SourceSelectionPoints::of_columns(
  start_line~ : Int32,
  start_column~ : Int32,
  end_line~ : Int32,
  end_column~ : Int32,
) -> SourceSelectionPoints {
  {
    start: { line: start_line, utf16_column: start_column, },
    end: { line: end_line, utf16_column: end_column, },
  }
}

///|
/// The code point range of `text` that a selection covers. Gives `None` when
/// a point is not in the text or is inside a surrogate pair, or when the
/// selection is empty. Points in the wrong order give the same range.
pub fn source_selection_range(
  text : @text.DocumentText,
  points : SourceSelectionPoints,
) -> @text.TextRange? {
  let a = text.position_of(
    line=points.start.line,
    utf16_column=points.start.utf16_column,
  ) catch {
    _ => return None
  }
  let b = text.position_of(
    line=points.end.line,
    utf16_column=points.end.utf16_column,
  ) catch {
    _ => return None
  }
  let (start, end) = if a <= b { (a, b) } else { (b, a) }
  guard start < end else { return None }
  Some(@text.TextRange(start~, end~)) catch {
    _ => None
  }
}

///|
/// The part of one line that a mark covers, in UTF-16 columns of the line
/// (`start` included, `end` excluded). A segment with `start == end` is at the
/// end of its line and marks only the line break of the line: the view renders
/// it as an empty end-of-line marker.
#derive(Eq, Debug)
pub(all) struct SourceMarkSegment {
  id : SourceMarkId
  selected : Bool
  start : Int32
  end : Int32
}

///|
pub extend SourceMarkSegment with Eq::{equal, not_equal}

///|
pub extend SourceMarkSegment with @debug.Debug::{to_repr}

///|
/// The parts of each line that the marks cover, by line index from 0. A mark
/// over more than one line gives a segment on each line that has text in the
/// range, and an empty segment at the end of a line whose line break is the
/// only part of the line in the range. Each mark in the text thus has a
/// segment, also a mark on only a line break. A mark outside the text gives no
/// segment. The segments of a line keep the order of `marks`.
pub fn source_mark_segments(
  text : @text.DocumentText,
  marks : ReadOnlyArray[SourceMark],
) -> Map[Int32, Array[SourceMarkSegment]] {
  let out : Map[Int32, Array[SourceMarkSegment]] = Map([])
  guard !marks.is_empty() else { return out }
  let lines = text.lines()
  for mark in marks {
    let first = text.line_column_of(mark.range.start()) catch { _ => continue }
    let last = text.line_column_of(mark.range.end()) catch { _ => continue }
    for line in first.line..<=last.line {
      let start = if line == first.line { first.utf16_column } else { 0 }
      let end = if line == last.line {
        last.utf16_column
      } else {
        lines[line].length()
      }
      // The range has the line break of each line before its last line.
      let segment = if start < end {
        { id: mark.id, selected: mark.selected, start, end, }
      } else if line < last.line {
        { id: mark.id, selected: mark.selected, start: end, end, }
      } else {
        continue
      }
      match out.get(line) {
        Some(segments) => segments.push(segment)
        None => out[line] = [segment]
      }
    }
  }
  out
}

///|
/// One token of a line: UTF-16 columns and the editor token class.
priv struct SourceToken {
  start : Int32
  end : Int32
  class_name : String
}

///|
/// A part of a line with one token class and the marks that cover all of it.
priv struct SourceLinePiece {
  start : Int32
  end : Int32
  class_name : String?
  marks : Array[SourceMarkSegment]
}

///|
/// Splits a line at each edge of a token and of a mark segment. Text that no
/// token covers gives a piece with no class.
fn source_line_pieces(
  line_length : Int32,
  tokens : Array[SourceToken],
  segments : Array[SourceMarkSegment],
) -> Array[SourceLinePiece] {
  let edges : Array[Int32] = [0, line_length]
  for token in tokens {
    edges.push(token.start)
    edges.push(token.end)
  }
  for segment in segments {
    edges.push(segment.start)
    edges.push(segment.end)
  }
  let cuts = edges.filter(e => e >= 0 && e <= line_length)
  cuts.sort()
  cuts.dedup()
  let pieces : Array[SourceLinePiece] = []
  let mut token_index = 0
  for i in 1..<cuts.length() {
    let start = cuts[i - 1]
    let end = cuts[i]
    while token_index < tokens.length() && tokens[token_index].end <= start {
      token_index += 1
    }
    let class_name = if token_index < tokens.length() &&
      tokens[token_index].start <= start {
      Some(tokens[token_index].class_name)
    } else {
      None
    }
    let marks = segments.filter(s => s.start <= start && s.end >= end)
    pieces.push({ start, end, class_name, marks, })
  }
  pieces
}

///|
/// The tokens of each kept line, with the lexer state flowing over every line
/// so that a skipped region does not lose a multi-line comment or string.
fn source_line_tokens(
  lines : Array[String],
  lang : CodeLanguage,
  keep : (Int32) -> Bool,
) -> Map[Int32, Array[SourceToken]] {
  let tokenizer : &@ed_syntax.LineTokenizer = match lang {
    MoonBit => (@ed_lang_moonbit.MoonBitTokenizer() : &@ed_syntax.LineTokenizer)
    _ => (CmLineTokenizer::for_language(lang) : &@ed_syntax.LineTokenizer)
  }
  let out : Map[Int32, Array[SourceToken]] = Map([])
  let mut state = tokenizer.initial_state()
  for index, line in lines {
    let (syntax_tokens, next_state) = tokenizer.tokenize_line(line, state)
    state = next_state
    if !keep(index) {
      continue
    }
    let view = @ed_model.line_tokens_from_lexer_tokens(
      line, syntax_tokens, @ed_services.language_id_codec,
    ).inflate()
    let tokens : Array[SourceToken] = []
    let mut offset = 0
    for token_index in 0..<view.get_count() {
      let end = view.get_end_offset(token_index)
      if offset < end {
        tokens.push({
          start: offset,
          end,
          class_name: view.get_class_name(token_index),
        })
      }
      offset = end
    }
    out[index] = tokens
  }
  out
}

///|
/// Above this many lines, the Source view keeps the first
/// `SOURCE_HEAD_LINES` and the last `SOURCE_TAIL_LINES`, as
/// `@ed_html.numbered_source` does, and the lines of the marks
/// (`source_kept_lines`), with one skip row for each gap.
const SOURCE_HEAD_LINES = 400

///|
const SOURCE_TAIL_LINES = 100

///|
/// The lines that a mark covers keep this many lines of context on each side
/// when the view skips lines.
const SOURCE_MARK_CONTEXT_LINES = 2

///|
/// Which lines of a text of `total` lines the Source view shows, or `None`
/// when it shows all of them. Above `SOURCE_HEAD_LINES + SOURCE_TAIL_LINES + 1`
/// lines, the view keeps the first and the last lines, each line that a mark
/// covers or that has the add-comment control, and `SOURCE_MARK_CONTEXT_LINES`
/// around those lines, so that a mark and its thread are always in view.
pub fn source_kept_lines(
  total : Int32,
  marked : Array[Int32],
  add_comment_line : Int32?,
) -> FixedArray[Bool]? {
  guard total > SOURCE_HEAD_LINES + SOURCE_TAIL_LINES + 1 else { return None }
  let flags = FixedArray::make(total, false)
  for index in 0..<total {
    flags[index] = index < SOURCE_HEAD_LINES ||
      index >= total - SOURCE_TAIL_LINES
  }
  let centers = marked.copy()
  if add_comment_line is Some(line) {
    centers.push(line)
  }
  for center in centers {
    let low = center - SOURCE_MARK_CONTEXT_LINES
    let high = center + SOURCE_MARK_CONTEXT_LINES
    let from = if low < 0 { 0 } else { low }
    let to = if high > total - 1 { total - 1 } else { high }
    for index in from..<=to {
      flags[index] = true
    }
  }
  Some(flags)
}

///|
/// The handlers of the marks of one render. Only the first element of each
/// mark takes the keyboard focus, so a mark split over lines and tokens is one
/// stop of the Tab key.
priv struct MarkRender {
  on_mark_click : (SourceMarkId) -> @cmd.Cmd
  focusable : Map[SourceMarkId, Bool]
}

///|
fn MarkRender::wrap(
  self : MarkRender,
  segment : SourceMarkSegment,
  children : Array[@html.Html],
  class~ : String = "mc-source-mark",
  label~ : String = "Show the comment on this text",
) -> @html.Html {
  let id = segment.id
  let first = !self.focusable.contains(id)
  if first {
    self.focusable[id] = true
  }
  let attrs = @html.Attrs::build()
    .data_set("mark-id", id.as_str())
    .data_set("selected", segment.selected.to_string())
    .on_click(event => {
      event.stop_propagation()
      (self.on_mark_click)(id)
    })
  let attrs = if first {
    attrs
    .role("button")
    .tabindex(0)
    .aria_label(label)
    .on_keydown(event => {
      match event.key() {
        "Enter" | " " => {
          event.prevent_default()
          event.stop_propagation()
          (self.on_mark_click)(id)
        }
        _ => @cmd.none
      }
    })
  } else {
    attrs
  }
  @html.mark(class~, attrs~, children)
}

///|
/// The marker of a selected line break: an empty mark element at the end of
/// the line element. CSS draws its sign with `::after`. It has no text node, so
/// the selection reader of `apps/web/browser`, which counts the text nodes of
/// the line, counts no column for it, and the copy of the text is the same.
fn MarkRender::line_break(
  self : MarkRender,
  segment : SourceMarkSegment,
) -> @html.Html {
  self.wrap(
    segment,
    [],
    class="mc-source-mark mc-source-mark-eol",
    label="Show the comment on this line break",
  )
}

///|
fn source_piece_html(line : String, piece : SourceLinePiece) -> @html.Html {
  let text = line.unsafe_substring(start=piece.start, end=piece.end)
  match piece.class_name {
    Some(class_name) => @html.span(class=class_name, text)
    None => @html.text(text)
  }
}

///|
/// The children of the line element: one element for each token piece, and
/// a mark element around each run of pieces that the same marks cover.
fn source_line_children(
  line : String,
  pieces : Array[SourceLinePiece],
  segments : Array[SourceMarkSegment],
  marks : MarkRender,
) -> Array[@html.Html] {
  let out : Array[@html.Html] = []
  let mut i = 0
  while i < pieces.length() {
    let group = pieces[i].marks
    let run : Array[@html.Html] = []
    while i < pieces.length() && same_mark_ids(pieces[i].marks, group) {
      run.push(source_piece_html(line, pieces[i]))
      i += 1
    }
    if group.is_empty() {
      out.append(run)
    } else {
      let mut inner = run
      for k = group.length() - 1; k >= 0; k = k - 1 {
        inner = [marks.wrap(group[k], inner)]
      }
      out.append(inner)
    }
  }
  for segment in segments {
    if segment.start == segment.end {
      out.push(marks.line_break(segment))
    }
  }
  out
}

///|
fn same_mark_ids(
  a : Array[SourceMarkSegment],
  b : Array[SourceMarkSegment],
) -> Bool {
  a.length() == b.length() &&
  a.iter().zip(b.iter()).all(pair => pair.0.id == pair.1.id)
}

///|
/// The line on which the add-comment control stands: the line of the end of the
/// range, or the line before it when the range ends at the start of a line.
fn add_comment_line(
  text : @text.DocumentText,
  range : @text.TextRange,
) -> Int32? {
  let first = text.line_column_of(range.start()) catch { _ => return None }
  let last = text.line_column_of(range.end()) catch { _ => return None }
  if last.utf16_column == 0 && last.line > first.line {
    Some(last.line - 1)
  } else {
    Some(last.line)
  }
}

///|
fn add_comment_button(on_add : @cmd.Cmd) -> @html.Html {
  @html.button(
    class="mc-source-add-comment",
    type_="button",
    attrs=@html.Attrs::build()
      // Keep the selection: a press on the control must not clear it, and its
      // release must not reach the body, which reads the selection again.
      .on_mousedown(event => {
        event.prevent_default()
        @cmd.none
      })
      .on_mouseup(event => {
        event.stop_propagation()
        @cmd.none
      }),
    on_click=on_add,
    [@assets.decorative_icon(Plus, size=Xs), @html.span("Add comment")],
  )
}

///|
/// Renders the numbered rows of `text`, with the same classes and clamp as
/// `@ed_html.numbered_source`. Each line element (`code.moonbit-code`) has its
/// line index from 0 in `data-line`.
fn source_rows(
  text : @text.DocumentText,
  lang : CodeLanguage,
  marks : ReadOnlyArray[SourceMark],
  on_mark_click : (SourceMarkId) -> @cmd.Cmd,
  add_comment : (Int32, @cmd.Cmd)?,
  composer~ : (Int32, @html.Html)? = None,
  focused_line~ : Int32? = None,
) -> @html.Html {
  let lines = text.lines()
  let total = lines.length()
  let segments = source_mark_segments(text, marks)
  // The view keeps the line of the composer, or else the line of the
  // add-comment control. With both, the line of the control is kept as the
  // line of a mark. Any line focused from the Scoring tab is also kept.
  let centers : Array[Int32] = segments.keys().collect()
  if focused_line is Some(fl) && fl >= 0 && fl < total {
    centers.push(fl)
  }
  let kept_line = match (composer, add_comment) {
    (Some((line, _)), Some((control, _))) => {
      centers.push(control)
      Some(line)
    }
    (Some((line, _)), None) => Some(line)
    (None, _) => add_comment.map(pair => pair.0)
  }
  let kept = source_kept_lines(total, centers, kept_line)
  let clamped = kept is Some(_)
  let keep = (index : Int32) => {
    match kept {
      Some(flags) => flags[index]
      None => true
    }
  }
  let tokens = source_line_tokens(lines, lang, keep)
  let mark_render = { on_mark_click, focusable: Map([]), }
  let code_class = match lang {
    MoonBit => "language-moonbit moonbit-code"
    _ => "moonbit-code"
  }
  let width = total.to_string().length()
  let rows : Array[@html.Html] = []
  let mut last_kept = -1
  for index, line in lines {
    if !keep(index) {
      continue
    }
    if clamped && index > last_kept + 1 {
      let skipped = index - last_kept - 1
      rows.push(
        @html.span(class="moonbit-line", [
          @html.span(class="moonbit-gutter", " ".repeat(width)),
          @html.span(
            class="moonbit-code moonbit-skip",
            "⋯ \{skipped} lines skipped ⋯",
          ),
        ]),
      )
    }
    last_kept = index
    let line_segments = segments.get(index).unwrap_or([])
    let pieces = source_line_pieces(
      line.length(),
      tokens.get(index).unwrap_or([]),
      line_segments,
    )
    let number = (index + 1).to_string()
    let cells = [
      @html.span(
        class="moonbit-gutter",
        " ".repeat(width - number.length()) + number,
      ),
      @html.code(
        class=code_class,
        attrs=@html.Attrs::build().data_set("line", index.to_string()),
        source_line_children(line, pieces, line_segments, mark_render),
      ),
    ]
    match add_comment {
      Some((at, on_add)) if at == index => {
        cells.push(add_comment_button(on_add))
        rows.push(
          @html.span(class="moonbit-line mc-source-add-comment-row", cells),
        )
      }
      _ => rows.push(@html.span(class="moonbit-line", cells))
    }
    if composer is Some((at, form)) && at == index {
      rows.push(composer_row(form))
    }
  }
  @html.fragment(rows)
}

///|
/// The row of the inline composer below a line. It is not a source line: it
/// has no `data-line` attribute and no `moonbit-line` class, so the selection
/// reader of `apps/web/browser` finds no line for a boundary in it, and the
/// offsets of a selection on another line do not change. Its events do not
/// reach the body, which reads the selection again on each release.
fn composer_row(form : @html.Html) -> @html.Html {
  @html.div(
    class="mc-source-composer-row",
    attrs=@html.Attrs::build()
      .data_set("source-composer", "true")
      .on_mouseup(event => {
        event.stop_propagation()
        @cmd.none
      })
      .on_keyup(event => {
        event.stop_propagation()
        @cmd.none
      })
      .on_keydown(event => {
        event.stop_propagation()
        @cmd.none
      }),
    [form],
  )
}

///|
/// The Source view of a document: the code viewer bar and the numbered,
/// syntax-colored lines of `text`, rendered here so that each line element
/// has its index in `data-line` and marks can cover ranges of the text.
///
/// - `root_id` is the DOM id of the scrolling body, which the selection
///   reader of `apps/web/browser` takes.
/// - `marks` are code point ranges of `text`. A click on a mark, or Enter on
///   its first element, gives `on_mark_click` its id.
/// - `on_selection_change` runs on each mouse button release and key release
///   in the body, so the shell can read the selection.
/// - With both `selection` and `on_add_comment`, an "Add comment" control stands at
///   the end of the selection and gives `on_add_comment` the range.
/// - `composer` is the range of an open inline composer and its form. The form
///   stands in a row below the last line of the range. The "Add comment"
///   control of a new selection moves it.
///
/// With no marks and no selection the view looks as `code_viewer` does.
pub fn source_view(
  text : @text.DocumentText,
  lang~ : CodeLanguage,
  label~ : String,
  copy_id~ : String,
  word_wrap~ : WordWrap,
  on_toggle_wrap~ : @cmd.Cmd,
  on_copy~ : (String, String) -> @cmd.Cmd = (_, _) => @cmd.none,
  compact~ : Bool = false,
  fill~ : Bool = false,
  root_id? : String,
  marks~ : ReadOnlyArray[SourceMark] = [],
  on_mark_click~ : (SourceMarkId) -> @cmd.Cmd = _ => @cmd.none,
  on_selection_change? : @cmd.Cmd,
  selection? : @text.TextRange,
  on_add_comment? : (@text.TextRange) -> @cmd.Cmd,
  composer? : (@text.TextRange, @html.Html),
  focused_line? : Int32,
) -> @html.Html {
  let composer = composer.bind(pair => {
    add_comment_line(text, pair.0).map(line => (line, pair.1))
  })
  let add_comment = match (selection, on_add_comment) {
    (Some(range), Some(on_add)) =>
      add_comment_line(text, range).map(line => (line, on_add(range)))
    _ => None
  }
  let mut body_attrs = @html.Attrs::build().data_set("source-view", "true")
  if root_id is Some(id) {
    body_attrs = body_attrs.id(id)
  }
  if on_selection_change is Some(read) {
    body_attrs = body_attrs.on_mouseup(_ => read).on_keyup(_ => read)
  }
  let source = text.as_str()
  code_viewer_frame(
    source,
    text.lines().length(),
    source_rows(
      text,
      lang,
      marks,
      on_mark_click,
      add_comment,
      composer~,
      focused_line~,
    ),
    lang~,
    label~,
    copy_id~,
    word_wrap~,
    on_toggle_wrap~,
    on_copy~,
    compact~,
    fill~,
    body_attrs~,
  )
}
