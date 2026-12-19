// Imperative browser DOM, localStorage, focus/scroll, clipboard, file picker,
// dialog, navigation, and token redemption adapters.

///|
/// Current browser wall-clock time in milliseconds since the Unix epoch.
extern "js" fn wall_clock_millis_js() -> Double =
  #| () => Date.now()

///|
/// Current browser wall-clock time as `@app.UnixMillis`.
pub fn now_millis() -> @app.UnixMillis {
  let ms = wall_clock_millis_js().to_int64()
  @app.UnixMillis(if ms < 0L { 0L } else { ms }) catch {
    _ => @app.UnixMillis::zero()
  }
}

///|
/// The difference between the local time of the browser and UTC now, in minutes.
extern "js" fn utc_offset_minutes_js() -> Int32 =
  #| () => -new Date().getTimezoneOffset()

///|
/// The offset of the local time of the browser now, or UTC when the browser
/// gives a number out of range.
pub fn utc_offset() -> @state.UtcOffset {
  @state.UtcOffset(utc_offset_minutes_js()) catch {
    _ => @state.UtcOffset::utc()
  }
}

///|
/// Generates a fresh per-page-load unique nonce (UUID when available, else
/// timestamp + random hex) so `client_request_id` values never collide across
/// page reloads or parallel browser tabs.
pub extern "js" fn client_session_nonce() -> String =
  #| () => {
  #|   if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
  #|     return crypto.randomUUID();
  #|   }
  #|   return Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 10);
  #| }

///|
/// The HTTP origin of the loaded page (e.g. `http://127.0.0.1:3090`).
pub extern "js" fn page_origin() -> String =
  #| () => (typeof location !== "undefined" ? location.origin : "")

///|
/// Runs when the browser discards this document. A page in the back/forward
/// cache can resume, so keep listening until the browser discards it.
pub extern "js" fn on_page_discard(dispose : () -> Unit) -> Unit =
  #| (dispose) => {
  #|   window.addEventListener("pagehide", event => {
  #|     if (!event.persisted) dispose();
  #|   });
  #| }

///|
/// The `data-surface` attribute on `<html>`, or empty string.
pub extern "js" fn surface_mark() -> String =
  #| () => (typeof document !== "undefined" ? (document.documentElement.dataset.surface ?? "") : "")

///|
/// The `data-instance` attribute on `<html>`, or empty string.
pub extern "js" fn instance_mark() -> String =
  #| () => (typeof document !== "undefined" ? (document.documentElement.dataset.instance ?? "") : "")

///|
/// The `content` attribute of `<meta name="mc-build">`, or empty string.
pub extern "js" fn build_mark() -> String =
  #| () => (typeof document !== "undefined" ? (document.querySelector('meta[name="mc-build"]')?.getAttribute("content") ?? "") : "")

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
  #|   const canFocus = (el) => !!el && !el.disabled && !el.closest("[inert]");
  #|   const first = document.getElementById(id);
  #|   if (canFocus(first)) {
  #|     first.focus({ preventScroll: true });
  #|     if (document.activeElement === first) return;
  #|   }
  #|   const second = document.getElementById(fallback);
  #|   if (canFocus(second)) {
  #|     second.focus({ preventScroll: true });
  #|   }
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
extern "js" fn keep_focus_or_fallback_js(
  id : String,
  fallback : String,
  reveal : Bool,
) -> Unit =
  #| (id, fallback, reveal) => {
  #|   if (typeof document === "undefined") return;
  #|   const at = document.activeElement;
  #|   if (!at || at === document.body || at.closest("[inert]")) {
  #|     const canFocus = (el) => !!el && !el.disabled && !el.closest("[inert]");
  #|     const first = document.getElementById(id);
  #|     if (canFocus(first)) {
  #|       first.focus({ preventScroll: !reveal });
  #|       if (document.activeElement === first) return;
  #|     }
  #|     const second = document.getElementById(fallback);
  #|     if (canFocus(second)) {
  #|       second.focus({ preventScroll: !reveal });
  #|     }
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
/// returned view key, calling `on_before_reload` synchronously to tear down
/// active connections, and reloading the current tab on success.
pub extern "js" fn redeem_token_js(
  token : String,
  on_before_reload : () -> Unit,
  on_error : (String) -> Unit,
) -> Unit =
  #| (token, onBeforeReload, onError) => {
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
  #|         try { onBeforeReload(); } catch {}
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
/// Ends the session of this browser or window on the server. Then the page
/// forgets the view key, calls `on_before_leave` synchronously to end its
/// connection, and shows how to come back. Without an answer in 10 seconds the
/// page stays, and it does not know if the session ended. A retry is safe.
///
/// The key comes from the storage: after a second link, the storage and the
/// cookie have the session of that link, and the open page can have an old key.
/// With the status 403 the server has no such session, so the page leaves without
/// the claim that it signed out.
pub extern "js" fn end_session_js(
  surface : String,
  on_before_leave : () -> Unit,
  on_error : (String) -> Unit,
) -> Unit =
  #| (surface, onBeforeLeave, onError) => {
  #|   const name = "mission-control-view-key";
  #|   let key = "";
  #|   try { key = localStorage.getItem(name) ?? ""; } catch {}
  #|   fetch("/session/end", {
  #|     method: "POST",
  #|     credentials: "same-origin",
  #|     headers: { Authorization: "Bearer " + key },
  #|     signal: AbortSignal.timeout(10000),
  #|   })
  #|     .then((res) => {
  #|       if (res.status !== 204 && res.status !== 403) {
  #|         onError("Mission Control could not sign out (HTTP " + res.status + "). You can still be signed in. Try again.");
  #|         return;
  #|       }
  #|       // The other tabs get this change as an event.
  #|       try { localStorage.removeItem(name); } catch {}
  #|       try { onBeforeLeave(); } catch {}
  #|       location.replace(res.status === 204 ? "/?signed_out=" + surface : "/");
  #|     }, () => {
  #|       onError("Mission Control did not answer. You can still be signed in. Try again.");
  #|     });
  #| }

