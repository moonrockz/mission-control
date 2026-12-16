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

const root = fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(), "mc-pictures-")));
fs.writeFileSync(path.join(root, "gitconfig"), "[user]\n\tname = Maya\n\temail = maya@example.com\n");

// The command, its server and Git read no setting of the machine. `gh` is the substitute in this folder.
const env = {
  ...Object.fromEntries(Object.entries(process.env).filter(([name]) => !/^(GIT|GH|GITHUB)_/i.test(name))),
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

async function takePictures(browser, link, projectId, theme) {
  const page = await browser.newPage({
    viewport: { width: 1080, height: 900 },
    deviceScaleFactor: 2,
    colorScheme: theme,
    reducedMotion: "reduce",
  });
  const main = page.getByRole("main");
  const button = name => page.getByRole("button", { name, exact: true });
  // Each picture shows one thing: the part of the view from the top of `first` to the end of `last`.
  const shoot = async (name, first, last = first, margin = 0) => {
    const width = page.viewportSize().width;
    const start = await first.boundingBox();
    const end = await last.boundingBox();
    const x = margin ? 0 : start.x;
    await page.screenshot({
      path: path.join(out, `${name}-${theme}.webp`),
      type: "webp",
      quality: 88,
      animations: "disabled",
      clip: {
        x,
        y: start.y - margin,
        width: margin ? width : start.width,
        height: end.y + end.height - start.y + 2 * margin,
      },
    });
  };

  await page.goto(link);
  await expect(page.getByRole("status").getByText("Connected", { exact: true })).toBeVisible();
  if (theme === "light") await skipSetup(page, main);

  // Home in Zen mode: the question and the first task with its details.
  const task = main.getByRole("button", { name: /Search without a signal/ }).first();
  const question = main.getByRole("heading", { level: 1 });
  await task.click();
  await page.locator("#mc-zen").click();
  await expect(page.getByText("Exit Zen")).toBeVisible();
  await page.evaluate(() => document.activeElement.blur());
  const toTop = () =>
    main.locator(".mc-today").evaluate(view => {
      for (let part = view; part; part = part.parentElement) part.scrollTop = 0;
    });
  await toTop();
  await shoot("home", question, task, 20);
  await page.setViewportSize({ width: 430, height: 1200 });
  await toTop();
  await shoot("home-phone", question, task, 16);
  await page.keyboard.press("Escape");

  // A review: one requirement, and beside it the score and the gates of the change.
  await page.setViewportSize({ width: 1180, height: 780 });
  await page.evaluate(hash => (location.hash = hash), `#/projects/${projectId}`);
  await page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: "Delivery", exact: true }).click();
  await page.getByRole("tab", { name: "Switch to Review" }).click();
  await button("Collapse project header").click();
  await page.getByRole("button", { name: /Resume: Search without a signal/ }).click();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Search" }).last().click();
  await expect(page.getByText("Find a saved manual underground")).toBeVisible();
  const requirement = page.locator(".mc-spec-req");
  // With the sidebar open, the requirement has about the width of a phone.
  await shoot("review-phone", requirement);
  await button("Hide primary sidebar").click();
  await expect.poll(async () => (await requirement.boundingBox()).width).toBeGreaterThan(500);
  await shoot("review", requirement);
  const score = page.getByText("Scorecard & Rego Gates");
  console.log(await score.evaluate(e => { const r=[]; for(;e&&r.length<5;e=e.parentElement) r.push(e.tagName+"."+e.className); return r; }));
  await shoot("gates", score.locator("xpath=../.."));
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
    for (const theme of ["light", "dark"]) await takePictures(browser, run(root, cli, "web", "--no-open"), id, theme);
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
