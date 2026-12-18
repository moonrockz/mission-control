///|
/// An immutable view into a document's Markdown block. Only the parser and
/// traversal create views; no mutable cmark value can be supplied by callers.
#derive(Debug)
struct BlockView {
  block : @cmark.Block
}

///|
pub extend BlockView with @debug.Debug::{to_repr}

///|
#derive(Debug)
struct InlineView {
  inline : @cmark.Inline
}

///|
pub extend InlineView with @debug.Debug::{to_repr}

///|
/// Block alternatives contain only immutable inspection data.
#derive(Eq, Debug)
pub enum BlockKind {
  BlankLine
  BlockQuote
  Blocks
  CodeBlock
  Heading(level~ : HeadingLevel)
  HtmlBlock
  LinkRefDefinition
  List
  Paragraph
  ThematicBreak
  ExtMathBlock
  ExtTable
  ExtFootnoteDefinition
}

///|
pub extend BlockKind with Eq::{equal, not_equal}

///|
pub extend BlockKind with @debug.Debug::{to_repr}

///|
#derive(Eq, Debug)
pub enum InlineKind {
  Autolink
  Break
  CodeSpan(code~ : String)
  Emphasis
  Image
  Inlines
  Link
  RawHtml
  StrongEmphasis
  Text(text~ : String)
  ExtStrikethrough
  ExtMathSpan(tex~ : String)
}

///|
pub extend InlineKind with Eq::{equal, not_equal}

///|
pub extend InlineKind with @debug.Debug::{to_repr}

///|
pub fn BlockView::kind(self : BlockView) -> BlockKind {
  match self.block {
    BlankLine(_) => BlankLine
    BlockQuote(_) => BlockQuote
    Blocks(_) => Blocks
    CodeBlock(_) => CodeBlock
    // Cmark gives levels from 1 to 6: 1 to 6 for ATX headings, 1 or 2 for
    // setext headings.
    Heading({ v, .. }) =>
      Heading(level=HeadingLevel::of_int(v.level).unwrap_or(H6))
    HtmlBlock(_) => HtmlBlock
    LinkRefDefinition(_) => LinkRefDefinition
    List(_) => List
    Paragraph(_) => Paragraph
    ThematicBreak(_) => ThematicBreak
    ExtMathBlock(_) => ExtMathBlock
    ExtTable(_) => ExtTable
    ExtFootnoteDefinition(_) => ExtFootnoteDefinition
  }
}

///|
pub fn InlineView::kind(self : InlineView) -> InlineKind {
  match self.inline {
    Autolink(_) => Autolink
    Break(_) => Break
    CodeSpan({ v, .. }) => CodeSpan(code=v.code())
    Emphasis(_) => Emphasis
    Image(_) => Image
    Inlines(_) => Inlines
    Link(_) => Link
    RawHtml(_) => RawHtml
    StrongEmphasis(_) => StrongEmphasis
    Text({ v, .. }) => Text(text=v)
    ExtStrikethrough(_) => ExtStrikethrough
    ExtMathSpan({ v, .. }) => ExtMathSpan(tex=v.tex())
  }
}

///|
pub fn BlockView::location(self : BlockView) -> @cmark_base.TextLoc {
  self.block.meta().loc
}

///|
pub fn InlineView::location(self : InlineView) -> @cmark_base.TextLoc {
  self.inline.meta().loc
}

///|
/// Return the trimmed info string of a fenced block, or the empty string
/// for a fence without a label. Read it without copying the code lines.
pub fn BlockView::fence_info(self : BlockView) -> String? {
  match self.block {
    CodeBlock(block) | ExtMathBlock(block) if block.v.layout is Fenced(_) =>
      Some(
        match block.v.info_string {
          Some(info) => info.v.trim().to_owned()
          None => ""
        },
      )
    _ => None
  }
}

///|
/// Export an owned cmark subtree. Mutating it cannot change the view or document.
/// Use `kind()` and `location()` for inspection without copying the subtree.
pub fn BlockView::to_cmark(self : BlockView) -> @cmark.Block {
  copy_block(self.block)
}

///|
/// Export an owned cmark subtree. Use `kind()` for inspection without copying.
pub fn InlineView::to_cmark(self : InlineView) -> @cmark.Inline {
  copy_inline(self.inline)
}
