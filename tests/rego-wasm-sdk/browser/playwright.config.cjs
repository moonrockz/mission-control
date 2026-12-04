// Runs the policy modules with the npm SDK in headless Chromium, WebKit and Firefox. Start it with
// `mise run test:browser`, which makes the modules first.
module.exports = {
  testDir: ".",
  testMatch: "*.spec.cjs",
  outputDir: "../../../_build/rego-wasm/browser-results",
  fullyParallel: true,
  retries: 0,
  timeout: 60_000,
  reporter: "list",
  use: { headless: true },
  projects: [
    { name: "chromium", use: { browserName: "chromium" } },
    { name: "webkit", use: { browserName: "webkit" } },
    { name: "firefox", use: { browserName: "firefox" } },
  ],
};
