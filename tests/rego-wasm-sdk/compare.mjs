// The comparison of results. JSON has no sets, so a case names the paths of the result that are sets.

/** JSON text with sorted keys, so equal values have equal texts. */
export function canonical(value) {
  if (Array.isArray(value)) {
    return `[${value.map(canonical).join(",")}]`;
  }
  if (value !== null && typeof value === "object") {
    const entries = Object.keys(value).sort();
    return `{${entries.map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`).join(",")}}`;
  }
  // `-0` and `0` are the same number in JSON.
  return JSON.stringify(value);
}

function sortAt(value, path) {
  if (path.length === 0) {
    if (!Array.isArray(value)) {
      throw new Error(`the case names a set, and the result has ${canonical(value)}`);
    }
    return [...value].sort((a, b) => (canonical(a) < canonical(b) ? -1 : 1));
  }
  const [key, ...rest] = path;
  if (Array.isArray(value)) {
    return value.map((item, index) => (key === "*" || key === index ? sortAt(item, rest) : item));
  }
  if (value === null || typeof value !== "object") {
    return value;
  }
  return Object.fromEntries(
    Object.entries(value).map(([name, item]) => [name, key === "*" || key === name ? sortAt(item, rest) : item]),
  );
}

/**
 * The text of a value for a comparison. `sets` is a list of paths. A path is a list of keys, and `*` is each
 * key. The order of the items at these paths has no meaning.
 */
export function normalize(value, sets = []) {
  return canonical(sets.reduce(sortAt, value));
}
