// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// The export `outline_v1` of a structure provider.

import { exportOf, type Export } from "./host";
import * as replies from "./reply";
import * as request from "./request";

/** The request of `outline_v1`. */
export interface OutlineRequest {
  /** The media type of the declaration, such as `text/x-team-notes`. */
  readonly mediaType: string;
  /** The text of the file. A position in it is an index in code points. */
  readonly text: string;
}

/** The kind of a part. */
export type PartKind =
  | { readonly type: "Section"; readonly level: number }
  | { readonly type: "Heading"; readonly level: number }
  | { readonly type: "Paragraph" }
  | { readonly type: "List" }
  | { readonly type: "ListItem" }
  | { readonly type: "Table" }
  | { readonly type: "CodeBlock" }
  | { readonly type: "Quote" }
  | { readonly type: "Custom"; readonly name: string };

/** The place of a part in its file. */
export type Selector =
  | { readonly type: "TextSpan"; readonly start: number; readonly end: number }
  | { readonly type: "Scheme"; readonly scheme: string; readonly value: string };

/** A part of an outline. */
export interface Part {
  readonly kind: PartKind;
  /** A section has a title. A heading can have one. No other kind has one. */
  readonly title?: string;
  readonly selector: Selector;
  /** The parts inside this part, in the order of the file. */
  readonly parts?: readonly Part[];
}

/** The reply of `outline_v1`. */
export interface Outline {
  /** The parts of the top level, in the order of the file. */
  readonly parts: readonly Part[];
}

/** The request of `outline_v1` from its JSON value. */
export function readOutlineRequest(value: unknown): OutlineRequest {
  const root = request.asObject(value, "");
  return {
    mediaType: request.text(root, "media_type", ""),
    text: request.text(root, "text", ""),
  };
}

function writeKind(kind: PartKind): unknown {
  switch (kind.type) {
    case "Section":
      return { Section: { level: replies.whole(kind.level, "level") } };
    case "Heading":
      return { Heading: { level: replies.whole(kind.level, "level") } };
    case "Custom":
      return { Custom: { name: replies.text(kind.name, "name") } };
    case "Paragraph":
    case "List":
    case "ListItem":
    case "Table":
    case "CodeBlock":
    case "Quote":
      return kind.type;
    default:
      throw new Error(`the kind of a part has the type \`${String((kind as { type: unknown }).type)}\`, which the contract does not have`);
  }
}

function writeSelector(selector: Selector): unknown {
  switch (selector.type) {
    case "TextSpan":
      return { TextSpan: { start: replies.whole(selector.start, "start"), end: replies.whole(selector.end, "end") } };
    case "Scheme":
      return { Scheme: { scheme: replies.text(selector.scheme, "scheme"), value: replies.text(selector.value, "value") } };
    default:
      throw new Error(`the selector of a part has the type \`${String((selector as { type: unknown }).type)}\`, which the contract does not have`);
  }
}

function writePart(part: Part): unknown {
  const value: { [key: string]: unknown } = { kind: writeKind(part.kind) };
  if (part.title != null) {
    value.title = replies.text(part.title, "title");
  }
  value.selector = writeSelector(part.selector);
  if (part.parts != null) {
    value.parts = part.parts.map(writePart);
  }
  return value;
}

/**
 * The JSON value of the reply of `outline_v1`.
 *
 * It has each key of the contract by its name and no other key, no null value,
 * and each case of a union in the wrapper form.
 */
export function writeOutline(outline: Outline): unknown {
  return { parts: outline.parts.map(writePart) };
}

/**
 * Makes the export `outline_v1` from a handler:
 *
 * ```ts
 * export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));
 * ```
 */
export function outline(handler: (request: OutlineRequest) => Outline): Export {
  return exportOf("outline_v1", readOutlineRequest, handler, writeOutline);
}
