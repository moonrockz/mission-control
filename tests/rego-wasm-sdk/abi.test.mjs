// Calls the exports without an SDK, in the module of the bundler and in the module of `opa build`. The SDKs do
// not use all functions. `opa` in a test is the value of OPA where it is different.
import assert from "node:assert/strict";
import { test } from "node:test";
import { cases, moduleBytes } from "./files.mjs";

class Host {
  constructor(kind, name, { builtins = {}, pages = 5, maximum } = {}) {
    this.memory = new WebAssembly.Memory({ initial: pages, maximum });
    this.module = new WebAssembly.Module(moduleBytes(kind, name));
    const call = (id, context, ...args) => {
      const builtin = builtins[this.names[id]];
      const result = builtin(this, context, ...args);
      return result === undefined ? 0 : this.json(result);
    };
    const names = ["opa_builtin0", "opa_builtin1", "opa_builtin2", "opa_builtin3", "opa_builtin4"];
    this.instance = new WebAssembly.Instance(this.module, {
      env: {
        memory: this.memory,
        opa_abort: (address) => {
          throw new Error(`abort: ${this.text(address)}`);
        },
        opa_println: () => {},
        ...Object.fromEntries(names.map((name) => [name, call])),
      },
    });
    this.x = this.instance.exports;
    this.names = Object.fromEntries(Object.entries(this.read(this.x.builtins())).map(([key, id]) => [id, key]));
    this.ids = this.read(this.x.entrypoints());
    this.base = this.x.opa_heap_ptr_get();
  }
  /** The text at the address, up to the zero byte. */
  text(address) {
    const bytes = new Uint8Array(this.memory.buffer);
    return new TextDecoder().decode(bytes.slice(address, bytes.indexOf(0, address)));
  }
  /** The address of new bytes with this text, and their length. */
  bytes(text) {
    const data = typeof text === "string" ? new TextEncoder().encode(text) : text;
    const address = this.x.opa_malloc(data.length);
    new Uint8Array(this.memory.buffer).set(data, address);
    return [address, data.length];
  }
  json(value) {
    return this.x.opa_json_parse(...this.bytes(JSON.stringify(value)));
  }
  value(text) {
    return this.x.opa_value_parse(...this.bytes(text));
  }
  rego(address) {
    return this.text(this.x.opa_value_dump(address));
  }
  read(address) {
    return JSON.parse(this.text(this.x.opa_json_dump(address)));
  }
  context({ input = 0, data = 0, entrypoint } = {}) {
    const context = this.x.opa_eval_ctx_new();
    this.x.opa_eval_ctx_set_input(context, input);
    this.x.opa_eval_ctx_set_data(context, data);
    if (entrypoint !== undefined) {
      this.x.opa_eval_ctx_set_entrypoint(context, entrypoint);
    }
    return context;
  }
  evaluate(options) {
    const context = this.context(options);
    assert.equal(this.x.eval(context), 0);
    return this.x.opa_eval_ctx_get_result(context);
  }
  /** `opa_eval` with the input text at the heap pointer. */
  evalText(entrypoint, text, { format = 0, data = 0, reserved = 0 } = {}) {
    const heap = this.x.opa_heap_ptr_get();
    const input = new TextEncoder().encode(text);
    new Uint8Array(this.memory.buffer).set(input, heap);
    const end = heap + input.length;
    return this.text(this.x.opa_eval(reserved, entrypoint, data, heap, input.length, end, format));
  }
}

/** Runs a function with both modules and compares what it returns. */
function both(title, name, run, { expected, opa = expected, host }) {
  for (const [kind, wanted] of [["policy", expected], ["opa", opa]]) {
    test(`${title}: ${kind}`, () => {
      assert.deepEqual(run(new Host(kind, name, host)), wanted);
    });
  }
}

const aborts = (run) => {
  try {
    run();
    return "no abort";
  } catch (error) {
    return error.message;
  }
};

