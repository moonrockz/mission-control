// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The view of a document, which a classify request and a check request have.

import * as request from "./request";

/** The facts of a document, of a part or of a range: each key with its values. */
export type Facts = ReadonlyMap<string, readonly string[]>;

/** A part of the outline of the document. */
export interface ViewPart {
  /** The key of the part, such as `0.1`. */
  readonly key: string;
  /** The key of the part that this part is in. A part of the top level has none. */
  readonly parent?: string;
  /** The name of the kind of the part: `section`, `paragraph`, `list-item`, `code-block` and the others, or the name of a custom kind as its provider wrote it. */
  readonly kind: string;
  /** The level of a section or of a heading. */
  readonly level?: number;
  readonly title?: string;
  /** The first code point of the part. A part with a selector in a named scheme has no range and no lines. */
  readonly start?: number;
  /** The code point after the last code point of the part. */
  readonly end?: number;
  readonly firstLine?: number;
  readonly lastLine?: number;
  readonly facts: Facts;
}

/** A line of the text of the document. */
export interface ViewLine {
  /** The number of the line. The first line has the number 1. */
  readonly number: number;
  /** The key of the deepest part that has the line. A line outside each part has none. */
  readonly part?: string;
  /** The first code point of the line. */
  readonly start: number;
  /** The code point after the last code point of the line, before its line end. */
  readonly end: number;
  readonly text: string;
}

/** A range of code points inside a part that has facts. */
export interface ViewRange {
  readonly part: string;
  readonly start: number;
  readonly end: number;
  readonly facts: Facts;
}

/** A document as an extension gets it: no path, no identifier and no time. */
export interface View {
  /** The facts about the full document. */
  readonly facts: Facts;
  readonly parts: readonly ViewPart[];
  readonly lines: readonly ViewLine[];
  readonly ranges: readonly ViewRange[];
}

function readFacts(parent: request.JsonObject, place: string): Facts {
  const value = request.object(parent, "facts", place);
  const facts = new Map<string, readonly string[]>();
  for (const key of request.keys(value)) {
    facts.set(key, request.list(value, key, request.at(place, "facts"), request.textItem));
  }
  return facts;
}

function readPart(value: unknown, place: string): ViewPart {
  const part = request.asObject(value, place);
  return {
    key: request.text(part, "key", place),
    parent: request.optionalText(part, "parent", place),
    kind: request.text(part, "kind", place),
    level: request.optionalInteger(part, "level", place),
    title: request.optionalText(part, "title", place),
    start: request.optionalInteger(part, "start", place),
    end: request.optionalInteger(part, "end", place),
    firstLine: request.optionalInteger(part, "first_line", place),
    lastLine: request.optionalInteger(part, "last_line", place),
    facts: readFacts(part, place),
  };
}

function readLine(value: unknown, place: string): ViewLine {
  const line = request.asObject(value, place);
  return {
    number: request.integer(line, "number", place),
    part: request.optionalText(line, "part", place),
    start: request.integer(line, "start", place),
    end: request.integer(line, "end", place),
    text: request.text(line, "text", place),
  };
}

function readRange(value: unknown, place: string): ViewRange {
  const range = request.asObject(value, place);
  return {
    part: request.text(range, "part", place),
    start: request.integer(range, "start", place),
    end: request.integer(range, "end", place),
    facts: readFacts(range, place),
  };
}

/** The view of the key `view` of a request. */
export function readView(parent: request.JsonObject): View {
  const view = request.object(parent, "view", "");
  return {
    facts: readFacts(request.object(view, "resource", "view"), "view.resource"),
    parts: request.list(view, "parts", "view", readPart),
    lines: request.list(view, "lines", "view", readLine),
    ranges: request.list(view, "ranges", "view", readRange),
  };
}
