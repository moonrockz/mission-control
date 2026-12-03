// Runs the checks of the web UI in headless Chromium, WebKit and Firefox. Start it with
// `mise run test:browser`, which builds the command first.
module.exports = {
  testDir: ".",
  testMatch: "*.spec.cjs",
  outputDir: "../../_build/launch-browser/results",
  fullyParallel: true,
  workers: 3,
  retries: 0,
  timeout: 60_000,
  expect: { timeout: 10_000 },
  reporter: "list",
  // No trace, video or picture: they can have a link, which gives access to a server.
  use: { headless: true, actionTimeout: 10_000, viewport: { width: 1100, height: 700 } },
  projects: [
    { name: "chromium", use: { browserName: "chromium" } },
    { name: "webkit", use: { browserName: "webkit" } },
    { name: "firefox", use: { browserName: "firefox" } },
  ],
};