test("both modules have the same exports", () => {
  for (const { name } of cases) {
    const [policy, opa] = ["policy", "opa"].map((kind) => {
      const module = new WebAssembly.Module(moduleBytes(kind, name));
      return WebAssembly.Module.exports(module).map((item) => `${item.kind} ${item.name}`).sort();
    });
    assert.equal(policy.length, 26);
    assert.deepEqual(policy, opa);
  }
});

both(
  "the functions have the same number of arguments, and the globals have the ABI version",
  "allow",
  ({ x }) => [
    x.opa_wasm_abi_version.value,
    x.opa_wasm_abi_minor_version.value,
    ...["eval", "opa_eval", "opa_malloc", "opa_json_parse", "opa_value_parse", "opa_value_add_path"].map(
      (name) => x[name].length,
    ),
    ...["opa_value_remove_path", "opa_eval_ctx_set_input", "opa_heap_ptr_set", "builtins"].map(
      (name) => x[name].length,
    ),
  ],
  { expected: [1, 3, 1, 7, 1, 2, 2, 3, 2, 2, 1, 0] },
);

test("a policy module imports only names of the ABI", () => {
  for (const { name } of cases) {
    const imports = WebAssembly.Module.imports(new WebAssembly.Module(moduleBytes("policy", name)));
    const names = imports.map((item) => `${item.module}.${item.name}`);
    assert.ok(names.every((item) => /^env\.(memory|opa_abort|opa_builtin[0-4])$/.test(item)), names.join());
  }
});

both("the tables", "allow", (h) => [h.ids, h.names], {
  expected: [{ "demo/allow": 0, "demo/page": 1 }, { 0: "http.send" }],
});

both(
  "value texts",
  "texts",
  (h) =>
    ["{1, \"a\"}", "set()", "{[1]: {2}}", "{\"a\": [true, null]}", "x", "f(1)", "`raw`", "# c", ""].map((text) => {
      const address = h.value(text);
      return address === 0 ? 0 : h.rego(address);
    }),
  { expected: ["{1, \"a\"}", "set()", "{[1]: {2}}", "{\"a\": [true, null]}", 0, 0, 0, 0, 0] },
);

both(
  "JSON texts that are not valid",
  "texts",
  (h) => ["", "{\"a\":1,}", ".5", "1 2", "[1,]", "{1:2}"].map((text) => h.x.opa_json_parse(...h.bytes(text)) === 0),
  { expected: [true, true, true, true, true, true], opa: [true, true, true, false, false, false] },
);

both(
  "JSON texts of sets and keys",
  "texts",
  (h) => ["{\"b\", \"a\"}", "{[1, 2]: 3}", "\"a😀b\"", "1.0", "1e3"].map((text) => h.text(h.x.opa_json_dump(h.value(text)))),
  {
    expected: ["[\"a\",\"b\"]", "{\"[1,2]\":3}", "\"a😀b\"", "1", "1000"],
    // OPA writes a set in the order of its hash table.
    opa: ["[\"b\",\"a\"]", "{\"[1,2]\":3}", "\"a😀b\"", "1.0", "1e3"],
  },
);

both(
  "a byte that is not UTF-8",
  "texts",
  (h) => aborts(() => h.x.opa_value_parse(...h.bytes(new Uint8Array([0x22, 0xff, 0x22])))),
  { expected: "abort: illegal utf-8" },
);

both("the dumps of the address 0", "texts", ({ x }) => [x.opa_json_dump(0), x.opa_value_dump(0)], {
  expected: [0, 0],
});

const change = (h, document, path, value) => {
  const address = h.value(document);
  const status =
    value === undefined
      ? h.x.opa_value_remove_path(address, h.value(path))
      : h.x.opa_value_add_path(address, h.value(path), h.value(value));
  return [status, h.rego(address)];
};

