///|
test "ParamSchema TaggedUnion emits StandardJsonSchema and validates constructor-wrapper JSON" {
  let target_schema = @app.param_union("Scorecard target.", [
    Unit(name="Workspace", description="Entire workspace."),
    Tagged(
      name="Document",
      description="Single workspace document.",
      payload=@app.param_object("Document target payload.", [
        @app.ParamField::required("path", @app.param_string("Document path.")),
      ]),
    ),
  ])
  let std_json = target_schema.to_json_schema(dialect=StandardJsonSchema)
  guard std_json is Object(obj) else { fail("expected object schema") }
  assert_true(obj.contains("oneOf"))
  assert_eq(
    @app.validate_tool_input(target_schema, Json::string("Workspace")),
    Ok(()),
  )
  assert_eq(
    @app.validate_tool_input(
      target_schema,
      Json::object({
        "Document": Json::object({ "path": Json::string("README.md") }),
      }),
    ),
    Ok(()),
  )
  assert_true(
    @app.validate_tool_input(target_schema, Json::string("Nope")) is Err(_),
  )
  assert_true(
    @app.validate_tool_input(
      target_schema,
      Json::object({
        "Document": Json::object({
          "path": Json::string("README.md"),
          "extra": Json::boolean(true),
        }),
      }),
    )
    is Err(_),
  )
}

///|
test "ParamSchema StrictStructuredOutput uses anyOf and requires nullable optionals" {
  let schema = @app.param_object("Example request.", [
    @app.ParamField::required("id", @app.param_string("Identifier.")),
    @app.ParamField::optional("note", @app.param_string("Optional note.")),
  ])
  let strict = schema.to_json_schema(dialect=StrictStructuredOutput)
  guard strict is Object(obj) else { fail("expected object") }
  assert_eq(obj.get("additionalProperties"), Some(Json::boolean(false)))
  assert_eq(
    obj.get("required"),
    Some(Json::array([Json::string("id"), Json::string("note")])),
  )
  guard obj.get("properties") is Some(Object(props)) else {
    fail("expected properties")
  }
  guard props.get("note") is Some(Object(note_obj)) else {
    fail("expected note property")
  }
  assert_eq(
    note_obj.get("type"),
    Some(Json::array([Json::string("string"), Json::string("null")])),
  )
}

///|
test "ParamSchema handles nullable optionals, omit-only optionals, and Int64String" {
  let schema = @app.param_object("Mixed optional fields.", [
    @app.ParamField::optional(
      "workspace_id",
      @app.param_string("Optional workspace."),
    ),
    @app.ParamField::optional(
      "after_sequence",
      @app.param_int64_string("Cursor."),
    ),
    @app.ParamField::optional_omit_only(
      "tags",
      @app.param_array("Tags.", @app.param_string("Tag.")),
    ),
  ])
  assert_eq(@app.validate_tool_input(schema, Json::object({})), Ok(()))
  assert_eq(
    @app.validate_tool_input(
      schema,
      Json::object({
        "workspace_id": Json::null(),
        "after_sequence": Json::string("42"),
      }),
    ),
    Ok(()),
  )
  assert_eq(
    @app.validate_tool_input(
      schema,
      Json::object({ "after_sequence": Json::number(42.0) }),
    ),
    Ok(()),
  )
  assert_true(
    @app.validate_tool_input(
      schema,
      Json::object({ "after_sequence": Json::string("not-a-number") }),
    )
    is Err(_),
  )
  assert_true(
    @app.validate_tool_input(schema, Json::object({ "tags": Json::null() }))
    is Err(_),
  )
}

///|
test "ParamSchema hosted projection strips bound WorkspaceContext" {
  let schema = @app.param_object("Read document request.", [
    @app.ParamField::required(
      "workspace",
      WorkspaceContext(field_name=Some("workspace"), description="Workspace."),
    ),
    @app.ParamField::required("path", @app.param_string("Relative path.")),
  ])
  let hosted_json = schema.to_json_schema(omit_bound_workspace=true)
  guard hosted_json is Object(obj) else { fail("expected object") }
  guard obj.get("properties") is Some(Object(props)) else {
    fail("expected properties")
  }
  assert_false(props.contains("workspace"))
  assert_true(props.contains("path"))
  assert_eq(
    @app.validate_tool_input(
      schema,
      Json::object({ "path": Json::string("README.md") }),
      omit_bound_workspace=true,
    ),
    Ok(()),
  )
  assert_true(
    @app.validate_tool_input(
      schema,
      Json::object({
        "workspace": Json::object({
          "project": Json::string("urn:mc:proj:demo-12345678"),
          "workspace": Json::string("urn:mc:ws:demo-main-12345678"),
        }),
        "path": Json::string("README.md"),
      }),
      omit_bound_workspace=true,
    )
    is Err(_),
  )
}

///|
test "ToolRequestAdapter wraps and unwraps bare scalars and validator checks depth" {
  let adapter = @app.ToolRequestAdapter::ScalarField(name="project")
  let wrapped = adapter.wrap(Json::string("urn:mc:proj:demo-12345678"))
  assert_eq(
    wrapped,
    Json::object({ "project": Json::string("urn:mc:proj:demo-12345678") }),
  )
  assert_eq(
    adapter.unwrap(wrapped),
    Ok(Json::string("urn:mc:proj:demo-12345678")),
  )
  assert_true(adapter.unwrap(Json::object({})) is Err(_))
  let deep = Json::array([Json::array([Json::array([Json::string("x")])])])
  let arr_schema = @app.param_array(
    "a",
    @app.param_array("b", @app.param_array("c", @app.param_string("d"))),
  )
  assert_true(@app.validate_tool_input(arr_schema, deep, max_depth=2) is Err(_))
  assert_eq(@app.validate_tool_input(arr_schema, deep, max_depth=4), Ok(()))
}

///|
test "emit_tool_typescript_decl renders deterministic declaration" {
  let decl = @app.emit_tool_typescript_decl(
    tool_id="read_document_text",
    description="Read UTF-8 text of one document.",
    input_schema=@app.param_object("Read document.", [
      @app.ParamField::required(
        "workspace",
        WorkspaceContext(field_name=Some("workspace"), description="Workspace."),
      ),
      @app.ParamField::required("path", @app.param_string("Relative path.")),
    ]),
    omit_bound_workspace=true,
  )
  inspect(
    decl,
    content=(
      #|/** Read UTF-8 text of one document. (tool: read_document_text) */
      #|export function readDocumentText(input: { path: string }): Promise<unknown>;
    ),
  )
}
