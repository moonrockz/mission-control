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

check().catch(error => {
  console.error("Improvement check failed in " + engine + " " + error.message.replace(/https?:\S+/g, "[link]").slice(0, 1250));
  process.exitCode = 1;
});
