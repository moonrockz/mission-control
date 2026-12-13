///|
test "workspace_source_language selects syntax highlighting from file extension" {
  assert_eq(workspace_source_language("mission-control.toml"), @ui.Toml)
  assert_eq(workspace_source_language("rules/house.yaml"), @ui.Yaml)
  assert_eq(workspace_source_language("rules/house.yml"), @ui.Yaml)
  assert_eq(workspace_source_language("policies/check.rego"), @ui.Rego)
  assert_eq(workspace_source_language("pkgs/okf/rules.mbt"), @ui.MoonBit)
  assert_eq(workspace_source_language("scripts/lint.mbtx"), @ui.MoonBit)
  assert_eq(
    workspace_source_language(".mission-control/dictionary/local.ttl"),
    @ui.Turtle,
  )
  assert_eq(workspace_source_language("config/schema.json"), @ui.JsonLd)
  assert_eq(workspace_source_language("AGENTS.md"), @ui.Markdown)
  assert_eq(workspace_source_language("README"), @ui.Markdown)
}
