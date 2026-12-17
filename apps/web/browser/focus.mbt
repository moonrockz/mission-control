///|
/// Firefox can leave a partly visible button clipped after Tab. Scroll
/// only the navigation strip, even if the workspace has its own scroll.
pub extern "js" fn reveal_strip_focus() -> Unit =
  #| () => {
  #|   document.addEventListener("focusin", ({target}) => {
  #|     if (!target.matches?.(".mc-strip-item:focus-visible")) return;
  #|     const strip = target.closest(".mc-strip");
  #|     if (!strip) return;
  #|     const frame = strip.getBoundingClientRect();
  #|     const item = target.getBoundingClientRect();
  #|     if (item.top < frame.top) strip.scrollTop -= Math.ceil(frame.top - item.top);
  #|     else if (item.bottom > frame.bottom) strip.scrollTop += Math.ceil(item.bottom - frame.bottom);
  #|   });
  #| }

///|
extern "js" fn visible_chunk() -> Int32 =
  #| () => {
  #|   const frame = document.getElementById("mc-reading-scroll");
  #|   if (!frame) return 0;
  #|   const top = frame.getBoundingClientRect().top + 4;
  #|   const nodes = frame.querySelectorAll("[data-chunk]");
  #|   for (const el of nodes) {
  #|     if (el.getBoundingClientRect().bottom > top) return Number(el.dataset.chunk);
  #|   }
  #|   return Number(nodes[nodes.length-1]?.dataset.chunk || 0);
  #| }

///|
/// Resolve the viewport at the time the user activates Read aloud.
pub fn visible_passage() -> @ui.ChunkIndex {
  @ui.ChunkIndex::of_int(visible_chunk()).unwrap_or(@ui.ChunkIndex::zero())
}

///|
// Capture the current surface before Rabbita patches it. Keep separate
// snapshots so leaving Reading cannot overwrite the Workspace snapshot.
extern "js" fn capture_layout(before : String, after : String) -> () -> Unit =
  #| (before, after) => {
  #|   const root = typeof document === "undefined" ? null : document.querySelector(".mc-shell-root");
  #|   if (!root) return () => {};
  #|   const entering = after === "reading" || before === "workspace";
  #|   const key = root.dataset.document;
  #|   const places = [];
  #|   if (entering) {
  #|     for (const selector of [".mc-shell-main", ".mc-shell-workbench", ".mc-perspective-stage", ".mc-perspective-stage > *", ".mc-plan-scroll", ".mc-review-canvas", ".mc-code-viewer-body", ".mc-work-area [data-slot=sidebar-content]"]) {
  #|       root.querySelectorAll(selector).forEach((node,index) => {
  #|         places.push({selector,index,x:node.scrollLeft,y:node.scrollTop});
  #|       });
  #|     }
  #|   }
  #|   return () => {
  #|     const history = root.mcLayoutHistory ??= new Map();
  #|     if (entering) history.set(before,{key,places});
  #|     const prior = entering ? null : history.get(after);
  #|     if (prior) {
  #|       history.delete(after);
  #|       if (prior.key === root.dataset.document) {
  #|         for (const {selector,index,x,y} of prior.places) {
  #|           root.querySelectorAll(selector)[index]?.scrollTo(x,y);
  #|         }
  #|       }
  #|     }
  #|     if (root.querySelector("[data-agent-drawer=open]") && after === "workspace") {
  #|       if (root.querySelector(".mc-agent-drawer-sheet")) {
  #|         document.getElementById("mc-agent-drawer-heading")?.focus({preventScroll:true});
  #|         return;
  #|       }
  #|       if (document.activeElement?.closest("[data-agent-drawer=open]")) return;
  #|     }
  #|     const fallback = after === "reading" ? "mc-reading-scroll" : before === "reading" ? "mc-enter-reading" : "mc-zen";
  #|     (document.getElementById(fallback) || document.getElementById("mc-zen"))?.focus({preventScroll:true});
  #|   };
  #| }

///|
extern "js" fn sync_reader() -> Unit =
  #| () => {
  #|   const root = typeof document === "undefined" ? null : document.querySelector(".mc-shell-root");
  #|   if (!root) return;
  #|   const reader = root.querySelector(".mc-reader");
  #|   const scroll = reader?.querySelector("#mc-reading-scroll");
  #|   if (root.mcReader?.scroll !== scroll || root.mcReader?.key !== reader?.dataset.document) {
  #|     root.mcReader?.dispose();
  #|     delete root.mcReader;
  #|     if (!scroll) return;
  #|     const bar = reader.querySelector(".mc-reader-progress");
  #|     const percent = reader.querySelector("#mc-reading-percent");
  #|     let previous = -1;
  #|     const update = () => {
  #|       const range = scroll.scrollHeight - scroll.clientHeight;
  #|       const value = range <= 1 ? 100 : Math.min(100,Math.max(0,Math.round(100 * scroll.scrollTop / range)));
  #|       if (value === previous) return;
  #|       previous = value;
  #|       bar.style.setProperty("--progress",value+"%");
  #|       bar.setAttribute("aria-valuenow",String(value));
  #|       percent.textContent = value+"%";
  #|     };
  #|     const toc = reader.querySelector("#mc-reading-toc");
  #|     const jump = event => {
  #|       const button = event.target.closest("button");
  #|       if (!button || button.hasAttribute("popovertarget")) return;
  #|       toc.hidePopover();
  #|       if (button.dataset.jump) document.getElementById(button.dataset.jump)?.scrollIntoView({block:"start"});
  #|       scroll.focus({preventScroll:true});
  #|     };
  #|     toc.addEventListener("click",jump);
  #|     scroll.addEventListener("scroll",update,{passive:true});
  #|     const observer = new ResizeObserver(update);
  #|     observer.observe(scroll);
  #|     observer.observe(scroll.firstElementChild);
  #|     scroll.scrollTop = 0;
  #|     scroll.focus({preventScroll:true});
  #|     update();
  #|     root.mcReader = {key:reader.dataset.document,scroll,dispose() {
  #|       observer.disconnect();
  #|       scroll.removeEventListener("scroll", update);
  #|       toc.removeEventListener("click",jump);
  #|     }};
  #|   }
  #|   const spoken = scroll?.querySelector(".mc-spoken");
  #|   if (spoken && spoken !== root.mcReader.spoken) spoken.scrollIntoView({block:"nearest"});
  #|   if (root.mcReader) root.mcReader.spoken = spoken;
  #| }

///|
/// Restore work and synchronize progress only after the new layout is mounted.
pub fn focus_layout_cmd(
  before : @state.FocusMode,
  after : @state.FocusMode,
) -> @cmd.Cmd {
  let apply = if before == after {
    () => ()
  } else {
    capture_layout(before.name(), after.name())
  }
  @cmd.custom_cmd(
    _ => {
      apply()
      sync_reader()
    },
    kind=@cmd.after_render,
  )
}
