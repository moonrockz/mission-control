// Called by the real launch scenario with a fresh project and a one-use link.
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const [, , engine, phase] = process.argv;
const project = process.env.MC_BUDGET_PROJECT;
const link = process.env.MC_BUDGET_LINK;
delete process.env.MC_BUDGET_LINK;

function prepare() {
  if (!project || fs.readdirSync(project).length !== 0) throw new Error("Expected an empty launch fixture");
  const env = Object.fromEntries(Object.entries(process.env).filter(([key]) => !/^GIT_/i.test(key)));
  env.GIT_CONFIG_NOSYSTEM = "1";
  env.GIT_ATTR_NOSYSTEM = "1";
  env.GIT_CONFIG_GLOBAL = path.join(path.dirname(project), "empty.gitconfig");
  env.GIT_TERMINAL_PROMPT = "0";
  function git(...args) {
    const result = spawnSync("git", ["-c", "user.name=Reviewer", "-c", "user.email=tester@example.com", ...args],
      { cwd: project, env, windowsHide: true, stdio: "ignore" });
    if (result.status !== 0) throw new Error("fixture git " + args[0]);
  }
  git("init", "-b", "main");
  const settings = path.join(project, ".mission-control");
  fs.mkdirSync(path.join(settings, "workflows"), { recursive: true });
  fs.writeFileSync(path.join(settings, "workflow.toml"), '[workflow]\npreset = "build"\n');
  fs.writeFileSync(path.join(settings, "workflows", "build.yaml"), [
    "workflow: build", "initial: review", "stages: [{id: review}]", "# Keep this note", "triggers:",
    "  - id: review", "    on: {event: run.budget_exceeded, budget: commits}",
    "    action: {kind: enlist_agent, role: delivery-manager}", "    policy: automatic", "",
  ].join("\n"));
  git("add", ".mission-control");
  git("commit", "-m", "Initial project");
  git("checkout", "-b", "feat/budget");
  const change = path.join(project, "openspec", "changes", "budget");
  fs.mkdirSync(change, { recursive: true });
  for (let i = 1; i <= 6; i++) {
    fs.appendFileSync(path.join(change, "tasks.md"), "- [ ] 1." + i + " Review scope\n");
    git("add", "openspec");
    git("commit", "-m", "Plan step " + i);
  }
}

async function controls(page, main, expect) {
  await page.evaluate(id => { location.hash = "#/projects/" + id; }, process.env.MC_BUDGET_ID);
  await expect(main.getByRole("heading", { name: "budget", exact: true })).toBeVisible();
  await page.keyboard.press("7");
  const button = name => main.getByRole("button", { name, exact: true });
  const press = async name => {
    await expect(button(name)).toBeEnabled();
    await button(name).press("Enter");
  };
  const rules = main.locator(".mc-automation-rule").filter({ hasText: "/build/review" });
  const row = rules.filter({ hasText: " · budget · " });
  const peer = rules.filter({ hasText: " · other · " });
  await expect(row).toContainText("run.budget_exceeded");
  await expect(row).toContainText("Access · Inspect");
  await row.press("Enter");
  const detail = main.locator(".mc-automation-detail");
  if (phase === "edit") {
    await expect(row).toContainText("Last result · answered");
    await press("Edit rule");
    await main.getByLabel("Workflow file").fill(".mission-control/workflows/build.yaml");
    await main.getByLabel("Required permission").selectOption("approval_required");
    await press("Compare changes");
    await expect(main.getByRole("heading", { name: "Effective rule after inheritance" })).toBeVisible();
    await expect(main.locator(".mc-automation-detail > pre")).toContainText("approval_required");
    await press("Save for future runs");
    await expect(main.getByText(/Saved for future runs/)).toBeVisible();
    await expect(row).toContainText("automatic");
    return;
  }
  const receipt = main.getByText(/Last receipt for this project/);
  async function confirm(name) {
    const before = await receipt.count() ? await receipt.innerText() : "";
    await press(name);
    await expect(main.getByRole("heading", { name: "Confirm change" })).toBeFocused();
    if (name.endsWith("all revisions")) {
      const affected = main.locator(".mc-automation-notice").filter({ hasText: "Affected runs you can inspect" });
      await expect(affected).toContainText("budget · sha256:");
      await expect(affected).toContainText("other · sha256:");
    }
    await press("Confirm");
    await expect(receipt).toBeVisible();
    if (name !== "Review revocation") await expect(receipt).not.toHaveText(before);
    await expect(main.getByText("Change recorded.", { exact: true })).toBeVisible();
    return (await receipt.innerText()).split(" · ").pop();
  }
  const revision = main.getByLabel("Saved revision");
  await revision.fill(process.env.MC_SAVED_REVISION);
  await expect(revision).toHaveValue(process.env.MC_SAVED_REVISION);
  await press("Review impact");
  await expect(detail).toContainText("Requests that will become obsolete · 0");
  await expect(detail).toContainText("Already underway · 0");
  await confirm("Adopt on this run");
  await expect(row).toContainText(process.env.MC_SAVED_REVISION);
  await expect(row).toContainText("approval_required");
  await confirm("Pause all revisions");
  await expect(row).toContainText("Paused");
  await expect(peer).toContainText("Paused");
  await confirm("Resume all revisions");
  await expect(row).toContainText("Pinned");
  await expect(peer).toContainText("Pinned");
  await main.getByLabel("Expiry in Unix milliseconds").fill("50000");
  const grant = await confirm("Review grant");
  await main.getByLabel("Grant reference").fill(grant);
  await confirm("Review revocation");
}

