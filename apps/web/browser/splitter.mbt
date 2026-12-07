// Imperative pointer-capture drag + double-click reset adapter for primary and
// secondary vertical sidebar splitters. The pane of a splitter is at its left or at
// its right, and a drag away from the pane makes the pane wider.

///|
extern "js" fn bind_vertical_splitter(
  id : String,
  css_var : String,
  target_selector : String,
  min_w : Int32,
  max_w : Int32,
  default_w : Int32,
  pane_after : Bool,
  on_commit : (Int32) -> Unit,
) -> Unit =
  #| (id, cssVar, targetSelector, minW, maxW, defaultW, paneAfter, onCommit) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(id);
  #|   if (!el) return;
  #|   const bound = el._mcSplittersBound || (el._mcSplittersBound = Object.create(null));
  #|   if (bound[id]) return;
  #|   bound[id] = true;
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
  #|     if (el.id !== id) return;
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
  #|     if (!dragging || el.id !== id) return;
  #|     const moved = e.clientX - startX;
  #|     const side = el.getAttribute("data-pane-side");
  #|     const isAfter = side === "before" ? false : side === "after" ? true : paneAfter;
  #|     const next = clamp(isAfter ? startW - moved : startW + moved);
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
  #|     if (el.id === id) onCommit(lastW);
  #|   };
  #|   el.addEventListener("pointerup", finish);
  #|   el.addEventListener("pointercancel", finish);
  #|   el.addEventListener("dblclick", (e) => {
  #|     if (el.id !== id) return;
  #|     e.preventDefault();
  #|     const next = clamp(defaultW);
  #|     apply(next);
  #|     onCommit(next);
  #|   });
  #| }

