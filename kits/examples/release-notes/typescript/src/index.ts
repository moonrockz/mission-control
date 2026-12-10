// The example extension `release-notes` in TypeScript.
//
// It is a structure provider for the format of team notes, the classifier of
// the rule `release-note-fixes` and the check of the rule
// `release-note-fix-has-ticket`. `notes.ts` has the three handlers.

import { check, classify, outline } from "../../../../typescript/kit";
import { factsOf, findingsOf, partsOf } from "./notes";

export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));

export const classify_v1 = classify((request) => ({ facts: factsOf(request.view) }));

export const check_v1 = check((request) => {
  // The rule of the example has a part selector, so each of its requests has targets.
  if (request.targets === undefined) {
    throw new Error("the request has no targets");
  }
  return { findings: findingsOf(request.view, request.targets) };
});
