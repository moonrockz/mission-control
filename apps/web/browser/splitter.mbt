// Imperative pointer-capture drag + double-click reset adapter for primary and
// secondary vertical sidebar splitters.

///|
extern "js" fn bind_vertical_splitter(
  id : String,
  css_var : String,
  target_selector : String,
  min_w : Int32,
  max_w : Int32,
  default_w : Int32,
  on_commit : (Int32) -> Unit,
) -> Unit =
  #| (id, cssVar, targetSelector, minW, maxW, defaultW, onCommit) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(id);
  #|   if (!el || el.dataset.mcBound === "1") return;
  #|   el.dataset.mcBound = "1";
  #|   let dragging = false;
  #|   let startX = 0;
  #|   let startW = defaultW;
  #|   let lastW = defaultW;
  #|   const clamp = (raw) => {
  #|     const vpMax = Math.max(minW, Math.min(maxW, (window.innerWidth || 1200) - 320));
  #|     return Math.max(minW, Math.min(vpMax, Math.round(raw)));
  #|   };
  #|   const apply = (px) => {
  #|     const root = el.closest(".mc-shell-root");
  #|     if (root) root.style.setProperty(cssVar, px + "px");
  #|     el.setAttribute("aria-valuenow", String(px));
  #|     el.setAttribute("aria-valuetext", px + "px");
  #|   };
  #|   el.addEventListener("pointerdown", (e) => {
  #|     if (e.button !== 0) return;
  #|     e.preventDefault();
  #|     const root = el.closest(".mc-shell-root");
  #|     const pane = root && root.querySelector(targetSelector);
  #|     startW = pane ? pane.getBoundingClientRect().width : defaultW;
  #|     lastW = clamp(startW);
  #|     startX = e.clientX;
  #|     dragging = true;
  #|     if (root) root.setAttribute("data-resizing", "true");
  #|     el.setAttribute("data-dragging", "true");
  #|     try { el.setPointerCapture(e.pointerId); } catch {}
  #|   });
  #|   el.addEventListener("pointermove", (e) => {
  #|     if (!dragging) return;
  #|     const next = clamp(startW + (e.clientX - startX));
  #|     if (next !== lastW) {
  #|       lastW = next;
  #|       apply(next);
  #|     }
  #|   });
  #|   const finish = (e) => {
  #|     if (!dragging) return;
  #|     dragging = false;
  #|     const root = el.closest(".mc-shell-root");
  #|     if (root) root.removeAttribute("data-resizing");
  #|     el.removeAttribute("data-dragging");
  #|     try { el.releasePointerCapture(e.pointerId); } catch {}
  #|     onCommit(lastW);
  #|   };
  #|   el.addEventListener("pointerup", finish);
  #|   el.addEventListener("pointercancel", finish);
  #|   el.addEventListener("dblclick", (e) => {
  #|     e.preventDefault();
  #|     const next = clamp(defaultW);
  #|     apply(next);
  #|     onCommit(next);
  #|   });
  #| }

///|
/// Post-render command that ensures both primary and secondary left splitters
/// have their pointer drag and double-click handlers bound whenever present.
pub fn sync_sidebar_splitter_cmd(emit : @cmd.Emit[@state.Msg]) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => {
      bind_vertical_splitter(
        @state.SidebarSplitterId,
        "--rui-sidebar-width",
        "[data-slot=\"sidebar-shell\"]",
        @state.min_sidebar_width,
        @state.max_sidebar_width,
        @state.default_sidebar_width,
        px => {
          scheduler.add(
            emit(@state.SidebarResized(@state.SidebarWidth::clamped(px))),
          )
        },
      )
      bind_vertical_splitter(
        @state.SecondarySplitterId,
        "--mc-secondary-width",
        ".mc-review-outline",
        @state.min_secondary_width,
        @state.max_secondary_width,
        @state.default_secondary_width,
        px => {
          scheduler.add(
            emit(
              @state.SecondarySidebarResized(
                @state.SecondarySidebarWidth::clamped(px),
              ),
            ),
          )
        },
      )
    },
    kind=@cmd.after_render,
  )
}