///|
/// Post-render command that ensures both primary and secondary sidebar splitters
/// have their pointer drag and double-click handlers bound whenever present. The
/// primary sidebar is at the left of its splitter, and the secondary one at the right.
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
        false,
        px => {
          scheduler.add(
            emit(@state.SidebarResized(@state.SidebarWidth::clamped(px))),
          )
        },
      )
      bind_vertical_splitter(
        @state.NavigationSplitterId,
        "--mc-nav-width",
        ".mc-dock-navigation",
        @state.min_navigation_width,
        @state.max_navigation_width,
        @state.default_navigation_width,
        false,
        px => {
          scheduler.add(
            emit(
              @state.NavigationPaneResized(
                @state.NavigationPaneWidth::clamped(px),
              ),
            ),
          )
        },
      )
      bind_vertical_splitter(
        @state.InspectorSplitterId,
        "--mc-inspector-width",
        ".mc-dock-inspector",
        @state.min_inspector_width,
        @state.max_inspector_width,
        @state.default_inspector_width,
        true,
        px => {
          scheduler.add(
            emit(@state.InspectorResized(@state.InspectorWidth::clamped(px))),
          )
        },
      )
      bind_vertical_splitter(
        @state.SecondarySplitterId,
        "--mc-secondary-width",
        ".mc-secondary-sidebar",
        @state.min_secondary_width,
        @state.max_secondary_width,
        @state.default_secondary_width,
        true,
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

///|
extern "js" fn bind_horizontal_splitter(
  id : String,
  css_var : String,
  target_selector : String,
  min_h : Int32,
  max_h : Int32,
  default_h : Int32,
  on_commit : (Int32) -> Unit,
  on_reset : () -> Unit,
) -> Unit =
  #| (id, cssVar, targetSelector, minH, maxH, defaultH, onCommit, onReset) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(id);
  #|   if (!el) return;
  #|   const bound = el._mcSplittersBound || (el._mcSplittersBound = Object.create(null));
  #|   if (bound[id]) return;
  #|   bound[id] = true;
  #|   let dragging = false;
  #|   let moved = false;
  #|   let applied = false;
  #|   let startY = 0;
  #|   let startH = defaultH;
  #|   let lastH = defaultH;
  #|   let wasMaximized = false;
  #|   const clamp = (raw) => {
  #|     const vpMax = Math.max(minH, Math.min(maxH, Math.floor((window.innerHeight || 900) * 0.75)));
  #|     return Math.max(minH, Math.min(vpMax, Math.round(raw)));
  #|   };
  #|   const apply = (px) => {
  #|     const root = el.closest(".mc-shell-root");
  #|     if (root) root.style.setProperty(cssVar, px + "px");
  #|     el.setAttribute("aria-valuenow", String(px));
  #|     el.setAttribute("aria-valuetext", px + "px");
  #|   };
  #|   el.addEventListener("pointerdown", (e) => {
  #|     if (el.id !== id) return;
  #|     if (e.button !== 0) return;
  #|     e.preventDefault();
  #|     const root = el.closest(".mc-shell-root");
  #|     const pane = root && root.querySelector(targetSelector);
  #|     startH = pane ? pane.getBoundingClientRect().height : defaultH;
  #|     wasMaximized = !!(pane && pane.dataset.maximized === "true");
  #|     lastH = clamp(startH);
  #|     startY = e.clientY;
  #|     moved = false;
  #|     applied = false;
  #|     dragging = true;
  #|     if (root) root.setAttribute("data-resizing-y", "true");
  #|     el.setAttribute("data-dragging", "true");
  #|     try { el.setPointerCapture(e.pointerId); } catch {}
  #|   });
  #|   el.addEventListener("pointermove", (e) => {
  #|     if (!dragging || el.id !== id) return;
  #|     const dy = startY - e.clientY;
  #|     if (!moved && Math.abs(dy) < 2) return;
  #|     moved = true;
  #|     const root = el.closest(".mc-shell-root");
  #|     const pane = root && root.querySelector(targetSelector);
  #|     if (wasMaximized && pane) {
  #|       pane.classList.remove("mc-diag-maximized");
  #|       pane.removeAttribute("data-maximized");
  #|       wasMaximized = false;
  #|     }
  #|     const next = clamp(startH + dy);
  #|     if (!applied || next !== lastH) {
  #|       lastH = next;
  #|       applied = true;
  #|       apply(next);
  #|     }
  #|   });
  #|   const finish = (e) => {
  #|     if (!dragging) return;
  #|     dragging = false;
  #|     const root = el.closest(".mc-shell-root");
  #|     if (root) root.removeAttribute("data-resizing-y");
  #|     el.removeAttribute("data-dragging");
  #|     try { el.releasePointerCapture(e.pointerId); } catch {}
  #|     if (moved && el.id === id) {
  #|       onCommit(lastH);
  #|     }
  #|   };
  #|   el.addEventListener("pointerup", finish);
  #|   el.addEventListener("pointercancel", finish);
  #|   el.addEventListener("dblclick", (e) => {
  #|     if (el.id !== id) return;
  #|     e.preventDefault();
  #|     const next = clamp(defaultH);
  #|     apply(next);
  #|     onReset();
  #|   });
  #| }

///|
/// Post-render command that ensures the Diagnostics Monitor horizontal splitter
/// has its pointer drag and double-click reset handlers bound whenever open.
pub fn sync_diagnostics_splitter_cmd(emit : @cmd.Emit[@state.Msg]) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => {
      bind_horizontal_splitter(
        @state.DiagnosticsSplitterId,
        "--mc-diag-h",
        "#mc-diagnostics-drawer",
        @state.min_diagnostics_height,
        @state.max_diagnostics_height,
        @state.default_diagnostics_height,
        px => {
          scheduler.add(
            emit(
              @state.DiagnosticsResized(@state.DiagnosticsHeight::clamped(px)),
            ),
          )
        },
        () => scheduler.add(emit(@state.DiagnosticsHeightReset)),
      )
    },
    kind=@cmd.after_render,
  )
}
