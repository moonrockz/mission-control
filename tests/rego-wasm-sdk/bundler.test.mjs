// The bundler with engine files that it must not accept.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { casesDir, engine, moduleBytes, out, root } from "./files.mjs";

const program = join(
  root,
  "_build/js/debug/build/moonrockz/mission-control-tests/rego-wasm-program/rego-wasm-program.js",
);

/** Bundles the case `allow` with these engine bytes and gives the output of the bundler. */
function bundle(bytes) {
  const folder = mkdtempSync(join(tmpdir(), "rego-wasm-"));
  const [file, cases, modules] = ["engine.wasm", "cases", "modules"].map((name) => join(folder, name));
  mkdirSync(modules);
  cpSync(join(casesDir, "allow"), join(cases, "allow"), { recursive: true });
  writeFileSync(file, bytes);
  const { status, stdout } = spawnSync("node", [program, file, cases, modules], { encoding: "utf8" });
  return { status, stdout: stdout.trim(), module: join(modules, "allow.wasm") };
}

test("the engine file gives the same module two times", () => {
  const { status, module } = bundle(readFileSync(engine));
  assert.equal(status, 0);
  assert.ok(readFileSync(module).equals(readFileSync(join(out, "policy/allow.wasm"))));
});

test("a module of opa build is not an engine module", () => {
  const { status, stdout } = bundle(moduleBytes("opa", "allow"));
  assert.deepEqual([status, stdout], [1, "❌ the WebAssembly module is not an engine module of moonrockz/rego"]);
});

test("a file without its last 100 bytes is not complete", () => {
  const { status, stdout } = bundle(readFileSync(engine).subarray(0, -100));
  assert.deepEqual([status, stdout], [1, "❌ the engine module is not complete"]);
});

test("an engine with another payload version names both versions", () => {
  const bytes = readFileSync(engine);
  const marker = Buffer.from("rego_engine_payload_1");
  bytes[bytes.indexOf(marker) + marker.length - 1] = "2".charCodeAt(0);
  const { status, stdout } = bundle(bytes);
  assert.equal(status, 1);
  assert.equal(stdout, "❌ the engine module reads payload version 2, and this bundler writes version 1");
});
