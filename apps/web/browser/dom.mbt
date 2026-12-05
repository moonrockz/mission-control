// Imperative browser DOM, localStorage, focus/scroll, clipboard, file picker,
// dialog, navigation, and token redemption adapters.

///|
/// The HTTP origin of the loaded page (e.g. `http://127.0.0.1:3090`).
pub extern "js" fn page_origin() -> String =
  #| () => (typeof location !== "undefined" ? location.origin : "")

///|
/// The `data-surface` attribute on `<html>`, or empty string.
pub extern "js" fn surface_mark() -> String =
  #| () => (typeof document !== "undefined" ? (document.documentElement.dataset.surface ?? "") : "")

///|
/// The `data-instance` attribute on `<html>`, or empty string.
pub extern "js" fn instance_mark() -> String =
  #| () => (typeof document !== "undefined" ? (document.documentElement.dataset.instance ?? "") : "")

///|
/// Returns true on macOS or Apple platforms that use Command-based shortcuts.
pub extern "js" fn is_mac() -> Bool =
  #| () => (typeof navigator !== "undefined" ? /^(Mac|iP)/.test(navigator.platform) : false)

///|
extern "js" fn page_icon_href_raw() -> String =
  #| () => (typeof document !== "undefined" ? (document.querySelector('link[rel="icon"]')?.getAttribute("href") ?? "") : "")

///|
/// Reads the page favicon URL once at startup, returning `None` when absent.
pub fn read_page_icon_href() -> String? {
  let href = page_icon_href_raw()
  if href.is_empty() {
    None
  } else {
    Some(href)
  }
}

///|
extern "js" fn is_wide() -> Bool =
  #| () => (typeof matchMedia === "function" ? matchMedia("(min-width:48rem)").matches : true)

///|
/// Measures whether the browser viewport currently has space for the desktop
/// primary sidebar (matching the `48rem` breakpoint in `page_styles`).
pub fn window_size() -> @state.WindowSize {
  if is_wide() {
    Wide
  } else {
    Small
  }
}

///|
/// Reads a value from `localStorage`, returning empty string if absent or blocked.
pub extern "js" fn stored_text(key : String) -> String =
  #| (key) => {
  #|   try { return localStorage.getItem(key) ?? ""; }
  #|   catch { return ""; }
  #| }

///|
/// Persists a value in `localStorage`, ignoring storage quota/privacy errors.
pub extern "js" fn store_text(key : String, text : String) -> Unit =
  #| (key, text) => { try { localStorage.setItem(key, text); } catch {} }

///|
extern "js" fn focus_element_js(id : String) -> Unit =
  #| (id) => { if (typeof document !== "undefined") document.getElementById(id)?.focus(); }

///|
extern "js" fn focus_element_or_fallback_js(
  id : String,
  fallback : String,
) -> Unit =
  #| (id, fallback) => {
  #|   if (typeof document === "undefined") return;
  #|   const target = document.getElementById(id) ?? document.getElementById(fallback);
  #|   target?.focus({ preventScroll: true });
  #| }

///|
extern "js" fn show_element_js(id : String) -> Unit =
  #| (id) => { if (typeof document !== "undefined") document.getElementById(id)?.scrollIntoView({ block: "nearest" }); }

///|
extern "js" fn keep_focus_in_js(id : String) -> Unit =
  #| (id) => {
  #|   if (typeof document === "undefined") return;
  #|   const at = document.activeElement;
  #|   if (!at || at === document.body || at.closest("[inert]")) {
  #|     document.getElementById(id)?.focus({ preventScroll: true });
  #|   }
  #| }

///|
/// Copies text to the clipboard and briefly flashes the triggering button label
/// to `"Copied"`.
pub extern "js" fn copy_code_text(text : String, btn_id : String) -> Unit =
  #| (text, btnId) => {
  #|   if (typeof document === "undefined" || typeof navigator === "undefined") return;
  #|   const flash = () => {
  #|     const el = document.getElementById(btnId);
  #|     if (!el) return;
  #|     const prev = el.dataset.prevLabel || el.textContent || "Copy";
  #|     el.dataset.prevLabel = prev;
  #|     el.textContent = "Copied";
  #|     clearTimeout(el._mcCopyTimer);
  #|     el._mcCopyTimer = setTimeout(() => { el.textContent = prev; }, 1400);
  #|   };
  #|   if (navigator.clipboard && navigator.clipboard.writeText) {
  #|     navigator.clipboard.writeText(text).then(flash).catch(() => {});
  #|   }
  #| }

