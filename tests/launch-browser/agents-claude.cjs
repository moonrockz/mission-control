const { expect } = require("@playwright/test");
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");

function managedClaude(machine, override) {
  const bin = path.join(machine.root, "bin");
  const home = path.join(machine.root, "home");
  const config = path.join(home, "managed-config");
  const windows = process.platform === "win32";
  const executable = name => path.join(bin, windows ? name + ".exe" : name);
  fs.mkdirSync(bin);
  fs.mkdirSync(config, { recursive: true });
  const tools = machine.fixtureTools();
  // Keep the launch harness's isolated Git and instance settings only.
  for (const key of Object.keys(machine.env)) {
    if (!/^(GIT_.*|GH_CONFIG_DIR|MISSION_CONTROL_(HOME|INSTANCE|BACKGROUND)|USER|USERNAME|SystemRoot|WINDIR|ComSpec|PATHEXT)$/i.test(key)) {
      delete machine.env[key];
    }
  }
  // The WSL kernel still needs a distribution identity in this clean test environment.
  if (process.platform === "linux" && /microsoft|wsl/i.test(require("node:os").release())) {
    machine.env.WSL_DISTRO_NAME = "fixture-provider";
  }
  const env = {
    HOME: home, USERPROFILE: home, CLAUDE_CONFIG_DIR: config,
    HTTPS_PROXY: "http://127.0.0.1:1", NO_PROXY: "localhost,127.0.0.1",
    SSL_CERT_FILE: path.join(home, "ca.pem"), NODE_EXTRA_CA_CERTS: path.join(home, "ca.pem"),
    CLAUDE_CODE_USE_BEDROCK: "1", AWS_PROFILE: "offline", AWS_REGION: "us-east-1",
  };
  Object.assign(machine.env, env, {
    PATH: [bin, ...tools].join(path.delimiter),
    XDG_CONFIG_HOME: path.join(home, ".config"), APPDATA: path.join(home, "Roaming"),
    LOCALAPPDATA: path.join(home, "Local"), TMPDIR: home, TEMP: home, TMP: home,
  });
  const exe = executable("managed-claude");
  const build = spawnSync("bun", ["build", "--compile", "--no-compile-autoload-dotenv", "--no-compile-autoload-bunfig",
    path.join(__dirname, "fixtures", "managed-claude.js"), "--outfile", exe],
    { cwd: home, env: { HOME: home, USERPROFILE: home, PATH: process.env.PATH, SystemRoot: process.env.SystemRoot },
      windowsHide: true, encoding: "utf8", timeout: 30000 });
  if (build.status !== 0) throw new Error("Cannot build managed Claude fixture. " + build.stderr);
  // Catch any unconfigured PATH lookup for setup, login or fallback.
  for (const name of ["claude", "codex"]) fs.linkSync(exe, executable(name));
  const repo = machine.gitRepo("managed-review");
  const model = "us.anthropic.claude-sonnet-4-6";
  fs.writeFileSync(path.join(bin, "expected.json"), JSON.stringify({ env, repo, model }));
  // Save the Assist-only choice on this account before starting a new server
  // with the legacy policy. Restricted setup cannot require MCP or passthrough.
  if (override) {
    machine.setEnv("ANTHROPIC_MODEL", model);
    const saved = machine.runWithInput(`6\n${override.choice}\nsave\n\n`, "config", "claude");
    expect(saved).toContain("Assistance override · " + override.label);
    machine.run("stop");
    delete machine.env.ANTHROPIC_MODEL;
  }
  const toml = [
    "[agents]", 'default_provider = "claude"', 'max_mutation_policy = "read-only"',
    "[agents.providers.claude]", "command = " + JSON.stringify(exe), "model = " + JSON.stringify(model),
    'mcp_mode = "required"', 'env_passthrough = ["USERPROFILE", "CLAUDE_CODE_USE_BEDROCK", "AWS_PROFILE", "AWS_REGION"]',
    "[agents.providers.codex]", "enabled = false", "",
  ].join("\n");
  const files = [
    [path.join(config, "settings.json"), JSON.stringify({ model })],
    [path.join(config, ".credentials.json"), '{"marker":"unchanged"}'],
    [path.join(home, ".aws", "credentials"), "[offline]\n# empty test profile\n"],
    [env.SSL_CERT_FILE, "# offline CA marker\n"],
    ...[machine.env.XDG_CONFIG_HOME, machine.env.APPDATA, path.join(home, "Library", "Application Support")]
      .map(dir => [path.join(dir, "mission-control", "mission-control.toml"), toml]),
  ];
  for (const [file, value] of files) {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, value);
  }
  return {
    repo,
    finish: () => fs.writeFileSync(path.join(bin, "finish"), ""),
    verifyCalls: ({ studio = false } = {}) => {
      const calls = fs.readFileSync(path.join(bin, "calls.jsonl"), "utf8").trim().split("\n").map(line => JSON.parse(line));
      const ordinary = { command: "managed-claude", changed: [], hasKey: false };
      const probes = calls.filter(call => call.kind !== "turn");
      for (const flag of ["--version", "--help"]) {
        expect.soft(probes).toContainEqual({ ...ordinary, kind: flag, setupProbe: false });
      }
      for (const probe of probes) {
        expect.soft(probe).toEqual({ ...ordinary, kind: expect.stringMatching(/^--(version|help)$/), setupProbe: false });
      }
      const handles = studio ? ["new"] : ["new", "same"];
      expect.soft(calls.filter(call => call.kind === "turn")).toEqual(handles.map(resume => ({
        ...ordinary, kind: "turn", workspace: true, model: true, tools: true, readOnlyMcp: true,
        stream: true, restricted: true, setupFlags: [], resume, prompt: true, studioScratch: studio,
      })));
    },
    verifyFiles: () => {
      for (const [file, value] of files) expect.soft(fs.readFileSync(file, "utf8")).toBe(value);
      expect(fs.readdirSync(config).sort()).toEqual([".credentials.json", "settings.json"]);
    },
  };
}

