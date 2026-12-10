// Readers of a reply of the contract, for the test of the conformance
// fixtures: a fixture gives a reply as a JSON value, and the test needs it as a
// value of the types of the kit.

import type { CheckReply, Finding } from "../kit/check";
import type { ClassifyReply, Fact } from "../kit/classify";
import type { Outline, Part, PartKind, Selector } from "../kit/outline";

type JsonObject = { readonly [key: string]: unknown };

function object(value: unknown): JsonObject {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new Error("the value is not an object");
  }
  return value as JsonObject;
}

function list(value: unknown): unknown[] {
  if (!Array.isArray(value)) {
    throw new Error("the value is not a list");
  }
  return value;
}

function text(value: unknown): string {
  if (typeof value !== "string") {
    throw new Error("the value is not a text");
  }
  return value;
}

function integer(value: unknown): number {
  if (typeof value !== "number") {
    throw new Error("the value is not a number");
  }
  return value;
}

/** The name and the value of a case in the wrapper form: a text, or an object with one key. */
function wrapped(value: unknown): [string, JsonObject] {
  if (typeof value === "string") {
    return [value, {}];
  }
  const entries = Object.entries(object(value));
  if (entries.length !== 1) {
    throw new Error("the case is not in the wrapper form");
  }
  const [name, inner] = entries[0]!;
  return [name, object(inner)];
}

function readKind(value: unknown): PartKind {
  const [name, inner] = wrapped(value);
  switch (name) {
    case "Section":
    case "Heading":
      return { type: name, level: integer(inner.level) };
    case "Custom":
      return { type: name, name: text(inner.name) };
    case "Paragraph":
    case "List":
    case "ListItem":
    case "Table":
    case "CodeBlock":
    case "Quote":
      return { type: name };
    default:
      throw new Error(`the kit has no kind ${name}`);
  }
}

function readSelector(value: unknown): Selector {
  const [name, inner] = wrapped(value);
  switch (name) {
    case "TextSpan":
      return { type: name, start: integer(inner.start), end: integer(inner.end) };
    case "Scheme":
      return { type: name, scheme: text(inner.scheme), value: text(inner.value) };
    default:
      throw new Error(`the kit has no selector ${name}`);
  }
}

function readPart(value: unknown): Part {
  const part = object(value);
  return {
    kind: readKind(part.kind),
    ...(part.title === undefined ? {} : { title: text(part.title) }),
    selector: readSelector(part.selector),
    ...(part.parts === undefined ? {} : { parts: list(part.parts).map(readPart) }),
  };
}

/** The reply of `outline_v1` as a value of the kit. */
export function readOutline(value: unknown): Outline {
  return { parts: list(object(value).parts).map(readPart) };
}

function readFact(value: unknown): Fact {
  const fact = object(value);
  const base = { part: text(fact.part), key: text(fact.key), value: text(fact.value) };
  return fact.start === undefined && fact.end === undefined
    ? base
    : { ...base, start: integer(fact.start), end: integer(fact.end) };
}

/** The reply of `classify_v1` as a value of the kit. */
export function readClassifyReply(value: unknown): ClassifyReply {
  return { facts: list(object(value).facts).map(readFact) };
}

function readFinding(value: unknown): Finding {
  const finding = object(value);
  return {
    ...(finding.part === undefined ? {} : { part: text(finding.part) }),
    ...(finding.line === undefined ? {} : { line: integer(finding.line) }),
    message: text(finding.message),
    ...(finding.hint === undefined ? {} : { hint: text(finding.hint) }),
    ...(finding.points === undefined ? {} : { points: text(finding.points) }),
  };
}

/** The reply of `check_v1` as a value of the kit. */
export function readCheckReply(value: unknown): CheckReply {
  return { findings: list(object(value).findings).map(readFinding) };
}
