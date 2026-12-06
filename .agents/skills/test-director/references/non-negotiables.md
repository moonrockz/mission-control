# Non-Negotiable Testing Invariants

These rules apply in **every** verification mode (`Strict`, `Focused`, `Rapid Prototyping`, and any future mode). Never relax them for speed or convenience.

## 1. Real behavioral correctness

- Verify observable behavior with `moonrockz/expect`.
- Group related independent assertions with `expect_all` and `s.expect` so one failure does not hide other failures. Keep prerequisite assertions outside `expect_all` when later assertions depend on their results.
- Never weaken, delete, skip, comment out, or fake an assertion to make a failing test pass.
- Never ship or declare done a feature with known broken behavior or failing assertions.

## 2. Clean compilation and zero warnings

- Every touched package MUST compile cleanly with warnings denied:
  ```shell
  mise exec -- moon check <pkg> --deny-warn --target <target>
  ```
- Never add a `warnings` override in `moon.pkg` without a comment that states the reason and the condition to remove it. Keep any override as narrow as possible.

## 3. Adherence to coding standards

- Follow `CODING_STANDARDS.md` in both production code and test code:
  - Functional core / imperative shell.
  - Domain Modeling Made Functional (no primitive obsession; parse, do not validate; smart constructors; discriminated unions and typestate; immutable value graphs; separation of wire/persistence DTOs from core business types).
  - Write task and test automation scripts in MoonBit as standalone `.mbtx` files under `scripts/`, never in bash or PowerShell.

## 4. Formatting before commit

- Run `mise run format` before you commit MoonBit code.
- Never bypass formatting checks or leave unformatted `.mbt` or `.mbtx` files in a commit.

## 5. Security and test isolation

- Never write tokens, secrets, cookies, or view keys into test traces, videos, screenshots, fixtures, or committed logs.
- Keep secret redaction intact in test harnesses (for example, `tests/launch-acceptance` and `tests/launch-browser` redact tokens and keys as `SECRET`).
- Keep Playwright traces, videos, and screenshots disabled in `tests/launch-browser/playwright.config.cjs`, because browser artifacts can contain a server access link.
- Keep test state isolated per test or scenario:
  - In Gherkin acceptance tests (`moonrockz/moonspec`), keep all mutable state inside each scenario's `World`.
  - In launch and browser tests, give each scenario its own temporary directory, `MISSION_CONTROL_HOME`, and free-port instance (such as `review-42`), and stop any started server on cleanup.

## 6. Explicit mode signaling and graduation

- `Strict` is always the default mode.
- Enter `Focused` or `Rapid Prototyping` only on an explicit user signal. Agents must never silently downgrade the verification level on their own.
- When working in `Focused` or `Rapid Prototyping` mode, explicitly list the selected capability set or slice, the checks you ran, and every check you deferred.
- Graduate back to `Strict` mode before pushing to a pull request, merging, or ticking an OpenSpec task complete.
