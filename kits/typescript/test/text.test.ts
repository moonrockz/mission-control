import { describe, expect, test } from "bun:test";
import { codePointIndex, sliceCodePoints } from "../kit/text";

describe("Positions in code points", () => {
  test("Character outside the basic plane", () => {
    expect(codePointIndex("a😀b", 3)).toBe(2);
  });

  test("Text between two code point indexes", () => {
    expect(sliceCodePoints("a😀b", 1, 2)).toBe("😀");
  });

  test("Index in the middle of a pair", () => {
    expect(() => codePointIndex("a😀b", 2)).toThrow("index 2 ");
  });

  test("Index after the end of the text", () => {
    expect(() => codePointIndex("a😀b", 9)).toThrow("index 9 ");
  });

  test("Index of the end of the text", () => {
    expect(codePointIndex("a😀b", 4)).toBe(3);
    expect(sliceCodePoints("a😀b", 3, 3)).toBe("");
  });

  test("Index that is negative or no integer", () => {
    expect(() => codePointIndex("ab", -1)).toThrow("index -1 ");
    expect(() => codePointIndex("ab", 0.5)).toThrow("index 0.5 ");
    expect(() => sliceCodePoints("ab", -1, 1)).toThrow("index -1 ");
  });

  test("Code point index outside the text", () => {
    expect(() => sliceCodePoints("a😀b", 1, 4)).toThrow("index 4 ");
    expect(() => sliceCodePoints("a😀b", 5, 6)).toThrow("index 5 ");
    expect(() => sliceCodePoints("a😀b", 2, 1)).toThrow("index 1 ");
  });

  test("Surrogate that is not in a pair counts as one code point", () => {
    const text = "a\ud83db\ude00";
    expect(codePointIndex(text, 2)).toBe(2);
    expect(codePointIndex(text, 4)).toBe(4);
    expect(sliceCodePoints(text, 1, 2)).toBe("\ud83d");
  });

  test("The two functions agree with Array.from for each index", () => {
    const texts = ["", "abc", "a😀b", "😀😀", "x𝒳y😀", "é😀\n𐍈z", "👩‍👩‍👧"];
    for (const text of texts) {
      const points = Array.from(text);
      let utf16Index = 0;
      for (let index = 0; index <= points.length; index += 1) {
        expect(codePointIndex(text, utf16Index)).toBe(index);
        for (let end = index; end <= points.length; end += 1) {
          expect(sliceCodePoints(text, index, end)).toBe(points.slice(index, end).join(""));
        }
        utf16Index += points[index]?.length ?? 0;
      }
      expect(utf16Index).toBe(text.length);
    }
  });
});