///|
/// Leaves this page when another tab of the browser signed out. A page that the
/// browser kept for its Back button gets no event, so it looks when it returns.
pub extern "js" fn leave_after_sign_out(
  surface : String,
  on_before_leave : () -> Unit,
) -> Unit =
  #| (surface, onBeforeLeave) => {
  #|   const name = "mission-control-view-key";
  #|   const leave = () => {
  #|     try { onBeforeLeave(); } catch {}
  #|     location.replace("/?signed_out=" + surface);
  #|   };
  #|   window.addEventListener("storage", (event) => {
  #|     if ((event.key === name || event.key === null) && event.newValue === null) leave();
  #|   });
  #|   window.addEventListener("pageshow", (event) => {
  #|     if (!event.persisted) return;
  #|     try { if (localStorage.getItem(name) === null) leave(); } catch {}
  #|   });
  #| }

///|
/// Current browser location URL, or `""` when running without `location`.
extern "js" fn current_href_js() -> String =
  #| () => (typeof location !== "undefined" && typeof location.href === "string") ? location.href : ""

///|
/// Returns `true` when navigating from `current_url` to `target_url` triggers a
/// document load (different origin, pathname, or query string), and `false` for
/// same-document fragment-only navigation (`#hash`) where the active connection
/// must stay alive.
extern "js" fn is_document_navigation_js(
  current_url : String,
  target_url : String,
) -> Bool =
  #| (currentUrl, targetUrl) => {
  #|   try {
  #|     const cur = new URL(currentUrl);
  #|     const next = new URL(targetUrl, cur.href);
  #|     return cur.origin !== next.origin || cur.pathname !== next.pathname || cur.search !== next.search;
  #|   } catch {
  #|     return true;
  #|   }
  #| }

///|
/// Assigns `location` to a validated local loopback Mission Control launch URL.
extern "js" fn assign_location_js(url : String) -> Unit =
  #| (url) => { if (typeof location !== "undefined") location.assign(url); }

///|
/// Navigates the tab to `url`, invoking `on_before_navigate` synchronously only
/// when navigation leaves the current document (preserving active connections
/// on fragment-only `#hash` changes).
fn navigate_to_url(url : String, on_before_navigate : () -> Unit) -> Unit {
  let current = current_href_js()
  if current == "" || is_document_navigation_js(current, url) {
    on_before_navigate()
  }
  assign_location_js(url)
}

