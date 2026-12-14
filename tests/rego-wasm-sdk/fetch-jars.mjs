// Puts the Java SDK and its dependencies into `_build/rego-wasm/jars`. `jars.sha256` has the files, with the
// versions that the SDK 2.1.1 declares, and their checksums.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { basename, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { here, out } from "./files.mjs";

export const DEFAULT_REPOSITORY = "https://repo1.maven.org/maven2";
export const DEFAULT_MAX_ATTEMPTS = 5;
export const DEFAULT_REQUEST_TIMEOUT_MS = 30_000;
export const DEFAULT_BASE_DELAY_MS = 1_000;
export const DEFAULT_MAX_BACKOFF_MS = 30_000;
export const DEFAULT_MAX_RETRY_AFTER_MS = 60_000;
export const DEFAULT_TOTAL_BUDGET_MS = 180_000;

export function sha256(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}

export function isRetryableStatus(status) {
  return status === 408 || status === 429 || (status >= 500 && status <= 599);
}

/**
 * Parses a numeric seconds or HTTP-date `Retry-After` header into milliseconds,
 * clamped to `[0, maxRetryAfterMs]`, or returns `null` if absent/unparseable.
 */
export function parseRetryAfterMs(headerValue, nowMs, maxRetryAfterMs = DEFAULT_MAX_RETRY_AFTER_MS) {
  if (headerValue == null) return null;
  const trimmed = String(headerValue).trim();
  if (!trimmed) return null;
  if (/^\d+$/.test(trimmed)) {
    const seconds = Number(trimmed);
    if (!Number.isFinite(seconds)) return maxRetryAfterMs;
    return Math.min(maxRetryAfterMs, seconds * 1000);
  }
  const parsedDateMs = Date.parse(trimmed);
  if (!Number.isFinite(parsedDateMs)) return null;
  return Math.min(maxRetryAfterMs, Math.max(0, parsedDateMs - nowMs));
}

/**
 * Computes bounded exponential backoff with +0..25% jitter, honoring any parsed
 * `Retry-After` delay above the exponential delay up to `maxRetryAfterMs`.
 */
export function computeBackoffMs(
  attempt,
  {
    baseDelayMs = DEFAULT_BASE_DELAY_MS,
    maxBackoffMs = DEFAULT_MAX_BACKOFF_MS,
    maxRetryAfterMs = DEFAULT_MAX_RETRY_AFTER_MS,
    retryAfterMs = null,
    randomImpl = Math.random,
  } = {},
) {
  const exponential = Math.min(maxBackoffMs, baseDelayMs * (2 ** (attempt - 1)));
  const jitterFraction = Math.min(1, Math.max(0, randomImpl()));
  const withJitter = Math.min(maxBackoffMs, exponential + Math.floor(exponential * 0.25 * jitterFraction));
  if (retryAfterMs !== null && retryAfterMs !== undefined) {
    return Math.min(maxRetryAfterMs, Math.max(retryAfterMs, withJitter));
  }
  return withJitter;
}

export function parseManifest(text) {
  const entries = [];
  for (const rawLine of text.trim().split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line) continue;
    const parts = line.split(/\s+/);
    if (parts.length !== 2 || !/^[0-9a-f]{64}$/i.test(parts[0]) || !parts[1]) {
      throw new Error(`Invalid manifest entry: ${rawLine}`);
    }
    entries.push({ checksum: parts[0].toLowerCase(), path: parts[1] });
  }
  return entries;
}

function writeAtomic(targetFile, bytes) {
  const tempFile = `${targetFile}.${process.pid}.${Math.random().toString(16).slice(2)}.tmp`;
  try {
    writeFileSync(tempFile, bytes);
    renameSync(tempFile, targetFile);
  } catch (err) {
    try {
      rmSync(tempFile, { force: true });
    } catch {}
    throw err;
  }
}

const defaultSleep = (ms) => new Promise((resolvePromise) => setTimeout(resolvePromise, ms));

