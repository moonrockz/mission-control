// Guarded Web Speech API (`window.speechSynthesis`) adapter.
// Isolates all browser speech FFI so missing APIs, empty voice lists, or
// runtime synthesis failures never throw or crash the UI.

///|
extern "js" fn browser_language_js() -> String =
  #| () => {
  #|   try {
  #|     if (typeof navigator !== "undefined" && typeof navigator.language === "string" && navigator.language.trim()) {
  #|       return navigator.language.trim();
  #|     }
  #|   } catch {}
  #|   return "en";
  #| }

///|
/// Returns the browser primary UI language tag (for example `"en-US"`), falling
/// back to `"en"` when unavailable or unrecognized.
pub fn browser_language() -> @ui.LanguageTag {
  let tag = @ui.LanguageTag::of_raw(browser_language_js())
  if tag.is_empty() {
    @ui.LanguageTag::default()
  } else {
    tag
  }
}

///|
/// Checks `window.speechSynthesis` availability and subscribes to
/// `voiceschanged` so browser voices load asynchronously. Calls `on_available`
/// with a newline-separated encoded voice list, or `on_unavailable` with a
/// machine-readable error code.
extern "js" fn probe_speech_js(
  saved_uri : String,
  on_available : (String) -> Unit,
  on_unavailable : (String) -> Unit,
  stop : () -> Unit,
) -> Unit =
  #| (savedUri, onAvailable, onUnavailable, stop) => {
  #|   try {
  #|     if (
  #|       typeof window === "undefined" ||
  #|       typeof window.speechSynthesis !== "object" ||
  #|       window.speechSynthesis === null ||
  #|       typeof window.speechSynthesis.speak !== "function" ||
  #|       typeof window.SpeechSynthesisUtterance !== "function"
  #|     ) {
  #|       onUnavailable("unsupported");
  #|       return;
  #|     }
  #|     const synth = window.speechSynthesis;
  #|     window.__mcSpeechSavedVoice = savedUri || "";
  #|     const encodeVoices = () => {
  #|       const raw = typeof synth.getVoices === "function" ? synth.getVoices() : [];
  #|       if (!Array.isArray(raw)) return "";
  #|       const navLang = (typeof navigator !== "undefined" && typeof navigator.language === "string"
  #|         ? navigator.language
  #|         : "en").toLowerCase();
  #|       const navPrimary = navLang.split(/[-_]/)[0] || "en";
  #|       const currentSaved = typeof window.__mcSpeechSavedVoice === "string"
  #|         ? window.__mcSpeechSavedVoice
  #|         : "";
  #|       // Deduplicate first and preserve the default flag across duplicate URIs
  #|       // before applying the large-catalog transport trim.
  #|       const byUri = new Map();
  #|       for (const v of raw) {
  #|         if (!v || typeof v.name !== "string") continue;
  #|         const uri = String(v.voiceURI || v.name).replace(/[\t\r\n]/g, " ").trim();
  #|         const name = String(v.name).replace(/[\t\r\n]/g, " ").trim();
  #|         const lang = String(v.lang || "").replace(/[\t\r\n]/g, " ").trim();
  #|         if (!uri || !name) continue;
  #|         const isDefault = !!v.default;
  #|         const existing = byUri.get(uri);
  #|         if (existing) {
  #|           if (isDefault) existing.isDefault = true;
  #|           continue;
  #|         }
  #|         byUri.set(uri, { uri, name, lang, isDefault });
  #|       }
  #|       const largeCatalog = byUri.size > 500;
  #|       let prefVariants = 0;
  #|       const lines = [];
  #|       for (const v of byUri.values()) {
  #|         if (largeCatalog && !v.isDefault && !(currentSaved && v.uri === currentSaved) && v.name.includes("+")) {
  #|           const primary = v.lang.toLowerCase().split(/[-_]/)[0] || "";
  #|           if (primary !== navPrimary || prefVariants >= 60) {
  #|             continue;
  #|           }
  #|           prefVariants += 1;
  #|         }
  #|         lines.push(v.uri + "\t" + v.name + "\t" + v.lang + "\t" + (v.isDefault ? "1" : "0"));
  #|       }
  #|       return lines.join("\n");
  #|     };
  #|     const emit = () => {
  #|       try {
  #|         onAvailable(encodeVoices());
  #|       } catch {
  #|         try { onUnavailable("init-failed"); } catch {}
  #|       }
  #|     };
  #|     emit();
  #|     if (!window.__mcSpeechHooked) {
  #|       window.__mcSpeechHooked = true;
  #|       if (typeof synth.addEventListener === "function") {
  #|         synth.addEventListener("voiceschanged", emit);
  #|       } else {
  #|         synth.onvoiceschanged = emit;
  #|       }
  #|       window.addEventListener("beforeunload", stop);
  #|       window.addEventListener("pagehide", stop);
  #|     }
  #|   } catch {
  #|     try { onUnavailable("init-failed"); } catch {}
  #|   }
  #| }

