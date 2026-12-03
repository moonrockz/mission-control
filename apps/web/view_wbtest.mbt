///|
test "a long path keeps its last two names" {
  let rows = [
    ("/home/ada/code/alpha/research", "/home/ada/code", "/alpha/research"),
    ("C:\\Users\\ada\\beta\\research", "C:\\Users\\ada", "\\beta\\research"),
    ("\\\\server\\share\\docs\\plans", "\\\\server\\share", "\\docs\\plans"),
    // A short path is complete in one part.
    ("/code/research", "", "/code/research"),
    ("C:\\research", "", "C:\\research"),
    ("C:\\code\\research", "", "C:\\code\\research"),
    ("/", "", "/"),
    ("C:\\", "", "C:\\"),
    ("research", "", "research"),
    // On Linux a name can have a backslash.
    ("/home/ada/a\\b/research", "/home/ada", "/a\\b/research"),
  ]
  for row in rows {
    let (path, head, tail) = row
    assert_eq(PathParts::of_path(path), { head, tail, })
  }
}

///|
test "the status bar has a text for each state of the connection" {
  assert_eq(
    [Connecting, Connected, Reconnecting, Restarted, Stopped].map(
      connection_text,
    ),
    [
      "Connecting…", "Connected", "Reconnecting…", "Not connected", "Not connected",
    ],
  )
}

///|
test "the status bar names the kind of the view" {
  assert_eq([@app.Surface::Browser, Desktop].map(surface_text), [
    "Browser", "Desktop",
  ])
}

///|
test "a view that ended says how to open Mission Control again" {
  let text = fn(connection, surface) {
    EndText::of_view(connection, surface).map(text => {
      text.before + text.command + text.after
    })
  }
  assert_eq(
    text(Restarted, Browser),
    Some("Mission Control restarted. Run mission-control web to open it again."),
  )
  assert_eq(
    text(Restarted, Desktop),
    Some(
      "Mission Control restarted. Run mission-control desktop to open it again.",
    ),
  )
  let stopped = EndText::of_view(Stopped, Browser).unwrap()
  assert_eq(stopped.title, "Mission Control stopped.")
  assert_eq(
    stopped.before + stopped.command + stopped.after,
    "Run mission-control web to start it again.",
  )
  for connection in [Connecting, Connected, Reconnecting] {
    assert_eq(text(connection, Browser), None)
  }
}
