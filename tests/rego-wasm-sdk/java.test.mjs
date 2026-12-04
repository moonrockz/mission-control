// The results that `JavaSdk.java` wrote, with the compiler and with the interpreter of Endive.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { differences } from "./cases.mjs";
import { cases, out } from "./files.mjs";

const results = JSON.parse(readFileSync(join(out, "java.json"), "utf8"));

for (const group of ["policy compiler", "opa compiler", "policy interpreter", "opa interpreter"]) {
  const [module] = group.split(" ");
  for (const { name, spec } of cases) {
    test(`${name}: ${group}`, () => {
      assert.deepEqual(differences(name, module, spec, results[group][name]), []);
    });
  }
}
