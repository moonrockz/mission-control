// Markdown structure provider on moonrockz/mdc (STR-4).

///|
/// Structure provider for Markdown (`text/markdown`, extensions `md` and
/// `markdown`) built on `moonrockz/mdc` with `strict=false`.
pub struct MarkdownProvider {}

///|
/// Creates a `MarkdownProvider`.
pub fn MarkdownProvider::MarkdownProvider() -> MarkdownProvider {
  MarkdownProvider::{ }
}

///|
fn format_parse_error(err : @mdc.ParseError) -> String {
  match err {
    UnterminatedFrontmatter =>
      "frontmatter block is not terminated (missing closing `---`)"
    InvalidFrontmatter(InvalidYaml(at~, message~)) =>
      "invalid frontmatter YAML at \{at}: \{message}"
    InvalidFrontmatter(NotAMapping) =>
      "invalid frontmatter at 1:1: frontmatter must be a YAML mapping"
    InvalidFrontmatter(MultipleDocuments(count~)) =>
      "invalid frontmatter at 1:1: expected one YAML document, found \{count}"
  }
}

///|
/// Converts a `@mdc.SourceRange` (UTF-16 offsets) to code point `(start, end)`
/// offsets in `text`.
fn to_cp_span(
  text : @text.DocumentText,
  sr : @mdc.SourceRange,
) -> (Int32, Int32) raise @view.StructureError {
  let start = text.code_point_offset(sr.start_offset()) catch {
    _ =>
      raise @view.StructureError::ParseFailed(
        media_type=@view.MediaType::markdown(),
        message="block start offset \{sr.start_offset()} outside document text",
      )
  }
  let end = text.code_point_offset(sr.end_offset()) catch {
    _ =>
      raise @view.StructureError::ParseFailed(
        media_type=@view.MediaType::markdown(),
        message="block end offset \{sr.end_offset()} outside document text",
      )
  }
  (start, end)
}

///|
fn make_cp_range(
  start : Int32,
  end : Int32,
) -> @text.TextRange raise @view.StructureError {
  @text.TextRange(start~, end~) catch {
    _ =>
      raise @view.StructureError::ParseFailed(
        media_type=@view.MediaType::markdown(),
        message="invalid code point range \{start}..\{end}",
      )
  }
}

///|
fn loc_cp_span(
  doc : @mdc.Document,
  text : @text.DocumentText,
  loc : @cmark_base.TextLoc,
) -> (Int32, Int32)? raise @view.StructureError {
  match doc.source_range(loc) {
    Some(sr) => Some(to_cp_span(text, sr))
    None => None
  }
}

///|
/// Extracts the source text of a heading title after `#` marks (for ATX) or
/// above the underline (for Setext), preserving backticks and trimming
/// surrounding white space.
fn heading_title(
  doc : @mdc.Document,
  raw : String,
  heading : @cmark.BlockHeading,
) -> String {
  let inline_loc = heading.inline.meta().loc
  if doc.source_range(inline_loc) is Some(sr) {
    return raw[sr.start_offset():sr.end_offset()].trim().to_owned()
  }
  // Empty heading (for example bare `##`).
  ""
}

///|
priv struct DraftNode {
  kind : @view.PartKind
  title : String?
  start : Int32
  mut end : Int32
  children : Array[DraftNode]
}

///|
fn DraftNode::to_part_draft(
  self : DraftNode,
) -> @view.PartDraft raise @view.StructureError {
  let child_drafts : Array[@view.PartDraft] = []
  for c in self.children {
    child_drafts.push(c.to_part_draft())
  }
  let range = make_cp_range(self.start, self.end)
  match self.title {
    Some(t) =>
      @view.PartDraft(
        kind=self.kind,
        title=t,
        selector=TextSpan(range),
        parts=child_drafts[:],
      )
    None =>
      @view.PartDraft(
        kind=self.kind,
        selector=TextSpan(range),
        parts=child_drafts[:],
      )
  }
}

///|
/// Computes the enclosing `(start, end)` hull of an optional base span and all
/// child draft nodes.
fn hull_span(
  base : (Int32, Int32)?,
  children : Array[DraftNode],
) -> (Int32, Int32)? {
  let mut has = false
  let mut lo = 0
  let mut hi = 0
  if base is Some((s, e)) {
    has = true
    lo = s
    hi = e
  }
  for child in children {
    if !has {
      has = true
      lo = child.start
      hi = child.end
    } else {
      if child.start < lo {
        lo = child.start
      }
      if child.end > hi {
        hi = child.end
      }
    }
  }
  if has {
    Some((lo, hi))
  } else {
    None
  }
}

///|
fn flatten_blocks(block : @cmark.Block, out : Array[@cmark.Block]) -> Unit {
  match block {
    Blocks({ v, .. }) =>
      for child in v {
        flatten_blocks(child, out)
      }
    other => out.push(other)
  }
}

