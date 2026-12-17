// A one-use link to the isolated server owned by the launch scenario.
const { chromium, firefox, webkit, expect } = require("@playwright/test");
const engine = process.argv[2];
const link = process.env.MC_WORKBENCH_LINK;
delete process.env.MC_WORKBENCH_LINK;

async function check() {
  const browser = await ({ chromium, firefox, webkit })[engine].launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1240, height: 860 } });
    page.setDefaultTimeout(12000);
    await page.goto(link);
    const main = page.getByRole("main");
    const button = name => main.getByRole("button", { name, exact: true });
    const press = async name => {
      await expect(button(name)).toBeEnabled();
      await button(name).press("Enter");
    };
    const field = key => main.locator("#improvement-" + key);
    const choose = async value => {
      await field("operation").selectOption(value);
      await expect(field("operation")).toHaveValue(value);
    };
    const status = field("status");
    await page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: /^Home/ }).click();
    if (process.env.MC_RETRY === "yes") {
      await expect(main.getByRole("tab", { name: "Today", exact: true })).toHaveAttribute("aria-selected", "true");
      await page.keyboard.press("7");
      await press("Improvements");
      await press("Evidence and trials");
      const rows = main.locator(".mc-automation-detail");
      await expect(rows).toContainText("gamma · Skipped · stale revision · preview again");
      await expect(rows).toContainText("alpha · Applied");
      await expect(rows).toContainText("beta · Applied");
      await expect(rows).toContainText("Trial · cancelled");
      await expect(rows).toContainText("Trial · expired");
      await expect(rows).toContainText("Suppressed");
      await expect(rows).toContainText("Completed · late");
      await expect(rows).toContainText("promotion-decision");
      await press("Preview selective adoption…");
      await field("runs").fill("gamma");
      await press("Preview selective adoption");
      await expect(rows).toContainText("gamma · selected · eligible");
      await expect(rows).toContainText("future · excluded · already current");
      await press("Adopt selected runs");
      await expect(status).toBeFocused();
      await expect(rows).toContainText("gamma · Applied");
      await press("Feedback");
      await checkFeedback(page, main, press, field);
      return;
    }
    await expect(main.getByText("Five minute cooldown", { exact: false }).first()).toBeVisible();
    if (process.env.MC_GUIDE_CAPTURE === "1" && engine === "chromium") {
      await main.screenshot({ path: "../docs/guides/improvements-home.png", animations: "disabled" });
    }
    await press("Owner · review trial impact");
    await expect(field("heading")).toBeFocused();
    await expect(main.locator(".mc-improvement-row.is-selected")).toContainText(process.env.MC_PLAN);
    await expect(main.locator(".mc-automation-detail")).toContainText("Repeated-checks");
    await choose("draft");
    await field("target").fill("run:parent");
    await field("learnings").fill(process.env.MC_LEARNING);
    await field("change").fill("Slow repeated checks");
    await field("measure").fill("Requests per hour");
    await press("Workflow");
    await expect(button("Workflow")).toHaveAttribute("aria-pressed", "true");
    await press("Improvements");
    await expect(field("change")).toHaveValue("Slow repeated checks");
    await expect(field("measure")).toHaveValue("Requests per hour");
    await press("Draft a plan");
    await expect(status).toBeFocused();
    await expect(main.locator(".mc-automation-detail")).toContainText("Child of parent");
    if (process.env.MC_GUIDE_CAPTURE === "1" && engine === "chromium") {
      await main.screenshot({ path: "../docs/guides/improvements-plans.png", animations: "disabled" });
    }
    await page.setViewportSize({ width: 480, height: 810 });
    const preview = async start => {
      await choose("preview-trial");
      await field("plan").fill(process.env.MC_PLAN);
      await field("runs").fill("alpha,beta");
      await field("rule").fill(process.env.MC_RULE);
      await field("start").fill(String(start));
      await field("end").fill(String(start + 3600000));
      await press("Preview trial");
    };
    await preview(Date.now() - 7200000);
    await expect(status).toContainText("Refresh and preview again");
    await expect(status).toBeFocused();
    await expect(button("Approve trial")).toHaveCount(0);
    await preview(Date.now());
    await expect(status).toContainText("Review the impact");
    await expect(main.locator(".mc-automation-detail")).toContainText("Baseline");
    await expect(button("Approve trial")).toBeVisible();
    const canvas = main.locator(".mc-automation");
    expect(await canvas.evaluate(node => node.scrollWidth <= node.clientWidth + 1)).toBeTruthy();
    await choose("preview-trial");
    await expect(button("Approve trial")).toHaveCount(0);
    await press("Refresh");
    await expect(status).toContainText("Up to date");
    await expect(main.locator(".mc-automation-detail")).toContainText("Child of parent");
    await press("Back to rules");
    await expect(main.locator("#improvement-open")).toBeFocused();
  } finally {
    await browser.close();
  }
}

