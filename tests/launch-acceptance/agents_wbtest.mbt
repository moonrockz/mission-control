///|
/// Extracts the `session_id` from the last `agent.turn.result` JSONL line.
fn extract_last_agent_session_id(stdout : String) -> String raise {
  for line in lines(stdout) {
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    let parsed = @json.parse(trimmed) catch { _ => continue }
    match parsed {
      { "record": String("agent.turn.result"), "session_id": String(sid), .. } =>
        return sid
      { "record": String("agent.event"), "session_id": String(sid), .. } =>
        return sid
      _ => ()
    }
  }
  fail("no agent session_id found in stdout:\n\{stdout}")
}

///|
async fn plant_agent_provider(
  place : Place,
  provider : String,
  dir_virtual : String,
  mode : String,
) -> Unit {
  let bin_dir = place.path(dir_virtual)
  @fs.mkdir(bin_dir, recursive=true, allow_exist=true)
  let helper_pid = bin_dir + separator + "helper.pid"
  if @async.platform is Windows {
    // Copy the compiled native `launch-program.exe` to `<provider>.exe`:
    // `moonbitlang/async/process` only spawns `.exe`/`.com` directly on Windows.
    let exe_path = bin_dir + separator + "\{provider}.exe"
    let bytes = @fs.read_file(place.programs.browser).binary()
    @fs.write_file(exe_path, bytes, create_mode=CreateOrTruncate)
    let existing = @env.get_env_var("PATH").unwrap_or("")
    place.variables["PATH"] = if existing.is_empty() {
      bin_dir
    } else {
      "\{bin_dir};\{existing}"
    }
    return
  }
  let script_path = bin_dir + separator + provider
  let help_block = "#!/bin/sh\n" +
    "if [ \"$1\" = \"--version\" ]; then\n" +
    "  echo \"claude 2.1.339-launch\"\n" +
    "  exit 0\n" +
    "fi\n" +
    "if [ \"$1\" = \"--help\" ]; then\n" +
    "  echo \"Usage: claude --restricted --strict-mcp-config --disable-slash-commands --tools --output-format --include-partial-messages\"\n" +
    "  exit 0\n" +
    "fi\n"
  let body = match mode {
    "completing" =>
      help_block +
      "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-launch-1\"}'\n" +
      "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Hello launch\"}}}'\n" +
      "echo '{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"Hello launch\",\"session_id\":\"ext-launch-1\",\"usage\":{\"input_tokens\":8,\"output_tokens\":4},\"total_cost_usd\":0.001}'\n" +
      "exit 0\n"
    "grace-usage" =>
      help_block +
      "trap 'echo \"{\\\"type\\\":\\\"result\\\",\\\"subtype\\\":\\\"error\\\",\\\"usage\\\":{\\\"input_tokens\\\":11,\\\"output_tokens\\\":4}}\"; exit 143' TERM\n" +
      "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-grace-1\"}'\n" +
      "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Waiting...\"}}}'\n" +
      "i=0\n" +
      "while [ $i -lt 300 ]; do\n" +
      "  sleep 0.05\n" +
      "  i=$((i + 1))\n" +
      "done\n" +
      "exit 0\n"
    "ignore-with-helper" =>
      help_block +
      "trap '' TERM INT\n" +
      "sleep 30 &\n" +
      "echo $! > '\{helper_pid}'\n" +
      "echo '{\"type\":\"system\",\"subtype\":\"init\",\"session_id\":\"ext-ign-1\"}'\n" +
      "echo '{\"type\":\"stream_event\",\"event\":{\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Ignoring...\"}}}'\n" +
      "while true; do\n" +
      "  sleep 1\n" +
      "done\n"
    _ => fail("unknown planted provider mode '\{mode}'")
  }
  @fs.write_file(
    script_path,
    @utf8.encode(body),
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
  let existing = @env.get_env_var("PATH").unwrap_or("/usr/bin:/bin")
  place.variables["PATH"] = "\{bin_dir}:\{existing}"
}

///|
async fn start_and_cancel_agent_turn(
  place : Place,
  prompt : String,
  ws_virtual : String,
) -> Unit {
  let line = "mission-control agent start --provider claude --workspace \{ws_virtual} --format jsonl \"\{prompt}\""
  let (program, args) = place.command(line)
  place.transcript.push("$ \{line} (background)")
  let (stdout_read, stdout_write) = @process.read_from_process()
  let (stderr_read, stderr_write) = @process.read_from_process()
  let input = @process.redirect_from_file(
    if @async.platform is Windows {
      "NUL"
    } else {
      "/dev/null"
    },
  )
  let out_buf = StringBuilder()
  let err_buf = StringBuilder()
  let first_sid : Ref[String?] = Ref(None)
  @async.with_task_group(tg => {
    let proc = @process.spawn(
      tg,
      program,
      args,
      extra_env=place.variables,
      stdin=input,
      stdout=stdout_write,
      stderr=stderr_write,
      cwd=place.path("/"),
      no_console_window=true,
    )
    let out_task = tg.spawn(no_wait=true, () => {
      defer stdout_read.close()
      for ;; {
        match stdout_read.read_until("\n") {
          Some(l) => {
            out_buf.write_string(l)
            out_buf.write_string("\n")
            if first_sid.val is None {
              let parsed = @json.parse(l.trim().to_owned()) catch {
                _ => Json::null()
              }
              match parsed {
                {
                  "record": String("agent.event"),
                  "session_id": String(sid),
                  ..
                } => first_sid.val = Some(sid)
                _ => ()
              }
            }
          }
          None => break
        }
      }
    })
    let err_task = tg.spawn(no_wait=true, () => {
      defer stderr_read.close()
      for ;; {
        match stderr_read.read_some() {
          Some(bytes) => err_buf.write_string(@utf8.decode_lossy(bytes))
          None => break
        }
      }
    })
    // Wait until the first live agent.event arrives (before child exits!).
    let deadline = @async.now() + 15_000L
    while first_sid.val is None {
      guard @async.now() < deadline else {
        fail(
          "timed out waiting for first agent.event; stdout=\{out_buf.to_string()} stderr=\{err_buf.to_string()}",
        )
      }
      @async.sleep(30)
    }
    let sid = first_sid.val.unwrap()
    // Give the planted child a tiny moment to finish spawning any helper process.
    @async.sleep(150)
    let cancel_run = place.run(
      "mission-control agent cancel \{sid} --format jsonl",
    )
    assert_eq(cancel_run.exit, 0)
    // Wait for `agent start` to exit after graceful/hard cancellation teardown.
    let exit_code = @async.with_timeout(
      15_000,
      () => proc.wait(),
      error=Failure("cancelled agent start did not exit within 15s"),
    )
    ignore(
      @async.with_timeout_opt(250, () => out_task.wait()) catch {
        _ => None
      },
    )
    ignore(
      @async.with_timeout_opt(250, () => err_task.wait()) catch {
        _ => None
      },
    )
    out_task.cancel()
    err_task.cancel()
    place.agent_turn_result = Some(
      (exit_code, out_buf.to_string(), err_buf.to_string()),
    )
  })
}

///|
/// Steps for planted CLI agent providers and cancellation lifecycle.
fn agent_steps(world : LaunchWorld, setup : @moonspec.Setup) -> Unit {
  setup.given3("a planted {string} provider in {string} with mode {string}", (
    provider : String,
    dir : String,
    mode : String,
  ) => world.step(place => plant_agent_provider(place, provider, dir, mode)))
  setup.when1(
    "a user sends follow-up turn {string} to the last agent session",
    (prompt : String) => {
      world.step(place => {
        guard place.runs.last() is Some(prev) else { fail("no prior run") }
        let sid = extract_last_agent_session_id(prev.stdout)
        ignore(
          place.run(
            "mission-control agent send \{sid} --format jsonl \"\{prompt}\"",
          ),
        )
      })
    },
  )
  setup.when2(
    "a user starts agent turn {string} in {string} and cancels it after the first event",
    (prompt : String, ws : String) => {
      world.step(place => start_and_cancel_agent_turn(place, prompt, ws))
    },
  )
  setup.then1("the started agent turn exited with {int}", (want : Int32) => {
    world.step(place => {
      guard place.agent_turn_result is Some((code, out, err)) else {
        fail("no started agent turn result recorded")
      }
      @expect.expect(code, label="stdout=\{out} stderr=\{err}").to_equal(want)
    })
  })
  setup.then1("the started agent turn output has {string}", (needle : String) => {
    world.step(place => {
      guard place.agent_turn_result is Some((_, out, err)) else {
        fail("no started agent turn result recorded")
      }
      @expect.expect(
        out.contains(needle),
        label="expected \{needle} in stdout=\{out} stderr=\{err}",
      ).to_equal(true)
    })
  })
  setup.then1("the planted helper process in {string} has exited", (
    pid_virtual : String,
  ) => {
    world.step(place => {
      let pid_path = place.path(pid_virtual)
      let pid_text = @fs.read_file(pid_path).text().trim().to_owned()
      let (code, _, _) = @process.collect_output(
        "/bin/kill",
        ["-0", pid_text],
        inherit_env=false,
      )
      @expect.expect(code != 0, label="helper pid \{pid_text} still alive").to_equal(
        true,
      )
    })
  })
}
