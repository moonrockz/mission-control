// The few names of Bun and of Node.js that the tests use. The kit has no
// package of types, so `tsc --noEmit` needs no install.

declare module "bun:test" {
  interface Matchers {
    readonly not: Matchers;
    toBe(expected: unknown): void;
    toEqual(expected: unknown): void;
    toContain(expected: unknown): void;
    toThrow(expected?: string | RegExp): void;
  }
  export function describe(name: string, body: () => void): void;
  export function test(name: string, body: () => void): void;
  export function expect(actual: unknown): Matchers;
}

declare module "node:fs" {
  export function readdirSync(path: string): string[];
  export function readFileSync(path: string, encoding: "utf8"): string;
}

interface ImportMeta {
  /** The folder of the file, in Bun. */
  readonly dir: string;
}
