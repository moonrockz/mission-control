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
async test "redeem_token_js invokes on_before_reload synchronously before reload on success and skips it on error" {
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
}
