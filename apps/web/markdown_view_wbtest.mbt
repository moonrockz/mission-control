///|
test "parse_md_inlines parses code, bold, italic, and safe HTTP links only" {
  let tokens = parse_md_inlines(
    "Use `validateModel` with **strict** *types* and [spec](https://example.com/spec) not [bad](javascript:alert(1)).",
  )
  assert_true(tokens.iter().any(t => t is InlineCode("validateModel")))
  assert_true(tokens.iter().any(t => t is Strong("strict")))
  assert_true(tokens.iter().any(t => t is Em("types")))
  assert_true(
    tokens
    .iter()
    .any(t => t is Link(label="spec", href="https://example.com/spec")),
  )
  assert_false(tokens.iter().any(t => t is Link(label="bad", ..)))
}

///|
test "split_md_sections omits generic leading H1 and groups H2 sections cleanly" {
  let lines : ReadOnlyArray[String] = [
    "# Proposal", "", "## Why", "", "MEP `0.2.0-draft.1` needs a typed validator payload.",
    "", "## What Changes", "", "- Add `morphir.validator.validate`", "- Add `ValidateModelRequest`",
    "", "```json", "{\"ok\": true}", "```",
  ]
  let sections = split_md_sections(lines)
  assert_eq(sections.length(), 2)
  assert_eq(sections[0].title, "Why")
  assert_eq(sections[0].blocks.length(), 1)
  assert_eq(sections[1].title, "What Changes")
  assert_eq(sections[1].blocks.length(), 2)
  assert_true(sections[1].blocks[0] is BulletList(_))
  assert_true(sections[1].blocks[1] is CodeBlock(lang="json", ..))
}
