// A test double for the `Host` object of the Extism JavaScript kit.

import type { Export } from "../kit/host";

/** The result of one call of an export. */
export interface Call {
  /** The reply that the export wrote. */
  readonly output?: string;
  /** The message of the error of the guest. */
  readonly error?: string;
  /** The result code of the export. */
  readonly code?: number;
}

/** Calls `exported` with `input` as the request, as the host does. */
export function call(exported: Export, input: string): Call {
  let output: string | undefined;
  const host = {
    inputString: () => input,
    outputString: (text: string) => {
      output = text;
    },
  };
  (globalThis as { Host?: unknown }).Host = host;
  try {
    const code = exported();
    return { output, code };
  } catch (error) {
    return { output, error: error instanceof Error ? error.message : String(error) };
  } finally {
    delete (globalThis as { Host?: unknown }).Host;
  }
}

/** The reply of a call as a JSON value. */
export function reply(result: Call): unknown {
  if (result.output === undefined) {
    throw new Error(`the call wrote no reply: ${result.error ?? "no error"}`);
  }
  return JSON.parse(result.output);
}