async function check() {
  const { expect, chromium, webkit, firefox } = require("@playwright/test");
  const browser = await ({ chromium, webkit, firefox })[engine].launch();
  try {
    const page = await browser.newPage();
    page.setDefaultTimeout(8000);
    await page.goto(link);
    const question = phase !== "answered";
    const verdict = question ? "ask-owner" : "answered";
    const main = page.getByRole("main");
    await page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: /^Home/ }).click();
    await expect(main.getByRole("tab", { name: "Today", exact: true })).toHaveAttribute("aria-selected", "true");
    if (phase === "edit" || phase === "adopt") {
      await controls(page, main, expect);
      return;
    }
    const flight = page.getByRole("region", { name: "Work in flight" });
    const actions = page.getByRole("region", { name: "Action items" });
    const focused = page.getByRole("region", { name: "Focused work" });
    const warning = actions.getByRole("listitem").filter({ hasText: "Off plan" });
    if (phase === "restricted") {
      await warning.locator(":scope > button").press("Enter");
      await focused.getByRole("button", { name: /^Show/ }).press("Enter");
      const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
      await expect(sidebar.getByText(/trigger history is restricted/)).toBeVisible();
      await expect(sidebar.locator(".mc-automation-event")).toHaveCount(0);
      await page.keyboard.press("7");
      const rule = main.locator(".mc-automation-rule").filter({ hasText: " · budget · " });
      await expect(rule).toContainText("History restricted");
      await rule.press("Enter");
      await expect(main.getByRole("button", {name:"Pause all revisions"})).toBeDisabled();
      await expect(main.getByText("Split the change")).toHaveCount(0);
      await expect(main.getByRole("button", {name:"Review grant"})).toHaveCount(0);
      return;
    }
    await expect(flight.getByRole("row").filter({ hasText: "feat/budget" })).toContainText(verdict);
    const item = actions.getByRole("listitem").filter({ hasText: "Split the work?" });
    await expect(item).toHaveCount(question ? 1 : 0);
    const count = actions.getByRole("group", { name: "Action items" });
    await expect(count).toHaveText(question ? "2" : "1");
    await expect(warning).toHaveCount(1);
    await (question ? item : warning).locator(":scope > button").press("Enter");
    if (question) await expect(focused.getByRole("heading", { name: "Split the work?" })).toBeVisible();
    if (phase === "respond") {
      await focused.getByRole("button", { name: "Review", exact: true }).press("Enter");
      await main.getByLabel("Your response").fill("Split the change");
      const review = main.getByRole("button", { name: "Review response" });
      await expect(review).toBeEnabled();
      await review.press("Enter");
      const confirm = main.getByRole("button", { name: "Confirm", exact: true });
      await expect(main.getByText(/Respond to .*Split the change/)).toBeVisible();
      await confirm.press("Enter");
      const result = main.locator(".mc-automation-event");
      await expect(result).toHaveCount(1);
      await expect(result).toContainText("answered");
      await expect(result).toContainText("Split the change");
      await expect(main.getByRole("heading", { name: "Owner question" })).toHaveCount(0);
      return;
    }
    await focused.getByRole("button", { name: /^Show/ }).press("Enter");
    const history = page.getByRole("complementary", { name: "Primary sidebar" }).locator(".mc-automation-event");
    await expect(history).toHaveCount(1);
    await expect(history).toContainText(verdict);
    await history.getByText("Execution details").press("Enter");
    await expect(history).toContainText("run.budget_exceeded");
    const expanded = history.locator("details[open]");
    for (const label of ["Actor · ", "Input · ", "Output · "]) {
      await expect(expanded.locator("p").filter({ hasText: label }).first()).toBeVisible();
    }
    if (!question) await expect(history).toContainText("Split the change");
    await history.getByRole("button", { name: "Inspect rule" }).press("Enter");
    await expect(main.getByRole("heading", { name: "Automation", exact: true })).toBeVisible();
    await expect(page.locator("#automation-detail")).toBeFocused();
    const detail = main.locator(".mc-automation-detail");
    await expect(detail).toContainText("/build/review");
    await expect(detail).toContainText(question ? "Split the work?" : "Split the change");
    await expect(detail.getByRole("heading", { name: "Owner question" })).toHaveCount(question ? 1 : 0);
  } finally {
    await browser.close();
  }
}

Promise.resolve().then(phase === "prepare" ? prepare : check).catch(error => {
  // Never return the browser's launch URL or a stack trace to the test log.
  console.error("Budget " + phase + " failed: " + error.message.replace(/https?:\S+/g, "[link]").slice(0, 800));
  process.exitCode = 1;
});
