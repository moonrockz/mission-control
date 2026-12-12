// The marks of the threads on ranges in the Structured and Preview views
// (UI-4 of the change `rename-notes-to-comments`). The state gives each thread
// the line of the rendered lines where its range starts. These pure rules put
// the thread on the block with that line: a highlight when the plain text of
// its quote occurs once in the block, or else a pin in the margin of the
// block.

///|
/// A thread on a range, at the line of the rendered Markdown lines where its
/// range starts.
#derive(Eq, Debug)
pub(all) struct ProseMark {
  id : SourceMarkId
  /// The index of the line in the lines that the view renders.
  line : Int32
  /// The text of the range in the document.
  quote : String
  selected : Bool
}

///|
pub extend ProseMark with Eq::{equal, not_equal}

///|
pub extend ProseMark with @debug.Debug::{to_repr}

///|
/// The marks of a Structured or Preview view, and the message of a click on a
/// highlight or a pin. It is the message of a click on a mark of the Source
/// view.
pub(all) struct ProseMarks {
  marks : ReadOnlyArray[ProseMark]
  on_click : (SourceMarkId) -> @cmd.Cmd
}

///|
/// The highlight of a thread: a range of UTF-16 code units in the joined text
/// of one text unit of a block.
priv struct ProseHighlight {
  id : SourceMarkId
  selected : Bool
  /// The index of the text unit: 0 for a paragraph, a heading or a quote, the
  /// item of a list, or the cell of a table (the headers first).
  unit : Int32
  start : Int32
  end : Int32
}

///|
/// Where the marks of one block go.
priv struct BlockMarks {
  /// The highlights, ordered by unit and start. No two of them overlap.
  highlights : Array[ProseHighlight]
  /// The threads of the block with no highlight, in the order of the marks.
  pinned : Array[ProseMark]
}

///|
/// The text of a link label as the view shows it: a label in backticks is
/// shown as code without them.
fn link_label_text(label : String) -> String {
  if label.length() >= 2 && label.has_prefix("`") && label.has_suffix("`") {
    label[1:label.length() - 1].to_owned()
  } else {
    label
  }
}

///|
/// The text that the view shows for an inline node.
fn inline_text(node : MdInline) -> String {
  match node {
    Plain(s) | InlineCode(s) | HtmlTag(raw=s, ..) | Strong(s) | Em(s) => s
    Link(label~, ..) | InternalLink(label~, ..) | LocalImage(label~, ..) =>
      link_label_text(label)
  }
}

///|
/// The text that the view shows for inline nodes, joined.
fn joined_text(nodes : Array[MdInline]) -> String {
  let out = StringBuilder()
  for node in nodes {
    out.write_string(inline_text(node))
  }
  out.to_string()
}

///|
/// The text units of a block, in the order of `ProseHighlight::unit`. A code
/// block and a break have none, so their threads get a pin.
fn block_text_units(block : MdBlock) -> Array[Array[MdInline]] {
  match block {
    Heading(text~, ..) => [parse_md_inlines(text)]
    Paragraph(inlines) | Blockquote(inlines) => [inlines]
    BulletList(items, ..) | OrderedList(items) => items
    Table(headers~, rows~) => {
      let units = headers.copy()
      for row in rows {
        units.push_iter(row.iter())
      }
      units
    }
    CodeBlock(..) | ThematicBreak => []
  }
}

///|
/// The plain text of a quote as a block shows it: the lines of the quote
/// without their outer spaces, joined with one space as a paragraph joins its
/// lines, and then with no Markdown markers.
fn plain_quote(quote : String) -> String {
  let lines = quote.split("\n").map(line => line.trim().to_owned()).to_array()
  joined_text(parse_md_inlines(lines.join(" ")))
}

///|
/// The starts of each occurrence of `needle` in `text`, also overlapping ones.
fn occurrences(text : String, needle : String) -> Array[Int32] {
  let found : Array[Int32] = []
  guard !needle.is_empty() else { return found }
  let mut from = 0
  while from <= text.length() - needle.length() {
    match text[from:].find(needle) {
      Some(offset) => {
        found.push(from + offset)
        from = from + offset + 1
      }
      None => break
    }
  }
  found
}

