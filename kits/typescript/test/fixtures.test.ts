// The conformance fixtures of the contract, `kits/contract/v1/`. The test
// lists the files when it runs, so a new fixture needs no change here.

import { describe, expect, test } from "bun:test";
import { readdirSync, readFileSync } from "node:fs";
import { readCheckRequest, writeCheckReply } from "../kit/check";
import { readClassifyRequest, writeClassifyReply } from "../kit/classify";
import { readOutlineRequest, writeOutline } from "../kit/outline";
import { readClassifyReply, readCheckReply, readOutline } from "./replies";

const contract = `${import.meta.dir}/../../contract/v1`;

interface Call {
  /** Reads a request with the types of the kit. */
  readonly request: (value: unknown) => unknown;
  /** Reads a reply with the types of the kit, and writes it again. */
  readonly reply: (value: unknown) => unknown;
}

const calls: { readonly [folder: string]: Call } = {
  outline: { request: readOutlineRequest, reply: (value) => writeOutline(readOutline(value)) },
  classify: { request: readClassifyRequest, reply: (value) => writeClassifyReply(readClassifyReply(value)) },
  check: { request: readCheckRequest, reply: (value) => writeCheckReply(readCheckReply(value)) },
};

type Fixture = { readonly [key: string]: unknown };

function has(fixture: Fixture, key: string): boolean {
  return Object.prototype.hasOwnProperty.call(fixture, key);
}

/** A fixture whose expected result is an error is a case for the reader of Mission Control. */
function expectsAnError(fixture: Fixture): boolean {
  const expected = fixture.expected;
  return typeof expected === "object" && expected !== null && has(expected as Fixture, "Error");
}

/** A JSON value with the keys of each object in one order, so that two equal values give one text. */
function ordered(value: unknown): unknown {
  if (Array.isArray(value)) {
    return value.map(ordered);
  }
  if (typeof value === "object" && value !== null) {
    const object = value as Fixture;
    return Object.keys(object)
      .sort()
      .map((key) => [key, ordered(object[key])]);
  }
  return value;
}

for (const folder of Object.keys(calls)) {
  const call = calls[folder]!;
  const files = readdirSync(`${contract}/${folder}`)
    .filter((name) => name.endsWith(".json"))
    .sort();

  describe(`Conformance fixtures of ${folder}_v1`, () => {
    test("the folder has fixtures", () => {
      expect(files.length > 0).toBe(true);
    });

    for (const file of files) {
      test(`${folder}/${file}`, () => {
        const fixture = JSON.parse(readFileSync(`${contract}/${folder}/${file}`, "utf8")) as Fixture;

        call.request(fixture.request);

        if (has(fixture, "reply") && !expectsAnError(fixture)) {
          const written = call.reply(fixture.reply);
          expect(JSON.stringify(ordered(written))).toBe(JSON.stringify(ordered(fixture.reply)));
        }
      });
    }
  });
}
