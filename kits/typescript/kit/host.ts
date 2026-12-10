// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The one place of the kit that uses the Extism JavaScript kit.

/** The object of the Extism JavaScript kit for the input and the output of a call. */
declare const Host: {
  inputString(): string;
  outputString(text: string): void;
};

/** The function of an export, as the Extism JavaScript kit calls it. Its result is the result code. */
export type Export = () => number;

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

/**
 * Makes the function of an export from a handler.
 *
 * The function reads the request, gives it to `handler` as a typed value and
 * writes the reply. An error of the handler is an error of the guest with the
 * message of that error, and the call then has no reply.
 */
export function exportOf<Request, Reply>(
  name: string,
  read: (value: unknown) => Request,
  handler: (request: Request) => Reply,
  write: (reply: Reply) => unknown,
): Export {
  return () => {
    // An error of the host object is not an error of the request.
    const input = Host.inputString();
    let value: unknown;
    try {
      value = JSON.parse(input);
    } catch {
      throw new Error(`${name}: the request is not a JSON document`);
    }
    let request: Request;
    try {
      request = read(value);
    } catch (error) {
      throw new Error(`${name}: ${messageOf(error)}`);
    }
    let reply: unknown;
    try {
      reply = write(handler(request));
    } catch (error) {
      throw new Error(messageOf(error));
    }
    Host.outputString(JSON.stringify(reply));
    return 0;
  };
}
