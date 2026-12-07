// Imperative browser host adapter for rendered diagrams: zoom measurement,
// Fullscreen API, CSP-isolated standalone tab launch, and drag/keyboard pan.

///|
/// Measures the actual rendered zoom percentage of a diagram `<img>` relative to
/// its intrinsic SVG width so `+` / `−` from `Fit` step from the real visual
/// scale rather than jumping relative to 100%.
extern "js" fn measured_diagram_zoom_percent(
  img_id : String,
  nat_w : Double,
) -> Int32 =
  #| (imgId, natW) => {
  #|   if (typeof document === "undefined" || !(natW > 0)) return 100;
  #|   const el = document.getElementById(imgId);
  #|   if (!el) return 100;
  #|   const rect = el.getBoundingClientRect();
  #|   if (!(rect.width > 0)) return 100;
  #|   return Math.max(1, Math.round((rect.width / natW) * 100));
  #| }

///|
/// Toggles browser Fullscreen API synchronously on the target element ID.
extern "js" fn toggle_fullscreen_element(el_id : String) -> Unit =
  #| (elId) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(elId);
  #|   if (!el) return;
  #|   const fsEl = document.fullscreenElement || document.webkitFullscreenElement;
  #|   if (fsEl === el) {
  #|     const exit = document.exitFullscreen || document.webkitExitFullscreen;
  #|     if (exit) { try { exit.call(document); } catch {} }
  #|     return;
  #|   }
  #|   const req = el.requestFullscreen || el.webkitRequestFullscreen;
  #|   if (req) { try { req.call(el); } catch {} }
  #| }

///|
/// Opens a CSP-isolated HTML wrapper containing the SVG `data:` image in a new
/// browser tab and schedules `URL.revokeObjectURL` cleanup.
extern "js" fn open_diagram_tab_html_js(html : String) -> Unit =
  #| (html) => {
  #|   if (typeof Blob === "undefined" || typeof URL === "undefined" || typeof document === "undefined") return;
  #|   try {
  #|     const blob = new Blob([html], { type: "text/html;charset=utf-8" });
  #|     const url = URL.createObjectURL(blob);
  #|     const a = document.createElement("a");
  #|     a.href = url;
  #|     a.target = "_blank";
  #|     a.rel = "noopener noreferrer";
  #|     a.style.display = "none";
  #|     document.body.appendChild(a);
  #|     a.click();
  #|     a.remove();
  #|     setTimeout(() => { try { URL.revokeObjectURL(url); } catch {} }, 60000);
  #|   } catch {}
  #| }

