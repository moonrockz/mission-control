# Tasks

## 1. Reading-Time Core, Speech Script, and Icons

- [ ] 1.1 Add `Clock`, `Volume2`, `VolumeX`, and `Square` vector SVG icons to `apps/web/assets` and regenerate embedded assets; verify with `mise run validate:web-assets` and `moon test apps/web/assets --target js`.
- [ ] 1.2 Implement pure reading-time estimation, `SpeechScript` extraction, preference types, voice filtering, and section card/heading rendering hooks in `apps/web/ui/reading.mbt` and `apps/web/ui/markdown_view.mbt`, with unit tests in `apps/web/ui/reading_wbtest.mbt` and property laws in `tests/web-laws/`; verify with `moon test apps/web/ui tests/web-laws --target js`.

## 2. Narration State Machine and Guarded Browser Adapter

- [ ] 2.1 Implement `NarrationState`, preference persistence effects, automatic stop on navigation, and Command Palette actions (`ToggleSectionReadingTime`, `ToggleVoiceNarration`) in `apps/web/state`, with unit tests in `apps/web/state/reading_wbtest.mbt`; verify with `moon test apps/web/state --target js`.
- [ ] 2.2 Implement the guarded Web Speech API adapter with voice catalog curation, paused-synthesizer recovery, and non-fatal error reporting in `apps/web/browser/speech.mbt` and wire it in `apps/web/app.mbt` and `apps/web/main.mbt`; verify with `moon check apps/web --deny-warn --target js`.

## 3. Document Reader Surfaces and Settings UI

- [ ] 3.1 Wire document reading time, optional per-section badges, and section-aware narration controls into Review (`apps/web/review`), Knowledge Base (`apps/web/knowledge`), and shared theme styles (`apps/web/theme/styles/page.css`); verify with `moon test apps/web/review apps/web/knowledge apps/web/chrome --target js`.
- [ ] 3.2 Add the `Settings -> Reading & Narration` tab (`apps/web/settings/view.mbt`) with per-section time toggle, voice narration opt-out, playback speed selector, searchable language-filtered voice picker, and `Test Voice` preview; verify with `moon test apps/web/settings --target js`.

## 4. Bundle, Browser Verification, and Strict Graduation

- [ ] 4.1 Regenerate embedded assets and `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, add Playwright verification in `tests/launch-browser/launch.spec.cjs`, and verify with `mise run validate`, `mise run lint`, `mise run test`, and Playwright browser tests.
- [ ] 4.2 Complete adversarial review of the OpenSpec change and independent code review against `CODING_STANDARDS.md` and `AGENTS.md`, addressing all confirmed findings.

## Workflow follow-up

- Follow `AGENTS.md` for pull request checks, archiving `add-document-reading-and-narration`, and release approval.