///|
/// Parses the tab/newline-encoded voice catalog from `probe_speech_js`.
fn parse_encoded_voices(raw : String) -> ReadOnlyArray[@ui.SpeechVoiceInfo] {
  if raw.trim().is_empty() {
    return []
  }
  let out : Array[@ui.SpeechVoiceInfo] = []
  for line_view in raw.split("\n") {
    let line = line_view.to_owned()
    if line.is_empty() {
      continue
    }
    let parts : Array[String] = line
      .split("\t")
      .map(p => p.to_owned())
      .collect()
    if parts.length() >= 4 {
      let uri = parts[0].trim().to_owned()
      let name = parts[1].trim().to_owned()
      let lang = parts[2].trim().to_owned()
      let is_default = parts[3] == "1"
      match @ui.SpeechVoiceInfo::of_raw(uri~, name~, lang~, is_default~) {
        Some(voice) => out.push(voice)
        None => ()
      }
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Checks browser speech synthesis once at startup and reports voice updates
/// into `@state.SpeechAvailabilityReported`.
pub fn init_speech_cmd(
  saved_voice~ : @ui.VoiceChoice = @ui.VoiceChoice::default(),
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(scheduler => {
    probe_speech_js(
      saved_voice.stored(),
      encoded => {
        let voices = parse_encoded_voices(encoded)
        scheduler.add(
          emit(@state.SpeechAvailabilityReported(@ui.Available(voices))),
        )
      },
      code => {
        scheduler.add(
          emit(
            @state.SpeechAvailabilityReported(
              @ui.Unavailable(@ui.SpeechFailure::of_code(code)),
            ),
          ),
        )
      },
      stop_speech_js,
    )
  })
}

///|
/// Speaks one text chunk via `window.speechSynthesis`, calling `on_end` when
/// finished or `on_error` with a machine-readable error code if the utterance
/// fails or does not start within the watchdog window.
extern "js" fn speak_chunk_js(
  text : String,
  rate : Double,
  voice_uri : String,
  on_end : () -> Unit,
  on_error : (String) -> Unit,
) -> Unit =
  #| (text, rate, voiceUri, onEnd, onError) => {
  #|   try {
  #|     if (
  #|       typeof window === "undefined" ||
  #|       typeof window.speechSynthesis !== "object" ||
  #|       window.speechSynthesis === null ||
  #|       typeof window.speechSynthesis.speak !== "function" ||
  #|       typeof window.SpeechSynthesisUtterance !== "function"
  #|     ) {
  #|       onError("unsupported");
  #|       return;
  #|     }
  #|     const synth = window.speechSynthesis;
  #|     const clearWatchdog = () => {
  #|       if (window.__mcSpeechWatchdog != null) {
  #|         window.clearTimeout(window.__mcSpeechWatchdog);
  #|         window.__mcSpeechWatchdog = null;
  #|       }
  #|     };
  #|     const utter = new window.SpeechSynthesisUtterance(text);
  #|     utter.rate = Number.isFinite(rate) && rate > 0 ? rate : 1.0;
  #|     if (voiceUri && typeof synth.getVoices === "function") {
  #|       let voices;
  #|       try {
  #|         voices = synth.getVoices();
  #|       } catch {
  #|         try { onError("init-failed"); } catch {}
  #|         return;
  #|       }
  #|       if (Array.isArray(voices)) {
  #|         const match = voices.find((v) => {
  #|           if (!v || typeof v.name !== "string") return false;
  #|           const uri = String(v.voiceURI || v.name).replace(/[\t\r\n]/g, " ").trim();
  #|           return uri === voiceUri;
  #|         });
  #|         if (match) utter.voice = match;
  #|       }
  #|     }
  #|     const replacesActive = window.__mcActiveUtterance != null;
  #|     let started = false;
  #|     clearWatchdog();
  #|     // Retain reference on window to prevent Chromium GC mid-utterance.
  #|     window.__mcActiveUtterance = utter;
  #|     const settle = () => {
  #|       if (window.__mcActiveUtterance !== utter) return false;
  #|       clearWatchdog();
  #|       window.__mcActiveUtterance = null;
  #|       return true;
  #|     };
  #|     const armCompletionWatchdog = () => {
  #|       clearWatchdog();
  #|       const effRate = Math.max(0.5, utter.rate || 1.0);
  #|       const estMs = Math.ceil((Math.max(1, String(text || "").length) / 5) * 1000 / effRate);
  #|       const completionMs = Math.max(15000, Math.min(90000, estMs + 10000));
  #|       window.__mcSpeechWatchdog = window.setTimeout(() => {
  #|         if (!settle()) return;
  #|         try { synth.cancel(); } catch {}
  #|         try { onError("completion-timeout"); } catch {}
  #|       }, completionMs);
  #|     };
  #|     utter.onstart = () => {
  #|       if (window.__mcActiveUtterance !== utter) return;
  #|       started = true;
  #|       armCompletionWatchdog();
  #|     };
  #|     utter.onend = () => {
  #|       if (!started) return;
  #|       if (!settle()) return;
  #|       try { onEnd(); } catch {}
  #|     };
  #|     utter.onerror = (ev) => {
  #|       if (!settle()) return;
  #|       const code = ev && typeof ev.error === "string" && ev.error.trim()
  #|         ? ev.error.trim()
  #|         : "unknown";
  #|       try { onError(code); } catch {}
  #|     };
  #|     const start = () => {
  #|       if (window.__mcActiveUtterance !== utter) return;
  #|       try {
  #|         if (synth.paused) synth.resume();
  #|         // Arm watchdog before speak() and require onstart for this utterance.
  #|         window.__mcSpeechWatchdog = window.setTimeout(() => {
  #|           if (started) return;
  #|           // Settle before cancel() so synchronous onerror("interrupted") is ignored.
  #|           if (!settle()) return;
  #|           try { synth.cancel(); } catch {}
  #|           try { onError("timeout"); } catch {}
  #|         }, 5000);
  #|         synth.speak(utter);
  #|       } catch {
  #|         if (settle()) {
  #|           try { onError("start-failed"); } catch {}
  #|         }
  #|       }
  #|     };
  #|     if (replacesActive) {
  #|       try { synth.cancel(); } catch {}
  #|       // Give Chromium a turn to clear the old utterance before enqueuing its replacement.
  #|       window.setTimeout(start, 0);
  #|     } else {
  #|       start();
  #|     }
  #|   } catch {
  #|     try { onError("start-failed"); } catch {}
  #|   }
  #| }

///|
/// Cancels any active speech synthesis safely.
extern "js" fn stop_speech_js() -> Unit =
  #| () => {
  #|   try {
  #|     if (typeof window !== "undefined") {
  #|       if (window.__mcSpeechWatchdog != null) {
  #|         window.clearTimeout(window.__mcSpeechWatchdog);
  #|         window.__mcSpeechWatchdog = null;
  #|       }
  #|       window.__mcActiveUtterance = null;
  #|       if (window.speechSynthesis && typeof window.speechSynthesis.cancel === "function") {
  #|         window.speechSynthesis.cancel();
  #|       }
  #|     }
  #|   } catch {}
  #| }

///|
/// Updates the active saved voice URI read by `voiceschanged` refreshes so
/// newly chosen voices are retained across large-catalog reloads.
extern "js" fn sync_saved_voice_js(saved_uri : String) -> Unit =
  #| (savedUri) => {
  #|   try {
  #|     if (typeof window !== "undefined") {
  #|       window.__mcSpeechSavedVoice = savedUri || "";
  #|     }
  #|   } catch {}
  #| }

///|
/// Updates the live saved voice preference used during `voiceschanged` catalog
/// refreshes.
pub fn sync_saved_voice(voice : @ui.VoiceChoice) -> Unit {
  sync_saved_voice_js(voice.stored())
}

///|
/// Scrolls the active spoken document section into view only when clipped by
/// either the viewport or any clipping/scrollable ancestor, honoring
/// `prefers-reduced-motion`.
extern "js" fn scroll_to_speech_section_js(section_index : Int32) -> Unit =
  #| (sectionIndex) => {
  #|   try {
  #|     if (typeof document === "undefined") return;
  #|     const el = document.querySelector('[data-speech-section="' + String(sectionIndex) + '"]');
  #|     if (el && typeof el.scrollIntoView === "function") {
  #|       const rect = typeof el.getBoundingClientRect === "function" ? el.getBoundingClientRect() : null;
  #|       const vh = typeof window !== "undefined"
  #|         ? (window.innerHeight || (document.documentElement ? document.documentElement.clientHeight : 0))
  #|         : 0;
  #|       let clipTop = 0;
  #|       let clipBottom = vh;
  #|       if (rect && typeof window !== "undefined" && typeof window.getComputedStyle === "function") {
  #|         let cur = el.parentElement;
  #|         while (cur) {
  #|           const style = window.getComputedStyle(cur);
  #|           const oy = style ? (style.overflowY || style.overflow || "") : "";
  #|           if (oy === "auto" || oy === "scroll" || oy === "overlay" || oy === "hidden" || oy === "clip") {
  #|             if (typeof cur.getBoundingClientRect === "function") {
  #|               const cr = cur.getBoundingClientRect();
  #|               if (cr.top > clipTop) clipTop = cr.top;
  #|               if (cr.bottom < clipBottom) clipBottom = cr.bottom;
  #|             }
  #|           }
  #|           cur = cur.parentElement;
  #|         }
  #|       }
  #|       if (rect && clipBottom > clipTop && rect.top >= clipTop && rect.bottom <= clipBottom) return;
  #|       const reduced = typeof window !== "undefined" &&
  #|         typeof window.matchMedia === "function" &&
  #|         window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  #|       el.scrollIntoView({ behavior: reduced ? "auto" : "smooth", block: "nearest" });
  #|     }
  #|   } catch {}
  #| }

///|
/// Rabbita command that speaks one validated chunk and notifies
/// `SpeechChunkEnded` or `SpeechChunkFailed`.
pub fn speak_chunk_cmd(
  session_id~ : @ui.SpeechSessionId,
  chunk_index~ : @ui.ChunkIndex,
  chunk~ : @ui.SpeechChunk,
  rate~ : @ui.SpeechRate,
  voice~ : @ui.VoiceChoice,
  emit : @cmd.Emit[@state.Msg],
) -> @cmd.Cmd {
  @cmd.custom_cmd(scheduler => {
    speak_chunk_js(
      chunk.text(),
      rate.factor(),
      voice.stored(),
      () => {
        scheduler.add(emit(@state.SpeechChunkEnded(session_id, chunk_index)))
      },
      code => {
        scheduler.add(
          emit(
            @state.SpeechChunkFailed(
              session_id,
              chunk_index,
              @ui.SpeechFailure::of_code(code),
            ),
          ),
        )
      },
    )
  })
}

///|
/// Rabbita command that cancels active speech synthesis.
pub fn stop_speech_cmd() -> @cmd.Cmd {
  @cmd.custom_cmd(_ => stop_speech_js())
}

///|
/// Post-render command that scrolls the spoken section into view.
pub fn scroll_to_speech_section_cmd(
  section_index : @ui.SectionIndex,
) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => scroll_to_speech_section_js(section_index.as_int()),
    kind=@cmd.after_render,
  )
}

///|
/// Scrolls the numbered source line `[data-line="<lineIndex>"]` into view,
/// honoring `prefers-reduced-motion`.
extern "js" fn scroll_to_source_line_js(line_index : Int32) -> Unit =
  #| (lineIndex) => {
  #|   try {
  #|     if (typeof document === "undefined") return;
  #|     const el = document.querySelector('[data-line="' + String(lineIndex) + '"]');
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
/// Post-render command that scrolls a numbered source line into view.
pub fn scroll_to_source_line_cmd(line_index : Int32) -> @cmd.Cmd {
  @cmd.custom_cmd(
    _ => scroll_to_source_line_js(line_index),
    kind=@cmd.after_render,
  )
}
