// The npm SDK in Node.js, with the module of `opa build` for each case.
import assert from "node:assert/strict";
import { test } from "node:test";
import sdk from "@open-policy-agent/opa-wasm";
import { differences, runCase } from "./cases.mjs";
import { cases, moduleBytes } from "./files.mjs";

for (const { name, spec } of cases) {
  test(`${name}: opa`, async () => {
    const outcomes = await runCase(sdk, moduleBytes("opa", name), spec);
    assert.deepEqual(differences(name, "opa", spec, outcomes), []);
  });
}
