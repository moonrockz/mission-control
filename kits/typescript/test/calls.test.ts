import { describe, expect, test } from "bun:test";
import { check, writeCheckReply, type CheckRequest } from "../kit/check";
import { classify, writeClassifyReply, type ClassifyRequest, type Fact } from "../kit/classify";
import { call, reply } from "./host";

const view = {
  resource: { facts: { type: ["Release Note"] } },
  parts: [
    { key: "0", kind: "section", level: 2, title: "Fixes", start: 27, end: 91, first_line: 4, last_line: 8, facts: {} },
    { key: "0.0", parent: "0", kind: "paragraph", start: 37, end: 64, first_line: 6, last_line: 6, facts: { type: ["Fix"] } },
    // `JSON.parse` gives the object the key `__proto__`. An object literal gives it a prototype.
    { key: "1", kind: "clause", facts: JSON.parse('{"__proto__": ["a", "b"]}') as unknown },
  ],
  lines: [
    { number: 1, start: 0, end: 3, text: "---" },
    { number: 6, part: "0.0", start: 37, end: 64, text: "PAY-1042 No crash on start." },
  ],
  ranges: [{ part: "0.0", start: 37, end: 45, facts: { ticket: ["PAY-1042"] } }],
};

describe("Function of an export", () => {
  test("Classify handler in TypeScript", () => {
    const requests: ClassifyRequest[] = [];
    const exported = classify((request) => {
      requests.push(request);
      return { facts: [{ part: "0.0", key: "type", value: "Fix" }] };
    });

    const result = call(exported, JSON.stringify({ classifier: "release-note-fixes", view }));

    expect(reply(result)).toEqual({ facts: [{ part: "0.0", key: "type", value: "Fix" }] });
    const request = requests[0]!;
    expect(request.classifier).toBe("release-note-fixes");
    expect([...request.view.facts]).toEqual([["type", ["Release Note"]]]);
    expect(request.view.parts[0]).toEqual({
      key: "0",
      parent: undefined,
      kind: "section",
      level: 2,
      title: "Fixes",
      start: 27,
      end: 91,
      firstLine: 4,
      lastLine: 8,
      facts: new Map(),
    });
    expect(request.view.parts[1]!.parent).toBe("0");
    expect(request.view.parts[1]!.facts.get("type")).toEqual(["Fix"]);
    expect(request.view.parts[2]!.start).toBe(undefined);
    expect(request.view.parts[2]!.facts.get("__proto__")).toEqual(["a", "b"]);
    expect(request.view.lines).toEqual([
      { number: 1, part: undefined, start: 0, end: 3, text: "---" },
      { number: 6, part: "0.0", start: 37, end: 64, text: "PAY-1042 No crash on start." },
    ]);
    expect(request.view.ranges).toEqual([
      { part: "0.0", start: 37, end: 45, facts: new Map([["ticket", ["PAY-1042"]]]) },
    ]);
  });

  test("Check handler in TypeScript", () => {
    const requests: CheckRequest[] = [];
    const exported = check((request) => {
      requests.push(request);
      return { findings: [] };
    });

    const result = call(
      exported,
      JSON.stringify({ rule: "release-note-fix-has-ticket", view, targets: ["0.0", "0.1"] }),
    );

    expect(reply(result)).toEqual({ findings: [] });
    expect(requests[0]!.rule).toBe("release-note-fix-has-ticket");
    expect(requests[0]!.view.parts.length).toBe(3);
    expect(requests[0]!.targets).toEqual(["0.0", "0.1"]);
  });

  test("Check request of a rule without a part selector", () => {
    const requests: CheckRequest[] = [];
    const exported = check((request) => {
      requests.push(request);
      return { findings: [{ message: "the note has no owner" }] };
    });

    const result = call(exported, JSON.stringify({ rule: "note-has-owner", view }));

    expect(reply(result)).toEqual({ findings: [{ message: "the note has no owner" }] });
    expect(requests[0]!.targets).toBe(undefined);
  });
});

