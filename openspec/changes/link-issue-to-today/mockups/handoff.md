# Issue planning and Claude Code verification

Use the [approved issue journey](../issue-to-today-assisted.html) with the [delivery brief](../issue-to-today-assisted.md.txt).
The [shared connection design](../claude-provider-connections.html) governs the account default and pinned assistance override.
The [settings reference](../claude-connection-settings.html) covers editing and diagnostics.
The [earlier usage reference](../assist-usage-method.html) supplies diagnostic examples only.
The scene menu, synthetic inputs and simulated events belong to the references.

Damian approved the shared connection design on 2026-12-16. The default follows the existing trusted launcher on upgrade. A saved override affects setup and issue assistance together. A connection never grants additional workspace permissions. The external session is user-operated and has its own permissions. Its login, billing and charges cannot be established by Mission Control.

## What to review

1. In Today, open an assigned issue or track a URL. Check the workspace and GitHub identity. Tracking alone creates no assignment or follow.
2. Preview a new proposal, or compare and link an existing one. Review Purpose and Scope, select a writable bundle and create a linked Draft. Exercise the same steps with `mission-control work plan <issue-url>`.
3. Edit either file. Check that the comparison rejects stale edits. Record the Draft review, mark it Ready, review that specific Ready revision and confirm the handoff. Only a check on the merged revision can satisfy verification. Follow an unassigned issue privately, return from Knowledge and unfollow without erasing its links.
4. Open **Settings → Application → Claude Code** or `mission-control config claude`. Check the default, save an override, change the default and reset the override. Opening settings or editing a connection cannot send a model request. Revisit the draft and review sources again.
5. Use synthetic content only. Inspect each source, request or transfer once, review evidence and edit a suggestion. Confirm that applying it changes only the draft. Try a cancelled request and a mismatched or stale return. Confirm that manual edits remain available.

## Independent evidence

The enterprise baseline used isolated Git archives at `f7af71c4` and `7f37fa34`. Each passed 9/9 checks across Chromium, WebKit and Firefox on macOS ARM64. The test uses the real Agents panel and a compiled offline executable. It covers a streamed reply, follow-up in the same session, CLI health and resume, and Studio. The candidate repeats Agents with no preference and with each assistance override. A deliberate bare-mode injection in a disposable copy failed both turns as expected.

The first host candidate `bf88a412` failed qualification on both ARM64 hosts. Windows could not resolve CommonApplicationData in the isolated probe and refused the permissive temporary parent. WSL used a 9p drive source absent from the fixtures. Revision `ec91dee9b81d6be4cd54d71c73921eaebead2d3d` supplied SystemDrive, protected the Windows fixture directory and recognized the verified drive mount. The production ACL and policy checks remain mandatory.

| Host and scope | Positive observations | Negative tests and limits |
| --- | --- | --- |
| Windows ARM64 10.0.26300, host suite | 21/21 with ordinary TEMP and 21/21 with a protected TEMP. Installed Claude Code 2.1.348 help and local binary probe passed separately. | Hostile parent, missing option, unexpected tool, orphan input, stale source, cancellation and managed policy refusals. Three POSIX-only cases and link/FIFO subcases do not run. |
| WSL2 Ubuntu 26.04 ARM64 6.18.33.2, host suite | 21/21 with private temporary storage. Installed Claude Code 2.1.332 help and local binary probe passed separately. | Policy and mount cases, invalid streams, cancellation tree and stale sources. Windows ACL case does not run. A teardown kill reported an already exited process. |

Both used MoonBit 1.0.0-rc1+3c0520448 and Bun 1.4.5. Broad suite counts include guarded tests. The installed binary was outside the broad run's PATH. Its separate probe used help and version only.

## Client and provider matrix

All automated model results use local doubles or synthetic guided returns. The isolated Bedrock route exercises only an allowlisted AWS environment, region and model. An approved profile or SSO configuration uses the reviewed external handoff. A handoff does not verify direct Bedrock access.

| Platform and client | Positive offline evidence | Negative evidence or gap |
| --- | --- | --- |
| macOS ARM64, web | Chromium, WebKit and Firefox exercised setup, issue planning, guided return, field editing, explicit save and return. Agents used the trusted launcher with each assistance override. | Cancellation, unavailable provider, oversized return, rejected evidence and preserved edits. A setup navigation failure at 0e859bb3 was corrected in 0dc6f5d7. The full suite exposed a color swatch selector collision after integration. Scoping it to the Color scheme group fixed all three engines. |
| macOS ARM64, interactive CLI | Isolated setup and issue responses, editing and deliberate save, guided review, CLI health and same-session resume. | Cancellation with unsaved work, mismatched returns, withheld excerpts and stale authorization. |
| Windows ARM64, web | The stand-alone host checks above reached a compiled test provider. | Combined Chromium at `0e859bb3` could not reliably find Git on the host. The web setup, issue and Agents cases failed. A successful host probe does not establish a web pass. |
| Windows ARM64, interactive CLI | Issue planning passed on `0e859bb3`. | Two pseudo-terminal cancellation tests skipped. Other combined cases were blocked or failed. Across both clients 1 of 17 passed, 2 skipped and 14 failed. |
| WSL2 ARM64, web | Chromium at `0e859bb3` exercised issue creation and return, setup, the inherited Agents session with a streamed follow-up and Studio. | Each of three override cases lacked a test distribution marker. Setup failed to return to suggestions. |
| WSL2 ARM64, interactive CLI | The combined run passed all four issue cases across the two clients, six of seven setup cases, and CLI health, discovery and resume. | The three override setups failed in CLI configuration. Across both clients 13 of 17 passed. |
| Linux outside WSL, web and CLI | Coverage selected in the pull request includes browser, native and portable jobs. | Await the results for this revision. |

