// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The export `classify_v1` of a classifier.

import { exportOf, type Export } from "./host";
import * as replies from "./reply";
import * as request from "./request";
import { readView, type View } from "./view";

/** The request of `classify_v1`: one document for one classifier rule. */
export interface ClassifyRequest {
  /** The name of the classifier rule. */
  readonly classifier: string;
  readonly view: View;
}

/** A fact about a part, or about a range of code points inside a part. */
export type Fact = {
  /** The key of the part. */
  readonly part: string;
  readonly key: string;
  readonly value: string;
} & (
  | { readonly start?: undefined; readonly end?: undefined }
  | {
      /** The first code point of the range, counted from the start of the document. */
      readonly start: number;
      /** The code point after the last code point of the range. */
      readonly end: number;
    }
);

/** The reply of `classify_v1`. */
export interface ClassifyReply {
  readonly facts: readonly Fact[];
}

/** The request of `classify_v1` from its JSON value. */
export function readClassifyRequest(value: unknown): ClassifyRequest {
  const root = request.asObject(value, "");
  return {
    classifier: request.text(root, "classifier", ""),
    view: readView(root),
  };
}

function writeFact(fact: Fact): unknown {
  const value: { [key: string]: unknown } = { part: replies.text(fact.part, "part") };
  if (fact.start != null) {
    value.start = replies.whole(fact.start, "start");
  }
  if (fact.end != null) {
    value.end = replies.whole(fact.end, "end");
  }
  value.key = replies.text(fact.key, "key");
  value.value = replies.text(fact.value, "value");
  return value;
}

/**
 * The JSON value of the reply of `classify_v1`.
 *
 * It has each key of the contract by its name and no other key, and no null
 * value.
 */
export function writeClassifyReply(reply: ClassifyReply): unknown {
  return { facts: reply.facts.map(writeFact) };
}

/**
 * Makes the export `classify_v1` from a handler:
 *
 * ```ts
 * export const classify_v1 = classify((request) => ({ facts: factsOf(request.view) }));
 * ```
 */
export function classify(handler: (request: ClassifyRequest) => ClassifyReply): Export {
  return exportOf("classify_v1", readClassifyRequest, handler, writeClassifyReply);
}
