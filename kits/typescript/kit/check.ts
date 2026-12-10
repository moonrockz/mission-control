// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The export `check_v1` of the check of a rule.

import { exportOf, type Export } from "./host";
import * as replies from "./reply";
import * as request from "./request";
import { readView, type View } from "./view";

/** The request of `check_v1`: one document for one rule. */
export interface CheckRequest {
  /** The name of the rule. */
  readonly rule: string;
  readonly view: View;
  /**
   * The keys of the parts that the rule selects, in the order of the outline.
   * Only the request of a rule with a part selector has them.
   */
  readonly targets?: readonly string[];
}

/** A finding of the rule for the document. */
export interface Finding {
  /** The key of the part of the finding. A finding without it is about the document. */
  readonly part?: string;
  /** The line of the finding. Without it, the finding has the line where its part starts. */
  readonly line?: number;
  readonly message: string;
  /** What the writer of the document can do. */
  readonly hint?: string;
  /** The points that the finding costs, as the text of a number, such as `"2"` or `"0.5"`. */
  readonly points?: string;
}

/** The reply of `check_v1`. */
export interface CheckReply {
  readonly findings: readonly Finding[];
}

/** The request of `check_v1` from its JSON value. */
export function readCheckRequest(value: unknown): CheckRequest {
  const root = request.asObject(value, "");
  return {
    rule: request.text(root, "rule", ""),
    view: readView(root),
    targets: request.optionalList(root, "targets", "", request.textItem),
  };
}

function writeFinding(finding: Finding): unknown {
  const value: { [key: string]: unknown } = {};
  if (finding.part != null) {
    value.part = replies.text(finding.part, "part");
  }
  if (finding.line != null) {
    value.line = replies.whole(finding.line, "line");
  }
  value.message = replies.text(finding.message, "message");
  if (finding.hint != null) {
    value.hint = replies.text(finding.hint, "hint");
  }
  if (finding.points != null) {
    value.points = replies.text(finding.points, "points");
  }
  return value;
}

/**
 * The JSON value of the reply of `check_v1`.
 *
 * It has each key of the contract by its name and no other key, and no null
 * value.
 */
export function writeCheckReply(reply: CheckReply): unknown {
  return { findings: reply.findings.map(writeFinding) };
}

/**
 * Makes the export `check_v1` from a handler:
 *
 * ```ts
 * export const check_v1 = check((request) => ({ findings: findingsOf(request) }));
 * ```
 */
export function check(handler: (request: CheckRequest) => CheckReply): Export {
  return exportOf("check_v1", readCheckRequest, handler, writeCheckReply);
}
