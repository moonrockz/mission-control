# Proposal

## Why

Long OpenSpec specifications, design documents, and Knowledge Base articles in Mission Control give readers no estimate of reading time before they start, and offer no built-in way to listen to a document aloud. Adding pure document reading-time estimation (with optional per-section breakdown) and safe, section-aware browser voice narration helps reviewers pace reading sessions and review specifications hands-free.

## What Changes

- Add pure Markdown reading-time estimation in `apps/web/ui` (200 WPM for prose, 100 WPM for fenced code blocks, +15 seconds per rendered diagram, with YAML frontmatter stripped) so document total duration equals the exact sum of section durations.
- Display the document estimated reading time in the Review and Knowledge Base document readers (header bar and metadata/outline inspector).
- Add an optional per-section reading time toggle (off by default, stored in browser `localStorage`) available inline next to the document reading time, in Settings -> Reading & Narration, and in the Command Palette. When enabled, show per-section time badges on Structured section cards, Structured EARS requirement headers, Preview `##` headings, and the Knowledge Base outline.
- Add section-aware voice narration backed by the browser Web Speech API (`window.speechSynthesis`), isolated inside `apps/web/browser` behind a pure chunked `SpeechScript` and state machine in `apps/web/state`.
  - Document header **Listen** button and compact active playback bar (Pause/Resume, Stop, Previous/Next section, playback speed `0.75x`–`2x`, active section indicator).
  - Per-section "Read from here" controls with active-section highlight and automatic stop when navigating away or disabling narration.
  - Non-prose speech rules: omit YAML frontmatter, strip Markdown syntax, speak short signposts for fenced code blocks and diagrams, and read EARS requirements, checklists, and bounded table rows cleanly.
  - Guarded Web Speech adapter that curates oversized OS voice catalogs (such as Linux `espeak-ng`), surfaces error codes cleanly, and never crashes when speech synthesis is unavailable, blocked, or fails at runtime.
- Add a **Settings -> Reading & Narration** tab (under *Application*) to toggle per-section reading times, enable or disable voice narration completely, choose playback speed, search and select a browser voice (prioritizing the browser language), and preview the voice with **Test Voice**.

### Out of Scope

- Server-side, local neural (Piper/Kokoro), or cloud TTS engines and audio streaming over SignalR/HTTP.
- Persisting reading or voice preferences in `mission-control.toml` (`moon-lander-config`); browser-local `localStorage` is used because speech voices are browser- and OS-specific.
- Configurable custom words-per-minute (WPM) settings or word-level karaoke highlighting.
- Installing OS speech packages or modifying host browser flags automatically from Mission Control.

## Capabilities

### New Capabilities

<!-- None: this change extends the existing web UI specification. -->

### Modified Capabilities

- `app/ui`: Add document estimated reading time, optional per-section reading times, section-aware browser voice narration, and the Reading & Narration settings preferences with safe fallback when speech synthesis is absent or fails.

## Tracking

- Tracked in this OpenSpec change (`add-document-reading-and-narration`) on the active branch.

## Impact

- Published modules affected:
  - `moonrockz/mission-control-web` (`apps/web/assets`, `apps/web/ui`, `apps/web/state`, `apps/web/browser`, `apps/web/review`, `apps/web/knowledge`, `apps/web/settings`, `apps/web/chrome`, `apps/web/theme`, `apps/web/app.mbt`, `apps/web/main.mbt`)
  - `moonrockz/mission-control-server` (`pkgs/server/ui/bundle.mbt` regenerated via `mise run web:bundle`)
- Tests affected:
  - `apps/web/ui/reading_wbtest.mbt`, `apps/web/state/reading_wbtest.mbt`, `apps/web/settings/settings_test.mbt`, `apps/web/chrome/chrome_wbtest.mbt`, `apps/web/state/actions_wbtest.mbt`, `apps/web/state/palette_wbtest.mbt`
  - `tests/web-laws/` (property-based laws for reading-time math, speech-script invariants, and preference round-trips)
  - `tests/launch-browser/launch.spec.cjs` (Playwright browser verification for voice narration and error reporting)
