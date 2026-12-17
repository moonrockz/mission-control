///|
extern "js" fn run_redeem_boundary_probe_js(
  token : String,
  status : Int32,
  body_json : String,
) -> @js_async.Promise[String] =
  #| (token, status, bodyJson) => new Promise((resolve) => {
  #|   const events = [];
  #|   const prevFetch = globalThis.fetch;
  #|   const prevStorage = globalThis.localStorage;
  #|   const prevLocation = globalThis.location;
  #|   const restore = () => {
  #|     globalThis.fetch = prevFetch;
  #|     if (prevStorage === undefined) delete globalThis.localStorage; else globalThis.localStorage = prevStorage;
  #|     if (prevLocation === undefined) delete globalThis.location; else globalThis.location = prevLocation;
  #|   };
  #|   globalThis.localStorage = {
  #|     setItem: (k, v) => events.push(`storage:${k}=${v}`),
  #|   };
  #|   globalThis.location = {
  #|     reload: () => {
  #|       events.push("reload");
  #|       restore();
  #|       resolve(events.join("|"));
  #|     },
  #|   };
  #|   globalThis.fetch = async (url, init) => {
  #|     events.push(`fetch:${url}:${init && init.headers ? init.headers["X-Mission-Control-Token"] : ""}`);
  #|     return {
  #|       ok: status >= 200 && status < 300,
  #|       status,
  #|       json: async () => JSON.parse(bodyJson),
  #|     };
  #|   };
  #|   try {
  #|     redeem_token_js_for_probe(
  #|       token,
  #|       () => events.push("dispose"),
  #|       (msg) => {
  #|         events.push(`error:${msg}`);
  #|         restore();
  #|         resolve(events.join("|"));
  #|       },
  #|     );
  #|   } catch (err) {
  #|     restore();
  #|     resolve(`threw:${String(err)}`);
  #|   }
  #| })

///|
extern "js" fn install_redeem_probe_hook_js(
  invoke : (String, () -> Unit, (String) -> Unit) -> Unit,
) -> Unit =
  #| (invoke) => { globalThis.redeem_token_js_for_probe = invoke; }

///|
extern "js" fn run_navigate_boundary_probe_js(
  current_href : String,
  target_url : String,
  invoke : (String, () -> Unit) -> Unit,
) -> String =
  #| (currentHref, targetUrl, invoke) => {
  #|   const events = [];
  #|   const prevLocation = globalThis.location;
  #|   globalThis.location = {
  #|     href: currentHref,
  #|     assign: (u) => events.push(`assign:${u}`),
  #|   };
  #|   try {
  #|     invoke(targetUrl, () => events.push("dispose"));
  #|   } finally {
  #|     if (prevLocation === undefined) delete globalThis.location; else globalThis.location = prevLocation;
  #|   }
  #|   return events.join("|");
  #| }

///|
test "navigate_to_url_js disposes only on document navigation and preserves connection for fragment-only URLs" {
  let current = "http://127.0.0.1:4123/"
  let same_doc = run_navigate_boundary_probe_js(
    current, "http://127.0.0.1:4123/#projects/demo", navigate_to_url,
  )
  let token_nav = run_navigate_boundary_probe_js(
    current, "http://127.0.0.1:4123/?token=abcd1234", navigate_to_url,
  )
  let port_nav = run_navigate_boundary_probe_js(
    current, "http://127.0.0.1:4999/", navigate_to_url,
  )
  @expect.expect_all(s => {
    s
    .expect(is_document_navigation_js(current, "http://127.0.0.1:4123/#other"))
    .to_equal(false)
    s
    .expect(
      is_document_navigation_js(
        current, "http://127.0.0.1:4123/?token=12345678",
      ),
    )
    .to_equal(true)
    s
    .expect(is_document_navigation_js(current, "http://127.0.0.1:4999/"))
    .to_equal(true)
    s.expect(same_doc).to_equal("assign:http://127.0.0.1:4123/#projects/demo")
    s
    .expect(token_nav)
    .to_equal("dispose|assign:http://127.0.0.1:4123/?token=abcd1234")
    s.expect(port_nav).to_equal("dispose|assign:http://127.0.0.1:4999/")
  })
}

