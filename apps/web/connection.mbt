// The connection of the UI to the server: Proton's client over a SignalR hub, and
// the loop that connects again. No other file of the UI names SignalR (design CON-1).

///|
/// What the UI knows about its connection to the server.
#derive(Eq, Debug)
pub(all) enum ConnectionState {
  /// The first try is not complete.
  Connecting
  /// Calls and events work. The UI reads its data again after each change to this
  /// state, because the server does not repeat events.
  Connected
  /// The connection ended, or a try failed. The loop tries again.
  Reconnecting
  /// The server started again and does not know the session. The loop ended.
  Restarted
  /// A user stopped Mission Control. The loop ended.
  Stopped
}

///|
pub extend ConnectionState with Eq::{equal, not_equal}

///|
pub extend ConnectionState with @debug.Debug::{to_repr}

///|
/// What the server says about the session of the view.
#derive(Eq, Debug)
pub(all) enum SessionCheck {
  /// The server knows the session.
  Valid
  /// The server refuses the session, because it started again.
  Invalid
  /// The server gave no answer, so nothing is known about the session.
  NoAnswer
}

///|
pub extend SessionCheck with Eq::{equal, not_equal}

///|
pub extend SessionCheck with @debug.Debug::{to_repr}

///|
/// The meaning of the HTTP status of `GET /session`. Another status does not come
/// from Mission Control, so it is no answer.
fn SessionCheck::of_status(status : Int32) -> SessionCheck {
  match status {
    204 => Valid
    403 => Invalid
    _ => NoAnswer
  }
}

///|
/// The time that the server has to answer a session check, in milliseconds.
let session_check_limit : Int32 = 5000

///|
/// Asks the server for the session of this view. `url` is the complete URL of
/// `/session`, for example `http://127.0.0.1:3090/session`. The browser adds the
/// cookie. A failed request, also because of a wrong URL, is `NoAnswer`.
pub async fn check_session(url : String) -> SessionCheck {
  let status = @async.with_timeout_opt(session_check_limit, () => {
    let (response, _) = @http.get(url)
    response.code
  }) catch {
    _ => None
  }
  match status {
    Some(status) => SessionCheck::of_status(status)
    None => NoAnswer
  }
}

///|
/// The time before a try, in milliseconds. `attempt` is the number of tries that
/// failed since the last connection: the UI tries at once, after 1, 2 and 5
/// seconds, and then each 5 seconds.
pub fn retry_delay(attempt : Int32) -> Int32 {
  match attempt {
    0 => 0
    1 => 1000
    2 => 2000
    _ => 5000
  }
}

///|
/// What happens to a connection.
priv enum ConnectionEvent {
  /// A try made a connection.
  Opened
  /// An open connection ended.
  Lost
  /// A try made no connection, and this is what the server then said about the
  /// session.
  TryFailed(SessionCheck)
  /// The UI knows that a user stopped Mission Control.
  Ended
}

///|
/// The state of the loop.
priv struct Progress {
  state : ConnectionState
  /// The number of tries that failed since the last connection.
  failed_tries : Int32
}

///|
/// The loop ends in these states, and they do not change.
fn Progress::is_final(self : Progress) -> Bool {
  self.state is (Restarted | Stopped)
}

///|
/// The state after an event.
fn next(progress : Progress, event : ConnectionEvent) -> Progress {
  guard !progress.is_final() else { progress }
  match event {
    Opened => { state: Connected, failed_tries: 0, }
    Lost => { ..progress, state: Reconnecting, }
    TryFailed(Valid | NoAnswer) =>
      { state: Reconnecting, failed_tries: progress.failed_tries + 1, }
    TryFailed(Invalid) => { ..progress, state: Restarted, }
    Ended => { ..progress, state: Stopped, }
  }
}

///|
/// One open connection. A test gives one in memory. Requests, replies and event
/// payloads are JSON text, as in Proton's client.
priv struct Line {
  /// Calls a method of the hub, and gives its reply.
  call : async (@signalr.MethodName, String) -> String
  /// Sets the one handler of an event. Each event gives its payload.
  listen : (@signalr.MethodName, (String) -> Unit) -> Unit
  /// Returns when the connection ends.
  lost : async () -> Unit
}

