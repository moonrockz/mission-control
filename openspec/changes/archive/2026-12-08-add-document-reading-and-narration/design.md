# Design

## Context

See [proposal.md](proposal.md) for motivation and scope. Both live document readers — Review (`apps/web/review/live.mbt`) and Knowledge Base (`apps/web/knowledge/kb_live.mbt`) — parse and render Markdown through the pure parser and `##`-section splitter in `apps/web/ui/markdown_view.mbt`. All browser DOM and `localStorage` FFI stays inside `apps/web/browser/`, driven by pure transitions and declarative `Effect` values in `apps/web/state/`.

## Goals / Non-Goals

**Goals:**
- Compute parsed blocks, parsed sections, document and per-section reading times, and narration scripts from one pure AST pass (`analyze_markdown`) in `apps/web/ui`, keeping view and state packages free of JS FFI.
- Keep narration resilient across Chromium, Firefox, Safari, and Linux `speech-dispatcher` / `espeak-ng` setups, never throwing or hanging when speech APIs or voices are missing, blocked, stalled, or fail.
- Keep Settings -> Reading & Narration responsive even when a Linux host exposes 14,000+ `espeak-ng` voice variants.

**Non-Goals:**
- Adding server-side audio synthesis, network TTS APIs, or `mission-control.toml` config keys.
- Word-by-word highlighting via `SpeechSynthesisEvent.boundary` (inconsistent across Linux/Firefox/WebKit).

## Decisions

### Architecture Overview

```mermaid
flowchart TD
  MD["Markdown lines (Review / Knowledge Base)"] --> PARSE["parse_md_blocks (@mdc.Frontmatter validation when has_frontmatter=true)"]
  PARSE --> SEC["split_blocks_into_sections (MdSection with typed SectionIndex)"]
  SEC --> ANALYZE["analyze_markdown -> DocumentReading"]
  ANALYZE --> EST["DocumentEstimate (exact tenths-of-a-second durations)"]
  ANALYZE --> SCR["SpeechScript (bounded <= 240 UTF-16 code units)"]
  SCR --> ST["apps/web/state NarrationState + step()"]
  ST -->|SpeakChunk / StopSpeech / ScrollToSpeechSection| BR["apps/web/browser/speech.mbt"]
  BR -->|SpeechAvailabilityReported / SpeechChunkEnded / SpeechChunkFailed| ST
```

### READ-1. Shared pure AST core for reading time and speech script

**Decision:** Place `ReadingDuration`, `SectionIndex`, `SectionStep`, `DocumentKey`, `SectionEstimate`, `DocumentEstimate`, `SpeechScript`, `DocumentReading`, `VoiceUri`, `LanguageTag`, `SpeechFailure`, `SectionNarration`, and all reading preference types (`SectionReadingTime`, `VoiceNarration`, `SpeechRate`, `VoiceChoice`, `VoiceLangFilter`) in `apps/web/ui/reading.mbt` (layer 2), alongside `WordWrap`.

**Rationale:** Layer 2 is imported by `apps/web/state` (layer 3) and every perspective/settings view (layer 4). Validating leading YAML frontmatter mappings with `@mdc.Frontmatter` inside `parse_md_blocks` (controlled by `has_frontmatter`: `true` for whole-file Review documents, `false` for pre-stripped Knowledge Base `body_lines`) while preserving original line indices ensures that prose comment anchors, `Structured` cards, `Structured` EARS requirements sections rendered in source order (`ADDED`, `MODIFIED`, `REMOVED`, `RENAMED`), `Preview` `##` headings (rendered via `render_md_preview_reading` without re-parsing), and Knowledge Base outline rows (matched by `h.line - frontmatter_body_line(source_lines)`) share exact `SectionIndex` alignment and consistent totals.

**Formula:** Prose words at 200 WPM (0.3s/word), fenced non-diagram code words at 100 WPM (0.6s/word), and fenced diagrams (`mermaid`, `plantuml`, `bpmn`) at +15s each, stored and summed in exact tenths of a second (`ReadingDuration`) with overflow saturation so whole-document totals and per-section sums never drift from premature per-section rounding.

**Alternatives considered:**
- Raw line/whitespace word counting: rejected because YAML frontmatter and Mermaid/PlantUML syntax inflate reading time estimates.
- Computing estimates on the server in `pkgs/server`: rejected because it widens wire DTOs in `pkgs/contracts` when `apps/web/ui` already owns Markdown parsing for both live and mockup views.

### TTS-1. Chunked Web Speech API with monotonic session IDs, cancel-on-pause, and start watchdog

```mermaid
stateDiagram-v2
  [*] --> Stopped
  Stopped --> Speaking: NarrationStartRequested(script, target)
  Speaking --> Speaking: SpeechChunkEnded(sid, cur) [next chunk exists]
  Speaking --> Stopped: SpeechChunkEnded(sid, last)
  Speaking --> Paused: NarrationPauseRequested [StopSpeech, sid+1]
  Paused --> Speaking: NarrationResumeRequested [SpeakChunk(cur), sid+1]
  Speaking --> Stopped: NarrationStopRequested / owner change / disable / error / timeout
  Paused --> Stopped: NarrationStopRequested / owner change / disable
```