// This host has no dispatch provider. Only the test owner's recorded build
// and check log are admissible. Never send a live handoff from a browser test.
async function checkFeedback(page, main, press, field) {
  const detail = main.locator("#feedback-detail");
  const open = page.locator("#capture-feedback");
  const note = "I lost the review stage when I returned to my work.";
  const claim = "Keep the selected review stage on return";
  await open.press("Enter");
  const dialog = page.getByRole("dialog", { name: "Add feedback" });
  const text = dialog.getByLabel("What did you notice?");
  await expect(text).toBeFocused();
  await text.fill("Discard me");
  await page.keyboard.press("Escape");
  await expect(dialog, "Escape should dismiss the draft").toBeHidden();
  await expect(page.locator("#feedback-text")).toHaveCount(0);
  await expect(open).toBeFocused();
  const keys = await page.getByRole("button", { name: /^Find/ }).getAttribute("aria-keyshortcuts");
  await page.keyboard.press(keys.split(" ")[0].replace(/K$/, "k"));
  const palette = page.locator("#palette-field");
  await palette.fill("Add feedback");
  await expect(page.getByRole("option", { name: /Add feedback/ })).toBeVisible();
  await palette.press("Enter");
  await expect(text).toHaveValue("");
  await text.fill(note);
  await dialog.getByLabel("Where you noticed it").fill("Plan · Share a resource");
  await dialog.getByLabel("About", { exact: true }).selectOption("work");
  await dialog.getByLabel("Subject reference").fill("task-1");
  const save = dialog.getByRole("button", { name: "Save feedback" });
  await expect(save).toBeEnabled();
  await save.press("Enter");
  await expect(dialog, "Save should return to the same view").toBeHidden().catch(async error => {
    const message = await dialog.locator("#feedback-error").allTextContents();
    throw Error("feedback error " + message.join(" ") + " " + error.message);
  });
  await expect(page.locator("#feedback-text")).toHaveCount(0);
  await main.getByRole("group", { name: "Feedback items" }).getByRole("button").filter({ hasText: note }).press("Enter");
  await expect(detail).toContainText("Plan · Share a resource");
  await press("Add to wave");
  await field("wave").fill("Workflow review");
  await press("Group feedback in a wave");
  await main.getByLabel("Feedback wave").selectOption("Workflow review");
  await press("Review feedback");
  await field("claim").fill(claim);
  await press("Propose outcome");
  await expect(detail).toContainText(claim);
  await expect(detail).toContainText(note);
  if (process.env.MC_GUIDE_CAPTURE === "1" && engine === "chromium") {
    await main.screenshot({ path: "../docs/guides/feedback-review.png", animations: "disabled" });
  }
  await press("Accept");
  await press("Accept learning");
  await press("Link intent");
  await field("intent").fill("improve-review");
  await press("Link an accepted learning to an intent");
  await press("Assign to me");
  await press("Confirm assignment");
  await press("Preview dispatch");
  const steps = "Open the review stage, switch diagrams and return.";
  await field("destination").fill("unpermitted");
  await field("steps").fill(steps);
  await press("Preview a handoff");
  await expect(field("status")).toContainText("Refresh to check access");
  await expect(main.getByRole("button", { name: "Authorize manual handoff" })).toHaveCount(0);
  await press("Refresh");
  await expect(field("steps")).toHaveValue(steps);
  await field("destination").fill("product-team");
  await press("Preview a handoff");
  await expect(detail).toContainText("nothing will be sent");
  await expect(detail).toContainText(claim);
  await expect(detail).toContainText("product-team");
  await press("Authorize manual handoff");
  await expect(field("status")).toContainText("Nothing was sent");
  await press("Record delivery");
  await field("kind").selectOption("build");
  await expect(field("outcome").locator("option")).toHaveCount(2);
  await field("outcome").selectOption({ index: 1 });
  await field("kind").selectOption("thread");
  await expect(field("outcome")).toHaveCount(0);
  await field("kind").selectOption("build");
  await expect(field("outcome")).toHaveValue("");
  await field("reference").fill("build-1");
  await field("revision").fill("rev-1");
  await press("Record external evidence");
  await expect(field("status")).toContainText("recorded");
  const home = page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: /^Home/ });
  const reloadToday = async action => {
    await home.click();
    const check = main.getByRole("button", { name: action, exact: true });
    await expect(check, action + " on return to Home").toBeVisible();
    await page.reload();
    await expect(main.getByRole("tab", { name: "Today", exact: true })).toHaveAttribute("aria-selected", "true");
    await expect(check, action + " on a fresh Today page").toBeVisible();
    await expect(main.getByText("Nothing needs you now.", { exact: true })).toHaveCount(0);
  };
  await reloadToday("Verify build");
  await press("Verify build");
  await expect(detail).toContainText(note);
  await expect(detail).toContainText("rev-1");
  await press("Open intent in Plan");
  const card = main.locator(".mc-zen-card", { hasText: "Keep review context" });
  await expect(card).toHaveClass(/selected/);
  await open.press("Enter");
  await expect(dialog.getByLabel("Where you noticed it")).toHaveValue(/Plan/);
  await page.keyboard.press("Escape");
  await expect(card).toBeVisible();
  const back = page.getByRole("button", { name: "Return to feedback", exact: true });
  // Find and Reading share the toolbar with the return link on a document.
  await page.getByRole("button", { name: "Hide primary sidebar" }).click();
  await page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: "Delivery" }).click();
  await page.getByRole("tab", { name: "Switch to Review" }).click();
  await page.getByRole("button", { name: /Resume: Keep review context/ }).click();
  await expect(page.locator("#mc-enter-reading")).toBeVisible();
  const bar = page.locator(".mc-shell-bar");
  for (const surface of ["Review", "Home"]) {
    if (surface === "Home") {
      await home.click();
      await expect(page.locator(".mc-home-bar")).toBeVisible();
    }
    for (const width of [320, 420, 600]) {
      await page.setViewportSize({ width, height: 800 });
      await expect(back).toBeVisible();
      // Compare layout boxes directly. WebKit rounds the intersection ratio of fractional pixels.
      // A resize can replace the controls between locating and measuring them.
      // Require a nonempty, attached set and the same bounds on every surface.
      await expect.poll(() => bar.locator("button:visible").evaluateAll(buttons => {
        if (!buttons.length || buttons.some(button => !button.isConnected)) {
          return ["Waiting for the current toolbar"];
        }
        return buttons.filter(button => {
          const box = button.getBoundingClientRect();
          const group = button.closest(".mc-shell-bar > div").getBoundingClientRect();
          return box.left < Math.max(0, group.left) - 1 || box.right > Math.min(innerWidth, group.right) + 1 ||
            box.top < -1 || box.bottom > innerHeight + 1;
        }).map(button => button.getAttribute("aria-label") || button.textContent);
      }), { message: `${surface} toolbar at ${width} px` }).toEqual([]);
    }
  }
  await back.press("Enter");
  await expect(detail).toContainText(claim);
  await expect(detail).toContainText("rev-1");
  await page.setViewportSize({ width: 420, height: 800 });
  expect(await main.locator(".mc-automation").evaluate(node => node.scrollWidth <= node.clientWidth + 1)).toBeTruthy();
  await press("Still an issue");
  await field("environment").fill(engine);
  await field("evidence").fill("check-log");
  await press("Reopen with evidence");
  await expect(detail).toContainText("Reopened");
  await reloadToday("Recheck issue");
  await press("Recheck issue");
  await expect(detail).toContainText("check-log");
  await press("Mark verified");
  await field("environment").fill(engine);
  await field("evidence").fill("check-log");
  await press("Confirm verification");
  await expect(detail).toContainText("Verified");
  await expect(detail).toContainText(note);
  await expect(main.locator(".mc-feedback-inbox")).toContainText("Failed");
  await expect(main.locator(".mc-feedback-inbox")).toContainText("Passed");
}

check().catch(error => {
  console.error("Improvement check failed in " + engine + " " + error.message.replace(/https?:\S+/g, "[link]").slice(0, 1250));
  process.exitCode = 1;
});