export async function fetchJars({
  manifestPath = join(here, "jars.sha256"),
  folder = join(out, "jars"),
  repository = DEFAULT_REPOSITORY,
  fetchImpl = globalThis.fetch,
  sleepImpl = defaultSleep,
  randomImpl = Math.random,
  nowImpl = Date.now,
  logImpl = (msg) => console.error(msg),
  maxAttempts = DEFAULT_MAX_ATTEMPTS,
  requestTimeoutMs = DEFAULT_REQUEST_TIMEOUT_MS,
  baseDelayMs = DEFAULT_BASE_DELAY_MS,
  maxBackoffMs = DEFAULT_MAX_BACKOFF_MS,
  maxRetryAfterMs = DEFAULT_MAX_RETRY_AFTER_MS,
  totalBudgetMs = DEFAULT_TOTAL_BUDGET_MS,
} = {}) {
  mkdirSync(folder, { recursive: true });
  const entries = parseManifest(readFileSync(manifestPath, "utf8"));
  const deadlineMs = nowImpl() + totalBudgetMs;

  for (const { checksum, path } of entries) {
    const file = join(folder, basename(path));
    if (existsSync(file) && sha256(readFileSync(file)) === checksum) {
      continue;
    }

    let downloaded = false;
    for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
      const remainingBeforeMs = deadlineMs - nowImpl();
      if (remainingBeforeMs <= 0) {
        throw new Error(
          `${path}: download budget (${totalBudgetMs}ms) exhausted before attempt ${attempt}/${maxAttempts}`,
        );
      }
      const timeoutMs = Math.max(1, Math.min(requestTimeoutMs, remainingBeforeMs));

      let response;
      let bytes;
      let transientReason = null;
      let retryAfterMs = null;

      try {
        response = await fetchImpl(`${repository}/${path}`, {
          signal: AbortSignal.timeout(timeoutMs),
        });
        if (response.ok) {
          bytes = Buffer.from(await response.arrayBuffer());
        } else {
          if (typeof response.body?.cancel === "function") {
            try {
              await response.body.cancel();
            } catch {}
          }
          if (!isRetryableStatus(response.status)) {
            throw new Error(`${path}: HTTP ${response.status}`);
          }
          transientReason = `HTTP ${response.status}`;
          const retryAfterHeader =
            typeof response.headers?.get === "function" ? response.headers.get("retry-after") : null;
          retryAfterMs = parseRetryAfterMs(retryAfterHeader, nowImpl(), maxRetryAfterMs);
        }
      } catch (err) {
        if (response && !response.ok && !isRetryableStatus(response.status)) {
          throw err;
        }
        transientReason = err instanceof Error ? err.message : String(err);
      }

      if (bytes !== undefined) {
        if (nowImpl() >= deadlineMs) {
          throw new Error(
            `${path}: download budget (${totalBudgetMs}ms) exhausted before writing verified file`,
          );
        }
        const actual = sha256(bytes);
        if (actual !== checksum) {
          throw new Error(`${path} has the checksum ${actual}, and not ${checksum}`);
        }
        writeAtomic(file, bytes);
        downloaded = true;
        break;
      }

      if (attempt >= maxAttempts) {
        throw new Error(`${path}: ${transientReason} after ${attempt} attempts`);
      }

      const delayMs = computeBackoffMs(attempt, {
        baseDelayMs,
        maxBackoffMs,
        maxRetryAfterMs,
        retryAfterMs,
        randomImpl,
      });
      const remainingAfterMs = deadlineMs - nowImpl();
      if (delayMs >= remainingAfterMs) {
        throw new Error(
          `${path}: ${transientReason}; retry delay (${delayMs}ms) exceeds remaining download budget (${Math.max(0, remainingAfterMs)}ms of ${totalBudgetMs}ms)`,
        );
      }

      logImpl(`Retrying ${path} (${transientReason}, attempt ${attempt}/${maxAttempts}) in ${delayMs}ms...`);
      await sleepImpl(delayMs);
    }

    if (!downloaded) {
      throw new Error(`${path}: failed to download`);
    }
  }
}

const isMainModule =
  Boolean(process.argv[1]) && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url));

if (isMainModule) {
  await fetchJars();
}