both(
  "changes of a document",
  "texts",
  (h) => [
    change(h, "{}", "[\"a\", \"b\"]", "1"),
    change(h, "{\"a\": 1}", "[\"a\"]", "{2}"),
    change(h, "{\"a\": [1]}", "[\"a\", \"b\"]", "2"),
    change(h, "{\"a\": 1}", "[]", "2"),
    change(h, "{\"a\": 1}", "\"a\"", "2"),
    change(h, "{\"a\": 1}", "[1, \"b\"]", "2"),
    change(h, "{\"a\": {\"b\": 1, \"c\": 2}}", "[\"a\", \"b\"]"),
    change(h, "{}", "[\"x\", \"y\"]"),
    change(h, "{\"a\": 1}", "[]"),
  ],
  {
    expected: [
      [0, "{\"a\": {\"b\": 1}}"],
      [0, "{\"a\": {2}}"],
      [2, "{\"a\": [1]}"],
      [3, "{\"a\": 1}"],
      [3, "{\"a\": 1}"],
      [3, "{\"a\": 1}"],
      [0, "{\"a\": {\"c\": 2}}"],
      [0, "{}"],
      [3, "{\"a\": 1}"],
    ],
  },
);

both("a remove with a last part that is not a string", "texts", (h) => change(h, "{\"a\": {\"b\": 1}}", "[\"a\", 1]"), {
  expected: [3, "{\"a\": {\"b\": 1}}"],
  opa: [0, "{\"a\": {\"b\": 1}}"],
});

both(
  "changes without a document, a path or a value",
  "texts",
  (h) => {
    const path = h.value("[\"a\"]");
    const one = h.value("1");
    const status = (run) => {
      try {
        return run();
      } catch {
        return "error";
      }
    };
    return [
      h.x.opa_value_add_path(0, path, one),
      h.x.opa_value_add_path(0, h.value("[]"), one),
      h.x.opa_value_add_path(h.value("{}"), 0, one),
      status(() => h.x.opa_value_remove_path(0, path)),
      status(() => h.x.opa_value_add_path(h.value("{}"), path, 0)),
    ];
  },
  // OPA stops with a trap for the remove, and it puts the address 0 into the document for the last add.
  { expected: [2, 3, 3, 2, "error"], opa: [2, 3, 3, "error", 0] },
);

both(
  "a free of 0 bytes keeps the next value",
  "allow",
  (h) => {
    const bytes = h.x.opa_malloc(0);
    const table = h.x.entrypoints();
    h.x.opa_free(bytes);
    return h.read(table);
  },
  { expected: { "demo/allow": 0, "demo/page": 1 } },
);

both(
  "half of a surrogate pair",
  "texts",
  (h) => {
    const run = () => h.text(h.x.opa_json_dump(h.json("a\ud83d")));
    try {
      return run();
    } catch (error) {
      return error.message;
    }
  },
  { expected: "\"a\ufffd\"", opa: "abort: illegal string escape character" },
);

both(
  "a change of a value that is in a document",
  "texts",
  (h) => {
    const [document, part] = [h.value("{}"), h.value("{\"x\": 1}")];
    h.x.opa_value_add_path(document, h.value("[\"a\"]"), part);
    h.x.opa_value_add_path(part, h.value("[\"x\"]"), h.value("2"));
    return h.rego(document);
  },
  { expected: "{\"a\": {\"x\": 1}}", opa: "{\"a\": {\"x\": 2}}" },
);

both(
  "a new context",
  "allow",
  (h) => {
    const context = h.x.opa_eval_ctx_new();
    const before = h.x.opa_eval_ctx_get_result(context);
    h.x.eval(context);
    return [before, h.rego(h.x.opa_eval_ctx_get_result(context))];
  },
  { expected: [0, "{{\"result\": false}}"] },
);

both(
  "an evaluation with one call",
  "allow",
  (h) => [
    h.evalText(0, "{\"user\": \"alice\"}"),
    h.evalText(0, "{\"user\": \"alice\"}", { format: 1 }),
    h.evalText(0, "{bad"),
    h.evalText(0, ""),
    h.evalText(1, "{}"),
    h.evalText(1, "{}", { format: 1 }),
  ],
  { expected: ["[{\"result\":true}]", "{{\"result\": true}}", "[{\"result\":false}]", "[{\"result\":false}]", "[]", "set()"] },
);