///|
/// Converts a non-top-level block (or any non-heading block) into zero or more
/// `DraftNode`s. Headings encountered here are inside containers (block quotes
/// or list items) and become `PartKind::Heading(level~)` with no title and no
/// section.
fn convert_block(
  doc : @mdc.Document,
  text : @text.DocumentText,
  block : @cmark.Block,
) -> Array[DraftNode] raise @view.StructureError {
  match block {
    BlankLine(_)
    | HtmlBlock(_)
    | ThematicBreak(_)
    | LinkRefDefinition(_)
    | ExtMathBlock(_)
    | ExtFootnoteDefinition(_) => []
    Blocks({ v, .. }) => {
      let out : Array[DraftNode] = []
      for child in v {
        for node in convert_block(doc, text, child) {
          out.push(node)
        }
      }
      out
    }
    Heading({ v, meta, }) =>
      match loc_cp_span(doc, text, meta.loc) {
        Some((start, end)) =>
          [
            {
              kind: Heading(level=v.level),
              title: None,
              start,
              end,
              children: [],
            },
          ]
        None => []
      }
    Paragraph({ meta, .. }) =>
      match loc_cp_span(doc, text, meta.loc) {
        Some((start, end)) =>
          [{ kind: Paragraph, title: None, start, end, children: [], }]
        None => []
      }
    CodeBlock({ meta, .. }) =>
      match loc_cp_span(doc, text, meta.loc) {
        Some((start, end)) =>
          [{ kind: CodeBlock, title: None, start, end, children: [], }]
        None => []
      }
    ExtTable({ meta, .. }) =>
      match loc_cp_span(doc, text, meta.loc) {
        Some((start, end)) =>
          [{ kind: Table, title: None, start, end, children: [], }]
        None => []
      }
    BlockQuote({ v, meta, }) => {
      let children = convert_block(doc, text, v.block)
      let base = loc_cp_span(doc, text, meta.loc)
      match hull_span(base, children) {
        Some((start, end)) =>
          [{ kind: Quote, title: None, start, end, children, }]
        None => []
      }
    }
    List({ v, meta, }) => {
      let items : Array[DraftNode] = []
      for item in v.items {
        let item_children = convert_block(doc, text, item.v.block)
        // A list item's range is from the start of its first block to the end
        // of its last block, without the list marker (STR-4).
        let item_span = if !item_children.is_empty() {
          hull_span(None, item_children)
        } else {
          loc_cp_span(doc, text, item.v.block.meta().loc)
        }
        if item_span is Some((start, end)) {
          items.push({
            kind: ListItem,
            title: None,
            start,
            end,
            children: item_children,
          })
        }
      }
      let base = loc_cp_span(doc, text, meta.loc)
      match hull_span(base, items) {
        Some((start, end)) =>
          [{ kind: List, title: None, start, end, children: items, }]
        None => []
      }
    }
  }
}

///|
priv struct OpenSection {
  level : Int32
  node : DraftNode
}

///|
fn close_section(
  stack : Array[OpenSection],
  roots : Array[DraftNode],
  end_cp : Int32,
) -> Unit {
  guard stack.pop() is Some(sec) else { return }
  let mut final_end = end_cp
  for child in sec.node.children {
    if child.end > final_end {
      final_end = child.end
    }
  }
  if final_end < sec.node.start {
    final_end = sec.node.start
  }
  sec.node.end = final_end
  match stack.last() {
    Some(parent) => parent.node.children.push(sec.node)
    None => roots.push(sec.node)
  }
}

///|
pub impl @view.StructureProvider for MarkdownProvider with fn media_type(_self) {
  @view.MediaType::markdown()
}

///|
pub impl @view.StructureProvider for MarkdownProvider with fn extensions(_self) {
  ["md", "markdown"]
}

///|
pub impl @view.StructureProvider for MarkdownProvider with fn outline(
  _self,
  text,
) {
  let raw = text.as_str()
  let total_cp = text.length()
  let doc = @mdc.parse(raw, strict=false, layout=true, locs=true) catch {
    err =>
      raise @view.StructureError::ParseFailed(
        media_type=@view.MediaType::markdown(),
        message=format_parse_error(err),
      )
  }
  let top_blocks : Array[@cmark.Block] = []
  flatten_blocks(doc.to_cmark().block, top_blocks)

  let roots : Array[DraftNode] = []
  let stack : Array[OpenSection] = []

  for block in top_blocks {
    match block {
      Heading({ v, meta, }) =>
        if loc_cp_span(doc, text, meta.loc) is Some((start_cp, heading_end_cp)) {
          while stack.last() is Some(top) && top.level >= v.level {
            close_section(stack, roots, start_cp)
          }
          let title = heading_title(doc, raw, v)
          let node : DraftNode = {
            kind: Section(level=v.level),
            title: Some(title),
            start: start_cp,
            end: heading_end_cp,
            children: [],
          }
          stack.push({ level: v.level, node, })
        }
      other => {
        let converted = convert_block(doc, text, other)
        for node in converted {
          match stack.last() {
            Some(sec) => sec.node.children.push(node)
            None => roots.push(node)
          }
        }
      }
    }
  }
  while !stack.is_empty() {
    close_section(stack, roots, total_cp)
  }

  let drafts : Array[@view.PartDraft] = []
  for root in roots {
    drafts.push(root.to_part_draft())
  }
  @view.Outline::from_drafts(text_length=total_cp, drafts=drafts[:]) catch {
    err => raise @view.StructureError::InvalidOutline(err)
  }
}

///|
pub extend MarkdownProvider with @view.StructureProvider::{
  media_type,
  extensions,
  outline,
}

///|
/// A `ProviderRegistry` preloaded with the built-in `MarkdownProvider`.
pub fn default_registry() -> @view.ProviderRegistry {
  @view.ProviderRegistry::empty().with_provider(MarkdownProvider()) catch {
    _ => abort("MarkdownProvider registers cleanly in an empty registry")
  }
}
