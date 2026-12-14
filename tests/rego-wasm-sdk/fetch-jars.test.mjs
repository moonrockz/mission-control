import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import {
  computeBackoffMs,
  fetchJars,
  isRetryableStatus,
  parseRetryAfterMs,
  sha256,
} from "./fetch-jars.mjs";

function makeTempDir() {
  return mkdtempSync(join(tmpdir(), "mc-fetch-jars-"));
}

function makeManifest(dir, items) {
  const manifestPath = join(dir, "jars.sha256");
  const lines = items.map(({ checksum, path }) => `${checksum}  ${path}`).join("\n");
  writeFileSync(manifestPath, `${lines}\n`);
  return manifestPath;
}

function makeResponse(status, bytes = Buffer.alloc(0), headers = {}) {
  const lower = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]));
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: {
      get(name) {
        return lower[name.toLowerCase()] ?? null;
      },
    },
    async arrayBuffer() {
      return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    },
  };
}

test("helper functions classify statuses and parse Retry-After", () => {
  assert.equal(isRetryableStatus(429), true);
  assert.equal(isRetryableStatus(408), true);
  assert.equal(isRetryableStatus(500), true);
  assert.equal(isRetryableStatus(503), true);
  assert.equal(isRetryableStatus(404), false);
  assert.equal(isRetryableStatus(403), false);
  assert.equal(isRetryableStatus(200), false);

  const now = Date.UTC(2026, 11, 14, 18, 0, 0);
  assert.equal(parseRetryAfterMs("8", now), 8_000);
  assert.equal(parseRetryAfterMs("3600", now), 60_000);
  assert.equal(parseRetryAfterMs(new Date(now + 8_000).toUTCString(), now), 8_000);
  assert.equal(parseRetryAfterMs(new Date(now - 5_000).toUTCString(), now), 0);
  assert.equal(parseRetryAfterMs("not-a-date", now), null);
  assert.equal(parseRetryAfterMs(null, now), null);

  assert.equal(computeBackoffMs(1, { randomImpl: () => 0 }), 1_000);
  assert.equal(computeBackoffMs(2, { randomImpl: () => 0 }), 2_000);
  assert.equal(computeBackoffMs(1, { randomImpl: () => 1 }), 1_250);
  assert.equal(computeBackoffMs(1, { randomImpl: () => 0, retryAfterMs: 8_000 }), 8_000);
});