///|
/// Command that disposes the active connection (when navigating to a new
/// document) and navigates the tab to a validated `@state.LocalLaunchUrl`.
pub fn navigate_to_local_url_cmd(
  url : @state.LocalLaunchUrl,
  on_before_navigate~ : () -> Unit = () => (),
) -> @cmd.Cmd {
  @cmd.custom_cmd(_ => navigate_to_url(url.as_str(), on_before_navigate))
}

///|
/// Opens a validated local loopback Mission Control URL in a new browser tab,
/// severing `window.opener` while accurately detecting popup blocking.
/// Returns `true` when the tab opened, or `false` if blocked by a popup blocker.
extern "js" fn open_local_tab_js(url : String) -> Bool =
  #| (url) => {
  #|   if (typeof window === "undefined" || typeof window.open !== "function") return false;
  #|   const opened = window.open(url, "_blank");
  #|   if (!opened) return false;
  #|   try { opened.opener = null; } catch {}
  #|   return true;
  #| }

///|
/// Opens a validated `@state.LocalLaunchUrl` in a new browser tab and emits
/// `InstanceTabBlocked` if the browser's popup blocker prevented opening it.
pub fn open_local_tab_cmd(
  instance : @app.InstanceName,
  url : @state.LocalLaunchUrl,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(scheduler => {
    if !open_local_tab_js(url.as_str()) {
      scheduler.add(emit(@state.InstanceTabBlocked(instance, url)))
    }
  })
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
/// Post-render command that moves focus to `id` (or `fallback` when `id` is
/// missing, disabled, or inert) only if focus was lost or landed on an inert
/// container.
pub fn keep_focus_or_fallback_cmd(
  id : String,
  fallback : String,
  reveal~ : Bool = false,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => keep_focus_or_fallback_js(id, fallback, reveal),
    kind=@cmd.after_render,
  )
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
pub fn push_hash_cmd(hash : String, notify~ : Bool = true) -> @cmd.Cmd {
  if notify {
    @nav.push_url(hash)
  } else {
    @cmd.custom_cmd(_ => @dom.window().push_url(hash))
  }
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
  #|       if (el.getAttribute("data-mc-sidebar-hover") !== "true") {
  #|         clear();
  #|         return;
  #|       }
  #|       const wrap = target && target.closest ? target.closest("[data-hover-kind]") : null;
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
  #|       const maxLeft = Math.max(12, window.innerWidth - 336);
  #|       const left = Math.max(12, Math.min(Math.round(asideRect.right + 8), maxLeft));
  #|       const maxTop = Math.max(12, window.innerHeight - 250);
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
  #|     const scroller = el.closest('[data-slot="sidebar-content"], .mc-review-packet-body') || el;
  #|     scroller.addEventListener("scroll", () => clear(), { passive: true });
  #|   }
  #| }

///|
fn parse_non_neg_index(text : String) -> Int32? {
  if text.is_empty() {
    return None
  }
  let mut acc = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
/// Post-render command binding delegated hover/focus viewport measurements for
/// primary sidebar and Reading Packet cards so the floating detail popover
/// renders outside scroll containers without clipping. Synchronizes cached
/// hover state when `hover_active` is `false` (e.g. after Escape or dismissal).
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
            "packet_doc" =>
              parse_non_neg_index(project_raw).map(idx => {
                @state.HoveredPacketDoc(idx)
              })
            "current_spec" =>
              parse_non_neg_index(project_raw).map(idx => {
                @state.HoveredCurrentSpec(idx)
              })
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

///|
extern "js" fn bind_popover_toggle_js(
  id : String,
  on_toggle : (Bool) -> Unit,
) -> Unit =
  #| (id, onToggle) => {
  #|   if (typeof document === "undefined") return;
  #|   const el = document.getElementById(id);
  #|   if (!el || el._mcToggleBound) return;
  #|   el._mcToggleBound = true;
  #|   el.addEventListener("toggle", (event) => onToggle(event.newState === "open"));
  #| }

///|
/// Post-render command that tells the open state of the native popover `id`
/// after each change, also after a light dismiss of the browser (Escape or a
/// click outside it).
pub fn sync_popover_cmd(
  id : String,
  emit : @cmd.Emit[@state.Msg],
  msg : (Bool) -> @state.Msg,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    scheduler => {
      bind_popover_toggle_js(id, open => scheduler.add(emit(msg(open))))
    },
    kind=@cmd.after_render,
  )
}