///|
/// Opens a browser file input for raster brand images and invokes `on_data` with
/// the uploaded `data:image/...` URL.
pub extern "js" fn pick_brand_image_file(on_data : (String) -> Unit) -> Unit =
  #| (onData) => {
  #|   if (typeof document === "undefined") return;
  #|   const input = document.createElement("input");
  #|   input.type = "file";
  #|   input.accept = "image/png,image/jpeg,image/webp,image/gif";
  #|   input.onchange = () => {
  #|     const file = input.files?.[0];
  #|     if (!file) return;
  #|     const reader = new FileReader();
  #|     reader.onload = () => {
  #|       if (typeof reader.result === "string") onData(reader.result);
  #|     };
  #|     reader.readAsDataURL(file);
  #|   };
  #|   input.click();
  #| }

///|
/// Redeems an access code or token against `POST /session/redeem`, storing the
/// returned view key and reloading the current tab on success.
pub extern "js" fn redeem_token_js(
  token : String,
  on_error : (String) -> Unit,
) -> Unit =
  #| (token, onError) => {
  #|   if (typeof fetch !== "function") return;
  #|   fetch("/session/redeem", {
  #|     method: "POST",
  #|     credentials: "same-origin",
  #|     headers: { "X-Mission-Control-Token": token },
  #|   })
  #|     .then(async (res) => {
  #|       let data = null;
  #|       try { data = await res.json(); } catch {}
  #|       if (res.ok && data && typeof data.key === "string" && data.key.length > 0) {
  #|         try { localStorage.setItem("mission-control-view-key", data.key); } catch {}
  #|         location.reload();
  #|         return;
  #|       }
  #|       const msg = (data && typeof data.error === "string" && data.error.length > 0)
  #|         ? data.error
  #|         : "Could not reconnect (HTTP " + res.status + ").";
  #|       onError(msg);
  #|     })
  #|     .catch(() => {
  #|       onError("Could not reach Mission Control at this address. Make sure the server is running, or paste a full launch link.");
  #|     });
  #| }

///|
/// Navigates the tab to a validated local loopback Mission Control launch URL.
extern "js" fn navigate_to_url_js(url : String) -> Unit =
  #| (url) => { if (typeof location !== "undefined") location.assign(url); }

///|
/// Command that navigates the tab to a validated `@state.LocalLaunchUrl`.
pub fn navigate_to_local_url_cmd(url : @state.LocalLaunchUrl) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => navigate_to_url_js(url.as_str()))
}

///|
/// Post-render command that focuses an element by DOM ID.
pub fn focus_element_cmd(id : String) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => focus_element_js(id), kind=@cmd.after_render)
}

///|
/// Post-render command that focuses `id` or falls back to `fallback`.
pub fn focus_element_or_fallback_cmd(
  id : String,
  fallback : String,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => focus_element_or_fallback_js(id, fallback),
    kind=@cmd.after_render,
  )
}

///|
/// Post-render command that scrolls an element into view only if off-screen.
pub fn show_element_cmd(id : String) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => show_element_js(id), kind=@cmd.after_render)
}

///|
/// Post-render command that moves focus to `id` if focus was lost or landed on
/// an inert container.
pub fn keep_focus_cmd(id : String) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => keep_focus_in_js(id), kind=@cmd.after_render)
}

///|
/// Opens a `<dialog>` element by ID.
pub fn show_dialog_cmd(id : String) -> @cmd.Cmd {
  @dialog.show(id)
}

///|
/// Closes a `<dialog>` element by ID.
pub fn hide_dialog_cmd(id : String) -> @cmd.Cmd {
  @dialog.close(id)
}