both(
  "wrong arguments of an evaluation",
  "allow",
  (h) => [aborts(() => h.evalText(0, "{}", { reserved: 1 })), aborts(() => h.evaluate({ entrypoint: 99 }))],
  { expected: ["abort: invalid reserved argument", "abort: internal: illegal entrypoint id"] },
);

both(
  "evaluate() of the Java SDK without an input",
  "data",
  (h) => {
    const data = h.json({ roles: { a: [], b: [] } });
    const context = h.x.opa_eval_ctx_new();
    h.x.opa_heap_ptr_set(context);
    h.x.opa_malloc(0);
    h.x.opa_eval_ctx_set_input(context, 0);
    h.x.opa_eval_ctx_set_data(context, data);
    h.x.opa_eval_ctx_set_entrypoint(context, h.ids["demo/users"]);
    return [h.x.eval(context), h.read(h.x.opa_eval_ctx_get_result(context))];
  },
  { expected: [0, [{ result: 2 }]] },
);

both(
  "a host builtin that calls the module",
  "allow",
  (h) => {
    const result = h.read(h.evaluate({ entrypoint: 1, input: h.json({ url: "u" }) }));
    return [result, h.read(h.evaluate({ entrypoint: 1, input: h.json({ url: "none" }) }))];
  },
  {
    expected: [[{ result: { id: 0, request: { method: "GET", url: "u" } } }], []],
    host: {
      builtins: {
        "http.send": (h, context, argument) => {
          assert.equal(context, 0);
          const request = h.read(argument);
          return request.url === "none" ? undefined : { id: 0, request };
        },
      },
    },
  },
);

both(
  "the stash functions around an evaluation",
  "data",
  (h) => {
    const data = h.json({ roles: { a: ["x"] } });
    h.x.opa_heap_blocks_stash();
    const result = h.read(h.evaluate({ data, input: h.json({ user: "a" }) }));
    h.x.opa_heap_blocks_restore();
    h.x.opa_heap_stash_clear();
    return [result, h.read(data)];
  },
  { expected: [[{ result: ["x"] }], { roles: { a: ["x"] } }] },
);

both(
  "10,000 evaluations with a reset of the heap pointer",
  "data",
  (h) => {
    const data = h.json({ roles: { a: ["x"] } });
    const heap = h.x.opa_heap_ptr_get();
    const run = () => {
      h.x.opa_heap_ptr_set(heap);
      return JSON.stringify(h.read(h.evaluate({ data, input: h.json({ user: "a" }) })));
    };
    const first = run();
    const size = h.memory.buffer.byteLength;
    for (let index = 0; index < 10_000; index++) {
      assert.equal(run(), first);
    }
    return [first, h.memory.buffer.byteLength - size];
  },
  { expected: ["[{\"result\":[\"x\"]}]", 0] },
);

test("a value that the host freed or reset is an error of the policy module", () => {
  const h = new Host("policy", "texts");
  const [freed, reset] = [h.value("{1}"), h.value("{2}")];
  h.x.opa_value_free(freed);
  h.x.opa_value_free(0);
  h.x.opa_heap_ptr_set(reset);
  for (const address of [freed, reset]) {
    assert.equal(aborts(() => h.read(address)), `abort: opa_json_dump: no value at address ${address}`);
  }
});

test("a full memory is an error, and the module works after a reset", () => {
  const h = new Host("policy", "allow", { maximum: 5 });
  assert.equal(aborts(() => h.x.opa_malloc(6 * 65536)), "abort: opa_malloc: failed");
  h.x.opa_heap_ptr_set(h.base);
  assert.equal(h.evalText(0, "{\"user\": \"alice\"}"), "[{\"result\":true}]");
});

test("the next evaluation works after a full stack of the host", () => {
  const h = new Host("policy", "texts");
  const deep = "[".repeat(200_000) + "]".repeat(200_000);
  assert.throws(() => h.evalText(0, deep), RangeError);
  h.x.opa_heap_ptr_set(h.base);
  assert.equal(h.evalText(0, "[1]"), "[{\"result\":[1]}]");
});
