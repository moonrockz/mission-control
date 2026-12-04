// Puts the Java SDK and its dependencies into `_build/rego-wasm/jars`. `jars.sha256` has the files, with the
// versions that the SDK 2.1.1 declares, and their checksums.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";
import { here, out } from "./files.mjs";

const repository = "https://repo1.maven.org/maven2";
const folder = join(out, "jars");
mkdirSync(folder, { recursive: true });

const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");

for (const line of readFileSync(join(here, "jars.sha256"), "utf8").trim().split("\n")) {
  const [checksum, path] = line.split(/\s+/);
  const file = join(folder, basename(path));
  if (existsSync(file) && sha256(readFileSync(file)) === checksum) {
    continue;
  }
  const response = await fetch(`${repository}/${path}`);
  if (!response.ok) {
    throw new Error(`${path}: HTTP ${response.status}`);
  }
  const bytes = Buffer.from(await response.arrayBuffer());
  if (sha256(bytes) !== checksum) {
    throw new Error(`${path} has the checksum ${sha256(bytes)}, and not ${checksum}`);
  }
  writeFileSync(file, bytes);
}
