import assert from "node:assert/strict";
import { test } from "node:test";
import { normalize } from "./compare.mjs";

test("a set in another order is equal", () => {
  assert.equal(normalize([2, 1, "a"], [[]]), normalize(["a", 1, 2], [[]]));
  assert.equal(normalize({ a: [[2, 1], [3]] }, [["a", "*"]]), normalize({ a: [[1, 2], [3]] }, [["a", "*"]]));
  assert.equal(normalize({ a: [2, 1], b: 1 }, [["a"]]), normalize({ b: 1, a: [1, 2] }, [["a"]]));
});

test("a set with other items is different", () => {
  assert.notEqual(normalize([1, 1], [[]]), normalize([1], [[]]));
  assert.notEqual(normalize([1, 2], [[]]), normalize([1, 3], [[]]));
});

test("an array in another order is different", () => {
  assert.notEqual(normalize([2, 1]), normalize([1, 2]));
  assert.notEqual(normalize({ a: [2, 1], b: [2, 1] }, [["a"]]), normalize({ a: [1, 2], b: [1, 2] }, [["a"]]));
});

test("different texts of one number are equal", () => {
  assert.equal(normalize(JSON.parse("[1.0, 1e3, -0]")), normalize(JSON.parse("[1, 1000, 0]")));
  assert.notEqual(normalize(1.5), normalize(1));
  assert.notEqual(normalize(1), normalize("1"));
});

test("a path to a value that is not an array is an error in the case", () => {
  assert.throws(() => normalize({ a: 1 }, [["a"]]), /the case names a set/);
});