///|
/// The open connection, and the group of the calls that use it.
priv struct OpenLine {
  line : Line
  calls : @async.TaskGroup
}

///|
/// One subscription of the UI.
priv struct Listener {
  receive : (String) -> Unit
}

///|
/// The connection of the UI. One value lives as long as the page.
pub struct Connection {
  /// Calls the server and gets its events. A call with no open connection fails at
  /// once with `TransportFailure`. A subscription continues on each new connection.
  client : @proton_client.Client
  /// Connects, and connects again after a loss, until the state is `Restarted` or
  /// `Stopped`. It gives the first state and then each change. Call it one time, in
  /// a task of the async runtime. It raises an error only for a wrong hub URL.
  run : async ((ConnectionState) -> Unit) -> Unit
  /// Tells the loop that a user stopped Mission Control. The state is `Stopped` when
  /// the function returns, and a call that waits then fails.
  stopped : () -> Unit
}

///|
/// The connection to the hub at `url`, for example `http://127.0.0.1:3090/hub`.
/// `session` asks the server for the session after each failed try; see
/// `check_session`.
pub fn Connection::to_hub(
  url : String,
  session : async () -> SessionCheck,
) -> Connection {
  let hub = @client.HubUrl::parse(url) catch {
    error => {
      let fail : async () -> Unit = () => raise error
      return { ..Connection::over(_ => fail(), session), run: _ => fail(), }
    }
  }
  Connection::over(body => open_hub(hub, body), session)
}

///|
/// The connection over `open`, which connects, runs a function with the open
/// connection, and raises an error when it cannot connect.
fn Connection::over(
  open : async (async (Line) -> Unit) -> Unit,
  session : async () -> SessionCheck,
  sleep~ : async (Int32) -> Unit = delay => @async.sleep(delay),
) -> Connection {
  let progress : Ref[Progress] = Ref({ state: Connecting, failed_tries: 0, })
  let report : Ref[(ConnectionState) -> Unit] = Ref(_ => ())
  let current : Ref[OpenLine?] = Ref(None)
  let end = @async.Cond()
  // A hub connection keeps one handler for each event and forgets it at its end, so
  // the listeners live here.
  let listeners : Map[@signalr.MethodName, Array[Listener]] = Map([])
  let step = (event : ConnectionEvent) => {
    let before = progress.val.state
    progress.val = next(progress.val, event)
    if progress.val.state != before {
      (report.val)(progress.val.state)
    }
  }
  let listen = (line : Line, name : @signalr.MethodName) => {
    (line.listen)(name, payload => {
      for listener in listeners.get(name).unwrap_or([]) {
        (listener.receive)(payload)
      }
    })
  }
  let use_line : async (Line) -> Unit = line => {
    // The hub drops an event that has no handler, so this comes before each wait.
    for name in listeners.keys() {
      listen(line, name)
    }
    @async.with_task_group(calls => {
      guard !progress.val.is_final() else {  }
      current.val = Some({ line, calls, })
      defer {
        current.val = None
      }
      step(Opened)
      (line.lost)()
      current.val = None
      // The hub client closes the old connection after this, which takes time.
      step(Lost)
      calls.return_immediately()
    })
  }
  let connect : async () -> Unit = () => {
    while !progress.val.is_final() {
      sleep(retry_delay(progress.val.failed_tries))
      let opened = Ref(false)
      open(line => {
        opened.val = true
        use_line(line)
      }) catch {
        _ => ()
      }
      if opened.val {
        // For a connection that ended with an error. Else the state is the same.
        step(Lost)
      } else {
        step(TryFailed(session() catch { _ => NoAnswer }))
      }
    }
    end.signal()
  }
  {
    client: @proton_client.Client(
      invoke=(route, request, success, failure) => {
        guard current.val is Some({ line, calls, }) else {
          failure(
            TransportFailure(message="Mission Control has no connection now"),
          )
          return () => ()
        }
        let task = calls.spawn(no_wait=true, allow_failure=true, () => {
          let reply : Ref[Result[String, @proton_client.ClientFailure]] = Ref(
            Err(
              TransportFailure(
                message="the connection to Mission Control ended before the reply",
              ),
            ),
          )
          // The end of the connection cancels this task, and the caller still gets
          // the failure.
          defer (match reply.val {
            Ok(text) => success(text)
            Err(error) => failure(error)
          })
          reply.val = Ok((line.call)(method_name(route), request)) catch {
            error => Err(call_failure(error))
          }
        })
        run_tasks()
        () => task.cancel()
      },
      subscribe=(route, receive) => {
        let name = method_name(route)
        let listener = { receive, }
        match listeners.get(name) {
          Some(others) => listeners[name] = [..others, listener]
          None => {
            listeners[name] = [listener]
            if current.val is Some({ line, .. }) {
              listen(line, name)
            }
          }
        }
        () => {
          listeners[name] = listeners
            .get(name)
            .unwrap_or([])
            .filter(other => !physical_equal(other, listener))
        }
      },
    ),
    run: on_state => {
      report.val = on_state
      on_state(progress.val.state)
      @async.with_task_group(group => {
        group.spawn_bg(no_wait=true, connect)
        while !progress.val.is_final() {
          end.wait()
        }
        group.return_immediately()
      })
    },
    stopped: () => {
      step(Ended)
      end.signal()
      run_tasks()
    },
  }
}