///|
/// Puts each mark of `marks` whose line is in `span` on the block: a highlight
/// when its plain quote occurs exactly once in the text units of the block and
/// does not overlap an earlier highlight, or else a pin.
fn place_block_marks(
  block : MdBlock,
  span : MdLineSpan,
  marks : ReadOnlyArray[ProseMark],
) -> BlockMarks {
  let texts = block_text_units(block).map(joined_text)
  let highlights : Array[ProseHighlight] = []
  let pinned : Array[ProseMark] = []
  for mark in marks {
    guard span.holds(mark.line) else { continue }
    let plain = plain_quote(mark.quote)
    let found : Array[(Int32, Int32)] = []
    for unit, text in texts {
      for start in occurrences(text, plain) {
        found.push((unit, start))
      }
    }
    match found {
      [(unit, start)] => {
        let end = start + plain.length()
        let overlaps = highlights
          .iter()
          .any(h => h.unit == unit && h.start < end && start < h.end)
        if overlaps {
          pinned.push(mark)
        } else {
          highlights.push({
            id: mark.id,
            selected: mark.selected,
            unit,
            start,
            end,
          })
        }
      }
      _ => pinned.push(mark)
    }
  }
  highlights.sort_by((a, b) => {
    if a.unit != b.unit {
      a.unit.compare(b.unit)
    } else {
      a.start.compare(b.start)
    }
  })
  { highlights, pinned, }
}

///|
/// The marks on the title of a section card: the threads whose range starts
/// on the line of its `##` heading. They get a pin.
fn title_marks(
  title_line : Int32?,
  marks : ReadOnlyArray[ProseMark],
) -> Array[ProseMark] {
  match title_line {
    Some(line) => marks.iter().filter(mark => mark.line == line).to_array()
    None => []
  }
}

///|
/// The highlights of a block on the text unit `unit`.
fn unit_highlights(marks : BlockMarks?, unit : Int32) -> Array[ProseHighlight] {
  match marks {
    Some(marks) => marks.highlights.filter(h => h.unit == unit)
    None => []
  }
}

///|
/// The pieces of `text` of an inline node, which starts at `at` in the joined
/// text of its unit: a `mark` for each piece in a highlight and plain text for
/// the rest.
fn highlighted_pieces(
  text : String,
  at : Int32,
  highlights : Array[ProseHighlight],
  render : MarkRender?,
) -> Array[@html.Html] {
  guard render is Some(render) && !highlights.is_empty() else {
    return [@html.text(text)]
  }
  let out : Array[@html.Html] = []
  let n = text.length()
  let mut pos = 0
  for h in highlights {
    let start = if h.start - at > pos { h.start - at } else { pos }
    let end = if h.end - at < n { h.end - at } else { n }
    guard start < end else { continue }
    if start > pos {
      out.push(@html.text(text[pos:start].to_owned()))
    }
    out.push(
      render.wrap(
        { id: h.id, selected: h.selected, start: h.start, end: h.end, },
        [@html.text(text[start:end].to_owned())],
      ),
    )
    pos = end
  }
  if pos < n {
    out.push(@html.text(text[pos:n].to_owned()))
  }
  out
}

///|
/// The pin in the margin of a block or a card title for the threads of
/// `pinned`. Its number counts them, and a click shows the first.
fn prose_pin(
  pinned : Array[ProseMark],
  on_click : (SourceMarkId) -> @cmd.Cmd,
) -> @html.Html {
  guard pinned is [first, ..] else { return @html.nothing }
  let count = pinned.length()
  let label = if count == 1 {
    "Show the comment on this part"
  } else {
    "Show the \{count} comments on this part"
  }
  @html.button(
    class="mc-prose-pin",
    type_="button",
    attrs=@html.Attrs::build()
      .data_set("mark-id", first.id.as_str())
      .data_set("selected", pinned.iter().any(m => m.selected).to_string())
      .aria_label(label)
      .title(label),
    on_click=on_click(first.id),
    [
      @assets.decorative_icon(MessageSquare, size=Xs),
      @html.span(count.to_string()),
    ],
  )
}

///|
/// The block `html` with the pin of its threads with no highlight in its
/// margin, or `html` alone when it has none.
fn with_prose_pin(
  html : @html.Html,
  marks : BlockMarks?,
  prose : ProseMarks?,
) -> @html.Html {
  match (marks, prose) {
    (Some({ pinned, .. }), Some(prose)) if !pinned.is_empty() =>
      @html.div(class="mc-prose-pinned", [
        html,
        prose_pin(pinned, prose.on_click),
      ])
    _ => html
  }
}

///|
/// The renderer of the highlights of a view, or `None` with no marks.
fn prose_mark_render(prose : ProseMarks?) -> MarkRender? {
  prose.map(prose => MarkRender::{
    on_mark_click: prose.on_click,
    focusable: {},
  })
}
