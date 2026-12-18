// Use the launch suite's isolated server, browser context and synthetic projects.
const { expect } = require("@playwright/test");
const fs = require("node:fs");
const path = require("node:path");

const names = ["Home", "Intents", "Agents", "Delivery", "Knowledge", "Linked Data", "Processes", "People"];
const preference = "mission-control-sidebar-presentation";
const wide = { width: 1200, height: 900 };
const narrow = { width: 360, height: 460 };
const strip = page => page.getByRole("navigation", { name: "Main" });
const destinations = page => strip(page).locator("button[aria-keyshortcuts]");
const current = page => strip(page).locator('[aria-current="page"]');
const options = page => page.getByRole("group", { name: "Sidebar", exact: true });

async function appearance(page) {
  await strip(page).getByRole("button", { name: /Open Settings/ }).press("Enter");
  await expect(page.locator("#settings-back")).toBeFocused();
  await page.getByRole("navigation", { name: "Settings sections" })
    .getByRole("button", { name: /Appearance & Layout/ }).press("Enter");
  await expect(options(page)).toBeVisible();
  await expect(options(page).getByRole("button", { name: "Icons and names" })
    .locator(".mc-sidebar-mini")).toHaveText(names.slice(0, 3));
}

async function choose(page, compact) {
  const button = options(page).getByRole("button", { name: compact ? "Icons only" : "Icons and names" });
  await button.press("Space");
  await expect(button).toBeFocused();
  await expect(options(page).getByRole("button", { pressed: true })).toHaveCount(1);
  await expect(button).toHaveAttribute("aria-pressed", "true");
  await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(compact ? 0 : 8);
}

// Inspect all eight buttons in the same rendered frame, including off-screen
// destinations on a short screen. Keyboard scrolling is checked separately.
async function layout(page) {
  return strip(page).evaluate(nav => {
    const bounds = nav.getBoundingClientRect();
    const buttons = Array.from(nav.querySelectorAll("button[aria-keyshortcuts]"), button => {
      const box = button.getBoundingClientRect();
      const icon = button.querySelector("svg").getBoundingClientRect();
      const label = button.querySelector(".mc-strip-label");
      const text = label?.getBoundingClientRect();
      return {
        name: button.getAttribute("aria-label"),
        key: button.getAttribute("aria-keyshortcuts"),
        tooltip: button.title,
        icon: icon.width > 0 && icon.height > 0 && !!button.querySelector('[aria-hidden="true"] svg'),
        label: label?.innerText ?? "",
        fits: !text || (text.width > 0 && text.top >= icon.bottom && text.bottom <= box.bottom + 0.5 &&
          text.left >= bounds.left && text.right <= bounds.right && label.scrollWidth <= label.clientWidth + 1),
      };
    });
    return { buttons, width: bounds.width, left: document.querySelector(".mc-work-area").getBoundingClientRect().left };
  });
}