test("warm complete valid cache issues zero HTTP requests", async () => {
  const dir = makeTempDir();
  try {
    const jarsDir = join(dir, "jars");
    const aBytes = Buffer.from("jar-a-bytes");
    const bBytes = Buffer.from("jar-b-bytes");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(aBytes), path: "org/example/a/1.0/a-1.0.jar" },
      { checksum: sha256(bBytes), path: "org/example/b/1.0/b-1.0.jar" },
    ]);
    await fetchJars({
      manifestPath,
      folder: jarsDir,
      fetchImpl: async (url) => makeResponse(200, url.endsWith("a-1.0.jar") ? aBytes : bBytes),
      logImpl: () => {},
    });

    let calls = 0;
    await fetchJars({
      manifestPath,
      folder: jarsDir,
      fetchImpl: async () => {
        calls += 1;
        throw new Error("unexpected fetch on warm cache");
      },
      logImpl: () => {},
    });
    assert.equal(calls, 0);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("single damaged cached entry is replaced while valid entries stay untouched", async () => {
  const dir = makeTempDir();
  try {
    const jarsDir = join(dir, "jars");
    const aBytes = Buffer.from("valid-a");
    const bBytes = Buffer.from("valid-b");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(aBytes), path: "org/example/a/1.0/a-1.0.jar" },
      { checksum: sha256(bBytes), path: "org/example/b/1.0/b-1.0.jar" },
    ]);
    await fetchJars({
      manifestPath,
      folder: jarsDir,
      fetchImpl: async (url) => makeResponse(200, url.endsWith("a-1.0.jar") ? aBytes : bBytes),
      logImpl: () => {},
    });

    // Corrupt only b-1.0.jar in the restored cache.
    writeFileSync(join(jarsDir, "b-1.0.jar"), Buffer.from("corrupted"));

    const fetched = [];
    await fetchJars({
      manifestPath,
      folder: jarsDir,
      fetchImpl: async (url) => {
        fetched.push(url);
        return makeResponse(200, bBytes);
      },
      logImpl: () => {},
    });
    assert.equal(fetched.length, 1);
    assert.match(fetched[0], /b-1\.0\.jar$/);
    assert.deepEqual(readFileSync(join(jarsDir, "b-1.0.jar")), bBytes);
    assert.deepEqual(readFileSync(join(jarsDir, "a-1.0.jar")), aBytes);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("HTTP 429 honors numeric Retry-After (8s), HTTP-date Retry-After (8s), and 60s cap", async () => {
  const dir = makeTempDir();
  try {
    const payload = Buffer.from("recovered-jar");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(payload), path: "run/endive/annotations/1.2.0/annotations-1.2.0.jar" },
    ]);

    // 1. Numeric Retry-After: 8 -> must sleep 8000ms (clearly above 1000ms default backoff).
    {
      const jarsDir = join(dir, "numeric");
      let now = Date.UTC(2026, 11, 14, 18, 0, 0);
      const sleeps = [];
      let attempts = 0;
      await fetchJars({
        manifestPath,
        folder: jarsDir,
        nowImpl: () => now,
        randomImpl: () => 0,
        sleepImpl: async (ms) => {
          sleeps.push(ms);
          now += ms;
        },
        fetchImpl: async () => {
          attempts += 1;
          if (attempts === 1) return makeResponse(429, Buffer.alloc(0), { "Retry-After": "8" });
          return makeResponse(200, payload);
        },
        logImpl: () => {},
      });
      assert.equal(attempts, 2);
      assert.deepEqual(sleeps, [8_000]);
      assert.deepEqual(readFileSync(join(jarsDir, "annotations-1.2.0.jar")), payload);
    }

    // 2. HTTP-date Retry-After 8s ahead -> must sleep 8000ms.
    {
      const jarsDir = join(dir, "http-date");
      let now = Date.UTC(2026, 11, 14, 18, 0, 0);
      const sleeps = [];
      let attempts = 0;
      await fetchJars({
        manifestPath,
        folder: jarsDir,
        nowImpl: () => now,
        randomImpl: () => 0,
        sleepImpl: async (ms) => {
          sleeps.push(ms);
          now += ms;
        },
        fetchImpl: async () => {
          attempts += 1;
          if (attempts === 1) {
            return makeResponse(429, Buffer.alloc(0), {
              "Retry-After": new Date(now + 8_000).toUTCString(),
            });
          }
          return makeResponse(200, payload);
        },
        logImpl: () => {},
      });
      assert.equal(attempts, 2);
      assert.deepEqual(sleeps, [8_000]);
    }

    // 3. Oversized Retry-After: 3600 -> capped at 60000ms.
    {
      const jarsDir = join(dir, "capped");
      let now = Date.UTC(2026, 11, 14, 18, 0, 0);
      const sleeps = [];
      let attempts = 0;
      await fetchJars({
        manifestPath,
        folder: jarsDir,
        nowImpl: () => now,
        randomImpl: () => 0,
        sleepImpl: async (ms) => {
          sleeps.push(ms);
          now += ms;
        },
        fetchImpl: async () => {
          attempts += 1;
          if (attempts === 1) return makeResponse(429, Buffer.alloc(0), { "Retry-After": "3600" });
          return makeResponse(200, payload);
        },
        logImpl: () => {},
      });
      assert.equal(attempts, 2);
      assert.deepEqual(sleeps, [60_000]);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("transient 503 and network errors retry and fail cleanly when attempts exhaust", async () => {
  const dir = makeTempDir();
  try {
    const payload = Buffer.from("net-recovered");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(payload), path: "org/example/net/1.0/net-1.0.jar" },
    ]);

    // Recovery after network error + 503.
    {
      const jarsDir = join(dir, "recover");
      let now = 1_000_000;
      const sleeps = [];
      let attempts = 0;
      await fetchJars({
        manifestPath,
        folder: jarsDir,
        nowImpl: () => now,
        randomImpl: () => 0,
        sleepImpl: async (ms) => {
          sleeps.push(ms);
          now += ms;
        },
        fetchImpl: async () => {
          attempts += 1;
          if (attempts === 1) throw new TypeError("fetch failed: ECONNRESET");
          if (attempts === 2) return makeResponse(503);
          return makeResponse(200, payload);
        },
        logImpl: () => {},
      });
      assert.equal(attempts, 3);
      assert.deepEqual(sleeps, [1_000, 2_000]);
    }

    // Exhaustion on persistent 503.
    {
      const jarsDir = join(dir, "exhaust");
      let now = 1_000_000;
      const sleeps = [];
      let attempts = 0;
      await assert.rejects(
        () =>
          fetchJars({
            manifestPath,
            folder: jarsDir,
            maxAttempts: 4,
            nowImpl: () => now,
            randomImpl: () => 0,
            sleepImpl: async (ms) => {
              sleeps.push(ms);
              now += ms;
            },
            fetchImpl: async () => {
              attempts += 1;
              return makeResponse(503);
            },
            logImpl: () => {},
          }),
        /org\/example\/net\/1\.0\/net-1\.0\.jar: HTTP 503 after 4 attempts/,
      );
      assert.equal(attempts, 4);
      assert.deepEqual(sleeps, [1_000, 2_000, 4_000]);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("shared total download deadline bounds consecutive multi-JAR retries and stops before budget overrun", async () => {
  const dir = makeTempDir();
  try {
    const items = [0, 1, 2, 3].map((i) => {
      const bytes = Buffer.from(`jar-payload-${i}`);
      return { bytes, checksum: sha256(bytes), path: `org/example/j${i}/1.0/j${i}-1.0.jar` };
    });
    const manifestPath = makeManifest(dir, items);

    let now = 5_000_000;
    const start = now;
    const sleeps = [];
    const perUrlAttempts = new Map();

    // Each JAR returns 429 Retry-After: 60 on attempt 1, then 200 on attempt 2.
    // With a 180_000ms total budget:
    //   j0 sleeps 60_000 (elapsed 60_000) -> succeeds
    //   j1 sleeps 60_000 (elapsed 120_000) -> succeeds
    //   j2 would need 60_000 >= remaining 60_000 -> fails immediately without sleeping!
    await assert.rejects(
      () =>
        fetchJars({
          manifestPath,
          folder: join(dir, "budget"),
          totalBudgetMs: 180_000,
          nowImpl: () => now,
          randomImpl: () => 0,
          sleepImpl: async (ms) => {
            sleeps.push(ms);
            now += ms;
          },
          fetchImpl: async (url) => {
            const count = (perUrlAttempts.get(url) ?? 0) + 1;
            perUrlAttempts.set(url, count);
            if (count === 1) return makeResponse(429, Buffer.alloc(0), { "Retry-After": "60" });
            const matched = items.find((item) => url.endsWith(item.path));
            return makeResponse(200, matched.bytes);
          },
          logImpl: () => {},
        }),
      /org\/example\/j2\/1\.0\/j2-1\.0\.jar: HTTP 429; retry delay \(60000ms\) exceeds remaining download budget \(60000ms of 180000ms\)/,
    );

    assert.deepEqual(sleeps, [60_000, 60_000]);
    assert.ok(now - start < 180_000, "downloader stopped strictly before exceeding the shared deadline");
    assert.equal(existsSync(join(dir, "budget", "j0-1.0.jar")), true);
    assert.equal(existsSync(join(dir, "budget", "j1-1.0.jar")), true);
    assert.equal(existsSync(join(dir, "budget", "j2-1.0.jar")), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("permanent 404 fails immediately without retry", async () => {
  const dir = makeTempDir();
  try {
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(Buffer.from("missing")), path: "org/example/missing/1.0/missing-1.0.jar" },
    ]);
    let attempts = 0;
    const sleeps = [];
    await assert.rejects(
      () =>
        fetchJars({
          manifestPath,
          folder: join(dir, "jars"),
          sleepImpl: async (ms) => sleeps.push(ms),
          fetchImpl: async () => {
            attempts += 1;
            return makeResponse(404);
          },
          logImpl: () => {},
        }),
      /org\/example\/missing\/1\.0\/missing-1\.0\.jar: HTTP 404/,
    );
    assert.equal(attempts, 1);
    assert.deepEqual(sleeps, []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("SHA-256 mismatch fails immediately without retrying and leaves no file on disk", async () => {
  const dir = makeTempDir();
  try {
    const jarsDir = join(dir, "jars");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(Buffer.from("expected-bytes")), path: "org/example/bad/1.0/bad-1.0.jar" },
    ]);
    let attempts = 0;
    const sleeps = [];
    await assert.rejects(
      () =>
        fetchJars({
          manifestPath,
          folder: jarsDir,
          sleepImpl: async (ms) => sleeps.push(ms),
          fetchImpl: async () => {
            attempts += 1;
            return makeResponse(200, Buffer.from("tampered-bytes"));
          },
          logImpl: () => {},
        }),
      /org\/example\/bad\/1\.0\/bad-1\.0\.jar has the checksum/,
    );
    assert.equal(attempts, 1);
    assert.deepEqual(sleeps, []);
    assert.deepEqual(readdirSync(jarsDir), []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("response completing at or beyond the shared deadline is rejected without writing", async () => {
  const dir = makeTempDir();
  try {
    const jarsDir = join(dir, "jars");
    const payload = Buffer.from("late-response");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(payload), path: "org/example/late/1.0/late-1.0.jar" },
    ]);
    let now = 1_000;
    await assert.rejects(
      () =>
        fetchJars({
          manifestPath,
          folder: jarsDir,
          totalBudgetMs: 100,
          nowImpl: () => now,
          fetchImpl: async () => {
            now += 101;
            return makeResponse(200, payload);
          },
          logImpl: () => {},
        }),
      /org\/example\/late\/1\.0\/late-1\.0\.jar: download budget \(100ms\) exhausted before writing verified file/,
    );
    assert.deepEqual(readdirSync(jarsDir), []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("unsuccessful response bodies are cancelled before retrying or failing", async () => {
  const dir = makeTempDir();
  try {
    const jarsDir = join(dir, "jars");
    const payload = Buffer.from("stream-ok");
    const manifestPath = makeManifest(dir, [
      { checksum: sha256(payload), path: "org/example/stream/1.0/stream-1.0.jar" },
    ]);
    let attempts = 0;
    let firstBodyCancelled = false;
    let cancelledBeforeSecondAttempt = false;
    await fetchJars({
      manifestPath,
      folder: jarsDir,
      randomImpl: () => 0,
      sleepImpl: async () => {},
      fetchImpl: async () => {
        attempts += 1;
        if (attempts === 1) {
          return {
            ...makeResponse(503),
            body: {
              async cancel() {
                firstBodyCancelled = true;
              },
            },
          };
        }
        cancelledBeforeSecondAttempt = firstBodyCancelled;
        return makeResponse(200, payload);
      },
      logImpl: () => {},
    });
    assert.equal(attempts, 2);
    assert.equal(firstBodyCancelled, true);
    assert.equal(cancelledBeforeSecondAttempt, true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
