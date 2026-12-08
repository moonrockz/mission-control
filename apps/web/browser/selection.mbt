// Reads the selection of the browser inside a Source view (`@ui.source_view`).

///|
/// Gives `[start_line, start_column, end_line, end_column]` of the selection
/// inside the element `root_id`, or an empty array. A column counts the
/// UTF-16 code units of every text node of the line element (`[data-line]`)
/// before the boundary: a line has more than one text node, because of the
/// colors of the syntax and the marks.
extern "js" fn read_source_selection_js(root_id : String) -> FixedArray[Int32] =
  #| (rootId) => {
  #|   if (typeof document === "undefined" || typeof window === "undefined") return [];
  #|   const root = document.getElementById(rootId);
  #|   const sel = typeof window.getSelection === "function" ? window.getSelection() : null;
  #|   if (!root || !sel || sel.rangeCount === 0 || sel.isCollapsed) return [];
  #|   const range = sel.getRangeAt(0);
  #|   if (!root.contains(range.startContainer) || !root.contains(range.endContainer)) return [];
  #|   const point = (node, offset) => {
  #|     const el = node.nodeType === 1 ? node : node.parentElement;
  #|     if (!el) return null;
  #|     let line = el.closest("[data-line]");
  #|     if (line && !root.contains(line)) line = null;
  #|     if (!line) {
  #|       // A boundary in the gutter or between the cells of a row belongs to
  #|       // the line element of that row.
  #|       const row = el.closest(".moonbit-line");
  #|       line = row && root.contains(row) ? row.querySelector("[data-line]") : null;
  #|     }
  #|     if (!line) return null;
  #|     const index = Number(line.getAttribute("data-line"));
  #|     if (!Number.isInteger(index) || index < 0) return null;
  #|     const whole = document.createRange();
  #|     whole.selectNodeContents(line);
  #|     const where = whole.comparePoint(node, offset);
  #|     if (where < 0) return [index, 0];
  #|     if (where > 0) return [index, (line.textContent || "").length];
  #|     const before = document.createRange();
  #|     before.setStart(line, 0);
  #|     before.setEnd(node, offset);
  #|     return [index, before.toString().length];
  #|   };
  #|   const start = point(range.startContainer, range.startOffset);
  #|   const end = point(range.endContainer, range.endOffset);
  #|   if (!start || !end) return [];
  #|   return [start[0], start[1], end[0], end[1]];
  #| }

///|
/// Reads the selection of the browser inside the Source view whose body has
/// the DOM id `root_id`. Gives the line (from 0) and the UTF-16 column of the
/// start and of the end. Gives `None` when there is no selection, when it is
/// empty, or when a boundary is outside the view.
pub fn read_source_selection(root_id : String) -> @ui.SourceSelectionPoints? {
  let raw = read_source_selection_js(root_id)
  guard raw.length() == 4 else { return None }
  Some(
    @ui.SourceSelectionPoints::of_columns(
      start_line=raw[0],
      start_column=raw[1],
      end_line=raw[2],
      end_column=raw[3],
    ),
  )
}

///|
/// A command that reads the selection of the Source view `root_id` and runs
/// the command that `on_read` gives for it. Use it as `on_selection_change`
/// of `@ui.source_view`.
pub fn read_source_selection_cmd(
  root_id : String,
  on_read : (@ui.SourceSelectionPoints?) -> @cmd.Cmd,
) -> @cmd.Cmd {
  @cmd.custom_cmd(scheduler => {
    scheduler.add(on_read(read_source_selection(root_id)))
  })
}

///|
/// Scrolls the first element of the mark `mark_id` of the Source view
/// `root_id` into the middle of the view, and puts the focus on it.
extern "js" fn show_source_mark_js(root_id : String, mark_id : String) -> Unit =
  #| (rootId, markId) => {
  #|   if (typeof document === "undefined") return;
  #|   const root = document.getElementById(rootId);
  #|   if (!root) return;
  #|   for (const el of root.querySelectorAll("[data-mark-id]")) {
  #|     if (el.getAttribute("data-mark-id") !== markId) continue;
  #|     el.scrollIntoView({ block: "center" });
  #|     if (el.hasAttribute("tabindex") && typeof el.focus === "function") {
  #|       el.focus({ preventScroll: true });
  #|     }
  #|     return;
  #|   }
  #| }

///|
/// A command that runs after the render and scrolls the Source view whose
/// body has the DOM id `root_id` to the mark `mark_id`.
pub fn show_source_mark_cmd(root_id : String, mark_id : String) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => show_source_mark_js(root_id, mark_id),
    kind=@cmd.after_render,
  )
}

///|
/// Scrolls the numbered source line `[data-line="<lineIndex>"]` inside the
/// Source view `root_id` (falling back to `document`) into view, honoring
/// `prefers-reduced-motion`.
extern "js" fn scroll_to_source_line_js(
  root_id : String,
  line_index : Int32,
) -> Unit =
  #| (rootId, lineIndex) => {
  #|   try {
  #|     if (typeof document === "undefined") return;
  #|     const scope = (rootId && document.getElementById(rootId)) || document;
  #|     const el = scope.querySelector('[data-line="' + String(lineIndex) + '"]');
  #|     if (el && typeof el.scrollIntoView === "function") {
  #|       let reduce = false;
  #|       if (typeof window !== "undefined" && typeof window.matchMedia === "function") {
  #|         try { reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches; } catch {}
  #|       }
  #|       el.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "center" });
  #|     }
  #|   } catch {}
  #| }

///|
/// Post-render command that scrolls a numbered source line inside the Source
/// view `root_id` into view.
pub fn scroll_to_source_line_cmd(
  line_index : Int32,
  root_id~ : String = @state.source_view_root_id,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => scroll_to_source_line_js(root_id, line_index),
    kind=@cmd.after_render,
  )
}
