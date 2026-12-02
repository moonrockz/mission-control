///|
/// Lines of `name    description`, with the descriptions lined up and at
/// least four spaces between the columns.
fn table(rows : Array[(String, String)]) -> Array[String] {
  let width = rows.fold(init=7, (w, row) => {
    let n = row.0.length()
    if n > w {
      n
    } else {
      w
    }
  })
  rows.map(row => {
    let pad = " ".repeat(width + 4 - row.0.length())
    "  \{row.0}\{pad}\{row.1}"
  })
}

///|
/// The help text: the nouns and the single commands.
pub fn usage() -> String {
  let rows = @contracts.nouns
    .iter()
    .map(n => (n.path_text(), n.description()))
    .collect()
  for command in @contracts.commands {
    if command.noun() is None {
      rows.push((command.path_text(), command.description()))
    }
  }
  (["Usage: mission-control <command>", "", "Commands:"] + table(rows)).join(
    "\n",
  )
}

///|
/// The help text of one noun: its commands.
pub fn noun_usage(noun : @contracts.Noun) -> String {
  let path = noun.path_text()
  let rows = noun.commands().map(c => (c.path_text(), c.description()))
  ([
    "Usage: mission-control \{path} <command>",
    "",
    noun.description(),
    "",
    "Commands:",
  ] +
  table(rows)).join("\n")
}