///|
/// Starts the tasks that are ready. An event of the page, such as a click, is not a
/// task of the async runtime. A task that it makes ready waits for the next timer or
/// message of the runtime, if nothing starts it.
fn run_tasks() -> Unit {
  ignore(@js_async.Promise::from_async(() => ()))
}

///|
/// The hub method or event of a Proton route, such as `app:list_projects`.
fn method_name(
  route : String,
) -> @signalr.MethodName raise @proton_client.ClientFailure {
  @signalr.MethodName::parse(route) catch {
    error => raise InvalidContract(message=error.message())
  }
}

///|
/// The failure that the UI gets for an error of a call. The server refuses a call
/// with a `HubError`, whose text is for the user.
fn call_failure(error : Error) -> @proton_client.ClientFailure {
  match error {
    @signalr.HubError(text) =>
      RemoteFailure(code="refused", message=text, detail=None)
    @proton_client.ClientFailure::InvalidContract(message~) =>
      InvalidContract(message~)
    error => TransportFailure(message=error.to_string())
  }
}

///|
/// Connects to the hub, and runs `body` with the open connection. The argument and
/// the reply of each method, and the payload of each event, are one JSON value.
async fn open_hub(hub : @client.HubUrl, body : async (Line) -> Unit) -> Unit {
  let closed = Ref(false)
  let close = @async.Cond()
  let options = @client.ClientOptions::new(on_close=_ => {
    closed.val = true
    close.broadcast()
  })
  @client.connect(hub, options~, connection => {
    body({
      call: (name, request) => {
        let hub_method = @signalr.HubMethod::call(
          name,
          @signalr.args1(@signalr.hub_value()),
          @signalr.hub_value(),
        )
        connection
        .invoke(hub_method, @signalr.HubValue::parse_json(request))
        .to_json_text()
      },
      listen: (name, handler) => {
        let event = @signalr.ClientMethod::new(
          name,
          @signalr.args1(@signalr.hub_value()),
        )
        connection.on(event, payload => handler(payload.to_json_text()))
      },
      lost: () => {
        while !closed.val {
          close.wait()
        }
      },
    })
  })
}

///|
// This test is here, because only this file names SignalR.
test "the failure that the UI gets for an error of a call" {
  assert_eq(
    call_failure(@signalr.HubError("The folder /code/reserch does not exist.")),
    RemoteFailure(
      code="refused",
      message="The folder /code/reserch does not exist.",
      detail=None,
    ),
  )
  let other = try {
    ignore(@signalr.HubValue::parse_json("{"))
    None
  } catch {
    error => Some(call_failure(error))
  }
  assert_true(other is Some(TransportFailure(_)))
}
