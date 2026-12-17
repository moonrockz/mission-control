// Takes the pictures of the app for the front page of the documentation site, from the example
// project in `project/`. Start it with `mise run site:pictures`, which builds the command first.
const { chromium, expect } = require("@playwright/test");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const cli = process.env.MISSION_CONTROL_TEST_CLI;
const out = process.env.SITE_PICTURES_DIR;
if (!cli || !out) throw new Error("Run 'mise run site:pictures'.");
// Windows starts no script by its interpreter line, so it would find the real `gh` of the person.
if (process.platform === "win32") throw new Error("Take the pictures on Linux or macOS.");

const root = fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(), "mc-pictures-")));
fs.writeFileSync(path.join(root, "gitconfig"), "[user]\n\tname = Maya\n\temail = maya@example.com\n");

// The command, its server and Git read no setting of the machine. `gh` is the substitute in this folder.
const env = {
  ...Object.fromEntries(
    Object.entries(process.env).filter(([name]) => !/^(GIT|GH|GITHUB|XDG|MISSION_CONTROL)_/i.test(name)),
  ),
  HOME: path.join(root, "home"),
  XDG_CONFIG_HOME: path.join(root, "home", ".config"),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_CONFIG_GLOBAL: path.join(root, "gitconfig"),
  MISSION_CONTROL_HOME: path.join(root, "base"),
  MISSION_CONTROL_INSTANCE: "example",
  MISSION_CONTROL_BACKGROUND: "",
  PATH: __dirname + path.delimiter + process.env.PATH,
  USER: "maya",
  USERNAME: "maya",
  LOGNAME: "maya",
};
const run = (cwd, command, ...args) => {
  const done = spawnSync(command, args, { cwd, env, encoding: "utf8", timeout: 60_000 });
  if (done.status !== 0) throw new Error(`${path.basename(command)} ${args[0]} failed:\n${done.stderr}`);
  return done.stdout.trim();
};

// A project on a branch of its own. The branch has a pull request in `gh`.
const addProject = (name, branch, files) => {
  const folder = path.join(root, name);
  const git = (...args) => run(folder, "git", ...args);
  fs.mkdirSync(folder);
  git("init", "-q", "-b", "main");
  fs.writeFileSync(path.join(folder, "README.md"), `# ${name}\n`);
  git("add", ".");
  git("commit", "-q", "-m", "Start the example project");
  git("switch", "-q", "-c", branch);
  files(folder);
  git("add", ".");
  git("commit", "-q", "-m", "Start the change");
  run(root, cli, "project", "add", folder);
};

// Home offers a guided setup until each step has an answer. The example answers none of them.
async function skipSetup(page, main) {
  await page.locator("#mc-open-setup").click();
  const steps = 6;
  for (let skipped = 1; skipped <= steps; skipped++) {
    await main.getByRole("button", { name: "Skip for now" }).click();
    await expect(main.getByText("Skipped for now", { exact: true })).toHaveCount(skipped);
  }
  await main.getByRole("button", { name: "Go to Home" }).click();
}

async function takePictures(browser, link, projectId) {
  const page = await browser.newPage({
    viewport: { width: 1080, height: 900 },
    deviceScaleFactor: 2,
    colorScheme: "light",
    reducedMotion: "reduce",
  });
  const main = page.getByRole("main");
  const button = name => page.getByRole("button", { name, exact: true });
  // One picture for each theme, with no focus and no pointer on a control.
  const shoot = async (name, clip) => {
    await page.evaluate(() => document.activeElement.blur());
    const { width, height } = page.viewportSize();
    await page.mouse.move(width - 1, height - 1);
    for (const colorScheme of ["light", "dark"]) {
      await page.emulateMedia({ colorScheme });
      const file = path.join(out, `${name}-${colorScheme}.webp`);
      await page.screenshot({ path: file, type: "webp", quality: 88, animations: "disabled", clip });
    }
    await page.emulateMedia({ colorScheme: "light" });
  };

  await page.goto(link);
  await expect(page.getByRole("status").getByText("Connected", { exact: true })).toBeVisible();
  await skipSetup(page, main);
  await main.getByRole("button", { name: /Search without a signal/ }).first().click();
  await expect(main.getByRole("heading", { name: "Search without a signal" })).toBeVisible();
  await main.locator(".mc-today").evaluate(view => {
    for (let part = view; part; part = part.parentElement) part.scrollTop = 0;
  });
  // The repository actions can wrap above the list on a phone.
  const shootHome = async name => {
    const list = await main.locator(".mc-today-actions").boundingBox();
    await shoot(name, { x: 0, y: 0, width: page.viewportSize().width, height: Math.ceil(list.y + list.height) + 10 });
  };
  await shootHome("home");
  await page.setViewportSize({ width: 390, height: 900 });
  await shootHome("home-phone");

  // A review: one requirement, and beside it the score and the gates of the change.
  await page.setViewportSize({ width: 1218, height: 960 });
  await page.evaluate(hash => (location.hash = hash), `#/projects/${projectId}`);
  await page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: "Delivery", exact: true }).click();
  await page.getByRole("tab", { name: "Switch to Review" }).click();
  await button("Collapse project header").click();
  await page.getByRole("button", { name: /Resume: Search without a signal/ }).click();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "1 req" }).click();
  await expect(page.getByText("Find a saved manual underground")).toBeVisible();
  const requirement = page.locator(".mc-spec-req");
  // With the sidebar open, the requirement has about the width of a phone.
  await shoot("review-phone", await requirement.boundingBox());
  await button("Hide primary sidebar").click();
  await expect.poll(async () => (await requirement.boundingBox()).width).toBeGreaterThan(500);
  const list = await page.locator(".mc-dock-navigation").boundingBox();
  const end = await requirement.boundingBox();
  const x = list.x + list.width;
  await shoot("review", { x, y: list.y, width: page.viewportSize().width - x, height: end.y + end.height + 24 - list.y });
  await page.close();
}

(async () => {
  let browser;
  try {
    addProject("field-manuals", "search-without-a-signal", folder =>
      fs.cpSync(path.join(__dirname, "project"), folder, { recursive: true }),
    );
    for (const [name, branch] of [["search-lib", "read-local-index"], ["parts-catalog", "part-numbers"]])
      addProject(name, branch, folder => fs.writeFileSync(path.join(folder, "notes.md"), `# ${branch}\n`));
    browser = await chromium.launch();
    fs.mkdirSync(out, { recursive: true });
    const projects = run(root, cli, "project", "list", "--format", "jsonl").split("\n").map(line => JSON.parse(line).project);
    const { id } = projects.find(({ name }) => name === "field-manuals");
    await takePictures(browser, run(root, cli, "web", "--no-open"), id);
  } finally {
    await browser?.close();
    spawnSync(cli, ["stop"], { env, cwd: root });
    fs.rmSync(root, { recursive: true, force: true, maxRetries: 20, retryDelay: 200 });
  }
})().catch(error => {
  // An error of Playwright can have the address, and the address has a token.
  console.error(String(error.stack ?? error).replace(/[A-Za-z0-9_-]{43,}/g, "SECRET"));
  process.exit(1);
});
