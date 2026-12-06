const { test, expect } = require("@playwright/test");

// The skips that the page can give. `main.mbt` has the same texts.
const skips = {
  noWritable: "skipped: this browser has no createWritable()",
  lostWritable: "skipped: createWritable() of this browser does not keep the content of a file",
  noSyncAccess: "skipped: createSyncAccessHandle() of this browser is not supported",
  // No engine gives this skip now, so `allowedSkips` does not have it, and it
  // is a failure in each engine.
  lostSyncAccess: "skipped: createSyncAccessHandle() of this browser does not keep the content of a file",
};

// The skips that each check can give in one engine on one system. Each other
// result must be `ok`, so a skip in another place is a failure.
//
// - Chromium and Firefox can do each write on each system.
// - WebKit can have no createWritable() (Safari 18 and older).
// - The WebKit build of Playwright for Windows cannot write to the origin
//   private file system: createWritable() closes with no error and the file is
//   empty, and createSyncAccessHandle() raises NotSupportedError.
//
// The page finds what the browser does with a write of its own, and gives a
// skip only after the store reported a write as a store error. So a skip does
// not hide a fault of the store, and the check runs again by itself when the
// browser can do the write.
const allowedSkips = (engine, system) => {
  if (engine !== "webkit") return {};
  if (system !== "win32") return { writable: [skips.noWritable] };
  return {
    writable: [skips.noWritable, skips.lostWritable],
    auto: [skips.lostWritable, skips.noSyncAccess],
    worker: [skips.noSyncAccess],
    "root-worker": [skips.noSyncAccess],
    "worker-sequence": [skips.noSyncAccess],
  };
};

// Each check passes, or it is one of the skips above. The report names each
// skip.
//
// The page runs in a persistent context with a fresh profile: WebKit in
// Playwright gives the origin private file system only to a persistent
// context, and the same setup keeps the three engines alike.
test("the browser stores meet the store contract", async ({ playwright, browserName, baseURL }, testInfo) => {
  const context = await playwright[browserName].launchPersistentContext(testInfo.outputPath("profile"), {
    headless: true,
    baseURL,
  });
  try {
    const page = await context.newPage();
    const errors = [];
    page.on("pageerror", error => errors.push(String(error)));
    // The worker starts from code in the page script, so the page loads no
    // other file from the server.
    const served = [];
    // The page starts one worker for its probe, and the store starts at most one.
    const workers = [];
    page.on("worker", worker => workers.push(worker.url()));
    page.on("request", request => {
      const url = new URL(request.url());
      if (url.protocol.startsWith("http")) served.push(url.pathname);
    });
    await page.goto("/");
    await page.waitForFunction(() => globalThis.okfBrowserResult !== undefined, null, { timeout: 50_000 });
    expect(errors).toEqual([]);
    expect([...new Set(served)].sort()).toEqual(["/", "/okf-browser.js"]);
    const text = await page.evaluate(() => globalThis.okfBrowserResult);
    const results = Object.fromEntries(text.split("\n").map(line => {
      const at = line.indexOf("=");
      return [line.slice(0, at), line.slice(at + 1)];
    }));
    for (const [name, result] of Object.entries(results)) {
      if (result.startsWith("skipped")) {
        testInfo.annotations.push({ type: "skip", description: `${name}: ${result}` });
        console.log(`${testInfo.project.name}: ${name} ${result}`);
      }
    }
    expect(Object.keys(results)).toEqual([
      "writable", "worker", "auto", "idb", "idb-separate", "root-worker", "worker-sequence", "idb-reopen",
      "idb-conflict",
    ]);
    // A soft check for each result, so one failure does not hide the other ones.
    const allowed = allowedSkips(browserName, process.platform);
    for (const [name, result] of Object.entries(results)) {
      expect.soft(["ok", ...(allowed[name] ?? [])], `the ${name} check`).toContain(result);
    }
    // The page starts one worker for its probe of createSyncAccessHandle(), and
    // the stores of the page start one worker for all their writes.
    expect(workers.length, "workers that the page started").toBe(2);
    for (const url of workers) expect(url).toMatch(/^blob:/);
  } finally {
    await context.close();
  }
});
