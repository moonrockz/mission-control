///|
/// The JSONL lines of each `console` block of a Markdown text that runs the
/// command: the lines that start with `{"v":` after the line `$ <command>`.
fn console_lines(text : String, command : String) -> Array[String] {
  let out = []
  let mut in_console = false
  let mut in_command = false
  for raw in text.split("\n") {
    let line = raw.trim(chars="\r").to_owned()
    if line.has_prefix("```") {
      in_console = line == "```console"
      in_command = false
    } else if in_console && line.has_prefix("$ ") {
      in_command = line == "$ \{command}"
    } else if in_command && line.has_prefix("{\"v\":") {
      out.push(line)
    }
  }
  out
}

///|
/// The example lines of `run list` and `product list` in the project commands guide are
/// lines that the command writes: each reads back and writes the same text,
/// byte for byte (tasks 5.1, 6.6 and 8.4).
test "the JSONL examples of the project commands guide read back as the same text" {
  let path = "../docs/guides/project-commands.md"
  let text = @fs.read_file_to_string(path) catch {
    _ => abort("cannot read \{path}")
  }
  // Each line that does not read back as the same text, with the reason.
  let wrong : Array[String] = []
  for
    command in [
      "mission-control run list --format jsonl", "mission-control product list --format jsonl",
    ] {
    let lines = console_lines(text, command)
    if lines.is_empty() {
      wrong.push("no JSONL line after `$ \{command}`")
    }
    for line in lines {
      let back = @output.Line::parse(line).to_text() catch {
        e => "refused: \{@debug.to_string(e)}"
      }
      if back != line {
        wrong.push("\{line}\ngives\n\{back}")
      }
    }
  }
  assert_eq(wrong, [])
}
