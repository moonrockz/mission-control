// Makes the module of each case with the pinned `opa build`, as the reference of the tests.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { gunzipSync } from "node:zlib";
import { cases, casesDir, out } from "./files.mjs";

/** The content of one file in a tar archive. */
function fromTar(tar, wanted) {
  for (let at = 0; at + 512 <= tar.length; ) {
    const name = tar.toString("utf8", at, at + 100).replace(/\0.*$/s, "");
    const size = parseInt(tar.toString("ascii", at + 124, at + 136), 8);
    if (name === wanted) {
      return tar.subarray(at + 512, at + 512 + size);
    }
    if (name === "") {
      break;
    }
    at += 512 + Math.ceil(size / 512) * 512;
  }
  throw new Error(`the bundle has no ${wanted}`);
}

const opa = (...args) => execFileSync("opa", args, { encoding: "utf8", maxBuffer: 1 << 26 });
mkdirSync(join(out, "opa"), { recursive: true });

// OPA accepts a call of a builtin only when the capabilities have it.
const capabilities = JSON.parse(opa("capabilities", "--current"));
const known = new Set(capabilities.builtins.map(({ name }) => name));
for (const { spec } of cases) {
  for (const [name, { arity }] of Object.entries(spec.builtins ?? {})) {
    if (!known.has(name)) {
      known.add(name);
      const any = { type: "any" };
      const args = arity === 0 ? {} : { args: Array(arity).fill(any) };
      capabilities.builtins.push({ name, decl: { type: "function", ...args, result: any } });
    }
  }
}
const capabilitiesFile = join(out, "capabilities.json");
writeFileSync(capabilitiesFile, JSON.stringify(capabilities));

for (const { name, spec } of cases) {
  const folder = join(casesDir, name);
  const bundle = join(out, "opa", `${name}.tar.gz`);
  const sources = readdirSync(folder).filter((file) => file.endsWith(".rego"));
  opa(
    ...["build", "-t", "wasm", "--capabilities", capabilitiesFile, "-o", bundle],
    ...spec.entrypoints.flatMap((entrypoint) => ["-e", entrypoint]),
    ...sources.map((file) => join(folder, file)),
  );
  writeFileSync(join(out, "opa", `${name}.wasm`), fromTar(gunzipSync(readFileSync(bundle)), "/policy.wasm"));
}
