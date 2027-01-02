// The web UI of a real server, which the real `mission-control` command starts. Each test
// has its own base folder and the instance `review-42`, which has a free port.
const { test: base, expect } = require("@playwright/test");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const recorder = require("./recorder.cjs");

const cli = process.env.MISSION_CONTROL_TEST_CLI;
if (!cli) throw new Error("MISSION_CONTROL_TEST_CLI is not set. Run 'mise run test:browser'.");

// A token, a secret, a cookie or a view key.
const hideSecrets = text => text.replace(/[A-Za-z0-9_-]{43,}/g, "SECRET");

// A button of the strip of icons, the navigation landmark `Main` (design UI-1).
const stripItem = (page, name) =>
  page.getByRole("navigation", { name: "Main" }).getByRole("button", { name, exact: true });

// Shows a perspective. Plan is the view of the strip item `Intents`, Knowledge is the view of
// `Knowledge`, and Delivery opens Roadmaps before the run perspectives.
const showPerspective = async (page, name) => {
  if (name === "Build" || name === "Review") {
    await stripItem(page, "Delivery").click();
    await page.getByRole("tab", { name: `Switch to ${name}` }).click();
  } else {
    await stripItem(page, name === "Plan" ? "Intents" : name).click();
  }
};

// The environment of the command, of its server and of each Git of a test. It has no setting of
// the machine, so a setting of one machine does not change a result:
// - Git reads only `configFile`: no configuration of the user or of the system, no attributes of
//   the system, and no Git variable of the shell. For example, Git for Windows sets
//   `core.autocrlf` for the system, and a file that Git writes then has other line ends than on
//   Linux.
// - `gh` reads its configuration from the empty folder `ghConfig`, and gets no token from the
//   shell, so it has no login. The page then shows no GitHub profile of the machine.
// - The name of the user is `tester`, so the local profile is the same on each machine.
const isolatedEnv = (inherited, configFile, ghConfig) => ({
  ...Object.fromEntries(
    Object.entries(inherited).filter(
      ([name]) =>
        !/^(GIT|GH)_/i.test(name) &&
        !/^(GITHUB_TOKEN|GITHUB_ENTERPRISE_TOKEN|USER|USERNAME|LOGNAME)$/i.test(name),
    ),
  ),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_ATTR_NOSYSTEM: "1",
  GIT_CONFIG_GLOBAL: configFile,
  GH_CONFIG_DIR: ghConfig,
  USER: "tester",
  USERNAME: "tester",
});

// The text of the one configuration file of each Git of a test. Git also reads an attributes
// file and an ignore file of the user, from a default path. The two paths here are files that
// are not there, so Git reads no such file. `folder` is the folder of the test.
const isolatedGitConfig = folder => {
  // Git reads `\` in a configuration file as the start of an escape.
  const inFolder = name => path.join(folder, name).replaceAll("\\", "/");
  return [
    "[user]",
    "\tname = Test User",
    "\temail = test@example.com",
    "[core]",
    "\tautocrlf = false",
    "\teol = lf",
    `\tattributesFile = ${inFolder("no-gitattributes")}`,
    `\texcludesFile = ${inFolder("no-gitignore")}`,
    "",
  ].join("\n");
};

// Resolve Git before reducing PATH. Scoop and portable Git can live outside
// Program Files. Keep the installation's own tools, never the shim directory.
function fixtureTools(runGit, cwd) {
  if (process.platform !== "win32") return ["/usr/bin", "/bin"];
  const helpers = runGit(cwd, "--exec-path");
  if (!path.isAbsolute(helpers)) {
    throw new Error("Cannot locate the test Git installation.");
  }
  const candidates = [path.resolve(helpers, "../../../cmd"), path.resolve(helpers, "../../bin"), helpers];
  const git = candidates.find(dir => fs.existsSync(path.join(dir, "git.exe")));
  if (!git) throw new Error("Cannot find git.exe in the test Git installation.");
  return [path.join(process.env.SystemRoot, "System32"), git];
}

const test = base.extend({
  // The command, and folders for projects.
  machine: async ({}, use, testInfo) => {
    const root = fs.realpathSync.native(fs.mkdtempSync(path.join(os.tmpdir(), "mc-browser-")));
    // The one configuration of each Git and of `gh` of the test: of the test, of the command and
    // of the server.
    const gitConfig = path.join(root, "gitconfig");
    fs.writeFileSync(gitConfig, isolatedGitConfig(root));
    const ghConfig = path.join(root, "gh-config");
    fs.mkdirSync(ghConfig);
    const env = {
      ...isolatedEnv(process.env, gitConfig, ghConfig),
      MISSION_CONTROL_HOME: path.join(root, "base"),
      MISSION_CONTROL_INSTANCE: "review-42",
      MISSION_CONTROL_BACKGROUND: "",
    };
    const transcript = [];
    const run = (...args) => runWithInput("", ...args);
    const runWithInput = (input, ...args) => {
      const done = spawnSync(cli, args, { input, cwd: root, env, windowsHide: true, encoding: "utf8", timeout: 40_000 });
      transcript.push(hideSecrets(`$ mission-control ${args.join(" ")}\n${done.stdout}${done.stderr}exit ${done.status}`));
      if (done.status !== 0) throw new Error(transcript.at(-1));
      return done.stdout.trim();
    };
    const runIn = (cwd, ...args) => {
      const done = spawnSync(cli, args, { input: "", cwd, env, windowsHide: true, encoding: "utf8", timeout: 40_000 });
      transcript.push(hideSecrets(`$ (cd ${cwd} && mission-control ${args.join(" ")})\n${done.stdout}${done.stderr}exit ${done.status}`));
      return { status: done.status, stdout: done.stdout.trim(), stderr: done.stderr.trim() };
    };
    const instance = path.join(root, "base", "instances", "review-42");
    const runGit = (cwd, ...args) => {
      const done = spawnSync("git", args, { cwd, env, windowsHide: true, encoding: "utf8", timeout: 20_000 });
      if (done.status !== 0) throw new Error(`git ${args.join(" ")} failed:\n${done.stdout}${done.stderr}`);
      return done.stdout.trim();
    };
    // Git older than 2.32 does not know GIT_CONFIG_GLOBAL, and reads the file of the user.
    const identity = spawnSync("git", ["config", "--global", "--get", "user.name"], {
      cwd: root, env, windowsHide: true, encoding: "utf8", timeout: 20_000,
    });
    if (identity.stdout.trim() !== "Test User") {
      throw new Error(
        `Git does not read the configuration file of the test. Use Git 2.32 or later.\n${identity.stdout}${identity.stderr}`,
      );
    }
    let stopped = false;
    const machine = {
      root,
      // Stops the server at the end of a test, one time.
      stop: () => {
        if (stopped) return;
        stopped = true;
        run("stop");
      },
      env,
      fixtureTools: () => fixtureTools(runGit, root),
      isolateProviderHome: home => isolateProviderHome(machine, home),
      setEnv: (key, value) => { env[key] = value; },
      run,
      runWithInput,
      runIn,
      instance,
      // Runs Git in a folder. A test must not start Git in another way, because that Git reads
      // the configuration of the machine.
      git: runGit,
      // Makes a folder in the folder of the test.
      folder: name => {
        const folder = path.join(root, "code", name);
        fs.mkdirSync(folder, { recursive: true });
        return folder;
      },
      // Initializes a Git repository with one commit on main.
      gitRepo: name => {
        const folder = machine.folder(name);
        runGit(folder, "init", "-b", "main");
        fs.writeFileSync(path.join(folder, "README.md"), `# ${name}\n`);
        runGit(folder, "add", "README.md");
        runGit(folder, "commit", "-m", "initial");
        return folder;
      },
      // Attaches a linked Git worktree on a new branch.
      gitWorktree: (repoFolder, name, branch) => {
        const wt = path.join(root, "worktrees", name);
        fs.mkdirSync(path.dirname(wt), { recursive: true });
        runGit(repoFolder, "worktree", "add", "-b", branch, wt);
        return wt;
      },
      // Initializes a bare Git repository with zero worktrees.
      bareGitRepo: name => {
        const folder = machine.folder(name);
        runGit(folder, "init", "--bare");
        return folder;
      },
      // Lists all projects from the server as parsed JSONL project records.
      projects: () => {
        const out = run("project", "list", "--format", "jsonl");
        if (!out) return [];
        return out.split("\n").filter(Boolean).map(line => JSON.parse(line).project);
      },
      // Returns the deterministic URN ID of a listed project by name or title.
      projectId: name => {
        const found = machine.projects().find(p => p.name === name || p.title === name);
        if (!found) throw new Error(`project '${name}' not found in list`);
        return found.id;
      },
      // Adds folders to the list, and gives a link of the server.
      link: (...names) => {
        for (const name of names) run("project", "add", machine.folder(name));
        return run("web", "--no-open");
      },
      // Tells each browser view to open a project, as the desktop app will do.
      show: async (port, project) => {
        const { secret } = JSON.parse(fs.readFileSync(path.join(instance, "server.json"), "utf8")).record.Running;
        const request = encodeURIComponent(JSON.stringify({ project, surface: "Browser" }));
        const reply = await fetch(
          `http://127.0.0.1:${port}/control/call?command=show_project&request=${request}`,
          { method: "POST", headers: { "X-Mission-Control-Secret": secret } },
        );
        expect(reply.status).toBe(200);
      },
    };
    try {
      await use(machine);
    } finally {
      try {
        machine.stop();
      } finally {
        if (testInfo.status !== testInfo.expectedStatus) {
          const log = path.join(instance, "server.log");
          console.log([...transcript, fs.existsSync(log) ? hideSecrets(fs.readFileSync(log, "utf8")) : ""].join("\n"));
        }
        fs.rmSync(root, { recursive: true, force: true, maxRetries: 20, retryDelay: 200 });
      }
    }
  },
  // A page that has no error of its script, also when the server stops. The report comes before
  // the stop, because the stop changes the page.
  page: async ({ page, machine }, use, testInfo) => {
    const errors = [];
    page.on("pageerror", error => errors.push(String(error)));
    await page.addInitScript(recorder.install);
    await use(page);
    if (errors.length > 0 || testInfo.status !== testInfo.expectedStatus) {
      console.log(await recorder.report(page));
    }
    machine.stop();
    // The errors that the page sent before this answer are here now.
    if (!page.isClosed()) await page.evaluate(() => 0).catch(() => {});
    expect(errors).toEqual([]);
  },
});

const connected = page => expect(page.getByRole("status").getByText("Connected", { exact: true })).toBeVisible();
const title = (page, name) => expect(page.getByRole("main").getByRole("heading", { name, exact: true })).toBeVisible();
const row = (page, name) => page.getByRole("complementary", { name: "Primary sidebar" }).getByRole("button", { name });
const palette = page => page.getByRole("dialog").getByRole("combobox");
const selected = page => page.locator("[role=option][aria-selected=true]");
const remove = page => page.getByRole("main").getByRole("button", { name: "Remove project from list" });
// The control of a project card in the primary sidebar that removes the project.
const cardRemove = (page, name) =>
  page
    .getByRole("complementary", { name: "Primary sidebar" })
    .getByRole("group", { name: `Actions for ${name}`, exact: true })
    .getByRole("button", { name: "Remove project from list" });

// Playwright calls an element visible when a parent with hidden overflow cuts it off. This check
// compares its box with the box of each parent that cuts, and with the window.
async function expectNotCut(locator, what, { vertical = true } = {}) {
  const cut = await locator.evaluate((el, vertical) => {
    const box = el.getBoundingClientRect();
    const out = (outer, name) => {
      if (box.left < outer.left - 1 || box.right > outer.right + 1) return name;
      return vertical && (box.top < outer.top - 1 || box.bottom > outer.bottom + 1) ? name : null;
    };
    if (box.width === 0 || el.scrollWidth > el.clientWidth + 1 && getComputedStyle(el).overflowX !== "visible") return "itself";
    for (let parent = el.parentElement; parent; parent = parent.parentElement) {
      if (getComputedStyle(parent).overflowX === "visible") continue;
      const by = out(parent.getBoundingClientRect(), parent.className || parent.tagName);
      if (by) return by;
    }
    return out({ left: 0, top: 0, right: innerWidth, bottom: innerHeight }, "the window");
  }, vertical);
  expect(cut, `${what} is cut`).toBeNull();
}

test("Test Voice replaces active speech and reports the browser error code", async ({ page, machine }) => {
  await page.addInitScript(() => {
    const calls = [];
    let active;
    let canceling = false;
    const synthesis = {
      paused: true,
      getVoices: () => [],
      resume() {
        calls.push("resume");
        this.paused = false;
      },
      speak(utterance) {
        calls.push("speak");
        if (canceling || this.paused) {
          utterance.onerror({ error: "interrupted" });
          return;
        }
        active = utterance;
      },
      cancel() {
        calls.push("cancel");
        if (!active) return;
        const canceled = active;
        active = undefined;
        canceling = true;
        canceled.onerror({ error: "interrupted" });
        setTimeout(() => { canceling = false; }, 0);
      },
    };
    Object.defineProperty(window, "speechSynthesis", { value: synthesis });
    Object.defineProperty(window, "SpeechSynthesisUtterance", { value: class {} });
    window.speechFixture = {
      calls,
      fail() {
        const failed = active;
        active = undefined;
        failed.onerror({ error: "synthesis-failed" });
      },
    };
  });
  await open(page, machine.link("Speech"));
  await page.getByRole("button", { name: "Open Settings" }).click();
  await page.getByRole("button", { name: /Reading & Narration/ }).click();
  const testVoice = page.getByRole("button", { name: "Test Voice" });
  const calls = () => page.evaluate(() => window.speechFixture.calls);
  await testVoice.click();
  await expect.poll(calls).toEqual(["resume", "speak"]);
  await testVoice.click();
  await expect.poll(calls).toEqual(["resume", "speak", "cancel", "speak"]);
  await page.evaluate(() => window.speechFixture.fail());
  const error = page.getByRole("status").getByText(/browser speech error \(synthesis-failed\)/);
  await expect(error).toBeVisible();
  await testVoice.click();
  await expect(error).toBeHidden();
});

test("Review reader shows reading time, toggles section times, narrates sections, and hides controls when disabled", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("reading-e2e");
  const changeDir = path.join(repo, "openspec", "changes", "demo-reading");
  fs.mkdirSync(changeDir, { recursive: true });
  fs.writeFileSync(
    path.join(changeDir, "proposal.md"),
    [
      "---",
      "title: Demo Reading Proposal",
      "status: active",
      "---",
      "# Demo Reading Proposal",
      "",
      "## Why",
      "",
      "First section prose explains the goal clearly.",
      "",
      "## What Changes",
      "",
      "Second section prose describes the implementation.",
      "Long line ".repeat(100),
      ...Array.from({ length: 48 }, (_, i) => "Detail " + i),
      "",
      "[View example](demo.html)",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(path.join(changeDir, "demo.html"), "<h1>Example</h1>");
  await page.addInitScript(() => {
    const spoken = [];
    let canceledCount = 0;
    let active;
    const synthesis = {
      paused: false,
      speaking: false,
      getVoices: () => [
        { voiceURI: "en-default", name: "English Default", lang: "en-US", default: true },
      ],
      resume() {
        this.paused = false;
      },
      speak(utterance) {
        active = utterance;
        this.speaking = true;
        spoken.push(utterance.text);
        if (typeof utterance.onstart === "function") utterance.onstart();
      },
      cancel() {
        canceledCount += 1;
        this.speaking = false;
        active = undefined;
      },
    };
    Object.defineProperty(window, "speechSynthesis", { value: synthesis });
    Object.defineProperty(window, "SpeechSynthesisUtterance", {
      value: class {
        constructor(text) {
          this.text = text;
        }
      },
    });
    window.readingSpeechFixture = {
      spoken,
      canceledCount: () => canceledCount,
    };
  });
  machine.run("project", "add", repo);
  const projId = machine.projectId("reading-e2e");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "reading-e2e");

  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Demo Reading Proposal/ }).click();

  // Document reading time is visible and per-section badges start hidden.
  await expect(page.locator(".mc-reading-time-pill")).toContainText("min read");
  await expect(page.locator(".mc-section-time-badge")).toHaveCount(0);

  // Toggling Section times shows badges and aligns frontmatter sections at 0 and 1.
  const sectionTimesBtn = page.getByRole("button", { name: "Section times" });
  await sectionTimesBtn.click();
  await expect(sectionTimesBtn).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator(".mc-section-time-badge")).toHaveCount(2);
  await expect(page.locator('section[data-speech-section="0"]')).toContainText("Why");
  await expect(page.locator('section[data-speech-section="1"]')).toContainText("What Changes");

  // Reloading preserves the per-section reading time preference.
  await page.reload();
  await connected(page);
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Demo Reading Proposal/ }).click();
  await expect(page.locator(".mc-section-time-badge")).toHaveCount(2);

  // Reading is a layout over the original format, with its own focus and speech controls.
  const button = name => page.getByRole("button", { name, exact: true });
  await button("Source").click();
  const source = page.locator(".mc-review-canvas .mc-code-viewer-body");
  const position = el => [el.scrollLeft, el.scrollTop, el.closest(".mc-review-canvas").scrollTop];
  await source.evaluate(el => {
    el.scrollTo(65, 115);
    el.closest(".mc-review-canvas").scrollTop = 115;
  });
  const offset = await source.evaluate(position);
  expect(offset[0]).toBeGreaterThan(0);
  expect(offset[1] + offset[2]).toBeGreaterThan(0);
  await button("Reading").click();
  await page.keyboard.press("Escape");
  await expect(button("Reading")).toBeFocused();
  expect(await source.evaluate(position)).toEqual(offset);
  await button("Zen").click();
  await expect(page.locator(".mc-strip")).toBeHidden();
  await expect(page.locator(".mc-dock-slot:visible")).toHaveCount(0);
  await button("Reading").click();
  await expect(page.locator("#mc-reading-scroll")).toBeFocused();
  expect(await page.evaluate(() => window.readingSpeechFixture.spoken)).toEqual([]);
  await button("Contents").press("Enter");
  await expect(page.getByRole("dialog", { name: "Contents" })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(button("Contents")).toBeFocused();
  await button("Reading preferences").click();
  await button("Larger text").click();
  await expect(page.locator("#mc-reading-scroll")).toHaveCSS("font-size", "19px");
  await page.keyboard.press("Escape");
  await button("Playback speed 1x").click();
  await expect(button("Playback speed 1.25x")).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem("mission-control-speech-rate"))).toBe("1.25");
  await page.setViewportSize({ width: 390, height: 740 });
  await button("Read aloud").click();
  await expect(page.locator(".mc-spoken")).toHaveText("Why");
  await button("Pause").click();
  await button("Resume").click();
  await button("Next section").click();
  await expect(page.locator(".mc-spoken")).toHaveText("What Changes");
  await expect(button("Stop reading")).toBeInViewport();
  await button("Stop reading").click();
  await page.keyboard.press("Escape");
  await expect(button("Reading")).toBeFocused();
  await expect(button("Exit Zen")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(button("Zen")).toBeFocused();
  await page.setViewportSize({width:1100,height:700});
  await expect(button("Source")).toHaveAttribute("aria-pressed","true");
  await button("Structured").click();

  // Opening an attachment hides the reader and must also cancel speech.
  await button("Reading").click();
  await button("Read aloud").click();
  await expect(button("Pause")).toBeVisible();
  const beforeAttachment = await page.evaluate(() => window.readingSpeechFixture.canceledCount());
  const exampleLink = button("View example");
  await exampleLink.scrollIntoViewIfNeeded();
  const readerScroll = page.locator("#mc-reading-scroll");
  const linkOffset = await readerScroll.evaluate(el => el.scrollTop);
  expect(linkOffset).toBeGreaterThan(0);
  await exampleLink.click();
  await expect(page.locator("#mc-review-example")).toBeVisible();
  await expect.poll(() => page.evaluate(() => window.readingSpeechFixture.canceledCount())).toBeGreaterThan(beforeAttachment);
  await button("Back to document").click();
  await expect(exampleLink).toBeFocused();
  await expect(button("Read aloud")).toBeVisible();
  expect(await readerScroll.evaluate(el => el.scrollTop)).toBe(linkOffset);
  await page.keyboard.press("Escape");

  // Listen speaks section 0 and Next section highlights section 1.
  await page.getByRole("button", { name: "Read document aloud" }).click();
  await expect(page.locator('section[data-speech-section="0"]')).toHaveAttribute("aria-current", "true");
  await page.getByRole("button", { name: "Next section" }).click();
  await expect(page.locator('section[data-speech-section="1"]')).toHaveAttribute("aria-current", "true");
  await expect.poll(() => page.evaluate(() => window.readingSpeechFixture.spoken)).toContain("What Changes");

  // Navigating away to Plan stops active speech immediately.
  const beforeNavCancel = await page.evaluate(() => window.readingSpeechFixture.canceledCount());
  await page.keyboard.press("2");
  await expect.poll(() => page.evaluate(() => window.readingSpeechFixture.canceledCount())).toBeGreaterThan(beforeNavCancel);

  // Return to Review reader, start Listen again, then disable Voice Narration in Settings
  // and verify disable itself triggers a fresh cancellation and hides read controls.
  await page.keyboard.press("4");
  await page.getByRole("tab", { name: "Switch to Review" }).click();
  await page.getByRole("button", { name: "Read document aloud" }).click();
  await expect(page.locator('section[data-speech-section="0"]')).toHaveAttribute("aria-current", "true");
  await page.getByRole("button", { name: "Open Settings" }).click();
  await page.getByRole("button", { name: /Reading & Narration/ }).click();
  const beforeDisableCancel = await page.evaluate(() => window.readingSpeechFixture.canceledCount());
  await page.getByRole("group", { name: "Voice narration" }).getByRole("button", { name: "Off" }).click();
  await expect.poll(() => page.evaluate(() => window.readingSpeechFixture.canceledCount())).toBeGreaterThan(beforeDisableCancel);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("button", { name: "Read document aloud" })).toHaveCount(0);
  await expect(page.locator(".mc-section-speak-btn")).toHaveCount(0);
});

test("Speech start watchdog reports timeout without being overwritten by synchronous cancel", async ({ page, machine }) => {
  await page.addInitScript(() => {
    let active;
    const synthesis = {
      paused: false,
      speaking: false,
      getVoices: () => [],
      resume() {
        this.paused = false;
      },
      speak(utterance) {
        active = utterance;
        // Simulate a stuck browser engine that reports speaking=true without firing onstart.
        this.speaking = true;
      },
      cancel() {
        this.speaking = false;
        if (!active) return;
        const canceled = active;
        active = undefined;
        // Synchronous cancel fires onerror("interrupted"), which must not overwrite timeout.
        if (typeof canceled.onerror === "function") {
          canceled.onerror({ error: "interrupted" });
        }
      },
    };
    Object.defineProperty(window, "speechSynthesis", { value: synthesis });
    Object.defineProperty(window, "SpeechSynthesisUtterance", {
      value: class {
        constructor(text) {
          this.text = text;
        }
      },
    });
  });
  await open(page, machine.link("SpeechTimeout"));
  await page.getByRole("button", { name: "Open Settings" }).click();
  await page.getByRole("button", { name: /Reading & Narration/ }).click();
  await page.getByRole("button", { name: "Test Voice" }).click();
  await expect(page.getByRole("status").getByText(/\(timeout\)/)).toBeVisible({ timeout: 9000 });
});

test("Speech completion watchdog reports completion-timeout when engine stalls after onstart", async ({ page, machine }) => {
  await page.addInitScript(() => {
    const synthesis = {
      paused: false,
      speaking: false,
      getVoices: () => [],
      resume() {
        this.paused = false;
      },
      speak(utterance) {
        this.speaking = true;
        // Fire onstart immediately, then stall forever without onend or onerror.
        if (typeof utterance.onstart === "function") {
          utterance.onstart();
        }
      },
      cancel() {
        this.speaking = false;
      },
    };
    Object.defineProperty(window, "speechSynthesis", { value: synthesis });
    Object.defineProperty(window, "SpeechSynthesisUtterance", {
      value: class {
        constructor(text) {
          this.text = text;
        }
      },
    });
  });
  await open(page, machine.link("SpeechStall"));
  await page.getByRole("button", { name: "Open Settings" }).click();
  await page.getByRole("button", { name: /Reading & Narration/ }).click();
  await page.clock.install();
  await page.getByRole("button", { name: "Test Voice" }).click();
  await page.clock.fastForward(35_000);
  await expect(page.getByRole("status").getByText(/\(completion-timeout\)/)).toBeVisible({ timeout: 5000 });
});

test("Structured multi-requirements stay in source order with unique requirement comment composers", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("reading-align-review");
  const specDir = path.join(repo, "openspec", "changes", "multi-req", "specs", "demo");
  fs.mkdirSync(specDir, { recursive: true });
  fs.writeFileSync(
    path.join(repo, "openspec", "changes", "multi-req", "proposal.md"),
    "# Multi Req\n\n## Why\n\nVerify source order.\n",
  );
  fs.writeFileSync(
    path.join(specDir, "spec.md"),
    [
      "## ADDED Requirements",
      "",
      "### Requirement: Alpha",
      "The system SHALL emit alpha.",
      "",
      "## Notes",
      "",
      "Middle narrative section.",
      "",
      "## MODIFIED Requirements",
      "",
      "### Requirement: Beta",
      "The system SHALL emit beta.",
      "",
    ].join("\n"),
  );
  await page.addInitScript(() => {
    const synthesis = {
      paused: false,
      speaking: false,
      getVoices: () => [{ voiceURI: "en", name: "English", lang: "en-US", default: true }],
      resume() {},
      speak(u) { if (typeof u.onstart === "function") u.onstart(); },
      cancel() {},
    };
    Object.defineProperty(window, "speechSynthesis", { value: synthesis });
    Object.defineProperty(window, "SpeechSynthesisUtterance", {
      value: class { constructor(text) { this.text = text; } },
    });
  });
  machine.run("project", "add", repo);
  const projId = machine.projectId("reading-align-review");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "reading-align-review");

  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Multi Req/ }).click();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Demo" }).click();
  await expect(page.locator(".mc-spec-req", { hasText: "Alpha" })).toBeVisible();
  await page.getByRole("button", { name: "Section times" }).click();
  const order = await page.locator(".mc-spec-sheet > [data-speech-section], .mc-spec-sheet > .mc-struct-section").evaluateAll(
    (els) => els.map((el) => el.getAttribute("data-speech-section")),
  );
  expect(order).toEqual(["0", "1", "2"]);
  await expect(page.getByRole("button", { name: "Read ADDED Requirements aloud" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Read Notes aloud" })).toBeVisible();
  await expect(page.getByRole("button", { name: "Read MODIFIED Requirements aloud" })).toBeVisible();

  const modifiedCard = page.locator(".mc-spec-req", { hasText: "Beta" });
  await modifiedCard.getByRole("button", { name: /comment/i }).click();
  await expect(page.locator(".mc-spec-req .mc-card-composer")).toHaveCount(1);
  await expect(modifiedCard.locator(".mc-card-composer")).toHaveCount(1);
});

test("KB outline aligns formatted and duplicate headings with distinct reading times", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("reading-align-kb");
  fs.mkdirSync(path.join(repo, "kb", "ops"), { recursive: true });
  fs.writeFileSync(path.join(repo, "kb", "ops", "index.md"), "---\nokf_version: \"0.1\"\n---\n# Ops\n");
  const words = (count, word) => Array.from({ length: count }, () => word).join(" ");
  fs.writeFileSync(
    path.join(repo, "kb", "ops", "runbook.md"),
    [
      "---",
      "title: Incident Runbook",
      "---",
      "# Incident Runbook",
      "",
      "## **Runbook**",
      "",
      words(420, "runbook"),
      "",
      "## Notes",
      "",
      words(210, "notes"),
      "",
      "## Notes",
      "",
      "Second notes prose.",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  await page.addInitScript(() => Object.defineProperty(window, "speechSynthesis", { value: undefined }));
  const projId = machine.projectId("reading-align-kb");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "reading-align-kb");

  await showPerspective(page, "Knowledge");
  await page.getByRole("button", { name: /Knowledge Base/ }).click();
  await page.getByRole("button", { name: /Incident Runbook/ }).click();
  await page.getByRole("button", { name: "Section times" }).click();
  await expect(page.locator(".mc-outline-time-chip")).toHaveText(["2 min", "1 min", "< 1 min"]);
  await page.getByRole("button",{name:"Reading",exact:true}).click();
  await page.setViewportSize({width:360,height:640});
  const article = page.locator("#mc-reading-scroll");
  await expect(article.locator("h2 strong")).toHaveText("Runbook");
  await expect(page.locator(".mc-narration-notice")).toContainText("not supported");
  await page.getByRole("button", { name: "Contents" }).click();
  await expect(page.locator(".mc-toc-section").first()).toHaveText("Runbook");
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: "Exit reading" }).focus();
  await page.keyboard.press("Tab");
  await expect(article).toBeFocused();
  await page.keyboard.press("PageDown");
  await expect.poll(() => article.evaluate(el => el.scrollTop)).toBeGreaterThan(0);
  await article.evaluate(el => el.scrollTop = el.scrollHeight);
  await expect(page.getByRole("progressbar",{name:"Reading progress"})).toHaveAttribute("aria-valuenow","100");
  await expect(page.getByRole("group",{name:"Read aloud controls"})).toBeInViewport({ratio:1});
  expect(await article.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("button",{name:"Reading",exact:true})).toBeFocused();
  await stripItem(page, "Home").click();
  const inspector = page.locator("#inspector-pane-control");
  await expect(inspector).toHaveAccessibleName("Show Tracked activity");
  await inspector.press("Enter");
  await expect(page.getByRole("complementary", { name: "Tracked activity" })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(inspector).toBeFocused();
});

// Opens the link of a server. The view then has the project of the address.
async function open(page, link, hash = "") {
  // The error of Playwright has the address, and the address has a token.
  await page.goto(link).catch(error => {
    throw new Error(hideSecrets(String(error)));
  });
  await connected(page);
  if (hash) await page.evaluate(hash => (location.hash = hash), hash);
}

// Opens the palette with the shortcut that the page shows.
async function openPalette(page) {
  const shortcuts = await page.getByRole("button", { name: /^Find/ }).getAttribute("aria-keyshortcuts");
  await page.keyboard.press(shortcuts.split(" ")[0].replace(/K$/, "k"));
  await expect(palette(page)).toBeFocused();
}

// Presses the button of the mouse on an element, and does not release it.
async function press(page, element) {
  const box = await element.boundingBox();
  await page.mouse.move(box.x + Math.min(box.width / 2, 60), box.y + box.height / 2);
  await page.mouse.down();
}

test("a user opens a link, works with projects, and stops and starts the server", async ({ page, machine }) => {
  const link = machine.run("web", "--no-open");
  const origin = new URL(link).origin;
  await open(page, link);
  expect(hideSecrets(page.url())).toBe(`${origin}/`);
  await page.locator(".mc-setup").getByRole("button", { name: "Finish later" }).click();
  await expect(page.getByText("Add a project to start")).toBeVisible();

  // Add a project by its path.
  const docs = machine.folder("a b&c#d%20+é");
  await page.getByRole("button", { name: "Add project…" }).first().click();
  await page.getByLabel("Folder path").fill(docs);
  await page.keyboard.press("Enter");
  await title(page, "a b&c#d%20+é");
  await page.reload();
  await connected(page);
  await title(page, "a b&c#d%20+é");

  // A project from the terminal. The open project stays.
  machine.run("project", "add", machine.folder("research"));
  await expect(row(page, /^research/)).toBeVisible();
  await title(page, "a b&c#d%20+é");

  // A second view has its own project.
  const other = await page.context().newPage();
  await open(other, `${origin}/`, `#/projects/${machine.projectId("a b&c#d%20+é")}`);
  await openPalette(page);
  await page.keyboard.type("resea");
  await page.keyboard.press("Enter");
  await title(page, "research");
  for (const view of [page, other]) {
    await view.reload();
    await connected(view);
  }
  await title(page, "research");
  await title(other, "a b&c#d%20+é");
  await other.close();

  // A stop and a new server.
  machine.run("stop");
  await expect(page.getByRole("status").getByText("Reconnecting…")).toBeVisible();
  // The view finds the new server only on the same port.
  const next = machine.run("web", "--no-open", "--port", new URL(link).port);
  const restarted = "Mission Control restarted. Run mission-control web --instance review-42 to open it again.";
  await expect(page.getByText(restarted)).toBeVisible({ timeout: 25_000 });

  // The page of a browser without a session.
  await page.reload();
  await expect(page.getByText("run mission-control web --instance review-42 in a terminal")).toBeVisible();

  // A view without its key never connects, so only the page can name the instance.
  await open(page, next);
  await page.evaluate(() => localStorage.clear());
  await page.reload();
  await expect(page.getByText(restarted)).toBeVisible();
});

test("text and Enter in the palette need no wait", async ({ page, machine }) => {
  const link = machine.link("alpha", "beta", "gamma");
  await open(page, link, `#/projects/${machine.projectId("alpha")}`);
  await title(page, "alpha");
  await openPalette(page);
  // All events are in one task, so the page cannot show the result before Enter.
  await page.evaluate(() => {
    const field = document.activeElement;
    field.value = "gam";
    field.dispatchEvent(new InputEvent("input", { bubbles: true }));
    field.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }));
  });
  await title(page, "gamma");
});

test("a pointer at rest below the palette selects nothing", async ({ page, machine, browserName }) => {
  await open(page, machine.link("alpha", "beta", "gamma"));
  // The first page is Home. The list column of Intents has the projects.
  await stripItem(page, "Intents").click();
  await expect(row(page, /^gamma/)).toBeVisible();
  await page.mouse.move(550, 300);
  await openPalette(page);
  await expect(selected(page)).toContainText("alpha");
  // The pointer is on another entry. Not each headless browser tells the page when an element
  // moves below the pointer, so the test sends that event also.
  const under = await page.evaluate(async () => {
    const entry = document.elementFromPoint(550, 300).closest("[role=option]");
    entry.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: 550, clientY: 300 }));
    await new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)));
    return entry.textContent;
  });
  expect(under).not.toContain("alpha");
  await expect(selected(page)).toContainText("alpha");
  await page.keyboard.type("a");
  await expect(page.getByRole("option", { name: /^Stop/ })).toHaveCount(0);
  await expect(selected(page)).toContainText("alpha");
  const add = page.getByRole("option", { name: "Add project…" });
  // Headless WebKit gives each movement of the mouse the length 0, as for a pointer at rest.
  if (browserName !== "webkit") {
    const box = await add.boundingBox();
    await page.mouse.move(box.x + 40, box.y + box.height / 2, { steps: 3 });
    await expect(add).toHaveAttribute("aria-selected", "true");
  }
  await add.click();
  await expect(page.getByLabel("Folder path")).toBeFocused();
});

test("the selection stays when the projects change", async ({ page, machine }) => {
  await open(page, machine.link("alpha", "beta", "gamma"));
  // The first page is Home. The list column of Intents has the projects.
  await stripItem(page, "Intents").click();
  await expect(row(page, /^gamma/)).toBeVisible();
  await openPalette(page);
  await page.keyboard.press("ArrowDown");
  await page.keyboard.press("ArrowDown");
  await expect(selected(page)).toContainText("gamma");
  machine.run("project", "remove", "alpha");
  await expect(page.getByRole("option", { name: /alpha/ })).toHaveCount(0);
  await expect(selected(page)).toContainText("gamma");
  await page.keyboard.press("Enter");
  await title(page, "gamma");
});

test("an action of the palette has the project that the user sees", async ({ page, machine }) => {
  const link = machine.link("alpha", "beta", "gamma");
  await open(page, link, `#/projects/${machine.projectId("alpha")}`);
  await title(page, "alpha");
  await openPalette(page);
  await page.keyboard.type("remove");
  await expect(selected(page)).toContainText("alpha");
  await machine.show(new URL(link).port, machine.projectId("beta"));
  await expect(selected(page)).toContainText("beta");
  await page.keyboard.press("Enter");
  await expect(row(page, /^beta/)).toHaveCount(0);
  await expect(row(page, /^alpha/)).toBeVisible();
});

test("a change between the press and the release of the mouse runs no other action", async ({ page, machine }) => {
  const link = machine.link("alpha", "beta", "gamma");
  const betaId = machine.projectId("beta");
  await open(page, link, `#/projects/${machine.projectId("alpha")}`);
  await title(page, "alpha");

  // The view goes to a different project than the one of the address.
  await machine.show(new URL(link).port, betaId);
  await title(page, "beta");

  // The list moved, so another entry of the palette is below the pointer.
  await openPalette(page);
  await press(page, page.getByRole("option", { name: /beta/ }).first());
  machine.run("project", "remove", "alpha");
  await expect(page.getByRole("option", { name: /alpha/ })).toHaveCount(0);
  await page.mouse.up();
  await expect(palette(page)).toBeFocused();

  // A call to the server has an end before this one, so nothing was removed or opened.
  machine.run("project", "add", machine.folder("delta"));
  await expect(page.getByRole("option", { name: /delta/ })).toBeVisible();
  expect(new URL(page.url()).hash).toBe(`#/projects/${betaId}`);
  expect(machine.run("project", "list").split("\n").map(line => line.split(/ +/)[1])).toEqual([
    "beta",
    "gamma",
    "delta",
  ]);

  // With no change between them, a press and a release do the action.
  await page.keyboard.press("Escape");
  await press(page, cardRemove(page, "beta"));
  await page.mouse.up();
  await expect(row(page, /^beta/)).toHaveCount(0);
});

test("a user hides and shows the primary sidebar", async ({ page, machine }) => {
  await open(page, machine.link("alpha"));
  // The first page is Home. The list column of Intents has the projects.
  await stripItem(page, "Intents").click();
  const hide = page.getByRole("button", { name: "Hide primary sidebar" });
  const show = page.getByRole("button", { name: "Show primary sidebar" });
  const homeToggle = (await hide.getAttribute("aria-keyshortcuts")).replace(/B$/, "b");
  await hide.click();
  await expect(show).toBeFocused();
  await expect(row(page, /^alpha/)).toHaveCount(0);
  await page.reload();
  await connected(page);
  // A new page opens on Home.
  await expect(page.getByRole("button", { name: /^(Hide|Show) primary sidebar/ })).toHaveCount(0);
  await page.keyboard.press(homeToggle);
  await page.getByRole("button", { name: /^Find/ }).click();
  await expect(palette(page)).toBeFocused();
  await palette(page).fill("primary");
  await expect(page.getByRole("option", { name: /primary sidebar/ })).toHaveCount(0);
  await page.keyboard.press("Escape");
  await stripItem(page, "Intents").click();
  await expect(show).toBeVisible();
  await expect(hide).toHaveCount(0);

  // The sheet of a small window has the projects.
  await page.setViewportSize({ width: 600, height: 700 });
  await expect(show).toBeHidden();
  await page.getByRole("button", { name: "Show the project list" }).click();
  await expect(page.getByRole("dialog", { name: "Projects" }).getByRole("button", { name: /^alpha/ })).toBeVisible();
  await page.setViewportSize({ width: 1100, height: 700 });

  const shortcut = (await show.getAttribute("aria-keyshortcuts")).replace(/B$/, "b");
  await page.keyboard.press(shortcut.replace(/b$/, "k"));
  await expect(palette(page)).toBeFocused();
  await page.keyboard.type("primary");
  await page.keyboard.press("Enter");
  await expect(row(page, /^alpha/)).toBeVisible();
  await expect(show).toHaveCount(0);
  await hide.focus();
  await page.keyboard.press(shortcut);
  await expect(show).toBeFocused();

  // The control that opened the palette goes away with the sidebar.
  await show.click();
  await page.getByRole("button", { name: /^Find/ }).click();
  await expect(palette(page)).toBeFocused();
  await page.keyboard.type("primary");
  await page.keyboard.press("Enter");
  await expect(show).toBeFocused();
});

test("Automation keeps a report draft through keyboard corrections and narrow layouts", async ({ page, machine }) => {
  machine.gitRepo("reports");
  const link = machine.link("reports");
  await open(page, link, `#/projects/${machine.projectId("reports")}`);
  await page.keyboard.press("7");
  await title(page, "Automation");
  const main = page.getByRole("main");
  const create = main.getByRole("button", { name: "New rule" });
  await expect(create).toBeEnabled();
  await create.press("Enter");
  await expect(main.getByLabel("Workflow file")).toBeFocused();
  await main.getByLabel("Workflow file").fill(".mission-control/workflows/delivery.yaml");
  await main.getByLabel("Workflow name").fill("delivery");
  await main.getByLabel("Rule ID").fill("check-report");
  await expect(main.getByLabel("Budget", { exact: true })).toHaveValue("commits");
  await expect(main.getByLabel("Agent role")).toHaveValue("delivery-manager");
  await main.getByLabel("Event", { exact: true }).selectOption("filesystem.changed");
  await main.getByLabel("Approved root").fill("reports");
  const patterns = main.getByLabel(/Include patterns/);
  await patterns.fill("**/*.json");
  await main.getByLabel("Action", { exact: true }).selectOption("run_check");
  await main.getByLabel("Check name").fill("verify-report");
  const delay = main.getByLabel("Wait for writes to settle");
  await delay.fill("0s");
  await main.getByRole("button", { name: "Compare changes" }).press("Enter");
  await expect(delay).toBeFocused();
  await expect(main.getByText(/needs a positive whole number/)).toBeVisible();
  await delay.fill("2s");
  await main.getByRole("button", { name: "Workflow", exact: true }).press("Enter");
  await expect(main.locator(".mc-flow-track")).toBeVisible();
  await main.getByRole("button", { name: "Automation", exact: true }).press("Enter");
  await page.setViewportSize({ width: 390, height: 844 });
  await expect(patterns).toHaveValue("**/*.json");
  await expect(delay).toHaveValue("2s");
  await expect(main.getByLabel("Check name")).toHaveValue("verify-report");
  const canvas = main.locator(".mc-automation");
  expect(await canvas.evaluate(node => node.scrollWidth <= node.clientWidth + 1)).toBeTruthy();
  await main.getByRole("button", { name: "Discard draft" }).press("Enter");
  await expect(create).toBeFocused();
});

test("the page opens on Home, and Delivery lists the runs of the open project", async ({ page, machine }) => {
  const repo = machine.gitRepo("home-demo");
  // A change on the base with each task ticked is `Stuck`, so Home has an action item.
  const change = path.join(repo, "openspec", "changes", "demo-change");
  fs.mkdirSync(change, { recursive: true });
  fs.writeFileSync(path.join(change, "tasks.md"), "# Tasks\n\n- [x] 1.1 Do the work\n");
  machine.git(repo, "add", "openspec");
  machine.git(repo, "commit", "-m", "add the demo change");
  const wt = machine.gitWorktree(repo, "home-demo-feat", "feat/demo");
  fs.writeFileSync(path.join(wt, "feature.txt"), "one\ntwo\n");
  machine.git(wt, "add", "feature.txt");
  machine.git(wt, "commit", "-m", "add the feature");
  machine.run("project", "add", repo);
  machine.run("workspace", "add", "home-demo", wt);
  const link = machine.link("home-demo");
  await open(page, link);

  // Home is the first page, on Today (spec app/home "Home opens on Today").
  await expect(stripItem(page, "Home")).toHaveAttribute("aria-current", "page");
  await title(page, "What should I work on, and what can I reuse?");
  const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
  await expect(sidebar).toHaveCount(0);
  await expect(page.getByRole("tab", { name: "Today" })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("tab", { name: /^My reviews/ })).toBeVisible();
  await expect(page.getByRole("button", { name: /Customize appearance and branding/ })).toBeVisible();
  await expect(page.getByRole("separator", { name: "Resize primary sidebar" })).toHaveCount(0);
  const flight = page.getByRole("region", { name: "Work in flight" });
  await expect(flight.getByRole("rowheader", { name: /feat\/demo/ })).toBeVisible();
  await expect(page.getByRole("combobox", { name: "Home scope" })).toHaveValue("");
  await expect(page.getByRole("region", { name: "Action items" })).toContainText("Nothing needs you now.");
  await expect(page.getByRole("region", { name: "Focused work" })).toHaveCount(0);
  await page.getByRole("button", { name: "1 run in flight" }).press("Enter");
  await expect(flight).toBeFocused();
  await expect(flight).toBeInViewport();
  // The `gh` of the test has no login, so the pull requests are unknown.
  await expect(page.getByRole("group", { name: "Open pull requests" })).toContainText("—");
  await expect(page.getByText(/As of \d\d:\d\d/)).toBeVisible();

  // Each control that docs/guides/web-ui.md names is in the page.
  const strip = page.getByRole("navigation", { name: "Main" });
  for (const [name, key] of [
    ["Home", "1"], ["Intents", "2"], ["Agents", "3"], ["Delivery", "4"],
    ["Knowledge", "5"], ["Linked Data", "6"], ["Processes", "7"], ["People", "8"],
  ]) {
    await expect(stripItem(page, name)).toHaveAttribute("aria-keyshortcuts", key);
  }
  await expect(strip.getByRole("button", { name: "Open Settings" })).toBeVisible();
  await expect(strip.getByRole("button", { name: /^Account: / })).toBeVisible();
  for (const name of ["Action items", "Off plan", "Open pull requests"]) {
    await expect(page.getByRole("group", { name })).toBeVisible();
  }
  for (const name of ["Work in flight", "Action items", "Recent"]) {
    await expect(page.getByRole("region", { name })).toBeVisible();
  }
  await page.keyboard.press("4");
  const roadmaps = page.getByRole("tab", { name: "Roadmaps" });
  await expect(roadmaps).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("combobox", { name: "Delivery scope" })).toHaveValue("");
  await roadmaps.press("ArrowLeft");
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toBeFocused();
  await page.keyboard.press("ArrowRight");
  await expect(roadmaps).toBeFocused();
  await page.keyboard.press("3");
  await expect(page.getByRole("main")).toContainText("Select a project and workspace");
  await page.keyboard.press("7");
  await title(page, "Automation");
  await expect(stripItem(page, "Processes")).toHaveAttribute("aria-current", "page");
  await page.keyboard.press("1");
  await title(page, "What should I work on, and what can I reuse?");

  // Base-only activity requires explicit discovery.
  await expect(page.getByText("Tracked activity", { exact: true })).toBeVisible();
  await expect(page.getByRole("button", { name: "Show in Delivery · demo-change" })).toHaveCount(0);
  await page.locator(".mc-home-project summary").click();
  await page.getByRole("button", { name: /Discover repository activity/ }).click();
  const actions = page.getByRole("region", { name: "Action items" });
  await expect(actions.getByRole("button", { name: /demo-change/, pressed: true })).toHaveAttribute("aria-pressed", "true");
  const detail = page.getByRole("region", { name: "Focused work" });
  await expect(detail).toContainText("Each task is done, and the change is not archived.");
  await detail.getByRole("button", { name: "Show in Delivery · demo-change" }).click();
  await expect(stripItem(page, "Delivery")).toHaveAttribute("aria-current", "page");
  await expect(page.getByRole("region", { name: "Run demo-change" })).toContainText("No workspace has this branch.");
  await expect(page.getByRole("tab", { name: "Switch to Build" })).toBeVisible();
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toBeVisible();
  await stripItem(page, "Home").click();
  await title(page, "What should I work on, and what can I reuse?");

  // Delivery lists the runs of the open project. The run of a peer workspace opens it.
  await page.evaluate(hash => (location.hash = hash), `#/projects/${machine.projectId("home-demo")}`);
  await title(page, "home-demo");
  await showPerspective(page, "Build");
  const run = sidebar.getByRole("button", { name: /feat\/demo/ });
  await expect(run).toContainText("Branch");
  await run.click();
  await expect(page).toHaveURL(/\/workspaces\//);
  await expect(stripItem(page, "Delivery")).toHaveAttribute("aria-current", "page");
  await expect(run).toHaveAttribute("aria-current", "true");

  // Home has an address of its own.
  await stripItem(page, "Home").click();
  await expect(page).toHaveURL(/#\/home$/);
});

test("Appearance swatches, system contrast and independent preferences", async ({ page, machine, browserName }) => {
  await open(page, machine.link("example"), "#/home");
  const root = page.locator(".mc-shell-root");
  const restore = async (scheme, appearance) => {
    await page.evaluate(([s, a]) => {
      localStorage.setItem("mission-control-color-scheme",s);
      localStorage.setItem("mission-control-appearance",a);
    }, [scheme, appearance]);
    await page.reload();
    await connected(page);
  };
  await restore("cobalt", "invalid");
  await expect(root).toHaveAttribute("data-scheme","cobalt");
  await expect(root).toHaveAttribute("data-appearance","system");
  await restore("invalid", "dark");
  await expect(root).toHaveAttribute("data-scheme","moonrockz");
  await expect(root).toHaveAttribute("data-appearance","dark");
  await page.evaluate(() => localStorage.setItem("mission-control-contrast", "invalid"));
  await restore("warm-editorial", "dark");
  await expect(root).toHaveAttribute("data-scheme","claude-code");
  expect(await page.evaluate(() => localStorage.getItem("mission-control-color-scheme"))).toBe("claude-code");
  await expect(root).toHaveAttribute("data-contrast","system");
  await page.getByRole("button",{name:/Customize appearance and branding/}).click();
  const swatches = page.getByRole("group",{name:"Color scheme"});
  await expect(swatches.getByRole("button")).toHaveCount(9);
  const minimal = swatches.getByRole("button", { name: "Minimal" });
  await minimal.click();
  await expect(minimal.locator(".mc-swatch-dot")).toHaveCount(3);
  await expect(minimal.locator(".mc-swatch-sample > :not(.mc-swatch-dot) svg")).toBeVisible();
  const halloween = swatches.getByRole("button",{name:"Halloween"});
  await halloween.focus();
  await halloween.press("Space");
  await expect(halloween).toBeFocused();
  await expect(halloween).toHaveAttribute("aria-pressed","true");
  await expect(halloween.locator("svg")).toBeVisible();
  await expect(root).toHaveCSS("background-color","rgb(0, 0, 0)");
  const contrast = page.getByRole("group",{name:"Contrast",exact:true});
  if (browserName === "chromium") {
    await page.emulateMedia({contrast:"more"});
    await expect(root).toHaveCSS("--mc-focus-width","3px");
    await contrast.getByRole("button", { name: "Standard" }).click();
    await expect(root).toHaveCSS("--mc-focus-width", "2px");
    await contrast.getByRole("button", { name: "System" }).click();
    await expect(root).toHaveCSS("--mc-focus-width", "3px");
    await page.emulateMedia({ contrast: "no-preference" });
    await expect(root).toHaveCSS("--mc-focus-width","2px");
    await page.emulateMedia({forcedColors:"active"});
    await expect(halloween).toHaveCSS("border-top-width","2px");
    await page.emulateMedia({forcedColors:"none"});
  }
  await contrast.getByRole("button",{name:"High"}).click();
  await expect(root).toHaveCSS("--mc-focus-width","3px");
  await page.setViewportSize({width:360,height:740});
  expect(await swatches.evaluate(el => el.scrollWidth-el.clientWidth)).toBeLessThanOrEqual(1);
  await page.reload();
  await connected(page);
  await expect(root).toHaveAttribute("data-scheme","halloween");
  await expect(root).toHaveAttribute("data-appearance","dark");
  await expect(root).toHaveAttribute("data-contrast","high");
});

test("Home keeps its toolbar, labels and Account picker usable across themes", async ({ page, machine }) => {
  await open(page, machine.link("alpha"), "#/home");
  const root = page.locator(".mc-shell-root");
  const account = page.locator("#mc-account-item");
  const rail = page.getByRole("navigation", { name: "Main" });
  const scope = page.getByRole("combobox", { name: "Home scope" });
  for (const name of ["Moonrockz","Minimal","Halloween","Cobalt","Emerald","Monokai","GitHub","VS Code","Claude Code"]) {
    await page.setViewportSize({ width: 1200, height: 850 });
    await page.getByRole("button", { name: /Customize appearance and branding/ }).click();
    const settings = page.getByRole("region", { name: "Settings" });
    const schemes = settings.getByRole("group", { name: "Color scheme" });
    await schemes.getByRole("button", { name, exact: true }).click();
    await settings.getByRole("button", { name: "Light", exact: true }).click();
    await page.keyboard.press("Escape");
    await expect(root).toHaveAttribute("data-scheme", name.toLowerCase().replace(" ", "-"));
    await expect(root).toHaveAttribute("data-appearance", "light");
    await expect(rail.getByText("Knowledge", { exact: true })).toBeVisible();
    expect(await rail.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
    await expect(scope).toBeInViewport();
    await page.getByRole("button", { name: /Cycle appearance/ }).click();
    await expect(root).toHaveAttribute("data-appearance", "dark");
    await page.setViewportSize({ width: 390, height: 844 });
    await expect(scope).toBeInViewport();
    await expect(page.getByRole("button", { name: /^Find/ })).toBeInViewport();
    await account.press("Enter");
    await expect(page.getByRole("combobox", { name: "Default persona" })).toBeInViewport({ ratio: 0.98 });
    await page.keyboard.press("Escape");
    await expect(account).toBeFocused();
  }
});

test("Home panels retain desktop preferences across Setup, Zen and narrow screens", async ({ page, machine }) => {
  for (const name of ["paper", "ink"]) machine.run("project", "add", machine.gitRepo(name));
  await page.setViewportSize({ width: 1440, height: 920 });
  await open(page, machine.run("web", "--no-open"), "#/home");
  const activity = page.getByRole("complementary", { name: "Tracked activity" });
  const setup = page.getByRole("complementary", { name: "Your setup" });
  const inspector = page.locator("#inspector-pane-control");
  const secondary = page.locator("#secondary-sidebar-control");
  const today = page.locator("#mc-home-tab-today");
  const tab = page.locator("#mc-home-tab-setup");
  const scope = page.getByRole("combobox", { name: "Home scope" });
  const project = page.getByRole("combobox", { name: "Project for setup" });
  const canvas = page.locator(".mc-today");
  await expect(activity).toBeVisible();
  await expect(setup).toContainText("Setup progress");
  await expect(canvas.locator("#mc-open-setup, .mc-home-project")).toHaveCount(0);
  const resize = page.getByRole("separator", { name: "Resize Inspector" });
  const width = Number(await resize.getAttribute("aria-valuenow"));
  await resize.press("ArrowLeft");
  await expect(resize).toHaveAttribute("aria-valuenow", String(width + 16));
  await activity.getByRole("button", { name: "Hide Tracked activity" }).press("Enter");
  await expect(inspector).toBeFocused();
  await expect(setup).toBeVisible();
  await secondary.press("Enter");
  await expect(setup).toHaveCount(0);
  await scope.selectOption({ label: "ink" });
  await today.press("End");
  await expect(tab).toBeFocused();
  await expect(project).toHaveValue(machine.projectId("ink"));
  await expect(secondary).toHaveCount(0);
  await expect(project).toBeEnabled();
  await project.selectOption({ label: "paper" });
  await expect(project).toHaveValue(machine.projectId("paper"));
  await tab.press("Home");
  await expect(today).toBeFocused();
  await expect(scope).toHaveValue(machine.projectId("ink"));
  await expect(setup).toHaveCount(0);
  await inspector.press("Enter");
  await expect(activity.locator("summary")).toHaveCount(1);
  await expect(activity.locator("summary")).toContainText("ink");
  await page.locator("#mc-zen").press("Enter");
  await expect(activity).toBeHidden();
  await page.keyboard.press("Escape");
  await expect(activity).toBeVisible();
  await page.reload();
  await connected(page);
  await expect(resize).toHaveAttribute("aria-valuenow", String(width + 16));
  await expect(setup).toHaveCount(0);
  await page.evaluate(() => {
    localStorage.setItem("mission-control-color-scheme", "halloween");
    localStorage.setItem("mission-control-contrast", "high");
    localStorage.setItem("mission-control-appearance", "dark");
  });
  await page.reload();
  await connected(page);
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-scheme", "halloween");
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-contrast", "high");
  await page.setViewportSize({ width: 320, height: 720 });
  await expect(activity).toHaveCount(0);
  await expect.poll(() => page.getByRole("tablist", { name: "Home views" }).evaluate(el => new Set([...el.children].map(tab => tab.offsetTop)).size)).toBe(1);
  await secondary.press("Enter");
  await expect(setup.getByRole("button", { name: "Hide Your setup" })).toBeFocused();
  await expect(setup.locator("#mc-open-setup")).toBeInViewport({ ratio: 0.98 });
  await inspector.press("Enter");
  await expect(setup).toHaveCount(0);
  await expect(activity.getByRole("button", { name: "Hide Tracked activity" })).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(inspector).toBeFocused();
  await expect(activity).toHaveCount(0);
  await tab.press("Enter");
  await expect(page.locator(".mc-setup-overview")).toBeVisible();
  await expect(project).toBeInViewport();
  await page.evaluate(() => document.documentElement.style.fontSize = "125%");
  for (const width of [320, 390, 768, 1100, 1440]) {
    await page.setViewportSize({ width, height: 800 });
    await expect.poll(() => canvas.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
  }
  await page.evaluate(() => document.documentElement.style.removeProperty("font-size"));
  await page.getByRole("button", { name: "Back to Today" }).press("Enter");
  await expect(today).toBeFocused();
  await expect(activity).toBeVisible();
  await expect(setup).toHaveCount(0);
});

test("Today scopes repository activity and keeps the picker in sync with the palette", async ({ page, machine }) => {
  for (const name of ["billing", "orders"]) {
    machine.run("project", "add", machine.gitRepo(name));
  }
  await open(page, machine.run("web", "--no-open"), "#/home");
  const scope = page.getByRole("combobox", { name: "Home scope" });
  const discover = page.getByRole("button", { name: /Discover repository activity/ });
  await expect(page.locator(".mc-home-project")).toHaveCount(2);
  await scope.selectOption({ label: "billing" });
  await expect(page.locator(".mc-home-project summary")).toHaveCount(1);
  await page.locator(".mc-home-project summary").press("Enter");
  await expect(discover).toHaveAccessibleName("Discover repository activity · billing");
  await discover.click();
  await page.getByRole("button", { name: "Back to tracked activity" }).click();
  await expect(scope).toHaveValue(machine.projectId("billing"));
  await page.locator(".mc-home-project summary").press("Enter");
  await discover.click();
  await page.getByRole("tab", { name: /^My reviews/ }).click();
  await expect(scope).toHaveValue(machine.projectId("billing"));
  await scope.selectOption({ label: "Entire suite" });
  await page.getByRole("tab", { name: "Today" }).click();
  await expect(page.locator(".mc-home-project")).toHaveCount(2);
  await scope.selectOption({ label: "billing" });
  await expect(scope).toHaveValue(machine.projectId("billing"));
  await openPalette(page);
  await palette(page).fill("Today persona: Product owner");
  await palette(page).press("Enter");
  await title(page, "Are we building the right things?");
  await page.locator("#mc-account-item").click();
  const picker = page.getByRole("combobox", { name: "Default persona" });
  await expect(picker).toHaveValue("product-owner");
  await picker.press("Escape");
  await scope.selectOption({ label: "Entire suite" });
  await expect(page.locator(".mc-home-project")).toHaveCount(2);
});

test("the report of a failed test has the events of the page and none of its text", async ({ page }) => {
  const token = "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdEfGhIj";
  const address = `http://127.0.0.1:3090/?access_token=${token}`;
  await page.route("http://record.test/**", route => route.fulfill({
    contentType: "text/html",
    body: `<main class="mc-page"><button id="${token}" class="mc-open ${token} jane">${token}</button>
      <a href="#x" id="mc-select-walrus" aria-label="${address}">${address}</a>
      <input class="mc-field" oninput="document.querySelector('.mc-copy').textContent = this.value">
      <button class="mc-copy"></button>
      <form class="mc-form"><input name="classList"><input name="children"></form>
      <walrus-tag>tag</walrus-tag></main>`,
  }));
  await page.goto("http://record.test/");
  await page.locator(".mc-open").click();
  await page.locator("a").click();
  await page.locator(".mc-field").pressSequentially("zebra");
  await page.locator(".mc-copy").press("Enter");
  await page.locator(".mc-form").dispatchEvent("click");
  await page.locator("walrus-tag").click();
  await page.locator(".mc-copy").dispatchEvent("keydown", { key: "zebra crossing" });
  const text = await recorder.report(page);
  for (const event of [
    "body:2 > main.mc-page:1 > button.mc-open:1", "main.mc-page:1 > a:2",
    "keydown character body:2 > main.mc-page:1 > input.mc-field:3",
    "keydown Enter body:2 > main.mc-page:1 > button.mc-copy:4",
    "> form.mc-form:5", "> other:6",
  ]) expect(text).toContain(event);
  for (const secret of [token.slice(0, 8), "127.0.0.1", "record.test", "zebra", "access", "walrus", "jane"]) {
    expect(text).not.toContain(secret);
  }
  await page.close();
  expect(await recorder.report(page)).toBe(recorder.noEvents);
});

test("the account item shows the profiles of the test and none of the machine", async ({ page, machine }) => {
  await open(page, machine.link("alpha"));
  // The Git of the test has the name `Test User`, the user is `tester`, and `gh` has no login.
  const item = page.getByRole("button", { name: "Account: Test User (Git)" });
  await expect(item).toBeVisible();
  await item.click();
  const menu = page.locator("#mc-account-menu");
  await expect(menu.getByRole("radio")).toHaveCount(2);
  await expect(menu).toContainText("Test User");
  await expect(menu).toContainText("test@example.com");
  await expect(menu).toContainText("tester");
  await expect(menu).not.toContainText("GitHub");
});

test("a user signs out of one browser from the keyboard, and the other clients continue", async ({ page, machine, browser }) => {
  const link = machine.link("docs");
  await open(page, link);
  await connected(page);
  // A second link in the same browser opens a second session.
  const tab = await page.context().newPage();
  await open(tab, machine.run("web", "--no-open"));
  const elsewhere = await browser.newContext();
  const other = await elsewhere.newPage();
  await open(other, link);
  await connected(other);

  const account = page.locator("#mc-account-item");
  const dialog = page.getByRole("alertdialog", { name: "Sign out of this browser?" });
  const ask = async () => {
    await account.press("Enter");
    const menu = page.locator("#mc-account-menu");
    await expect(menu).toContainText("Signed in to review-42 from this computer.");
    await menu.getByRole("button", { name: "Sign out" }).press("Enter");
    await expect(dialog).toContainText("text that you did not save is lost");
    await expect(dialog.getByRole("button", { name: "Cancel" })).toBeFocused();
  };
  await ask();
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();
  await expect(account).toBeFocused();
  await connected(page);

  // Without an answer the browser stays signed in, and the user can try again.
  await page.route("**/session/end", route => route.abort());
  await ask();
  await dialog.getByRole("button", { name: "Sign out" }).press("Enter");
  await expect(dialog).toContainText("You can still be signed in. Try again.");
  await page.unroute("**/session/end");
  await dialog.getByRole("button", { name: "Sign out" }).press("Enter");

  // Each tab of this browser leaves, and nothing of the session stays.
  for (const left of [page, tab]) {
    await expect(left.getByRole("heading", { name: "You are signed out" })).toBeVisible();
    await expect(left.locator("main")).toContainText("mission-control web --instance review-42");
    expect(await left.evaluate(() => localStorage.getItem("mission-control-view-key"))).toBeNull();
  }
  expect((await page.context().cookies()).filter(cookie => cookie.name.startsWith("mc_"))).toEqual([]);
  await page.goto(new URL("/#/home", link).href);
  await expect(page.locator("main")).toContainText("This browser has no session");
  // The first link of this browser does not bring it back.
  await page.goto(link);
  await expect(page.locator("main")).toContainText("the link is too old");
  await tab.goBack();
  await expect(tab.locator("#mc-account-item")).toHaveCount(0);

  await connected(other);
  machine.run("project", "add", machine.folder("more"));
  await other.keyboard.press("2");
  expect(machine.projects().map(project => project.name)).toContain("more");
  await connected(other);
  await other.reload();
  await connected(other);
  await elsewhere.close();

  await open(page, machine.link());
  await connected(page);
});

test("a user collapses and expands the project header", async ({ page, machine }) => {
  const folder = machine.gitRepo("header-demo");
  const link = machine.link("header-demo");
  await open(page, link, `#/projects/${machine.projectId("header-demo")}`);
  const main = page.getByRole("main");
  const collapse = main.getByRole("button", { name: "Collapse project header" });
  const expand = main.getByRole("button", { name: "Expand project header" });
  const strip = main.locator(".mc-project-strip");
  // The top bar always has the workspace, so the header does not show it again.
  const pill = main.locator(".mc-ws-pill");
  const pathLine = strip.locator(".mc-project-strip-path");

  // Expanded: the title and the path. The main area has no control that removes the project.
  await title(page, "header-demo");
  await expect(pill).toHaveCount(1);
  await expect(pill).toContainText("main");
  await expect(pathLine).toContainText(path.basename(folder));
  await expect(remove(page)).toHaveCount(0);
  await expect(cardRemove(page, "header-demo")).toHaveCount(1);
  await expect(collapse).toHaveAttribute("aria-expanded", "true");
  const tall = (await strip.boundingBox()).height;
  const viewAt = (await main.getByRole("group", { name: "Plan view" }).boundingBox()).y;

  // Collapsed: one line with the view control, which stays at its place.
  await collapse.click();
  await expect(expand).toBeFocused();
  await expect(expand).toHaveAttribute("aria-expanded", "false");
  await expect(pill).toHaveCount(1);
  await expect(pill).toContainText("main");
  await expect(pathLine).toHaveCount(0);
  await expect(main.getByRole("button", { name: "Switch project or workspace header-demo" })).toBeVisible();
  await expect(main.getByRole("heading", { name: "header-demo", exact: true })).toHaveCount(1);
  expect((await main.getByRole("group", { name: "Plan view" }).boundingBox()).y).toBe(viewAt);
  expect((await strip.boundingBox()).height).toBeLessThan(tall);

  // The browser keeps the choice, also for a different perspective.
  await page.reload();
  await connected(page);
  await expect(expand).toBeVisible();
  await expect(collapse).toHaveCount(0);
  await showPerspective(page, "Review");
  await expect(expand).toBeVisible();
  await expect(pathLine).toHaveCount(0);

  // The palette has the same action, and the keyboard gives the control the focus.
  await openPalette(page);
  await page.keyboard.type("expand project header");
  await page.keyboard.press("Enter");
  await expect(collapse).toBeVisible();
  await expect(pathLine).toContainText(path.basename(folder));
  await collapse.focus();
  await page.keyboard.press("Enter");
  await expect(expand).toBeFocused();
});

test("a user flows across Plan, Build, Review, Back/Forward, and Settings without a Mockup chip", async ({ page, machine }) => {
  const link = machine.link("payments-platform");
  await open(page, link, `#/projects/${machine.projectId("payments-platform")}`);
  await title(page, "payments-platform");

  // Neither the status bar nor a real empty workspace shows Mockup or pci-vault-bootstrap data.
  await expect(page.getByRole("contentinfo").getByText("Mockup", { exact: true })).toHaveCount(0);
  await expect(page.getByText("pci-vault-bootstrap")).toHaveCount(0);
  await expect(page.getByRole("main")).toContainText("No Active Changes");

  await page.locator("#mc-zen").click();
  await expect(page.getByRole("contentinfo")).toHaveCount(0);
  await expect(page.locator("#mc-enter-reading")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("contentinfo")).toBeVisible();
  await expect(page.getByRole("group", { name: "Plan view" }).getByRole("button")).toHaveCount(3);
  await page.getByRole("button", { name: /View workflow in Processes/ }).click();
  await page.locator("#mc-zen").click();
  await expect(page.getByRole("button", { name: "State Machine", exact: true })).toHaveAttribute("aria-pressed", "true");
  await page.keyboard.press("Escape");
  await expect(page.getByRole("contentinfo")).toBeVisible();

  // A real empty workspace has neither item counts nor demonstration work.
  await expect(page.locator(".mc-flow-stage").first()).toBeVisible();
  await expect(page.locator(".mc-flow-count")).toHaveCount(0);
  await expect(page.getByText("mask-card-numbers-in-logs")).toHaveCount(0);
  await page.getByRole("button", { name: "BPMN 2.0", exact: true }).click();
  await expect(page.locator(".mc-flow-track.bpmn")).toBeVisible();
  await expect(page.locator(".mc-flow-contract")).toHaveCount(0);

  // Review perspective remains usable on a narrow 375px viewport with clean empty state.
  await page.setViewportSize({ width: 375, height: 812 });
  await showPerspective(page, "Review");
  await expect(page.getByRole("main")).toContainText("No OpenSpec changes or specifications found");
  await page.setViewportSize({ width: 1280, height: 800 });

  // Build perspective shows the live idle pipeline state.
  await showPerspective(page, "Build");
  await expect(page.getByRole("tab", { name: "Switch to Build" })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("main")).toContainText("Delivery Pipeline Idle");

  // The keys 1 to 7 select the strip items, and Alt+Arrow navigates Back/Forward.
  await page.keyboard.press("2");
  await expect(stripItem(page, "Intents")).toHaveAttribute("aria-current", "page");
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(page.getByRole("tab", { name: "Switch to Build" })).toHaveAttribute("aria-selected", "true");
  await page.keyboard.press("Alt+ArrowRight");
  await expect(stripItem(page, "Intents")).toHaveAttribute("aria-current", "page");

  // Back/Forward top bar buttons also traverse history.
  await page.getByRole("button", { name: "Navigate Back" }).click();
  await expect(page.getByRole("tab", { name: "Switch to Build" })).toHaveAttribute("aria-selected", "true");
  await page.getByRole("button", { name: "Navigate Forward" }).click();
  await expect(stripItem(page, "Intents")).toHaveAttribute("aria-current", "page");

  // Home has the address #/home, and Delivery starts with Roadmaps.
  await page.keyboard.press("1");
  await expect(stripItem(page, "Home")).toHaveAttribute("aria-current", "page");
  await expect(page).toHaveURL(/#\/home$/);
  await expect(page.getByRole("tablist", { name: "Delivery view" })).toHaveCount(0);
  await page.keyboard.press("4");
  await expect(stripItem(page, "Delivery")).toHaveAttribute("aria-current", "page");
  await expect(page.getByRole("tab", { name: "Roadmaps" })).toHaveAttribute("aria-selected", "true");
  await page.getByRole("button", { name: "Navigate Back" }).click();
  await expect(stripItem(page, "Home")).toHaveAttribute("aria-current", "page");
  await expect(page).toHaveURL(/#\/home$/);
  await page.keyboard.press("2");

  // Full-page Settings opens Workflow Studio with CodeMirror, closes on Escape from the editor, and persists theme.
  await page.getByRole("button", { name: "Open Settings" }).click();
  await expect(page.getByRole("region", { name: "Settings" })).toBeVisible();
  await page.getByRole("button", { name: /Workflow Studio/ }).first().click();
  await page.getByRole("button", { name: "+ Add Security Gate" }).click();
  await expect(page.getByText("Valid workflow · 6 states · 0 errors")).toBeVisible();
  const studioCm = page.locator("#mc-studio-editor-host .CodeMirror");
  await expect(studioCm).toBeVisible();
  await expect(studioCm.locator(".CodeMirror-code .CodeMirror-linenumber").first()).toHaveText("1");
  await expect(studioCm.locator(".cm-keyword").first()).toBeVisible();
  await page.getByRole("button", { name: "BPMN XML", exact: true }).click();
  await expect(studioCm.locator(".cm-tag").first()).toBeVisible();
  await page.getByRole("button", { name: "Artifact YAML", exact: true }).click();
  await expect(studioCm.locator(".cm-atom, .cm-string").first()).toBeVisible();
  await page.getByRole("button", { name: "Mermaid", exact: true }).last().click();
  const studioSource = page.getByRole("textbox", { name: "Workflow Studio diagram source" });
  await studioSource.focus();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("region", { name: "Settings" })).toHaveCount(0);

  // Clicking the sidebar brand emblem opens Appearance & Layout directly.
  await page.getByRole("button", { name: /Customize appearance and branding/ }).click();
  await expect(page.getByRole("region", { name: "Settings" })).toBeVisible();
  await page.getByRole("group", { name: "Color scheme" }).getByRole("button", { name: "Claude Code", exact: true }).click();
  await page.getByRole("button", { name: "Light", exact: true }).click();
  await page.getByRole("button", { name: "Monogram", exact: true }).click();
  await page.getByRole("textbox", { name: "Brand monogram" }).fill("ac");
  await page.getByRole("textbox", { name: "Brand display title" }).fill("Acme Control");
  await page.keyboard.press("Escape");
  await expect(page.getByRole("region", { name: "Settings" })).toHaveCount(0);

  // Quick appearance cycle button in the top bar flips Light -> Dark.
  await page.getByRole("button", { name: /Cycle appearance/ }).click();
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-appearance", "dark");

  // Persisted scheme, appearance, and custom branding survive reload.
  await page.reload();
  await connected(page);
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-scheme", "claude-code");
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-appearance", "dark");
  await expect(page.getByRole("button", { name: /Acme Control — Customize appearance and branding/ })).toBeVisible();
  await expect(page.locator(".mc-brand-mark.monogram").first()).toHaveText("AC");
});

test("live Git worktree workspaces expand in sidebar, switch via URN hash, and recover from missing workspace hash", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("payments");
  const billingWt = machine.gitWorktree(repo, "payments-billing", "feat/billing");
  // Seed one real OpenSpec change only in the feat/billing worktree to verify per-workspace live telemetry.
  seedBilling(billingWt);
  machine.run("project", "add", repo);
  machine.run("workspace", "add", "payments", billingWt);
  const projId = machine.projectId("payments");
  const workspaces = machine
    .run("workspace", "list", "payments", "--format", "jsonl")
    .split("\n")
    .filter(Boolean)
    .map(line => JSON.parse(line).workspace);
  expect(workspaces.length).toBe(2);
  const mainWs = workspaces.find(w => w.position.OnLine?.line === "main");
  const billingWs = workspaces.find(w => w.position.OnLine?.line === "feat/billing");
  expect(mainWs).toBeTruthy();
  expect(billingWs).toBeTruthy();

  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "payments");

  // Never bleeds fake pci-vault-bootstrap telemetry onto real workspace cards.
  await expect(page.getByText("pci-vault-bootstrap")).toHaveCount(0);

  // Multi-workspace project expands nested workspace cards; clicking feat/billing loads its live telemetry.
  const billingCard = row(page, /feat\/billing/);
  await expect(billingCard).toBeVisible();
  await expect(billingCard).toHaveAttribute("title", /payments-billing/);
  await billingCard.click();
  await expect(billingCard.locator(".mc-ws-row-context")).toHaveText("billing-ledger");


  // Workflow follows the active checkout and returns to its Plan board.
  const workflow = page.getByRole("button", { name: /View workflow in Processes/ });
  await expect(billingCard.locator(".mc-grade")).toBeVisible();
  await expect(billingCard.locator(".mc-ws-row-metrics")).toContainText("1 active");
  await workflow.click();
  const verify = page.getByRole("button", { name: "Verify Gate (1)", exact: true });
  await expect(verify).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByText("mask-card-numbers-in-logs")).toHaveCount(0);
  await page.getByRole("button", { name: "BPMN 2.0", exact: true }).click();
  await expect(verify).toHaveAttribute("aria-pressed", "true");
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(workflow).toBeFocused();
  await expect(page.locator(".mc-zen-card.selected")).toContainText("Billing Ledger");

  // Top-bar workspace switcher shows the live grade badge without overlapping the Delivery switch.
  await page.setViewportSize({ width: 1000, height: 800 });
  await showPerspective(page, "Build");
  const switcher = page.getByRole("button", { name: /Switch project or workspace/ });
  const tabs = page.getByRole("tablist", { name: "Delivery view" });
  await expect(switcher.locator(".mc-grade")).toBeVisible();
  const switcherBox = await switcher.boundingBox();
  const tabsBox = await tabs.boundingBox();
  expect(switcherBox).toBeTruthy();
  expect(tabsBox).toBeTruthy();
  // A narrow top bar puts the switch on a second line.
  const apart =
    switcherBox.x + switcherBox.width <= tabsBox.x + 1 || switcherBox.y + switcherBox.height <= tabsBox.y + 1;
  expect(apart).toBe(true);
  await page.setViewportSize({ width: 1280, height: 800 });
  await stripItem(page, "Intents").click();

  // Clicking the open multi-workspace project row collapses and re-expands its workspace cards on desktop.
  const nestedBillingCard = page.getByRole("complementary", { name: "Primary sidebar" }).locator(".mc-ws-card", { hasText: /feat\/billing/ });
  await row(page, /^payments/).click();
  await expect(nestedBillingCard).toHaveCount(0);
  await row(page, /^payments/).click();
  await expect(nestedBillingCard).toBeVisible();

  // On a narrow viewport, toggling disclosure inside the mobile Projects sheet keeps the sheet open.
  await page.setViewportSize({ width: 390, height: 844 });
  await page.getByRole("button", { name: "Show the project list" }).click();
  const sheet = page.getByRole("dialog", { name: "Projects" });
  const sheetBillingCard = sheet.locator(".mc-ws-card", { hasText: /feat\/billing/ });
  await expect(sheet).toBeVisible();
  await expect(sheetBillingCard).toBeVisible();
  await sheet.getByRole("button", { name: /^payments/ }).click();
  await expect(sheet).toBeVisible();
  await expect(sheetBillingCard).toHaveCount(0);
  await sheet.getByRole("button", { name: /^payments/ }).click();
  await expect(sheet).toBeVisible();
  await expect(sheetBillingCard).toBeVisible();
  await page.setViewportSize({ width: 1280, height: 800 });

  // Selecting the peer workspace updates the URL hash and active workspace details.
  await expect(page).toHaveURL(new RegExp(`#/projects/${projId}/workspaces/${billingWs.id}$`));
  await expect(page.getByRole("main")).toContainText(billingWt);

  // Reloading preserves the selected peer workspace from the URN hash.
  await page.reload();
  await connected(page);
  await expect(page.getByRole("main")).toContainText("feat/billing");
  await expect(page.getByRole("main")).toContainText(billingWt);

  // Hash naming a missing workspace falls back to the default workspace and replaces hash.
  await page.evaluate(
    hash => (location.hash = hash),
    `#/projects/${projId}/workspaces/urn:mc:ws:missing-00000000`,
  );
  await expect(page).toHaveURL(new RegExp(`#/projects/${projId}/workspaces/${billingWs.id}$`));
});

test("the top-bar switcher of a long project and branch shrinks and keeps apart from the Delivery switch from 320 px to 1440 px", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const name = "payments-platform-with-a-very-long-project-title";
  const repo = machine.gitRepo(name);
  machine.git(repo, "checkout", "-b", "feat/a-very-long-branch-name-for-the-workspace-switcher");
  // One OpenSpec change gives the workspace a rollup grade.
  const change = path.join(repo, "openspec", "changes", "billing-ledger");
  fs.mkdirSync(path.join(change, "specs", "billing"), { recursive: true });
  fs.writeFileSync(path.join(change, "proposal.md"), "# Billing Ledger\n\n## Why\nTrack billing events.\n\n## What Changes\nAdd ledger entries.\n");
  fs.writeFileSync(
    path.join(change, "specs", "billing", "spec.md"),
    "## ADDED Requirements\n\n### Requirement: Record ledger entry\nWHEN a charge settles, the billing service SHALL append an immutable ledger entry.\n\n#### Scenario: Settled charge\n- **WHEN** a charge settles\n- **THEN** a ledger entry is recorded\n",
  );
  fs.writeFileSync(path.join(change, "tasks.md"), "- [x] 1.1 Define ledger type\n");
  machine.run("project", "add", repo);
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${machine.projectId(name)}`);
  await title(page, name);
  await showPerspective(page, "Build");

  const bar = page.locator(".mc-shell-bar");
  const switcher = bar.getByRole("button", { name: /Switch project or workspace/ });
  const tabs = bar.getByRole("tablist", { name: "Delivery view" });
  // The top bar has the grade with its score, so the project header does not repeat it.
  await page.setViewportSize({ width: 1440, height: 800 });
  for (const view of ["Build", "Review"]) {
    await tabs.getByRole("tab", { name: `Switch to ${view}` }).click();
    await expect(switcher.locator(".mc-grade")).toHaveText(/^[A-F] · \d+(\.\d+)?$/);
    await expect(page.locator(".mc-project-strip")).toContainText("Score floor");
    await expect(page.locator(".mc-project-strip .mc-grade")).toHaveCount(0);
  }
  // A long decimal score must fit too.
  await switcher.locator(".mc-grade-score").evaluate(el => (el.textContent = " · 99.5"));
  for (const width of [320, 390, 1000, 1440]) {
    await page.setViewportSize({ width, height: 800 });
    await expect(tabs).toBeVisible();
    await expect(switcher.locator(".mc-grade")).toBeVisible();
    await expectNotCut(switcher.locator(".mc-grade"), `the grade at ${width} px`);
    // The title keeps the space of a short word, and a narrow bar hides the branch first.
    const shown = await switcher.locator(".mc-cut").first().evaluate(el => Math.min(el.clientWidth, el.parentElement.clientWidth));
    expect(shown, `the width of the title at ${width} px`).toBeGreaterThan(40);
    await expect(switcher.locator(".mc-ws-pill")).toBeVisible({ visible: width >= 1000 });
    for (const button of await bar.locator(".mc-shell-bar-left button, .mc-shell-bar-right button").all())
      if (await button.isVisible()) await expectNotCut(button, `a button of the top bar at ${width} px`);
    // The title and the branch end with an ellipsis when they do not fit.
    const cuts = await switcher.locator(".mc-cut").evaluateAll(els => els.map(el => getComputedStyle(el).textOverflow));
    expect(cuts.length).toBeGreaterThanOrEqual(2);
    expect(cuts.every(cut => cut === "ellipsis")).toBe(true);
    // The switcher and the Delivery switch do not overlap.
    const a = await switcher.boundingBox();
    const b = await tabs.boundingBox();
    const apart = a.x + a.width <= b.x + 1 || b.x + b.width <= a.x + 1 || a.y + a.height <= b.y + 1 || b.y + b.height <= a.y + 1;
    expect(apart, `the switcher overlaps the Delivery switch at ${width} px`).toBe(true);
    // It also keeps apart from each button of the first line.
    const covered = await bar.locator("button").evaluateAll((els, a) =>
      els
        .filter(el => el.getClientRects().length > 0 && !el.querySelector(".mc-grade"))
        .map(el => ({ name: el.getAttribute("aria-label") || el.textContent, box: el.getBoundingClientRect() }))
        .filter(({ box }) => box.left < a.x + a.width - 1 && box.right > a.x + 1 && box.top < a.y + a.height - 1 && box.bottom > a.y + 1)
        .map(({ name }) => name), a);
    expect(covered, `buttons below the switcher at ${width} px`).toEqual([]);
    // Each control of the top bar is inside the viewport.
    const outside = await bar.locator("button").evaluateAll((els, viewport) =>
      els
        .filter(el => el.getClientRects().length > 0)
        .map(el => ({ name: el.getAttribute("aria-label") || el.textContent, box: el.getBoundingClientRect() }))
        .filter(({ box }) => box.left < -0.5 || box.right > viewport + 0.5)
        .map(({ name }) => name), width);
    expect(outside, `controls outside the viewport at ${width} px`).toEqual([]);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(width);
  }
});

test("Review of a requirement is complete on a phone and in the default inspector", async ({ page, machine }) => {
  const repo = machine.gitRepo("field-manuals");
  const change = path.join(repo, "openspec", "changes", "search-without-a-signal");
  fs.mkdirSync(path.join(change, "specs", "search"), { recursive: true });
  fs.writeFileSync(path.join(change, "proposal.md"), "# Search without a signal\n\n## Why\nField engineers lose signal.\n");
  fs.writeFileSync(
    path.join(change, "specs", "search", "spec.md"),
    "# Search\n\n## ADDED Requirements\n\n### Requirement: Results without a signal\nWHEN a device has no signal, the search SHALL show results from the device.\n\n#### Scenario: Saved manual\n- **WHEN** an engineer searches underground\n- **THEN** the search shows the saved manual\n",
  );
  machine.run("project", "add", repo);
  await page.setViewportSize({ width: 1440, height: 900 });
  await open(page, machine.run("web", "--no-open"), `#/projects/${machine.projectId("field-manuals")}`);
  await title(page, "field-manuals");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Search without a signal/ }).click();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "1 req" }).click();
  await expect(page.locator(".mc-doc-head .mc-document-meta")).toHaveText("Review/Requirements specification · Proposed");

  // An open thread adds its count to the tab, and each name of a tab is complete.
  await page.getByRole("button", { name: "Comments of the document" }).click();
  await page.getByLabel("New comment on this document").fill("Which manuals are saved?");
  await page.locator(".mc-comment-new button").click();
  const names = page.locator(".mc-dock-inspector .mc-side-tab");
  await expect(names).toHaveText(["Metadata", "Comments1", "Scoring"]);
  async function checkInspectorTabs() {
    for (const name of await names.all()) {
      await expectNotCut(name, "an inspector tab");
      for (const part of await name.locator("span").filter({ hasText: /./ }).all()) await expectNotCut(part, "the name of an inspector tab");
    }
  }
  await checkInspectorTabs();
  // Exercise wider text even on machines with a narrow system font.
  const style = await page.addStyleTag({ content: ".mc-dock-inspector .mc-side-tab { letter-spacing: 0.12em; }" });
  await checkInspectorTabs();
  await style.evaluate(el => el.remove());

  for (const width of [320, 390]) {
    await page.setViewportSize({ width, height: 900 });
    const card = page.locator(".mc-spec-req");
    await card.scrollIntoViewIfNeeded();
    for (const part of await page.locator(".mc-doc-head button, .mc-doc-head h2, .mc-reading-strip > *, .mc-spec-req-head *").all())
      if (await part.isVisible()) await expectNotCut(part, `a part of the document at ${width} px`, { vertical: false });
    // No word of the title is on two lines, and the badges do not overlap the title.
    const heading = card.locator(".mc-spec-req-title");
    const broken = await heading.evaluate(el => {
      const text = document.createTreeWalker(el, NodeFilter.SHOW_TEXT).nextNode();
      return [...text.data.matchAll(/\S+/g)]
        .filter(word => {
          const range = document.createRange();
          range.setStart(text, word.index);
          range.setEnd(text, word.index + word[0].length);
          return range.getClientRects().length > 1;
        })
        .map(word => word[0]);
    });
    expect(broken, `words on two lines at ${width} px`).toEqual([]);
    const top = await heading.boundingBox();
    const badges = await card.locator(".mc-spec-req-meta").boundingBox();
    expect(badges.y).toBeGreaterThanOrEqual(top.y + top.height - 1);
  }

  // Hiding the sidebar adds Find beside the document's Reading control.
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.getByRole("button", { name: "Hide primary sidebar" }).click();
  const bar = page.locator(".mc-shell-bar");
  await expect(bar.getByRole("button", { name: /^Find/ })).toBeVisible();
  await expect(bar.getByRole("button", { name: "Reading" })).toBeVisible();
  for (const width of [320, 390, 420]) {
    await page.setViewportSize({ width, height: 900 });
    for (const button of await bar.locator("button:visible").all())
      await expectNotCut(button, `a Review toolbar button at ${width} px`);
  }
});

test("bare Git repository shows guided empty-workspace state and keeps Settings accessible", async ({ page, machine }) => {
  const bare = machine.bareGitRepo("bare.git");
  machine.run("project", "add", bare);
  const projId = machine.projectId("bare");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "bare");
  await expect(page.getByText("This repository has no attached workspaces yet.")).toBeVisible();
  await expect(page.getByText(/mission-control workspace add .* <path>/)).toBeVisible();
  await expect(page.getByRole("main").getByRole("button", { name: "Add workspace…" })).toBeVisible();
  await expect(page.getByRole("tablist", { name: "Delivery view" })).toHaveCount(0);

  // Settings remains accessible from the strip.
  await page.getByRole("button", { name: "Open Settings" }).click();
  await expect(page.getByRole("region", { name: "Settings" })).toBeVisible();
});

test("Knowledge perspective shows real empty state, persists new concepts to local.ttl, and lists live KB sources", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("payments");
  fs.mkdirSync(path.join(repo, "kb", "runbooks"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    [
      "[workspace.mounts.runbooks]",
      'kind = "folder"',
      'role = "knowledge-base"',
      'path = "kb/runbooks"',
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("payments");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "payments");

  // Shortcut 5 switches directly to Knowledge (Data Dictionary) with a clean empty state (no fake PCI concepts).
  await page.keyboard.press("5");
  await expect(stripItem(page, "Knowledge")).toHaveAttribute("aria-current", "page");
  await expect(page.getByRole("button", { name: "Data Dictionary", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByText("No dictionary concepts in this workspace yet")).toBeVisible();
  await expect(page.getByText("Idempotency Key")).toHaveCount(0);

  // Adding the first local concept persists it to .mission-control/dictionary/local.ttl and enables Turtle/JSON-LD views.
  await page.getByRole("textbox", { name: "New concept label" }).fill("Merchant Account");
  await page.getByRole("textbox", { name: "New concept definition" }).fill("Settlement account assigned to a registered merchant.");
  await page.getByRole("button", { name: "+ Add local concept" }).click();
  await expect(page.getByRole("heading", { name: "Merchant Account" })).toBeVisible();
  await expect(page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Merchant Account" })).toHaveAttribute("aria-current", "true");
  const createdTtl = path.join(repo, ".mission-control", "dictionary", "local.ttl");
  await expect.poll(() => fs.existsSync(createdTtl)).toBe(true);
  expect(fs.readFileSync(createdTtl, "utf8")).toContain("Merchant Account");

  // Serialization switch shows syntax-highlighted Turtle and JSON-LD via moonbitlang/editor.
  await page.getByRole("button", { name: "Turtle", exact: true }).click();
  const turtleView = page.getByLabel("Concept Turtle source");
  await expect(turtleView).toContainText("@prefix skos:");
  await expect(turtleView).toContainText("Merchant Account");
  await expect(turtleView.locator(".moonbit-gutter").first()).toBeVisible();
  await page.getByRole("button", { name: "JSON-LD", exact: true }).click();
  const jsonLdView = page.getByLabel("Concept JSON-LD source");
  await expect(jsonLdView).toContainText("\"@type\": \"skos:Concept\"");
  await page.getByRole("button", { name: "Structured", exact: true }).click();

  // Knowledge Base tab shows the real mounted knowledge-base source (and never fake PCI runbooks).
  await page.getByRole("button", { name: "Knowledge Base", exact: true }).click();
  await expect(page.getByRole("button", { name: "Knowledge Base", exact: true })).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByRole("main")).toContainText("runbooks");
  await expect(page.getByText("PCI Log Redaction Runbook")).toHaveCount(0);
});

test("Knowledge Base source cards show the kind and strategies of an OKF bundle at depth and a declared folder", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("payments");
  fs.mkdirSync(path.join(repo, "kb", "bundles", "x"), { recursive: true });
  fs.writeFileSync(path.join(repo, "kb", "bundles", "x", "index.md"), "---\nokf_version: 0.3\n---\n# X\n");
  fs.mkdirSync(path.join(repo, "glossary"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    ["[workspace.bundles.glossary]", 'path = "glossary"', ""].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("payments");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "payments");

  await page.keyboard.press("5");
  await page.getByRole("button", { name: "Knowledge Base", exact: true }).click();
  const main = page.getByRole("main");
  const okfCard = main.locator(".mc-kb-bundle-card", { hasText: "OKF 0.3" });
  await expect(okfCard).toHaveCount(1);
  await expect(okfCard).toContainText("okf-scan");
  const folderCard = main.locator(".mc-kb-bundle-card", { hasText: "glossary" });
  await expect(folderCard).toHaveCount(1);
  await expect(folderCard).toContainText("Folder");
  await expect(folderCard).toContainText("declared");
});

test("Settings Mounts & Workspaces shows live in-tree sources, valid/refused mounts, and live rail badge", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("payments");
  fs.mkdirSync(path.join(repo, "openspec"), { recursive: true });
  fs.mkdirSync(path.join(repo, "shared", "glossary"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    [
      "[workspace.mounts.glossary]",
      'kind = "folder"',
      'role = "dictionary"',
      'path = "shared/glossary"',
      "",
      "[workspace.mounts.escape]",
      'kind = "folder"',
      'role = "knowledge-base"',
      'path = "../secrets"',
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("payments");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "payments");

  // Mount counts are unknown until the user opens Mounts.
  const activeCard = row(page, /^payments/);
  await expect(activeCard.getByText("1 mount")).toHaveCount(0);

  // Open Settings -> Mounts & Workspaces and verify live rail badge and composed source details.
  await page.getByRole("button", { name: "Open Settings" }).click();
  const settings = page.getByRole("region", { name: "Settings" });
  await expect(settings).toBeVisible();
  const mountsNav = settings.getByRole("button", { name: /Mounts & Workspaces/ });
  await mountsNav.click();
  await expect(mountsNav).toContainText("3 sources");
  await expect(mountsNav).not.toContainText("Preview");

  await expect(settings.getByText("In-Tree Sources", { exact: true })).toBeVisible();
  await expect(settings.getByText("openspec", { exact: true }).first()).toBeVisible();
  await expect(settings.getByText("Configured Mounts", { exact: true })).toBeVisible();
  await expect(settings.getByText("glossary", { exact: true })).toBeVisible();
  await expect(settings.getByText("escape", { exact: true })).toBeVisible();
  await expect(settings.getByText("Refused: InvalidPath(PathTraversal)")).toBeVisible();
});

test("primary and secondary sidebars resize via draggable splitters, and the side panels collapse with persistence", async ({ page, machine }) => {
  const link = machine.link("payments");
  await open(page, link, `#/projects/${machine.projectId("payments")}`);
  await title(page, "payments");

  // Primary sidebar splitter drags wider, persists across reload, and resets on double-click.
  const primarySplitter = page.getByRole("separator", { name: "Resize primary sidebar" });
  await expect(primarySplitter).toBeVisible();
  const box = await primarySplitter.boundingBox();
  expect(box).toBeTruthy();
  await page.mouse.move(box.x + box.width / 2, box.y + 80);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2 + 70, box.y + 80, { steps: 4 });
  await page.mouse.up();
  const resized = Number(await primarySplitter.getAttribute("aria-valuenow"));
  expect(resized).toBeGreaterThanOrEqual(330);

  await page.reload();
  await connected(page);
  await expect(page.getByRole("separator", { name: "Resize primary sidebar" })).toHaveAttribute("aria-valuenow", String(resized));

  await page.getByRole("separator", { name: "Resize primary sidebar" }).dblclick();
  await expect(page.getByRole("separator", { name: "Resize primary sidebar" })).toHaveAttribute("aria-valuenow", "272");

  // Switch to Knowledge -> Data Dictionary and test the Navigation Pane splitter, top-bar
  // Navigation Pane & Inspector dock toggles, and persistence across reload.
  await page.keyboard.press("5");
  const navSplitter = page.getByRole("separator", { name: "Resize Navigation Pane" });
  await expect(navSplitter).toBeVisible();
  await navSplitter.focus();
  // Navigation Pane is at the left of its splitter, so the right arrow makes it wider.
  await page.keyboard.press("ArrowRight");
  await expect(navSplitter).toHaveAttribute("aria-valuenow", "264");

  const navToggle = page.locator("#navigation-pane-control");
  const inspToggle = page.locator("#inspector-pane-control");
  await navToggle.click();
  await expect(navToggle).toHaveAttribute("aria-label", "Show navigation pane");
  await expect(page.getByRole("complementary", { name: "Data Dictionary", exact: true })).toHaveCount(0);
  await expect(navSplitter).toHaveCount(0);

  await inspToggle.click();
  await expect(inspToggle).toHaveAttribute("aria-label", "Show inspector");
  await expect(page.locator(".mc-dock-inspector")).toHaveCount(0);

  // The collapsed states persist across reload and expand cleanly.
  await page.reload();
  await connected(page);
  await showPerspective(page, "Knowledge");
  await expect(navToggle).toHaveAttribute("aria-label", "Show navigation pane");
  await expect(inspToggle).toHaveAttribute("aria-label", "Show inspector");
  await navToggle.click();
  await expect(page.getByRole("separator", { name: "Resize Navigation Pane" })).toBeVisible();
  await inspToggle.click();
  await expect(page.locator(".mc-dock-inspector")).toBeVisible();
});

test("the 4-slot workbench shell keeps Navigation Pane and Secondary Sidebar independent across perspectives", async ({ page, machine }) => {
  const folder = machine.gitRepo("sidebar-demo");
  const link = machine.link("sidebar-demo");
  await open(page, link, `#/projects/${machine.projectId("sidebar-demo")}`);
  await title(page, "sidebar-demo");
  const main = page.getByRole("main");
  const projectPanel = main.getByRole("complementary", { name: "Project", exact: true });
  const dictionaryPanel = main.getByRole("complementary", { name: "Data Dictionary", exact: true });
  const secToggle = page.locator("#secondary-sidebar-control");
  const splitter = main.getByRole("separator", { name: "Resize Secondary Sidebar" });

  // Plan gives no navigation or inspector panel, and Secondary Sidebar defaults to closed.
  // The Secondary Sidebar toggle is the last control of the top bar. Settings is in the strip.
  await expect(secToggle).toHaveAttribute("aria-label", "Show secondary sidebar");
  await expect(secToggle).toHaveAttribute("aria-expanded", "false");
  await expect(main.getByRole("complementary")).toHaveCount(0);
  await expect(splitter).toHaveCount(0);
  await expect(page.getByRole("navigation", { name: "Main" }).getByRole("button", { name: /Open Settings/ })).toBeVisible();
  await expect(page.locator(".mc-shell-bar").getByRole("button", { name: /Open Settings/ })).toHaveCount(0);
  const appearanceBox = await page.getByRole("button", { name: /Cycle appearance/ }).boundingBox();
  const showBox = await secToggle.boundingBox();
  expect(showBox.x).toBeGreaterThanOrEqual(appearanceBox.x + appearanceBox.width);
  expect(Math.abs(showBox.y + showBox.height / 2 - (appearanceBox.y + appearanceBox.height / 2))).toBeLessThan(2);

  // Opening Secondary Sidebar shows the Project panel and keeps focus on the top-bar toggle.
  await secToggle.click();
  await expect(projectPanel).toBeVisible();
  await expect(secToggle).toBeFocused();
  await expect(secToggle).toHaveAttribute("aria-label", "Hide secondary sidebar");
  await expect(secToggle).toHaveAttribute("aria-expanded", "true");
  await expect(splitter).toBeVisible();
  await expect(projectPanel).toContainText("sidebar-demo");
  await expect(projectPanel).toContainText(path.basename(folder));
  expect((await secToggle.boundingBox()).x).toBe(showBox.x);
  await expect(remove(page)).toHaveCount(0);

  // Secondary Sidebar sits at the far right of the main area, after the stage.
  const mainBox = await main.boundingBox();
  const panelBox = await projectPanel.boundingBox();
  const stageBox = await main.locator(".mc-perspective-stage").boundingBox();
  expect(Math.abs(panelBox.x + panelBox.width - (mainBox.x + mainBox.width))).toBeLessThan(2);
  expect(stageBox.x + stageBox.width).toBeLessThanOrEqual(panelBox.x + 1);
  // Its splitter is at its left side: a drag to the left makes the sidebar wider.
  const splitBox = await splitter.boundingBox();
  expect(splitBox.x).toBeLessThan(panelBox.x + 4);
  await page.mouse.move(splitBox.x + splitBox.width / 2, splitBox.y + 80);
  await page.mouse.down();
  await page.mouse.move(splitBox.x + splitBox.width / 2 - 60, splitBox.y + 80, { steps: 4 });
  await page.mouse.up();
  expect(Number(await splitter.getAttribute("aria-valuenow"))).toBeGreaterThanOrEqual(300);
  expect((await projectPanel.boundingBox()).width).toBeGreaterThan(panelBox.width + 50);
  await splitter.dblclick();
  await expect(splitter).toHaveAttribute("aria-valuenow", "248");

  // Secondary Sidebar stays open across Build and Knowledge while Knowledge docks Dictionary in Navigation Pane.
  await showPerspective(page, "Build");
  await expect(projectPanel).toBeVisible();

  await showPerspective(page, "Knowledge");
  await expect(dictionaryPanel).toBeVisible();
  await expect(projectPanel).toBeVisible();
  await expect(dictionaryPanel.getByRole("searchbox", { name: "Filter dictionary concepts" })).toBeVisible();
  const dictBox = await dictionaryPanel.boundingBox();
  const projBox = await projectPanel.boundingBox();
  expect(dictBox.x).toBeLessThan(projBox.x);
  // All three docks can be open together without displacing the canvas.
  await expect(main.locator(".mc-dock-inspector")).toBeVisible();
  const canvas = await main.locator(".mc-perspective-stage").boundingBox();
  expect(canvas.width).toBeGreaterThanOrEqual(224);
  expect(canvas.x).toBeGreaterThanOrEqual(dictBox.x + dictBox.width - 1);
  expect(projBox.x + projBox.width).toBeLessThanOrEqual(mainBox.x + mainBox.width + 1);

  // Returning to Plan collapses the empty Navigation Pane while keeping Project open in Secondary Sidebar.
  await showPerspective(page, "Plan");
  await expect(projectPanel).toBeVisible();
  await expect(dictionaryPanel).toHaveCount(0);

  // The browser keeps the open Secondary Sidebar across reload.
  await page.reload();
  await connected(page);
  await expect(projectPanel).toBeVisible();
  await showPerspective(page, "Knowledge");
  await expect(dictionaryPanel).toBeVisible();
  await expect(projectPanel).toBeVisible();

  // Closing Secondary Sidebar hides Project across perspectives without collapsing Navigation Pane, and persists across reload.
  await secToggle.click();
  await expect(secToggle).toBeFocused();
  await expect(secToggle).toHaveAttribute("aria-label", "Show secondary sidebar");
  await expect(projectPanel).toHaveCount(0);
  await expect(dictionaryPanel).toBeVisible();
  await expect(splitter).toHaveCount(0);
  await showPerspective(page, "Plan");
  await expect(secToggle).toHaveAttribute("aria-expanded", "false");
  await expect(main.getByRole("complementary")).toHaveCount(0);
  await page.reload();
  await connected(page);
  await expect(secToggle).toHaveAttribute("aria-expanded", "false");
  await expect(main.getByRole("complementary")).toHaveCount(0);

  // Keyboard Enter toggles Secondary Sidebar open and closed while keeping focus on the control.
  await secToggle.focus();
  await page.keyboard.press("Enter");
  await expect(projectPanel).toBeVisible();
  await expect(secToggle).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(secToggle).toBeFocused();
  await expect(projectPanel).toHaveCount(0);
});

test("Live OpenSpec workspace projects real changes and reading packets into Plan, Build, and Review", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("audit-svc");
  const changeDir = path.join(repo, "openspec", "changes", "add-live-audit");
  fs.mkdirSync(path.join(changeDir, "specs", "audit"), { recursive: true });
  fs.writeFileSync(
    path.join(changeDir, "proposal.md"),
    "# Change Proposal: Live Audit Trail\n\nRecord real workspace mutations.\n",
  );
  fs.writeFileSync(
    path.join(changeDir, "specs", "audit", "spec.md"),
    "# Audit Spec\n\n## ADDED Requirements\n\n### Requirement: Emit audit event\nThe server SHALL emit an audit record.\n\n#### Scenario: Write succeeded\n- **WHEN** a write succeeds\n- **THEN** an audit entry is appended\n",
  );
  fs.writeFileSync(
    path.join(changeDir, "tasks.md"),
    "# Tasks\n\n- [x] 1.1 Define audit DTO\n- [ ] 1.2 Wire server handler\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("audit-svc");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "audit-svc");

  // Plan renders the live OpenSpec change card.
  await expect(page.locator(".mc-zen-card", { hasText: "Live Audit Trail" })).toContainText("openspec");
  await expect(page.getByText("Live Audit Trail")).toBeVisible();
  await expect(page.getByText("1/2 tasks")).toBeVisible();

  // The board can shrink in Zen, but its earlier scroll position survives.
  await page.setViewportSize({ width: 1100, height: 420 });
  const board = page.locator(".mc-plan-scroll");
  const y = await board.evaluate(el => {
    el.scrollTop = 100;
    return el.scrollTop;
  });
  expect(y).toBeGreaterThan(0);
  await page.locator("#mc-zen").click();
  await page.keyboard.press("Escape");
  await expect.poll(() => board.evaluate(el => el.scrollTop)).toBe(y);
  await page.setViewportSize({ width: 1100, height: 700 });

  // Build renders the live OpenSpec delivery pipeline.
  await page.keyboard.press("4");
  await page.getByRole("tab", { name: "Switch to Build" }).click();
  await expect(page.getByText("Live OpenSpec delivery pipeline")).toBeVisible();
  await expect(page.getByText("openspec/changes/add-live-audit")).toBeVisible();

  // Review opens the landing page first; clicking the active change enters its live reading packet.
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Live Audit Trail/ }).click();
  await expect(page.locator(".mc-doc-head .mc-document-meta")).toHaveText("Review/Proposal");
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Audit Spec" }).click();
  await expect(page.getByText("Emit audit event")).toBeVisible();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Tasks" }).click();
  await expect(page.getByText("Define audit DTO")).toBeVisible();
  await expect(page.getByText("Wire server handler")).toBeVisible();
  await page.locator("#mc-enter-reading").click();
  const current = page.locator(".mc-focused-prose h1");
  const titleBefore = await current.innerText();
  await page.getByRole("button",{name:"Previous document"}).click();
  await expect(current).not.toHaveText(titleBefore);
  await page.getByRole("button",{name:"Next document"}).click();
  await expect(current).toHaveText(titleBefore);
});

test("HTML review keeps local images, static designs and keyboard return in the packet", async ({ page, machine }) => {
  const repo = machine.gitRepo("reading-room");
  const folder = path.join(repo, "openspec", "changes", "review-room");
  fs.mkdirSync(path.join(folder, "demo"), { recursive: true });
  fs.writeFileSync(path.join(folder, "proposal.md"), [
    "# Reading Room", "", "## Example", "", "Open [the example](demo/index.html).", "",
    "![Reader queue](demo/queue.svg)", "", "![Missing illustration](missing.png)", "",
  ].join("\n"));
  fs.writeFileSync(path.join(folder, "demo", "queue.svg"),
    '<svg xmlns="http://www.w3.org/2000/svg" width="60" height="40"><rect width="40" height="30"/></svg>');
  fs.writeFileSync(path.join(folder, "demo", "index.html"),
    '<div id="app"></div><script>document.body.textContent="Example is running"</script>');
  fs.writeFileSync(path.join(folder, "demo", "design.css"), "h1 { color: rgb(31, 43, 57) }");
  fs.writeFileSync(path.join(folder, "design.html"), [
    '<link rel="stylesheet" href="demo/design.css">',
    '<h1>Reader design</h1><a href="#details">Jump to figure</a>',
    '<figure><svg width="60" height="40"><circle cx="20" cy="20" r="12"/></svg></figure>',
    '<div style="height:1200px"></div>',
    '<details id="details"><summary>Figure notes</summary><p>Local details</p></details>',
    '<script>document.body.textContent="Unexpected interaction"</script>',
  ].join("\n"));
  machine.run("project", "add", repo);
  const project = machine.projectId("reading-room");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + project);
  await title(page, "reading-room");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Reading Room/ }).click();
  await page.locator("#mc-enter-reading").click();
  await expect(page.getByRole("button", { name: "Next document" })).toHaveAttribute("aria-disabled", "true");
  await page.getByRole("button", { name: "Contents" }).click();
  await expect(page.locator("#mc-reading-toc")).not.toContainText("Design");
  await page.keyboard.press("Escape");
  await page.keyboard.press("Escape");
  const origin = page.locator("#mc-review-origin");
  const trigger = origin.getByRole("button", { name: "the example" });
  await expect(origin.getByRole("img", { name: "Reader queue" })).toBeVisible();
  await expect(page.locator(".mc-review-file-notice")).toContainText("Missing illustration");
  await trigger.press("Enter");
  const example = page.locator("#mc-review-example");
  await expect(example).toContainText("demo/index.html");
  await expect(example).toContainText("no static content");
  await expect(example.getByRole("button", { name: "Expand preview" })).toBeHidden();
  await expect(example.getByRole("img", { name: "Reader queue" })).toBeVisible();
  await expect(page.locator("#mc-example-back")).toBeFocused();
  await example.getByRole("button", { name: "Start interactive preview" }).press("Enter");
  await expect(example).toContainText("The example stopped");
  await expect(example.getByRole("button", { name: "Expand preview" })).toBeHidden();
  await expect(example.getByRole("img", { name: "Reader queue" })).toBeVisible();
  await example.getByRole("button", { name: "Source" }).press("Enter");
  await expect(example.locator(".mc-code-viewer")).toContainText("Example is running");
  await example.getByRole("button", { name: "Back to document" }).press("Enter");
  await expect(trigger).toBeFocused();
  await page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Design" }).click();
  await expect(page.locator("#mc-enter-reading")).toHaveCount(0);
  const frame = page.frameLocator("#mc-example-frame iframe");
  await expect(frame.getByRole("heading", { name: "Reader design" })).toHaveCSS("color", "rgb(31, 43, 57)");
  await expect(frame.locator("figure svg circle")).toBeVisible();
  await expect(frame.locator("script")).toHaveCount(0);
  // The review pane and the preview scroll independently. Position only the
  // outer frame so the fragment jump must reveal the target inside it.
  await page.locator("#mc-example-frame iframe").scrollIntoViewIfNeeded();
  await expect(frame.locator("summary")).not.toBeInViewport();
  await frame.getByRole("link", { name: "Jump to figure" }).press("Enter");
  await expect(frame.locator("summary")).toBeInViewport();
  await frame.locator("summary").press("Enter");
  await expect(frame.getByText("Local details")).toBeVisible();
  await page.getByRole("button", { name: "Expand preview" }).press("Enter");
  await expect(page.locator("#mc-example-frame iframe")).toHaveCSS("height", "595px");
  await page.getByRole("button", { name: "Restore preview size" }).press("Enter");
  await expect(page.locator("#mc-example-frame iframe")).toHaveCSS("height", "350px");
  await page.getByRole("button", { name: "Source", exact: true }).click();
  await expect(page.locator(".mc-review-canvas .mc-code-viewer")).toContainText("Unexpected interaction");
  await expect(page.locator("#mc-example-frame iframe")).toHaveCount(0);
});

test("HTML review restores either caller on a narrow screen and isolates the example", async ({ page, machine }) => {
  const repo = machine.gitRepo("library");
  const folder = path.join(repo, "openspec", "changes", "review-queue");
  fs.mkdirSync(folder, { recursive: true });
  for (const doc of ["proposal", "design"]) {
    fs.writeFileSync(path.join(folder, doc + ".md"),
      (doc === "design" ? "# Design of the queue" : "# Review queue") + "\n\n## Example\n\n[Open example](example.html)\n");
  }
  const examplePath = path.join(folder, "example.html");
  const styles = path.join(folder, "styles");
  fs.mkdirSync(styles);
  fs.writeFileSync(path.join(styles, "main.css"), '@import url("theme.css");');
  fs.writeFileSync(path.join(styles, "theme.css"), '@import url( type.css ); h1, p { color: rgb(31, 43, 57) }');
  fs.writeFileSync(path.join(styles, "type.css"), '@import "spacing.css"; h1, p { font-size: 23px }');
  fs.writeFileSync(path.join(styles, "spacing.css"), 'h1, p { letter-spacing: 2px }');
  fs.writeFileSync(examplePath, [
    '<link rel="stylesheet" href="styles/main.css">',
    '<div id="app"><h1>Reading list</h1></div>',
    '<script>',
    'async function show() {',
    '  const isolated = [typeof window, typeof parent, typeof localStorage, typeof proton, typeof opener].every(v => v==="undefined");',
    '  let blocked = false;',
    '  try { await fetch("https://example.invalid/preview"); } catch { blocked = true; }',
    '  document.getElementById("app").innerHTML = isolated && blocked ? "<p>Local example</p>" : "Unexpected access";',
    '}',
    'show();',
    '</script>',
  ].join("\n"));
  const external = [];
  page.on("request", request => {
    if (request.url().startsWith("https://example.invalid/")) external.push(request.url());
  });
  machine.run("project", "add", repo);
  const project = machine.projectId("library");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + project);
  await title(page, "library");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Review queue/ }).click();
  await page.setViewportSize({ width: 420, height: 850 });
  const link = page.locator("#mc-review-origin").getByRole("button", { name: "Open example" });
  const example = page.locator("#mc-review-example");
  const start = example.getByRole("button", { name: "Start interactive preview" });
  await link.press("Enter");
  await expect(page.locator("#mc-example-back")).toBeFocused();
  const expectTheme = async text => {
    const content = example.frameLocator("iframe").getByText(text);
    await expect(content).toBeVisible();
    await expect(content).toHaveCSS("color", "rgb(31, 43, 57)");
    await expect(content).toHaveCSS("font-size", "23px");
    await expect(content).toHaveCSS("letter-spacing", "2px");
  };
  await expectTheme("Reading list");
  await start.press("Enter");
  await expectTheme("Local example");
  expect(external).toEqual([]);
  await page.locator("#mc-example-back").press("Enter");
  await expect(link).toBeFocused();
  await page.getByRole("button", { name: /2 Design of the queue/ }).click();
  await expect(page.getByRole("heading", { name: "Design of the queue" })).toBeVisible();
  await link.press("Enter");
  await expect(start).toBeVisible();
  await expect(example.frameLocator("iframe").getByText("Reading list")).toBeVisible();
  await start.press("Enter");
  await page.locator("#mc-example-back").press("Enter");
  await expect(link).toBeFocused();
  await expect(example).toHaveCount(0);
});

test("HTML review keeps a stale draft separate from the proposal and the new rendering", async ({ page, machine }) => {
  const repo = machine.gitRepo("comments-room");
  const folder = path.join(repo, "openspec", "changes", "page-comments");
  fs.mkdirSync(folder, { recursive: true });
  fs.writeFileSync(path.join(folder, "proposal.md"), "# Page comments\n\n## Prototype\n\n[View reader](reader.html)\n");
  fs.writeFileSync(path.join(folder, "reader.html"), '<link rel="stylesheet" href="theme.css"><h1>Reader</h1>');
  const sheet = path.join(folder, "theme.css");
  fs.writeFileSync(sheet, "h1{color:blue}");
  machine.run("project", "add", repo);
  const project = machine.projectId("comments-room");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + project);
  await title(page, "comments-room");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Page comments/ }).click();
  await page.getByRole("button", { name: "Comments of the document" }).click();
  const draft = page.getByLabel("New comment on this document");
  const link = page.locator("#mc-review-origin").getByRole("button", { name: "View reader" });
  await draft.fill("Question about the proposal");
  await link.press("Enter");
  await expect(draft).toHaveValue("");
  await draft.fill("Check the blue heading");
  const add = page.locator(".mc-comment-new button");
  await add.click();
  await expect(page.locator(".mc-comment-threads")).toContainText("Check the blue heading");
  await expect(draft).toHaveValue("");
  const log = path.join(repo, ".mission-control", "comments.jsonl");
  const saved = fs.readFileSync(log, "utf8");
  expect(saved).toContain("theme.css");
  fs.writeFileSync(sheet, "h1{color:red}");
  await draft.fill("On the older preview");
  await add.click();
  await expect(page.locator(".mc-comment-error")).toContainText("changed");
  await expect(draft).toHaveValue("On the older preview");
  expect(fs.readFileSync(log, "utf8")).toBe(saved);
  await page.locator("#mc-example-back").press("Enter");
  await expect(draft).toHaveValue("Question about the proposal");
  await link.press("Enter");
  await expect(draft).toHaveValue("On the older preview");
  await page.reload();
  await title(page, "comments-room");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Page comments/ }).click();
  await link.press("Enter");
  await page.getByRole("button", { name: "Comments of the document" }).click();
  await expect(draft).toHaveValue("");
  await expect(page.locator(".mc-comment-threads")).toContainText("Other revision");
});

test("HTML review uses the sample decision only inside the interactive example", async ({ page, machine }) => {
  const repo = machine.gitRepo("sample-review");
  const folder = path.join(repo, "openspec", "changes", "sample-review");
  fs.mkdirSync(folder, { recursive: true });
  fs.writeFileSync(path.join(folder, "proposal.md"), "# Sample review\n\n## Walkthrough\n\n[Try example](index.html)\n");
  fs.copyFileSync(path.join(__dirname, "fixtures", "review-example.html"), path.join(folder, "index.html"));
  machine.run("project", "add", repo);
  const project = machine.projectId("sample-review");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + project);
  await title(page, "sample-review");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Sample review/ }).click();
  const link = page.locator("#mc-review-origin").getByRole("button", { name: "Try example", exact: true });
  await link.press("Enter");
  const example = page.locator("#mc-review-example");
  await expect(example).toContainText("no static content");
  await expect(example.locator("iframe")).toHaveCount(0);
  await example.getByRole("button", { name: "Start interactive preview" }).press("Enter");
  await expect(example).toContainText("Interactive example.");
  const frame = example.frameLocator("iframe");
  await frame.getByRole("button", { name: /ADR-08/ }).first().click();
  await frame.getByRole("button", { name: "Compare revisions" }).click();
  await frame.getByRole("button", { name: "Approve", exact: true }).click();
  await expect(frame.getByText("Undo sample response")).toBeVisible();
  await example.getByRole("button", { name: "Reset" }).click();
  await expect(frame.getByText("Review requests")).toBeVisible();
  await expect(frame.getByText("Undo sample response")).toHaveCount(0);
  await expect(example).toContainText("Interactive example.");
  await example.getByRole("button", { name: "Close", exact: true }).press("Enter");
  await expect(example).toContainText("Static preview.");
  await expect(example.locator("iframe")).toHaveCount(0);
  await example.getByRole("button", { name: "Back to document" }).press("Enter");
  await expect(link).toBeFocused();
  expect(fs.existsSync(path.join(repo, ".mission-control", "comments.jsonl"))).toBe(false);
  await link.press("Enter");
  await example.getByRole("button", { name: "Start interactive preview" }).press("Enter");
  await expect(example).toContainText("Interactive example.");
  fs.unlinkSync(path.join(folder, "index.html"));
  await expect(page.locator(".mc-review-file-notice")).toContainText("no longer available");
  await expect(page.locator("#mc-example-frame")).toHaveCount(0);
  await expect(page.locator("#mc-review-origin")).toContainText("Try example");
});

test("Data Dictionary lists an OWL class of a knowledge bundle with a Class badge", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("dict-bundle");
  fs.mkdirSync(path.join(repo, "kb", "x"), { recursive: true });
  fs.writeFileSync(path.join(repo, "kb", "x", "index.md"), "---\nokf_version: \"0.1\"\n---\n# X\n");
  fs.writeFileSync(
    path.join(repo, "kb", "x", "terms.ttl"),
    [
      "@prefix owl: <http://www.w3.org/2002/07/owl#> .",
      "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .",
      "<https://example.org/Loan> a owl:Class ;",
      "  rdfs:label \"Loan\" .",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("dict-bundle");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "dict-bundle");

  await page.keyboard.press("5");
  const row = page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Loan" });
  await expect(row).toBeVisible();
  await expect(row.locator(".mc-kind-badge")).toHaveText("Class");
});

test("Live RDF Data Dictionary loads local Turtle, audits OpenSpec prose, and persists new concepts to disk", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("dict-live");
  const dictDir = path.join(repo, ".mission-control", "dictionary");
  fs.mkdirSync(dictDir, { recursive: true });
  fs.writeFileSync(
    path.join(dictDir, "local.ttl"),
    [
      "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .",
      "@prefix owl: <http://www.w3.org/2002/07/owl#> .",
      "@prefix local: <https://mission-control.local/dict/> .",
      "local:pan a skos:Concept ;",
      "  skos:prefLabel \"Primary Account Number\" ;",
      "  skos:definition \"Cardholder primary account number.\" .",
      "local:cc-old a skos:Concept ;",
      "  skos:prefLabel \"CC#\" ;",
      "  owl:deprecated true ;",
      "  skos:related local:pan .",
      "",
    ].join("\n"),
  );
  const chgDir = path.join(repo, "openspec", "changes", "mask-pan");
  fs.mkdirSync(chgDir, { recursive: true });
  fs.writeFileSync(
    path.join(chgDir, "proposal.md"),
    "# Mask PAN\n\nNever log raw CC# values.\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("dict-live");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "dict-live");

  await page.keyboard.press("5");
  await expect(page.getByText("Live RDF", { exact: true })).toBeVisible();
  await expect(page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Primary Account Number" })).toBeVisible();
  // Live Prose Term Audit flags CC# from openspec/changes/mask-pan/proposal.md.
  await expect(page.locator(".mc-dock-inspector")).toContainText("CC#");
  await expect(page.locator(".mc-dock-inspector")).toContainText("openspec/changes/mask-pan/proposal.md");

  // Author a new local concept and verify it persists to .mission-control/dictionary/local.ttl across reload.
  await page.getByRole("textbox", { name: "New concept label" }).fill("Settlement Ledger");
  await page.getByRole("textbox", { name: "New concept definition" }).fill("Immutable ledger tracking merchant payouts.");
  await page.getByRole("button", { name: "+ Add local concept" }).click();
  await expect(page.getByRole("heading", { name: "Settlement Ledger" })).toBeVisible();

  await page.reload();
  await connected(page);
  await title(page, "dict-live");
  await showPerspective(page, "Knowledge");
  await expect(page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Settlement Ledger" })).toBeVisible();
  const savedTtl = fs.readFileSync(path.join(dictDir, "local.ttl"), "utf8");
  expect(savedTtl).toContain("Settlement Ledger");
});

test("Live scorecards, Rego gates, and persistent workflow.toml work end to end", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("sdlc-live");
  const chgDir = path.join(repo, "openspec", "changes", "add-payments-gate");
  fs.mkdirSync(chgDir, { recursive: true });
  fs.writeFileSync(
    path.join(chgDir, "proposal.md"),
    "# Add Payments Gate\n\nEnforce strict verification gates.\n\nIncludes full context.\n",
  );
  fs.writeFileSync(
    path.join(chgDir, "design.md"),
    "# Design\n\nEvaluated by Rego v1 policy engine.\n\nIncludes architecture details.\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("sdlc-live");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "sdlc-live");

  // Status bar no longer renders a Mockup chip.
  await expect(page.getByRole("contentinfo").getByText("Mockup", { exact: true })).toHaveCount(0);

  // The board and the gate inspector use the same evaluation.
  await page.locator(".mc-zen-card", {hasText:"Add Payments Gate"}).click();
  await expect(page.getByText("Rego Gates Passed")).toBeVisible();
  await page.keyboard.press("Escape");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Add Payments Gate/ }).click();
  await expect(page.getByText("Scorecard & Rego Gates")).toBeVisible();

  // Changing workflow preset in Settings persists .mission-control/workflow.toml.
  await page.getByRole("button", { name: "Open Settings" }).click();
  await page.getByRole("button", { name: /Regulated \/ PCI BPMN 2\.0/ }).click();
  const wfPath = path.join(repo, ".mission-control", "workflow.toml");
  await expect.poll(() => fs.existsSync(wfPath)).toBe(true);
  const wfText = fs.readFileSync(wfPath, "utf8");
  expect(wfText).toContain("regulated-bpmn-v1");
});

test("clicking Reconnecting opens floating 8-digit access code dialog and reconnects via mission-control token", async ({ page, machine }) => {
  const link = machine.link("reconnect-demo");
  const projId = machine.projectId("reconnect-demo");
  const port = new URL(link).port;
  await open(page, link, `#/projects/${projId}`);
  await title(page, "reconnect-demo");

  // Stop the server so the status bar enters Reconnecting….
  machine.run("stop");
  const reconnectTrigger = page.getByRole("status").getByRole("button", { name: "Reconnecting…" });
  await expect(reconnectTrigger).toBeVisible();

  // Clicking Reconnecting… opens the floating 8-digit access code dialog.
  await reconnectTrigger.click();
  const dialog = page.getByRole("dialog", { name: "Reconnect to Mission Control" });
  await expect(dialog).toBeVisible();
  await expect(dialog.getByText("mission-control token --instance review-42")).toBeVisible();

  // Restart the server on the same port; the dialog remains open even as the session expires.
  machine.run("web", "--no-open", "--port", port);
  await expect(dialog).toBeVisible();

  // Submitting an invalid 8-digit code shows an inline error without closing the dialog.
  const firstDigit = dialog.getByRole("textbox", { name: "Access code digit 1 of 8" });
  await firstDigit.fill("0000-0000");
  await dialog.getByRole("button", { name: "Reconnect", exact: true }).click();
  await expect(dialog.getByText("The access code or token is invalid or expired.")).toBeVisible();

  // Issue a real 8-digit access code via `mission-control token --no-copy` and paste it in.
  const code = machine.run("token", "--no-copy");
  expect(code).toMatch(/^\d{4}-\d{4}$/);
  await firstDigit.fill(code);
  await expect(dialog.getByRole("textbox", { name: "Access code digit 8 of 8" })).toHaveValue(code.slice(-1));
  await dialog.getByRole("button", { name: "Reconnect", exact: true }).click();

  // The browser redeems the code, preserves the project route, and returns to Connected.
  await connected(page);
  await title(page, "reconnect-demo");
  await expect(page.getByRole("dialog", { name: "Reconnect to Mission Control" })).toHaveCount(0);

  // Reloading after clearing cookies/storage lands on the 403 no-session page, which also supports 8-digit code recovery.
  await page.context().clearCookies();
  await page.evaluate(() => localStorage.clear());
  await page.reload();
  await expect(page.getByText("This browser has no session, or the link is too old.")).toBeVisible();
  const recoveryCode = machine.run("token", "--no-copy");
  await page.getByRole("textbox", { name: "Access code digit 1 of 8" }).fill(recoveryCode);
  await page.getByRole("button", { name: "Reconnect", exact: true }).click();
  await connected(page);
  await title(page, "reconnect-demo");
});

test("Review reading packet keeps docs visible with many active changes and shows meaningful titles", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("many-changes");
  const slugs = [
    "add-extension-packages",
    "compile-document-tree",
    "bounded-model-access",
    "review-orders-scale",
    "update-openspec-versions",
  ];
  for (const slug of slugs) {
    const dir = path.join(repo, "openspec", "changes", slug);
    fs.mkdirSync(path.join(dir, "specs", "extensions", slug), { recursive: true });
    // Generic `# Proposal` / `# Spec Delta` / `# Tasks` headings like real OpenSpec repos.
    fs.writeFileSync(path.join(dir, "proposal.md"), `# Proposal\n\n## Why\nScoped work for ${slug}.\n`);
    fs.writeFileSync(
      path.join(dir, "specs", "extensions", slug, "spec.md"),
      `# Spec Delta\n\n## ADDED Requirements\n\n### Requirement: Handle ${slug}\nThe system SHALL support ${slug}.\n`,
    );
    fs.writeFileSync(path.join(dir, "tasks.md"), `# Tasks\n\n- [x] 1.1 First task\n- [ ] 1.2 Second task\n`);
  }
  machine.run("project", "add", repo);
  const projId = machine.projectId("many-changes");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "many-changes");

  // Open Review perspective landing page and enter the reading packet.
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Review Orders Scale/ }).click();
  const outline = page.getByRole("complementary", { name: "Reading Packet" });
  await expect(outline).toBeVisible();

  // Active change switcher shows humanized title, with the slug in its tooltip, NOT generic "Proposal".
  const trigger = outline.getByRole("button", { name: /Switch active change: Review Orders Scale \(1 of 5\)/ });
  await expect(trigger).toBeVisible();
  await expect(trigger).toContainText("Review Orders Scale");
  await expect(trigger).toHaveAttribute("title", /review-orders-scale/);

  // Reading packet docs are immediately visible in canonical order with meaningful context.
  const docItems = outline.locator(".mc-out-item");
  await expect(docItems).toHaveCount(3);
  await expect(docItems.nth(0)).toContainText("Proposal");
  await expect(docItems.nth(0)).toContainText("Scoped work for review-orders-scale.");
  await expect(docItems.nth(1)).toContainText("Extensions / Review Orders Scale");
  await expect(docItems.nth(1)).toContainText("1 req · extensions/review-orders-scale");
  await expect(docItems.nth(2)).toContainText("Tasks");
  await expect(docItems.nth(2)).toContainText("1/2 tasks done");

  // Expanding the Change Picker lets the user filter and switch changes, then collapses back to the packet.
  await trigger.click();
  const filter = outline.getByRole("textbox", { name: "Filter active changes" });
  await expect(filter).toBeVisible();
  await filter.fill("compile");
  const compileOpt = outline.locator(".mc-change-opt", { hasText: "Compile Document Tree" });
  await expect(compileOpt).toBeVisible();
  await compileOpt.click();
  await expect(outline.getByRole("button", { name: /Switch active change: Compile Document Tree \(3 of 5\)/ })).toBeVisible();
  await expect(outline.getByRole("textbox", { name: "Filter active changes" })).toHaveCount(0);
  await expect(docItems.nth(0)).toContainText("Scoped work for compile-document-tree.");

  // Proposal renders structured section cards in Structured mode (never raw Markdown source),
  // formatted prose in Preview mode, and raw line-numbered Markdown only in Source mode.
  const canvas = page.locator(".mc-review-canvas");
  await expect(canvas.locator(".mc-struct-section", { hasText: "Why" })).toBeVisible();
  await expect(canvas.getByRole("button", { name: "Copy Markdown snippet" })).toHaveCount(0);
  await page.getByRole("button", { name: "Preview", exact: true }).click();
  await expect(canvas.locator(".mc-md-preview")).toBeVisible();
  await expect(canvas.getByRole("button", { name: "Copy Markdown snippet" })).toHaveCount(0);
  await page.getByRole("button", { name: "Source", exact: true }).click();
  await expect(canvas.getByRole("button", { name: "Copy Markdown snippet" })).toBeVisible();
});

test("Word wrap toggle updates code viewers and Workflow Studio CodeMirror and persists across reload", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("wrap-demo");
  const chgDir = path.join(repo, "openspec", "changes", "long-line-proposal");
  fs.mkdirSync(chgDir, { recursive: true });
  const longLine = "See https://example.invalid/" + "very-long-segment/".repeat(16) + "proposal.md for full details.";
  fs.writeFileSync(path.join(chgDir, "proposal.md"), `# Long Line Proposal\n\n${longLine}\n`);
  machine.run("project", "add", repo);
  const projId = machine.projectId("wrap-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "wrap-demo");

  // Open Review -> Source code viewer; default word wrap is off.
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Long Line Proposal/ }).click();
  await page.getByRole("button", { name: "Source", exact: true }).click();
  const root = page.locator(".mc-shell-root");
  const viewer = page.locator(".mc-review-canvas .mc-code-viewer");
  await expect(root).toHaveAttribute("data-word-wrap", "off");
  await expect(viewer).toHaveAttribute("data-word-wrap", "off");
  const enableWrap = viewer.getByRole("button", { name: "Enable word wrap" });
  await expect(enableWrap).toHaveAttribute("aria-pressed", "false");
  await expect(viewer.locator(".moonbit-code").first()).toHaveCSS("white-space", "pre");

  // Toggle word wrap on from the code viewer header bar.
  await enableWrap.click();
  await expect(root).toHaveAttribute("data-word-wrap", "on");
  await expect(viewer).toHaveAttribute("data-word-wrap", "on");
  await expect(viewer.getByRole("button", { name: "Disable word wrap" })).toHaveAttribute("aria-pressed", "true");
  await expect(viewer.locator(".moonbit-code").first()).toHaveCSS("white-space", "pre-wrap");

  // Open Settings -> Workflow Studio and verify CodeMirror reflects lineWrapping=true.
  await page.getByRole("button", { name: "Open Settings" }).click();
  const settingsNav = page.getByRole("navigation", { name: "Settings sections" });
  await settingsNav.getByRole("button", { name: /Workflow Studio/ }).click();
  const studioHost = page.locator("#mc-studio-editor-host");
  const studioCm = page.locator("#mc-studio-editor-host .CodeMirror");
  await expect(studioHost).toHaveAttribute("data-word-wrap", "on");
  await expect(studioCm).toHaveClass(/CodeMirror-wrap/);

  // Toggle word wrap off from the Workflow Studio editor bar and verify CodeMirror drops CodeMirror-wrap.
  await page.getByRole("button", { name: "Disable word wrap" }).click();
  await expect(root).toHaveAttribute("data-word-wrap", "off");
  await expect(studioHost).toHaveAttribute("data-word-wrap", "off");
  await expect(studioCm).not.toHaveClass(/CodeMirror-wrap/);

  // Turn word wrap back on from Settings -> Appearance & Layout, reload, and verify persistence.
  await settingsNav.getByRole("button", { name: /Appearance & Layout/ }).click();
  await page.getByRole("button", { name: "Wrap", exact: true }).click();
  await expect(root).toHaveAttribute("data-word-wrap", "on");

  await page.reload();
  await connected(page);
  await title(page, "wrap-demo");
  await expect(root).toHaveAttribute("data-word-wrap", "on");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Long Line Proposal/ }).click();
  await page.getByRole("button", { name: "Source", exact: true }).click();
  await expect(viewer).toHaveAttribute("data-word-wrap", "on");
  await expect(viewer.getByRole("button", { name: "Disable word wrap" })).toHaveAttribute("aria-pressed", "true");
  await expect(viewer.locator(".moonbit-code").first()).toHaveCSS("white-space", "pre-wrap");
});

test("Spec structured view includes Purpose and renders fenced diagrams in Structured and Preview modes", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("spec-diagrams");
  const mainSpecDir = path.join(repo, "openspec", "specs", "payments");
  fs.mkdirSync(mainSpecDir, { recursive: true });
  fs.writeFileSync(
    path.join(mainSpecDir, "spec.md"),
    [
      "# Payments Specification",
      "",
      "## Purpose",
      "",
      "Guarantee deterministic settlement and auditability for every payment intent.",
      "",
      "```mermaid",
      "flowchart LR",
      "  Intent[Payment Intent] --> Ledger[Settlement Ledger]",
      "```",
      "",
      "## Requirements",
      "",
      "### Requirement: Validate amount",
      "The system SHALL reject negative payment amounts.",
      "",
      "#### Scenario: Negative amount",
      "- **WHEN** a payment intent carries a negative amount",
      "- **THEN** the system rejects it before authorization",
      "",
    ].join("\n"),
  );
  // The specification filter appears at six documents.
  for (let i = 1; i <= 5; i++) {
    const folder = path.join(repo, "openspec", "specs", "report-" + i);
    fs.mkdirSync(folder, { recursive: true });
    fs.writeFileSync(path.join(folder, "spec.md"), "# Report " + i + "\n\n## Purpose\n\nDescribe the report.\n");
  }
  const chgDir = path.join(repo, "openspec", "changes", "add-settlement-flow");
  fs.mkdirSync(chgDir, { recursive: true });
  fs.writeFileSync(
    path.join(chgDir, "proposal.md"),
    "# Add Settlement Flow\n\n## Why\nAdd visual settlement workflows.\n",
  );
  fs.writeFileSync(
    path.join(chgDir, "design.md"),
    [
      "# Design",
      "",
      "## Sequence Flow",
      "",
      "```mermaid",
      "sequenceDiagram",
      "  Client->>Gateway: Authorize",
      "  Gateway-->>Client: Approved",
      "```",
      "",
      "## State Machine",
      "",
      "```plantuml",
      "@startuml",
      "[*] --> Pending",
      "Pending --> Settled",
      "@enduml",
      "```",
      "",
      "## Invalid Fallback",
      "",
      "```mermaid",
      "not a valid diagram syntax",
      "```",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("spec-diagrams");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "spec-diagrams");

  // Open Review -> Active Change Design doc first; verify Mermaid + PlantUML render as images in Structured and Preview.
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Add Settlement Flow/ }).click();
  const outline = page.getByRole("complementary", { name: "Reading Packet" });
  await outline.locator(".mc-out-item", { hasText: "Design" }).click();
  const canvas = page.locator(".mc-review-canvas");

  const assertLoadedDiagrams = async () => {
    const mermaidImg = canvas.locator('.mc-diagram-card[data-diagram-kind="mermaid"] img.mc-diagram-img').first();
    await expect(mermaidImg).toBeVisible();
    await expect.poll(async () => mermaidImg.evaluate((el) => el.complete && el.naturalWidth > 0)).toBe(true);
    const pumlImg = canvas.locator('.mc-diagram-card[data-diagram-kind="plantuml"] img.mc-diagram-img').first();
    await expect(pumlImg).toBeVisible();
    await expect.poll(async () => pumlImg.evaluate((el) => el.complete && el.naturalWidth > 0)).toBe(true);
    await expect(canvas.locator(".mc-diagram-fallback-note")).toContainText("Mermaid diagram preview unavailable");
  };

  await assertLoadedDiagrams();
  // Verify diagram zoom controls: default Fit, fit-relative +/- stepping, slider, 100%, and reset to Fit.
  const firstCard = canvas.locator('.mc-diagram-card[data-diagram-kind="mermaid"]').first();
  const firstImg = firstCard.locator("img.mc-diagram-img");
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "Fit");
  await expect(firstCard.getByRole("button", { name: "Fit diagram to panel" })).toHaveAttribute("aria-pressed", "true");
  const fitWidth = await firstImg.evaluate((el) => el.getBoundingClientRect().width);
  await firstCard.getByRole("button", { name: "Zoom out diagram" }).click();
  await expect(firstCard).not.toHaveAttribute("data-diagram-zoom", "Fit");
  const zoomedOutWidth = await firstImg.evaluate((el) => el.getBoundingClientRect().width);
  expect(zoomedOutWidth).toBeLessThan(fitWidth);

  await firstCard.getByRole("button", { name: "Fit diagram to panel" }).click();
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "Fit");
  await firstCard.getByRole("button", { name: "Zoom in diagram" }).click();
  await expect(firstCard).not.toHaveAttribute("data-diagram-zoom", "Fit");
  const zoomedInWidth = await firstImg.evaluate((el) => el.getBoundingClientRect().width);
  expect(zoomedInWidth).toBeGreaterThan(fitWidth);

  const slider = firstCard.getByRole("slider", { name: "Diagram zoom level" });
  await slider.fill("175");
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "175%");
  await firstCard.getByRole("button", { name: "Zoom out diagram" }).click();
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "150%");
  await firstCard.getByRole("button", { name: "Reset diagram zoom to 100%" }).click();
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "100%");
  await firstCard.getByRole("button", { name: "Fit diagram to panel" }).click();
  await expect(firstCard).toHaveAttribute("data-diagram-zoom", "Fit");

  // Clicking the diagram opens the large lightbox overlay with zoom, fullscreen, new-tab, and Escape close.
  await firstCard.locator(".mc-diagram-img-trigger").click();
  const overlay = page.getByRole("dialog", { name: "Diagram viewer" });
  await expect(overlay).toBeVisible();
  const overlayImg = overlay.locator("img.mc-diagram-img");
  await expect.poll(async () => overlayImg.evaluate((el) => el.complete && el.naturalWidth > 0)).toBe(true);
  await expect(overlay.getByRole("button", { name: "Toggle fullscreen diagram" })).toBeVisible();
  await overlay.getByRole("slider", { name: "Diagram zoom level" }).fill("300");
  await expect(overlay).toHaveAttribute("data-diagram-zoom", "300%");

  // Spatial navigation when zoomed in: keyboard arrows + Home/End and mouse drag pan the viewport.
  const overlayCanvas = overlay.locator("#mc-diagram-overlay-canvas");
  await expect.poll(async () => overlayCanvas.evaluate((el) => el.scrollWidth > el.clientWidth || el.scrollHeight > el.clientHeight)).toBe(true);
  await overlayCanvas.focus();
  await page.keyboard.press("ArrowRight");
  await page.keyboard.press("ArrowDown");
  const afterArrows = await overlayCanvas.evaluate((el) => ({ left: el.scrollLeft, top: el.scrollTop }));
  expect(afterArrows.left + afterArrows.top).toBeGreaterThan(0);

  // Dragging with the mouse pans spatially in the opposite direction of pointer travel.
  const box = await overlayCanvas.boundingBox();
  const cx = box.x + box.width / 2;
  const cy = box.y + box.height / 2;
  await page.mouse.move(cx, cy);
  await page.mouse.down();
  await page.mouse.move(cx - 80, cy - 60, { steps: 6 });
  await page.mouse.up();
  const afterDrag = await overlayCanvas.evaluate((el) => ({ left: el.scrollLeft, top: el.scrollTop }));
  expect(afterDrag.left + afterDrag.top).toBeGreaterThan(afterArrows.left + afterArrows.top);

  // Home returns to origin (0, 0) and 0 resets zoom back to Fit via keyboard.
  await page.keyboard.press("Home");
  await expect.poll(async () => overlayCanvas.evaluate((el) => el.scrollLeft + el.scrollTop)).toBe(0);
  await page.keyboard.press("0");
  await expect(overlay).toHaveAttribute("data-diagram-zoom", "Fit");

  // Sending the diagram to its own browser tab opens a CSP-isolated blob: page rendering the SVG image.
  const [diagramTab] = await Promise.all([
    page.waitForEvent("popup"),
    overlay.getByRole("button", { name: "Open diagram in new tab" }).click(),
  ]);
  await diagramTab.waitForLoadState("domcontentloaded");
  expect(diagramTab.url()).toMatch(/^blob:/);
  const tabImg = diagramTab.locator("img");
  await expect(tabImg).toBeVisible();
  await expect.poll(async () => tabImg.evaluate((el) => el.complete && el.naturalWidth > 0)).toBe(true);
  await diagramTab.close();

  // Escape dismisses the diagram overlay.
  await page.keyboard.press("Escape");
  await expect(overlay).toHaveCount(0);

  // Expandable source viewer works inside rendered diagram cards.
  await canvas.locator(".mc-diagram-source-summary").first().click();
  await expect(canvas.locator(".mc-diagram-source .mc-code-viewer").first()).toBeVisible();

  // Preview mode also renders both diagrams as loaded SVG images.
  await page.getByRole("button", { name: "Preview", exact: true }).click();
  await assertLoadedDiagrams();

  // Source mode shows raw line-numbered Markdown without rendered diagram cards.
  await page.getByRole("button", { name: "Source", exact: true }).click();
  await expect(canvas.locator(".mc-diagram-card")).toHaveCount(0);

  // Switch back to Structured and inspect a current specification.
  // Remove the active change so Review opens the current specifications directly and verify Purpose + diagram + requirement cards.
  fs.rmSync(chgDir, { recursive: true, force: true });
  await page.reload();
  await connected(page);
  await title(page, "spec-diagrams");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Payments Specification/ }).first().click();
  await page.getByRole("button", { name: "Structured", exact: true }).click();
  const purposeCard = canvas.locator(".mc-struct-section", { hasText: "Purpose" });
  await expect(purposeCard).toBeVisible();
  await expect(purposeCard.locator(".mc-pill-brand", { hasText: "Purpose" })).toBeVisible();
  await expect(purposeCard).toContainText("Guarantee deterministic settlement and auditability for every payment intent.");
  const purposeImg = purposeCard.locator('.mc-diagram-card[data-diagram-kind="mermaid"] img.mc-diagram-img');
  await expect(purposeImg).toBeVisible();
  await expect.poll(async () => purposeImg.evaluate((el) => el.complete && el.naturalWidth > 0)).toBe(true);
  const reqCard = canvas.locator(".mc-spec-req", { hasText: "Validate amount" });
  await expect(reqCard).toBeVisible();
  await expect(reqCard.locator(".mc-spec-req-num")).toHaveText("R1");
  await expect(reqCard.locator(".mc-ears-modal")).toContainText("SHALL");

  await page.getByLabel("Filter current specifications").fill("no matching document");
  await page.getByRole("button",{name:"Reading",exact:true}).click();
  await expect(page.locator(".mc-reader .mc-diagram-img").first()).toBeVisible();
  for (const name of ["Previous document","Next document"]) {
    await expect(page.getByRole("button",{name})).toHaveAttribute("aria-disabled","true");
  }
  await page.keyboard.press("Escape");
  await page.getByLabel("Filter current specifications").fill("");

  // Plan -> Specifications exposes Cards, Grid, and Panels (1/2/3) with domain glyphs.
  await showPerspective(page, "Plan");
  await page.getByRole("button", { name: "Specifications", exact: true }).click();
  await expect(page.locator(".mc-spec-small-card").first()).toBeVisible();
  await page.locator('[aria-label="Specifications layout"]').getByRole("button", { name: "Grid", exact: true }).click();
  await expect(page.locator(".mc-specs-table")).toBeVisible();
  await page.locator('[aria-label="Specifications layout"]').getByRole("button", { name: "Panels", exact: true }).click();
  await expect(page.locator(".mc-spec-panel-card").first()).toBeVisible();
  await page.locator('[aria-label="Visible specification panel columns"]').getByRole("button", { name: "3 columns" }).click();
  await expect(page.locator(".mc-specs-panels.cols-3")).toBeVisible();
});

test("Diagnostics Monitor streams live server RPCs and client actions, filters errors, pauses/resumes, and redacts credentials", async ({ page, machine }) => {
  const link = machine.link("diag-demo");
  const projId = machine.projectId("diag-demo");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "diag-demo");

  // Issue a real 8-digit access code so auth diagnostics are recorded without leaking the secret.
  const issuedCode = machine.run("token", "--no-copy");
  expect(issuedCode).toMatch(/^\d{4}-\d{4}$/);
  const issuedDigits = issuedCode.replace("-", "");

  // Open Diagnostics Monitor from the status bar.
  const trigger = page.locator("#mc-diagnostics-trigger");
  await expect(trigger).toBeVisible();
  await trigger.click();
  const drawer = page.getByRole("region", { name: "Bottom panel" });
  await expect(drawer).toBeVisible();

  // Server snapshot RPC entries (e.g., list_projects) and auth event are visible.
  await expect(drawer.locator(".mc-diag-row", { hasText: "list_projects" }).first()).toBeVisible();
  await expect(drawer.locator(".mc-diag-row", { hasText: "code_issued" }).first()).toBeVisible();

  // Trigger a live client action (go to Delivery) and verify it appears.
  await stripItem(page, "Delivery").click();
  await expect(drawer.locator(".mc-diag-row", { hasText: "Go to Delivery" }).first()).toBeVisible();

  // Trigger a refused RPC error (Add project with non-existent path) and verify Errors filter & status badge.
  // The list column of Delivery has the runs, and the list column of Intents has the projects.
  await stripItem(page, "Intents").click();
  await page.getByRole("button", { name: "Add project…" }).click();
  const addDialog = page.getByRole("dialog", { name: "Add a project" });
  await addDialog.getByRole("textbox", { name: "Folder path" }).fill("/nonexistent/mc-diag-missing-folder");
  await addDialog.getByRole("button", { name: "Add project", exact: true }).click();
  await expect(addDialog.locator("#add-path-error")).toBeVisible();
  await addDialog.getByRole("button", { name: "Cancel" }).click();

  await expect(trigger.locator(".mc-diag-error-badge")).toBeVisible();
  await drawer.getByRole("button", { name: "Errors", exact: true }).click();
  await expect(drawer.locator(".mc-diag-row", { hasText: "add_project" }).first()).toBeVisible();
  await drawer.getByRole("button", { name: "All", exact: true }).click();
  await expect(drawer.locator(".mc-diag-row", { hasText: "list_projects" }).first()).toBeVisible();

  // Pause freezes visible rows while new actions still buffer underneath until Resume.
  await drawer.locator("#mc-diag-pause").click();
  await expect(drawer.getByText("Paused", { exact: true })).toBeVisible();
  const pausedCount = await drawer.locator(".mc-diag-row").count();
  await showPerspective(page, "Review");
  await expect(drawer.locator(".mc-diag-row")).toHaveCount(pausedCount);
  await drawer.locator("#mc-diag-pause").click();
  await expect(drawer.locator(".mc-diag-row", { hasText: "Switch to Review" }).first()).toBeVisible();

  // Confirm raw access code and view key never appear in diagnostic text.
  const viewKey = await page.evaluate(() => sessionStorage.getItem("mission-control-view-key") || "");
  const drawerText = await drawer.innerText();
  expect(drawerText).not.toContain(issuedCode);
  expect(drawerText).not.toContain(issuedDigits);
  if (viewKey) {
    expect(drawerText).not.toContain(viewKey);
  }

  // Escape closes the Diagnostics drawer, and Command Palette can toggle it back open.
  await page.keyboard.press("Escape");
  await expect(drawer).toHaveCount(0);
  await page.keyboard.press(process.platform === "darwin" ? "Meta+k" : "Control+k");
  const paletteDialog = page.getByRole("dialog", { name: "Command palette" });
  await paletteDialog.getByRole("combobox").fill("diagnostics");
  await page.keyboard.press("Enter");
  await expect(drawer).toBeVisible();

  // Maximize & restore Diagnostics drawer.
  await drawer.locator("#mc-diag-maximize").click();
  await expect(drawer).toHaveAttribute("data-maximized", "true");
  await drawer.locator("#mc-diag-maximize").click();
  await expect(drawer).toHaveAttribute("data-maximized", "false");

  // Activity Monitor tab lists the current running server with a clickable launch link.
  await drawer.locator("#mc-diag-tab-activity").click();
  await expect(drawer.locator(".mc-activity-row.current")).toBeVisible();
  await expect(drawer.locator(".mc-activity-addr-link").first()).toBeVisible();
  const processes = drawer.getByRole("region", { name: "Processes on this server" });
  await expect(processes.getByText("Elastic (1–2), 1 active")).toBeVisible();
  const worker = processes.getByRole("listitem").filter({ hasText: "Analysis worker" });
  await expect(worker).toContainText("Slot 0");
  await expect(worker.locator(".mc-process-pid")).toHaveText(/^PID [1-9][0-9]*$/);
  await expect(processes).not.toContainText("diag-demo");
  await expect(processes).not.toContainText(issuedDigits);
  const uptime = worker.getByText(/^Up /);
  const firstSample = await uptime.innerText();
  await expect(uptime).not.toHaveText(firstSample, { timeout: 10000 });
  // Exercise layout at maximum slot count without spawning 64 real children.
  // Keep the extra rows inside a single turn, clear of the next live sample.
  const servers = drawer.getByRole("region", { name: "Servers & clients" });
  const stressPane = (pane, row) => pane.evaluate((el, selector) => {
    const original = el.querySelector(selector);
    const siblings = Array.from({ length: 63 }, () => original.cloneNode(true));
    const start = el.scrollTop;
    try {
      original.after(...siblings);
      el.scrollTop = el.scrollHeight;
      const bounds = el.getBoundingClientRect();
      const last = siblings.at(-1).getBoundingClientRect();
      const peer = [...el.parentElement.children].find(node => node !== el);
      return {
        scrolled: el.scrollTop > 0 && last.bottom <= bounds.bottom + 1,
        peerScroll: peer.scrollTop,
        overflow: el.parentElement.scrollHeight - el.parentElement.clientHeight,
      };
    } finally {
      for (const sibling of siblings) sibling.remove();
      el.scrollTop = start;
    }
  }, row);
  await expect(servers).toBeInViewport();
  await expect(processes).toBeInViewport();
  const independent = { scrolled: true, peerScroll: 0, overflow: 0 };
  expect(await stressPane(processes, ".mc-process-row")).toEqual(independent);
  expect(await stressPane(servers, ".mc-activity-row")).toEqual(independent);
  await page.setViewportSize({ width: 390, height: 844 });
  const switcher = drawer.getByRole("group", { name: "Activity view" });
  await expect(servers).toBeVisible();
  await expect(processes).toBeHidden();
  expect(await stressPane(servers, ".mc-activity-row")).toEqual(independent);
  await switcher.getByRole("button", { name: "Processes" }).click();
  await expect(servers).toBeHidden();
  await expect(worker.locator(".mc-process-pid")).toBeVisible();
  expect(await stressPane(processes, ".mc-process-row")).toEqual(independent);
  expect(await processes.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
  await switcher.getByRole("button", { name: "Servers & clients" }).click();
  await expect(servers.locator(".mc-activity-row.current")).toBeVisible();
});

test("the Problems tab lists the problems of a workspace, and F8 and Shift+F8 go through them", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("problems-demo");
  // Include an OKF bundle so stray markdown outside bundles is checked alongside OpenSpec.
  fs.mkdirSync(path.join(repo, "kb"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "kb", "index.md"),
    '---\nokf_version: "0.3"\n---\n# Knowledge Base\n',
  );
  const changeDir = path.join(repo, "openspec", "changes", "add-status");
  const specPath = "openspec/changes/add-status/specs/status/spec.md";
  fs.mkdirSync(path.join(changeDir, "specs", "status"), { recursive: true });
  fs.writeFileSync(
    path.join(changeDir, "proposal.md"),
    "# Add status\n\n## Why\n\nShow the workflow state.\n\n## What Changes\n\n- Status.\n",
  );
  // The sentence on line 14 is not in EARS form: no dialect knows its subject.
  const sentence = "Status display SHALL show the value.";
  fs.writeFileSync(
    path.join(repo, ...specPath.split("/")),
    [
      "# Spec Delta",
      "",
      "## Purpose",
      "",
      "Show the status of a workflow.",
      "",
      "## ADDED Requirements",
      "",
      "### Requirement: Status",
      "WHEN a user opens a change, the server SHALL show the status of its workflow.",
      "",
      "The server SHALL show the status as text.",
      "",
      sentence,
      "",
      "#### Scenario: One",
      "- **WHEN** a user opens the change",
      "- **THEN** the server shows the status",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("problems-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "problems-demo");

  // The first count waits until Problems has a visible consumer.
  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toHaveAccessibleName("Problems");
  await expect(trigger).toHaveAttribute("aria-expanded", "false");
  const drawer = page.getByRole("region", { name: "Bottom panel" });
  await expect(drawer).toHaveCount(0);

  // The control opens the drawer on the `Problems` tab, with the group of the document.
  await trigger.click();
  await expect(trigger).toHaveAccessibleName(/^Problems: \d+ errors?, [1-9]\d* warnings?$/);
  await expect(drawer).toBeVisible();
  await expect(trigger).toHaveAttribute("aria-expanded", "true");
  // The middle of the control is an icon. The focus of the click does not go to the `svg` of
  // the icon.
  expect(await page.evaluate(() => document.activeElement.tagName.toLowerCase())).not.toBe("svg");
  await expect(drawer.getByRole("tab", { name: "Problems", exact: true })).toHaveAttribute("aria-selected", "true");
  const tree = drawer.getByRole("tree", { name: "Problems of the workspace" });
  await expect(tree.getByRole("treeitem", { name: new RegExp(`^${specPath}, \\d+ problems?$`) })).toBeVisible();
  const earsRow = tree.getByRole("treeitem", { name: /^Warning: .*\(openspec-requirement-not-ears, line 14\)$/ });
  await expect(earsRow).toBeVisible();
  await expect(earsRow).toContainText("Ln 14");
  await expect(earsRow.getByRole("img", { name: "Warning" })).toBeVisible();

  // The text filter keeps the one problem of the rule, and the counts of the toggles stay.
  const warnings = await drawer.getByRole("button", { name: /^Warnings/ }).innerText();
  const filter = drawer.getByRole("searchbox", { name: "Filter problems" });
  await filter.fill("openspec-requirement-not-ears");
  await expect(tree.getByRole("treeitem")).toHaveCount(2);
  expect(await drawer.getByRole("button", { name: /^Warnings/ }).innerText()).toBe(warnings);

  // `F8` works also in the text field: it selects the problem and opens its document in the
  // `Source` mode of Review, with line 14 in view. The drawer stays open.
  await expect(filter).toBeFocused();
  await page.keyboard.press("F8");
  await expect(earsRow).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toHaveAttribute("aria-selected", "true");
  const line = page.locator('#mc-source-view [data-line="13"]');
  await expect(line).toHaveText(sentence);
  await expect(line).toBeInViewport();
  await expect(drawer).toBeVisible();

  // With each problem in the list again, `F8` selects a different problem, and `Shift+F8`
  // selects the problem of the requirement again.
  await filter.fill("");
  await expect(tree.getByRole("treeitem", { name: /^Warning: .*\(stray-markdown\)$/ })).toBeVisible();
  const chosen = tree.locator('[role="treeitem"][aria-selected="true"]');
  await expect(chosen).toHaveCount(1);
  const first = await chosen.getAttribute("aria-label");
  await page.keyboard.press("F8");
  await expect(chosen).toHaveCount(1);
  await expect(chosen).not.toHaveAttribute("aria-label", first);
  await page.keyboard.press("Shift+F8");
  await expect(chosen).toHaveAttribute("aria-label", first);
  await expect(earsRow).toHaveAttribute("aria-selected", "true");

  // A click on the mark of a row goes to the row: the row takes the focus, so the keys of the
  // list work from it.
  await earsRow.getByRole("img", { name: "Warning" }).click();
  await expect(earsRow).toHaveAttribute("aria-selected", "true");
  await expect(earsRow).toBeFocused();

  // The keys of the list: the first header has the tab stop, `ArrowDown` goes to its first row,
  // and `ArrowLeft` on the header collapses the group.
  const header = tree.locator("#mc-problems-group-0");
  await header.focus();
  await page.keyboard.press("ArrowDown");
  await expect(tree.locator("#mc-problems-row-0-0")).toBeFocused();
  await page.keyboard.press("ArrowUp");
  await expect(header).toBeFocused();
  await page.keyboard.press("ArrowLeft");
  await expect(header).toHaveAttribute("aria-expanded", "false");
  await expect(header).toBeFocused();
  await expect(tree.locator("#mc-problems-row-0-0")).toHaveCount(0);

  // The state of the drawer stays after a reload of the page.
  await page.reload();
  await connected(page);
  await expect(drawer).toBeVisible();
  await expect(drawer.getByRole("tab", { name: "Problems", exact: true })).toHaveAttribute("aria-selected", "true");
  await expect(earsRow).toBeVisible();

  // The control closes the drawer when its tab is in view.
  await trigger.click();
  await expect(drawer).toHaveCount(0);
});

test("Rules and Problems open a governed stray file in read-only source", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("governed-stray");
  fs.mkdirSync(path.join(repo, "kb", "bundle"), { recursive: true });
  fs.writeFileSync(path.join(repo, "kb", "bundle", "index.md"), '---\nokf_version: "0.3"\n---\n# Knowledge\n');
  fs.writeFileSync(path.join(repo, "AGENTS.md"), "# Outside\n");
  fs.writeFileSync(path.join(repo, "kb", "README.md"), "# Governed notes\n");
  fs.writeFileSync(path.join(repo, "mission-control.toml"), '[kb.scope.stray-markdown]\ntargets = ["tree:kb"]\n');
  machine.run("project", "add", repo);
  const id = machine.projectId("governed-stray");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + id);
  await title(page, "governed-stray");
  await page.locator("#mc-problems-trigger").click();
  const tree = page.getByRole("tree", { name: "Problems of the workspace" });
  const row = tree.getByRole("treeitem", { name: /^Warning: .*\(stray-markdown\)$/ });
  await expect(row).toHaveCount(1);
  await expect(tree).not.toContainText("AGENTS.md");
  await row.press("Enter");
  const source = page.locator(".mc-workspace-source");
  await expect(source).toContainText("Governed notes");
  await source.getByRole("button", { name: "Close source" }).click();
  await row.locator("button.mc-problems-source-btn").click();
  await expect(page.locator("#mc-rules-detail-heading")).toHaveText("stray-markdown");
  await expect(page.locator("#mc-rules-panel-rule")).toContainText("tree:kb");
  await page.locator("#mc-rules-tab-findings").click();
  const finding = page.locator("button.mc-finding-open", { hasText: "kb/README.md" });
  await finding.press("Space");
  await expect(source).toContainText("Governed notes");
  await source.getByRole("button", { name: "Close source" }).click();
  await finding.click();
  await expect(source).toContainText("Read only");
});

test("the Problems tab opens Workflow and returns to Knowledge with its selection", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("problems-workflow-demo");
  // Pin `org-strict` (score floor 90, not overridable), try to lower it,
  // and add an invalid workflow pack so both Error (PackInvalid) and Warning
  // (OverrideRefused) appear in the Problems tab.
  fs.mkdirSync(path.join(repo, "policies"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "policies", "strict.yaml"),
    "workflow: org-strict\nextends: regulated-bpmn-v1\nscore-floor: { value: 90, overridable: false }\n",
  );
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    '[workflow]\npreset = "org-strict"\nuse = ["policies/strict.yaml"]\n',
  );
  fs.mkdirSync(path.join(repo, ".mission-control", "workflows"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, ".mission-control", "workflow.toml"),
    "min_scorecard = 60\n",
  );
  fs.writeFileSync(
    path.join(repo, ".mission-control", "workflows", "broken.yaml"),
    "workflow: broken\nextends: [\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("problems-workflow-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "problems-workflow-demo");

  // Status bar counts at least 1 error and 1 warning from the workflow problems.
  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toHaveAccessibleName("Problems");

  // Switch away from Plan to Knowledge so we prove activating a workflow
  // problem opens Processes and selects State Machine.
  const nav = page.getByRole("navigation", { name: "Main" });
  await nav.getByRole("button", { name: "Knowledge" }).click();
  await expect(page.getByRole("group", { name: "Plan view" })).toHaveCount(0);

  // Open the Problems tab and verify both workflow problems appear.
  await trigger.click();
  await expect(trigger).toHaveAccessibleName(/^Problems: [1-9]\d* errors?, [1-9]\d* warnings?$/);
  const drawer = page.getByRole("region", { name: "Bottom panel" });
  const tree = drawer.getByRole("tree", { name: "Problems of the workspace" });
  const packRow = tree.getByRole("treeitem", { name: /^Error: .*\(workflow-pack-invalid\)$/ });
  const overrideRow = tree.getByRole("treeitem", { name: /^Warning: .*\(workflow-override-refused\)$/ });
  await expect(packRow).toBeVisible();
  await expect(overrideRow).toBeVisible();

  // Clicking the workflow pack error opens Processes → Workflow with the
  // Workflow problems card visible, keeping the drawer open and row selected.
  await packRow.click();
  await expect(packRow).toHaveAttribute("aria-selected", "true");
  await expect(
    page.getByRole("group", { name: "Diagram" }).getByRole("button", { name: "State Machine" }),
  ).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByText(/Workflow problems: 2 problems/)).toBeVisible();
  await expect(stripItem(page, "Processes")).toHaveAttribute("aria-current", "page");
  await expect(packRow).toBeFocused();
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(stripItem(page, "Knowledge")).toHaveAttribute("aria-current", "page");
  await expect(packRow).toHaveAttribute("aria-selected", "true");
  await expect(packRow).toBeFocused();
  await expect(drawer).toBeVisible();
});

test("consumer OpenSpec-only workspaces emit no OKF noise and cold-cache problem clicks scroll to line", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("consumer-openspec-only");
  // Hidden agent directory and root/subdir markdown files must not emit stray-markdown.
  fs.mkdirSync(path.join(repo, ".claude"), { recursive: true });
  fs.writeFileSync(path.join(repo, ".claude", "notes.md"), "# Agent Notes\n");
  fs.mkdirSync(path.join(repo, "notes"), { recursive: true });
  fs.writeFileSync(path.join(repo, "notes", "design.md"), "# Design Notes\n");
  const specPath = "openspec/specs/events/spec.md";
  fs.mkdirSync(path.join(repo, "openspec", "specs", "events"), { recursive: true });
  const filler = Array.from({ length: 55 }, (_, i) => `Filler line ${i + 1} for scroll coverage.`);
  const sentence = "Event bus SHALL publish events.";
  fs.writeFileSync(
    path.join(repo, ...specPath.split("/")),
    [
      "# Events Specification",
      "",
      "## Purpose",
      "",
      ...filler,
      "",
      "## Requirements",
      "",
      "### Requirement: Publish",
      sentence,
      "",
      "#### Scenario: Basic",
      "- **WHEN** an event arrives",
      "- **THEN** it is published",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("consumer-openspec-only");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "consumer-openspec-only");

  // Switch away to Products before opening Problems to test cross-strip navigation on a cold text cache.
  const nav = page.getByRole("navigation", { name: "Main" });
  await nav.getByRole("button", { name: "Linked Data" }).click();

  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toHaveAccessibleName("Problems");
  await trigger.click();
  await expect(trigger).toHaveAccessibleName(/^Problems: 0 errors, 1 warning$/);

  const drawer = page.getByRole("region", { name: "Bottom panel" });
  const tree = drawer.getByRole("tree", { name: "Problems of the workspace" });
  await expect(tree.getByRole("treeitem", { name: /stray-markdown/ })).toHaveCount(0);
  await expect(tree.getByRole("treeitem", { name: /concept-missing-description/ })).toHaveCount(0);

  const earsRow = tree.getByRole("treeitem", { name: /^Warning: .*\(openspec-requirement-not-ears, line 64\)$/ });
  await expect(earsRow).toBeVisible();
  await earsRow.click();

  await expect(page.getByRole("tab", { name: "Switch to Review" })).toHaveAttribute("aria-selected", "true");
  const targetLine = page.locator('#mc-source-view [data-line="63"]');
  await expect(targetLine).toHaveText(sentence);
  await expect(targetLine).toBeInViewport();
});

test("configuration problems open the config code editor and F8 advances past them while Problems is open", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("problems-config-nav");
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    "[workspace]\nnot valid toml ===\n",
  );
  const specPath = "openspec/specs/status/spec.md";
  fs.mkdirSync(path.join(repo, "openspec", "specs", "status"), { recursive: true });
  const sentence = "Status indicator SHALL show value.";
  fs.writeFileSync(
    path.join(repo, ...specPath.split("/")),
    [
      "# Status",
      "",
      "## Requirements",
      "",
      "### Requirement: Show",
      sentence,
      "",
      "#### Scenario: Basic",
      "- **WHEN** checked",
      "- **THEN** shown",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("problems-config-nav");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "problems-config-nav");

  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toHaveAccessibleName("Problems");
  await trigger.click();
  await expect(trigger).toHaveAccessibleName(/^Problems: [1-9]\d* errors?, [1-9]\d* warnings?$/);

  const drawer = page.getByRole("region", { name: "Bottom panel" });
  const tree = drawer.getByRole("tree", { name: "Problems of the workspace" });
  const cfgRow = tree.getByRole("treeitem", { name: /^Error: / }).first();
  await expect(cfgRow).toBeVisible();
  await cfgRow.click();

  // Config editor surface opens with CodeMirror showing mission-control.toml.
  await expect(page.locator(".CodeMirror").first()).toBeVisible();
  await expect(page.locator(".CodeMirror").first()).toContainText("not valid toml ===");

  // F8 advances past the configuration problem while Problems is open.
  await page.keyboard.press("F8");
  await expect(tree.getByRole("treeitem", { name: /workflow-not-usable/ })).toHaveAttribute("aria-selected", "true");
  // Next F8 advances to the OpenSpec warning in Review -> Source.
  await page.keyboard.press("F8");
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toHaveAttribute("aria-selected", "true");
  await expect(page.locator('#mc-source-view [data-line="5"]')).toHaveText(sentence);
});

test("rule-plan policy problems select the matching policy in Rules and product problems open Products", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("problems-rules-products-nav");
  fs.mkdirSync(path.join(repo, "kb"), { recursive: true });
  fs.mkdirSync(path.join(repo, "rules"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    '[kb]\nuse = ["product", "./rules/broken.yaml"]\n',
  );
  fs.writeFileSync(
    path.join(repo, "rules", "broken.yaml"),
    "pack: broken\nrules: [\n",
  );
  fs.writeFileSync(
    path.join(repo, "kb", "index.md"),
    '---\nokf_version: "0.3"\ntitle: Billing\n---\n* [Billing](/product.md) - Billing product\n',
  );
  fs.writeFileSync(
    path.join(repo, "kb", "product.md"),
    "---\ntype: Product\ntitle: Billing\ndescription: Billing product\n---\n# Billing\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("problems-rules-products-nav");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "problems-rules-products-nav");

  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toHaveAccessibleName("Problems");
  await trigger.click();
  await expect(trigger).toHaveAccessibleName(/^Problems: [1-9]\d* errors?, \d+ warnings?$/);

  const drawer = page.getByRole("region", { name: "Bottom panel" });
  const tree = drawer.getByRole("tree", { name: "Problems of the workspace" });

  await page.setViewportSize({ width: 1200, height: 700 });
  // 1. Clicking the rule-pack problem opens Knowledge -> Rules and selects the broken policy.
  const packRow = tree.getByRole("treeitem", { name: /rule-pack-invalid/ });
  await expect(packRow).toBeVisible();
  await packRow.click();
  await expect(
    page.getByRole("listbox", { name: "Policies" }).getByRole("option", { name: /broken\.yaml/ }),
  ).toHaveAttribute("aria-selected", "true");

  // 2. Clicking the no-line product problem opens Products with Billing selected.
  const prodRow = tree.getByRole("treeitem", { name: /product-missing-charter/ });
  await expect(prodRow).toBeVisible();
  await prodRow.click();
  await expect(page.getByRole("heading", { name: "Billing" })).toBeVisible();
});

test("Git workspace lifecycle dialogs, primary sidebar hover popover, and quick-action overlay work end to end", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("lifecycle-demo");
  const trackedFile = path.join(repo, "README.md");
  fs.writeFileSync(trackedFile, "# Lifecycle Demo\n");
  machine.git(repo, "add", "README.md");
  machine.git(repo, "commit", "-m", "Add README");
  machine.run("project", "add", repo);
  const projId = machine.projectId("lifecycle-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "lifecycle-demo");

  // Hover over the Git project card -> floating detail popover appears to the right of sidebar + quick actions reveal.
  const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
  const projWrap = sidebar.locator('.mc-card-wrap[data-hover-kind="project"]').first();
  await projWrap.hover();
  const popover = page.locator("#mc-sidebar-hover-popover");
  await expect(popover).toBeVisible();
  await expect(popover).toContainText(repo);
  const asideBox = await sidebar.boundingBox();
  const popBox = await popover.boundingBox();
  expect(popBox.x).toBeGreaterThanOrEqual(asideBox.x + asideBox.width - 2);

  // Create a linked peer worktree from the hover overlay "+" button.
  const worktreePath = path.join(path.dirname(repo), "lifecycle-demo-ui");
  const createBtn = projWrap.getByRole("button", { name: "Create worktree workspace…" });
  await expect(createBtn).toBeVisible();
  await createBtn.click();

  const dialog = page.getByRole("dialog", { name: "Create worktree workspace" });
  await expect(dialog).toBeVisible();
  await dialog.getByRole("textbox", { name: "Worktree folder path" }).fill(worktreePath);
  await dialog.getByRole("textbox", { name: "Branch name" }).fill("feat/ui-worktree");
  await dialog.getByRole("button", { name: "Create worktree", exact: true }).click();
  await expect(dialog).toHaveCount(0);

  // New peer worktree appears in sidebar and becomes active.
  const peerWrap = sidebar.locator('.mc-card-wrap[data-hover-kind="workspace"]', { hasText: "feat/ui-worktree" });
  await expect(peerWrap).toBeVisible();
  await expect(page.locator(".mc-ws-pill").first()).toContainText("feat/ui-worktree");

  // Default workspace card does NOT expose Delete workspace…
  const defaultWrap = sidebar.locator('.mc-card-wrap[data-hover-kind="workspace"]').filter({ hasNotText: "feat/ui-worktree" }).first();
  await defaultWrap.hover();
  await expect(defaultWrap.getByRole("button", { name: "Delete workspace…" })).toHaveCount(0);

  // Hover peer worktree -> detail popover shows Worktree & path, and Rename updates the branch.
  await peerWrap.hover();
  await expect(popover).toBeVisible();
  await expect(popover).toContainText(worktreePath);
  await peerWrap.getByRole("button", { name: "Rename workspace branch…" }).click();
  const renameDialog = page.getByRole("dialog", { name: "Rename workspace branch" });
  await expect(renameDialog).toBeVisible();
  await renameDialog.getByRole("textbox", { name: "New branch name" }).fill("feat/ui-renamed");
  await renameDialog.getByRole("button", { name: "Rename branch", exact: true }).click();
  await expect(renameDialog).toHaveCount(0);
  await expect(page.locator(".mc-ws-pill").first()).toContainText("feat/ui-renamed");

  // Dirty the peer worktree, open Reset workspace… via Command Palette -> non-hard refused -> hard reset succeeds.
  const peerReadme = path.join(worktreePath, "README.md");
  fs.writeFileSync(peerReadme, "# Dirty local edit\n");
  await page.keyboard.press(process.platform === "darwin" ? "Meta+k" : "Control+k");
  const pal = page.getByRole("dialog", { name: "Command palette" });
  await pal.getByRole("combobox").fill("reset workspace");
  await page.keyboard.press("Enter");
  const resetDialog = page.getByRole("dialog", { name: "Reset workspace" });
  await expect(resetDialog).toBeVisible();
  await resetDialog.getByRole("button", { name: "Reset workspace", exact: true }).click();
  await expect(resetDialog.locator("#ws-lifecycle-error")).toBeVisible();
  await resetDialog.getByRole("checkbox", { name: /Hard reset/ }).check();
  await resetDialog.getByRole("button", { name: "Hard reset workspace", exact: true }).click();
  await expect(resetDialog).toHaveCount(0);
  expect(fs.readFileSync(peerReadme, "utf8")).toBe("# Lifecycle Demo\n");

  // The active default cannot be deleted. Return to the primary checkout first.
  await expect(peerWrap.getByRole("button", { name: "Delete workspace…" })).toHaveCount(0);
  await row(page, /\bmain\b/).click();
  const renamedWrap = sidebar.locator('.mc-card-wrap[data-hover-kind="workspace"]', { hasText: "feat/ui-renamed" });
  await renamedWrap.hover();
  await renamedWrap.getByRole("button", { name: "Delete workspace…" }).click();
  const deleteDialog = page.getByRole("dialog", { name: "Delete workspace" });
  await expect(deleteDialog).toBeVisible();
  await deleteDialog.getByRole("button", { name: "Delete workspace", exact: true }).click();
  await expect(deleteDialog).toHaveCount(0);
  await expect(renamedWrap).toHaveCount(0);
  await expect(page.locator(".mc-ws-pill").first()).not.toContainText("feat/ui-renamed");
});

test("clicking live OpenSpec changes in Plan and Build opens Change & Gate Inspector and jumps to Review with Back history", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("live-nav-demo");
  const changeDir = path.join(repo, "openspec", "changes", "add-live-nav");
  fs.mkdirSync(changeDir, { recursive: true });
  fs.writeFileSync(
    path.join(changeDir, "proposal.md"),
    "# Live Navigation Proposal\n\nVerify clicking changes opens the live Change & Gate Inspector.\n",
  );
  fs.writeFileSync(
    path.join(changeDir, "design.md"),
    "# Live Navigation Design\n\nUNIQUE_DESIGN_SENTINEL_CONTENT for jumping straight to design.md.\n",
  );
  fs.writeFileSync(
    path.join(changeDir, "tasks.md"),
    "# Tasks\n\n- [x] 1.1 Wire live inspector\n- [ ] 1.2 Add E2E check\n",
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("live-nav-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "live-nav-demo");

  // Plan Board: clicking the live change card opens the Change & Gate Inspector.
  const card = page.locator(".mc-zen-card", { hasText: "Live Navigation Proposal" });
  await expect(card).toBeVisible();
  const cardId = await card.getAttribute("id");
  await card.click();

  const inspector = page.getByRole("complementary", { name: "Change and gate inspector" });
  await expect(inspector).toBeVisible();
  await expect(inspector).toContainText("Live Navigation Proposal");
  await expect(inspector).toContainText("Rego Transition Gates");
  await expect(inspector).toContainText("1/2 complete");

  // Escape dismisses the inspector and returns focus to the triggering card.
  await page.keyboard.press("Escape");
  await expect(inspector).toHaveCount(0);
  await expect.poll(() => page.evaluate(() => document.activeElement?.id ?? "")).toBe(cardId);

  // Re-clicking the same already-selected card re-opens the inspector.
  await card.click();
  await expect(inspector).toBeVisible();

  // Clicking Design inside the inspector jumps directly to Review at design.md with Back history.
  await inspector.getByRole("button", { name: /Design/ }).click();
  await expect(inspector).toHaveCount(0);
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("main")).toContainText("UNIQUE_DESIGN_SENTINEL_CONTENT");

  // Back returns cleanly to Plan.
  await page.getByRole("button", { name: "Navigate Back" }).click();
  await expect(stripItem(page, "Intents")).toHaveAttribute("aria-current", "page");

  // Build pipeline row also opens the live inspector and jumps to Review via primary button.
  await showPerspective(page, "Build");
  const pipeRow = page.locator(".mc-pipe-row", { hasText: "Live Navigation Proposal" });
  await expect(pipeRow).toBeVisible();
  await pipeRow.click();
  await expect(inspector).toBeVisible();
  await inspector.getByRole("button", { name: "Open Reading & Review Packet →" }).click();
  await expect(inspector).toHaveCount(0);
  await expect(page.getByRole("tab", { name: "Switch to Review" })).toHaveAttribute("aria-selected", "true");
  await expect(page.getByRole("main")).toContainText("Verify clicking changes opens the live Change & Gate Inspector.");
});

// Selects the text of the Source view from `from` to `to` and releases the mouse on its body,
// as a user does. A point is `{ line, text, after }`: the start of `text` in the line with the
// index `line`, or its end with `after`. `{ composer: true }` is a point in the quote of the
// inline composer.
async function selectSource(page, from, to) {
  await page.evaluate(([from, to]) => {
    const root = document.getElementById("mc-source-view");
    const inText = (element, at) => {
      const walker = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
      let seen = 0;
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (at <= seen + node.data.length) return [node, at - seen];
        seen += node.data.length;
      }
      throw new Error(`no text at ${at}`);
    };
    const point = where => {
      if (where.composer) return inText(root.querySelector(".mc-source-composer-row .mc-comment-quote"), 2);
      const line = root.querySelector(`[data-line="${where.line}"]`);
      const start = line.textContent.indexOf(where.text);
      if (start < 0) throw new Error(`no ${where.text} on line ${where.line}`);
      return inText(line, start + (where.after ? where.text.length : 0));
    };
    const range = document.createRange();
    range.setStart(...point(from));
    range.setEnd(...point(to));
    const selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    root.dispatchEvent(new MouseEvent("mouseup", { bubbles: true }));
  }, [from, to]);
}

// Holds the replies of the server to each of these commands until `release` of the command, so
// that a test controls what the page has at a moment. Call it before the page opens.
async function holdReplies(page, ...commands) {
  const held = new Map(commands.map(command => [`app:${command}`, []]));
  const calls = new Map();
  // A message has one or more records of the JSON hub protocol, each with an end mark.
  const records = message => String(message).split("\x1e").filter(Boolean);
  await page.routeWebSocket(/.*/, view => {
    const server = view.connectToServer();
    view.onMessage(message => {
      for (const call of records(message).map(record => JSON.parse(record))) {
        if (held.has(call.target)) calls.set(call.invocationId, call.target);
      }
      server.send(message);
    });
    server.onMessage(message => {
      for (const record of records(message)) {
        const send = () => view.send(`${record}\x1e`);
        const waiting = held.get(calls.get(JSON.parse(record).invocationId));
        if (waiting) waiting.push(send);
        else send();
      }
    });
  });
  return {
    count: command => held.get(`app:${command}`).length,
    release: command => {
      const waiting = held.get(`app:${command}`);
      held.delete(`app:${command}`);
      for (const send of waiting) send();
    },
  };
}

test("a selection and a composer of Source mode stay when the text and the view of the document come", async ({ page, machine }) => {
  const repo = machine.gitRepo("late-replies");
  const change = path.join(repo, "openspec", "changes", "add-guide");
  fs.mkdirSync(change, { recursive: true });
  fs.writeFileSync(path.join(change, "proposal.md"), "# Add guide\n\n## Why\nalpha one\nbravo two\n");
  machine.run("project", "add", repo);
  const projId = machine.projectId("late-replies");
  const link = machine.run("web", "--no-open");
  const replies = await holdReplies(page, "read_document_text", "read_resource_view");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "late-replies");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Add guide/i }).click();
  await page.getByRole("complementary", { name: "Reading Packet" }).locator(".mc-out-item", { hasText: "Proposal" }).click();
  await page.getByRole("button", { name: "Source", exact: true }).click();
  const source = page.locator("#mc-source-view");
  await expect(source.locator('[data-line="4"]')).toContainText("bravo two");
  await expect.poll(() => replies.count("read_document_text")).toBe(1);
  await expect.poll(() => replies.count("read_resource_view")).toBe(1);

  // The user selects a word of the lines that came with the document.
  await selectSource(page, { line: 4, text: "two" }, { line: 4, text: "two", after: true });
  await expect(source.locator(".mc-source-add-comment")).toHaveCount(0);
  replies.release("read_document_text");
  await source.locator(".mc-source-add-comment").click();
  const composer = source.locator(".mc-source-composer-row");
  await expect(composer.locator(".mc-comment-quote")).toHaveText("two");

  // The structured view comes while the user writes. Source mode does not draw it.
  const comment = composer.getByRole("textbox", { name: "Text of the new comment" });
  await comment.fill("Is this word");
  replies.release("read_resource_view");
  await comment.press("End");
  await comment.pressSequentially(" needed?", { delay: 50 });
  await expect(comment).toHaveValue("Is this word needed?");
  await expect(comment).toBeFocused();
});

test("the inline composer row of Source mode does not change the offsets of a selection", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("composer-offsets");
  const change = path.join(repo, "openspec", "changes", "add-guide");
  fs.mkdirSync(change, { recursive: true });
  fs.writeFileSync(
    path.join(change, "proposal.md"),
    [
      "# Add guide",
      "",
      "## Why",
      "alpha one",
      "bravo two",
      "charlie three",
      "delta four",
      "echo five",
      "foxtrot six",
      "golf seven",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("composer-offsets");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "composer-offsets");
  await showPerspective(page, "Review");
  await page.getByRole("button", { name: /Resume: Add guide/i }).click();
  await page.getByRole("complementary", { name: "Reading Packet" }).locator(".mc-out-item", { hasText: "Proposal" }).click();
  await page.getByRole("button", { name: "Source", exact: true }).click();
  const source = page.locator("#mc-source-view");
  await expect(source.locator('[data-line="8"]')).toContainText("foxtrot six");
  const inspector = page.locator('aside[data-dock-slot="inspector"]');
  await expect(inspector).toHaveAttribute("data-panel-id", "metadata");

  const addComment = source.locator(".mc-source-add-comment");
  const composer = source.locator(".mc-source-composer-row");
  const quote = composer.locator(".mc-comment-quote");
  const quoteText = () => quote.evaluate(element => element.textContent);
  const openComposer = async (from, to) => {
    await selectSource(page, from, to);
    await expect(addComment).toBeVisible();
    await addComment.click();
    await expect(composer).toBeVisible();
  };

  // With no composer, the word "six" on line 9 gives the quote "six".
  await openComposer({ line: 8, text: "six" }, { line: 8, text: "six", after: true });
  await expect.poll(quoteText).toBe("six");
  await composer.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(composer).toHaveCount(0);

  // The composer opens below line 6, has no line index, and the inspector keeps its tab.
  await openComposer({ line: 5, text: "three" }, { line: 5, text: "three", after: true });
  await expect.poll(quoteText).toBe("three");
  expect(
    await composer.evaluate(row => [row.hasAttribute("data-line"), row.classList.contains("moonbit-line"),
      row.previousElementSibling.querySelector("[data-line]").getAttribute("data-line")]),
  ).toEqual([false, false, "5"]);
  await expect(inspector).toHaveAttribute("data-panel-id", "metadata");
  await composer.getByRole("textbox", { name: "Text of the new comment" }).fill("Is this word needed?");

  // A selection on line 9 after the row has the same offsets as with no composer.
  await openComposer({ line: 8, text: "six" }, { line: 8, text: "six", after: true });
  await expect.poll(quoteText).toBe("six");
  // The composer moved with its text.
  await expect(composer.getByRole("textbox", { name: "Text of the new comment" })).toHaveValue("Is this word needed?");

  // A selection across the row has the offsets of its two lines, and no text of the row.
  await openComposer({ line: 5, text: "three" }, { line: 5, text: "three", after: true });
  await openComposer({ line: 5, text: "three" }, { line: 6, text: "delta", after: true });
  await expect.poll(quoteText).toBe("three\ndelta");

  // A selection with an end in the row has no add-comment control. A valid selection shows the
  // control first, so its removal shows that the reader read the selection into the row.
  await selectSource(page, { line: 3, text: "alpha" }, { line: 3, text: "alpha", after: true });
  await expect(addComment).toBeVisible();
  await selectSource(page, { line: 3, text: "alpha" }, { composer: true });
  await expect(addComment).toHaveCount(0);
  await expect(inspector).toHaveAttribute("data-panel-id", "metadata");
});

test("Rules view opens from the palette, navigates a refused replacement with keyboard, and switches to a picker at 40rem", async ({ page, machine }) => {
  const fs = require("node:fs");
  const path = require("node:path");
  const repo = machine.gitRepo("rules-view-demo");
  fs.mkdirSync(path.join(repo, "rules"), { recursive: true });
  fs.mkdirSync(path.join(repo, "policies"), { recursive: true });
  fs.mkdirSync(path.join(repo, "design", "rules"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    [
      "[kb]",
      'use = ["openspec", "rules/decisions.yaml", "policies/review.rego"]',
      'overridable = ["decision-needs-owner"]',
      'disable = ["frontmatter-unknown-key"]',
      "",
      "[kb.severity]",
      'link-broken = "error"',
      "",
      "[kb.weight]",
      'requirement-scenario-limit = "0.5"',
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "rules", "decisions.yaml"),
    [
      "pack: decisions",
      "vocabulary:",
      "  - key: owner",
      "rules:",
      "  - name: decision-needs-owner",
      "    description: Every decision names an owner.",
      "    severity: warn",
      '    weight: "5"',
      "    select: { type: Decision }",
      "    require: { fields: [owner] }",
      "  - name: requirement-scenario-limit",
      "    description: A requirement has at most three scenarios.",
      "    severity: info",
      '    weight: "0.25"',
      "    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }",
      "    parts: { of: { type: Scenario }, min: 0, max: 3 }",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "policies", "review.rego"),
    [
      "package mc.review",
      "",
      "# METADATA",
      "# custom:",
      "#   okf:",
      "#     rule: review-open-question",
      "#     severity: warn",
      "#     weight: \"4\"",
      "deny contains msg if {",
      "  some doc in input.documents",
      "  contains(doc.text, \"TBD\")",
      "  msg := sprintf(\"%s still has TBD\", [doc.path])",
      "}",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "design", "index.md"),
    [
      "---",
      'okf_version: "0.3"',
      "type: Index",
      "title: Design",
      "x-mission-control:",
      "  use:",
      "    - rules/team-design.yaml",
      "---",
      "",
      "# Design",
      "",
      "- [Storage](storage.md)",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "design", "rules", "team-design.yaml"),
    [
      "pack: team-design",
      "vocabulary:",
      "  - key: owner",
      "rules:",
      "  - name: design-decision-needs-owner",
      "    replaces: decision-needs-owner",
      "    severity: warn",
      "    select: { type: Decision }",
      "    require: { fields: [owner] }",
      "  - name: design-diagram-needs-caption",
      "    severity: info",
      "    select: { type: Decision }",
      "    require: { fields: [owner] }",
      "  - name: design-requirement-wording",
      "    replaces: openspec-requirement-no-shall",
      "    severity: warn",
      "    select: { type: Decision }",
      "    require: { fields: [owner] }",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "design", "storage.md"),
    [
      "---",
      "type: Decision",
      "title: Storage",
      "---",
      "",
      "# Storage",
      "",
      "Storage decision body. TBD.",
      "",
    ].join("\n"),
  );

  machine.run("project", "add", repo);
  const projId = machine.projectId("rules-view-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "rules-view-demo");

  // Open Rules from the command palette using the keyboard.
  await openPalette(page);
  await palette(page).fill("Open Rules");
  await page.keyboard.press("Enter");

  // At 1100px the named strip and primary sidebar leave at most 48rem.
  // Grow the main area to exercise the desktop listbox and keyboard navigation.
  await expect(page.locator("#mc-rules-policy-picker")).toBeVisible();
  await page.setViewportSize({ width: 1200, height: 700 });
  // Wait for Policies listbox and navigate to rules/team-design.yaml with keyboard.
  const policyListbox = page.getByRole("listbox", { name: "Policies" });
  await expect(policyListbox).toBeVisible();
  const activePolicy = policyListbox.locator('[role="option"][tabindex="0"]');
  await activePolicy.focus();
  const teamDesignOpt = policyListbox.getByRole("option", { name: /team-design\.yaml/ });
  await expect(teamDesignOpt).toBeVisible();
  for (let i = 0; i < 20; i++) {
    if ((await teamDesignOpt.getAttribute("aria-selected")) === "true") break;
    const prevId = await policyListbox.locator('[role="option"][aria-selected="true"]').getAttribute("id");
    await page.keyboard.press("ArrowDown");
    await expect(policyListbox.locator('[role="option"][aria-selected="true"]')).not.toHaveAttribute("id", prevId);
  }
  await expect(teamDesignOpt).toHaveAttribute("aria-selected", "true");

  // Navigate the rule list with the keyboard to design-requirement-wording.
  const ruleListbox = page.getByRole("listbox", { name: "Rules" });
  await expect(ruleListbox).toBeVisible();
  const targetRuleOpt = ruleListbox.getByRole("option", { name: /design-requirement-wording/ });
  await expect(targetRuleOpt).toBeVisible();
  await ruleListbox.locator('[role="option"][tabindex="0"]').focus();
  for (let i = 0; i < 10; i++) {
    if ((await targetRuleOpt.getAttribute("aria-selected")) === "true") break;
    const prevId = await ruleListbox.locator('[role="option"][aria-selected="true"]').getAttribute("id");
    await page.keyboard.press("ArrowDown");
    await expect(ruleListbox.locator('[role="option"][aria-selected="true"]')).not.toHaveAttribute("id", prevId);
  }
  await expect(targetRuleOpt).toHaveAttribute("aria-selected", "true");

  // Open the Definition and Layers tabs with keyboard and verify the refused replacement is visible.
  const ruleTab = page.getByRole("tab", { name: "Rule", exact: true });
  await ruleTab.focus();
  await page.keyboard.press("ArrowRight");
  const definitionTab = page.getByRole("tab", { name: "Definition", exact: true });
  await expect(definitionTab).toHaveAttribute("aria-selected", "true");
  await page.keyboard.press("ArrowRight");
  const layersTab = page.getByRole("tab", { name: "Layers", exact: true });
  await expect(layersTab).toHaveAttribute("aria-selected", "true");
  const layersPanel = page.getByRole("tabpanel", { name: "Layers" });
  await expect(layersPanel).toContainText(/Refused/i);
  await expect(layersPanel).toContainText("openspec-requirement-no-shall");

  // At a 40rem (640px) viewport, the listbox hides and the native <select> picker selects the pack.
  await page.setViewportSize({ width: 640, height: 800 });
  const picker = page.locator("#mc-rules-policy-picker");
  await expect(picker).toBeVisible();
  await expect(policyListbox).toBeHidden();
  await picker.selectOption({ label: await picker.locator("option", { hasText: "rules/decisions.yaml" }).first().textContent() });
  await expect(ruleListbox.getByRole("option", { name: /decision-needs-owner/ })).toBeVisible();
  await picker.selectOption({ label: await picker.locator("option", { hasText: "team-design.yaml" }).first().textContent() });
  await expect(ruleListbox.getByRole("option", { name: /design-requirement-wording/ })).toBeVisible();
});


require("./agents-claude.cjs")({ test, open, title, stripItem });
require("./repository-setup.cjs")({ test, expect, open, stripItem });
test.describe("Navigation strip", () => {
  test.beforeEach(({ machine }) => {
    machine.isolateProviderHome(machine.folder("sidebar-home"));
  });
  require("./sidebar.cjs")({ test, open, connected, stripItem, showPerspective });
});

test("AI Agent Sessions drawer enforces effective_allowed_mutations, reconciles streamed reconnect, handles StaleConflict, and invalidates Rules cache on apply", async ({ page, context, machine }) => {
  test.skip(process.platform === "win32", "POSIX fake CLI script used for browser agent E2E");
  const repo = machine.gitRepo("agent-ui-demo");
  fs.mkdirSync(path.join(repo, "rules"), { recursive: true });
  const initialPack = [
    "pack: decisions",
    "vocabulary:",
    "  - key: owner",
    "rules:",
    "  - name: decision-needs-owner",
    "    description: Every decision names an owner.",
    "    severity: warn",
    '    weight: "5"',
    "    select: { type: Decision }",
    "    require: { fields: [owner] }",
    "",
  ].join("\n");
  const updatedPack = [
    "pack: decisions",
    "vocabulary:",
    "  - key: owner",
    "  - key: date",
    "rules:",
    "  - name: decision-needs-owner",
    "    description: Every decision names an owner.",
    "    severity: warn",
    '    weight: "5"',
    "    select: { type: Decision }",
    "    require: { fields: [owner] }",
    "  - name: decision-needs-date",
    "    description: Every decision records a date.",
    "    severity: info",
    '    weight: "2"',
    "    select: { type: Decision }",
    "    require: { fields: [date] }",
    "",
  ].join("\n");
  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    [
      "[kb]",
      'use = ["openspec", "rules/decisions.yaml"]',
      "",
    ].join("\n"),
  );
  const packFile = path.join(repo, "rules", "decisions.yaml");
  fs.writeFileSync(packFile, initialPack);
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add decisions rule pack");

  // Plant fake `claude` CLI in isolated bin dir and isolate HOME/XDG_CONFIG_HOME
  // so default fail-closed `read-only` ceiling caps Claude's effective_allowed_mutations.
  const binDir = path.join(machine.root, "fake-bin");
  const fakeHome = path.join(machine.root, "fake-home");
  const fakeXdg = path.join(machine.root, "fake-xdg");
  fs.mkdirSync(binDir, { recursive: true });
  fs.mkdirSync(fakeHome, { recursive: true });
  fs.mkdirSync(fakeXdg, { recursive: true });
  // Write trusted user config capping max_mutation_policy to "read-only" across Linux & macOS user config paths.
  const userPolicyToml = '[agents]\nmax_mutation_policy = "read-only"\n';
  for (const cfgDir of [
    path.join(fakeXdg, "mission-control"),
    path.join(fakeHome, ".config", "mission-control"),
    path.join(fakeHome, "Library", "Application Support", "mission-control"),
  ]) {
    fs.mkdirSync(cfgDir, { recursive: true });
    fs.writeFileSync(path.join(cfgDir, "mission-control.toml"), userPolicyToml);
  }
  const markerFile = path.join(machine.root, "continue-turn.marker");
  const launchLogFile = path.join(machine.root, "claude-launches.log");
  const structuredJson = JSON.stringify({
    path: "rules/decisions.yaml",
    summary: "Add decision-needs-date rule",
    content: updatedPack,
  });
  // Keep discovery independent of a Codex installation on the test host.
  fs.writeFileSync(path.join(binDir, "codex"), [
    "#!/bin/sh",
    'if [ "$1" = "--version" ]; then echo "codex-cli 0.177.4"; exit 0; fi',
    'if [ "$1" = "exec" ] && [ "$2" = "--help" ]; then',
    '  echo "--json -s -C --ignore-rules resume --config model_reasoning_effort --ignore-user-config --disable"',
    "  exit 0",
    "fi",
    "exit 1",
    "",
  ].join("\n"), { mode: 0o755 });
  const argvFile = path.join(machine.root, "claude-args");
  const fakeClaude = path.join(binDir, "claude");
  const script = [
    "#!/bin/sh",
    'if [ "$1" = "--version" ]; then',
    '  echo "claude 2.1.339-browser"',
    "  exit 0",
    "fi",
    'if [ "$1" = "--help" ]; then',
    '  echo "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode --effort"',
    "  exit 0",
    "fi",
    `echo "launch" >> "${launchLogFile}"`,
    `printf "%s\\n" "$@" > "${argvFile}"`,
    'echo \'{"type":"system","subtype":"init","session_id":"ext-browser-1","cwd":"\'$(pwd)\'"}\'',
    'echo \'{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Drafting rule update... "}}}\'',
    "i=0",
    `while [ ! -f "${markerFile}" ] && [ $i -lt 300 ]; do`,
    "  sleep 0.05",
    "  i=$((i + 1))",
    "done",
    'echo \'{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Verification ready."}}}\'',
    "cat <<'MC_RESULT_EOF'",
    JSON.stringify({
      type: "result",
      subtype: "success",
      is_error: false,
      session_id: "ext-browser-1",
      result: "Drafting rule update... Verification ready.",
      structured_output: JSON.parse(structuredJson),
      usage: { input_tokens: 42, output_tokens: 18 },
    }),
    "MC_RESULT_EOF",
    "",
  ].join("\n");
  fs.writeFileSync(fakeClaude, script, { mode: 0o755 });
  machine.setEnv("PATH", `${binDir}${path.delimiter}${machine.env.PATH || "/usr/bin:/bin"}`);
  machine.setEnv("HOME", fakeHome);
  machine.setEnv("XDG_CONFIG_HOME", fakeXdg);

  machine.run("project", "add", repo);
  const projId = machine.projectId("agent-ui-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "agent-ui-demo");

  await page.setViewportSize({ width: 1200, height: 700 });
  // 1. Navigate to Knowledge -> Rules and select the editable rule pack `rules/decisions.yaml`.
  await openPalette(page);
  await palette(page).fill("Open Rules");
  await page.keyboard.press("Enter");
  const policyListbox = page.getByRole("listbox", { name: "Policies" });
  await expect(policyListbox).toBeVisible();
  const decisionsOpt = policyListbox.getByRole("option", { name: /decisions\.yaml/ });
  await expect(decisionsOpt).toBeVisible();
  await decisionsOpt.click();
  await expect(page.getByRole("listbox", { name: "Rules" })).toContainText("decision-needs-owner");

  // 2. Open Agent Sessions via Command Palette twice (idempotency check) and Escape to restore focus.
  const openPaletteField = async () => {
    await page.getByRole("button", { name: /^Find/ }).click();
    const field = page.locator("#palette-field");
    await expect(field).toBeFocused();
    return field;
  };
  let pf = await openPaletteField();
  await pf.fill("Open Agent Sessions");
  await page.keyboard.press("Enter");
  await expect(page.locator("#palette-field")).toBeHidden();
  const drawer = page.locator('[data-agent-drawer="open"]');
  await expect(drawer).toBeVisible();
  pf = await openPaletteField();
  await pf.fill("Open Agent Sessions");
  await page.keyboard.press("Enter");
  await expect(page.locator("#palette-field")).toBeHidden();
  await expect(drawer).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(drawer).toBeHidden();

  // A saved drawer must not leave an inert page or a backdrop over Zen.
  await page.locator("#mc-agent-drawer-toggle").click();
  await page.locator("#mc-zen").click();
  await page.setViewportSize({ width: 390, height: 740 });
  await expect(drawer).toBeHidden();
  await page.getByRole("button", { name: "Exit Zen" }).click();
  await expect(page.locator(".mc-agent-drawer-sheet")).toBeVisible();
  await expect(page.locator("#mc-agent-drawer-heading")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(drawer).toBeHidden();

  // Narrow-viewport sheet renders as modal dialog, Escape closes & restores focus to toggle button.
  await page.setViewportSize({ width: 640, height: 800 });
  const toggleBtn = page.locator("#mc-agent-drawer-toggle");
  await toggleBtn.click();
  const sheet = page.locator(".mc-agent-drawer-sheet");
  await expect(sheet).toBeVisible();
  await expect(sheet).toHaveAttribute("role", "dialog");
  await expect(sheet).toHaveAttribute("aria-modal", "true");
  await page.keyboard.press("Escape");
  await expect(drawer).toBeHidden();
  await expect(toggleBtn).toBeFocused();
  await page.setViewportSize({ width: 1280, height: 800 });

  // 3. Click contextual `Enlist agent` on the editable rule pack `rules/decisions.yaml`.
  //    Verify Escape restores focus to the contextual button, then re-open it.
  const enlistRuleBtn = page.locator('[data-enlist-rule-pack="rules/decisions.yaml"]');
  await expect(enlistRuleBtn).toBeVisible();
  await page.locator("#mc-zen").click();
  await enlistRuleBtn.click();
  await expect(drawer).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(drawer).toBeHidden();
  await expect(enlistRuleBtn).toBeFocused();
  await enlistRuleBtn.click();
  await expect(drawer).toBeVisible();
  await expect(drawer.locator('[data-agent-target]')).toContainText("rules/decisions.yaml");

  // 4. Verify Claude is available and effective_allowed_mutations disables Workspace write & Isolated worktree.
  const agentButton = drawer.locator("#agent-provider");
  await expect(agentButton).toContainText("Claude Code");
  await agentButton.press("Enter");
  const claudeOpt = drawer.locator('[data-provider-id="claude"]');
  await expect(claudeOpt).toContainText("2.1.339-browser");
  await expect(claudeOpt.locator("svg")).toBeVisible();
  await expect(drawer.locator('[data-agent-brand="codex"] svg')).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(agentButton).toBeFocused();
  await expect(drawer.getByLabel("Mutation policy")).toHaveValue("Read-only");
  await expect(drawer.locator('[data-mutation-policy="Read-only"]')).not.toHaveAttribute("aria-disabled", "true");
  await expect(drawer.locator('[data-mutation-policy="Workspace write"]')).toHaveAttribute("aria-disabled", "true");
  await expect(drawer.locator('[data-mutation-policy="Isolated worktree"]')).toHaveAttribute("aria-disabled", "true");

  // 5. Start the session, observe live streamed delta, force a SignalR offline/online reconnect mid-turn,
  //    then release the fake CLI to complete and verify at-most-once launch & eligible proposal.
  const modelPicker = drawer.getByLabel("Model", { exact: true });
  const effortPicker = drawer.getByLabel("Effort", { exact: true });
  await agentButton.click();
  await drawer.locator('[data-provider-id="codex"]').press("Enter");
  await expect(agentButton).toContainText("Codex");
  await modelPicker.selectOption("gpt-5.4");
  await effortPicker.selectOption("Medium");
  await agentButton.click();
  await claudeOpt.press("Enter");
  await expect(modelPicker).toHaveValue("");
  await expect(effortPicker).toHaveValue("");
  await modelPicker.selectOption("claude-sonnet-4-6");
  await drawer.getByLabel("Effort", { exact: true }).selectOption("High");
  await drawer.locator("#mc-agent-composer-prompt").fill("Add decision-needs-date rule");
  await page.emulateMedia({ colorScheme: "dark" });
  await drawer.getByRole("button", { name: "Open in Agents" }).click();
  const workspace = page.locator("[data-agent-workspace]");
  await expect(workspace).toBeVisible();
  await expect(drawer).toHaveCount(0);
  await expect(page.locator("#mc-agent-composer-prompt")).toHaveCount(1);
  await expect(workspace.getByLabel("Prompt", { exact: true })).toHaveValue("Add decision-needs-date rule");
  await stripItem(page, "Knowledge").click();
  await toggleBtn.click();
  await expect(drawer.getByLabel("Effort", { exact: true })).toHaveValue("High");
  const promptBox = drawer.locator("#mc-agent-composer-prompt");
  await agentButton.click();
  await expect(claudeOpt).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(claudeOpt).toBeHidden();
  await expect(agentButton).toBeFocused();
  await promptBox.click();
  await expect(promptBox).toBeFocused();
  await promptBox.press("End");
  await promptBox.press("Shift+Enter");
  await expect(promptBox).toHaveValue("Add decision-needs-date rule\n");
  await promptBox.dispatchEvent("keydown", { key: "Enter", isComposing: true });
  await expect(promptBox).toBeEnabled();
  await promptBox.fill("Add decision-needs-date rule");
  await promptBox.press("Enter");
  await expect(drawer).toContainText("Drafting rule update...", { timeout: 15_000 });

  await context.setOffline(true);
  await page.waitForTimeout(300);
  await context.setOffline(false);
  await connected(page);
  fs.writeFileSync(markerFile, "go\n");

  const applyBtn = drawer.locator('[data-apply-proposal]');
  await expect(applyBtn).toBeVisible({ timeout: 20_000 });
  await expect(drawer).toContainText("Verification ready.");
  await expect(drawer).toContainText("Eligible to apply");
  const countLaunches = () =>
    fs.existsSync(launchLogFile)
      ? fs.readFileSync(launchLogFile, "utf8").trim().split("\n").filter(Boolean).length
      : 0;
  expect(countLaunches()).toBe(1);
  const argv = fs.readFileSync(argvFile, "utf8").split("\n");
  expect(argv[argv.indexOf("--effort") + 1]).toBe("high");
  expect(argv[argv.indexOf("--model") + 1]).toBe("claude-sonnet-4-6");

  // 6. Trigger typed `StaleConflict` by mutating the file on disk before applying.
  fs.writeFileSync(packFile, initialPack + "# concurrent edit\n");
  await applyBtn.click();
  await expect(drawer.locator('[data-apply-reply="stale-conflict"]')).toBeVisible({ timeout: 10_000 });
  await expect(drawer.locator('[data-rebase-stale="rules/decisions.yaml"]')).toBeVisible();

  // 7. Restore original content, apply cleanly, and verify Rules view invalidates cache & displays new rule!
  fs.writeFileSync(packFile, initialPack);
  await applyBtn.click();
  await expect(drawer).toContainText("Applied proposal cleanly", { timeout: 10_000 });
  await expect(page.getByRole("listbox", { name: "Rules" })).toContainText("decision-needs-date", { timeout: 15_000 });

  await stripItem(page, "Agents").click();
  const search = page.getByRole("searchbox", { name: "Search sessions" });
  await expect(search).toBeVisible();
  const session = page.locator("[data-session-id]").filter({ hasText: "decisions.yaml", visible: true });
  await expect(session).toBeVisible();
  await expect(page.locator(".mc-agent-sessions .mc-agent-workspace")).toContainText("agent-ui-demo");
  const followUp = workspace.getByLabel("Follow-up prompt");
  await followUp.fill("Check the decision date again");
  await search.fill("missing-session");
  await expect(session).toHaveCount(0);
  await page.getByRole("button", { name: "Clear search" }).click();
  await expect(followUp).toHaveValue("Check the decision date again");
  await workspace.getByRole("button", { name: "Archive session" }).click();
  await expect(followUp).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Archived", exact: true })).toHaveAttribute("aria-pressed", "true");
  await workspace.getByRole("button", { name: "Restore session" }).click();
  await expect(followUp).toHaveValue("Check the decision date again");
  await page.getByRole("button", { name: "New session", exact: true }).click();
  await expect(workspace.locator("#mc-agent-composer-prompt")).toHaveValue("");
  await session.click();
  await expect(followUp).toHaveValue("Check the decision date again");
  await page.setViewportSize({ width: 640, height: 800 });
  await page.getByRole("button", { name: "Focus Sessions" }).click();
  await expect(search).toBeFocused();
  await session.click();
  await expect(workspace.locator("#agent-conversation")).toBeFocused();
  await expect(search).toBeHidden();
  await page.setViewportSize({ width: 1280, height: 800 });
  await workspace.getByLabel("Model", { exact: true }).selectOption("claude-opus-4-6");
  await workspace.getByLabel("Effort", { exact: true }).selectOption("Low");
  await followUp.press("Control+Enter");
  await expect.poll(countLaunches).toBe(2);
  const resumed = fs.readFileSync(argvFile, "utf8").split("\n");
  expect(resumed[resumed.indexOf("--effort") + 1]).toBe("low");
  expect(resumed[resumed.indexOf("--model") + 1]).toBe("claude-opus-4-6");
  await expect(workspace.locator("[data-turn-id]")).toHaveCount(2);
  await workspace.getByRole("button", { name: "Archive session" }).click();
  await stripItem(page, "Knowledge").click();

  // 8. Reload the page and start a second session: unique per-load `client_request_id`
  //    MUST create a brand-new session (launches === 3) rather than colliding with session 1!
  await page.reload();
  await connected(page);
  await page.locator("#mc-agent-drawer-toggle").click();
  await expect(drawer).toBeVisible();
  await drawer.getByRole("button", { name: "Archived", exact: true }).click();
  await expect(session).toBeVisible();
  await drawer.getByRole("button", { name: "New session" }).click();
  await expect(agentButton).toContainText("Claude Code");
  await drawer.locator("#mc-agent-composer-prompt").fill("Second session after reload");
  await drawer.locator('[data-agent-submit="start"]').click();
  await expect.poll(countLaunches, { timeout: 15_000 }).toBe(3);
});

test("Products strip view renders Landscape Graph, suites, component interactions, and Data Dictionary toggles intrinsic concepts", async ({ page, machine }) => {
  const repo = path.join(machine.root, "products-ui-demo");
  fs.mkdirSync(path.join(repo, "kb", "office", "word"), { recursive: true });
  fs.mkdirSync(path.join(repo, "kb", "billing", "api"), { recursive: true });
  fs.mkdirSync(path.join(repo, "kb", "billing", "ledger"), { recursive: true });
  fs.mkdirSync(path.join(repo, "kb", "billing", "reqs"), { recursive: true });

  fs.writeFileSync(
    path.join(repo, "kb", "office", "index.md"),
    "---\nokf_version: \"0.3\"\ntitle: Office Bundle\n---\n",
  );
  fs.writeFileSync(
    path.join(repo, "kb", "office", "suite.md"),
    [
      "---",
      "type: Product Suite",
      "title: Microsoft Office",
      "version: \"365\"",
      "versioning_strategy: custom",
      "lifecycle: active",
      "owner: workplace-it",
      "products: [/word/product.md]",
      "x-subscription: Office 365",
      "---",
      "",
      "## Charter",
      "",
      "Integrated office productivity suite.",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "office", "word", "product.md"),
    [
      "---",
      "type: Product",
      "title: Word",
      "version: \"2024\"",
      "lifecycle: active",
      "---",
      "",
      "## Charter",
      "",
      "Word processing application.",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "index.md"),
    "---\nokf_version: \"0.3\"\ntitle: Billing Bundle\n---\n",
  );
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "product.md"),
    [
      "---",
      "type: Product",
      "title: Billing",
      "version: \"2.1.0\"",
      "versioning_strategy: semver",
      "lifecycle: active",
      "owner: finance-team",
      "---",
      "",
      "## Charter",
      "",
      "Manages customer invoicing and payment collection.",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "ledger", "component.md"),
    [
      "---",
      "type: Component",
      "title: Ledger",
      "kind: service",
      "lifecycle: active",
      "---",
      "",
      "## Charter",
      "",
      "Stores financial journal entries.",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "api", "component.md"),
    [
      "---",
      "type: Component",
      "title: Billing API",
      "kind: api",
      "lifecycle: active",
      "connections:",
      "  - target: ../ledger/component.md",
      "    relation: calls",
      "    protocol: gRPC",
      "    description: Writes journal entries",
      "---",
      "",
      "## Charter",
      "",
      "Exposes billing endpoints.",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "reqs", "v2.md"),
    [
      "---",
      "type: Requirements",
      "title: Billing Spec v2",
      "version: \"2.1.0\"",
      "date: \"2026-12-09\"",
      "---",
      "",
      "Must reconcile daily.",
      "",
    ].join("\n"),
  );

  fs.writeFileSync(path.join(repo, "mission-control.toml"), "");
  fs.writeFileSync(path.join(repo, "mission-control.local.toml"), "");
  machine.run("project", "add", repo);
  const projId = machine.projectId("products-ui-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "products-ui-demo");

  // 1. Open Knowledge -> Data Dictionary: intrinsic mc: concepts are hidden by default.
  await stripItem(page, "Knowledge").click();
  const toggleIntrinsic = page.locator("#mc-toggle-intrinsic-concepts");
  await expect(toggleIntrinsic).toBeVisible({ timeout: 15_000 });
  await expect(toggleIntrinsic).toContainText(/Show intrinsic \(\d+\)/);
  await expect(page.getByRole("main")).not.toContainText("urn:mc:vocab#Product");

  // Toggle Show intrinsic on -> intrinsic concepts appear and local TOML writes only [ui.dictionary].
  await toggleIntrinsic.click();
  await expect(page.getByRole("main")).toContainText("urn:mc:vocab#", { timeout: 15_000 });
  const localTomlPath = path.join(repo, "mission-control.local.toml");
  await expect.poll(() => fs.readFileSync(localTomlPath, "utf8"), { timeout: 10_000 }).toContain("show_intrinsic = true");
  const savedToml = fs.readFileSync(localTomlPath, "utf8");
  expect(savedToml).toContain("[ui.dictionary]");
  expect(savedToml).toContain("show_intrinsic = true");
  expect(savedToml).not.toContain("nav_panel");

  // 2. Switch to Products strip -> Landscape Graph renders SVG + Connections table.
  await stripItem(page, "Linked Data").click();
  await expect(stripItem(page, "Linked Data")).toHaveAttribute("aria-current", "page");
  const main = page.getByRole("main");
  await expect(main.getByRole("heading", { name: "Landscape Graph" })).toBeVisible({ timeout: 15_000 });
  await expect(main.locator("img.mc-diagram-img").first()).toBeVisible();
  await expect(main.locator("img.mc-diagram-img").first()).toHaveAttribute("src", /^data:image\/svg\+xml/);
  await expect(main.getByRole("table", { name: "Connections" })).toContainText("gRPC");

  // 3. Select Microsoft Office suite -> verifies Suite badge, version, custom attribute, and member product.
  const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
  await sidebar.getByRole("button", { name: /Microsoft Office/ }).click();
  await expect(main.getByRole("heading", { name: "Microsoft Office" })).toBeVisible();
  await expect(main).toContainText("x-subscription=Office 365");
  await expect(main).toContainText("Member Products (1)");
  await expect(main).toContainText("Word");

  // 4. Select Billing -> inspect Overview and switch to Graph tab for component interactions.
  await sidebar.getByRole("button", { name: /^Billing/ }).click();
  await expect(main.getByRole("heading", { name: "Billing" })).toBeVisible();
  await expect(main).toContainText("Billing API");
  await expect(main).toContainText("Ledger");
  await expect(main).toContainText("Billing Spec v2");

  await page.locator("#mc-product-tab-graph").click();
  await expect(main).toContainText("Component Interaction Graph");
  await expect(main.locator("img.mc-diagram-img").first()).toBeVisible();
  await expect(main.locator("img.mc-diagram-img").first()).toHaveAttribute("src", /^data:image\/svg\+xml/);
  await expect(main.getByRole("table", { name: "Connections" })).toContainText("Writes journal entries");

  // 5. The team declares its own type of suite. After a refresh, without a
  // restart, the list and the detail view show the label of that type.
  fs.mkdirSync(path.join(repo, ".mission-control", "dictionary"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, ".mission-control", "dictionary", "types.ttl"),
    [
      "@prefix mc: <urn:mc:vocab#> .",
      "@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .",
      "@prefix acme: <https://acme.example/terms#> .",
      "acme:EnterpriseSuite rdfs:label \"Enterprise Suite\" ; rdfs:subClassOf mc:ProductSuite .",
      "",
    ].join("\n"),
  );
  const suiteFile = path.join(repo, "kb", "office", "suite.md");
  fs.writeFileSync(
    suiteFile,
    fs.readFileSync(suiteFile, "utf8").replace("type: Product Suite", "type: Enterprise Suite"),
  );
  await page.locator("#mc-products-refresh").click();
  const suiteRow = sidebar.getByRole("button", { name: /Microsoft Office/ });
  await expect(suiteRow).toContainText("Enterprise Suite", { timeout: 15_000 });
  await suiteRow.click();
  await page.locator("#mc-product-tab-overview").click();
  await expect(main.getByText("Enterprise Suite", { exact: true })).toBeVisible();
  await expect(main.getByText("Suite", { exact: true })).toBeVisible();
  await expect(main).toContainText("Member Products (1)");
});

test("Rules header does not wrap vertically, New rule pack opens Author Rego Rule picker, and external links open on normal click", async ({ page, context, machine }) => {
  const repo = machine.gitRepo("rules-and-links-demo");
  const kbDir = path.join(repo, "kb", "guide");
  fs.mkdirSync(kbDir, { recursive: true });
  fs.writeFileSync(
    path.join(kbDir, "index.md"),
    [
      "---",
      "okf_version: \"0.3\"",
      "title: Guide",
      "---",
      "",
      "# Guide",
      "",
      "Read the [External guide](https://example.invalid/guide) for reference.",
      "",
    ].join("\n"),
  );
  machine.run("project", "add", repo);
  const projId = machine.projectId("rules-and-links-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "rules-and-links-demo");

  // 1. Open Knowledge -> Knowledge Base and verify normal click on an external
  //    `@html.a(..., escape=true)` link opens a new tab instead of being swallowed.
  await context.route("https://example.invalid/**", route =>
    route.fulfill({
      status: 200,
      contentType: "text/html",
      body: "<!doctype html><title>External Guide</title><h1>External Guide</h1>",
    }),
  );
  await stripItem(page, "Knowledge").click();
  await page.getByRole("button", { name: "Knowledge Base", exact: true }).click();
  await page.getByRole("button", { name: /Guide/ }).first().click();
  const extLink = page.locator('a.mc-md-link[href="https://example.invalid/guide"]');
  await expect(extLink).toBeVisible({ timeout: 15_000 });
  const [popup] = await Promise.all([
    context.waitForEvent("page", { timeout: 10_000 }),
    extLink.click(),
  ]);
  await popup.waitForLoadState("domcontentloaded");
  expect(popup.url()).toBe("https://example.invalid/guide");
  await popup.close();

  // 2. Switch to Knowledge -> Rules on a workspace with ZERO custom rule packs.
  //    Verify the `All rules` heading stays horizontal (never stacked 1-char per line).
  await page.getByRole("button", { name: "Rules", exact: true }).click();
  const allRulesHeading = page.locator("#mc-rules-list-heading");
  await expect(allRulesHeading).toHaveText("All rules", { timeout: 15_000 });
  const headingBox = await allRulesHeading.boundingBox();
  expect(headingBox).toBeTruthy();
  expect(headingBox.height).toBeLessThan(36);
  expect(headingBox.width).toBeGreaterThan(45);

  // 3. Click `New rule pack` from `All rules` -> opens Agents composer in Author Rego Rule
  //    mode with grouped target picker, canonical default path, and inline path validation.
  const newRuleBtn = page.locator("#mc-new-rule-pack");
  await expect(newRuleBtn).toBeVisible();
  await expect(newRuleBtn).not.toHaveAttribute("aria-disabled", "true");
  await newRuleBtn.click();

  const drawer = page.locator('[data-agent-drawer="open"]');
  await expect(drawer).toBeVisible();
  const ruleSelect = drawer.locator("#mc-agent-rule-target-select");
  const rulePathInput = drawer.locator("#mc-agent-rule-target-path");
  await expect(drawer.locator("[data-agent-target]")).toContainText("rules/custom-rules.yaml");
  await page.setViewportSize({ width: 320, height: 720 });
  await expect(drawer.locator(".mc-agent-prompt-box")).toBeVisible();
  expect(await drawer.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
  await drawer.locator("#agent-edit-target").click();
  await expect(ruleSelect).toBeVisible();
  await expect(rulePathInput).toHaveValue("rules/custom-rules.yaml");
  await ruleSelect.selectOption("__new_rego__");
  await expect(rulePathInput).toHaveValue("rules/custom-policy.rego");
  await expect(drawer.locator("[data-agent-target]")).toHaveCount(0);

  await ruleSelect.selectOption("__custom__");
  await expect(rulePathInput).toHaveValue("");
  await expect(drawer.locator(".mc-agent-field-error")).toContainText("workspace-relative");
  await expect(drawer.locator('[data-agent-submit="start"]')).toHaveAttribute("aria-disabled", "true");

  await rulePathInput.fill("rules/scala-rules.yaml");
  await expect(drawer.locator(".mc-agent-field-error")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(drawer.locator("#agent-edit-target")).toBeFocused();
  await expect(drawer.locator("[data-agent-target]")).toContainText("rules/scala-rules.yaml");
});

test("Problems rule pill jumps to Rules, With definition filters declarative rules, and Definition tab renders YAML and Rego source", async ({ page, machine }) => {
  const repo = machine.gitRepo("rules-definition-demo");
  const rulesDir = path.join(repo, "rules");
  const policiesDir = path.join(repo, "policies");
  const kbDir = path.join(repo, "kb", "decisions");
  fs.mkdirSync(rulesDir, { recursive: true });
  fs.mkdirSync(policiesDir, { recursive: true });
  fs.mkdirSync(kbDir, { recursive: true });

  fs.writeFileSync(
    path.join(repo, "mission-control.toml"),
    [
      "[kb]",
      'use = ["rules/decisions.yaml", "policies/review.rego"]',
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(rulesDir, "decisions.yaml"),
    [
      "pack: team-decisions",
      "rules:",
      "  - name: decision-needs-owner",
      "    severity: warn",
      "    select: { type: Decision }",
      "    require: { fields: [owner] }",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(policiesDir, "review.rego"),
    [
      "package okf.review",
      "",
      "# METADATA",
      "# title: Draft needs summary",
      "# custom:",
      "#   okf:",
      "#     rule: draft-needs-summary",
      "#     severity: info",
      "deny contains finding if {",
      "  some doc in input.documents",
      '  doc.status == "draft"',
      "  not doc.fields.summary",
      '  finding := { "bundle": doc.bundle, "path": doc.path, "message": "draft missing summary" }',
      "}",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(repo, "kb", "index.md"),
    [
      "---",
      'okf_version: "0.3"',
      "title: Decisions KB",
      "---",
      "",
      "# Decisions KB",
      "",
    ].join("\n"),
  );
  fs.writeFileSync(
    path.join(kbDir, "0001.md"),
    [
      "---",
      "type: Decision",
      "title: Adopt Rule Definition Viewer",
      "status: draft",
      "---",
      "",
      "# Adopt Rule Definition Viewer",
      "",
    ].join("\n"),
  );

  machine.run("project", "add", repo);
  const projId = machine.projectId("rules-definition-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await title(page, "rules-definition-demo");

  // 1. Open Problems drawer and click the rule name pill on `decision-needs-owner`.
  const trigger = page.locator("#mc-problems-trigger");
  await expect(trigger).toBeVisible({ timeout: 15_000 });
  await trigger.click();
  const rulePill = page.locator("button.mc-problems-source-btn", { hasText: "decision-needs-owner" }).first();
  await expect(rulePill).toBeVisible({ timeout: 15_000 });
  await rulePill.click();

  // Verify it jumped straight to Knowledge -> Rules with `decision-needs-owner` selected.
  const detailHeading = page.locator("#mc-rules-detail-heading");
  await expect(detailHeading).toHaveText("decision-needs-owner", { timeout: 15_000 });

  // 2. Open the Definition tab -> loads YAML rule block on demand via read_rule_definition.
  const defTab = page.locator("#mc-rules-tab-definition");
  await expect(defTab).toBeVisible();
  await defTab.click();
  const defPanel = page.locator("#mc-rules-panel-definition");
  await expect(defPanel).toContainText("rules/decisions.yaml", { timeout: 15_000 });
  await expect(defPanel).toContainText("lines 3–6");
  await expect(defPanel.locator(".mc-code-viewer")).toContainText("decision-needs-owner");
  await expect(defPanel.locator(".mc-code-viewer")).toContainText("require: { fields: [owner] }");

  // 3. Click `With definition` filter chip -> filters list to exactly the 2 declarative rules.
  const withDefChip = page.getByRole("button", { name: /^With definition, 2 rules$/ });
  await expect(withDefChip).toBeVisible();
  await withDefChip.click();
  const ruleRows = page.getByRole("listbox", { name: "Rules" }).getByRole("option");
  await expect(ruleRows).toHaveCount(2);

  // 4. Select the standalone Rego rule while on Definition tab -> renders Rego source.
  await ruleRows.filter({ hasText: "draft-needs-summary" }).click();
  await expect(detailHeading).toHaveText("draft-needs-summary");
  await expect(defPanel).toContainText("policies/review.rego", { timeout: 15_000 });
  await expect(defPanel.locator(".mc-code-viewer")).toContainText("deny contains finding if");

  await page.setViewportSize({ width: 1200, height: 700 });
  // 5. Switch to Gates (`mc.gates`) -> Gate | Definition tabs show built-in Rego gate code.
  await page.getByRole("listbox", { name: "Policies" }).getByRole("option", { name: /mc\.gates/ }).click();
  const gateDefTab = page.locator("#mc-rules-gate-tab-definition");
  await expect(gateDefTab).toBeVisible();
  await gateDefTab.click();
  const gateDefPanel = page.locator("#mc-rules-gate-panel-definition");
  await expect(gateDefPanel).toContainText("mc.gates", { timeout: 15_000 });
  await expect(gateDefPanel.locator(".mc-code-viewer")).toContainText("score_floor_ok");

  // 6. Switch back to a built-in native rule (`merge`) -> Definition tab is omitted.
  await page.getByRole("listbox", { name: "Policies" }).getByRole("option", { name: /merge/ }).click();
  await page.getByRole("button", { name: /^All,/ }).click();
  await expect(page.locator("#mc-rules-tab-definition")).toHaveCount(0);
});

function seedBilling(billingWt) {
  const billingChange = path.join(billingWt, "openspec", "changes", "billing-ledger");
  fs.mkdirSync(path.join(billingChange, "specs", "billing"), { recursive: true });
  fs.writeFileSync(path.join(billingChange, "proposal.md"), "# Billing Ledger\n\n## Why\nTrack billing events.\n\n## What Changes\nAdd ledger entries.\n");
  fs.writeFileSync(path.join(billingChange, "design.md"), "# Design\n\n## Architecture\nImmutable ledger.\n");
  fs.writeFileSync(
    path.join(billingChange, "specs", "billing", "spec.md"),
    "## ADDED Requirements\n\n### Requirement: Record ledger entry\nWHEN a charge settles, the billing service SHALL append an immutable ledger entry.\n\n#### Scenario: Settled charge\n- **WHEN** a charge settles\n- **THEN** a ledger entry is recorded\n",
  );
  fs.writeFileSync(path.join(billingChange, "tasks.md"), "- [x] 1.1 Define ledger type\n");
  return billingChange;
}

// Run explicitly against an instrumented release binary. Record counts only.
if (process.env.MISSION_CONTROL_BENCH_JOURNEYS === "1") {
  for (const extra of [0, 22]) {
    test("workspace journey with " + extra + " other checkouts", async ({ page, machine }) => {
      const repo = machine.gitRepo("payments");
      const billing = machine.gitWorktree(repo, "payments-billing", "feat/billing");
      const change = seedBilling(billing);
      machine.git(billing, "add", ".");
      machine.git(billing, "commit", "-m", "Billing");
      for (let i = 0; i < extra; i++) machine.gitWorktree(repo, "other-" + i, "other-" + i);
      machine.run("project", "add", repo);
      machine.run("project", "add", billing);
      const id = machine.projectId("payments");
      machine.run("stop");
      const log = path.join(machine.root, "base", "instances", "review-42", "server.log");
      const read = () => fs.existsSync(log) ? fs.readFileSync(log, "utf8") : "";
      if (fs.existsSync(log)) fs.truncateSync(log);
      let rpc = 0;
      let received = 0;
      page.on("websocket", ws => ws.on("framereceived", () => { received = performance.now(); }));
      page.on("websocket", ws => ws.on("framesent", ({ payload }) => {
        rpc += (String(payload).match(/"target":/g) || []).length;
      }));
      const steps = {};
      const work = {};
      // Snapshot cumulative worker counters outside the timed interaction.
      function counters() {
        const data = read();
        const latest = key => Number([...data.matchAll(new RegExp(key + "=(\\d+)", "g"))].at(-1)?.[1] || 0);
        const analysis = [...data.matchAll(/analysis_ms=(\d+)/g)].reduce((n, m) => n + Number(m[1]), 0);
        return [analysis, latest("parsed"), latest("built"), latest("reused")];
      }
      async function measure(name, action) {
        const previous = counters();
        const before = rpc;
        const start = performance.now();
        await action();
        await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(() => done()))));
        steps[name] = [Math.round(performance.now() - start), rpc - before, Math.round(performance.now() - Math.max(start, received))];
        work[name] = counters().map((value, i) => value - previous[i]);
      }
      const flight = page.getByRole("region", { name: "Work in flight" }).getByRole("rowheader", { name: /feat\/billing/ });
      await measure("launch", async () => {
        await open(page, machine.run("web", "--no-open"));
        await flight.waitFor();
      });
      await measure("refresh", async () => {
        await page.reload();
        await flight.waitFor();
      });
      await page.evaluate(hash => (location.hash = hash), "#/projects/" + id);
      const card = row(page, /feat\/billing/);
      const main = row(page, /\bmain\b/);
      await main.click();
      await expect(main).toHaveAttribute("aria-current", "true");
      const select = async () => {
        await card.click();
        await page.getByRole("main").getByText("Billing Ledger", { exact: true }).first().waitFor();
      };
      await measure("switch", select);
      await showPerspective(page, "Review");
      await page.getByRole("button", { name: /Resume: Billing Ledger/ }).click();
      const tasks = page.locator(".mc-dock-navigation .mc-out-item", { hasText: "Tasks" });
      await tasks.waitFor();
      await measure("read", async () => {
        await tasks.click();
        await page.getByText("Define ledger type").first().waitFor();
      });
      await stripItem(page, "Intents").click();
      await main.click();
      await expect(main).toHaveAttribute("aria-current", "true");
      await measure("return", select);
      fs.appendFileSync(path.join(change, "tasks.md"), "- [ ] 1.2 Record payment\n");
      await measure("edit", async () => {
        await page.reload();
        await page.getByText("1/2 tasks").first().waitFor();
      });
      await measure("home", async () => {
        await stripItem(page, "Home").click();
        await flight.waitFor();
      });
      const data = read();
      const count = name => data.split("journey " + name).length - 1;
      const sum = name => [...data.matchAll(new RegExp(name + "=(\\d+)", "g"))].reduce((n, m) => n + Number(m[1]), 0);
      // One worker reports cumulative cache counters.
      const last = name => Number([...data.matchAll(new RegExp(name + "=(\\d+)", "g"))].at(-1)?.[1] || 0);
      console.log("PERF " + JSON.stringify({ extra, steps, work, rpc, git: count("git"), scans: count("worktrees"),
        checkouts: count("checkout"), probes: count("look"), queue: sum("queue_ms"), analysis: sum("analysis_ms"),
        parsed: last("parsed"), built: last("built"), reused: last("reused") }));
    });
  }
}

test("a deleted local branch cannot be guessed from a surviving remote", async ({ machine }) => {
  const repo = machine.gitRepo("removed");
  const destination = path.join(machine.root, "checkout");
  machine.git(repo, "remote", "add", "origin", repo);
  machine.git(repo, "branch", "topic");
  machine.git(repo, "update-ref", "refs/remotes/origin/topic", "HEAD");
  machine.git(repo, "branch", "-D", "topic");
  expect(() => machine.git(repo, "-c", "checkout.guess=false", "worktree", "add",
    "--detach", "--no-guess-remote", "--", destination, "refs/heads/topic")).toThrow();
  expect(machine.git(repo, "branch", "--list", "topic")).toBe("");
  expect(fs.existsSync(destination)).toBe(false);
  machine.git(repo, "branch", "topic");
  machine.git(repo, "worktree", "add", "--detach", "--no-guess-remote", "--", destination, "refs/heads/topic");
  machine.git(destination, "switch", "--no-guess", "topic");
  expect(machine.git(destination, "branch", "--show-current")).toBe("topic");
});

test("only explicit checkouts appear and forgetting keeps dirty files", async ({page, machine}) => {
  const repo = machine.gitRepo("payments");
  const peer = machine.gitWorktree(repo, "billing", "feat/billing");
  const draft = path.join(peer, "draft.txt");
  fs.writeFileSync(draft, "unfinished");
  machine.run("project", "add", repo);
  const list = () => machine.run("workspace", "list", "payments", "--format", "jsonl")
    .split("\n").filter(Boolean).map(line => JSON.parse(line).workspace);
  expect(list()).toHaveLength(1);
  const id = machine.projectId("payments");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + id);
  const sidebar = page.getByRole("complementary", {name:"Primary sidebar"});
  const card = sidebar.locator('.mc-card-wrap[data-hover-kind="project"]').first();
  await card.hover();
  await card.getByRole("button", {name:"Add workspace…"}).click();
  const dialog = page.getByRole("dialog", {name:"Add workspace"});
  await dialog.getByRole("button", {name:"Discover checkouts and branches"}).click();
  await dialog.getByRole("button", {name:/feat\/billing/}).click();
  await page.keyboard.press("Escape");
  expect(list()).toHaveLength(1);
  machine.run("workspace", "add", "payments", peer);
  await row(page, /feat\/billing/).click();
  await expect(row(page,/feat\/billing/)).toHaveAttribute("aria-current","true");
  const item = sidebar.locator('.mc-card-wrap[data-hover-kind="workspace"]', {hasText:"feat/billing"});
  await item.hover();
  await item.getByRole("button", {name:"Forget workspace…"}).click();
  await page.getByRole("dialog", {name:"Forget workspace"}).getByRole("button", {name:"Forget workspace", exact:true}).click();
  await expect(item).toHaveCount(0);
  expect(list()).toHaveLength(1);
  expect(fs.readFileSync(draft,"utf8")).toBe("unfinished");
  machine.run("workspace", "add", "payments", peer);
  expect(list()).toHaveLength(2);
  machine.run("workspace","forget","payments/billing","--format","jsonl");
  expect(list()).toHaveLength(1);
  expect(fs.existsSync(draft)).toBe(true);
});

test("legacy selection is deferred until explicit confirmation and backed up once", async ({page,machine}) => {
  const repo = machine.gitRepo("payments");
  const peer = machine.gitWorktree(repo,"billing","feat/billing");
  machine.run("project","add",repo);
  const id = machine.projectId("payments");
  machine.run("stop");
  const file = path.join(machine.root,"base","instances","review-42","projects.toml");
  const legacy = ["format = 1","[[projects]]","added = 2025-12-03T00:00:00Z",
    "[projects.repository]",'backend = "git"', "store = " + JSON.stringify(path.join(repo,".git")),
    "[[projects.repository.workspaces]]","root = " + JSON.stringify(repo),
    "[[projects.repository.workspaces]]","root = " + JSON.stringify(peer),"opened = 2025-12-03T01:00:00Z",""].join("\n");
  fs.writeFileSync(file,legacy);
  const link = machine.run("web","--no-open");
  expect(fs.readFileSync(file,"utf8")).toBe(legacy);
  await open(page,link,"#/projects/"+id);
  const choose = page.getByRole("dialog",{name:"Choose workspaces"});
  await choose.getByRole("checkbox",{name:/billing/}).check();
  await choose.getByRole("button",{name:"Save selection"}).click();
  await expect(choose).toHaveCount(0);
  await expect.poll(() => fs.readFileSync(file,"utf8")).toContain("format = 2");
  expect(fs.readFileSync(file + ".v1","utf8")).toBe(legacy);
  const result = machine.run("workspace","list","payments","--format","jsonl");
  expect(JSON.parse(result).workspace.path).toBe(peer);
  await page.reload();
  await connected(page);
  await expect(choose).toHaveCount(0);
});

test("returning to a checkout rechecks edits without a page reload", async ({page, machine}) => {
  const repo = machine.gitRepo("payments");
  const peer = machine.gitWorktree(repo, "billing", "feat/billing");
  const change = seedBilling(peer);
  machine.run("project", "add", repo);
  machine.run("workspace", "add", "payments", peer);
  const id = machine.projectId("payments");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + id);
  await row(page, /feat\/billing/).click();
  await page.getByRole("main").getByText("Billing Ledger", {exact:true}).first().waitFor();
  await row(page, /\bmain\b/).click();
  await expect(row(page, /\bmain\b/)).toHaveAttribute("aria-current","true");
  fs.appendFileSync(path.join(change, "tasks.md"), "- [ ] 1.2 Record payment\n");
  await row(page, /feat\/billing/).click();
  await expect(page.getByText("1/2 tasks").first()).toBeVisible();
});

test("add workspace checks out an existing local branch only after confirmation", async ({page,machine}) => {
  const repo = machine.gitRepo("payments");
  machine.git(repo,"branch","feat/billing");
  const refs = () => machine.git(repo,"for-each-ref","--format=%(refname) %(objectname)","refs/heads");
  const before = refs();
  const dest = path.join(path.dirname(repo), "selected");
  machine.run("project","add",repo);
  const id = machine.projectId("payments");
  await open(page,machine.run("web","--no-open"),"#/projects/"+id);
  const card = page.locator('.mc-card-wrap[data-hover-kind="project"]').first();
  await card.hover();
  await card.getByRole("button",{name:"Add workspace…"}).click();
  const dialog = page.getByRole("dialog",{name:"Add workspace"});
  await dialog.getByRole("button",{name:"Discover checkouts and branches"}).click();
  await dialog.getByRole("button",{name:"feat/billing"}).click();
  await dialog.getByLabel("New checkout folder").fill(dest);
  expect(fs.existsSync(dest)).toBe(false);
  await dialog.getByRole("button",{name:"Add workspace",exact:true}).click();
  await expect(row(page,/feat\/billing/)).toBeVisible();
  expect(machine.git(dest,"branch","--show-current")).toBe("feat/billing");
  expect(refs()).toBe(before);
});

test("a discovered run offers its existing checkout without silently adding it", async ({page,machine}) => {
  const repo = machine.gitRepo("payments");
  const peer = machine.gitWorktree(repo,"billing","feat/billing");
  seedBilling(peer);
  machine.git(peer,"add",".");
  machine.git(peer,"commit","-m","Add billing");
  machine.run("project","add",repo);
  const id = machine.projectId("payments");
  await open(page,machine.run("web","--no-open"),"#/projects/"+id);
  await title(page,"payments");
  await showPerspective(page, "Build");
  const sidebar = page.getByRole("complementary",{name:"Primary sidebar"});
  await sidebar.getByRole("button",{name:"Discover repository activity"}).click();
  await sidebar.getByRole("button",{name:/feat\/billing/}).click();
  await sidebar.getByRole("button",{name:"Add workspace…"}).click();
  const dialog = page.getByRole("dialog",{name:"Add workspace"});
  await expect(dialog.getByLabel("Existing checkout folder")).toHaveValue(peer);
  await page.keyboard.press("Escape");
  expect(machine.run("workspace","list","payments")).not.toContain("feat/billing");
  await sidebar.getByRole("button",{name:"Back to tracked activity"}).click();
  await expect(sidebar.getByRole("button",{name:/feat\/billing/})).toHaveCount(0);
});

test("a replacement repository cannot inherit a registration after restart", async ({machine}) => {
  const repo = machine.gitRepo("payments");
  machine.run("project", "add", repo);
  const original = JSON.parse(machine.run("workspace", "list", "payments", "--format", "jsonl")).workspace;
  machine.run("stop");
  fs.renameSync(repo, repo + "-original");
  machine.gitRepo("payments");
  const readme = path.join(repo, "README.md");
  fs.writeFileSync(readme, "unfinished replacement");
  expect(() => machine.run("workspace", "reset", "payments/" + original.id, "--hard")).toThrow();
  expect(fs.readFileSync(readme, "utf8")).toBe("unfinished replacement");
  machine.run("workspace", "forget", "payments/" + original.id);
});

test("a Knowledge-only checkout shows external edits on return without loading Intents", async ({ page, machine }) => {
  const repo = machine.gitRepo("payments");
  const peer = machine.gitWorktree(repo, "billing", "feat/billing");
  const kb = path.join(peer, "kb", "ops");
  fs.mkdirSync(kb, { recursive: true });
  fs.writeFileSync(path.join(kb, "index.md"), '---\nokf_version: "0.1"\n---\n# Ops\n');
  const writeGuide = name => fs.writeFileSync(path.join(kb, "guide.md"),
    "---\ntitle: " + name + "\n---\n# " + name + "\n\nBilling guide.\n");
  writeGuide("Original billing guide");
  machine.run("project", "add", repo);
  machine.run("workspace", "add", "payments", peer);
  const id = machine.projectId("payments");
  await open(page, machine.run("web", "--no-open"), "#/projects/" + id);
  await expect(row(page, /\bmain\b/)).toHaveAttribute("aria-current", "true");
  await stripItem(page, "Knowledge").click();
  await page.getByRole("button", { name: "Knowledge Base", exact: true }).click();
  await row(page, /feat\/billing/).click();
  await expect(page.getByRole("button", { name: /Original billing guide/ }).first()).toBeVisible();
  await row(page, /\bmain\b/).click();
  await expect(row(page, /\bmain\b/)).toHaveAttribute("aria-current", "true");
  writeGuide("Revised billing guide");
  await row(page, /feat\/billing/).click();
  await expect(page.getByRole("button", { name: /Revised billing guide/ }).first()).toBeVisible();
});

async function switchToArchitect(page) {
  const account = page.locator("#mc-account-item");
  await expect(account).toHaveAttribute("aria-label", /^Account: /);
  const profile = await account.getAttribute("aria-label");
  await account.press("Enter");
  const picker = page.getByRole("combobox", { name: "Default persona" });
  await expect(picker).toBeVisible();
  await expect(picker.locator("option")).toHaveText(["Product owner", "Director of Engineering", "Director of Product", "Architect", "Engineering Lead", "Team Lead", "Engineer"]);
  await page.keyboard.press("Tab");
  await expect(picker).toBeFocused();
  await page.keyboard.press("a");
  await expect(picker).toHaveValue("architect");
  await picker.press("Escape");
  await expect(page.locator("#mc-account-menu")).toBeHidden();
  await expect(account).toHaveAttribute("aria-label", profile);
}

test("Products Studio Assist form reviews create and edit suggestions inline without writing before Save", async ({ page, machine }) => {
  test.skip(process.platform === "win32", "POSIX fake CLI script used for browser agent E2E");
  const repo = machine.gitRepo("studio-assist-demo");
  fs.writeFileSync(
    path.join(repo, "README.md"),
    "# Checkout & Billing\n\nDeterministic checkout and invoicing services owned by commerce-team.\n",
  );
  fs.mkdirSync(path.join(repo, "kb", "billing"), { recursive: true });
  fs.writeFileSync(
    path.join(repo, "kb", "billing", "index.md"),
    '---\nokf_version: "0.3"\ntitle: Billing\n---\n# Billing\n',
  );
  const billingPath = path.join(repo, "kb", "billing", "product.md");
  const initialBilling = [
    "---",
    "type: Product",
    "title: Billing",
    'description: "Invoicing service."',
    "x-tier: silver",
    "x-meta:",
    "  nested: true",
    "---",
    "",
    "## Charter",
    "",
    "Billing charter.",
    "",
  ].join("\n");
  fs.writeFileSync(billingPath, initialBilling);
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "init studio assist repo");

  const binDir = path.join(machine.root, "assist-bin");
  const fakeHome = path.join(machine.root, "assist-home");
  const fakeXdg = path.join(machine.root, "assist-xdg");
  fs.mkdirSync(binDir, { recursive: true });
  fs.mkdirSync(fakeHome, { recursive: true });
  fs.mkdirSync(fakeXdg, { recursive: true });
  const userToml = '[agents]\nmcp_mode = "off"\nmax_mutation_policy = "read-only"\n';
  for (const cfgDir of [
    path.join(fakeXdg, "mission-control"),
    path.join(fakeHome, ".config", "mission-control"),
    path.join(fakeHome, "Library", "Application Support", "mission-control"),
  ]) {
    fs.mkdirSync(cfgDir, { recursive: true });
    fs.writeFileSync(path.join(cfgDir, "mission-control.toml"), userToml);
  }
  const createEnvelope = JSON.stringify({
    kind: "final",
    calls: [],
    final_answer: null,
    final_structured_json: JSON.stringify({
      suggestions: [
        {
          field: "Description",
          value: { TextValue: "Deterministic checkout service." },
          rationale: "Grounded in README.md.",
          source_ids: ["src-1"],
        },
        {
          field: "Owner",
          value: { TextValue: "commerce-team" },
          rationale: "Grounded in README.md.",
          source_ids: ["src-1"],
        },
        {
          field: "CharterPreamble",
          value: { TextValue: "Handles deterministic checkout flows." },
          rationale: "Grounded in README.md.",
          source_ids: ["src-1"],
        },
      ],
    }),
  });
  const editEnvelope = JSON.stringify({
    kind: "final",
    calls: [],
    final_answer: null,
    final_structured_json: JSON.stringify({
      suggestions: [
        {
          field: "Owner",
          value: { TextValue: "commerce-team" },
          rationale: "Grounded in README.md.",
          source_ids: ["src-1"],
        },
        {
          field: { CustomAttribute: { key: "x-tier" } },
          value: { TextValue: "gold" },
          rationale: "Requested scalar replacement.",
          source_ids: ["src-1"],
        },
      ],
    }),
  });
  const createResultLine = JSON.stringify({
    type: "result",
    subtype: "success",
    is_error: false,
    session_id: "ext-assist-1",
    result: "Suggestions ready.",
    structured_output: JSON.parse(createEnvelope),
    usage: { input_tokens: 20, output_tokens: 10 },
  });
  const editResultLine = JSON.stringify({
    type: "result",
    subtype: "success",
    is_error: false,
    session_id: "ext-assist-2",
    result: "Edit suggestions ready.",
    structured_output: JSON.parse(editEnvelope),
    usage: { input_tokens: 20, output_tokens: 10 },
  });
  const fakeClaude = path.join(binDir, "claude");
  const claudeScript = [
    "#!/bin/sh",
    'if [ "$1" = "--version" ]; then echo "claude 2.1.345-browser"; exit 0; fi',
    'if [ "$1" = "--help" ]; then',
    '  echo "Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages --worktree --permission-mode --effort"',
    "  exit 0",
    "fi",
    'STDIN_DATA="$(cat)"',
    'echo \'{"type":"system","subtype":"init","session_id":"ext-assist-1","cwd":"\'$(pwd)\'"}\'',
    'if printf "%s" "$STDIN_DATA" | grep -q "Mode: create"; then',
    "cat <<'MC_CREATE_EOF'",
    createResultLine,
    "MC_CREATE_EOF",
    "else",
    "cat <<'MC_EDIT_EOF'",
    editResultLine,
    "MC_EDIT_EOF",
    "fi",
    "",
  ].join("\n");
  fs.writeFileSync(fakeClaude, claudeScript, { mode: 0o755 });
  fs.writeFileSync(
    path.join(binDir, "codex"),
    [
      "#!/bin/sh",
      'if [ "$1" = "--version" ]; then echo "codex-cli 0.177.4"; exit 0; fi',
      'if [ "$1" = "exec" ] && [ "$2" = "--help" ]; then echo "--json -s -C --ignore-rules resume"; exit 0; fi',
      "exit 1",
      "",
    ].join("\n"),
    { mode: 0o755 },
  );
  machine.setEnv("PATH", `${binDir}${path.delimiter}${machine.env.PATH || "/usr/bin:/bin"}`);
  machine.setEnv("HOME", fakeHome);
  machine.setEnv("XDG_CONFIG_HOME", fakeXdg);

  machine.run("project", "add", repo);
  const projId = machine.projectId("studio-assist-demo");
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${projId}`);
  await stripItem(page, "Linked Data").click();

  // 1. Create flow: open New Product, fill Title, run Assist form, dismiss Owner, apply subset.
  await page.locator("#mc-products-new-btn").click();
  await page.getByRole("menuitem", { name: "New Product", exact: true }).click();
  await page.locator("#mc-studio-title").fill("Checkout");
  await page.locator("#mc-studio-assist-btn").click();
  await expect(page.locator("#mc-studio-assist-panel")).toBeVisible();
  await expect(page.locator("#mc-studio-assist-panel")).toContainText("Zero workspace files are modified");
  await expect(page.locator('#mc-studio-assist-panel [data-agent-brand="claude"]')).toBeVisible();

  // Studio composer parity: Custom… model disables submit while blank, clears effort for unknown model, Escape restores focus.
  await page.locator("#mc-assist-model").selectOption("__custom__");
  await expect(page.locator("#mc-assist-custom-model")).toBeVisible();
  await expect(page.locator("#mc-assist-submit")).toBeDisabled();
  await page.locator("#mc-assist-custom-model").fill("claude-custom-unlisted");
  await expect(page.locator("#mc-assist-effort")).toHaveCount(0);
  await expect(page.locator("#mc-assist-submit")).toBeEnabled();
  // Escape from custom model input closes panel, preserves draft Title, and restores focus to toggle.
  await page.locator("#mc-assist-custom-model").press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();
  await expect(page.locator("#mc-studio-title")).toHaveValue("Checkout");

  // Reopen, pick advertised model, and test Escape from prompt + Enter submission.
  await page.locator("#mc-studio-assist-btn").click();
  await expect(page.locator("#mc-studio-assist-panel")).toBeVisible();
  await page.locator("#mc-assist-model").selectOption("claude-sonnet-4-6");
  await expect(page.locator("#mc-assist-custom-model")).toHaveCount(0);
  await page.locator("#mc-assist-prompt").focus();
  await page.locator("#mc-assist-prompt").press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();

  // Escape from the model selector also closes the Assist panel and restores focus.
  await page.locator("#mc-studio-assist-btn").click();
  await expect(page.locator("#mc-assist-model")).toBeVisible();
  await page.locator("#mc-assist-model").focus();
  await page.keyboard.press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();

  // IME composing Enter and key-repeat Enter do NOT trigger submission; plain Enter does.
  await page.locator("#mc-studio-assist-btn").click();
  await expect(page.locator("#mc-assist-submit")).toBeEnabled();
  await page.locator("#mc-assist-prompt").focus();
  await page.locator("#mc-assist-prompt").evaluate((el) => {
    el.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", isComposing: true, bubbles: true, cancelable: true }));
    el.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", repeat: true, bubbles: true, cancelable: true }));
  });
  await expect(page.locator("#mc-assist-submit")).toBeVisible();
  await page.locator("#mc-assist-prompt").press("Enter");

  // Inline cards appear for Description, Owner, and CharterPreamble.
  await expect(page.locator('[data-assist-suggestion-field="description"]')).toBeVisible();
  await expect(page.locator('[data-assist-suggestion-field="owner"]')).toBeVisible();
  await page.locator("#mc-assist-dismiss-owner").click();
  await expect(page.locator('[data-assist-suggestion-field="owner"]')).toBeHidden();
  await page.locator("#mc-assist-apply-selected").click();

  // Draft updated in memory only (Owner stays blank; disk untouched until Create Product!).
  await expect(page.locator("#mc-studio-description")).toHaveValue("Deterministic checkout service.");
  await expect(page.locator("#mc-studio-owner")).toHaveValue("");
  await expect(page.locator("#mc-studio-charter-preamble")).toHaveValue("Handles deterministic checkout flows.");
  const checkoutPath = path.join(repo, "kb", "checkout", "product.md");
  expect(fs.existsSync(checkoutPath)).toBe(false);
  expect(fs.existsSync(path.join(repo, "kb", "products", "checkout", "product.md"))).toBe(false);

  // OKF Markdown preview tab works independently before Save.
  await page.locator("#mc-studio-tab-markdown").click();
  await expect(page.locator("main")).toContainText("kb/checkout:/product.md");
  await expect(page.locator("main")).toContainText("Deterministic checkout service.");
  await expect(page.locator("main")).toContainText("Handles deterministic checkout flows.");
  await page.locator("#mc-studio-tab-form").click();

  // Explicit Save persists the new product.
  await page.locator("#mc-studio-save").click();
  await expect(page.locator("#mc-studio-save")).toBeHidden();
  expect(fs.existsSync(checkoutPath)).toBe(true);

  // 3. Edit flow Escape check from sibling inline suggestion card before apply:
  // open Billing, run Assist form, verify Escape from inline suggestion dismisses panel and restores focus.
  await page.getByRole("button", { name: /Billing/ }).first().click();
  await page.getByRole("button", { name: "Edit", exact: true }).click();
  await page.locator("#mc-studio-assist-btn").click();
  await expect(page.locator('[data-assist-replace-field="attr-x-tier"]')).toBeVisible();
  await expect(page.locator('[data-assist-replace-field="attr-x-meta"]')).toHaveCount(0);
  await page.locator('[data-assist-replace-field="attr-x-tier"] input[type="checkbox"]').check();
  await page.locator("#mc-assist-submit").click();
  await expect(page.locator('[data-assist-suggestion-field="owner"]')).toBeVisible();
  await expect(page.locator('[data-assist-suggestion-field="attr-x-tier"]')).toBeVisible();
  await page.locator("#mc-assist-apply-selected").click();
  await expect(page.locator("#mc-studio-owner")).toHaveValue("commerce-team");
  // Disk STILL untouched until explicit Save!
  expect(fs.readFileSync(billingPath, "utf8")).toBe(initialBilling);
  await page.locator("#mc-studio-save").click();
  await expect(page.locator("#mc-studio-save")).toBeHidden();
  const savedBilling = fs.readFileSync(billingPath, "utf8");
  expect(savedBilling).toContain("owner: commerce-team");
  expect(savedBilling).toContain("x-tier: gold");
  expect(savedBilling).toContain("nested: true");

  // Verify Escape from terminal notice AND from a sibling inline suggestion card closes Assist panel, restores focus, and preserves unsaved draft edits.
  await page.getByRole("button", { name: /Billing/ }).first().click();
  await page.getByRole("button", { name: "Edit", exact: true }).click();
  await page.locator("#mc-studio-owner").fill("temp-owner");
  await page.locator("#mc-studio-assist-btn").click();
  await page.locator('[data-assist-replace-field="owner"] input[type="checkbox"]').check();
  await page.locator("#mc-assist-submit").click();
  await expect(page.locator("#mc-studio-assist-panel").getByRole("button", { name: "Start again" })).toBeVisible();
  await page.locator("#mc-studio-assist-panel").getByRole("button", { name: "Start again" }).focus();
  await page.keyboard.press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();

  await page.locator("#mc-studio-assist-btn").click();
  await page.locator('[data-assist-replace-field="attr-x-tier"] input[type="checkbox"]').check();
  await page.locator("#mc-assist-prompt").focus();
  await page.locator("#mc-assist-prompt").press("Control+Enter");
  const reviewApplyBtn = page.locator("#mc-assist-apply-selected");
  await expect(reviewApplyBtn).toBeVisible();
  await reviewApplyBtn.focus();
  await page.keyboard.press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();

  await page.locator("#mc-studio-assist-btn").click();
  await page.locator('[data-assist-replace-field="attr-x-tier"] input[type="checkbox"]').check();
  await page.locator("#mc-assist-submit").click();
  const inlineOwnerCb = page.locator('[data-assist-suggestion-field="owner"] input[type="checkbox"]');
  await expect(inlineOwnerCb).toBeVisible();
  await inlineOwnerCb.focus();
  await inlineOwnerCb.press("Escape");
  await expect(page.locator("#mc-studio-assist-panel")).toHaveCount(0);
  await expect(page.locator("#mc-studio-assist-btn")).toBeFocused();
  await expect(page.locator("#mc-studio-owner")).toHaveValue("temp-owner");

  // 4. Sessions view shows distinct target_label values, provenance pills on list + transcript, and >= 4.5:1 contrast across all 36 scheme, appearance and contrast combos.
  await stripItem(page, "Agents").click();
  const createCard = page.locator(".mc-agent-session-card", { hasText: "New Product" }).first();
  const editCard = page.locator(".mc-agent-session-card", { hasText: "Edit Product:" }).first();
  await expect(createCard).toBeVisible();
  await expect(editCard).toBeVisible();
  await expect(createCard).not.toContainText("Checkout");
  await expect(createCard.locator('[data-provenance-context="fresh"]')).toContainText("Fresh context");
  await expect(createCard.locator('[data-provenance-model="claude-sonnet-4-6"]')).toContainText("Sonnet 4.6");
  await expect(createCard).not.toContainText("host:fresh:");

  await createCard.click();
  await expect(page.locator('[data-assist-history-only="true"]')).toBeVisible();
  await expect(page.locator(".mc-agent-followup")).toHaveCount(0);
  await expect(page.locator("[data-agent-apply-proposal]")).toHaveCount(0);
  await expect(page.locator('.mc-agent-session-bar-meta [data-provenance-context="fresh"]')).toContainText("Fresh context");
  await expect(page.locator('.mc-agent-session-bar-meta [data-provenance-model="claude-sonnet-4-6"]')).toContainText("Sonnet 4.6");
  await expect(page.locator(".mc-agent-session-bar-meta")).not.toContainText("host:fresh:");

  // Measure rendered WCAG contrast >= 4.5:1 on provenance pills across all 36 scheme, appearance and contrast (selected, normal, hover, transcript header).
  for (const scheme of ["moonrockz","minimal","halloween","cobalt","emerald","monokai","github","vs-code","claude-code"]) {
    for (const contrast of ["standard","high"]) {
      await page.locator(".mc-shell-root").evaluate((el, value) => el.setAttribute("data-contrast", value), contrast);
      for (const appearance of ["light", "dark"]) {
        await page.evaluate(({ s, a }) => {
          const root = document.querySelector(".mc-shell-root");
          root.setAttribute("data-scheme", s);
          root.setAttribute("data-appearance", a);
        }, { s: scheme, a: appearance });
        await editCard.hover();
        const ratios = await page.evaluate(() => {
          const parseRgba = (css) => {
            const m = css.match(/rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([0-9.]+))?\)/);
            if (!m) return [0, 0, 0, 1];
            return [Number(m[1]), Number(m[2]), Number(m[3]), m[4] === undefined ? 1 : Number(m[4])];
          };
          const composite = (fg, bg) => {
            const a = fg[3];
            return [
              fg[0] * a + bg[0] * (1 - a),
              fg[1] * a + bg[1] * (1 - a),
              fg[2] * a + bg[2] * (1 - a),
              1,
            ];
          };
          const effectiveBg = (el) => {
            const stack = [];
            let cur = el;
            while (cur && cur.nodeType === 1) {
              stack.push(parseRgba(getComputedStyle(cur).backgroundColor));
              cur = cur.parentElement;
            }
            let bg = [255, 255, 255, 1];
            for (let i = stack.length - 1; i >= 0; i--) {
              bg = composite(stack[i], bg);
            }
            return bg;
          };
          const lum = (rgb) => {
            const ch = rgb.slice(0, 3).map((v) => {
              const s = v / 255;
              return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
            });
            return 0.2126 * ch[0] + 0.7152 * ch[1] + 0.0722 * ch[2];
          };
          const pills = Array.from(document.querySelectorAll(".mc-agent-provenance-pill"));
          return pills.map((el) => {
            const bg = effectiveBg(el);
            const fg = composite(parseRgba(getComputedStyle(el).color), bg);
            const l1 = lum(fg);
            const l2 = lum(bg);
            return {
              text: el.textContent.trim(),
              ratio: (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05),
            };
          });
        });
        expect(ratios.length).toBeGreaterThanOrEqual(4);
        for (const r of ratios) {
          expect(r.ratio, `${scheme}/${appearance}/${contrast} pill "${r.text}" contrast`).toBeGreaterThanOrEqual(4.5);
        }
      }
    }
  }
});

test("Today perspectives, connected work, Products Capabilities, policy card, Back focus return, and 390px layout", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("mission-control.toml", [
    "[policy.baseline]",
    'scheme = "impact-v1"',
    'minimum_assurance = "separate-actors"',
    "",
    "[work]",
    "github_assignments = false",
    'jira_fixture = "fixtures/jira.json"',
    'actor = "ada"',
    "",
  ].join("\n"));
  writeRel("fixtures/jira.json", JSON.stringify({
    items: [
      {
        id: "NW-42",
        title: "Connect risk policy card",
        summary: "Expose inherited assurance tiers and shared components on Today and Products.",
        kind: "task",
        status: "in_progress",
        assignee: "ada",
        activity: "implement",
        revision: "rev-42",
        updated_at: "2026-12-12T15:00:00Z",
        product_path: "/products/billing/product.md",
        component_path: "/shared/policy-engine.md",
        capability_path: "/capabilities/policy-review.md",
        linked_documents: ["kb/docs/policy-prd.md"],
      },
      {
        id: "NW-54",
        title: "Check billing exports",
        summary: "Verify totals on each statement.",
        status: "open",
        assignee: "ada",
        url: "https://jira.example.test/browse/NW-54",
      },
      {
        id: "NW-99",
        title: "Unassigned colleague task",
        assignee: "bob",
      },
    ],
  }, null, 2));
  writeRel("kb/index.md", '---\nokf_version: "0.3"\ntitle: Northwind Catalog\n---\n\n# Northwind Catalog\n');
  writeRel("kb/suite.md", [
    "---",
    "type: Product Suite",
    "title: Northwind Suite",
    "products: [/products/billing/product.md]",
    "risk_policy:",
    "  status: proposed",
    "  scheme: impact-v1",
    "  minimum-assurance:",
    "    local: 1",
    "    shared: 2",
    "    critical: 3",
    "---",
    "",
    "# Northwind Suite",
    "",
    "## Charter",
    "",
    "Shared platform suite for Northwind products.",
    "",
  ].join("\n"));
  writeRel("kb/shared/policy-engine.md", [
    "---",
    "type: Component",
    "title: Policy Engine",
    "suite: /suite.md",
    "source_paths: [pkgs/policy]",
    "risk_classification:",
    "  scheme: impact-v1",
    "  category: shared",
    "  reason: Shared across products",
    "---",
    "",
    "# Policy Engine",
    "",
    "Evaluates inherited risk policies.",
    "",
  ].join("\n"));
  writeRel("kb/products/billing/product.md", [
    "---",
    "type: Product",
    "title: Billing",
    "suite: /suite.md",
    "source_paths: [apps/billing]",
    "---",
    "",
    "# Billing",
    "",
    "## Charter",
    "",
    "Billing workspace product.",
    "",
  ].join("\n"));
  writeRel("kb/products/billing/api.md", [
    "---",
    "type: Component",
    "title: Billing API",
    "product: /products/billing/product.md",
    "kind: service",
    "source_paths: [apps/billing/api]",
    "---",
    "",
    "# Billing API",
    "",
    "Billing API service.",
    "",
  ].join("\n"));
  writeRel("kb/capabilities/policy-review.md", [
    "---",
    "type: Capability",
    "title: Review risk policy",
    "availability: proposed",
    "components: [/shared/policy-engine.md, /products/billing/api.md]",
    "source_paths: [pkgs/policy]",
    "---",
    "",
    "# Review risk policy",
    "",
    "Inspect inherited assurance tiers and obligations before shipping changes.",
    "",
  ].join("\n"));
  writeRel("kb/docs/policy-prd.md", [
    "---",
    "title: Policy Review PRD",
    "type: PRD",
    "---",
    "",
    "# Policy Review PRD",
    "",
    "Requirements for inherited risk policy review.",
    "",
  ].join("\n"));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Seed Northwind catalog and work fixture");
  machine.run("project", "add", repo);

  const link = machine.run("web", "--no-open");
  await open(page, link, "#/home");

  const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
  await expect(sidebar).toHaveCount(0);
  await expect(page.getByRole("tab", { name: /^My reviews/ })).toBeVisible();


  const main = page.getByRole("main");
  const workBtn = main.locator('[data-today-id="NW-42"]');
  const other = main.locator('[data-today-id="NW-54"]');
  const detail = main.getByRole("region", { name: "Focused work" });
  await expect(workBtn).toHaveAttribute("aria-pressed", "true");
  await expect(main.getByText("Unassigned colleague task")).toHaveCount(0);
  await expect(detail.getByRole("heading")).toHaveText("Connect risk policy card");
  await expect(detail.locator(".mc-today-resource .mc-today-subtitle")).toHaveText(["Product", "Capability", "Component", "Document"]);
  await expect(detail.getByRole("button", { name: "View capability" })).toBeVisible();
  await expect(main.getByRole("tab", { name: "Engineer", exact: true })).toHaveCount(0);
  // The selected action owns its detail, even when another action follows.
  const detailFor = row => row.locator("..").getByRole("region", { name: "Focused work" });
  const expectInlineDetail = async () => {
    await expect(detailFor(workBtn)).toHaveCount(1);
    // Take all three measurements in the same frame while focus scrolls into view.
    const positions = await workBtn.evaluate(button => {
      const panel = button.parentElement.querySelector('[aria-label="Focused work"]').getBoundingClientRect();
      return {
        selectedEnd: button.getBoundingClientRect().bottom,
        start: panel.top,
        end: panel.bottom,
        next: document.querySelector('[data-today-id="NW-54"]').getBoundingClientRect().top,
      };
    });
    expect(positions.start).toBeGreaterThanOrEqual(positions.selectedEnd - 1);
    expect(positions.end).toBeLessThanOrEqual(positions.next + 1);
  };
  await expectInlineDetail();
  await other.focus();
  await expect(other).toBeInViewport();
  await other.press("Enter");
  await expect(other).toBeFocused();
  await expect(other).toBeInViewport();
  await expect(detail).toContainText("Verify totals on each statement.");
  await expect(detail.getByRole("link", { name: "Open in Jira · NW-54" })).toHaveAttribute("href", "https://jira.example.test/browse/NW-54");
  await workBtn.click();
  await switchToArchitect(page);
  await title(page, "Are our implementations consistent with our architecture?");
  await expect(workBtn).toHaveAttribute("aria-pressed", "true");
  await expect(detail).toContainText("NW-42");
  await expect(detail.getByRole("button", { name: "View component" })).toBeVisible();

  // Navigate to Products Capabilities and inspect Policy & Applicability.
  await detail.getByRole("button", { name: /^Open Capability/ }).click();
  await expect(main.getByRole("heading", { name: "Review risk policy" })).toBeVisible();
  await expect(main.getByText("proposed", { exact: true }).first()).toBeVisible();
  await expect(main.getByText("pkgs/policy").first()).toBeVisible();
  await expect(main.getByText("Policy & Applicability")).toBeVisible();
  await expect(main.getByText("Proposed: Independent review (Tier 2)")).toBeVisible();
  const backBtn = main.getByRole("button", { name: "< Back · NW-42 in focus" });
  await expect(backBtn).toBeVisible();

  // Return to Today via `< Back · NW-42 in focus` and verify focus restoration.
  await backBtn.click();
  await expect(detail).toContainText("NW-42");
  await expect(workBtn).toBeFocused();

  for (const [kind, heading] of [["Product", "Billing"], ["Component", "Policy Engine"]]) {
    await detail.getByRole("button", { name: new RegExp("^Open " + kind + " ·") }).press("Enter");
    // A suite component is shown on its owning suite, with a policy region of its own.
    if (kind === "Component") {
      await expect(main.getByRole("region", { name: `Policy · ${heading}` })).toBeVisible();
    } else {
      await expect(main.getByRole("heading", { name: heading, exact: true })).toBeVisible();
    }
    await backBtn.press("Enter");
    await expect(workBtn).toBeFocused();
    await expect(workBtn).toBeInViewport();
  }

  // Open linked PRD directly in Knowledge with zero delivery runs.
  await main.getByRole("button", { name: "Open Document · Policy PRD · kb/docs/policy-prd.md" }).click();
  await expect(main.getByText("Policy Review PRD").first()).toBeVisible();
  await expect(main.getByRole("button", { name: "< Back · NW-42 in focus" })).toBeVisible();

  // Verify Products Catalog shows Shared components separately and Contributing capabilities,
  // and switch Catalog <-> Capabilities via keyboard ArrowLeft/ArrowRight with roving focus.
  await stripItem(page, "Linked Data").click();
  const capTab = main.getByRole("tab", { name: "Capabilities", exact: true }).first();
  await capTab.focus();
  await page.keyboard.press("ArrowLeft");
  await expect(main.getByRole("tab", { name: "Catalog", exact: true }).first()).toHaveAttribute("aria-selected", "true");
  await expect.poll(() => page.evaluate(() => document.activeElement && document.activeElement.id)).toBe("mc-prod-mode-catalog");
  await sidebar.getByRole("button", { name: /^Billing/ }).click();
  await expect(main.getByText("Shared components (1)")).toBeVisible();
  await expect(main.getByRole("button", { name: "Policy Engine (shared)" })).toBeVisible();
  await expect(main.getByText("Contributing capabilities (1)")).toBeVisible();

  // Verify 390px mobile layout on Today has no horizontal page overflow.
  await stripItem(page, "Home").click();
  await page.setViewportSize({ width: 390, height: 844 });
  await expect(page.getByRole("button", { name: "Show the project list" })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Find…" })).toBeVisible();
  await title(page, "Are our implementations consistent with our architecture?");
  await workBtn.press("Enter");
  // NW-42 is already expanded. Wait for its post-render focus before sending Enter to NW-54.
  await expect(detailFor(workBtn)).toBeFocused();
  await expectInlineDetail();
  await other.press("Enter");
  await expect(other).toHaveAttribute("aria-pressed", "true");
  await expect(detailFor(other)).toHaveCount(1);
  await expect(detailFor(other)).toBeFocused();
  await expect(detailFor(other)).toBeInViewport({ ratio: 0.8 });
  expect(await other.evaluate(row => row.parentElement.querySelector('[aria-label="Focused work"]').getBoundingClientRect().top >= row.getBoundingClientRect().bottom - 1)).toBe(true);
  expect(await main.locator(".mc-today").evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(2);
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(overflow).toBeLessThanOrEqual(2);
});

// The choices reply can move the controls after the editor first takes focus.
async function openMappingEditor(main) {
  await main.locator("#mc-map-edit").press("Enter");
  await expect(main.getByLabel("Add by address")).toBeFocused();
  await expect(main.getByText("Reading available milestones…", { exact: true })).toHaveCount(0);
}

test("Delivery refreshes mapped work and keeps earlier facts after a failed read", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind");
  const kb = path.join(repo, "kb");
  fs.mkdirSync(kb, { recursive: true });
  fs.writeFileSync(path.join(kb, "index.md"), '---\nokf_version: "0.3"\ntitle: Northwind\n---\n');
  fs.writeFileSync(path.join(kb, "2027.md"), [
    "---", "type: Roadmap", "title: Billing 2027", "owner: Product team", "milestones:",
    "  - milestone: /invoice.md", "    confidence: high",
    "  - milestone: /statements.md", "    confidence: medium", "---", "",
  ].join("\n"));
  for (const [id, title, target] of [["invoice", "Invoice corrections", "2027-03"], ["statements", "Accessible statements", "2027-06"]]) {
    fs.writeFileSync(path.join(kb, id + ".md"), [
      "---", "type: Milestone", "title: " + title, "id: " + id, "owner: Billing team", "target: " + target,
      "description: Let customers check corrections.",
      ...(id === "invoice" ? ["maps_to: https://github.com/acme/billing/milestone/7"] : []),
      "---", "", "## Conditions", "", "- Customers can review each change to their bill.", "",
    ].join("\n"));
  }
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add the billing roadmap");
  const bin = machine.folder("milestone-tools");
  const home = machine.folder("milestone-home");
  const tools = isolateProviderHome(machine, home);
  const exe = path.join(bin, process.platform === "win32" ? "gh.exe" : "gh");
  const build = spawnSync("bun", ["build", "--compile", "--no-compile-autoload-dotenv", "--no-compile-autoload-bunfig",
    path.join(__dirname, "fixtures", "milestone.js"), "--outfile", exe],
    { cwd: home, env: { HOME: home, USERPROFILE: home, PATH: process.env.PATH, SystemRoot: process.env.SystemRoot },
      windowsHide: true, encoding: "utf8", timeout: 30000 });
  if (build.status !== 0) throw new Error("Cannot build offline GitHub fixture. " + build.stderr);
  machine.setEnv("PATH", [bin, ...tools].join(path.delimiter));
  const answer = mode => fs.writeFileSync(path.join(bin, "answer"), mode);
  answer("initial");
  machine.run("project", "add", repo);
  await open(page, machine.run("web", "--no-open"), "#/home");
  await stripItem(page, "Delivery").click();
  const main = page.getByRole("main");
  const step = main.locator(".mc-plan-step").first();
  await expect(step.locator("summary")).toContainText("1 of 2 items closed");
  await expect(step.locator("summary")).toContainText("1 pull request, all merged");
  await expect(step.locator("summary")).not.toContainText("Reached");
  await step.locator("summary").press("Enter");
  await expect(step).toContainText("Edit the address");
  await step.getByRole("button", { name: /View/ }).press("Enter");
  await title(page, "Invoice corrections");
  const rows = main.locator(".mc-attached-row");
  await expect(rows).toHaveCount(2);
  await main.getByRole("button", { name: "Open 1", exact: true }).click();
  await expect(rows).toHaveCount(1);
  await main.getByRole("button", { name: "Pull requests 1", exact: true }).click();
  await expect(rows).toContainText("Add a correction form");
  await main.getByRole("button", { name: "Work items 2", exact: true }).click();
  answer("updated");
  await page.locator("#mc-roadmap-refresh").click();
  await expect(main).toContainText("Edit the postal code");
  answer("offline");
  await page.locator("#mc-roadmap-refresh").click();
  await expect(main).toContainText("GitHub did not answer");
  await expect(main).toContainText("Edit the postal code");
  await expect(rows).toHaveCount(2);

  // The server uses only this fixture. A real account must never reach confirmation.
  answer("initial");
  const file = path.join(kb, "invoice.md");
  const original = fs.readFileSync(file, "utf8");
  const receipt = path.join(bin, "created.json");
  await openMappingEditor(main);
  await main.getByRole("button", { name: "Create a GitHub milestone" }).press("Enter");
  await expect(main.locator("#mc-create-repo")).toBeFocused();
  await main.locator("#mc-create-repo").fill("acme/billing");
  const review = main.getByRole("button", { name: "Review", exact: true });
  await expect(review).toBeEnabled();
  await expect(main.locator("#mc-create-title")).toHaveValue("Invoice corrections");
  await expect(main.getByLabel("Description (optional)")).toHaveValue("Let customers check corrections.");
  await expect(main.locator("#mc-create-due")).toHaveValue("2027-03");
  const dayHint = main.getByText("Choose a day in this month or clear the date.", { exact: true });
  await expect(dayHint).toBeVisible();
  await main.locator("#mc-create-due").fill("2027-03-10");
  await expect(dayHint).toHaveCount(0);
  await review.press("Enter");
  await expect(main).toContainText("Create an open milestone in acme/billing as billing-fixture.");
  expect(fs.existsSync(receipt)).toBe(false);
  await main.getByRole("button", { name: "Create on GitHub" }).press("Enter");
  const url = "https://github.com/acme/billing/milestone/8";
  await expect(main.getByLabel("Add by address")).toHaveValue(url);
  expect(JSON.parse(fs.readFileSync(receipt, "utf8"))).toEqual({
    title: "Invoice corrections", description: "Let customers check corrections.",
    due_on: "2027-03-10T00:00:00Z", state: "open",
  });
  expect(fs.readFileSync(file, "utf8")).toBe(original);
  await main.getByRole("button", { name: "Preview changes" }).press("Enter");
  await main.getByRole("button", { name: "Save mapping" }).press("Enter");
  await expect(main.locator("#mc-map-edit")).toBeVisible();
  expect(fs.readFileSync(file, "utf8")).toContain(url);

  answer("cli");
  const args = ["planning", "create-github", "statements", "--repo", "acme/billing", "--due", "2027-06-05"];
  const preview = machine.runIn(repo, ...args);
  expect(preview.stderr).toBe("");
  expect(preview.stdout).toContain("as billing-fixture");
  expect(preview.stdout).toContain("Accessible statements");
  const token = preview.stdout.match(/--confirm=\S+/)[0];
  const cliReceipt = path.join(bin, "cli-created.json");
  expect(fs.existsSync(cliReceipt)).toBe(false);
  const confirmation = machine.runIn(repo, ...args, token);
  expect(confirmation.stdout).toContain("planning map statements https://github.com/acme/billing/milestone/9");
  expect(JSON.parse(fs.readFileSync(cliReceipt, "utf8"))).toEqual({
    title: "Accessible statements", description: "Let customers check corrections.",
    due_on: "2027-06-05T00:00:00Z", state: "open",
  });
  expect(fs.readFileSync(path.join(kb, "statements.md"), "utf8")).not.toContain("maps_to");
});

test("Delivery opens a shared milestone from either roadmap and lists independent milestones", async ({ page, machine }) => {
  const repo = machine.gitRepo("billing");
  const kb = path.join(repo, "kb");
  fs.mkdirSync(kb, { recursive: true });
  fs.writeFileSync(path.join(kb, "index.md"), '---\nokf_version: "0.3"\ntitle: Billing\n---\n');
  for (const [name, title] of [["invoice", "Invoice corrections"], ["statements", "Accessible statements"]]) {
    fs.writeFileSync(path.join(kb, name + ".md"), [
      "---", "type: Milestone", "title: " + title, "id: " + name, "owner: Billing team",
      "---", "", "## Conditions", "", "- Customers can use it.", "",
    ].join("\n"));
  }
  for (const [name, confidence] of [["Billing", "high"], ["Support", "medium"]]) {
    fs.writeFileSync(path.join(kb, name + ".md"), [
      "---", "type: Roadmap", "title: " + name, "owner: Billing team", "milestones:",
      "  - milestone: /invoice.md", "    confidence: " + confidence, "---", "",
    ].join("\n"));
  }
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add roadmaps");
  machine.run("project", "add", repo);
  await open(page, machine.run("web", "--no-open"), "#/home");
  await stripItem(page, "Delivery").click();
  const main = page.getByRole("main");
  const road = name => main.locator(".mc-plan-group").filter({ has: page.locator("summary strong", { hasText: new RegExp("^" + name + "$") }) });
  const invoice = name => road(name).locator(".mc-plan-step summary");
  await expect(road("Billing")).toBeVisible();
  await expect(road("Support")).toBeVisible();
  if (!await invoice("Support").isVisible()) await road("Support").locator(":scope > summary").press("Enter");
  await expect(invoice("Support")).toContainText("medium confidence");
  await invoice("Support").press("Enter");
  await road("Support").getByRole("button", { name: "View milestone" }).press("Enter");
  await expect(page.locator("#mc-delivery-milestone-title")).toBeFocused();
  await expect(main.locator(".mc-plan-picks button")).toHaveCount(2);
  // An unrecognized platform needs no network calls. The document is changed
  // only by Save, and both roadmaps refer to this one mapping.
  const file = path.join(kb, "invoice.md");
  const original = fs.readFileSync(file, "utf8");
  const address = "https://tracker.example/versions/12";
  const edit = main.locator("#mc-map-edit");
  const input = main.getByLabel("Add by address");
  const create = main.getByRole("button", { name: "Create a GitHub milestone" });
  const preview = main.getByRole("button", { name: "Preview changes" });
  const save = main.getByRole("button", { name: "Save mapping" });
  const diff = main.locator('[role="status"] pre');
  await expect(edit).toHaveText("Map this milestone");
  await expect(main).not.toContainText("GitHub");
  for (const commit of [false, true]) {
    await openMappingEditor(main);
    await expect(create).toBeVisible();
    await input.fill(address);
    // The address removes the creation option and can replace the Preview button.
    await expect(create).toHaveCount(0);
    await expect(save).toHaveCount(0);
    await preview.press("Enter");
    await expect(diff).toContainText("+ maps_to:");
    await expect(diff).toContainText(address);
    expect(fs.readFileSync(file, "utf8")).toBe(original);
    if (commit) {
      await save.press("Enter");
    } else {
      await main.getByRole("button", { name: "Cancel", exact: true }).press("Enter");
      await expect(edit).toBeFocused();
      expect(fs.readFileSync(file, "utf8")).toBe(original);
    }
  }
  await expect(main.getByRole("link", { name: address })).toBeVisible();
  await expect(main).toContainText("cannot count work from this platform");
  expect(fs.readFileSync(file, "utf8")).toContain(address);
  await openMappingEditor(main);
  await main.getByRole("checkbox", { name: /Current mapping/ }).uncheck();
  await preview.press("Enter");
  await expect(diff).toContainText("- maps_to:");
  await save.press("Enter");
  await expect(edit).toHaveText("Map this milestone");
  expect(fs.readFileSync(file, "utf8")).toBe(original);
  await main.getByRole("button", { name: "Billing", exact: true }).press("Enter");
  await expect(invoice("Billing")).toBeFocused();
  await expect(invoice("Billing")).toContainText("high confidence");
  await page.setViewportSize({ width: 390, height: 844 });
  await page.locator("#mc-delivery-milestones").click();
  await main.getByLabel("Choose a milestone").selectOption({ label: "Accessible statements" });
  await title(page, "Accessible statements");
  await expect(main).toContainText("On no roadmap");
  expect(await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)).toBeLessThanOrEqual(2);
});

test("the Roadmap view links work, takes suggestions of an agent and records a result", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("kb/index.md", '---\nokf_version: "0.3"\ntitle: Northwind\n---\n\n# Northwind\n');
  writeRel("kb/plans/2027.md", [
    "---",
    "type: Roadmap",
    "title: Billing 2027",
    "owner: Product team",
    "milestones:",
    "  - milestone: /plans/risk.md",
    "    confidence: high",
    "  - milestone: /plans/onboarding.md",
    "    confidence: low",
    "---",
    "",
  ].join("\n"));
  const milestone = (title, id, target, condition) => [
    "---",
    "type: Milestone",
    `title: ${title}`,
    `id: ${id}`,
    "owner: Risk team",
    `target: ${target}`,
    "---",
    "",
    "## Conditions",
    "",
    `- ${condition}`,
    "",
  ].join("\n");
  writeRel("kb/plans/risk.md", milestone("Traceable risk decisions", "traceable-risk", "2020-01", "Each decision has a reason."));
  writeRel("kb/plans/onboarding.md", milestone("Self-serve onboarding", "onboarding", "2999-06", "A customer starts with no call."));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add the plan");

  const replyFile = compileProvider(machine, "roadmap-agent.js") + ".reply";
  const suggestions = [
    { work: "effort:Campaign:CAMPAIGN", reason: "It removes the call.", sources: ["the campaign"] },
    { work: "effort:Campaign:invented", reason: "It is not in the list.", sources: [] },
  ];
  machine.run("project", "add", repo);
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${machine.projectId("northwind")}`);
  await title(page, "northwind");
  await openPalette(page);
  await palette(page).fill("Delivery: Roadmaps");
  await page.keyboard.press("Enter");
  const main = page.getByRole("main");
  const at = id => page.locator(`[id="${id}"]`);

  // 1. The plan is in the order of the document. The status has a word, and each milestone without
  // work has the way to link some.
  const billing = main.locator(".mc-plan-group > summary").filter({ hasText: "Billing 2027" });
  await expect(billing).toBeVisible();
  await expect(main.locator(".mc-rm-track .mc-rm-row").nth(0)).toContainText("Traceable risk decisions");
  await expect(main.locator(".mc-rm-track .mc-rm-row").nth(0)).toContainText("Overdue");
  await expect(main.locator(".mc-rm-track .mc-rm-row").nth(1)).toContainText("Self-serve onboarding");
  await expect(main.locator(".mc-rm-track .mc-rm-row").nth(1)).toContainText("No work linked");

  // 2. A new campaign becomes the work of the first milestone, with the keyboard only.
  const steps = main.locator(".mc-rm-track .mc-plan-step");
  await steps.nth(0).locator("summary").press("Enter");
  await steps.nth(0).getByRole("button", { name: "View milestone" }).press("Enter");
  await title(page, "Traceable risk decisions");
  await at("mc-rm-link").press("Enter");
  await expect(at("mc-rm-work-search")).toBeFocused();
  await main.getByRole("button", { name: "New campaign…" }).press("Enter");
  await expect(at("mc-rm-campaign")).toBeFocused();
  await page.keyboard.type("Decision log");
  await expect(at("mc-rm-links-save")).toBeEnabled();
  // A link without a reason is refused, and the selection stays.
  const why = await at("mc-rm-why").inputValue();
  await at("mc-rm-why").fill("");
  await at("mc-rm-links-save").press("Enter");
  await expect(main.getByRole("alert")).toContainText("Say in one sentence why");
  await expect(at("mc-rm-campaign")).toHaveValue("Decision log");
  await at("mc-rm-why").fill(why);
  await at("mc-rm-links-save").press("Enter");
  await expect(main).toContainText("1 link added.");
  await expect(main.locator(".mc-rm-efforts")).toContainText("Decision log");

  // 3. Undo removes the link, and the campaign stays for a later link.
  await expect(at("mc-rm-undo")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(main).toContainText("The links are as they were before.");
  await expect(main).toContainText("No work is linked");
  await expect(at("mc-rm-link")).toBeFocused();

  // 4. A document opens, and Back shows the same milestone.
  await main.getByRole("button", { name: "Open document" }).click();
  await expect(main.getByText("risk.md").first()).toBeVisible();
  await expect(at("mc-rm-back")).toHaveCount(0);
  await page.getByRole("button", { name: "Navigate Back" }).click();
  await expect(at("mc-rm-back")).toBeVisible();
  await title(page, "Traceable risk decisions");

  // 5. The result form needs a text. Then the milestone is reached, and the name of the person is there.
  await at("mc-rm-result").press("Enter");
  await expect(at("mc-rm-result-achieved")).toBeFocused();
  await at("mc-rm-result-save").press("Enter");
  await expect(main.getByRole("alert")).toContainText("Say how you checked the conditions.");
  await at("mc-rm-result-summary").fill("The audit of one month has a reason for each decision.");
  await at("mc-rm-result-save").press("Enter");
  await expect(main).toContainText("Reached");
  await expect(main).toContainText("test@example.com");
  await expect(main).toContainText("The audit of one month has a reason for each decision.");

  // 6. The agent of the second milestone suggests work. The server drops the work that the agent
  // invented, and only the person makes the link.
  await at("mc-rm-back").press("Enter");
  await expect(steps.nth(0).locator("summary")).toBeFocused();
  await expect(steps.nth(0).locator(".mc-rm-dot svg")).toBeVisible();
  await steps.nth(1).locator("summary").press("Enter");
  await steps.nth(1).getByRole("button", { name: "View milestone" }).press("Enter");
  await title(page, "Self-serve onboarding");
  await at("mc-rm-link").press("Enter");
  await expect(main.locator(".mc-rm-pick")).toContainText("Decision log");
  await main.getByRole("button", { name: "Cancel" }).press("Enter");
  const efforts = JSON.parse(
    machine.runIn(repo, "ledger", "links", "--format", "jsonl").stdout.split("\n").filter(Boolean)[0],
  );
  const campaign = JSON.stringify(efforts).match(/"effort_id":"([^"]+)"/)[1];
  fs.writeFileSync(replyFile, JSON.stringify({
    type: "result",
    subtype: "success",
    is_error: false,
    session_id: "ext-roadmap-1",
    result: `One campaign moves this milestone.\n\n\`\`\`links\n${JSON.stringify(suggestions).replace("CAMPAIGN", campaign)}\n\`\`\`\n`,
    usage: { input_tokens: 42, output_tokens: 18 },
  }) + "\n");
  await at("mc-rm-agent").press("Enter");
  const drawer = page.locator('[data-agent-drawer="open"]');
  await expect(drawer.locator("#mc-agent-composer-prompt")).toBeFocused();
  await expect(drawer).toContainText("Milestone: Self-serve onboarding");
  await expect(drawer).toContainText("Read-only");
  await drawer.locator('[data-agent-submit="start"]').click();
  await expect(drawer).toContainText("It removes the call.");
  await expect(drawer).toContainText("1 suggestion was removed");
  await expect(main).toContainText("No work is linked");
  await drawer.getByRole("button", { name: "Link Decision log", exact: true }).press("Enter");
  const undo = drawer.getByRole("button", { name: "Undo the link of Decision log" });
  await expect(undo).toBeFocused();
  await expect(main.locator(".mc-rm-efforts")).toContainText("Decision log");
  await undo.press("Enter");
  await expect(drawer.getByRole("button", { name: "Link Decision log", exact: true })).toBeFocused();
  await expect(main).toContainText("No work is linked");
  await page.keyboard.press("Escape");
  await expect(drawer).toBeHidden();

  // 7. A damaged record makes the work unknown, and nobody can write until it is good again.
  const streams = [];
  const find = folder => {
    for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
      const full = path.join(folder, entry.name);
      if (entry.isDirectory()) find(full);
      else if (/^g_links.*\.jsonl$/.test(entry.name)) streams.push(full);
    }
  };
  find(path.join(machine.instance, "workflow-ledger"));
  expect(streams).toHaveLength(1);
  const good = fs.readFileSync(streams[0], "utf8");
  const lines = good.split("\n");
  fs.writeFileSync(streams[0], [lines[0], lines[1].slice(0, 40), ...lines.slice(2)].join("\n"));
  await at("mc-roadmap-refresh").press("Enter");
  await expect(main).toContainText("The result is unknown.");
  await expect(main).toContainText("damaged");
  await expect(at("mc-rm-link")).toHaveCount(0);
  fs.writeFileSync(streams[0], good);
  await at("mc-roadmap-refresh").press("Enter");
  await expect(at("mc-rm-link")).toBeVisible();

  // 8. No part of the view is wider than a phone.
  await page.setViewportSize({ width: 390, height: 844 });
  const overflow = () => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(await overflow()).toBeLessThanOrEqual(2);
  await at("mc-rm-back").click();
  await expect(billing).toBeVisible();
  await expect(steps.nth(1).locator("summary")).toBeFocused();
  expect(await overflow()).toBeLessThanOrEqual(2);
});

test("Roadmap shows an automatic repair note with Undo after a lossless AUTO-1 restore", async ({ page, machine }) => {
  const remote = machine.bareGitRepo("northwind-auto-origin");
  const repo = machine.gitRepo("northwind-auto");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("mission-control.toml", [
    "[workflow_ledger]",
    "enabled = true",
    'branch = "workflow-ledger"',
    "",
  ].join("\n"));
  writeRel("kb/index.md", '---\nokf_version: "0.3"\ntitle: Northwind\n---\n\n# Northwind\n');
  writeRel("kb/plans/2027.md", [
    "---",
    "type: Roadmap",
    "title: Billing 2027",
    "owner: Product team",
    "milestones:",
    "  - milestone: /plans/risk.md",
    "    confidence: high",
    "---",
    "",
  ].join("\n"));
  writeRel("kb/plans/risk.md", [
    "---",
    "type: Milestone",
    "title: Traceable risk decisions",
    "id: traceable-risk",
    "owner: Risk team",
    "target: 2029-01",
    "---",
    "",
    "## Conditions",
    "",
    "- Each decision has a reason.",
    "",
  ].join("\n"));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add plan and ledger config");
  machine.git(repo, "remote", "add", "origin", remote);
  machine.git(repo, "push", "-u", "origin", "main");

  machine.run("project", "add", repo);
  const linkAdd = machine.runIn(
    repo,
    "ledger", "link", "l-pub-1",
    "--from", "work:bead-1",
    "--to", "milestone:traceable-risk",
    "--relation", "contributes-to",
    "--producer", "pm:alex",
    "--rationale", "Published work",
  );
  expect(linkAdd.status).toBe(0);
  const pubPreview = machine.runIn(repo, "ledger", "publish", "preview", "--format", "jsonl");
  expect(pubPreview.status).toBe(0);
  const digest = JSON.parse(pubPreview.stdout.split("\n").find(Boolean))["workflow.ledger_publication_preview"].selection_digest;
  expect(typeof digest).toBe("string");
  const pubConfirm = machine.runIn(repo, "ledger", "publish", "confirm", "--digest", digest);
  expect(pubConfirm.status).toBe(0);
  machine.run("stop");

  const streams = [];
  const findStreams = folder => {
    for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
      const full = path.join(folder, entry.name);
      if (entry.isDirectory()) findStreams(full);
      else if (/^g_links.*\.jsonl$/.test(entry.name)) streams.push(full);
    }
  };
  findStreams(path.join(machine.instance, "workflow-ledger"));
  expect(streams).toHaveLength(1);
  const good = fs.readFileSync(streams[0], "utf8");
  const firstLine = good.split("\n").find(Boolean);
  fs.writeFileSync(streams[0], `${firstLine.slice(0, 40)}\n`);

  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${machine.projectId("northwind-auto")}`);
  await openPalette(page);
  await palette(page).fill("Delivery: Roadmaps");
  await page.keyboard.press("Enter");
  const main = page.getByRole("main");
  const at = id => page.locator(`[id="${id}"]`);

  await expect(main).toContainText("Mission Control restored 1 damaged record from the shared records. Nothing was lost.");
  await expect(at("mc-rm-auto-undo")).toBeVisible();
  await expect(main).toContainText("1 work item");

  await at("mc-rm-auto-undo").click();
  await expect(main).toContainText("The automatic repair was undone. Each file has the bytes from before.");
  await expect(main).toContainText("The work and the results are unknown.");
  await expect(at("mc-rm-repair-open")).toBeVisible();
});

test("Repair records screen opens from Today and Roadmap, repairs with suggested choices, handles a changed file, undoes, fits a narrow window, and works with keyboard only", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind-repair");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("kb/index.md", '---\nokf_version: "0.3"\ntitle: Northwind\n---\n\n# Northwind\n');
  writeRel("kb/plans/2027.md", [
    "---",
    "type: Roadmap",
    "title: Billing 2027",
    "owner: Product team",
    "milestones:",
    "  - milestone: /plans/risk.md",
    "    confidence: high",
    "---",
    "",
  ].join("\n"));
  writeRel("kb/plans/risk.md", [
    "---",
    "type: Milestone",
    "title: Traceable risk decisions",
    "id: traceable-risk",
    "owner: Risk team",
    "target: 2029-01",
    "---",
    "",
    "## Conditions",
    "",
    "- Each decision has a reason.",
    "",
  ].join("\n"));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "add plan");

  machine.run("project", "add", repo);
  for (const n of [1, 2]) {
    const res = machine.runIn(
      repo,
      "ledger", "link", `l-${n}`,
      "--from", `work:bead-${n}`,
      "--to", "milestone:traceable-risk",
      "--relation", "contributes-to",
      "--producer", "pm:alex",
      "--rationale", `Work item ${n}`,
    );
    expect(res.status).toBe(0);
  }
  machine.run("stop");

  const streams = [];
  const findStreams = folder => {
    for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
      const full = path.join(folder, entry.name);
      if (entry.isDirectory()) findStreams(full);
      else if (/^g_links.*\.jsonl$/.test(entry.name)) streams.push(full);
    }
  };
  findStreams(path.join(machine.instance, "workflow-ledger"));
  expect(streams).toHaveLength(1);
  const goodLines = fs.readFileSync(streams[0], "utf8").split("\n").filter(Boolean);
  expect(goodLines).toHaveLength(2);
  const damaged1 = `${goodLines[0]}\n${goodLines[1].slice(0, 48)}\n`;
  fs.writeFileSync(streams[0], damaged1);

  const link = machine.run("web", "--no-open");
  await open(page, link);
  const main = page.getByRole("main");
  const at = id => page.locator(`[id="${id}"]`);

  // 1. Entry from Today: one action item opens the repair screen and Back returns to Today.
  await expect(main).toContainText("1 damaged record needs your decision");
  await at("mc-today-repair-ledger").click();
  await expect(at("mc-rl-title")).toBeFocused();
  await expect(main).toContainText("Links, record 2");
  await at("mc-rl-back").click();
  await expect(main).toContainText("1 damaged record needs your decision");

  // 2. Entry from Roadmap using keyboard only.
  await open(page, link, `#/projects/${machine.projectId("northwind-repair")}`);
  await title(page, "northwind-repair");
  await openPalette(page);
  await palette(page).fill("Delivery: Roadmaps");
  await page.keyboard.press("Enter");
  await expect(main).toContainText("The work and the results are unknown.");
  await expect(at("mc-rm-repair-open")).toBeVisible();
  await at("mc-rm-repair-open").focus();
  await page.keyboard.press("Enter");
  await expect(at("mc-rl-title")).toBeFocused();
  await expect(main).toContainText("1 of 2 private records is damaged");
  await expect(main).toContainText("Links, record 2");
  await expect(main).toContainText("Set it aside");
  await expect(main).toContainText("After the repair");
  await expect(main).toContainText("1 link is active.");
  await expect(main).toContainText("Earlier versions of Mission Control");
  await expect(main).toContainText("Use the terminal");
  await main.locator("summary", { hasText: "Use the terminal" }).click();
  await expect(main).toContainText("mission-control ledger repair confirm");

  // 3. Narrow window check: no horizontal overflow and controls stay within viewport.
  await page.setViewportSize({ width: 390, height: 844 });
  const overflow = () => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(await overflow()).toBeLessThanOrEqual(2);
  await expectNotCut(at("mc-rl-confirm"), "confirm button on narrow window", { vertical: false });
  await expectNotCut(at("mc-rl-cancel"), "cancel button on narrow window", { vertical: false });
  await page.setViewportSize({ width: 1280, height: 800 });

  // 4. Changed file after preview -> refused with role="alert", fresh preview loaded, choices kept.
  fs.writeFileSync(streams[0], `${goodLines[0]}\n${goodLines[1].slice(0, 44)}\n`);
  await at("mc-rl-confirm").focus();
  await page.keyboard.press("Enter");
  await expect(main.getByRole("alert")).toContainText("Nothing was repaired.");
  await expect(at("mc-rl-confirm")).toBeFocused();

  // 5. Confirm with suggested choices (keyboard only) -> repaired plan and Undo focused.
  await page.keyboard.press("Enter");
  await expect(main).toContainText("1 record repaired.");
  await expect(main).toContainText("You can undo this until somebody adds a record.");
  await expect(at("mc-rm-repair-undo")).toBeFocused();
  await expect(main).toContainText("1 work item");

  // 6. Undo (keyboard only) -> original bytes restored and Repair records button focused.
  await page.keyboard.press("Enter");
  await expect(main).toContainText("The repair was undone. Each file has the bytes from before.");
  await expect(main).toContainText("The work and the results are unknown.");
  await expect(at("mc-rm-repair-open")).toBeFocused();
});

test("Today shows GitHub outage and read-only Jira fixture items without falling back when gh is unavailable", async ({ page, machine }) => {
  const repo = machine.gitRepo("outage-demo");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("mission-control.toml", [
    "[work]",
    "github_assignments = true",
    'jira_fixture = "fixtures/jira.json"',
    "",
  ].join("\n"));
  writeRel("fixtures/jira.json", JSON.stringify({
    items: [
      {
        id: "OUT-1",
        title: "Public triage check",
        unassigned_visible: true,
        status: "open",
      },
      {
        id: "OUT-2",
        title: "Private assigned item",
        assignee: "ada",
      },
    ],
  }, null, 2));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Seed outage fixture");
  machine.run("project", "add", repo);

  const link = machine.run("web", "--no-open");
  await open(page, link, "#/home");

  const main = page.getByRole("main");
  await expect(main.locator('[data-today-id="OUT-1"]')).toBeVisible();
  await expect(main.getByText("Private assigned item")).toHaveCount(0);
  await expect(main.getByText(/outage-demo · GitHub/)).toBeVisible();
  await expect(main.getByText(/outage-demo · Read-only/)).toBeVisible();
});

test("Home My reviews and Approval comparison view route RACI requests, persist decisions, recover from stale revisions, and fit 390px", async ({ page, machine }) => {
  const repo = machine.gitRepo("reviews-demo");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("mission-control.toml", [
    "[reviews]",
    'reviews_fixture = "fixtures/reviews.json"',
    'actor = "ada"',
    "",
    "[policy.baseline]",
    'scheme = "impact-v1"',
    'minimum_assurance = "independent-review"',
    "",
  ].join("\n"));

  const makeFixture = (adrRevision) => ({
    workflow_owner: "owner-lead",
    directory: {
      actors: [
        { id: "ada", display_name: "Ada Lovelace", kind: "human", active: true },
        { id: "kim", display_name: "Kim Lee", kind: "human", active: true },
        { id: "sam", display_name: "Sam Rivera", kind: "human", active: true },
        { id: "owner-lead", display_name: "Owner Lead", kind: "human", active: true },
      ],
      teams: [
        { team: "platform", actor: "ada", is_designated_contact: true },
      ],
      roles: [
        { role: "component-architect", actor: "ada" },
        { role: "product-reviewer", actor: "ada" },
        { role: "design-advisor", actor: "ada" },
      ],
      delegations: [],
    },
    rules: [
      {
        id: "rule-prd-12",
        policy_version: "pol-v2",
        role: "Consulted",
        target: { kind: "role", id: "design-advisor" },
        participation: "any_member",
        required_tier: 1,
        scope: { artifact_ref: "PRD-12" },
        rationale: "Design advisor consulted on PRD-12",
      },
      {
        id: "rule-eng-27",
        policy_version: "pol-v2",
        role: "Responsible",
        target: { kind: "role", id: "product-reviewer" },
        participation: "any_member",
        required_tier: 1,
        scope: { artifact_ref: "ENG-27" },
        rationale: "Product reviewer examines ENG-27",
      },
      {
        id: "rule-adr-08",
        policy_version: "pol-v2",
        role: "Accountable",
        target: { kind: "role", id: "component-architect" },
        participation: { kind: "quorum", required: 1 },
        required_tier: 1,
        scope: { artifact_ref: "ADR-08" },
        rationale: "Component architect approves ADR-08",
      },
      {
        id: "rule-adr-05",
        policy_version: "pol-v2",
        role: "Informed",
        target: { kind: "team", id: "platform" },
        participation: "any_member",
        required_tier: 1,
        scope: { artifact_ref: "ADR-05" },
        rationale: "Platform team informed on ADR-05",
      },
    ],
    requests: [
      {
        id: "req-prd-12",
        artifact_id: "PRD-12",
        artifact_title: "Review queue navigation",
        artifact_kind: "PRD",
        artifact_path: "kb/prd/prd-12.md",
        revision: "v2",
        author: "kim",
        policy_version: "pol-v2",
        required_tier: 1,
        activity: "prd-feedback",
        previous_revision_label: "v1",
        previous_revision_summary: "Single flat inbox.",
        requested_change_summary: "Separate Review requests from Recent informed notices.",
        workflow_trail: "Discovery · PRD consultation",
        requester: "Kim",
        question: "Does the two-section queue keep informed notices non-blocking?",
        progress_effect: "Recorded as consultation feedback.",
      },
      {
        id: "req-eng-27",
        artifact_id: "ENG-27",
        artifact_title: "Participation rule checks",
        artifact_kind: "Requirements",
        artifact_path: "kb/eng/eng-27.md",
        revision: "v3",
        author: "sam",
        policy_version: "pol-v2",
        required_tier: 1,
        activity: "engineering-review",
        previous_revision_label: "v2",
        previous_revision_summary: "Counted duplicate principal votes.",
        requested_change_summary: "Deduplicate quorum credits by represented principal.",
        workflow_trail: "Delivery · Engineering review",
        requester: "Sam",
        question: "Confirm principal deduplication covers delegated approvals.",
        progress_effect: "Completes Responsible engineering review.",
      },
      {
        id: "req-adr-08",
        artifact_id: "ADR-08",
        artifact_title: "Append-only review history",
        artifact_kind: "ADR",
        artifact_path: "kb/adrs/adr-08.md",
        revision: adrRevision,
        author: "sam",
        policy_version: "pol-v2",
        required_tier: 1,
        activity: "adr-approval",
        previous_revision_label: "v3",
        previous_revision_summary: "In-memory review state only.",
        requested_change_summary: "Append-only JSONL history guarded by workspace lock and size limit.",
        workflow_trail: "Architecture · ADR approval",
        requester: "Sam",
        question: "Approve append-only review history under Tier 2 policy floor?",
        progress_effect: "Unblocks implementation after Accountable approval.",
        linked_product: "mission-control",
        linked_capability: "review-routing",
        linked_component: "server",
        history: [
          {
            schema_version: 1,
            request_id: "req-adr-08",
            artifact_revision: "v3",
            policy_version: "pol-v1",
            idempotency_key: "hist-v3",
            actual_actor: "ada",
            actor_authority_kind: "Authenticated",
            represented_principal: "ada",
            selection_reason: "Component architect approves ADR-08",
            authority_basis: "Direct role holder",
            response_kind: "Approve",
            independence_verdict: "Verified",
            independence_summary: "Verified",
            note: "Approved v3 before lock safeguard.",
            recorded_at_ms: "1733000000000",
          },
        ],
      },
      {
        id: "req-adr-05",
        artifact_id: "ADR-05",
        artifact_title: "Published naming rules",
        artifact_kind: "ADR",
        artifact_path: "kb/adrs/adr-05.md",
        revision: "v1",
        author: "sam",
        policy_version: "pol-v2",
        required_tier: 1,
        activity: "publish",
        workflow_trail: "Architecture · Published",
        requester: "Sam",
        question: "Published notice",
      },
    ],
  });

  writeRel("fixtures/reviews.json", JSON.stringify(makeFixture("v4"), null, 2));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Seed review routing fixture");
  machine.run("project", "add", repo);

  const link = machine.run("web", "--no-open");
  await page.clock.install();
  await open(page, link, "#/home");

  const main = page.getByRole("main");

  // 1. Keyboard ArrowRight switches Home sub-tab from Today to My reviews with roving focus.
  const todayTab = main.locator("#mc-home-tab-today");
  await expect(todayTab).toBeVisible();
  await todayTab.focus();
  await page.keyboard.press("ArrowRight");
  const myReviewsTab = main.locator("#mc-home-tab-my-reviews");
  await expect(myReviewsTab).toHaveAttribute("aria-selected", "true");
  await expect.poll(() => page.evaluate(() => document.activeElement && document.activeElement.id)).toBe("mc-home-tab-my-reviews");

  // 2. Review requests show distinct Advise / Review / Decide badges; Recent Informed notice has zero buttons.
  const prdRow = main.locator('[data-review-id="req-prd-12"]');
  const engRow = main.locator('[data-review-id="req-eng-27"]');
  const adrRow = main.locator('[data-review-id="req-adr-08"]');
  await expect(prdRow).toContainText("Advise");
  await expect(engRow).toContainText("Review");
  await expect(adrRow).toContainText("Decide");

  const recentSection = main.locator('[data-reviews-recent="true"]');
  await expect(recentSection).toContainText("ADR-05");
  await expect(recentSection.locator("button")).toHaveCount(0);

  // 3. Select ADR-08, expand Assignment details, switch persona -> selection & permissions stay intact.
  await adrRow.click();
  const detailsToggle = main.locator('[data-review-details-toggle="req-adr-08"]');
  await expect(detailsToggle).toHaveAttribute("aria-expanded", "false");
  await detailsToggle.click();
  await expect(detailsToggle).toHaveAttribute("aria-expanded", "true");

  await switchToArchitect(page);
  await expect(main.getByText("Persona: Architect")).toBeVisible();
  await expect(adrRow).toHaveAttribute("aria-pressed", "true");
  const adrRowId = await adrRow.getAttribute("id");
  await expect(main.locator('[data-open-review-comparison="req-adr-08"]')).toBeVisible();

  // 4. Open Approval revision-comparison view, verify Previous vs Requested change, historical badge,
  //    Policy floor Tier 2 independence card, and `< All reviews` focus restoration.
  await main.locator('[data-open-review-comparison="req-adr-08"]').click();
  await expect(main).toContainText("In-memory review state only.");
  await expect(main.getByRole("combobox", { name: "Home scope" })).toBeDisabled();
  await expect(main).toContainText("Append-only JSONL history guarded by workspace lock and size limit.");
  await expect(main).toContainText("Does not fulfill v4");
  await expect(main).toContainText("Policy floor");
  await expect(main).toContainText("Tier 2");

  await main.locator('[data-review-back="all"]').click();
  await expect.poll(() => page.evaluate(() => document.activeElement && document.activeElement.id)).toBe(adrRowId);
  await expect(main.getByRole("combobox", { name: "Home scope" })).toBeEnabled();

  // 5. Re-open Approval comparison, bump fixture revision on disk to v5 before submitting ->
  //    StaleRevision preserves draft note, updates to v5, and NEVER auto-submits.
  await main.locator('[data-open-review-comparison="req-adr-08"]').click();
  const noteInput = main.locator('[data-review-note-input="req-adr-08"]');
  await noteInput.fill("Verified append-only lock and 4 MiB limit.");
  await myReviewsTab.press("ArrowRight");
  await expect(main.locator("#mc-home-tab-setup")).toBeFocused();
  await expect(main.locator(".mc-setup-overview")).toBeVisible();
  await expect(main.getByRole("complementary", { name: "Your setup" })).toHaveCount(0);
  await main.getByRole("button", { name: "Back to My reviews" }).press("Enter");
  await expect(myReviewsTab).toBeFocused();
  await expect(noteInput).toHaveValue("Verified append-only lock and 4 MiB limit.");
  await expect(main).toContainText("Does not fulfill v4");
  writeRel("fixtures/reviews.json", JSON.stringify(makeFixture("v5"), null, 2));

  await main.locator('[data-review-submit="Approve"]').click();
  const staleAlert = main.locator('[data-stale-revision-alert="true"]');
  await expect(staleAlert).toBeVisible();
  await expect(staleAlert).toContainText("v4");
  await expect(staleAlert).toContainText("v5");
  await expect(noteInput).toHaveValue("Verified append-only lock and 4 MiB limit.");
  const historyPath = path.join(repo, ".mission-control", "reviews-history.jsonl");
  expect(fs.existsSync(historyPath)).toBe(false);

  // 6. Explicitly confirm Approve on v5 -> persists to .mission-control/reviews-history.jsonl!
  await main.locator('[data-review-submit="Approve"]').click();
  await expect(main).toContainText("Recorded Approve on revision v5.");
  await expect.poll(() => fs.existsSync(historyPath)).toBe(true);
  const historyText = fs.readFileSync(historyPath, "utf8");
  expect(historyText).toContain('"request_id":"req-adr-08"');
  expect(historyText).toContain('"artifact_revision":"v5"');
  expect(historyText).toContain('"response_kind":"Approve"');

  // 7. Verify 390px mobile viewport has zero horizontal overflow on Approval and My reviews.
  await page.setViewportSize({ width: 390, height: 844 });
  await expect(main.locator('[data-review-back="all"]')).toBeVisible();
  const approvalOverflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(approvalOverflow).toBeLessThanOrEqual(2);

  await main.locator('[data-review-back="all"]').click();
  await expect(main.locator('[data-review-id="req-adr-08"]')).toBeVisible();
  const listOverflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  expect(listOverflow).toBeLessThanOrEqual(2);

  // A background refresh should recover lost focus without moving it out of Account.
  const fixture = makeFixture("v5");
  const removeRequest = async id => {
    fixture.requests = fixture.requests.filter(request => request.id !== id);
    writeRel("fixtures/reviews.json", JSON.stringify(fixture, null, 2));
    await page.clock.fastForward(35_000);
    await expect(main.locator('[data-review-back="all"]')).toHaveCount(0);
    await expect(main.locator('[data-review-id="' + id + '"]')).toHaveCount(0);
    await expect(main.getByRole("combobox", { name: "Home scope" })).toBeEnabled();
  };
  await engRow.click();
  await main.locator('[data-open-review-comparison="req-eng-27"]').click();
  await main.locator('[data-review-note-input="req-eng-27"]').fill("Only for engineering");
  await removeRequest("req-eng-27");
  await expect(myReviewsTab).toBeFocused();
  await expect(myReviewsTab).toBeInViewport();
  await prdRow.click();
  await main.locator('[data-open-review-comparison="req-prd-12"]').click();
  await expect(main.locator('[data-review-note-input="req-prd-12"]')).toHaveValue("");
  await page.locator("#mc-account-item").press("Enter");
  const picker = page.getByRole("combobox", { name: "Default persona" });
  await picker.focus();
  await removeRequest("req-prd-12");
  await expect(picker).toBeFocused();
});

test("discarding a page closes its hub without starting a new session check", async ({ page, machine }) => {
  const link = machine.link("reload-demo");
  const hub = page.waitForEvent("websocket");
  await open(page, link, `#/projects/${machine.projectId("reload-demo")}`);
  await title(page, "reload-demo");
  const socket = await hub;
  // A page restored from the back/forward cache still receives live updates.
  await page.evaluate(() => {
    window.dispatchEvent(new PageTransitionEvent("pagehide", { persisted: true }));
    window.dispatchEvent(new PageTransitionEvent("pageshow", { persisted: true }));
  });
  machine.run("project", "add", machine.folder("after-restore"));
  await expect(row(page, /^after-restore/)).toBeVisible();

  const requests = [];
  page.on("request", request => {
    const path = new URL(request.url()).pathname;
    if (path === "/session" || path === "/hub/negotiate") requests.push(path);
  });

  // Keep the old document alive so the test can observe work it starts during teardown.
  await page.evaluate(() => window.dispatchEvent(new PageTransitionEvent("pagehide", { persisted: false })));
  await expect.poll(() => socket.isClosed()).toBe(true);
  expect.soft(requests).toEqual([]);
  await page.reload();
  await connected(page);
});

test("Delivery checks shows the results, repeated code and the sources, with the keyboard, the actions of Today, and on a phone", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind");
  const writeRel = (rel, content) => {
    const full = path.join(repo, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
  };
  writeRel("mission-control.toml", [
    "[work]",
    'jira_fixture = "fixtures/work.json"',
    'actor = "ada"',
    "",
    "[reviews]",
    'reviews_fixture = "fixtures/reviews.json"',
    'actor = "ada"',
    "",
    "[dry]",
    'snapshot = "fixtures/dry-snapshot.json"',
    "",
  ].join("\n"));
  writeRel("openspec/changes/billing-fee/proposal.md", "# Billing fee alignment\n\n## Why\n\nKeep fee formatting consistent.\n\n## What Changes\n\n- Reuse shared fee helper.\n");
  writeRel("openspec/changes/billing-fee/design.md", "# Design\n\nReuse `compute_fee` from `northwind/shared`.\n\n## Decisions\n\n- Keep DRY advisory-only.\n");
  writeRel("fixtures/work.json", JSON.stringify([
    {
      id: "NW-42",
      title: "Align billing fee calculation",
      status: "in_progress",
      assignee: "ada",
      summary: "Check reusable fee helper before final approval.",
    },
  ], null, 2));
  writeRel("fixtures/reviews.json", JSON.stringify({
    workflow_owner: "owner-lead",
    directory: {
      actors: [
        { id: "sam", display_name: "Sam Rivera", kind: "human", active: true },
        { id: "ada", display_name: "Ada Lovelace", kind: "human", active: true },
        { id: "owner-lead", display_name: "Owner Lead", kind: "human", active: true },
      ],
      roles: [{ role: "component-architect", actor: "ada" }],
      delegations: [],
    },
    rules: [
      {
        id: "rule-arch",
        policy_version: "v1",
        role: "Accountable",
        target: { kind: "role", id: "component-architect" },
        participation: "any_member",
        required_tier: 2,
      },
    ],
    requests: [
      {
        id: "req-fee-1",
        artifact_id: "billing-fee",
        artifact_title: "Billing fee alignment",
        artifact_kind: "Proposal",
        artifact_path: "openspec/changes/billing-fee/proposal.md",
        revision: "v1",
        author: "sam",
        authored_revision: "v1",
        required_tier: 2,
        activity: "review",
        history: [],
      },
    ],
  }, null, 2));
  const sharedSrc = "/// Shared fee helper\npub fn compute_fee(a : Int, b : Int) -> Int {\n  let s = a + b\n  let m = s * 2\n  m + 1\n}\n";
  const copySrc = "/// Copied fee helper\nfn compute_bill_fee(a : Int, b : Int) -> Int {\n  let s = a + b\n  let m = s * 2\n  m + 1\n}\n";
  writeRel("fixtures/dry-snapshot.json", JSON.stringify({
    format: 1,
    files: [
      {
        side: "base",
        repo: "northwind",
        revision: "base",
        id: "urn:mc:res:01jf2m00000000000000000301",
        path: "src/shared.mbt",
        language: "moonbit",
        package_name: "northwind/shared",
        targets: ["native", "js"],
        text: sharedSrc,
      },
      {
        side: "candidate",
        repo: "northwind",
        revision: "proposed",
        id: "urn:mc:res:01jf2m00000000000000000301",
        path: "src/shared.mbt",
        language: "moonbit",
        package_name: "northwind/shared",
        targets: ["native", "js"],
        text: sharedSrc,
      },
      {
        side: "candidate",
        repo: "northwind",
        revision: "proposed",
        id: "urn:mc:res:01jf2m00000000000000000302",
        path: "src/billing.mbt",
        language: "moonbit",
        package_name: "northwind/billing",
        targets: ["native", "js"],
        dependencies: { "northwind/shared": "allow:declared in moon.pkg" },
        text: copySrc,
      },
    ],
  }, null, 2));

  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Seed the delivery checks fixture");
  machine.run("project", "add", repo);
  const link = machine.run("web", "--no-open");
  await page.setViewportSize({ width: 1440, height: 900 });
  await open(page, link, "#/home");
  const main = page.getByRole("main");

  // 1. Focus NW-42 on Today and open the repeated code from there.
  const workBtn = main.getByRole("button", { name: /NW-42/ });
  await expect(workBtn).toBeVisible();
  await workBtn.click();
  await main.getByRole("button", { name: "Find reusable code", exact: true }).click();

  // 2. A high score is advice: it stays beside the hold of the missing approval.
  const tab = key => main.locator(`[data-decision-tab="${key}"]`);
  const expectFocused = key =>
    expect.poll(() => page.evaluate(() => document.activeElement?.id)).toBe("mc-decision-tab-" + key);
  await expect(main.getByText("Can this change be delivered, and does it repeat existing code?")).toBeVisible();
  await expect(tab("repeated")).toHaveAttribute("aria-selected", "true");
  await expect(main.locator('[data-decision-summary="true"]')).toContainText("90 out of 100");
  await expect(main.locator('[data-decision-summary="true"]')).toContainText("Hold");
  await expect(main).toContainText("compute_bill_fee");
  await expect(main).toContainText("compute_fee");
  await expect(main.locator('[data-analyzer-factors="true"]')).toContainText("60 / 60");
  await expect(main).toContainText("NW-42 in focus");

  // 3. The arrow keys move the focus and the selection: Repeated code, Compare source, Results.
  await tab("repeated").focus();
  await page.keyboard.press("ArrowRight");
  await expect(tab("compare")).toHaveAttribute("aria-selected", "true");
  await expectFocused("compare");
  await expect(main.locator('[data-compare-side="candidate"]')).toContainText("src/billing.mbt");
  await expect(main.locator('[data-compare-side="target"]')).toContainText("src/shared.mbt");

  await page.keyboard.press("ArrowRight");
  await expect(tab("results")).toHaveAttribute("aria-selected", "true");
  await expectFocused("results");
  const required = main.locator('[data-required-checks="true"]');
  await expect(required.locator(".mc-decision-check-row").first()).toContainText("Review Approvals");
  await expect(required.locator(".mc-decision-check-row").first()).toContainText("Hold");
  await expect(main.locator('[data-rubric-scorecard="true"]')).toBeVisible();
  await expect(main.locator('[data-rego-replay-card="true"]')).toContainText("mc.decisions");
  await expect(main.locator('[data-rego-replay-card="true"]')).toContainText("fnv1a64:");

  // 4. Each tab has its complete name, and no panel is wider than a phone.
  async function checkPhoneTabs(width) {
    await page.setViewportSize({ width, height: 844 });
    for (const key of ["results", "repeated", "compare"]) {
      await tab(key).click();
      await expect(tab(key)).toHaveAttribute("aria-selected", "true");
      for (const other of ["results", "repeated", "compare"])
        await expectNotCut(tab(other), `the tab ${other} at ${width} px`);
      const wide = await main.evaluate(element => [document.documentElement, element, ...element.querySelectorAll(".mc-kb-landing, .mc-decision-tabs")]
        .filter(box => box.scrollWidth > box.clientWidth + 1).map(box => box.className || box.tagName));
      expect(wide, `${key} at ${width} px`).toEqual([]);
    }
  }
  await checkPhoneTabs(390);
  await checkPhoneTabs(320);
  // Exercise wider text even on machines with a narrow system font.
  const spacing = await page.addStyleTag({ content: ".mc-decision-tab { letter-spacing: 0.12em; }" });
  await checkPhoneTabs(320);
  await tab("compare").focus();
  await page.keyboard.press("ArrowLeft");
  await expect(tab("repeated")).toHaveAttribute("aria-selected", "true");
  await expectFocused("repeated");
  await page.keyboard.press("ArrowRight");
  await expect(tab("compare")).toHaveAttribute("aria-selected", "true");
  await expectFocused("compare");
  await spacing.evaluate(el => el.remove());

  // 5. Return via `< Back · NW-42 in focus` to Today.
  await page.setViewportSize({ width: 1440, height: 900 });
  await main.getByRole("button", { name: /Back.*NW-42/ }).click();
  await expect(main.getByRole("button", { name: "Compare source", exact: true })).toBeVisible();
});

test("Delivery checks opens for the change of the open document and goes back to it", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind-two");
  const longTitle = "Keep each saved manual readable underground when the signal of the station is not there";
  for (const [slug, title, files] of [
    ["add-allowed", "Add allowed", ["proposal.md", "design.md"]],
    // One document is below the minimum of the gate, so this change is on hold.
    ["add-held", longTitle, ["proposal.md"]],
  ]) {
    const folder = path.join(repo, "openspec", "changes", slug);
    fs.mkdirSync(folder, { recursive: true });
    for (const file of files)
      fs.writeFileSync(path.join(folder, file), `# ${file === "proposal.md" ? title : "Design of " + title}\n\n## Why\n\nText.\n\n## What Changes\n\n- Text.\n`);
  }
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Add two changes");
  machine.run("project", "add", repo);
  const link = machine.run("web", "--no-open");
  await open(page, link, `#/projects/${machine.projectId("northwind-two")}`);
  await stripItem(page, "Delivery").click();
  await page.getByRole("tab", { name: "Switch to Review" }).click();
  const main = page.getByRole("main");
  const title = page.locator("#mc-delivery-checks-title");

  // The first page of Review has the two changes in full on a phone.
  for (const width of [390, 320]) {
    await page.setViewportSize({ width, height: 844 });
    for (const button of await main.getByRole("button", { name: "Review packet" }).all()) {
      await button.scrollIntoViewIfNeeded();
      await expectNotCut(button, `the button of a change at ${width} px`);
    }
  }
  await page.setViewportSize({ width: 1440, height: 900 });

  await main.locator(".mc-kb-bundle-card", { hasText: longTitle }).getByRole("button", { name: "Review packet" }).click();
  await main.getByRole("button", { name: "Delivery checks" }).click();
  await expect(title).toHaveText(longTitle);
  await expect(title).toBeFocused();
  await expect(main.locator('[data-required-checks="true"]')).toContainText("Hold");
  const picker = main.getByRole("group", { name: "Select a change" });
  await picker.getByRole("button", { name: /Add allowed/ }).click();
  await expect(title).toHaveText("Add allowed");
  await expect(main.locator('[data-required-checks="true"]')).toContainText("Allow");

  await main.locator(".mc-decision-crumbs").getByRole("button", { name: longTitle }).click();
  await expect(main.locator(".mc-doc-head h2")).toHaveText(longTitle);

  // The landing entry counts the results, because it does not know which change the user means.
  await main.getByRole("button", { name: "Review", exact: true }).click();
  await expect(main.locator('[data-review-entry="delivery-checks"]')).toContainText("1 of 2 changes on hold");
});

test("Delivery checks has complete results without a [dry] section", async ({ page, machine }) => {
  const repo = machine.gitRepo("northwind-nodry");
  machine.run("project", "add", repo);
  const link = machine.run("web", "--no-open");
  await page.setViewportSize({ width: 1280, height: 860 });
  await open(page, link, "#/home");

  // The entry needs no OpenSpec change. Without a document, there is no reading mode to select.
  await page.getByRole("button", { name: "Delivery", exact: true }).click();
  const review = page.getByRole("tab", { name: "Switch to Review" });
  await review.click();
  await page.getByRole("button", { name: "northwind-nodry", exact: true }).click();
  // Opening the project keeps Review selected. Clicking it again queues a
  // post-render focus change that can redirect Enter back to the tab.
  await expect(review).toHaveAttribute("aria-selected", "true");
  const main = page.getByRole("main");
  const entry = main.getByRole("button", { name: "Open Delivery checks", exact: true });
  await expect(entry).toBeVisible();
  await expect(page.getByRole("group", { name: "Reading mode" })).toHaveCount(0);
  await entry.press("Enter");
  await expect(main.locator("#mc-delivery-checks-title")).toBeFocused();

  await expect(main.locator('[data-decision-tab="results"]')).toHaveAttribute("aria-selected", "true");
  await expect(main.locator('[data-required-checks="true"]')).toContainText("Allow");
  await expect(main.locator('[data-rego-replay-card="true"]')).toContainText("mc.decisions");
  await expect(main.locator('[data-rubric-scorecard="true"]')).toHaveCount(0);
  await main.locator('[data-decision-tab="repeated"]').click();
  await expect(main.locator('[data-dry-unconfigured="true"]')).toBeVisible();
});


// The server reads both system and user configuration before searching
// PATH. Keep every root inside this fixture, including Windows case aliases.
function isolateProviderHome(machine, home) {
  const tools = machine.fixtureTools();
  for (const key of Object.keys(machine.env)) {
    if (!/^(GIT_.*|GH_CONFIG_DIR|MISSION_CONTROL_(HOME|INSTANCE|BACKGROUND)|USER|USERNAME|SystemRoot|WINDIR|ComSpec|PATHEXT)$/i.test(key)) {
      delete machine.env[key];
    }
  }
  Object.assign(machine.env, {
    HOME: home, USERPROFILE: home, XDG_CONFIG_HOME: path.join(home, ".config"),
    APPDATA: path.join(home, "Roaming"), LOCALAPPDATA: path.join(home, "Local"),
    PROGRAMDATA: path.join(home, "ProgramData"), TMPDIR: home, TEMP: home, TMP: home,
    PATH: tools.join(path.delimiter),
  });
  if (process.platform === "linux" && /microsoft|wsl/i.test(os.release())) {
    machine.env.WSL_DISTRO_NAME = "fixture-provider";
  }
  return tools;
}

function conflictingProviderHome(machine) {
  const outside = machine.folder("unselected-config");
  const dir = path.join(outside, "mission-control");
  fs.mkdirSync(dir);
  fs.writeFileSync(path.join(dir, "mission-control.toml"), "[agents.providers.claude]\nenabled = false\n");
  for (const name of ["AppData", "LOCALAPPDATA", "ProgramData", "XDG_CONFIG_HOME"]) {
    machine.env[name] = outside;
  }
  return () => expect(Object.values(machine.env)).not.toContain(outside);
}

// Compile a native offline double for the same process contract on every OS.
// The test never gives the server credentials or settings from the developer.
const setupExecutable = root => path.join(root, "assist-bin", process.platform === "win32" ? "claude.exe" : "claude");
function compileProvider(machine, fixture) {
  const bin = path.join(machine.root, "assist-bin");
  const home = path.join(machine.root, "assist-home");
  const exe = setupExecutable(machine.root);
  fs.mkdirSync(bin);
  fs.mkdirSync(home);
  const tools = isolateProviderHome(machine, home);
  const build = spawnSync("bun", ["build", "--compile", "--no-compile-autoload-dotenv", "--no-compile-autoload-bunfig",
    path.join(__dirname, "fixtures", fixture), "--outfile", exe],
    { cwd: home, env: { HOME: home, USERPROFILE: home, PATH: process.env.PATH, SystemRoot: process.env.SystemRoot },
      windowsHide: true, encoding: "utf8", timeout: 30000 });
  if (build.status !== 0) throw new Error("Cannot build offline provider. " + build.stderr);
  machine.setEnv("PATH", [bin, ...tools].join(path.delimiter));
  return exe;
}

function setupProvider(machine) {
  const exe = compileProvider(machine, "assist-provider.js");
  machine.setEnv("ANTHROPIC_API_KEY", "synthetic-for-offline-test");
  return exe + ".stdin";
}

function moonbaseSetup(machine) {
  const repo = machine.gitRepo("moonbase");
  const bundle = path.join(repo, "kb");
  fs.mkdirSync(path.join(bundle, "products", "moonbase"), { recursive: true });
  const charter = "products/moonbase/product.md";
  fs.writeFileSync(path.join(bundle, "index.md"), '---\nokf_version: "0.3"\ntitle: Library\n---\n* [Moonbase](/' + charter + ') - Product charter\n');
  fs.writeFileSync(path.join(bundle, charter), [
    "---", "type: Product", "title: Moonbase",
    "description: Public knowledge and reusable resources for Moonrockz.",
    "owner: moonrockz", "---", "# Moonbase", "private-charter-body", "",
  ].join("\n"));
  fs.writeFileSync(path.join(repo, "README.md"), "[Charter](kb/" + charter + ")\nprivate-readme-body\n");
  machine.runWithInput("1\n\n", "setup", repo);
  const saved = machine.runWithInput("1\napi key\nsave\n\n", "config", "claude");
  expect(saved).toContain("Account default · API key");
  return repo;
}

for (const codexOnly of [true, false]) {
  test("Assist setup keeps manual answers with " + (codexOnly ? "only Codex" : "no provider"), async ({ page, machine }) => {
    const calls = setupProvider(machine);
    const exe = setupExecutable(machine.root);
    if (codexOnly) {
      fs.renameSync(exe, path.join(path.dirname(exe), process.platform === "win32" ? "codex.exe" : "codex"));
    } else {
      fs.unlinkSync(exe);
    }
    const repo = moonbaseSetup(machine);
    const file = path.join(machine.instance, "setup.json");
    const before = fs.readFileSync(file, "utf8");
    const log = machine.runWithInput("9\n1\n", "setup");
    expect(log).toContain("Install native Claude Code outside the repository");
    expect(log).toContain("Setup checklist");
    await open(page, machine.link(), "#/home");
    await page.locator("#mc-home-tab-setup").click();
    const setup = page.locator(".mc-setup");
    await setup.locator("#mc-setup-row-product").click();
    await setup.getByRole("button", { name: "Product", exact: true }).click();
    await setup.getByRole("button", { name: "Create product" }).click();
    await setup.getByLabel("Product name").fill("Keep this draft");
    await setup.getByRole("button", { name: "Assist setup" }).click();
    await setup.getByRole("button", { name: "Suggest answers" }).click();
    await expect(setup).toContainText("Install native Claude Code outside the repository");
    await expect(setup.getByRole("button", { name: "Open Claude Code settings" })).toBeVisible();
    await setup.getByRole("button", { name: "Continue manually" }).click();
    await expect(setup.getByLabel("Product name")).toHaveValue("Keep this draft");
    expect(fs.readFileSync(file, "utf8")).toBe(before);
    expect(fs.existsSync(calls)).toBe(false);
    expect(machine.run("setup", repo, "--status")).toContain("Moonbase");
  });
}

test("Assist setup refuses a failed process and cancels a pending web request without saving", async ({ page, machine }) => {
  const calls = setupProvider(machine);
  const exe = setupExecutable(machine.root);
  moonbaseSetup(machine);
  const file = path.join(machine.instance, "setup.json");
  const prior = fs.readFileSync(file, "utf8");
  fs.writeFileSync(exe + ".exit", "");
  const log = machine.runWithInput("9\n1\n", "setup");
  expect(log).toContain("continue manually");
  expect(log).not.toMatch(/Discard this reply|Private provider diagnostic|Review setup suggestions/);
  expect(fs.existsSync(calls)).toBe(true);
  await open(page, machine.link(), "#/home");
  await page.locator("#mc-open-setup").click();
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  await button("Assist setup").click();
  await expect(setup).toContainText("Provider host");
  await button("Suggest answers").click();
  await expect(setup).toContainText("could not finish");
  await expect(setup).not.toContainText("Discard this reply");
  await button("Continue manually").click();
  fs.unlinkSync(exe + ".exit");
  fs.writeFileSync(exe + ".wait", "");
  await button("Assist setup").click();
  await button("Suggest answers").click();
  await expect.poll(() => fs.existsSync(exe + ".started")).toBe(true);
  await button("Cancel").click();
  await expect(setup).toContainText("Request cancelled");
  await button("Continue manually").click();
  await expect(setup).not.toContainText("Review setup suggestions");
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
});

test("Assist setup cancels a pending provider from an interactive terminal", async ({ machine }) => {
  test.skip(process.platform === "win32", "The console test needs a POSIX pseudo-terminal. Windows runs the same provider and cancellation through the server.");
  setupProvider(machine);
  const exe = setupExecutable(machine.root);
  moonbaseSetup(machine);
  const file = path.join(machine.instance, "setup.json");
  const prior = fs.readFileSync(file, "utf8");
  fs.writeFileSync(exe + ".wait", "");
  const term = require("node:child_process").spawn("bun", [path.join(__dirname, "fixtures", "assist-terminal.js"), cli], {
    cwd: machine.root, env: { ...machine.env, SETUP_PATH: machine.env.PATH, PATH: process.env.PATH },
  });
  let output = "";
  term.stdout.on("data", chunk => { output += chunk.toString(); });
  term.stderr.resume();
  try {
    await expect.poll(() => output.includes("waiting")).toBe(true);
    await expect.poll(() => fs.existsSync(exe + ".started")).toBe(true);
    term.stdin.write("\n");
    await expect.poll(() => output.includes("cancelled")).toBe(true);
    await expect.poll(() => term.exitCode).toBe(0);
    expect(fs.readFileSync(file, "utf8")).toBe(prior);
  } finally {
    term.stdin.end();
  }
});

test("Assist setup rejects an oversized guided return before reviewing a corrected response", async ({ page, machine }) => {
  const calls = setupProvider(machine);
  moonbaseSetup(machine);
  const saved = machine.runWithInput("6\nsubscription\nsave\n\n", "config", "claude");
  expect(saved).toContain("Assistance override · Subscription");
  const file = path.join(machine.instance, "setup.json");
  const before = fs.readFileSync(file, "utf8");
  await open(page, machine.link(), "#/home");
  await page.locator("#mc-open-setup").click();
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  await button("Assist setup").click();
  await button("Prepare handoff").click();
  const request = JSON.parse(await setup.getByLabel("Request for Claude Code").inputValue());
  expect(JSON.stringify(request)).not.toMatch(/private-|moonbase|moonrockz|synthetic-for-offline-test/i);
  const returned = JSON.stringify({ stamp: request.stamp, picks: ["product-0"] });
  await setup.getByLabel("Returned JSON").fill(returned.padEnd(65536, " ") + "x");
  await button("Validate response").click();
  await expect(setup.getByRole("alert")).toContainText("Check the complete JSON");
  await setup.getByLabel("Returned JSON").fill(returned);
  await button("Validate response").click();
  await expect(setup.getByRole("heading", { name: "Review setup suggestions" })).toBeFocused();
  await setup.getByLabel("Include Moonbase product link").check();
  await button("Review draft").click();
  await button("Apply to draft").click();
  await expect(setup.getByRole("heading", { name: "Your setup draft" })).toBeFocused();
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  expect(fs.existsSync(calls)).toBe(false);
});

test("Assist setup in the CLI reviews only permitted sources and keeps a draft across manual return", async ({ machine }) => {
  const calls = setupProvider(machine);
  const repo = moonbaseSetup(machine);
  const file = path.join(machine.instance, "setup.json");
  const prior = fs.readFileSync(file, "utf8");
  const before = machine.git(repo, "status", "--porcelain");
  // Deselect README, ask once, accept only the link, then return via the checklist.
  const log = machine.runWithInput("9\n6\n1\n3\n3\n1\n1\n\n9\n", "setup");
  expect(log).toContain("Some suggestions did not match the selected sources");
  expect(log.split("Your setup draft").length).toBeGreaterThanOrEqual(3);
  const sent = JSON.parse(fs.readFileSync(calls, "utf8"));
  expect(sent.candidates.map(c => c.id)).toEqual(["product-0", "owner-0"]);
  expect(JSON.stringify(sent)).not.toMatch(/README|private-|moonbase|moonrockz|synthetic-for-offline-test/i);
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  expect(machine.git(repo, "status", "--porcelain")).toBe(before);
});

test("Assist setup reviews Moonbase without saving and resumes a deliberate link in the CLI", async ({ page, machine }) => {
  const checkRoots = conflictingProviderHome(machine);
  const calls = setupProvider(machine);
  checkRoots();
  const repo = moonbaseSetup(machine);
  const before = machine.git(repo, "status", "--porcelain");
  const file = path.join(machine.instance, "setup.json");
  const prior = fs.readFileSync(file, "utf8");
  await open(page, machine.link(), "#/home");
  await page.locator("#mc-open-setup").click();
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  const heading = name => setup.getByRole("heading", { name, exact: true });
  await expect(button("Assist setup")).toBeEnabled();
  await button("Assist setup").press("Enter");
  await expect(heading("Assist setup")).toBeFocused();
  await expect(setup.getByLabel("Read-only provider")).toHaveValue("claude");
  await expect(setup).toContainText("kb/products/moonbase/product.md");
  expect(fs.existsSync(calls)).toBe(false);
  await button("Suggest answers").press("Enter");
  await expect(heading("Review setup suggestions")).toBeFocused();
  const input = fs.readFileSync(calls, "utf8");
  expect(input).not.toMatch(/private-|moonbase|moonrockz|synthetic-for-offline-test/i);
  expect(input).toContain("README.md");
  await expect(setup).toContainText("Public knowledge and reusable resources for Moonrockz.");
  await expect(setup).toContainText("moonrockz");
  await expect(setup).not.toContainText("foreign");
  const citation = setup.locator("summary").filter({ hasText: "product.md" }).first();
  await citation.press("Enter");
  await expect(setup.locator("details[open]")).toContainText("README.md");
  await citation.press("Enter");
  const includeLink = setup.getByLabel("Include Moonbase product link");
  await expect(includeLink).not.toBeChecked();
  await expect(button("Review draft")).toBeDisabled();
  await includeLink.check();
  await button("Sources (2)").click();
  await expect(button("Review sources again")).toBeEnabled();
  await expect(button("Suggest answers")).toHaveCount(0);
  await button("Back to suggestions").click();
  await expect(includeLink).toBeChecked();
  await button("Team").click();
  await setup.getByLabel("Team name").fill("");
  await expect(button("Review draft")).toBeDisabled();
  await setup.getByLabel("Team name").fill("Research");
  await includeLink.uncheck();
  await button("Review draft").click();
  await expect(setup).toContainText("Look up Research as Team");
  await expect(setup).not.toContainText("Link to Moonbase");
  await page.keyboard.press("Escape");
  await includeLink.check();
  await button("Review draft").click();
  await expect(heading("Review draft")).toBeFocused();
  await expect(setup).toContainText("Research");
  await page.keyboard.press("Escape");
  await expect(includeLink).toBeChecked();
  await button("Decide later").click();
  await button("Continue manually").click();
  await button("Back to suggestions").click();
  await expect(includeLink).toBeChecked();
  await page.setViewportSize({ width: 375, height: 740 });
  await page.emulateMedia({ colorScheme: "dark", contrast: "more" });
  await expect(button("Review draft")).toBeVisible();
  expect(await setup.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  await button("Review draft").press("Enter");
  await expect(setup).toContainText("Moonbase");
  await expect(setup).not.toContainText("Research");
  await button("Apply to draft").click();
  await expect(heading("Your setup draft")).toBeFocused();
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  expect(fs.readFileSync(calls, "utf8")).toBe(input);
  await button("Edit").click();
  await button("Review draft").click();
  await button("Apply to draft").click();
  await button("Continue setup").click();
  await expect(setup.getByRole("button", { name: /Moonbase/, pressed: true })).toBeVisible();
  await button("Review links").click();
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  await button("Save links").click();
  await expect(button("Open in Studio")).toBeVisible();
  expect(machine.run("setup", repo, "--status")).toContain("Direct links · 1");
  expect(machine.git(repo, "status", "--porcelain")).toBe(before);
});

test("guided setup resumes across Home and the terminal and reviews checkout writes", async ({ page, machine }) => {
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  await expect(setup.getByRole("heading", { name: "Welcome to Mission Control" })).toBeFocused();
  await setup.getByRole("button", { name: "Skip for now" }).press("Enter");
  await expect(setup.getByRole("heading", { name: "How do you usually work?" })).toBeFocused();
  const personas = setup.getByRole("group", { name: "Default persona" });
  const options = personas.getByRole("button");
  const positions = () => options.evaluateAll(nodes => nodes.map(node => [node.offsetLeft, node.offsetTop]));
  await expect(options).toHaveCount(7);
  await expect(personas.getByRole("button", { pressed: true })).toHaveText("Engineer");
  const before = await positions();
  await personas.getByRole("button", { name: "Architect", exact: true }).press("Space");
  await expect(personas.getByRole("button", { pressed: true })).toHaveText("Architect");
  expect(await positions()).toEqual(before);
  await expect(setup.locator(".sample")).toContainText("consistent with our architecture");
  await setup.getByRole("button", { name: "Save and continue" }).press("Enter");
  await expect(setup.getByLabel("Local folder")).toBeVisible();
  expect(machine.run("setup", "--status")).toContain("architect");
  const first = machine.gitRepo("first");
  await setup.getByLabel("Local folder").fill(first);
  await setup.getByRole("button", { name: "Check repository" }).click();
  await expect(setup.getByRole("heading", { name: "Welcome to first" })).toBeVisible();
  await expect(setup.getByRole("heading", { name: "Add Mission Control skills and factory tooling" })).toBeVisible();
  await setup.getByRole("button", { name: "Skip for now" }).click();
  const button = name => setup.getByRole("button", { name, exact: true });
  await button("Product").click();
  await button("Create product").click();
  await setup.getByLabel("Product name").fill("Observatory");
  await button("Preview files").click();
  await expect(setup).toContainText("kb/index.md");
  await expect(setup).toContainText("kb/products/observatory/product.md");
  expect(machine.git(first, "status", "--porcelain")).toBe("");
  const files = await setup.locator("pre").allTextContents();
  await button("Create files").click();
  await expect(setup).toContainText("Saved in Studio");
  expect(files).toEqual(["index.md", "products/observatory/product.md"].map(name => fs.readFileSync(path.join(first, "kb", name), "utf8")));
  expect(machine.run("setup", first, "--status")).toContain("Direct links · 0");
  await button("Component").click();
  await button("Create component").click();
  await setup.getByLabel("Component name").fill("Reader");
  await expect(button("Preview files")).toBeDisabled();
  await setup.getByLabel("Product or Product Suite").selectOption({ index: 1 });
  await button("Preview files").click();
  await expect(setup).toContainText("kb/products/observatory/components/reader.md");
  const proposed = await setup.locator("pre").last().textContent();
  await button("Create files").click();
  await expect(setup.locator(".mc-assoc-item").filter({ hasText: "Reader" })).toHaveAttribute("aria-pressed", "true");
  expect(fs.readFileSync(path.join(first, "kb", "products", "observatory", "components", "reader.md"), "utf8")).toBe(proposed);
  await button("Review links").click();
  await expect(setup).toContainText("Direct links 2");
  await expect(setup).toContainText("Associated Products 1");
  await button("Save links").click();
  await expect(button("Open in Studio")).toHaveCount(2);
  await button("Done").click();
  await expect(setup).toContainText("All required steps are complete.");
  await setup.getByRole("button", { name: /People & teams/ }).click();
  await setup.getByRole("button", { name: /Create a team/ }).click();
  await setup.getByLabel("Name", { exact: true }).fill("Research");
  await setup.getByRole("button", { name: "Choose relationships" }).click();
  await setup.locator(".mc-setup-toggle").filter({ hasText: /^Observatory/ }).click();
  await setup.getByRole("button", { name: "Review changes" }).click();
  await setup.getByRole("button", { name: "Save changes" }).click();
  await expect(setup).toContainText("Saved in Config DB");
  await expect(setup).toContainText("Research owns Observatory");
  await setup.getByRole("button", { name: "Review setup", exact: true }).click();
  await button("Finish setup").click();
  await expect(page.getByRole("heading", { name: /consistent with our architecture/ })).toBeVisible();
  const status = machine.run("setup", "--status");
  expect(status).toContain("Reader");
  expect(status).toContain("Direct links · 2");
  expect(status).toContain("Research owns Observatory");
  expect(status).not.toContain("Skipped for now · later");
  expect(machine.git(first, "status", "--porcelain")).toBe("?? kb/");
  const second = machine.folder("second");
  machine.run("setup", second);
  await page.reload();
  await connected(page);
  await page.getByRole("button", { name: "Resume setup" }).click();
  await expect(setup).toContainText("Which Products does second contribute to?");
  await button("Product").click();
  await setup.getByLabel("Search Products").fill("Observ");
  await setup.getByRole("button", { name: /Observatory/, pressed: false }).click();
  await button("Create product").click();
  await setup.getByLabel("Product name").fill("Unshared draft");
  await button("Product association").click();
  await button("Setup checklist").click();
  await setup.getByRole("button", { name: /Repository/ }).first().click();
  const third = machine.folder("third");
  await setup.getByLabel("Local folder").fill(third);
  await setup.getByRole("button", { name: "Check repository" }).click();
  await expect(setup).toContainText("Welcome to third");
  await expect(setup.getByRole("heading", { name: "Add Mission Control skills and factory tooling" })).toBeVisible();
  await setup.getByRole("button", { name: "Skip for now" }).click();
  await expect(setup.getByRole("heading", { name: "Product association" })).toBeVisible();
  await expect(button("Review links")).toBeDisabled();
  await button("Product").click();
  await button("Create product").click();
  await expect(setup.getByLabel("Product name")).toHaveValue("");
  await button("Cancel").click();
  await button("Finish later").click();
  await expect(page.locator("#mc-home-tab-today")).toBeFocused();
  expect(fs.readdirSync(second)).toEqual([]);
  expect(machine.run("setup", first, "--status")).toContain("Direct links · 2");
});


function associationSetup(machine) {
  const repo = machine.gitRepo("atlas");
  const kb = path.join(repo, "kb");
  fs.mkdirSync(kb);
  const doc = (name, lines) => fs.writeFileSync(path.join(kb, name + ".md"), ["---", ...lines, "---", "", "# Charter", ""].join("\n"));
  doc("index", ['okf_version: "0.3"', "title: Catalog"]);
  doc("a", ["type: Product", "title: Alpha"]);
  doc("b", ["type: Product", "title: Beta"]);
  const suite = members => doc("suite", ["type: Product Suite", "title: Atlas", "products: [" + members.join(", ") + "]"]);
  const owner = parent => doc("reader", ["type: Component", "title: Reader", "product: /" + parent + ".md"]);
  suite(["/a.md", "/b.md"]);
  owner("suite");
  machine.runWithInput("1\n\n", "setup", repo);
  return { repo, owner, suite };
}

test("Product association defers, rejects stale paths, saves distinct links and recomputes on reopen", async ({ page, machine }) => {
  const { repo, owner, suite } = associationSetup(machine);
  const file = path.join(machine.instance, "setup.json");
  const before = fs.readFileSync(file, "utf8");
  await open(page, machine.link(), "#/home");
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  const item = name => setup.locator(".mc-assoc-item").filter({ hasText: name });
  await page.locator("#mc-open-setup").click();
  await expect(item("Atlas")).toHaveAttribute("aria-pressed", "false");
  await button("Finish later").click();
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  await page.locator("#mc-open-setup").click();
  await item("Atlas").press("Space");
  const association = setup.getByRole("button", { name: /Product association/ });
  for (const width of [1180, 375]) {
    await page.setViewportSize({ width, height: 740 });
    await button("Setup checklist").press("Enter");
    await expect(association).toBeFocused();
    await expect(association).toBeInViewport();
    await association.press("Enter");
    await expect(item("Atlas")).toHaveAttribute("aria-pressed", "true");
  }
  await expect(setup.locator(".mc-assoc-tree")).toContainText("Beta");
  await button("Component").click();
  await item("Reader").click();
  await button("Product").click();
  await setup.getByLabel("Search Products").fill("alp");
  await item("Alpha").click();
  await expect(item("Beta")).toHaveCount(0);
  await page.setViewportSize({ width: 375, height: 740 });
  await page.emulateMedia({ colorScheme: "dark", contrast: "more" });
  await button("Review links").press("Enter");
  await expect(setup.getByRole("heading", { name: "Review links" })).toBeFocused();
  await expect(setup).toContainText("Direct links 3");
  await expect(setup).toContainText("Associated Products 2");
  expect(await setup.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  for (const product of ["Alpha", "Beta"]) {
    const summary = setup.getByLabel(`Via Component · Reader → Atlas · ${product}`, { exact: true });
    await summary.press("Enter");
    const source = summary.locator("..").locator("small");
    await expect(source).toBeVisible();
    await expect(source).toContainText("reader.md");
    await expect(source).toContainText(product);
  }
  owner("a");
  await button("Save links").click();
  await expect(setup.getByRole("alert")).toContainText(/changed/);
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  await button("Refresh and review again").click();
  await button("Review links").click();
  await expect(setup).toContainText("Direct links 3");
  await expect(setup).toContainText("Associated Products 2");
  await button("Add another link").click();
  await item("Alpha").click();
  await button("Component").click();
  await item("Reader").click();
  await button("Review links").click();
  await button("Save links").click();
  await expect(button("Done")).toBeEnabled();
  await expect(setup).toContainText("Direct links 1");
  await expect(setup).toContainText("Associated Products 2");
  await expect(setup).toContainText("Inherited");
  await page.locator("#mc-home-tab-today").click();
  suite(["/a.md"]);
  await page.locator("#mc-home-tab-setup").click();
  await expect(setup).toContainText("Associated Products 1");
  await expect(setup).not.toContainText("Beta");
  await page.locator("#mc-home-tab-today").click();
  suite(["/a.md", "/b.md"]);
  await page.locator("#mc-home-tab-setup").click();
  await expect(setup).toContainText("Associated Products 2");
  await button("Done").click();
  await expect(setup).toContainText("All required steps are complete.");
  await button("Finish setup").click();
  await page.setViewportSize({ width: 1180, height: 800 });
  await stripItem(page, "Linked Data").click();
  const sidebar = page.getByRole("complementary", { name: "Primary sidebar" });
  await sidebar.getByRole("button", { name: /^Alpha/ }).click();
  const reverse = page.getByRole("main").locator(".mc-linked-projects").first();
  await expect(reverse).toContainText("Linked Projects (1)");
  await reverse.locator("summary").press("Enter");
  await expect(reverse).toContainText(/atlas.*Atlas.*Alpha/);
  await stripItem(page, "Home").click();
  await expect(page.getByRole("button", { name: "Manage setup" })).toBeEnabled();
  suite([]);
  await page.locator("#mc-home-tab-setup").click();
  await expect(page.locator("#mc-setup-row-product")).toContainText("Required");
  await page.locator("#mc-setup-row-product").click();
  await expect(setup).toContainText("Product required");
  await expect(setup).toContainText("Direct links 1");
  await expect(setup).toContainText("Associated Products 0");
  await expect(setup).toContainText("No active members");
  expect(machine.run("setup", repo, "--status")).toContain("Direct links · 1");
});

test("Product association previews a Suite and writes only its reviewed Studio file before linking", async ({ page, machine }) => {
  const { repo } = associationSetup(machine);
  const obsolete = path.join(repo, "kb", "obsolete.md");
  fs.writeFileSync(obsolete, "---\ntype: Product\ntitle: Obsolete\n---\n");
  const file = path.join(machine.instance, "setup.json");
  const prior = fs.readFileSync(file, "utf8");
  const proposed = path.join(repo, "kb", "suites", "tools", "suite.md");
  await open(page, machine.link(), "#/home");
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  await page.locator("#mc-open-setup").click();
  await button("Create suite").click();
  await setup.getByLabel("Product Suite name").fill("Tools");
  await expect(button("Preview files")).toBeDisabled();
  await setup.getByRole("checkbox", { name: /Alpha/ }).check();
  await setup.getByRole("checkbox", { name: /Beta/ }).check();
  await setup.getByRole("checkbox", { name: /Obsolete/ }).check();
  await button("Preview files").click();
  await expect(setup).toContainText("kb/suites/tools/suite.md");
  expect(fs.existsSync(proposed)).toBe(false);
  await expect(button("Create files")).toBeEnabled();
  fs.unlinkSync(obsolete);
  const alpha = path.join(repo, "kb", "a.md");
  fs.writeFileSync(alpha, fs.readFileSync(alpha, "utf8").replace("title: Alpha", "title: April"));
  await button("Create files").click();
  await expect(setup.getByRole("alert")).toBeVisible();
  expect(fs.existsSync(proposed)).toBe(false);
  await button("Refresh and review again").click();
  await expect(setup.getByLabel("Product Suite name")).toHaveValue("Tools");
  await expect(button("Preview files")).toBeDisabled();
  await setup.getByRole("button", { name: /Remove Alpha/ }).click();
  await expect(button("Preview files")).toBeDisabled();
  await setup.getByRole("button", { name: /Remove Obsolete/ }).click();
  await expect(setup.getByRole("checkbox", { name: /Beta/ })).toBeChecked();
  await setup.getByRole("checkbox", { name: /April/ }).check();
  await button("Preview files").click();
  const review = await setup.locator("pre").last().textContent();
  await button("Create files").click();
  await expect(setup.locator(".mc-assoc-item").filter({ hasText: "Tools" })).toHaveAttribute("aria-pressed", "true");
  expect(fs.readFileSync(proposed, "utf8")).toBe(review);
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  await button("Review links").click();
  await expect(setup).toContainText("Associated Products 2");
  const member = path.join(repo, "kb", "b.md");
  fs.writeFileSync(member, fs.readFileSync(member, "utf8").replace("title: Beta", "title: Beacon"));
  await button("Save links").click();
  await expect(setup.getByRole("alert")).toContainText(/changed/);
  await expect(setup.getByRole("status")).toContainText("kb/suites/tools/suite.md");
  await expect(button("Save links")).toBeDisabled();
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  await button("Refresh and review again").click();
  await button("Review links").click();
  await expect(setup).toContainText("Beacon");
  await button("Cancel").click();
  await expect(setup).toContainText("Link at least one Product");
  expect(fs.readFileSync(file, "utf8")).toBe(prior);
  expect(fs.readFileSync(proposed, "utf8")).toBe(review);
});

test("Assist setup accepts multiple explicit sources and refuses a changed path without a retry", async ({ page, machine }) => {
  const calls = setupProvider(machine);
  fs.writeFileSync(setupExecutable(machine.root) + ".associations", "");
  const { repo, owner, suite } = associationSetup(machine);
  suite(["/a.md"]);
  fs.unlinkSync(path.join(repo, "kb", "b.md"));
  machine.runWithInput("1\napi key\nsave\n\n", "config", "claude");
  const file = path.join(machine.instance, "setup.json");
  const before = fs.readFileSync(file, "utf8");
  await open(page, machine.link(), "#/home");
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  await page.locator("#mc-open-setup").click();
  await button("Assist setup").click();
  await button("Suggest answers").click();
  const picks = setup.getByRole("checkbox", { name: /Include/ });
  await expect(picks).toHaveCount(3);
  await expect(button("Review draft")).toBeDisabled();
  for (const pick of await picks.all()) {
    await expect(pick).not.toBeChecked();
    await pick.check();
  }
  const sent = fs.readFileSync(calls, "utf8");
  await button("Review draft").click();
  await button("Apply to draft").click();
  await button("Continue setup").click();
  await button("Review links").click();
  await expect(setup).toContainText("Direct links 3");
  await expect(setup).toContainText("Associated Products 1");
  await expect(setup).toContainText("Reader");
  await expect(setup).toContainText("Atlas");
  owner("a");
  await button("Save links").click();
  await expect(setup.getByRole("alert")).toContainText(/changed/);
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  expect(fs.readFileSync(calls, "utf8")).toBe(sent);
});

test("guided setup installs skills and factory tooling and doctor --fix repairs drift", async ({ page, machine }) => {
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  await expect(setup.getByRole("heading", { name: "Welcome to Mission Control" })).toBeFocused();
  await setup.getByRole("button", { name: "Skip for now" }).click();
  await setup.getByRole("button", { name: "Save and continue" }).click();
  const repo = machine.gitRepo("factory-demo");
  await setup.getByLabel("Local folder").fill(repo);
  await setup.getByRole("button", { name: "Check repository" }).click();
  await expect(setup.getByRole("heading", { name: "Add Mission Control skills and factory tooling" })).toBeVisible();
  await setup.getByRole("button", { name: "Review files" }).click();
  await expect(setup).toContainText(".agents/skills/mission-control/SKILL.md");
  await expect(setup).toContainText(".claude/skills/mission-control/SKILL.md");
  await expect(setup).toContainText(".config/factory.lock.json");
  await expect(setup).toContainText(".gitattributes");
  expect(machine.git(repo, "status", "--porcelain")).toBe("");
  await setup.getByRole("button", { name: "Apply to repository" }).click();
  await expect(setup.getByRole("button", { name: "Continue to Product association" })).toBeVisible();

  const skillPath = path.join(repo, ".agents/skills/mission-control/SKILL.md");
  const reviewSkillPath = path.join(repo, ".agents/skills/code-review/SKILL.md");
  const claudeWrapperPath = path.join(repo, ".claude/skills/mission-control/SKILL.md");
  const lockPath = path.join(repo, ".config/factory.lock.json");
  const gitattributesPath = path.join(repo, ".gitattributes");
  expect(fs.existsSync(skillPath)).toBe(true);
  expect(fs.existsSync(reviewSkillPath)).toBe(true);
  expect(fs.existsSync(claudeWrapperPath)).toBe(true);
  expect(fs.existsSync(lockPath)).toBe(true);
  expect(fs.readFileSync(gitattributesPath, "utf8")).toContain(".agents/skills/** text eol=lf");

  // Doctor passes on a healthy setup.
  expect(machine.runIn(repo, "doctor").status).toBe(0);

  // Safe repair: delete a managed file, add CRLF to another, and clear .gitattributes.
  fs.unlinkSync(reviewSkillPath);
  const originalSkill = fs.readFileSync(skillPath, "utf8");
  fs.writeFileSync(skillPath, originalSkill.replaceAll("\n", "\r\n"));
  fs.writeFileSync(gitattributesPath, "# empty\n");
  expect(machine.runIn(repo, "doctor").status).not.toBe(0);
  const safeFix = machine.runIn(repo, "doctor", "--fix");
  expect(safeFix.status).toBe(0);
  expect(fs.existsSync(reviewSkillPath)).toBe(true);
  expect(fs.readFileSync(skillPath, "utf8")).not.toContain("\r\n");
  expect(fs.readFileSync(gitattributesPath, "utf8")).toContain(".agents/skills/** text eol=lf");
  expect(machine.runIn(repo, "doctor").status).toBe(0);

  // Local edit: safe --fix refuses without overwriting; --fix --force restores it.
  const originalWrapper = fs.readFileSync(claudeWrapperPath, "utf8");
  fs.writeFileSync(claudeWrapperPath, originalWrapper + "\nlocal edit\n");
  const refusedFix = machine.runIn(repo, "doctor", "--fix");
  expect(refusedFix.status).not.toBe(0);
  expect(fs.readFileSync(claudeWrapperPath, "utf8")).toContain("local edit");
  const forcedFix = machine.runIn(repo, "doctor", "--fix", "--force");
  expect(forcedFix.status).toBe(0);
  expect(fs.readFileSync(claudeWrapperPath, "utf8")).toBe(originalWrapper);
  expect(machine.runIn(repo, "doctor").status).toBe(0);
});


test("guided setup keeps the linked worktree catalog and resumes a terminal choice on Home", async ({ page, machine }) => {
  const repo = machine.gitRepo("origin");
  const side = machine.gitWorktree(repo, "side", "feature");
  const catalog = path.join(side, "kb");
  fs.mkdirSync(catalog);
  fs.writeFileSync(path.join(catalog, "index.md"), '---\nokf_version: "0.3"\ntitle: Library\n---\n* [Checkout only](/product.md) - Local product\n');
  fs.writeFileSync(path.join(catalog, "product.md"), "---\ntype: Product\ntitle: Checkout only\ndescription: Local product\n---\n# Checkout only\n");
  fs.writeFileSync(path.join(catalog, "renderer.md"), "---\ntype: Component\ntitle: Renderer\nproduct: /product.md\n---\n# Renderer\n");
  const before = machine.git(side, "status", "--porcelain");
  expect(machine.run("setup", "--status")).toContain("No repository selected");
  machine.runWithInput("3\n\n", "setup", repo);
  const out = machine.runWithInput("3\n5\nRenderer\n8\n1\ny\n\n", "setup", side);
  expect(out).toMatch(/Path · Renderer .* → Checkout only/);
  expect(out).toContain("Saved in Config DB");
  expect(machine.run("setup", side, "--status")).toContain("Workspace product · Checkout only");
  expect(machine.run("setup", repo, "--status")).not.toContain("Workspace product · Checkout only");
  await open(page, machine.link());
  await expect(page.getByRole("heading", { name: /consistent with our architecture/ })).toBeVisible();
  expect(machine.git(side, "status", "--porcelain")).toBe(before);
});

test("guided setup refuses to overwrite an unreadable file", async ({ machine, page }) => {
  machine.run("setup", "--status");
  const file = path.join(machine.instance, "setup.json");
  fs.writeFileSync(file, "{damaged");
  expect(() => machine.runWithInput("1\n", "setup")).toThrow(/Cannot read setup.json/);
  expect(fs.readFileSync(file, "utf8")).toBe("{damaged");
  const invalid = JSON.stringify({ version: 1, persona: "admin", skipped: [], products: [], records: [] });
  fs.writeFileSync(file, invalid);
  expect(() => machine.runWithInput("1\n1\n", "setup")).toThrow(/Cannot read setup.json/);
  expect(fs.readFileSync(file, "utf8")).toBe(invalid);
  await open(page, machine.link());
  await page.locator("#mc-open-setup").click();
  const setup = page.locator(".mc-setup");
  await expect(setup.getByRole("alert")).toContainText("Cannot read setup.json");
  await setup.getByRole("button", { name: "Finish later" }).click();
  await expect(page.locator("#mc-home-tab-today")).toBeFocused();
  expect(fs.readFileSync(file, "utf8")).toBe(invalid);
});

test("guided setup defers once, then resumes from the terminal after restart", async ({ page, machine }) => {
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  await setup.getByRole("button", { name: "Skip for now" }).press("Enter");
  await expect(setup.getByRole("heading", { name: "How do you usually work?" })).toBeFocused();
  await setup.getByRole("button", { name: "Finish later" }).press("Enter");
  await expect(page.locator("#mc-home-tab-today")).toBeFocused();
  await page.reload();
  await connected(page);
  await expect(page.locator("#mc-open-setup")).toBeEnabled();
  await expect(setup).toHaveCount(0);
  expect(machine.runWithInput("3\n\n", "setup")).toContain("architect");
  await page.locator("#mc-open-setup").click();
  await expect(setup.getByLabel("Local folder")).toBeVisible();
  await setup.getByRole("button", { name: "Finish later" }).click();
  await expect(page.locator("#mc-home-tab-today")).toBeFocused();
  machine.run("stop");
  expect(machine.run("setup", "--status")).toContain("architect");
  await open(page, machine.link());
  await expect(page.getByRole("heading", { name: /consistent with our architecture/ })).toBeVisible();
  await page.locator("#mc-open-setup").click();
  await expect(setup.locator("button.step").filter({ hasText: "Default persona" })).toContainText("Architect");
});

test("Account checks issues and discussions separately and returns to focused work", async ({ page, machine }) => {
  const repo = machine.gitRepo("intent-demo");
  fs.writeFileSync(path.join(repo, "mission-control.toml"), '[work]\njira_fixture = "work.json"\n');
  fs.writeFileSync(path.join(repo, "work.json"), JSON.stringify({ items: [
    { id: "INT-1", title: "Earlier work", unassigned_visible: true, status: "open" },
    { id: "INT-2", title: "Explore intent", url: "https://github.com/org/demo/issues/12", unassigned_visible: true, status: "open" },
  ] }));
  machine.git(repo, "add", ".");
  machine.git(repo, "commit", "-m", "Seed product intent");
  machine.run("project", "add", repo);
  const file = path.join(machine.instance, "setup.json");
  const person = { kind: "Individual", name: "Sam Lee" };
  const identity = { id: "123", login: "sample" };
  const before = JSON.stringify({ version: 2, persona: "product-director", skipped: [], products: [],
    records: [{ party: person }], account: { person, identities: [identity] } });
  fs.writeFileSync(file, before);
  const operations = [];
  const marker = "synthetic-read-only-marker";
  await page.route("**/api/account/github", async route => {
    const body = route.request().postDataJSON();
    operations.push(body.operation);
    if (body.operation !== "prepare_reads") expect(body).not.toHaveProperty("token");
    switch (body.operation) {
      case "start":
        return route.fulfill({ json: { handle: "q".repeat(43) } });
      case "prepare_reads":
        expect(body.token === marker).toBe(true);
        expect(body.plan).toEqual({ id: "123", repository: "org/demo", lists: ["Issues","Discussions"], credential: "Pat" });
        return route.fulfill({ json: { state: "read_review", identity, plan: body.plan } });
      case "check_reads":
        expect(Object.keys(body)).toEqual(["operation"]);
        return route.fulfill({ json: { state: "read_result", report: { identity, repository: "org/demo",
          checked: "1797336000000", issues: "PublicRead", discussions: "Disabled", pulls: "Omitted" } } });
      default: throw new Error("Unexpected Account operation");
    }
  });
  await open(page, machine.run("web", "--no-open"), "#/home");
  const row = page.locator('[data-today-id="INT-2"]');
  await row.click();
  await page.getByRole("button", { name: /Check repository access/ }).click();
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).click();
  await press("Check a repository");
  await expect(setup.getByLabel("GitHub repository (owner/name)")).toHaveValue("org/demo");
  await expect(setup.getByLabel("Issues", { exact: true })).toBeChecked();
  await expect(setup.getByLabel("Pull requests", { exact: true })).not.toBeChecked();
  await setup.getByLabel("Discussions", { exact: true }).check();
  await press("Enter token");
  await setup.getByLabel("GitHub personal access token").fill(marker);
  await press("Verify token");
  await expect(setup).toContainText("Issues, Discussions");
  expect(operations).toEqual(["start", "prepare_reads"]);
  await press("Check selected reads");
  await expect(setup).toContainText("Readable · Public repository");
  await expect(setup).toContainText("Disabled");
  await expect(setup).toContainText("Not checked");
  await press("Review and retry");
  await expect(setup).not.toContainText("Readable");
  await press("Return to work");
  await expect(page.getByRole("region", { name: "Focused work" })).toContainText("Explore intent");
  expect(operations).toEqual(["start", "prepare_reads", "check_reads"]);
  expect(fs.readFileSync(file, "utf8")).toBe(before);
  expect(await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]))).not.toContain(marker);
});

test("Account refreshes after a CLI disconnect during a browser review", async ({ page, machine }) => {
  machine.run("setup", "--status");
  const file = path.join(machine.instance, "setup.json");
  const person = { kind: "Individual", name: "Sam Lee" };
  fs.writeFileSync(file, JSON.stringify({
    version: 2, persona: "engineer", skipped: [], products: [],
    records: [{ party: person }],
    account: { person, identities: [{ id: "456", login: "other" }, { id: "123", login: "sample" }] },
  }));
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  await page.locator("#mc-account-item").click();
  await page.getByRole("button", { name: "My profile and identities" }).click();
  await expect(setup).toContainText("@sample");
  const operations = [];
  page.on("request", request => {
    if (request.url().endsWith("/api/account/github")) operations.push(request.postDataJSON().operation);
  });
  await setup.getByRole("button", { name: "Disconnect", exact: true }).first().click();
  await press("Disconnect locally");
  await expect(setup).toContainText("Identity disconnected locally");
  await expect(setup).not.toContainText("@other");
  expect(operations).toEqual(["start", "disconnect", "confirm"]);
  await press("Disconnect");
  // The identity list already shows ID 123. Let the browser open its review before the CLI changes the account.
  await expect(setup.getByRole("button", { name: "Disconnect locally", exact: true })).toBeVisible();
  await expect(setup).toContainText("@sample · ID 123");
  const output = machine.runWithInput("6\n5\n6\n6\ny\n\n", "setup");
  expect(output).toContain("@sample · No saved credential");
  expect(output).not.toContain("Reuse saved credential for @sample");
  expect(output).toContain("Identity disconnected locally");
  await press("Disconnect locally");
  await expect(setup.getByRole("alert")).toContainText("changed");
  await expect(setup).not.toContainText("@sample");
  await expect(setup).toContainText("Sam Lee");
  const saved = JSON.parse(fs.readFileSync(file, "utf8"));
  expect(saved.setup.account.identities).toEqual([]);
  expect(saved.setup.records).toHaveLength(1);
  machine.run("stop");
  expect(machine.run("setup", "--status")).not.toContain("@sample");
});

test("Account rejects redirected protected input and never echoes it", async ({ machine }) => {
  const marker = "synthetic-input-only-125";
  const result = machine.runWithInput("1\n6\n2\n\n" + marker + "\n", "setup");
  expect(result).toContain("interactive terminal");
  expect(result).not.toContain(marker);
  expect(fs.readFileSync(path.join(machine.instance, "setup.json"), "utf8")).not.toContain(marker);
});

test("Account retries protected token entry and distinguishes a link from a failed credential save", async ({ page, machine }) => {
  await page.setViewportSize({ width: 360, height: 720 });
  const marker = "synthetic-token-account-retry";
  const identity = { id: "9007199254740993", login: "sample" };
  const person = { kind: "Individual", name: "Sam Lee" };
  const selection = { state: "select", account: null, directory: [], identity, can_remember: true };
  const operations = [];
  let tries = 0;
  await page.route("**/api/account/github", async route => {
    const body = route.request().postDataJSON();
    operations.push(body.operation);
    if (body.operation !== "verify") expect(body).not.toHaveProperty("token");
    switch (body.operation) {
      case "start":
        return route.fulfill({ json: { handle: "b".repeat(43) } });
      case "cancel":
        return route.fulfill({ status: 204 });
      case "verify":
        expect(body.method).toBe("pat");
        expect(body.token === marker).toBe(true);
        if (++tries === 1) return route.fulfill({ status: 403 });
        return route.fulfill({ json: selection });
      case "reselect":
        return route.fulfill({ json: { handle: "c".repeat(43), selection } });
      case "select":
        expect(body.person.name).toBe(operations.includes("reselect") ? person.name : "Wrong record");
        expect(body.remember).toBe(true);
        return route.fulfill({ json: { state: "review", relationships: [], existing: false,
          remember: true, disconnect: false, identity, person: body.person } });
      case "confirm":
        expect(route.request().headers()["x-mission-control-review"]).toBe("c".repeat(43));
        expect(body.remember).toBe(true);
        return route.fulfill({ json: { state: "saved", storage: "failed", cleanup_pending: false } });
      default:
        throw new Error("Unexpected Account operation");
    }
  });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  const field = setup.getByLabel("GitHub personal access token");
  for (const first of [true, false]) {
    await press("Enter a personal access token");
    await expect(field).toBeFocused();
    await expect(field).toHaveValue("");
    await expect(field).toHaveAccessibleDescription(/Saving the token is optional/);
    await field.fill(marker);
    await press("Verify token");
    if (first) await expect(setup.getByRole("alert")).toContainText("Could not verify the token");
  }
  await expect(setup).toContainText("@sample · ID 9007199254740993");
  for (const name of ["Wrong record", person.name]) {
    await setup.getByRole("button", { name: /Create my directory record/ }).press("Enter");
    await setup.getByLabel("Name", { exact: true }).fill(name);
    const choice = setup.getByLabel("Credential");
    await expect(choice).toHaveValue("0");
    await choice.selectOption("1");
    await press("Review link");
    await expect(setup).toContainText(name);
    if (name !== person.name) await press("Back");
  }
  expect(operations.slice(operations.lastIndexOf("verify"))).toEqual(["verify", "select", "reselect", "select"]);
  await expect(setup.getByText("review-42", { exact: true })).toBeVisible();
  await expect(setup).toContainText("@sample · ID 9007199254740993");
  await expect(setup).toContainText(person.name);
  await expect(setup).toContainText("Save this credential");
  expect(await setup.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  expect(operations).not.toContain("confirm");
  await press("Create my Individual and link GitHub");
  await expect(setup).toContainText("Identity linked. Credential save failed.");
  expect(operations.filter(op => op === "confirm")).toHaveLength(1);
  expect(await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]))).not.toContain(marker);
});

test("Account links without a directory record", async ({ page, machine }) => {
  await page.setViewportSize({ width: 360, height: 720 });
  const marker = "synthetic-token-account-alone";
  const identity = { id: "123", login: "sample" };
  const selected = [];
  await page.route("**/api/account/github", async route => {
    const body = route.request().postDataJSON();
    switch (body.operation) {
      case "start":
        return route.fulfill({ json: { handle: "d".repeat(43) } });
      case "cancel":
        return route.fulfill({ status: 204 });
      case "verify":
        return route.fulfill({ json: { state: "select", account: null, directory: [], identity, can_remember: false } });
      case "select":
        selected.push(body);
        return route.fulfill({ json: { state: "review", relationships: [], existing: false,
          remember: false, disconnect: false, identity, person: null } });
      case "confirm":
        return route.fulfill({ json: { state: "saved", storage: "temporary", cleanup_pending: false } });
      default:
        throw new Error("Unexpected Account operation");
    }
  });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  await press("Enter a personal access token");
  await setup.getByLabel("GitHub personal access token").fill(marker);
  await press("Verify token");
  await setup.getByRole("button", { name: /Link without a directory record/ }).press("Enter");
  await expect(setup).toContainText("This link belongs only to your Account.");
  await expect(setup).toContainText("@sample · ID 123");
  await press("Review link");
  await expect(setup.getByRole("button", { name: /Link GitHub|Link identity/ })).toBeVisible();
  expect(selected).toHaveLength(1);
  expect(selected[0].person ?? null).toBeNull();
  expect(await setup.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  await setup.getByRole("button", { name: /Link GitHub|Link identity/ }).press("Enter");
  await expect(setup).toContainText("Identity linked");
});

test("Account chooses and changes the Individual only after its own confirmation", async ({ page, machine }) => {
  machine.run("setup", "--status");
  const file = path.join(machine.instance, "setup.json");
  const sam = { kind: "Individual", name: "Sam Lee" };
  const lee = { kind: "Individual", name: "Lee Park" };
  fs.writeFileSync(file, JSON.stringify({
    version: 2, persona: "engineer", skipped: [], products: [],
    records: [{ party: sam }, { party: lee }],
  }));
  const account = () => JSON.parse(fs.readFileSync(file, "utf8")).setup?.account;
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  await page.locator("#mc-account-item").click();
  await page.getByRole("button", { name: "My profile and identities" }).click();
  await setup.getByRole("button", { name: /^Choose your Individual/ }).press("Enter");
  await setup.getByRole("button", { name: /^Sam Lee Individual/ }).press("Enter");
  await press("This is me");
  await expect(setup).toContainText("Is this you?");
  expect(account()?.person ?? null).toBeNull();
  await press("This is me");
  await expect(setup).toContainText("Individual · Confirmed by you");
  await expect(setup).toContainText("Sam Lee");
  expect(account().person.name).toBe("Sam Lee");
  await press("Change");
  await setup.getByRole("button", { name: /^Lee Park Individual/ }).press("Enter");
  await press("This is me");
  await expect(setup).toContainText("Replaces");
  await press("This is me");
  await expect(setup).toContainText("Lee ParkIndividual · Confirmed by you");
  expect(account().person.name).toBe("Lee Park");
  expect(JSON.parse(fs.readFileSync(file, "utf8")).setup.records).toHaveLength(2);
});

test("Account returns from device approval to review and ignores an abandoned login", async ({ page, machine }) => {
  await page.setViewportSize({ width: 360, height: 720 });
  const operations = [];
  const person = { kind: "Individual", name: "Sam Lee" };
  let attempt = 0;
  let release;
  const late = new Promise(resolve => { release = resolve; });
  await page.route("**/api/account/github", async route => {
    const body = route.request().postDataJSON();
    operations.push(body.operation);
    expect(body).not.toHaveProperty("token");
    switch (body.operation) {
      case "start":
        attempt++;
        return route.fulfill({ json: { handle: String(attempt).repeat(43) } });
      case "verify":
        expect(body.method).toBe("device");
        return route.fulfill({ json: { state: "pending", user_code: "DEMO-TEST",
          remaining_ms: 60000, verification_uri: "https://github.com/login/device" } });
      case "poll": {
        const current = attempt;
        if (current === 1) return route.fulfill({ status: 403 });
        if (current === 2) await late;
        return route.fulfill({ json: { state: "select", account: null, directory: [],
          identity: { id: String(current), login: current === 4 ? "sample" : "other" }, can_remember: true } });
      }
      case "cancel":
        return route.fulfill({ status: 204 });
      case "select":
        expect(body.remember).toBe(false);
        expect(body.person).toMatchObject(person);
        return route.fulfill({ json: { state: "review", relationships: [], existing: false,
          remember: false, disconnect: false, identity: { id: "4", login: "sample" }, person } });
      case "confirm":
        return route.fulfill({ json: { state: "saved", storage: "temporary", cleanup_pending: false } });
      default:
        throw new Error("Unexpected device operation");
    }
  });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  await press("Approve on GitHub");
  await expect(setup.getByRole("alert")).toContainText("new code");
  await expect(setup).not.toContainText("DEMO-TEST");
  await press("Approve on GitHub");
  await expect.poll(() => operations.filter(op => op === "poll").length).toBe(2);
  await press("Cancel");
  await press("Approve on GitHub");
  await expect(setup).toContainText("DEMO-TEST");
  release();
  await expect(setup).toContainText("@other · ID 3");
  await expect(setup).not.toContainText("DEMO-TEST");
  await expect(setup).toContainText("switch accounts");
  await press("Cancel");
  await press("Approve on GitHub");
  await expect(setup).toContainText("@sample · ID 4");
  await setup.getByRole("button", { name: /Create my directory record/ }).press("Enter");
  await setup.getByLabel("Name", { exact: true }).fill(person.name);
  await press("Review link");
  await expect(setup).toContainText(person.name);
  expect(operations).not.toContain("confirm");
  await press("Create my Individual and link GitHub");
  await expect(setup).toContainText("Identity linked.");
  expect(operations.filter(op => op === "confirm")).toHaveLength(1);
  expect(await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]))).not.toContain("DEMO-TEST");
});

test("Account copies only the pending user code and opens only the fixed device page", async ({ page, machine }) => {
  await page.setViewportSize({ width: 360, height: 720 });
  await page.addInitScript(() => {
    const io = window.deviceTest = { writes: [], visits: [], mode: "ok" };
    Object.defineProperty(navigator, "clipboard", { value: {
      writeText: value => {
        io.writes.push(value);
        if (io.mode === "deny") return Promise.reject(new Error("Denied"));
        if (io.mode === "wait") return new Promise(resolve => { io.finish = resolve; });
        return Promise.resolve();
      },
    } });
    window.open = (...args) => { io.visits.push(args); return null; };
  });
  let polls = 0;
  await page.route("**/api/account/github", route => {
    const { operation } = route.request().postDataJSON();
    if (operation === "start") return route.fulfill({ json: { handle: "v".repeat(43) } });
    if (operation === "cancel") return route.fulfill({ status: 204 });
    if (operation === "poll") polls++;
    return route.fulfill({ json: { state: "pending", user_code: "DEMO-TEST",
      remaining_ms: 60000, verification_uri: "https://github.com/login/device" } });
  });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  const status = setup.locator("#mc-github-copy-status");
  const both = "Copy code and open GitHub";
  const visits = () => page.evaluate(() => window.deviceTest.visits);
  const writes = () => page.evaluate(() => window.deviceTest.writes);
  await press("Approve on GitHub");
  await expect(setup).toContainText("Clipboard history");
  expect(await writes()).toEqual([]);
  expect(await setup.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  await press("Copy code");
  await expect(status).toHaveText("Copied.");
  expect(await writes()).toEqual(["DEMO-TEST"]);
  expect(await visits()).toEqual([]);
  await page.evaluate(() => { window.deviceTest.mode = "deny"; });
  await press(both);
  await expect(status).toContainText("Enter the code manually");
  expect(await visits()).toEqual([]);
  await page.evaluate(() => { window.deviceTest.mode = "wait"; });
  await press(both);
  await expect(status).toContainText("Copying");
  const before = polls;
  await expect.poll(() => polls).toBeGreaterThan(before);
  await page.evaluate(() => window.deviceTest.finish());
  await expect(status).toContainText("Copied.");
  const target = [["https://github.com/login/device", "_blank", "noopener,noreferrer"]];
  expect(await visits()).toEqual(target);
  await press(both);
  await expect(status).toContainText("Copying");
  await press("Cancel");
  await press("Approve on GitHub");
  await expect(setup).toContainText("DEMO-TEST");
  await page.evaluate(() => window.deviceTest.finish());
  await expect(status).toHaveText("");
  expect(await visits()).toEqual(target);
  expect(await writes()).toEqual(Array(4).fill("DEMO-TEST"));
  await press(both);
  await expect(status).toContainText("Copying");
  // Resolve the write after Cancel but before the browser repaints the panel.
  await setup.getByRole("button", { name: "Cancel", exact: true }).evaluate(button => {
    button.click();
    window.deviceTest.finish();
  });
  await expect(status).toHaveCount(0);
  expect(await visits()).toEqual(target);
  expect(await writes()).toEqual(Array(5).fill("DEMO-TEST"));
});

test("Account protects token entry, cancels device approval and keeps setup local", async ({ page, machine, browserName }) => {
  const marker = "synthetic-input-only-125";
  const operations = [];
  let received = false;
  let expires = false;
  await page.route("**/api/account/github", async route => {
    const request = route.request();
    const { operation, method, token } = request.postDataJSON();
    operations.push(operation);
    expect(request.method()).toBe("POST");
    expect(request.headers()["x-mission-control-client"]).toMatch(/^[a-f0-9]{64}$/);
    if (operation === "start") return route.fulfill({ json: { handle: "a".repeat(43) } });
    expect(request.headers()["x-mission-control-review"]).toBe("a".repeat(43));
    if (operation === "cancel") return route.fulfill({ status: 204 });
    if (method === "pat") {
      received = token === marker;
      return route.fulfill({ json: { state: "select", account: null,
        directory: [{ party: { kind: "Individual", name: "Sam" } }],
        identity: { id: "123", login: "sample" }, can_remember: true } });
    }
    if (operation === "select") {
      const { person } = request.postDataJSON();
      expect(person.identifier).toBe("sam-2");
      return route.fulfill({ json: { state: "review", relationships: [], existing: false,
        remember: false, disconnect: false, identity: { id: "123", login: "sample" }, person } });
    }
    if (operation === "poll" && expires) return route.fulfill({ status: 403 });
    return route.fulfill({ json: { state: "pending", user_code: "DEMO-TEST",
      remaining_ms: expires ? 500 : 30000, verification_uri: "https://github.com/login/device" } });
  });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const press = name => setup.getByRole("button", { name, exact: true }).press("Enter");
  await press("Approve on GitHub");
  await expect(setup).toContainText("DEMO-TEST");
  // macOS WebKit uses Option-Tab to include links and buttons.
  const tab = browserName === "webkit" && process.platform === "darwin" ? "Alt+Tab" : "Tab";
  const approval = setup.getByRole("group", { name: /Open .*DEMO-TEST/ });
  await expect(approval).toBeFocused();
  await expect(approval).toHaveAccessibleDescription(
    /Clipboard history may keep a copy of this code\. Return here to review your GitHub login and ID/,
  );
  await expect(setup).toContainText("Moonrockz Mission Control");
  await expect(setup).toContainText("Return here to review your GitHub login and ID");
  const device = setup.getByRole("link", { name: "github.com/login/device" });
  await expect(device).toHaveAttribute("href", "https://github.com/login/device");
  await expect(device).toHaveAttribute("target", "_blank");
  await expect(device).toHaveAttribute("rel", "noopener noreferrer");
  await page.keyboard.press(tab);
  await expect(device).toBeFocused();
  await page.keyboard.press(tab);
  await expect(setup.getByRole("button", { name: "Copy code and open GitHub", exact: true })).toBeFocused();
  await page.keyboard.press(tab);
  await expect(setup.getByRole("button", { name: "Copy code", exact: true })).toBeFocused();
  await page.keyboard.press(tab);
  await expect(setup.getByRole("button", { name: "Cancel", exact: true })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect.poll(() => operations.includes("cancel")).toBe(true);
  await expect(setup).not.toContainText("DEMO-TEST");
  expires = true;
  await press("Approve on GitHub");
  await expect(setup.getByRole("alert")).toContainText("expired");
  expect(operations).not.toContain("poll");
  await expect(setup).not.toContainText("DEMO-TEST");
  await press("Enter a personal access token");
  const field = setup.getByLabel("GitHub personal access token");
  await expect(field).toHaveAttribute("type", "password");
  await field.fill(marker);
  await press("Verify token");
  await expect(setup).toContainText("@sample");
  expect(received).toBe(true);
  await setup.getByRole("button", { name: /Create my directory record/ }).click();
  await expect(setup.getByLabel("Credential")).toHaveValue("0");
  const name = setup.getByLabel("Name", { exact: true });
  await name.fill("Sam");
  await press("Review link");
  await expect(setup.getByRole("alert")).toContainText("distinct identifier");
  await expect(name).toHaveValue("Sam");
  expect(operations).not.toContain("select");
  await setup.getByLabel("Identifier (optional)").fill("sam-2");
  await press("Review link");
  await expect(setup).toContainText("sam-2");
  expect(operations.filter(operation => operation === "select")).toHaveLength(1);
  expect(operations.filter(operation => operation === "start")).toHaveLength(3);
  await press("Cancel");
  await press("Enter a personal access token");
  await expect(field).toHaveValue("");
  await field.fill(marker);
  await page.reload();
  await connected(page);
  await expect(field).toHaveCount(0);
  const storage = await page.evaluate(() => JSON.stringify([localStorage, sessionStorage]));
  expect(storage).not.toContain(marker);
  expect(storage).not.toContain("DEMO-TEST");
  expect(operations).not.toContain("confirm");
  await press("Continue locally");
  await expect(setup).toContainText("How do you usually work?");
  expect(fs.readFileSync(path.join(machine.instance, "setup.json"), "utf8")).not.toContain(marker);
});

test("guided setup verifies the active user twice and keeps the Individual on disconnect", async ({ page, machine }) => {
  test.skip(process.platform === "win32", "The test executable uses a POSIX interpreter line.");
  const bin = machine.folder("fixture-tools");
  const userFile = path.join(bin, "current-user.json");
  const changeUser = (id, login) => fs.writeFileSync(userFile, JSON.stringify({ id, login }));
  changeUser("123", "sample");
  fs.writeFileSync(path.join(bin, "gh"), [
    "#!/usr/bin/env node",
    'const args = process.argv.slice(2);',
    'if (args[0] !== "api" || args[1] !== "--hostname" || args[2] !== "github.com" || args[3] !== "user" || args[4] !== "--jq" || args.length !== 6) process.exit(1);',
    'process.stdout.write(require("node:fs").readFileSync(require("node:path").join(__dirname, "current-user.json")));',
  ].join("\n"), { mode: 0o755 });
  machine.setEnv("PATH", bin + path.delimiter + machine.env.PATH);
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const button = name => setup.getByRole("button", { name, exact: true });
  await button("Use active GitHub CLI login").click();
  await setup.getByRole("button", { name: /Create my directory record/ }).click();
  await setup.getByLabel("Name", { exact: true }).fill("Sam");
  await button("Review link").click();
  changeUser("456", "alternate");
  await button("Create my Individual and link GitHub").click();
  await expect(setup.getByRole("alert")).toContainText("changed");
  expect(fs.existsSync(path.join(machine.instance, "setup.json"))).toBe(false);
  changeUser("123", "sample");
  await button("Use active GitHub CLI login").click();
  await setup.getByRole("button", { name: /Create my directory record/ }).click();
  await setup.getByLabel("Name", { exact: true }).fill("Sam");
  await button("Review link").click();
  await button("Create my Individual and link GitHub").click();
  await expect(setup).toContainText("Identity linked");
  await button("Continue").click();
  await expect(setup.getByRole("heading", { name: "How do you usually work?" })).toBeVisible();
  await button("Finish later").click();
  await page.locator("#mc-account-item").click();
  await page.getByRole("button", { name: "My profile and identities" }).click();
  await expect(setup).toContainText("@sample");
  changeUser("456", "alternate");
  await button("Use active GitHub CLI login").click();
  await button("Review link").click();
  await button("This is me · Link GitHub").click();
  await expect(setup).toContainText("Identity linked");
  await expect(setup).toContainText("@alternate");
  await expect(setup).toContainText("@sample");
  await button("Disconnect").first().click();
  await button("Disconnect locally").click();
  await expect(setup).not.toContainText("@sample");
  await expect(setup).toContainText("@alternate");
  await expect(setup).toContainText("Sam");
  const persisted = JSON.parse(fs.readFileSync(path.join(machine.instance, "setup.json"), "utf8"));
  expect(persisted.setup.records).toHaveLength(1);
  expect(persisted.setup.skipped.some(item => item.step === "profile")).toBe(false);
});

test("guided setup shares memberships in both directions and keeps same-name colleagues separate", async ({ page, machine }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, machine.link());
  const setup = page.locator(".mc-setup");
  const act = name => setup.getByRole("button", { name, exact: typeof name === "string" }).click();
  const toggle = name => setup.getByRole("button", { name, exact: true });
  const create = async (team, name, identifier) => {
    await act(team ? /Create a team/ : /Add a person/);
    await setup.getByLabel("Name", { exact: true }).fill(name);
    if (identifier) await setup.getByLabel(/Identifier/).fill(identifier);
    await act("Choose relationships");
  };
  const save = async () => {
    await act("Review changes");
    await act("Save changes");
    await expect(setup).toContainText("Saved in Config DB");
    await act("People and teams");
  };
  await setup.getByLabel("Setup step").selectOption({ label: "People & teams" });
  for (const team of ["Research", "Design"]) {
    await create(true, team);
    await save();
  }
  await create(false, "Sam", "west");
  await save();
  await create(false, "Sam", "east");
  await toggle("Research").click();
  await toggle("Design").click();
  await act("Back");
  await setup.getByLabel("Name", { exact: true }).fill("Samuel");
  await act("Choose relationships");
  await expect(toggle("Research")).toHaveAttribute("aria-pressed", "false");
  await act("Back");
  await setup.getByLabel("Name", { exact: true }).fill("Sam");
  await act("Choose relationships");
  await toggle("Research").click();
  await toggle("Design").click();
  expect(machine.run("setup", "--status")).not.toContain("Sam (east)");
  await save();
  await act(/Research.*View/);
  await act("Edit relationships");
  await expect(toggle("Sam (west)")).toHaveAttribute("aria-pressed", "false");
  await expect(toggle("Sam (east)")).toHaveAttribute("aria-pressed", "true");
  await toggle("Sam (east)").click();
  await save();
  const status = machine.run("setup", "--status");
  expect(status).toContain("Sam (east) belongs to Design");
  expect(status).not.toContain("Sam (east) belongs to Research");
  expect(status).not.toContain("Sam (west) belongs");
  expect(status).not.toContain("Account · Individual");
  expect(await setup.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
});

test("guided setup opens the saved source in Studio", async ({ page, machine }) => {
  const repo = machine.gitRepo("studio");
  const output = machine.runWithInput("1\n3\n2\nObservatory\n\n/product.md\n\n\ny\n1\ny\n\n", "setup", repo);
  expect(output).toContain("kb/product.md");
  const other = machine.gitRepo("consumer");
  machine.runWithInput("3\n8\n1\ny\n\n", "setup", other);
  await open(page, machine.link(), "#/home");
  await expect(page.locator(".mc-setup")).toHaveCount(0);
  await page.locator("#mc-open-setup").click();
  const setup = page.locator(".mc-setup");
  await page.locator("#mc-setup-row-product").click();
  await setup.getByRole("button", { name: "Open in Studio" }).click();
  await expect(page.getByRole("tablist", { name: "Studio mode" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Edit Observatory" })).toBeVisible();
  await page.locator("#mc-studio-title").fill("Revised Observatory");
  await page.locator("#mc-studio-save").click();
  await expect.poll(() => fs.readFileSync(path.join(repo, "kb/product.md"), "utf8")).toContain("Revised Observatory");
  expect(machine.git(other, "status", "--porcelain")).toBe("");
});

test("leadership personas carry between terminal setup and Today", async ({ page, machine }) => {
  machine.runWithInput("6\n\n", "setup");
  expect(machine.run("setup", "--status")).toContain("product-director");
  await open(page, machine.link("platform"), "#/home");
  await title(page, "Which product priorities are at risk?");
  await page.locator("#mc-account-item").click();
  const picker = page.getByRole("combobox", { name: "Default persona" });
  await expect(picker).toHaveValue("product-director");
  await picker.selectOption("team-lead");
  await picker.press("Escape");
  await title(page, "Where does the team need help or coordination?");
  await expect.poll(() => machine.run("setup", "--status")).toContain("team-lead");
});

test("People manages scoped leadership before a project exists", async ({ page, machine }) => {
  await open(page, machine.link());
  await stripItem(page, "People").click();
  const people = page.locator(".mc-people");
  const section = name => page.getByRole("button", { name, exact: true }).click();
  const click = name => people.getByRole("button", { name, exact: typeof name === "string" }).click();
  const create = async (action, name) => {
    await click(action);
    await people.getByLabel("Name", { exact: true }).fill(name);
    await click("Choose relationships");
  };
  const save = async () => {
    await click("Review changes");
    await click("Save changes");
    await expect(people).toContainText("Saved in Config DB");
    await click("Done");
  };
  await title(page, "Directory");
  await section("Teams");
  await create("Create a team", "Platform");
  await save();
  await section("Directory");
  await create("Add a person", "Sarah Chen");
  await click("Team Lead · Platform (Team)");
  await click("Engineering Lead · Platform (Team)");
  expect(machine.run("setup", "--status")).not.toContain("Sarah Chen");
  await save();
  await section("Roles");
  await expect(people.locator(".mc-people-row")).toHaveCount(2);
  await section("Teams");
  await expect(people).toContainText("Team Lead · Sarah Chen");
  await section("Responsibilities");
  await expect(people).toContainText("No product owners yet");
  await section("Organization");
  await expect(people).toContainText("Create a group");
  await stripItem(page, "Home").click();
  await page.keyboard.press("8");
  await expect(stripItem(page, "People")).toHaveAttribute("aria-current", "page");
  await section("Directory");
  await click(/Sarah Chen/);
  await click("Edit relationships");
  await click("Team Lead · Platform (Team)");
  await save();
  const status = machine.run("setup", "--status");
  expect(status).toContain("Sarah Chen holds Engineering Lead in Platform");
  expect(status).not.toContain("Sarah Chen holds Team Lead");
  expect(status).not.toContain("Sarah Chen belongs to");
  await stripItem(page, "Linked Data").click();
  await page.getByRole("button", { name: "Open People", exact: true }).click();
  await expect(people).toContainText("Sarah Chen");
  await stripItem(page, "Home").click();
  await openPalette(page);
  await palette(page).fill("Go to People");
  await page.keyboard.press("Enter");
  await expect(people).toContainText("Sarah Chen");
  await page.setViewportSize({ width: 390, height: 844 });
  await people.getByLabel("Search the directory").fill("8");
  await expect(people).toContainText("No matches");
  await people.getByLabel("Search the directory").fill("Platform");
  await expect(people).toContainText("Sarah Chen");
  expect(await people.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
});

test("Processes keeps the Plan change while inspecting populated, empty and terminal stages", async ({ page, machine }) => {
  const repo = machine.gitRepo("resource-library");
  const review = "Check examples, links and suitability for public use";
  const file = (name, text) => {
    const target = path.join(repo, name);
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.writeFileSync(target, text);
  };
  file(".mission-control/workflow.toml", 'preset = "share-resource"\n');
  file(".mission-control/workflows/share.yaml", `workflow: share-resource
title: Share a resource
initial: propose
stages:
  - id: propose
    label: Describe the need and intended readers
    requires: [{kind: proposal}]
    produces: [{kind: task-list}]
  - id: verify
    label: ${review}
    requires: [{kind: proposal}]
    produces: [{kind: check-result}, {kind: review-verdict}]
  - id: publish
    label: Publish the reviewed resource
    requires: [{kind: review-verdict}]
    produces: [{kind: pull-request}]
  - id: published
    label: Published
    requires: [{kind: pull-request}]
transitions:
  - {from: propose, to: verify}
  - {from: verify, to: publish}
  - {from: publish, to: published}
`);
  seedBilling(repo);
  file("openspec/changes/share-guide/proposal.md", "# Share a guide\n\n## Why\nHelp readers find the guide.\n");
  file("openspec/changes/share-guide/design.md", "# Design\n\nLink to the guide.\n");
  const link = machine.link("resource-library");
  await open(page, link, `#/projects/${machine.projectId("resource-library")}`);
  const main = page.getByRole("main");
  const button = name => main.getByRole("button", { name, exact: true });
  const workflow = button("Share a resource — View workflow in Processes");
  const card = main.locator(".mc-zen-card", { hasText: "Share a guide" });
  await expect(workflow).toBeVisible();
  await card.press("Enter");
  await expect(card).toHaveAttribute("aria-expanded", "true");
  await page.keyboard.press("Escape");
  // The card keeps focus while its inspector is open. Wait for the close, which
  // focuses the card again and could otherwise take the next key.
  await expect(card).toHaveAttribute("aria-expanded", "false");
  await expect(card).toBeFocused();
  const route = new URL(page.url()).hash;
  await workflow.press("Enter");
  await expect(button("Workflow")).toBeFocused();
  const stages = main.getByRole("group", { name: "Share a resource stages" });
  const details = main.getByRole("region", { name: "Stage details" });
  await expect(stages.getByRole("button")).toHaveCount(4);
  await expect(details).toContainText("Present");
  await expect(details).toContainText("Missing");
  await expect(main.locator(".mc-chip-btn")).toHaveCount(0);
  await expect(main).not.toContainText("moonrockz/");
  const other = button(review + " (1)");
  await other.press("Enter");
  await expect(details.getByRole("heading", { name: review })).toBeVisible();
  await expect(details).toContainText("Proposal");
  await expect(details).toContainText("Review verdict");
  await expect(details).not.toContainText(/Present|Missing|Not tracked|Stale/);
  const capture = page.locator("#capture-feedback");
  const context = page.getByLabel("Where you noticed it");
  const source = "resource-library · Processes · Workflow · Share a resource";
  await capture.press("Enter");
  await expect(context).toHaveValue(source + " · " + review);
  await context.fill("My own description");
  await page.keyboard.press("Escape");
  await expect(context).toHaveCount(0);
  await expect(capture).toBeFocused();
  await button("BPMN 2.0").press("Space");
  await expect(button("BPMN 2.0")).toHaveAttribute("aria-pressed", "true");
  await expect(other).toHaveAttribute("aria-pressed", "true");
  await page.getByRole("button", { name: /^Find/ }).click();
  const palette = page.locator("#palette-field");
  await palette.fill("Add feedback");
  await expect(page.getByRole("option", { name: /Add feedback/ })).toBeVisible();
  await palette.press("Enter");
  await expect(context).toHaveValue(source + " · " + review);
  const size = page.viewportSize();
  await page.setViewportSize({ width: 320, height: 820 });
  await expect(context).toBeVisible();
  expect(await context.evaluate(el => el.scrollWidth - el.clientWidth)).toBeLessThanOrEqual(1);
  await page.setViewportSize(size);
  await page.keyboard.press("Escape");
  await expect(context).toHaveCount(0);
  await expect(other).toHaveAttribute("aria-pressed", "true");
  await expect(details).not.toContainText(/Present|Missing|Not tracked|Stale/);
  const empty = button("Publish the reviewed resource");
  await empty.press("Enter");
  await button("State Machine").press("Enter");
  await expect(empty).toHaveAttribute("aria-pressed", "true");
  await expect(details).toContainText("Pull request");
  await expect(details).not.toContainText(/Present|Missing|Not tracked|Stale/);
  await page.keyboard.press("Escape");
  await expect(empty).toBeFocused();
  await expect(details).toHaveCount(0);
  await button("Published").press("Enter");
  await expect(details).toContainText("Pull request");
  await button("Close stage details").press("Enter");
  await expect(button("Published")).toBeFocused();
  await other.press("Enter");
  // Keep the same selection through appearance changes and high contrast.
  await page.getByRole("button", { name: /Customize appearance and branding/ }).click();
  const settings = page.getByRole("region", { name: "Settings" });
  await settings.getByRole("group", { name: "Color scheme" }).getByRole("button", { name: "Cobalt" }).click();
  await settings.getByRole("button", { name: "Dark", exact: true }).click();
  await settings.getByRole("group", { name: "Contrast", exact: true }).getByRole("button", { name: "High" }).click();
  await page.keyboard.press("Escape");
  await expect(page.locator(".mc-shell-root")).toHaveAttribute("data-contrast", "high");
  await expect(other).toHaveAttribute("aria-pressed", "true");
  for (const width of [375, 320]) {
    await page.setViewportSize({ width, height: 820 });
    for (const diagram of ["State Machine", "BPMN 2.0"]) {
      await button(diagram).press("Enter");
      for (let i = 0; i < 3; i++) await button("Zoom in").click();
      await expect(button("Zoom in")).toBeDisabled();
      await stages.getByRole("button").first().focus();
      await page.keyboard.press("ArrowDown");
      await expect(other).toBeFocused();
      await expect(other).toBeInViewport({ ratio: 0.99 });
      await expect(other).toHaveAttribute("aria-pressed", "true");
      expect(await other.evaluate(el => getComputedStyle(el).outlineStyle)).not.toBe("none");
      expect(await stages.getByRole("button").evaluateAll(nodes => nodes.every((node, i) =>
        node.scrollWidth <= node.clientWidth + 1 && node.scrollHeight <= node.clientHeight + 1 &&
        (!i || node.getBoundingClientRect().top >= nodes[i - 1].getBoundingClientRect().bottom)
      ))).toBe(true);
      expect(await main.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
      await expect(button("Navigate Back")).toBeInViewport();
      await button("Fit diagram").click();
    }
  }
  await button("Navigate Back").click();
  await expect(workflow).toBeFocused();
  await expect(card).toHaveClass(/selected/);
  await expect(button("Board")).toHaveAttribute("aria-pressed", "true");
  expect(new URL(page.url()).hash).toBe(route);
  const lane = button(review + " — View stage in Processes");
  await lane.press("Enter");
  await expect(other).toHaveAttribute("aria-pressed", "true");
  await expect(details).not.toContainText(/Present|Missing|Not tracked|Stale/);
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(lane).toBeFocused();
  await expect(card).toHaveClass(/selected/);
});

for (const cycle of [false, true]) {
  test(`Processes keeps both ends of a long ${cycle ? "cyclic" : "reversed"} workflow reachable`, async ({ page, machine }) => {
    const repo = machine.gitRepo("long-resource");
    const dir = path.join(repo, ".mission-control");
    fs.mkdirSync(path.join(dir, "workflows"), { recursive: true });
    fs.writeFileSync(path.join(dir, "workflow.toml"), 'preset = "long-resource"\n');
    const ids = ["propose", ...Array.from({ length: 10 }, (_, i) => "review-" + i), "published"];
    const stages = ids.map(id => "  - {id: " + id + ", label: Inspect the full stage name for " + id + "}");
    const edges = ids.slice(1).map((to, i) => "  - {from: " + ids[i] + ", to: " + to + "}");
    if (cycle) edges.push("  - {from: published, to: propose}");
    else stages.reverse();
    fs.writeFileSync(path.join(dir, "workflows", "long.yaml"),
      ["workflow: long-resource", "title: Long resource", "initial: propose", "stages:", ...stages,
       "transitions:", ...edges, ""].join("\n"));
    seedBilling(repo);
    await page.setViewportSize({ width: 1024, height: 820 });
    await open(page, machine.link("long-resource"), `#/projects/${machine.projectId("long-resource")}`);
    const main = page.getByRole("main");
    const button = name => main.getByRole("button", { name, exact: true });
    await button("Long resource — View workflow in Processes").click();
    const nodes = main.locator(".mc-flow-stage");
    await expect(nodes).toHaveCount(ids.length);
    await expect(nodes.first()).toContainText(cycle ? "propose" : "published");
    for (const diagram of ["State Machine", "BPMN 2.0"]) {
      await button(diagram).click();
      await expect(main.locator(".mc-flow-start")).toHaveCount(0);
      for (const zoom of [100, 175]) {
        if (zoom === 175) for (let n = 0; n < 3; n++) await button("Zoom in").click();
        await nodes.nth(5).focus();
        for (const [key, boundary] of [["End", nodes.last()], ["Home", nodes.first()]]) {
          await page.keyboard.press(key);
          await expect(boundary).toBeFocused();
          await expect(boundary).toBeInViewport({ ratio: 0.99 });
        }
      }
      await button("Reset zoom").click();
    }
  });
}

function calendarWorkspace(machine, withProvider = false) {
  const repo = machine.gitRepo("calendar");
  const bundle = path.join(repo, "kb", "calendar");
  fs.mkdirSync(bundle, { recursive: true });
  fs.writeFileSync(path.join(bundle, "index.md"), '---\nokf_version: "0.3"\ntitle: Calendar\n---\n');
  const bin = machine.folder("calendar-tools");
  const home = machine.folder("calendar-home");
  const tools = isolateProviderHome(machine, home);
  const exe = path.join(bin, process.platform === "win32" ? "gh.exe" : "gh");
  const build = spawnSync("bun", ["build", "--compile", "--no-compile-autoload-dotenv", "--no-compile-autoload-bunfig",
    path.join(__dirname, "fixtures", "calendar-issue.js"), "--outfile", exe],
    { cwd: home, env: { HOME: home, USERPROFILE: home, PATH: process.env.PATH, SystemRoot: process.env.SystemRoot },
      windowsHide: true, encoding: "utf8", timeout: 30000 });
  if (build.status !== 0) throw new Error("Cannot build offline GitHub fixture. " + build.stderr);
  machine.setEnv("PATH", [bin, ...tools].join(path.delimiter));
  if (withProvider) {
    setupProvider(machine);
    machine.setEnv("PATH", [bin, machine.env.PATH].join(path.delimiter));
  }
  machine.run("project", "add", repo);
  return repo;
}

const calendarURL = "https://github.com/example/calendar/issues/42";
function planIssue(machine, repo, ref, answers) {
  const result = spawnSync(cli, ["work", "plan", ref], {
    cwd: repo, env: machine.env, input: answers.join("\n") + "\n",
    windowsHide: true, encoding: "utf8", timeout: 40_000,
  });
  if (result.status !== 0) throw new Error(hideSecrets(result.stderr || "Issue planning stopped."));
  return result.stdout;
}

test("Issue planning in the CLI keeps manual fields and saves only an edited, reviewed response", async ({ machine }) => {
  const repo = calendarWorkspace(machine, true);
  const input = setupExecutable(machine.root) + ".stdin";
  const file = path.join(repo, "openspec", "changes", "calendar-reminders", "proposal.md");
  const first = planIssue(machine, repo, calendarURL, [
    "Track and continue", "New change", "calendar-reminders", "Why", "My first reason",
    "Draft with AI", "", "What changes", "Keep the alert", "Preview before saving", "", "", "yes", "",
  ]);
  expect(first).toContain("mission-control config claude");
  expect(first).toContain("My first reason");
  expect(fs.existsSync(input)).toBe(false);
  expect(fs.existsSync(file)).toBe(false);
  const item = first.match(/Tracked · (work-\S+)/)[1];
  machine.runWithInput("6\napi key\nsave\n\n", "config", "claude");
  const reviewed = planIssue(machine, repo, item, [
    "New change", "calendar-reminders", "What changes", "My manual scope",
    "Draft with AI", "", "yes", "Edit and use", "My revised reason", "yes",
    "Preview before saving", "yes", "Import to Knowledge", "1", "Producer reference",
    "pm:maya", "Preview before saving", "yes", "Follow privately on Today", "",
  ]);
  expect(reviewed).toContain("People miss reminders.");
  expect(reviewed).toContain("Following privately");
  const sent = fs.readFileSync(input, "utf8");
  expect(JSON.parse(sent).sources).toHaveLength(1);
  expect(sent).not.toMatch(/I_PRIVATE_42|My manual scope|github\.com|calendar-reminders/);
  const proposal = fs.readFileSync(file, "utf8");
  expect(proposal).toContain("My revised reason");
  expect(proposal).toContain("My manual scope");
  expect(proposal).not.toMatch(/People miss reminders|I_PRIVATE_42/);
  const draft = fs.readFileSync(path.join(repo, "kb", "calendar", "calendar-reminders.md"), "utf8");
  expect(draft).toContain("My manual scope");
  expect(draft).toContain("status: Draft");
  expect(draft).not.toContain("I_PRIVATE_42");
  expect(reviewed).not.toContain("Mark reviewed Draft Ready");
  const handoff = planIssue(machine, repo, item, [
    "Request handoff review", "pm:maya", "yes", "Mark reviewed Draft Ready", "pm:maya", "yes",
    "Request handoff review", "pm:maya", "yes", "Hand off the reviewed revision",
    "pm:maya", "review:calendar", "test,lint", "yes", "",
  ]);
  expect(handoff).toContain("Handoff · Recorded");
  expect(handoff).toContain("Change calendar-reminders from revision");
  expect(fs.readFileSync(file, "utf8")).toBe(proposal);
  expect(fs.readFileSync(input, "utf8")).toBe(sent);
});

test("Issue planning in the CLI cancels a real pending turn without losing the unsaved draft", async ({ machine }) => {
  test.skip(process.platform === "win32", "A POSIX pseudo-terminal is required for this cancellation check.");
  const repo = calendarWorkspace(machine, true);
  const first = planIssue(machine, repo, calendarURL, ["Track only"]);
  const item = first.match(/Tracked · (work-\S+)/)[1];
  machine.runWithInput("6\napi key\nsave\n\n", "config", "claude");
  const exe = setupExecutable(machine.root);
  fs.writeFileSync(exe + ".wait", "");
  const term = require("node:child_process").spawn("bun", [path.join(__dirname, "fixtures", "issue-terminal.js"), cli, item], {
    cwd: repo, env: { ...machine.env, SETUP_PATH: machine.env.PATH, PATH: process.env.PATH },
  });
  let result = "";
  term.stdout.on("data", chunk => { result += chunk.toString(); });
  term.stderr.resume();
  try {
    await expect.poll(() => fs.existsSync(exe + ".started")).toBe(true);
    term.stdin.write("\n");
    await expect.poll(() => result.includes("preserved")).toBe(true);
    await expect.poll(() => term.exitCode).toBe(0);
    expect(fs.existsSync(path.join(repo, "openspec", "changes", "calendar-reminders", "proposal.md"))).toBe(false);
  } finally {
    term.stdin.end();
  }
});

test("Issue planning preserves edits through Claude Code settings and returns to the followed row", async ({ page, machine }) => {
  const repo = calendarWorkspace(machine);
  const bundle = path.join(repo, "kb", "calendar");
  await open(page, machine.link(), "#/home");
  const pressButton = async name => {
    const button = page.getByRole("button", { name, exact: true });
    await expect(button).toBeEnabled();
    await button.press("Enter");
  };
  await pressButton("Track issue");
  const editor = page.locator(".mc-issue-scroll");
  const heading = name => editor.getByRole("heading", { name, exact: true });
  const field = name => editor.getByRole("textbox", { name, exact: true });
  await expect(heading("Track a GitHub issue")).toBeFocused();
  await field("Issue URL").fill("https://github.com/example/calendar/issues/42");
  await pressButton("Inspect issue");
  await pressButton("Track & continue");
  await field("Change name").fill("calendar-reminders");
  await field("Why").fill("Preserve my edits");
  await pressButton("Today");
  await expect(page.getByRole("button", { name: /Keep reminders when events move.*Following privately/ })).toHaveCount(0);
  await pressButton("Track issue");
  await pressButton("example/calendar #42 · Keep reminders when events move");
  await pressButton("Choose OpenSpec change");
  await expect(field("Why")).toHaveValue("Preserve my edits");
  await pressButton("Draft with AI");
  await field("Temporary issue excerpt (optional)").fill("Omit this temporary excerpt");
  await pressButton("Review sources");
  await pressButton("Open Claude Code settings");
  const settings = page.getByRole("region", { name: "Settings", exact: true });
  await expect(settings.getByRole("heading", { name: "Claude Code", exact: true })).toBeVisible();
  await pressButton("Change default");
  const connection = settings.getByRole("combobox", { name: "Default connection" });
  await expect(connection).toBeFocused();
  const originalViewport = page.viewportSize();
  await page.setViewportSize({ width: 390, height: 740 });
  await page.emulateMedia({ forcedColors: "active" });
  await expect(connection).toBeFocused();
  expect(await settings.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  await page.emulateMedia({ forcedColors: "none" });
  await page.setViewportSize(originalViewport);
  await connection.selectOption("api-key");
  await expect(settings).toContainText("Credits or charges may apply");
  await pressButton("Cancel");
  await expect(settings.getByRole("button", { name: "Change default" })).toBeFocused();
  await pressButton("Change default");
  await connection.selectOption("subscription");
  await pressButton("Save default");
  await expect(settings).toContainText("Default saved for new requests.");
  await pressButton("Use a different connection for assistance");
  await settings.getByRole("combobox", { name: "Assistance connection" }).selectOption("api-key");
  await pressButton("Save override");
  await expect(settings).toContainText("Override saved. Agents and Studio are unchanged.");
  await pressButton("Use account default");
  await pressButton("Restore default");
  await expect(settings).toContainText("Assistance now follows your account default.");
  await pressButton("Review diagnostics");
  await settings.getByLabel("Stage").selectOption("Agent follow-up");
  const summary = settings.getByLabel("Diagnostic summary");
  await expect(summary).toHaveValue(/agent_followup/);
  await expect(summary).not.toHaveValue(/Preserve my edits|Omit this temporary|I_PRIVATE_42|github\.com/);
  await summary.fill("Reviewed locally");
  await pressButton("Discard summary");
  await expect(summary).toHaveCount(0);
  await pressButton("Back to Workspace");
  await pressButton("Review sources");
  await pressButton("Prepare handoff");
  const request = JSON.parse(await field("Request for Claude Code").inputValue());
  expect.soft(JSON.stringify(request)).not.toMatch(/Preserve my edits|Omit this temporary|I_PRIVATE_42|github\.com/);
  expect(request.sources).toHaveLength(1);
  const returned = JSON.stringify({ stamp: request.stamp, suggestions: [
    { field: "why", text: "Do not replace the manual explanation", evidence: request.sources[0].reference },
    { field: "changes", text: "Preserve reminders when rescheduling", evidence: request.sources[0].reference },
  ] });
  await field("Returned JSON").fill(returned.padEnd(65536, " ") + "x");
  await pressButton("Validate response");
  await expect(editor.getByRole("alert")).toContainText("does not match");
  await field("Returned JSON").fill(returned);
  await pressButton("Validate response");
  await expect(editor.getByRole("checkbox", { name: "Why" })).not.toBeChecked();
  await pressButton("Apply to draft");
  await expect(field("Why")).toHaveValue("Preserve my edits");
  await expect(field("What changes")).toHaveValue("Preserve reminders when rescheduling");
  const proposal = path.join(repo, "openspec", "changes", "calendar-reminders", "proposal.md");
  expect(fs.existsSync(proposal)).toBe(false);
  await pressButton("Preview proposal");
  await expect(editor).toContainText("Preserve my edits");
  expect(fs.existsSync(proposal)).toBe(false);
  await pressButton("Create draft");
  await pressButton("Import to Knowledge");
  await pressButton("Check scope");
  await field("Temporary Knowledge excerpt (optional)").fill("Only one-time reminders are in scope.");
  await editor.getByRole("checkbox", { name: "Include this excerpt" }).check();
  await pressButton("Review sources");
  await expect(editor).toContainText("Only one-time reminders are in scope.");
  await expect(editor).toContainText("Provider host");
  await pressButton("Continue manually");
  await expect(editor.getByRole("button", { name: "Check scope" })).toBeFocused();
  await page.setViewportSize({ width: 390, height: 844 });
  await page.emulateMedia({ colorScheme: "dark", contrast: "more" });
  await field("Producer").fill("pm:maya");
  expect.soft(await editor.evaluate(e => e.scrollWidth <= e.clientWidth)).toBe(true);
  await pressButton("Preview import");
  await pressButton("Create KB draft & link");
  await expect(heading("Product intent")).toBeVisible();
  const product = fs.readFileSync(path.join(bundle, "calendar-reminders.md"), "utf8");
  expect.soft(product).not.toMatch(/I_PRIVATE_42|Omit this temporary/);
  expect.soft(fs.readFileSync(proposal, "utf8")).not.toMatch(/I_PRIVATE_42|Omit this temporary/);
  await pressButton("Issue");
  await pressButton("Follow privately on Today");
  await expect(editor.getByRole("button", { name: "Stop following" })).toBeVisible();
  await pressButton("Today");
  const selected = page.getByRole("button", { name: /Keep reminders when events move.*Following privately/ });
  await expect(selected).toBeFocused();
  await page.getByRole("button", { name: /Knowledge · Draft/ }).press("Enter");
  await expect(heading("Product intent")).toBeFocused();
  const original = fs.readFileSync(proposal, "utf8");
  await field("Producer").fill("pm:maya");
  await pressButton("Preview handoff review");
  await pressButton("Request handoff review");
  await pressButton("Preview Ready status");
  await pressButton("Mark Ready");
  await expect(editor).toContainText("The Ready revision has not been recorded");
  await expect(editor.getByRole("button", { name: "Preview handoff", exact: true })).toHaveCount(0);
  await pressButton("Review Ready revision");
  await pressButton("Request handoff review");
  await field("Review evidence").fill("review:calendar");
  await field("Required checks (comma separated)").fill("test,lint");
  await pressButton("Preview handoff");
  await pressButton("Confirm handoff");
  await expect(heading("Delivery evidence")).toBeFocused();
  await expect(editor).toContainText("No merge recorded");
  expect(fs.readFileSync(proposal, "utf8")).toBe(original);
  await pressButton("Today");
  await expect(selected).toBeFocused();
  await pressButton("Manage following");
  await pressButton("Stop following");
  await expect(editor.getByRole("button", { name: "Follow privately on Today" })).toBeVisible();
  await pressButton("Today");
  await expect(selected).toHaveCount(0);
  expect(fs.readFileSync(proposal, "utf8")).toBe(original);
});

test("Issue planning in the web client cancels, retries and edits an isolated request before saving", async ({ page, machine }) => {
  const checkRoots = conflictingProviderHome(machine);
  const repo = calendarWorkspace(machine, true);
  checkRoots();
  machine.runWithInput("6\napi key\nsave\n\n", "config", "claude");
  const exe = setupExecutable(machine.root);
  await open(page, machine.link(), "#/home");
  const press = name => page.getByRole("button", { name, exact: true }).press("Enter");
  const editor = page.locator(".mc-issue-scroll");
  const field = name => editor.getByRole("textbox", { name, exact: true });
  await press("Track issue");
  await field("Issue URL").fill(calendarURL);
  await press("Inspect issue");
  await press("Track & continue");
  await field("Change name").fill("calendar-reminders");
  await field("What changes").fill("Keep the time");
  await press("Draft with AI");
  await press("Review sources");
  await expect(editor).toContainText("Provider host");
  expect(fs.existsSync(exe + ".stdin")).toBe(false);
  fs.writeFileSync(exe + ".wait", "");
  await press("Get suggestions");
  await expect.poll(() => fs.existsSync(exe + ".started")).toBe(true);
  await press("Cancel");
  await expect(field("What changes")).toHaveValue("Keep the time");
  fs.unlinkSync(exe + ".wait");
  await press("Draft with AI");
  await press("Review sources");
  fs.writeFileSync(exe + ".exit", "");
  await press("Get suggestions");
  await expect(editor.getByRole("alert")).toBeVisible();
  await expect(editor).not.toContainText("Private provider diagnostic");
  fs.unlinkSync(exe + ".exit");
  await press("Review sources");
  await press("Get suggestions");
  await expect(field("Why")).toHaveValue("People miss reminders.");
  await field("Why").fill("Revised explanation");
  await press("Apply to draft");
  await expect(field("Why")).toHaveValue("Revised explanation");
  await expect(field("What changes")).toHaveValue("Keep the time");
  expect(fs.readFileSync(exe + ".stdin", "utf8")).not.toMatch(/Keep the time|I_PRIVATE_42|github\.com/);
  expect(fs.existsSync(path.join(repo, "openspec", "changes", "calendar-reminders"))).toBe(false);
});

test("Settings shows build identity for both a stable and an insiders build", async ({ page, machine }) => {
  await open(page, machine.link(), "#/home");
  await page.getByRole("button", { name: "Open Settings" }).click();
  const buildCard = page.getByRole("group", { name: "Build identity" });
  await expect(buildCard).toBeVisible();
  await expect(buildCard).toContainText("stable");
  await expect(buildCard).not.toContainText("Commit");

  const commit = "d00531840aa725dc6a84b3b60e3e72f0c7f32944";
  await page.route("**/*", async route => {
    if (route.request().resourceType() !== "document") return route.continue();
    const response = await route.fetch();
    const html = (await response.text()).replace(
      /<meta name="mc-build" content="[^"]*">/,
      `<meta name="mc-build" content="0.19.0 insiders-42 ${commit}">`,
    );
    await route.fulfill({ response, body: html });
  });
  await page.reload();
  await page.getByRole("button", { name: "Open Settings" }).click();
  await expect(buildCard).toBeVisible();
  await expect(buildCard).toContainText("0.19.0");
  await expect(buildCard).toContainText("insiders");
  await expect(buildCard).toContainText("insiders-42");
  await expect(buildCard).toContainText("42");
  await expect(buildCard).toContainText(commit);
});