describe("Reply in the encoding of the contract", () => {
  test("Finding without points", () => {
    expect(JSON.stringify(writeCheckReply({ findings: [{ part: "0.1", message: "the fix names no ticket" }] }))).toBe(
      '{"findings":[{"part":"0.1","message":"the fix names no ticket"}]}',
    );
  });

  test("Finding with each key", () => {
    const finding = {
      part: "0.0",
      line: 6,
      message: "PAY-1042 is still open",
      hint: "Close the ticket or move the fix.",
      points: "2",
      severity: "error",
    };

    expect(writeCheckReply({ findings: [finding] })).toEqual({
      findings: [
        { part: "0.0", line: 6, message: "PAY-1042 is still open", hint: "Close the ticket or move the fix.", points: "2" },
      ],
    });
  });

  test("Fact about a part and fact about a range", () => {
    const facts: Fact[] = [
      { part: "0.0", key: "type", value: "Fix" },
      { part: "0.0", start: 37, end: 45, key: "ticket", value: "PAY-1042" },
    ];

    expect(JSON.stringify(writeClassifyReply({ facts }))).toBe(
      '{"facts":[{"part":"0.0","key":"type","value":"Fix"},{"part":"0.0","start":37,"end":45,"key":"ticket","value":"PAY-1042"}]}',
    );
  });

  test("Fact with a key that the contract does not define", () => {
    const fact = { part: "0.0", key: "type", value: "Fix", origin: "guest", range: { start: 1, end: 2 } };

    expect(writeClassifyReply({ facts: [fact] })).toEqual({ facts: [{ part: "0.0", key: "type", value: "Fix" }] });
  });
});

describe("Reply without a null value", () => {
  // `JSON.stringify` writes null for a number that is not finite.
  test("Fact with a position that is not a number", () => {
    const exported = classify(() => ({ facts: [{ part: "0.0", key: "ticket", value: "PAY-1042", start: NaN, end: 45 }] }));

    const result = call(exported, JSON.stringify({ classifier: "c", view }));

    expect(result.output).toBe(undefined);
    expect(result.error).toBe("the key `start` of the reply is not a whole number");
  });

  test("Finding with a line that has a fraction", () => {
    expect(() => writeCheckReply({ findings: [{ line: 6.5, message: "m" }] })).toThrow(
      "the key `line` of the reply is not a whole number",
    );
  });

  test("Finding with a line that is not finite", () => {
    expect(() => writeCheckReply({ findings: [{ line: Infinity, message: "m" }] })).toThrow("the key `line` of the reply");
  });

  test("Finding with a message that is null", () => {
    const finding = { message: null } as unknown as { message: string };

    expect(() => writeCheckReply({ findings: [finding] })).toThrow("the key `message` of the reply is not a text");
  });
});

describe("Request that a kit cannot read", () => {
  const cases: [string, unknown, string][] = [
    ["Line number that is too large", { classifier: "c", view: { ...view, lines: [{ number: 2147483648, start: 0, end: 1, text: "a" }] } }, "`view.lines[0].number`"],
    ["View that is absent", { classifier: "c" }, "`view`"],
    ["Key of a part that is a number", { classifier: "c", view: { ...view, parts: [{ key: 0, kind: "section", facts: {} }] } }, "`view.parts[0].key`"],
    ["Line number with a fraction", { classifier: "c", view: { ...view, lines: [{ number: 1.5, start: 0, end: 1, text: "a" }] } }, "`view.lines[0].number`"],
    ["Fact value that is no list", { classifier: "c", view: { ...view, resource: { facts: { type: "Fix" } } } }, "`view.resource.facts.type`"],
    ["Fact value that is a number", { classifier: "c", view: { ...view, ranges: [{ part: "0", start: 0, end: 1, facts: { a: [1] } }] } }, "`view.ranges[0].facts.a[0]`"],
  ];
  for (const [name, input, named] of cases) {
    test(name, () => {
      let calls = 0;
      const exported = classify(() => {
        calls += 1;
        return { facts: [] };
      });

      const result = call(exported, JSON.stringify(input));

      expect(result.output).toBe(undefined);
      expect(result.error).toContain("classify_v1");
      expect(result.error).toContain(named);
      expect(calls).toBe(0);
    });
  }

  test("Target that is a number", () => {
    const exported = check(() => ({ findings: [] }));

    const result = call(exported, JSON.stringify({ rule: "r", view, targets: ["0.0", 1] }));

    expect(result.error).toContain("check_v1");
    expect(result.error).toContain("`targets[1]`");
  });
});
