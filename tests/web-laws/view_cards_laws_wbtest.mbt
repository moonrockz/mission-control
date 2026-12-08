// Property-based domain laws for highlight segments and card block/mark
// placement from resource views (Tasks 8.3 & 8.4).

///|
#derive(Debug)
priv struct HighlightCase {
  sent_start : Int32
  sent_len : Int32
  offsets : Array[(Int32, Int32, Int32)] // (rel_start, rel_len, role_idx)
}

///|
impl @quickcheck.Arbitrary for HighlightCase with fn arbitrary(_size, rs) {
  let sent_start = (rs.split().next_uint64() % 40UL).to_int()
  let sent_len = 1 + (rs.split().next_uint64() % 80UL).to_int()
  let count = (rs.split().next_uint64() % 6UL).to_int()
  let offsets : Array[(Int32, Int32, Int32)] = []
  let mut cur = 0
  for _ in 0..<count {
    let gap = (rs.split().next_uint64() % 6UL).to_int()
    let len = 1 + (rs.split().next_uint64() % 10UL).to_int()
    let s = cur + gap
    if s + len <= sent_len {
      let role_idx = (rs.split().next_uint64() % 6UL).to_int()
      offsets.push((s, len, role_idx))
      cur = s + len
    }
  }
  { sent_start, sent_len, offsets, }
}

///|
impl @shrink.Shrink for HighlightCase

///|
fn law_role_name(idx : Int32) -> String {
  match idx {
    0 => "feature"
    1 => "precondition"
    2 => "trigger"
    3 => "system"
    4 => "modal"
    _ => "response"
  }
}

///|
test "law: build_sentence_segments partitions sentence range contiguously without overlap and preserves every in-bounds role" {
  @expect.for_all(
    (c : HighlightCase) => {
      let sent = @text.TextRange(
        start=c.sent_start,
        end=c.sent_start + c.sent_len,
      )
      let roles : Array[(@text.TextRange, String)] = []
      for item in c.offsets {
        let (rel_s, rel_l, role_idx) = item
        let r = @text.TextRange(
          start=c.sent_start + rel_s,
          end=c.sent_start + rel_s + rel_l,
        )
        roles.push((r, law_role_name(role_idx)))
      }
      let segs = @review.build_sentence_segments(sent, roles[:])
      @expect.expect_all(s => {
        s.expect(segs.length() > 0).to_equal(true)
        s.expect(segs[0].range.start()).to_equal(sent.start())
        s.expect(segs[segs.length() - 1].range.end()).to_equal(sent.end())
        for i in 0..<segs.length() {
          s.expect(segs[i].range.start() < segs[i].range.end()).to_equal(true)
          if i + 1 < segs.length() {
            s.expect(segs[i].range.end()).to_equal(segs[i + 1].range.start())
          }
        }
        let emitted_roles = segs
          .iter()
          .filter_map(seg => seg.role.map(r => (seg.range, r)))
          .collect()
        s.expect(emitted_roles).to_equal(roles)
      })
    },
    count=150,
    max_size=12,
    max_shrinks=100,
    seed=8301,
  )
}

///|
#derive(Debug)
priv struct CardDocCase {
  has_frontmatter : Bool
  has_h1 : Bool
  has_intro : Bool
  sections : Array[Int32] // number of paragraphs per level-2 section (0..3)
  mark_line_pick : Int32
}

///|
impl @quickcheck.Arbitrary for CardDocCase with fn arbitrary(_size, rs) {
  let has_frontmatter = rs.split().next_uint64() % 2UL == 0UL
  let has_h1 = rs.split().next_uint64() % 2UL == 0UL
  let has_intro = rs.split().next_uint64() % 2UL == 0UL
  let sec_count = (rs.split().next_uint64() % 4UL).to_int()
  let sections : Array[Int32] = []
  for _ in 0..<sec_count {
    sections.push((rs.split().next_uint64() % 3UL).to_int())
  }
  let mark_line_pick = (rs.split().next_uint64() % 50UL).to_int()
  { has_frontmatter, has_h1, has_intro, sections, mark_line_pick, }
}

