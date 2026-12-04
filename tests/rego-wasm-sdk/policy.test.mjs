// The npm SDK in Node.js, with the module of the bundler for each case.
import assert from "node:assert/strict";
import { test } from "node:test";
import sdk from "@open-policy-agent/opa-wasm";
import { differences, runCase } from "./cases.mjs";
import { cases, moduleBytes } from "./files.mjs";

for (const { name, spec } of cases) {
  test(`${name}: policy`, async () => {
    const outcomes = await runCase(sdk, moduleBytes("policy", name), spec);
    assert.deepEqual(differences(name, "policy", spec, outcomes), []);
  });
}