///|
/// Binds mouse drag-to-pan and keyboard spatial navigation to every rendered
/// diagram viewport (`[data-diagram-pan="true"]`) after each render.
extern "js" fn bind_diagram_pan_canvases(
  handle_key : (
    String,
    Bool,
    Bool,
    Bool,
    Bool,
    Int32,
    Int32,
    (Int32, Int32, Int32) -> Unit,
  ) -> Unit,
) -> Unit =
  #| (handleKey) => {
  #|   if (typeof document === "undefined") return;
  #|   const updatePannable = (el) => {
  #|     if (el.getAttribute("data-diagram-pan") !== "true") return false;
  #|     const canPan =
  #|       el.scrollWidth > el.clientWidth + 1 ||
  #|       el.scrollHeight > el.clientHeight + 1;
  #|     el.dataset.pannable = canPan ? "true" : "false";
  #|     return canPan;
  #|   };
  #|   const canvases = document.querySelectorAll('[data-diagram-pan="true"]');
  #|   for (const el of canvases) {
  #|     updatePannable(el);
  #|     if (typeof requestAnimationFrame === "function") {
  #|       requestAnimationFrame(() => updatePannable(el));
  #|     }
  #|     if (el._mcPanBound) continue;
  #|     el._mcPanBound = true;
  #|     let dragging = false;
  #|     let moved = false;
  #|     let pointerId = null;
  #|     let startX = 0;
  #|     let startY = 0;
  #|     let startLeft = 0;
  #|     let startTop = 0;
  #|     const endDrag = () => {
  #|       if (!dragging) return;
  #|       dragging = false;
  #|       if (moved) {
  #|         el._mcSuppressClick = true;
  #|         setTimeout(() => { el._mcSuppressClick = false; }, 0);
  #|       }
  #|       moved = false;
  #|       delete el.dataset.panning;
  #|       if (pointerId !== null) {
  #|         try { el.releasePointerCapture(pointerId); } catch {}
  #|         pointerId = null;
  #|       }
  #|     };
  #|     el.addEventListener("pointerenter", () => updatePannable(el));
  #|     el.addEventListener("load", () => updatePannable(el), true);
  #|     el.addEventListener("click", (e) => {
  #|       if (el._mcSuppressClick) {
  #|         el._mcSuppressClick = false;
  #|         e.preventDefault();
  #|         e.stopPropagation();
  #|       }
  #|     }, true);
  #|     el.addEventListener("pointerdown", (e) => {
  #|       if (el.getAttribute("data-diagram-pan") !== "true") return;
  #|       if (e.button !== 0) return;
  #|       if (!updatePannable(el)) return;
  #|       dragging = true;
  #|       moved = false;
  #|       pointerId = e.pointerId;
  #|       startX = e.clientX;
  #|       startY = e.clientY;
  #|       startLeft = el.scrollLeft;
  #|       startTop = el.scrollTop;
  #|     });
  #|     el.addEventListener("pointermove", (e) => {
  #|       if (!dragging || e.pointerId !== pointerId) return;
  #|       const dx = e.clientX - startX;
  #|       const dy = e.clientY - startY;
  #|       if (!moved && Math.hypot(dx, dy) > 4) {
  #|         moved = true;
  #|         el.dataset.panning = "true";
  #|         try { el.setPointerCapture(pointerId); } catch {}
  #|         try { el.focus({ preventScroll: true }); } catch {}
  #|       }
  #|       if (moved) {
  #|         el.scrollLeft = startLeft - dx;
  #|         el.scrollTop = startTop - dy;
  #|       }
  #|     });
  #|     el.addEventListener("pointerup", endDrag);
  #|     el.addEventListener("pointercancel", endDrag);
  #|     el.addEventListener("keydown", (e) => {
  #|       if (el.getAttribute("data-diagram-pan") !== "true") return;
  #|       const target = e.target;
  #|       if (target && target.tagName && /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName)) {
  #|         return;
  #|       }
  #|       handleKey(
  #|         e.key,
  #|         !!e.shiftKey,
  #|         !!e.ctrlKey,
  #|         !!e.metaKey,
  #|         !!e.altKey,
  #|         Math.max(1, Math.round(el.clientWidth || 400)),
  #|         Math.max(1, Math.round(el.clientHeight || 300)),
  #|         (kind, dx, dy) => {
  #|           if (kind === 0) return;
  #|           e.preventDefault();
  #|           if (kind === 1) {
  #|             el.scrollLeft += dx;
  #|             el.scrollTop += dy;
  #|           } else if (kind === 2) {
  #|             el.scrollLeft = 0;
  #|             el.scrollTop = 0;
  #|           } else if (kind === 3) {
  #|             el.scrollLeft = Math.max(0, el.scrollWidth - el.clientWidth);
  #|             el.scrollTop = Math.max(0, el.scrollHeight - el.clientHeight);
  #|           } else {
  #|             const host = el.closest(".mc-diagram-card, .mc-diagram-overlay-panel");
  #|             if (!host) return;
  #|             const label =
  #|               kind === 4
  #|                 ? "Zoom in diagram"
  #|                 : kind === 5
  #|                   ? "Zoom out diagram"
  #|                   : "Fit diagram to panel";
  #|             host.querySelector(`[aria-label="${label}"]`)?.click();
  #|           }
  #|         },
  #|       );
  #|     });
  #|   }
  #| }

///|
/// Builds the live browser `@diagrams.DiagramHost` wiring zoom measurement,
/// fullscreen toggling, standalone tab opening, and clipboard copy.
pub fn diagram_host() -> @diagrams.DiagramHost {
  @diagrams.DiagramHost(
    on_step_zoom_in=(img_id, nat_w, emit_zoom) => {
      @cmd.custom_cmd(scheduler => {
        let pct = measured_diagram_zoom_percent(img_id, nat_w)
        scheduler.add(emit_zoom(@diagrams.DiagramZoom::step_in_from(pct)))
      })
    },
    on_step_zoom_out=(img_id, nat_w, emit_zoom) => {
      @cmd.custom_cmd(scheduler => {
        let pct = measured_diagram_zoom_percent(img_id, nat_w)
        scheduler.add(emit_zoom(@diagrams.DiagramZoom::step_out_from(pct)))
      })
    },
    on_toggle_fullscreen=el_id => {
      @cmd.custom_cmd(_ => toggle_fullscreen_element(el_id))
    },
    on_open_tab=html => @cmd.custom_cmd(_ => open_diagram_tab_html_js(html)),
    on_copy=(text, btn_id) => @cmd.custom_cmd(_ => copy_code_text(text, btn_id)),
  )
}

///|
fn dispatch_pan_action_for_js(
  key : String,
  shift : Bool,
  ctrl : Bool,
  meta : Bool,
  alt : Bool,
  view_w : Int32,
  view_h : Int32,
  apply : (Int32, Int32, Int32) -> Unit,
) -> Unit {
  match
    @diagrams.DiagramPanAction::of_key(
      key~,
      shift~,
      ctrl~,
      meta~,
      alt~,
      view_w~,
      view_h~,
    ) {
    None => apply(0, 0, 0)
    Some(PanBy(dx, dy)) => apply(1, dx, dy)
    Some(PanToStart) => apply(2, 0, 0)
    Some(PanToEnd) => apply(3, 0, 0)
    Some(TriggerZoomIn) => apply(4, 0, 0)
    Some(TriggerZoomOut) => apply(5, 0, 0)
    Some(TriggerFit) => apply(6, 0, 0)
  }
}

///|
/// Post-render command that binds mouse drag-to-pan and keyboard navigation
/// listeners to every visible diagram canvas.
pub fn sync_diagram_pan_cmd() -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => bind_diagram_pan_canvases(dispatch_pan_action_for_js),
    kind=@cmd.after_render,
  )
}
