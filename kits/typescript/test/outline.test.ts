import { describe, expect, test } from "bun:test";
import { outline, writeOutline, type Outline, type OutlineRequest, type Part } from "../kit/outline";
import { call, reply } from "./host";

const fixes = JSON.stringify({ media_type: "text/x-team-notes", text: "Fixes\nNo crash on start." });

const paragraph: Part = {
  kind: { type: "Paragraph" },
  selector: { type: "TextSpan", start: 6, end: 24 },
};

describe("Function of an export", () => {
  test("Outline handler in TypeScript", () => {
    const requests: OutlineRequest[] = [];
    const exported = outline((request) => {
      requests.push(request);
      return { parts: [paragraph] };
    });

    const result = call(exported, fixes);

    expect(requests).toEqual([{ mediaType: "text/x-team-notes", text: "Fixes\nNo crash on start." }]);
    expect(result.code).toBe(0);
    expect(reply(result)).toEqual({
      parts: [{ kind: "Paragraph", selector: { TextSpan: { start: 6, end: 24 } } }],
    });
  });
});

describe("Reply without a null value", () => {
  test("Selector with a position that is not a number", () => {
    const part: Part = { kind: { type: "Paragraph" }, selector: { type: "TextSpan", start: NaN, end: 5 } };

    expect(() => writeOutline({ parts: [part] })).toThrow("the key `start` of the reply is not a whole number");
  });

  test("Section with a level that is not a number", () => {
    const part: Part = { kind: { type: "Section", level: NaN }, selector: { type: "TextSpan", start: 0, end: 5 } };

    expect(() => writeOutline({ parts: [part] })).toThrow("the key `level` of the reply is not a whole number");
  });

  test("Title that is null", () => {
    const part = { ...paragraph, title: null } as unknown as Part;

    // A title that is absent gives no key. The kit reads null as absent.
    expect(writeOutline({ parts: [part] })).toEqual({
      parts: [{ kind: "Paragraph", selector: { TextSpan: { start: 6, end: 24 } } }],
    });
  });
});

describe("Reply in the encoding of the contract", () => {
  test("Part without a title", () => {
    expect(writeOutline({ parts: [paragraph] })).toEqual({
      parts: [{ kind: "Paragraph", selector: { TextSpan: { start: 6, end: 24 } } }],
    });
  });

  test("Section with a level", () => {
    const section: Part = {
      kind: { type: "Section", level: 2 },
      title: "Fixes",
      selector: { type: "TextSpan", start: 0, end: 24 },
      parts: [paragraph],
    };

    expect(writeOutline({ parts: [section] })).toEqual({
      parts: [
        {
          kind: { Section: { level: 2 } },
          title: "Fixes",
          selector: { TextSpan: { start: 0, end: 24 } },
          parts: [{ kind: "Paragraph", selector: { TextSpan: { start: 6, end: 24 } } }],
        },
      ],
    });
  });

  test("Each kind and each selector in the wrapper form", () => {
    const span = { type: "TextSpan", start: 0, end: 1 } as const;
    const written = { TextSpan: { start: 0, end: 1 } };
    const parts: Part[] = [
      { kind: { type: "Heading", level: 3 }, selector: span },
      { kind: { type: "List" }, selector: span },
      { kind: { type: "ListItem" }, selector: span },
      { kind: { type: "Table" }, selector: span },
      { kind: { type: "CodeBlock" }, selector: span },
      { kind: { type: "Quote" }, selector: span },
      { kind: { type: "Custom", name: "slide" }, selector: { type: "Scheme", scheme: "office.selector/1", value: "slide[2]" } },
    ];

    expect(writeOutline({ parts })).toEqual({
      parts: [
        { kind: { Heading: { level: 3 } }, selector: written },
        { kind: "List", selector: written },
        { kind: "ListItem", selector: written },
        { kind: "Table", selector: written },
        { kind: "CodeBlock", selector: written },
        { kind: "Quote", selector: written },
        { kind: { Custom: { name: "slide" } }, selector: { Scheme: { scheme: "office.selector/1", value: "slide[2]" } } },
      ],
    });
  });

  test("Value with a key that the contract does not define", () => {
    const colored = { ...paragraph, color: "red", kind: { type: "Paragraph", color: "red" } };
    const part: Part = colored as Part;

    expect(JSON.stringify(writeOutline({ parts: [part] }))).toBe(
      '{"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}',
    );
  });

  test("A null value of a value without types is an absent key", () => {
    const part = { ...paragraph, title: null, parts: null } as unknown as Part;

    expect(JSON.stringify(writeOutline({ parts: [part] }))).toBe(
      '{"parts":[{"kind":"Paragraph","selector":{"TextSpan":{"start":6,"end":24}}}]}',
    );
  });

  test("A kind that the contract does not have is an error of the guest", () => {
    const part = { ...paragraph, kind: { type: "Slide" } } as unknown as Part;
    const exported = outline(() => ({ parts: [part] }));

    const result = call(exported, fixes);

    expect(result.output).toBe(undefined);
    expect(result.error).toContain("`Slide`");
  });
});

describe("Request that a kit cannot read", () => {
  const cases: [string, string, string][] = [
    ["Text that is a number", '{"media_type": "text/x-team-notes", "text": 5}', "`text`"],
    ["Media type that is absent", '{"text": "a"}', "`media_type`"],
    ["Request that is a list", "[]", "`$`"],
    ["Request that is not JSON", "{", "not a JSON document"],
  ];
  for (const [name, input, named] of cases) {
    test(name, () => {
      let calls = 0;
      const exported = outline((): Outline => {
        calls += 1;
        return { parts: [] };
      });

      const result = call(exported, input);

      expect(result.output).toBe(undefined);
      expect(result.error).toContain("outline_v1");
      expect(result.error).toContain(named);
      expect(calls).toBe(0);
    });
  }
});

describe("Error of a handler", () => {
  test("Error in a TypeScript handler", () => {
    const exported = outline(() => {
      throw new Error("line 3: no heading");
    });

    const result = call(exported, fixes);

    expect(result.output).toBe(undefined);
    expect(result.error).toContain("line 3: no heading");
  });

  test("Next call after an error", () => {
    const exported = outline((request) => {
      if (request.text === "") {
        throw new Error("no text");
      }
      return { parts: [paragraph] };
    });

    const first = call(exported, JSON.stringify({ media_type: "text/x-team-notes", text: "" }));
    const second = call(exported, fixes);

    expect(first.error).toContain("no text");
    expect(reply(second)).toEqual({
      parts: [{ kind: "Paragraph", selector: { TextSpan: { start: 6, end: 24 } } }],
    });
  });

  test("A thrown value that is no error", () => {
    const exported = outline(() => {
      throw "line 4: two titles";
    });

    expect(call(exported, fixes).error).toContain("line 4: two titles");
  });
});