**Decision:** Split spoken prose, headings, and cues uniformly through one bounded chunk constructor (`<= 240` UTF-16 code units without splitting surrogate pairs), stripping inline HTML tags/comments and Markdown formatting (including balanced parentheses in links and `~~~` / 4+ backtick fences). Drive speech one utterance at a time from `NarrationState` using a monotonic `session_id`, private `NarrationPlayback` constructors, `NarrationStartTarget` (`FromDocument`, `FromSection`, `VoicePreview`), and explicit `NarrationOwner` (`DocumentReader` vs `SettingsPreview`). Implement `Pause` by cancelling the active utterance and keeping `chunk_index`, rather than calling `window.speechSynthesis.pause()`.

**Rationale:**
- Chunking avoids Chromium's long-utterance stall bug.
- Checking `session_id` on every `SpeechChunkEnded` / `SpeechChunkFailed` callback ignores late callbacks from cancelled utterances.
- `speechSynthesis.pause()` / `resume()` is unreliable on Linux Chromium and some WebKit builds; cancelling and re-speaking the current short chunk works uniformly across engines.
- In `apps/web/browser/speech.mbt`, only cancel when replacing an active utterance (deferring `speak()` by `setTimeout(..., 0)` so Chromium clears the cancelled utterance first), do not cancel between sequential chunks, recover a paused synthesizer via `synth.resume()`, retain `window.__mcActiveUtterance` to prevent Chromium GC mid-utterance, arm a 5-second start watchdog timer before `speak()` that requires `onstart` and settles before `cancel()` to report `SpeechFailure::StartTimeout` (`timeout`), map all browser and adapter failures through typed `SpeechFailure` (always naming the diagnostic code), and wrap all JS FFI in `try/catch`.

**Alternatives considered:**
- Queueing all chunks into `speechSynthesis.speak()` at once: rejected because speed/voice changes, section stepping, and active-section highlighting become hard to synchronize cleanly.
- Server-side OS/neural TTS: rejected for initial scope (see `proposal.md` Out of Scope); the declarative `Effect` boundary allows adding an alternate backend later without UI changes.

### TTS-2. Pure curation and filtering of oversized browser voice catalogs

**Decision:** In `apps/web/browser/speech.mbt`, keep the FFI layer thin: pass the saved voice URI from `Model`, deduplicate by `voiceURI` while preserving `default` across duplicates, and when unique voices exceed 500 entries (such as Linux `espeak-ng` exposing 14,805 `+variant` entries), trim excess non-preferred `+` variants during transport without dropping the default voice, the saved voice, or any base voice. In `apps/web/state/reading.mbt`, pass the reported voices through pure `@ui.curate_speech_voices`, which deduplicates by `VoiceUri` (preserving `is_default`), keeps all base voices, the default voice, the saved voice, and up to 40 preferred-language variants, and sorts deterministically. In `apps/web/settings/view.mbt`, filter via pure `filter_speech_voices` defaulting to `PreferredLanguage` with a search box, `All` toggle, native grouped radio inputs (`<input type="radio">`) for built-in keyboard navigation and disabled enforcement, and a strict 60-row total render cap (including the System default row).

**Rationale:** Keeps domain curation rules testable in pure MoonBit and property-based laws while preventing oversized Linux voice lists from slowing down `Model` or DOM rendering.

### UI-1. Browser-local persistence and unified actions

**Decision:** Persist `SectionReadingTime`, `VoiceNarration`, `SpeechRate`, and `VoiceChoice` in `localStorage` (matching `ColorScheme`, `Appearance`, and `WordWrap`). Expose `ToggleSectionReadingTime` and `ToggleVoiceNarration` as `@state.Action` variants so inline buttons, Settings -> Reading & Narration, and the Command Palette dispatch the same `ActionChosen` flow without duplicate `Msg` variants, and use `SpeechRateChosen` as the single rate-change message. Automatically stop narration and clear stale reader notices in `step` whenever the resolved displayed document (`open_review_document` / `open_kb_document`) changes, Settings Reading closes during a voice preview, the connection ends, or `VoiceNarration` becomes `Disabled`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Linux Chromium / Proton CEF may have no voices unless `speech-dispatcher` and `--enable-speech-dispatcher` are configured | Guarded adapter never throws, surfaces typed non-fatal `SpeechFailure` status messages naming the diagnostic code (including start-timeout fallback), and lets users turn voice narration completely off in Settings |
| Browser `getVoices()` loads asynchronously after initial page load | Subscribe to `voiceschanged` once at startup and update `SpeechAvailability` without blocking initial Listen attempts |
| Long Markdown tables could trap a listener in repetitive cells | Cap spoken table output at 12 rows followed by a concise count of remaining rows |
| WebKit in Linux Playwright lacks host libraries in some developer environments | Keep pure unit/law tests on `js` and Playwright speech fixture tests passing on Chromium and Firefox, and report any host-library WebKit limitation honestly |
