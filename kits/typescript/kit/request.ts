// Mission Control guest kit for TypeScript. Extension contract version 1.
//
// Reads the values of a request. Mission Control writes a request, so a value
// that does not fit is a request of a different contract version, and the kit
// stops with an error that names the key.

/** A request that is not a request of contract version 1. */
export class RequestError extends Error {
  /** The key of the request that does not fit, such as `view.parts[0].key`. */
  readonly key: string;

  constructor(key: string, problem: string) {
    super(`the key \`${key}\` of the request ${problem}`);
    this.name = "RequestError";
    this.key = key;
  }
}

/** A JSON object of a request. */
export type JsonObject = { readonly [key: string]: unknown };

function has(object: JsonObject, key: string): boolean {
  return Object.prototype.hasOwnProperty.call(object, key);
}

/** The place of `key` in the object at `place`. */
export function at(place: string, key: string): string {
  return place === "" ? key : `${place}.${key}`;
}

/** `value` as a JSON object. `key` names it in an error. */
export function asObject(value: unknown, key: string): JsonObject {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new RequestError(key === "" ? "$" : key, "is not an object");
  }
  return value as JsonObject;
}

function need(object: JsonObject, key: string, place: string): unknown {
  if (!has(object, key)) {
    throw new RequestError(at(place, key), "is absent");
  }
  return object[key];
}

function asText(value: unknown, key: string): string {
  if (typeof value !== "string") {
    throw new RequestError(key, "is not a text");
  }
  return value;
}

function asInteger(value: unknown, key: string): number {
  // The contract has whole numbers of 32 bits, and no negative zero.
  if (
    typeof value !== "number" ||
    !Number.isInteger(value) ||
    Object.is(value, -0) ||
    value < -2147483648 ||
    value > 2147483647
  ) {
    throw new RequestError(key, "is not an integer");
  }
  return value;
}

/** The text of a necessary key. */
export function text(object: JsonObject, key: string, place: string): string {
  return asText(need(object, key, place), at(place, key));
}

/** The text of an optional key. */
export function optionalText(object: JsonObject, key: string, place: string): string | undefined {
  return has(object, key) ? asText(object[key], at(place, key)) : undefined;
}

/** The integer of a necessary key. */
export function integer(object: JsonObject, key: string, place: string): number {
  return asInteger(need(object, key, place), at(place, key));
}

/** The integer of an optional key. */
export function optionalInteger(object: JsonObject, key: string, place: string): number | undefined {
  return has(object, key) ? asInteger(object[key], at(place, key)) : undefined;
}

/** The object of a necessary key. */
export function object(parent: JsonObject, key: string, place: string): JsonObject {
  return asObject(need(parent, key, place), at(place, key));
}

/** The items of a necessary list, each read by `item` with its place. */
export function list<Item>(
  parent: JsonObject,
  key: string,
  place: string,
  item: (value: unknown, place: string) => Item,
): Item[] {
  return asList(need(parent, key, place), at(place, key), item);
}

/** The items of an optional list. */
export function optionalList<Item>(
  parent: JsonObject,
  key: string,
  place: string,
  item: (value: unknown, place: string) => Item,
): Item[] | undefined {
  return has(parent, key) ? asList(parent[key], at(place, key), item) : undefined;
}

function asList<Item>(
  value: unknown,
  key: string,
  item: (value: unknown, place: string) => Item,
): Item[] {
  if (!Array.isArray(value)) {
    throw new RequestError(key, "is not a list");
  }
  return value.map((entry, index) => item(entry, `${key}[${index}]`));
}

/** A text item of a list. */
export function textItem(value: unknown, place: string): string {
  return asText(value, place);
}

/** The keys of an object, in the order of the request. */
export function keys(value: JsonObject): string[] {
  return Object.keys(value);
}
