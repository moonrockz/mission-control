const fs = require("node:fs");
const path = require("node:path");
const { test, expect } = require("@playwright/test");

const suite = path.resolve(__dirname, "..");
const sdk = path.join(suite, "node_modules/@open-policy-agent/opa-wasm/dist/opa-wasm-browser.esm.js");
const modules = path.resolve(suite, "../../_build/rego-wasm/policy");
const origin = "http://policy.test";

const cases = fs
  .readdirSync(path.join(suite, "cases"), { withFileTypes: true })
  .filter(entry => entry.isDirectory())
  .map(({ name }) => ({
    name,
    spec: JSON.parse(fs.readFileSync(path.join(suite, "cases", name, "case.json"), "utf8")),
  }));

/** The file for a request of the page, and its type. */
function fileFor(pathname) {
  switch (pathname) {
    case "/sdk.mjs":
      return [sdk, "text/javascript"];
    case "/cases.mjs":
    case "/compare.mjs":
      return [path.join(suite, pathname), "text/javascript"];
    default:
      return [path.join(modules, path.basename(pathname)), "application/wasm"];
  }
}

for (const { name, spec } of cases) {
  test(name, async ({ page }) => {
    await page.route(`${origin}/**`, route => {
      const { pathname } = new URL(route.request().url());
      if (pathname === "/") {
        return route.fulfill({ contentType: "text/html", body: "<!doctype html><title>Policy</title>" });
      }
      const [file, contentType] = fileFor(pathname);
      return route.fulfill({ contentType, body: fs.readFileSync(file) });
    });
    await page.goto(`${origin}/`);
    const found = await page.evaluate(
      async ({ name, spec }) => {
        const sdk = await import("/sdk.mjs");
        const { runCase, differences } = await import("/cases.mjs");
        const bytes = await (await fetch(`/${name}.wasm`)).arrayBuffer();
        return differences(name, "policy", spec, await runCase(sdk.default ?? sdk, bytes, spec));
      },
      { name, spec },
    );
    expect(found).toEqual([]);
  });
}
