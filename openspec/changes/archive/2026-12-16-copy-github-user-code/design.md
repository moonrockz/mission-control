# Design

## Context

GitHub supplies a short user code for display and a separate device credential held by the server. The [Account requirements](../../../specs/app/account/spec.md) limit display to the initiating view. The same prompt serves linking and selected repository checks.

## Goals / Non-Goals

Sam can explicitly export the displayed code to the system clipboard, with a choice to visit GitHub. No automatic paste, clipboard inspection, persistence or additional GitHub authority.

## Decisions

### GH-1. Bind copying to the prompt

Use two buttons in the pending panel. A dedicated effect carries the choice without code text. The browser reads the displayed code at the gesture, requests a write and limits completion to the same live prompt and latest click. Repeated polls leave the controls mounted. Report blocked writes and keep the address visible if a browser blocks opening. Never send the code to the existing generic copy message or to telemetry.

Retire the pending write when the model leaves approval or the user code changes, before the next repaint. Also check that the same code element and value are still on screen. A poll changes the request epoch even when it leaves that element in place. Test keyboard navigation from the manual link through both buttons to Cancel.

### GH-2. Keep GitHub out of the desktop renderer

Open only the fixed HTTPS device page with no opener or referrer. Proton rejects new windows by default. Intercept only an exact device URL with a user gesture, pass a constant to a system browser launcher, then deny the embedded window. Keep existing navigation restrictions. A launch request cannot prove the destination opened. Show a manual fallback.

### GH-3. Preserve the terminal session

Keep the existing protected prompt and polling loop. Map C, O, Q and the poll interval to distinct outcomes. Use the existing clipboard port with standard input. A copy can take longer than the remaining lifetime. For O, poll after copying and request the fixed destination only on success with the same code still pending. Test expiry during the write. Keep feedback independent of the code. Remote and headless sessions retain manual entry.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Clipboard history or device sync may retain a code | Explain that before copying. Never clear unrelated clipboard data. |
| Browser permissions or popup policy block an action | Keep the code, manual link and Cancel available. Test failure and late results with a synthetic clipboard. |
| Clipboard helper or user agent outlives the prompt | Do not promise erasure. Leave expiry and single-use confirmation with the server. |
