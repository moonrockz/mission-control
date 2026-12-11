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
  - Write task and test automation scripts in MoonBit as standalone `.mbtx` files under `scripts/`, or under `checks/` for factory checks as the coding standards permit, never in bash or PowerShell.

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

### Campaign flow exception

`SOFTWARE_FACTORY.md` has two campaign flows. Each has one exception to the graduation rule above, and no exception to a different invariant in this file. This subsection is the exception of the campaign flow with landing waves. The next subsection is the exception of the CI-optimized campaign flow.

The campaign flow with landing waves delivers a group of changes through one integration branch for each landing wave.

- The yes of the user to the question at the start of a campaign is the explicit signal for `Focused` or `Rapid Prototyping` mode on the working branches of that campaign. In `Focused` mode, the capability set of a working branch is the capabilities of its change.
- A merge of a working branch into the integration branch of its landing wave is not the merge that needs `Strict`. The working branch can merge with the checks of its mode, when its change is complete and reviewed, and you reported each deferred check.
- The integration branch graduates to `Strict` mode before its pull request opens, and again before each later push to that pull request. It passes the pre-push and pre-PR gate of `.agents/skills/test-director/references/strict-mode.md`. No deferred check of a working branch stays open after that.
- Tick an OpenSpec task complete only after the integration branch that has its code passes `Strict`.
- A push of a working branch to a remote still runs the pre-push hook of `lefthook.yml` (`mise run ci:local -- --level wave`, which runs lint, validate and test). The exception does not change the hook.
- Without a yes to this flow, this exception does not apply.

### CI-optimized campaign flow exception

The CI-optimized campaign flow of `SOFTWARE_FACTORY.md` integrates a group of changes on one integration branch in squash waves, without pull requests, and delivers them in one final pull request. A squash wave is one squash commit on the integration branch.

- The yes of the user to this flow at the start of a campaign is the explicit signal for `Focused` mode on the working branches of that campaign. The capability set of a working branch is the capabilities of its change.
- A squash wave is not the merge that needs `Strict`. Its gate is `mise run ci:local` (the `wave` level: lint, validate and test) on the integration branch with the wave, on the platform that runs the work. A run on a different platform is optional, unless the user asks for strict checks on each system. Record the platform and the commit of each run: the text report of `mise run ci:local` goes into the body of the squash commit and the comment on the issue of the campaign.
- The integration branch graduates to `Strict` mode before the final pull request opens, and again before each later push to that pull request, for example a squash wave that corrects a failed CI job. It passes the pre-push and pre-PR gate of `.agents/skills/test-director/references/strict-mode.md`. No deferred check of a working branch stays open after that.
- The archive wave comes after the `Strict` gate and changes only `openspec/`. It needs no second `Strict` run, but it passes `mise run validate:openspec`.
- Tick an OpenSpec task complete only after the integration branch passes `Strict`. The ticks go into the first push of the final pull request, and no squash wave before it has a tick.
- A push of a working branch to a remote still runs the pre-push hook of `lefthook.yml`. The exception does not change the hook.
- Without a yes to this flow, this exception does not apply.

### Spike flow exception

The spike flow of `SOFTWARE_FACTORY.md` runs a time-limited investigation on a `spike/<name>` branch that is never merged and opens no pull request.

- Because a spike branch is never merged and opens no pull request, it skips writing or running tests and skips the `Strict` gate.
- Invariants 2, 4 and 5 still apply: every commit must compile cleanly without warnings, pass the pre-commit hook of `lefthook.yml` (`moon fmt --check` and `moon check --deny-warn`, never `--no-verify`), and keep secret-handling rules intact (no tokens, secrets, cookies or view keys in code, screenshots or findings).
- Without owner approval of the spike plan and time limit, this exception does not apply. A spike branch must never be merged into `main` or an integration branch.

Without a yes to a campaign flow or an approved spike, each merge needs `Strict`.

## 7. CI and scarce-runner hygiene

- Keep OS-agnostic unit, law, and acceptance tests on Linux (`mise run test` / `mise run check`). Add a test to `.github/actions/smoke-tests/action.yml` **only** when its behavior depends on the operating system (processes, paths/symlinks, native C/Clang/Extism compilation, desktop packaging, archive installation, or guest-kit toolchains).
- Never bypass or weaken `checks/baseline/ci-runner-budget/` (`mise run validate:factory`). Do not add unconditional macOS or Windows jobs to `.github/workflows/ci.yml`, do not add a `pull_request` trigger to release workflows, and do not schedule more than one `macos-latest` runner concurrently in any workflow.
