// The files that `scripts/rego-wasm.mbtx` makes, and the case files.
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const here = dirname(fileURLToPath(import.meta.url));
export const root = resolve(here, "../..");
export const out = join(root, "_build/rego-wasm");
export const engine = join(root, "_build/rego-engine/rego-engine.wasm");
export const casesDir = join(here, "cases");

export const cases = readdirSync(casesDir, { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map(({ name }) => ({ name, spec: JSON.parse(readFileSync(join(casesDir, name, "case.json"), "utf8")) }));

/** The bytes of a module. `kind` is `policy` or `opa`. */
export function moduleBytes(kind, name) {
  return readFileSync(join(out, kind, `${name}.wasm`));
}