module.exports = ({ test, open, title, stripItem }) => {
  for (const override of [
    null,
    { usage: "ApiKey", choice: "2", label: "API key" },
    { usage: "Subscription", choice: "1", label: "Subscription" },
    { usage: "ExistingConnection", choice: "3", label: "Existing Claude Code connection" },
  ]) {
    const scenario = override ? override.usage + " assistance override" : "no saved preference";
    test(`Agents panel streams and resumes managed Claude with ${scenario}`, async ({ page, machine }) => {
      const provider = managedClaude(machine, override);
      machine.run("project", "add", provider.repo);
      const preferences = () => fs.readdirSync(machine.instance)
        .filter(name => /^claude-preferences-.*\.json$/.test(name))
        .map(name => fs.readFileSync(path.join(machine.instance, name), "utf8"));
      const saved = preferences();
      expect(saved).toHaveLength(override ? 1 : 0);
      if (override) {
        const current = machine.run("config", "claude");
        expect(current).toContain("Assistance override · " + override.label);
        expect(current).toContain("Account default · Inherit trusted Claude Code");
      }
      const id = machine.projectId("managed-review");
      // Check the actual client traffic without retaining any messages or URLs.
      let assistanceRequests = 0;
      page.on("websocket", ws => ws.on("framesent", ({ payload }) => {
        if (/setup_assist|CheckMethod|CheckAccount|SaveMethod|SaveDefault|ClearMethod|ResetDefault/.test(String(payload))) {
          assistanceRequests++;
        }
      }));
      const link = machine.run("web", "--no-open");
      await open(page, link, `#/projects/${id}`);
      await title(page, "managed-review");
      await stripItem(page, "Agents").click();
      const panel = page.locator("[data-agent-workspace]");
      const promptForConnection = page.getByText(/Claude Code Preferences|Choose a connection|Sign in to Claude|Reauthenticate/i);
      await expect(promptForConnection).toHaveCount(0);
      const picker = panel.locator("#agent-provider");
      await picker.click();
      const claude = panel.locator('[data-provider-id="claude"]');
      await expect(claude).toContainText("2.1.339-managed");
      await claude.click();
      await expect(picker).toBeFocused();
      await expect(picker).toContainText("Claude Code");
      await expect(panel.getByLabel("Mutation policy")).toHaveValue("Read-only");
      await expect(panel.locator('[data-mutation-policy="Workspace write"]')).toHaveAttribute("aria-disabled", "true");
      await expect(panel.getByLabel("Model", { exact: true })).toHaveValue("");
      const prompt = panel.getByLabel("Prompt", { exact: true });
      await prompt.fill("Review this workspace");
      await expect(prompt).toHaveValue("Review this workspace");
      await panel.locator('[data-agent-submit="start"]').click();
      const turns = panel.locator("[data-turn-id]");
      try {
        await expect(turns).toContainText("Reading workspace", { timeout: 30000 });
        await expect(panel.getByRole("button", { name: "Cancel turn" })).toBeVisible();
      } finally {
        provider.finish();
      }
      await expect(turns).toContainText("Reading workspace complete");
      const session = page.locator(".mc-agent-session-card");
      await expect(session).toHaveCount(1);
      await expect(session).toHaveAttribute("data-session-id", /.+/);
      const sid = await session.getAttribute("data-session-id");
      const followUp = panel.getByLabel("Follow-up prompt");
      await followUp.fill("Continue the review");
      await panel.locator('[data-agent-submit="turn"]').click();
      await expect(turns).toHaveCount(2);
      await expect(turns.last()).toContainText("Continuing review complete");
      await expect(followUp).toBeVisible();
      await expect(session).toHaveCount(1);
      await expect(session).toHaveAttribute("data-session-id", sid);
      await expect(session).toHaveAttribute("aria-current", "true");
      await expect(promptForConnection).toHaveCount(0);
      expect.soft(assistanceRequests).toBe(0);
      provider.verifyCalls();
      expect.soft(preferences()).toEqual(saved);
      provider.verifyFiles();
    });
  }

  test("CLI health, discovery and resume preserve managed Claude", async ({ machine }) => {
    const provider = managedClaude(machine);
    const records = (...args) => machine.run(...args).split("\n").map(line => JSON.parse(line));
    const checks = records("doctor", "--format", "jsonl").map(row => row["doctor.check"]);
    expect(checks.find(check => check?.id === "agents.providers")).toMatchObject({
      status: "pass", summary: expect.stringContaining("claude (2.1.339-managed)"),
    });
    machine.run("project", "add", provider.repo);
    const providers = records("agent", "providers", "--format", "jsonl").map(row => row.provider);
    expect(providers.find(p => p.id === "claude")).toMatchObject({
      availability: { Available: { version: "2.1.339-managed" } }, effective_allowed_mutations: ["ReadOnly"],
    });
    provider.finish();
    const first = records("agent", "start", "--provider", "claude", "--workspace", provider.repo,
      "--format", "jsonl", "Review this workspace").at(-1);
    expect(first).toMatchObject({ record: "agent.turn.result", status: "Completed" });
    const next = records("agent", "send", first.session_id, "--format", "jsonl", "Continue the review").at(-1);
    expect(next).toMatchObject({ record: "agent.turn.result", status: "Completed", session_id: first.session_id });
    provider.verifyCalls();
    provider.verifyFiles();
  });

  test("Products Studio preserves managed Claude for Assist form", async ({ page, machine }) => {
    const provider = managedClaude(machine);
    const kb = path.join(provider.repo, "kb", "billing");
    fs.mkdirSync(kb, { recursive: true });
    fs.writeFileSync(path.join(kb, "index.md"), '---\nokf_version: "0.3"\ntitle: Review\n---\n# Review\n');
    fs.writeFileSync(path.join(kb, "product.md"), "---\ntype: Product\ntitle: Billing\ndescription: Existing service.\n---\n\n## Charter\n\nBilling charter.\n");
    machine.git(provider.repo, "add", "kb");
    machine.git(provider.repo, "commit", "-m", "Add Billing product");
    machine.run("project", "add", provider.repo);
    const id = machine.projectId("managed-review");
    await open(page, machine.run("web", "--no-open"), `#/projects/${id}`);
    await title(page, "managed-review");
    await stripItem(page, "Config DB").click();
    await page.locator("#mc-products-new-btn").click();
    await page.getByRole("menuitem", { name: "New Product", exact: true }).click();
    await page.locator("#mc-studio-title").fill("Review");
    await page.locator("#mc-studio-assist-btn").click();
    await expect(page.locator('#mc-studio-assist-panel [data-agent-brand="claude"]')).toBeVisible();
    await page.locator("#mc-assist-model").selectOption(""); // Provider default from trusted configuration.
    await page.locator("#mc-assist-submit").click();
    await expect(page.locator('[data-assist-suggestion-field="description"]')).toContainText("Workspace under review.");
    provider.verifyCalls({ studio: true });
    provider.verifyFiles();
  });
};
