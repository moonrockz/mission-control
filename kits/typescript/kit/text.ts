// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// A text of JavaScript counts UTF-16 code units, and the contract counts code
// points. These two functions change the one into the other.

function isHighSurrogate(unit: number): boolean {
  return unit >= 0xd800 && unit <= 0xdbff;
}

function isLowSurrogate(unit: number): boolean {
  return unit >= 0xdc00 && unit <= 0xdfff;
}

function splitsPair(text: string, utf16Index: number): boolean {
  return (
    utf16Index > 0 &&
    utf16Index < text.length &&
    isHighSurrogate(text.charCodeAt(utf16Index - 1)) &&
    isLowSurrogate(text.charCodeAt(utf16Index))
  );
}

/**
 * The code point index of the UTF-16 index `utf16Index` of `text`.
 *
 * The index of the end of the text, `text.length`, is in the text. An index in
 * the middle of a surrogate pair or outside the text is a `RangeError` that
 * names the index.
 */
export function codePointIndex(text: string, utf16Index: number): number {
  if (!Number.isInteger(utf16Index) || utf16Index < 0 || utf16Index > text.length) {
    throw new RangeError(`the UTF-16 index ${utf16Index} is outside the text, which has ${text.length} UTF-16 code units`);
  }
  if (splitsPair(text, utf16Index)) {
    throw new RangeError(`the UTF-16 index ${utf16Index} is in the middle of a surrogate pair`);
  }
  let count = 0;
  for (let index = 0; index < utf16Index; index += 1) {
    if (!splitsPair(text, index)) {
      count += 1;
    }
  }
  return count;
}

/**
 * The text of `text` from the code point index `start` to the code point index
 * `end`, without the code point at `end`.
 *
 * An index outside the text, or an `end` before `start`, is a `RangeError` that
 * names the index.
 */
export function sliceCodePoints(text: string, start: number, end: number): string {
  if (!Number.isInteger(start) || start < 0) {
    throw new RangeError(`the code point index ${start} is outside the text`);
  }
  if (!Number.isInteger(end) || end < start) {
    throw new RangeError(`the code point index ${end} is before the code point index ${start}`);
  }
  let count = 0;
  let from = -1;
  let index = 0;
  for (;;) {
    if (count === start) {
      from = index;
    }
    if (count === end) {
      return text.slice(from, index);
    }
    if (index >= text.length) {
      break;
    }
    index += splitsPair(text, index + 1) ? 2 : 1;
    count += 1;
  }
  const outside = from < 0 ? start : end;
  throw new RangeError(`the code point index ${outside} is outside the text, which has ${count} code points`);
}