The combined server suite at `0e859bb3` passed 28/32 on Windows and 14/32 on WSL. Bun added an architecture marker even with an empty environment on ARM64 Windows. One setup case timed out. Several isolated fixtures omitted the WSL distribution. The production refusal for a missing distribution remains in force.

The correction at `4031c06b50709098b651a98a54ee8c0bb05610d6` includes the main refresh, setup return, portable Git discovery, isolated user and system configuration, synthetic WSL marker and a check for the specific Windows ARM64 marker. Cancellation must now return its own reason within 15 seconds of acknowledged startup, before the provider timeout. Combined Windows and WSL reruns remain pending. The machine was unreachable at the last request. Use the results on the corrected build when they arrive. Keep installed binary probes, automated doubles and user attestations separate.

## Repeat the isolated checks

Use disposable checkouts and private temporary, home and system and user configuration directories. Clear provider credentials and personal configuration. Use pinned MoonBit, Bun, Node and Playwright. Run these commands separately on each host.

```text
moon test pkgs/server/assist_host_wbtest.mbt pkgs/server/setup_assist_wbtest.mbt pkgs/agents/providers/claude --target native --deny-warn
moon test pkgs/server/issue_plan_wbtest.mbt pkgs/server/issue_provider_wbtest.mbt pkgs/server/setup_assist_wbtest.mbt pkgs/server/setup_assist_preferences_wbtest.mbt pkgs/server/claude_bedrock_wbtest.mbt pkgs/server/claude_preferences_wbtest.mbt pkgs/server/agents_claude_wbtest.mbt --target native --deny-warn
moon build apps/cli/native --target native --frozen --deny-warn
```

Set `MISSION_CONTROL_TEST_CLI` to the absolute path of the emitted native executable and `NODE_PATH` to the parent node_modules directory of the pinned Playwright test package. Use Chromium on the Windows and WSL hosts. Run all three engines for the integration gate.

```text
playwright test -c tests/launch-browser/playwright.config.cjs --project=chromium -g "Issue planning|Assist setup|managed Claude"
```

## Local integration gate

The integration revision `442ffc3ca706e6e0e33c3a07325a97e3988f08b0` has the same tree as the correction above. On macOS ARM64, formatting, lint, validation, bundle freshness and OpenSpec checks passed. The last seven files changed test fixtures only. The affected tests passed again on that tree, with 40/40 each on native and Wasm and 51/51 launch cases across the three browsers with the release executable.

The combined application at `ef17e4ff` passed Wasm 4,472/4,472, Wasm GC 3,072/3,072, JavaScript 4,530/4,530 and native 4,710/4,710. The native build ran with three jobs after the initial build exhausted available memory. Browser checks passed 324 launch cases, 3 storage cases, 39 policy cases and 6 supplementary checks. Native and Wasm launch scenarios each passed 11/11 at `c4e0d2ec`. All 40 scripts passed at `dea2d543`. The site build, site checks and three updated guides passed at `0091c511`. The later fixture adjustments did not change application, site or script inputs.

At `442ffc3ca706e6e0e33c3a07325a97e3988f08b0` a disposable copy of the browser harness paired the real CLI and Settings on macOS. Five cases ran on each of Chromium, WebKit and Firefox. The first attempt matched the Claude Code color swatch as well as navigation. Scoping the test to Settings sections gave 15/15 passes. A synthetic credential pair showed IAM and model access guidance. A named profile showed the guided route and SSO caveat. A conflicting Anthropic key, changed region and changed model each produced a refusal. Neither client displayed the credential markers or profile name. The executable received no model input.

In an isolated Chromium run on the integrated application at `0091c511`, Guidepup Virtual Screen Reader 0.33 read the issue URL, default connection and external request controls. Axe checked contrast, names, labels and relevant ARIA attributes. A first pass found low-contrast Settings badges and a rail 20 pixels wider than the available space. The integrated fixes passed the same checks. A separate repetition on `dea2d543` checked 200% CSS zoom and 390-pixel forced colors. The keyboard test checks focus through settings and return. These are automated checks. A person using VoiceOver or NVDA has not attested this build.

The standards, product, interaction and adversarial reviews led to regression checks for stable issue identity, permission loss, cancellation, stale sources, interrupted writes, unmatched tool events, route changes and resumed sessions. Keep the host and client verification tasks open until the remaining evidence is available.

## Owner checks

No model credentials, authenticated requests or cloud spend were approved for this campaign. Record the exact build, host, client and workflow with **Pending**, **Confirmed** or **Failed**. Past success with the Agents panel is baseline evidence only. Damian accepted user attestation for real enterprise access.

| Workflow | Windows | WSL | Evidence needed |
| --- | --- | --- | --- |
| Existing enterprise Agents | Pending | Pending | Upgrade with the trusted configuration intact. Select Claude, receive a streamed answer and follow up in the same session. |
| Isolated API, setup and issue assistance | Pending | Pending | For web and CLI separately, confirm a reviewed sample response, edit it and apply only to a draft. |
| Native Bedrock, setup and issue assistance | Pending | Pending | For web and CLI separately, confirm the intended enterprise route with an approved sample and inspect the returned evidence. |
| Guided subscription or enterprise profile | Pending | Pending | Verify login in the same external terminal, transfer the reviewed packet and return matching JSON to the unchanged draft. Record the actual method separately. |

On failure, open **Review diagnostics** in Claude Code settings or the configuration command. Check the stage and the observed outcome. Edit or discard the summary before voluntarily copying it to Add feedback. Omit transcripts, private paths, identifiers, endpoints, credentials and environment values. No automatic submission is part of this check.
