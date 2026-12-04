// Runs a case in the npm SDK. It works in Node.js and in a browser.
import { normalize } from "./compare.mjs";

/** The functions of the host builtins of a case. Each call takes the next answer, and the last one stays. */
function hostBuiltins(spec) {
  return Object.fromEntries(
    Object.entries(spec.builtins ?? {}).map(([name, { answers = [], echo = false }]) => {
      let next = 0;
      return [name, (...args) => (echo ? args : answers[Math.min(next++, answers.length - 1)])];
    }),
  );
}

/** What an evaluation gave: `{ result }`, `{}` for an undefined entrypoint, or `{ error }`. */
export function outcome(evaluate) {
  try {
    const rows = evaluate();
    return rows.length === 0 ? {} : { result: rows[0].result };
  } catch (error) {
    return { error: String(error?.message ?? error) };
  }
}

/** The outcome of each evaluation of a case. */
export async function runCase(sdk, wasm, spec) {
  const policy = await sdk.loadPolicy(wasm, undefined, hostBuiltins(spec));
  if (spec.data !== undefined) {
    policy.setData(spec.data);
  }
  return spec.evaluations.map(({ input, entrypoint }) => outcome(() => policy.evaluate(input, entrypoint)));
}

/** The text of an outcome or of the expected one. An error must have the expected text. */
function describe(found, wanted, sets) {
  if (wanted.error !== undefined && found.error?.includes(wanted.error)) {
    return `error: ${wanted.error}`;
  }
  if (found.error !== undefined) {
    return `error: ${found.error}`;
  }
  return "result" in found ? normalize(found.result, sets) : "undefined";
}

/**
 * The differences between the outcomes and the case, as texts. `module` is `policy` for a module of the
 * bundler and `opa` for a module of `opa build`.
 */
export function differences(name, module, spec, outcomes) {
  return spec.evaluations.flatMap((evaluation, index) => {
    const wanted = module === "opa" && evaluation.opa !== undefined ? evaluation.opa : evaluation;
    const found = describe(outcomes[index], wanted, evaluation.sets);
    const expected = describe(wanted, wanted, evaluation.sets);
    return found === expected
      ? []
      : [`${name}, ${module}, evaluation ${index} of ${evaluation.entrypoint}: ${found}, and not ${expected}`];
  });
}