///|
/// Pushes a new URL hash fragment into browser history.
pub fn push_hash_cmd(hash : String) -> @cmd.Cmd {
  @nav.push_url(hash)
}

///|
/// Replaces the current URL hash fragment without adding a history entry.
pub fn replace_hash_cmd(hash : String) -> @cmd.Cmd {
  @nav.replace_url(hash)
}

///|
extern "js" fn bind_sidebar_hover_js(
  hover_active : Bool,
  on_show : (String, String, String, Int32, Int32) -> Unit,
  on_clear : () -> Unit,
) -> Unit =
  #| (hoverActive, onShow, onClear) => {
  #|   if (typeof document === "undefined") return;
  #|   const nodes = document.querySelectorAll('[data-mc-sidebar-hover="true"]');
  #|   for (const el of nodes) {
  #|     if (!hoverActive) {
  #|       el._mcLastHover = "";
  #|     }
  #|     if (el._mcHoverBound) continue;
  #|     el._mcHoverBound = true;
  #|     el._mcLastHover = "";
  #|     const clear = () => {
  #|       if (el._mcLastHover) {
  #|         el._mcLastHover = "";
  #|         onClear();
  #|       }
  #|     };
  #|     const showFor = (target) => {
  #|       const wrap = target && target.closest ? target.closest(".mc-card-wrap[data-hover-kind]") : null;
  #|       if (!wrap || !el.contains(wrap)) {
  #|         clear();
  #|         return;
  #|       }
  #|       const kind = wrap.dataset.hoverKind || "";
  #|       const projectId = wrap.dataset.projectId || "";
  #|       const workspaceId = wrap.dataset.workspaceId || "";
  #|       const cardRect = wrap.getBoundingClientRect();
  #|       const aside = wrap.closest("[data-sidebar], aside") || el;
  #|       const asideRect = aside.getBoundingClientRect();
  #|       const left = Math.max(12, Math.round(asideRect.right + 8));
  #|       const maxTop = Math.max(12, window.innerHeight - 230);
  #|       const top = Math.max(12, Math.min(Math.round(cardRect.top), maxTop));
  #|       const key = `${kind}|${projectId}|${workspaceId}|${top}|${left}`;
  #|       if (el._mcLastHover === key) return;
  #|       el._mcLastHover = key;
  #|       onShow(kind, projectId, workspaceId, top, left);
  #|     };
  #|     el.addEventListener("pointerover", (e) => showFor(e.target));
  #|     el.addEventListener("focusin", (e) => showFor(e.target));
  #|     el.addEventListener("pointerleave", () => clear());
  #|     el.addEventListener("focusout", (e) => {
  #|       if (!e.relatedTarget || !el.contains(e.relatedTarget)) clear();
  #|     });
  #|     const scroller = el.closest('[data-slot="sidebar-content"]') || el;
  #|     scroller.addEventListener("scroll", () => clear(), { passive: true });
  #|   }
  #| }

///|
/// Post-render command binding delegated hover/focus viewport measurements for
/// primary sidebar cards so the floating detail popover renders outside the
/// sidebar scroll container without clipping. Synchronizes cached hover state
/// when `hover_active` is `false` (e.g. after Escape or dialog dismissal).
pub fn sync_sidebar_hover_cmd(
  emit : @cmd.Emit[@state.Msg],
  hover_active~ : Bool = false,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => {
      bind_sidebar_hover_js(
        hover_active,
        (kind, project_raw, workspace_raw, top_px, left_px) => {
          let target : @state.SidebarHoverTarget? = match kind {
            "project" =>
              Some(@state.HoveredProject(@app.ProjectId(project_raw))) catch {
                _ => None
              }
            "workspace" =>
              Some(
                @state.HoveredWorkspace(
                  @app.ProjectId(project_raw),
                  @app.WorkspaceId(workspace_raw),
                ),
              ) catch {
                _ => None
              }
            _ => None
          }
          if target is Some(t) {
            scheduler.add(
              emit(@state.SidebarHoverShown({ target: t, top_px, left_px, })),
            )
          }
        },
        () => scheduler.add(emit(@state.SidebarHoverCleared)),
      )
    },
    kind=@cmd.after_render,
  )
}