///|
impl @shrink.Shrink for CardDocCase

///|
test "law: each rendered body block is in exactly one card and each range mark lands in the card holding its start line" {
  @expect.for_all(
    (c : CardDocCase) => {
      let buf = StringBuilder()
      if c.has_frontmatter {
        buf.write_string("---\ntype: Guide\n---\n")
      }
      let h1_start = buf.to_string().length()
      if c.has_h1 {
        buf.write_string("# Title\n\n")
      }
      let intro_start = buf.to_string().length()
      if c.has_intro {
        buf.write_string("Intro paragraph.\n\n")
      }
      let sec_starts : Array[(Int32, String)] = []
      for i, para_count in c.sections {
        let s = buf.to_string().length()
        let title = "Section \{i}"
        sec_starts.push((s, title))
        buf.write_string("## \{title}\n\n")
        for p in 0..<para_count {
          buf.write_string("Body \{i}-\{p}.\n\n")
        }
      }
      let raw = buf.to_string()
      let doc = @text.document_text(raw)
      let len = doc.length()
      let sec_drafts : Array[@view.PartDraft] = []
      for i, pair in sec_starts {
        let (s, title) = pair
        let e = if i + 1 < sec_starts.length() {
          sec_starts[i + 1].0
        } else {
          len
        }
        sec_drafts.push(
          @view.PartDraft(
            kind=Section(level=2),
            title~,
            selector=TextSpan(@text.TextRange(start=s, end=e)),
          ),
        )
      }
      let top_drafts : Array[@view.PartDraft] = if c.has_h1 {
        [
          @view.PartDraft(
            kind=Section(level=1),
            title="Title",
            selector=TextSpan(@text.TextRange(start=h1_start, end=len)),
            parts=sec_drafts[:],
          ),
        ]
      } else {
        let out : Array[@view.PartDraft] = []
        if c.has_intro {
          out.push(
            @view.PartDraft(
              kind=Paragraph,
              selector=TextSpan(
                @text.TextRange(start=intro_start, end=intro_start + 16),
              ),
            ),
          )
        }
        for sd in sec_drafts {
          out.push(sd)
        }
        out
      }
      let subject = @view.Subject::Unbound(
        at=@resource.Location::InWorkspace(
          @resource.WorkspacePath("docs/gen.md"),
        ),
      )
      let fp = @text.fingerprint(doc)
      let outline = @view.Outline::from_drafts(
        text_length=len,
        drafts=top_drafts[:],
      )
      let cls = @view.Classification::empty(
        subject~,
        fingerprint=fp,
        outline=outline.digest(),
      )
      let view = @view.ResourceView(
        subject~,
        fingerprint=fp,
        outline~,
        classification=cls,
      )
      let cards = @ui.section_cards_from_view(doc, view)
      let body_spans = @ui.rendered_body_block_spans_for_view(doc, view)
      @expect.expect_all(s => {
        // Every body block appears in EXACTLY ONE card.
        for span in body_spans {
          let mut hits = 0
          for card in cards {
            if card.block_spans().contains(span) {
              hits += 1
            }
          }
          s.expect(hits).to_equal(1)
        }
        // Any mark starting on a body block's line belongs to exactly one card whose block spans hold that line.
        if !body_spans.is_empty() {
          let chosen = body_spans[c.mark_line_pick % body_spans.length()]
          let mark_line = chosen.first
          let mut holding_cards = 0
          for card in cards {
            let holds_in_body = card
              .block_spans()
              .iter()
              .any(sp => sp.holds(mark_line))
            let holds_in_title = card.title_line() == Some(mark_line)
            if holds_in_body || holds_in_title {
              holding_cards += 1
            }
          }
          s.expect(holding_cards).to_equal(1)
        }
      })
    },
    count=120,
    max_size=12,
    max_shrinks=100,
    seed=8401,
  )
}
