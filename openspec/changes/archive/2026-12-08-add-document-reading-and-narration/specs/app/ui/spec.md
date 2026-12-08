## ADDED Requirements

### Requirement: Document estimated reading time
WHEN the UI renders a Markdown document in the Review or Knowledge Base reader, the UI SHALL display an estimated reading time derived purely from the document body (omitting YAML frontmatter) at 200 words per minute for prose, 100 words per minute for fenced code blocks, and 15 seconds per fenced diagram, with total duration equal to the sum of section durations.

#### Scenario: Display reading time for a document with prose, code, and diagrams
- **WHEN** a user opens a Markdown document that has YAML frontmatter, prose sections, a fenced code block, and a fenced `mermaid` diagram in Review or Knowledge Base
- **THEN** the document header and inspector show the formatted reading time (`< 1 min read` or `N min read`) without counting frontmatter lines, and the total seconds equal the sum of all section seconds

#### Scenario: Empty or very short document never shows zero minutes
- **WHEN** a user opens a short document with 25 words of prose
- **THEN** the document header displays `< 1 min read` rather than `0 min read`

### Requirement: Optional per-section reading times
The UI SHALL hide per-section reading times by default and SHALL provide synchronized toggles inline beside the document reading time, in Settings -> Reading & Narration, and in the Command Palette, persisted in the browser. WHILE per-section reading times are enabled, the UI SHALL show each section's estimated reading time on Structured cards, Structured specification requirement headers, Preview `##` headings, and the Knowledge Base outline.

#### Scenario: Toggle per-section reading times from the document header
- **WHEN** a user enables `Section times` in the Review or Knowledge Base reader
- **THEN** each section card, `##` heading, and Knowledge Base outline entry displays its section duration badge (`< 1 min` or `N min`), and the preference stays enabled on reload

#### Scenario: Default state keeps section headings uncluttered
- **WHEN** the UI opens in a fresh browser with no stored preference
- **THEN** per-section reading time badges are not rendered until the user enables them

### Requirement: Section-aware browser voice narration
WHILE voice narration is enabled in preferences, the UI SHALL provide a document `Listen` control, a compact active playback bar (`Pause`/`Resume`, `Stop`, previous/next section, speed `0.75x` to `2x`, and active section label), and per-section read controls that highlight the active section. The UI SHALL omit frontmatter, strip Markdown and inline HTML, keep spoken chunks within 240 characters, speak short cues for code and diagrams, and stop playback automatically when navigating away.

#### Scenario: Listen to a document from a chosen section and step between sections
- **WHEN** a user activates the read control on section 2 of a multi-section document and then activates `Next section`
- **THEN** the UI speaks the clean text chunks starting at section 2, highlights the active section, advances to section 3 on `Next section`, and speaks short cues instead of raw code or diagram source

#### Scenario: Navigating to another document stops narration
- **WHEN** voice narration is speaking a document and the user switches to a different document or perspective
- **THEN** the UI cancels active browser speech synthesis immediately and resets playback to idle

### Requirement: Voice narration preferences
The UI SHALL provide a `Reading & Narration` section in Settings where the user can disable voice narration, pick playback speed, filter and select a browser voice (prioritizing the browser language and capping rendered rows), and preview with `Test Voice`. WHEN the user disables voice narration, the UI SHALL hide read-aloud controls and stop active speech immediately.

#### Scenario: Disabling voice narration hides controls and stops speech
- **WHEN** narration is active and the user sets `Voice Narration` to `Off` in Settings or the Command Palette
- **THEN** active speech synthesis stops immediately, read-aloud controls disappear from document readers, and the preference stays `Off` on reload

#### Scenario: Oversized system voice catalogs remain responsive in Settings
- **WHEN** the browser reports more than 250 speech voices (such as Linux `espeak-ng` variant lists)
- **THEN** pure voice curation deduplicates and curates the list (keeping all base voices, the default voice, the saved voice, and preferred-language variants), and Settings filters by browser language or search text with a bounded rendered row cap

### Requirement: Safe speech fallback
IF browser speech synthesis is absent, blocked, stalls before starting, or fails at runtime, THEN the UI SHALL reset playback to idle, SHALL display a non-fatal status message naming the error code, and SHALL NOT crash or throw an uncaught exception.

#### Scenario: Browser speech failure degrades safely with diagnostic code
- **WHEN** browser speech synthesis is unavailable, stalls past the start timeout, or raises an utterance error such as `synthesis-failed` or `not-allowed`
- **THEN** the UI remains interactive, resets playback to idle, and displays a non-fatal status message naming the error code without throwing an uncaught exception
