# Design

## Context

See [proposal.md](proposal.md) for motivation. Mission Control authenticates browser tabs on `127.0.0.1` with an `HttpOnly`, `SameSite=Strict` session cookie plus an origin-scoped view key kept in browser storage (`app/access`). Previously, creating a session required navigating to `GET /?access_token=...` via `mission-control web`. When the server restarts, existing tabs lose their session and have no way to re-authenticate in place.

## Goals / Non-Goals

**Goals:**
- Let a user re-authenticate an existing browser tab without losing its hash route, using a short 8-digit code generated from the CLI.
- Keep brute-force resistance strong despite the smaller 8-digit keyspace by enforcing single-use consumption, a 5-minute TTL, constant-time comparison, and 5-failure global code invalidation.
- Preserve strict loopback origin isolation for both `POST /session/redeem` and pasted launch links.

**Non-Goals:**
- Replacing the 10-minute link token used by `mission-control web` and the desktop app.
- Adding remote authentication or persistent sessions across restarts.

## Decisions

The reconnection sequence below illustrates how the CLI, server, and browser cooperate across [AUTH-1](#auth-1-pure-immutable-access-code-state-machine), [AUTH-2](#auth-2-header-only-post-sessionredeem-with-no-body), and [UI-1](#ui-1-in-place-reconnect-dialog-and-strict-loopback-url-parsing).

### Reconnect Flow

```mermaid
sequenceDiagram
  participant User
  participant CLI as mission-control token
  participant Server as Mission Control Server
  participant Web as Browser Tab (apps/web)

  User->>CLI: mission-control token
  CLI->>Server: POST /control/code (X-Mission-Control-Secret)
  Server-->>CLI: 200 { code: "4829-1037", expires_in_seconds: 300 }
  CLI-->>User: Copies code to clipboard, prints XXXX-XXXX
  User->>Web: Enters 8-digit code in Reconnect dialog
  Web->>Server: POST /session/redeem (X-Mission-Control-Token: 4829-1037)
  Server-->>Web: 200 Set-Cookie + { key: "<view-key>" }
  Web->>Web: Store view key and reload on current hash route
```

### AUTH-1. Pure immutable access-code state machine

`pkgs/server/core` defines `AccessCode` and `AccessCodes` as immutable pure values:
- `AccessCode::of_bytes` consumes 32 random bytes (4 bytes per digit via `u32 % 10`) so modulo bias is negligible (`< 1e-9`), and `AccessCode` redacts itself as `<access-code>` in `Debug` output with no `Show` or JSON serializer.
- `AccessCodes` tracks issued codes with their 300-second expiry and consecutive failure count. A valid redemption consumes that code and resets the failure counter; five consecutive failures invalidate all pending codes and return `LockedOut`.
- **Alternatives considered:** Storing mutable arrays of strings in `Site` was rejected because it violates the functional-core/imperative-shell boundary and complicates property-based testing.

### AUTH-2. Header-only `POST /session/redeem` with no body

`POST /session/redeem` accepts the candidate code or link token in `X-Mission-Control-Token` with an empty request body (returning `413` if a body is present and `400` if the header is missing). Because custom headers trigger a CORS preflight and `Site` already rejects any cross-site `Origin` or non-loopback `Host` with `403`, another web page cannot silently submit a code or token.
- **Alternatives considered:** Accepting JSON bodies or URL query parameters was rejected to avoid leaking secrets in URLs/logs and to avoid adding an unauthenticated JSON body parser surface.

### UI-1. In-place reconnect dialog and strict loopback URL parsing

The Rabbita web UI keeps a pure `ReconnectDraft` state machine (with private fields and smart constructors) supporting 8 separate digit inputs (with multi-digit paste and backspace navigation) and a raw token/link mode.
- The page's HTTP origin is captured once at startup in `apps/web/main.mbt` and stored on `Model` so `Model::step` stays pure.
- Any pasted launch URL is parsed through `LocalLaunchUrl::parse`, which requires `http://`, host `127.0.0.1` or `localhost`, an explicit valid port (`1..65535`), and zero userinfo (`@`), blocking open-redirect and userinfo phishing URLs (`http://127.0.0.1:3090@evil.example/`). The inline 403 no-session page applies the same check using the browser `URL` API (`u.username === "" && u.password === ""`).
- Terminal connection states (`Restarted`, `Stopped`) clear any open `diagram_overlay` so a lightbox backdrop can never block access to the reconnect dialog.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| 8 decimal digits have smaller entropy ($10^8$) than a 256-bit link token. | Single-use redemption, 5-minute TTL, constant-time comparison, and 5-failure global code invalidation limit online guessing probability to $5 / 10^8$. |
| System clipboard tools may be unavailable in headless or SSH environments. | Clipboard copy is best-effort; `mission-control token` still prints the code and succeeds, and `--no-copy` skips the clipboard cleanly. |
| Pasted launch links could be crafted to redirect a browser off loopback. | Both `LocalLaunchUrl::parse` (web UI) and the 403 page validate protocol, loopback hostname, explicit port, and empty userinfo before navigating. |
