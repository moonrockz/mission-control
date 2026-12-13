///|
/// Selects the syntax-highlighting `CodeLanguage` for a workspace source file
/// based on its filename extension, defaulting to `Markdown`.
fn workspace_source_language(path : String) -> @ui.CodeLanguage {
  let lower = path.to_lower()
  if lower.has_suffix(".toml") {
    Toml
  } else if lower.has_suffix(".yaml") || lower.has_suffix(".yml") {
    Yaml
  } else if lower.has_suffix(".rego") {
    Rego
  } else if lower.has_suffix(".mbt") || lower.has_suffix(".mbtx") {
    MoonBit
  } else if lower.has_suffix(".ttl") {
    Turtle
  } else if lower.has_suffix(".jsonld") || lower.has_suffix(".json") {
    JsonLd
  } else if lower.has_suffix(".html") || lower.has_suffix(".htm") {
    Html
  } else if lower.has_suffix(".bpmn") {
    BpmnXml
  } else if lower.has_suffix(".xml") || lower.has_suffix(".svg") {
    Xml
  } else if lower.has_suffix(".mmd") || lower.has_suffix(".mermaid") {
    Mermaid
  } else if lower.has_suffix(".sh") || lower.has_suffix(".bash") {
    Shell
  } else {
    Markdown
  }
}

///|
fn workspace_source_canvas(
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
  req : @state.SourceRequest,
  reply : Result[String, String]?,
) -> @html.Html {
  let content = match reply {
    None => @html.p("Loading source…")
    Some(Err(reason)) => @html.p(reason)
    Some(Ok(source)) => {
      let doc = @text.document_text(source)
      let line_count = doc.lines().length()
      let missing = req.line is Some(n) && (n < 1 || n > line_count)
      let focused_line : Int32? = match req.line {
        Some(n) if n >= 1 && n <= line_count => Some(n - 1)
        _ => None
      }
      @html.fragment([
        if missing {
          @html.p("The reported line no longer exists.")
        } else {
          @html.nothing
        },
        @ui.source_view(
          doc,
          lang=workspace_source_language(req.path),
          label=req.path,
          copy_id="mc-workspace-source-copy",
          word_wrap=model.word_wrap,
          on_toggle_wrap=emit(WordWrapToggled),
          on_copy=(src, id) => emit(CopyCodeRequested(src, id)),
          fill=true,
          root_id=@state.source_view_root_id,
          focused_line?,
        ),
      ])
    }
  }
  @html.div(class="mc-workspace-source", [
    @html.div(class="mc-workspace-source-heading", [
      @html.strong(req.path),
      @html.span("Read only"),
      @html.button(
        type_="button",
        on_click=emit(CloseWorkspaceSource),
        "Close source",
      ),
    ]),
    content,
  ])
}
