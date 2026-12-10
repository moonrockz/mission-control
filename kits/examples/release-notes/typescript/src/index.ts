// The example extension `release-notes` in TypeScript.
//
// It is a structure provider for the format of team notes, the classifier of
// the rule `release-note-fixes` and the check of the rule
// `release-note-fix-has-ticket`. Each handler reads only its request, so an
// equal request gives an equal reply.

import {
  check,
  classify,
  outline,
  type Fact,
  type Finding,
  type Part,
  type View,
} from "../../../../typescript/kit";

/**
 * The tickets that are still open. An extension of a team asks its ticket
 * system. The example has a fixed list, so its reply does not change with the
 * time or the network.
 */
const openTickets: readonly string[] = ["PAY-1042"];

/** A block of a note: the first line is its title, and the lines after it are one paragraph. */
interface Block {
  readonly title: string;
  readonly start: number;
  end: number;
  bodyStart?: number;
}

function partOf(block: Block): Part {
  const section: Part = {
    kind: { type: "Section", level: 1 },
    title: block.title,
    selector: { type: "TextSpan", start: block.start, end: block.end },
  };
  if (block.bodyStart === undefined) {
    return section;
  }
  const paragraph: Part = {
    kind: { type: "Paragraph" },
    selector: { type: "TextSpan", start: block.bodyStart, end: block.end },
  };
  return { ...section, parts: [paragraph] };
}

/**
 * The outline of a note. An empty line ends a block. A block whose first line
 * starts with a space or a tab has no title, which is an error.
 */
function partsOf(text: string): Part[] {
  const parts: Part[] = [];
  let block: Block | undefined;
  // The place of the first code point of the line. `Array.from` gives the code points of a text.
  let start = 0;
  let number = 1;
  for (const line of text.split("\n")) {
    const end = start + Array.from(line).length;
    if (line === "") {
      if (block !== undefined) {
        parts.push(partOf(block));
        block = undefined;
      }
    } else if (block === undefined) {
      if (line.startsWith(" ") || line.startsWith("\t")) {
        throw new Error(`line ${number}: no heading`);
      }
      block = { title: line, start, end };
    } else {
      if (block.bodyStart === undefined) {
        block.bodyStart = start;
      }
      block.end = end;
    }
    start = end + 1;
    number += 1;
  }
  if (block !== undefined) {
    parts.push(partOf(block));
  }
  return parts;
}

/**
 * The ticket at the start of a line: two to ten capital letters, a hyphen and
 * one to nine digits, before a space or the end of the line.
 */
function ticketOf(line: string): string | undefined {
  return /^[A-Z]{2,10}-[0-9]{1,9}(?= |$)/.exec(line)?.[0];
}

/** The text of the first line of each part with a range of text, by the key of the part. */
function firstLines(view: View): Map<string, { start: number; text: string }> {
  const texts = new Map<number, string>();
  for (const line of view.lines) {
    if (!texts.has(line.start)) {
      texts.set(line.start, line.text);
    }
  }
  const lines = new Map<string, { start: number; text: string }>();
  for (const part of view.parts) {
    const text = part.start === undefined ? undefined : texts.get(part.start);
    if (part.start !== undefined && text !== undefined) {
      lines.set(part.key, { start: part.start, text });
    }
  }
  return lines;
}

/** A paragraph that starts with a ticket is a fix, and the ticket is a fact about its range. */
function factsOf(view: View): Fact[] {
  const lines = firstLines(view);
  const facts: Fact[] = [];
  for (const part of view.parts) {
    const line = lines.get(part.key);
    const ticket = line === undefined ? undefined : ticketOf(line.text);
    if (part.kind !== "paragraph" || line === undefined || ticket === undefined) {
      continue;
    }
    facts.push({ part: part.key, key: "type", value: "Fix" });
    facts.push({ part: part.key, start: line.start, end: line.start + ticket.length, key: "ticket", value: ticket });
  }
  return facts;
}

/** A fix names a ticket, and the ticket is not open. */
function findingsOf(view: View, targets: readonly string[]): Finding[] {
  const lines = firstLines(view);
  const findings: Finding[] = [];
  for (const target of targets) {
    const line = lines.get(target);
    if (line === undefined) {
      continue;
    }
    const ticket = ticketOf(line.text);
    if (ticket === undefined) {
      findings.push({ part: target, message: "the fix names no ticket" });
    } else if (openTickets.includes(ticket)) {
      findings.push({
        part: target,
        message: `${ticket} is still open`,
        hint: "Close the ticket or move the fix.",
        points: "2",
      });
    }
  }
  return findings;
}

export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));

export const classify_v1 = classify((request) => ({ facts: factsOf(request.view) }));

export const check_v1 = check((request) => {
  // The rule of the example has a part selector, so each of its requests has targets.
  if (request.targets === undefined) {
    throw new Error("the request has no targets");
  }
  return { findings: findingsOf(request.view, request.targets) };
});