module.exports = ({ test, open, connected, stripItem, showPerspective }) => {
  test("Narrow headers keep the project switcher reachable", async ({ page, machine }) => {
    const link = machine.link("library");
    await open(page, link, `#/projects/${machine.projectId("library")}`);
    const switcher = page.getByRole("button", { name: /^Switch project or workspace / });
    for (const width of [360, 390]) {
      await page.setViewportSize({ width, height: 780 });
      for (const name of ["Intents", "Delivery"]) {
        await stripItem(page, name).click();
        if (name === "Delivery") {
          await page.getByRole("tab", { name: "Switch to Build" }).click();
        }
        await expect(switcher).toBeVisible();
        await switcher.focus();
        await expect(switcher).toBeFocused();
        await expect(switcher).toBeInViewport({ ratio: 1 });
        expect(await switcher.evaluate(button => {
          const box = button.getBoundingClientRect();
          const label = button.querySelector(".mc-cut");
          return box.width >= 44 && box.height >= 24 && label.clientWidth > 0 &&
            label.scrollWidth <= label.clientWidth + 1 &&
            button.contains(document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2));
        })).toBe(true);
      }
    }
  });

  for (const [scheme, appearanceName, contrast] of [
    ["moonrockz", "light", "standard"], ["moonrockz", "dark", "high"],
    ["halloween", "light", "standard"], ["halloween", "dark", "standard"],
    ["halloween", "light", "high"], ["halloween", "dark", "high"],
  ]) {
    test(`Sidebar navigation in ${scheme} ${appearanceName} ${contrast}`, async ({ page, machine, browserName }) => {
      const link = machine.link("library");
      await open(page, link, `#/projects/${machine.projectId("library")}`);
      await page.evaluate(([scheme, mode, contrast]) => {
        localStorage.setItem("mission-control-color-scheme", scheme);
        localStorage.setItem("mission-control-appearance", mode);
        localStorage.setItem("mission-control-contrast", contrast);
        localStorage.setItem("mission-control-sidebar-width", "340");
      }, [scheme, appearanceName, contrast]);
      await page.reload();
      await connected(page);
      await expect(current(page)).toHaveAccessibleName("Intents");
      const root = page.locator(".mc-shell-root");
      const widths = [];
      for (const compact of [false, true]) {
        for (const viewport of [wide, narrow]) {
          await page.setViewportSize(viewport);
          await expect(root).toHaveAttribute("data-scheme", scheme);
          await expect(root).toHaveAttribute("data-appearance", appearanceName);
          await expect(root).toHaveAttribute("data-contrast", contrast);
          await expect(root).toHaveCSS("--rui-sidebar-width", "340px");
          await expect(strip(page).getByRole("separator")).toHaveCount(1);
          await expect(strip(page).locator('[aria-label="Knowledge"] + hr + button')).toHaveAccessibleName("Linked Data");
          const expected = names.map((name, i) => ({
            name, key: String(i + 1), tooltip: `${name} (${i + 1})`, icon: true, label: compact ? "" : name, fits: true,
          }));
          const width = (await layout(page)).width;
          if (viewport === wide) widths.push(width);
          for (const [i, name] of names.entries()) {
            await page.keyboard.press(String(i + 1));
            await expect(current(page)).toHaveAccessibleName(name);
            expect.soft(await layout(page), `${viewport.width}px, ${name}`).toEqual({ buttons: expected, width, left: width });
          }
          // Forced colors add a border to the current item. Check the widest name.
          if (browserName === "chromium" && scheme === "moonrockz" && contrast === "high") {
            await page.emulateMedia({ forcedColors: "active" });
            await page.keyboard.press("5");
            await expect(current(page)).toHaveAccessibleName("Knowledge");
            await expect(current(page)).toHaveCSS("border-left-width", "2px");
            expect.soft(await layout(page)).toEqual({ buttons: expected, width, left: width });
            await page.emulateMedia({ forcedColors: "none" });
          }
        }
        await page.keyboard.press("4");
        await appearance(page);
        await expect(current(page)).toHaveAccessibleName("Delivery");
        await expect(options(page).getByRole("button", { pressed: true })).toHaveAccessibleName(compact ? "Icons only" : "Icons and names");
        await choose(page, !compact);
        await expect(current(page)).toHaveAccessibleName("Delivery");
        await page.keyboard.press("Escape");
        await expect(options(page)).toHaveCount(0);
        await expect(current(page)).toHaveAccessibleName("Delivery");
        await page.reload();
        await connected(page);
        await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(compact ? 8 : 0);
      }
      expect(widths[1]).toBeLessThan(widths[0]);
    });
  }

  test("Sidebar keeps names for an unknown value and the session choice when storage fails", async ({ page, machine }) => {
    await open(page, machine.link("sample"));
    await page.evaluate(key => localStorage.setItem(key, "unknown"), preference);
    await page.reload();
    await connected(page);
    await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(8);
    await page.addInitScript(key => {
      for (const method of ["getItem", "setItem"]) {
        const original = Storage.prototype[method];
        Storage.prototype[method] = function (name, ...args) {
          if (name === key) throw new DOMException("Storage unavailable", "SecurityError");
          return original.call(this, name, ...args);
        };
      }
    }, preference);
    await page.reload();
    await connected(page);
    await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(8);
    await appearance(page);
    await choose(page, true);
    await page.keyboard.press("Escape");
    await stripItem(page, "Knowledge").click();
    await expect(current(page)).toHaveAccessibleName("Knowledge");
    await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(0);
    await appearance(page);
    await expect(options(page).getByRole("button", { pressed: true })).toHaveAccessibleName("Icons only");
  });

  test("Sidebar scrolls to focused destinations and bottom actions in a short window", async ({ page, machine, browserName }) => {
    // macOS WebKit includes buttons in the tab order with Option-Tab.
    const tab = browserName === "webkit" && process.platform === "darwin" ? "Alt+Tab" : "Tab";
    await page.setViewportSize(narrow);
    await open(page, machine.link("sample"));
    await appearance(page);
    await page.getByRole("group", { name: "Contrast", exact: true }).getByRole("button", { name: "High" }).click();
    for (const compact of [false, true]) {
      await choose(page, compact);
      await page.keyboard.press("Escape");
      await stripItem(page, names[1]).focus();
      const buttons = [...names, /Open Settings/, /Stop Mission Control/, /^Account/];
      const forward = buttons.map((name, i) => [name, i === 0 ? "Shift+" + tab : tab]);
      const backward = buttons.slice(0, -1).reverse().map(name => [name, "Shift+" + tab]);
      for (const [name, key] of [...forward, ...backward, ...forward.slice(1)]) {
        await page.keyboard.press(key);
        const focused = strip(page).locator("button:focus-visible");
        await expect(focused).toHaveAccessibleName(name);
        await expect(focused).toBeInViewport({ ratio: 1 });
        await expect(focused).toHaveCSS("outline-style", "solid");
        await expect(focused).toHaveCSS("outline-width", "3px");
        expect.soft(await focused.evaluate(el => {
          const frame = el.closest("nav").getBoundingClientRect();
          const b = el.getBoundingClientRect();
          const edge = 3 + parseFloat(getComputedStyle(el).outlineOffset);
          return Math.min(b.left - frame.left, frame.right - b.right, b.top - frame.top, frame.bottom - b.bottom) >= edge - .5;
        }), String(name)).toBe(true);
      }
      await page.keyboard.press("Enter");
      await expect(page.getByRole("combobox", { name: "Default persona" })).toBeInViewport();
      await page.keyboard.press("Escape");
      if (!compact) await appearance(page);
    }
  });

  test("Sidebar restores each presentation after Reading and Zen", async ({ page, machine }) => {
    const repo = machine.gitRepo("library");
    const change = path.join(repo, "openspec", "changes", "sharing");
    fs.mkdirSync(change, { recursive: true });
    fs.writeFileSync(path.join(change, "proposal.md"), "# Share a guide\n\n## Why\nHelp readers find a guide.\n");
    machine.run("project", "add", repo);
    await open(page, machine.run("web", "--no-open"), `#/projects/${machine.projectId("library")}`);
    await showPerspective(page, "Review");
    await page.getByRole("button", { name: /Resume: Share a guide/ }).click();
    for (const compact of [true, false]) {
      await appearance(page);
      await choose(page, compact);
      await page.keyboard.press("Escape");
      for (const name of ["Zen", "Reading"]) {
        const toggle = page.getByRole("button", { name, exact: true });
        await toggle.click();
        await expect(page.locator(".mc-strip")).toBeHidden();
        await page.keyboard.press("Escape");
        await expect(toggle).toBeFocused();
        await expect(current(page)).toHaveAccessibleName("Delivery");
        await expect(destinations(page).locator(".mc-strip-label")).toHaveCount(compact ? 0 : 8);
      }
    }
  });
};
