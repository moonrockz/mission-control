// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The values of a reply. `JSON.stringify` writes null for a number that is not
// finite, and a reply of the contract has no null. So a writer stops with an
// error that names the key for a value that is not of the type of the contract.

/** A value that a reply of contract version 1 cannot have. */
export class ReplyError extends Error {
  /** The key of the reply that the value is for, such as `start`. */
  readonly key: string;

  constructor(key: string, problem: string) {
    super(`the key \`${key}\` of the reply ${problem}`);
    this.name = "ReplyError";
    this.key = key;
  }
}

/** A whole number of 32 bits, which the contract has for a position, a level and a line. */
export function whole(value: number, key: string): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < -2147483648 || value > 2147483647) {
    throw new ReplyError(key, "is not a whole number");
  }
  return value;
}

/** A text. */
export function text(value: string, key: string): string {
  if (typeof value !== "string") {
    throw new ReplyError(key, "is not a text");
  }
  return value;
}