///|
async test "redeem_token_js invokes on_before_reload synchronously before reload on success and skips it on error, and a sign-out forgets the key only after the server ended the session" {
  install_redeem_probe_hook_js(redeem_token_js)
  let ok_trace = run_redeem_boundary_probe_js(
    "12345678", 200, "{\"key\":\"vk_new\"}",
  ).wait()
  let err_trace = run_redeem_boundary_probe_js(
    "00000000", 403, "{\"error\":\"Invalid code\"}",
  ).wait()
  @expect.expect_all(s => {
    s
    .expect(ok_trace)
    .to_equal(
      "fetch:/session/redeem:12345678|storage:mission-control-view-key=vk_new|dispose|reload",
    )
    s
    .expect(err_trace)
    .to_equal("fetch:/session/redeem:00000000|error:Invalid code")
  })
  check_sign_out_request()
}

///|
extern "js" fn run_sign_out_probe_js(
  status : Int32,
  key : String,
  invoke : (String, () -> Unit, (String) -> Unit) -> Unit,
) -> @js_async.Promise[String] =
  #| (status, key, invoke) => new Promise((resolve) => {
  #|   const events = [];
  #|   const previous = ["fetch", "localStorage", "location"].map((name) => [name, globalThis[name]]);
  #|   const finish = () => {
  #|     for (const [name, value] of previous) {
  #|       if (value === undefined) delete globalThis[name]; else globalThis[name] = value;
  #|     }
  #|     resolve(events.join("|"));
  #|   };
  #|   globalThis.localStorage = {
  #|     getItem: (name) => name === "mission-control-view-key" ? key : null,
  #|     removeItem: (name) => events.push(`remove:${name}`),
  #|   };
  #|   globalThis.location = { replace: (url) => { events.push(`replace:${url}`); finish(); } };
  #|   globalThis.fetch = async (url, init) => {
  #|     events.push(`${init.method}:${url}:${init.headers.Authorization}`);
  #|     if (status === 0) throw new TypeError("offline");
  #|     return { status };
  #|   };
  #|   invoke("browser", () => events.push("dispose"), (text) => { events.push(`error:${text}`); finish(); });
  #| })

///|
/// Run it after the other probe, because both replace the globals of the page.
async fn check_sign_out_request() -> Unit {
  let left = "POST:/session/end:Bearer vk|remove:mission-control-view-key|dispose|replace:"
  // With 403 nothing ended now, so the page does not say so.
  for item in [(204, "/?signed_out=browser"), (403, "/")] {
    let (status, page) = item
    assert_eq(
      run_sign_out_probe_js(status, "vk", end_session_js).wait(),
      left + page,
    )
  }
  for status in [0, 404, 500, 503] {
    let trace = run_sign_out_probe_js(status, "vk", end_session_js).wait()
    assert_true(
      trace.contains("You can still be signed in. Try again."),
      msg=trace,
    )
    for part in ["remove:", "dispose", "replace:"] {
      assert_false(trace.contains(part), msg=trace)
    }
  }
}

///|
extern "js" fn run_other_tab_probe_js(
  kind : String,
  name : String,
  value : String,
  stored : String,
  invoke : (String, () -> Unit) -> Unit,
) -> String =
  #| (kind, name, value, stored, invoke) => {
  #|   const events = [];
  #|   const handlers = {};
  #|   const previous = ["window", "localStorage", "location"].map((name) => [name, globalThis[name]]);
  #|   const text = (value) => value === "null" ? null : value;
  #|   globalThis.window = { addEventListener: (name, run) => { handlers[name] = run; } };
  #|   globalThis.localStorage = { getItem: () => text(stored) };
  #|   globalThis.location = { replace: (url) => events.push(`replace:${url}`) };
  #|   try {
  #|     invoke("desktop", () => events.push("dispose"));
  #|     handlers[kind]({ key: text(name), newValue: text(value), persisted: value === "kept" });
  #|   } finally {
  #|     for (const [name, value] of previous) {
  #|       if (value === undefined) delete globalThis[name]; else globalThis[name] = value;
  #|     }
  #|   }
  #|   return events.join("|");
  #| }

///|
test "a page leaves when another tab signed out, and not for another change" {
  let left = "dispose|replace:/?signed_out=desktop"
  let key = "mission-control-view-key"
  let cases = [
    ("storage", key, "null", "", left),
    // The user cleared the storage.
    ("storage", "null", "null", "", left),
    // A new link in another tab.
    ("storage", key, "vk_new", "", ""),
    ("storage", "mc-theme", "null", "", ""),
    ("pageshow", "", "kept", "null", left),
    ("pageshow", "", "kept", "vk", ""),
    ("pageshow", "", "new", "null", ""),
  ]
  for item in cases {
    let (kind, name, value, stored, expected) = item
    assert_eq(
      run_other_tab_probe_js(kind, name, value, stored, leave_after_sign_out),
      expected,
      msg="\{kind} \{name} \{value}",
    )
  }
}
