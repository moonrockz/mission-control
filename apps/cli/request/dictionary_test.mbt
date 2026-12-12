///|
fn dictionary_file(text : String) -> @core.DictionaryFilePath {
  @core.DictionaryFilePath(text) catch {
    _ => abort("\{text} is the path of a dictionary file")
  }
}

///|
fn txt(text : String) -> @core.DictionaryText {
  @core.DictionaryText(text) catch {
    _ => abort("'\{text}' is not blank")
  }
}

///|
fn target(text : String) -> @request.TargetPath {
  @request.TargetPath(text) catch {
    _ => abort("\{text} is a target")
  }
}

///|
test "dictionary show takes a term, --intrinsic, --root and --format" {
  assert_eq(
    @request.Request::parse(Dictionary(Show), []),
    DictionaryShow({
      term: None,
      intrinsic: false,
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(
    @request.Request::parse(Dictionary(Show), [
      "Workflow State", "--intrinsic", "--root", "/code/app", "--format=jsonl",
    ]),
    DictionaryShow({
      term: Some(txt("Workflow State")),
      intrinsic: true,
      scope: { root: Some(target("/code/app")), format: Jsonl, },
    }),
  )
  assert_eq(
    refusal(Dictionary(Show), ["Stage", "Gate"]),
    Some(UnexpectedArgument("Gate")),
  )
  assert_eq(
    refusal(Dictionary(Show), ["--check"]),
    Some(UnknownOption("--check")),
  )
  assert_eq(
    refusal(Dictionary(Show), ["--intrinsic=yes"]),
    Some(UnexpectedArgument("--intrinsic=yes")),
  )
}

///|
test "dictionary add reads the label, the definition and each --alt" {
  assert_eq(
    @request.Request::parse(Dictionary(Add), [
      "Stage", "--definition", "A place where a work item is.", "--alt", "workflow state",
      "--alt=workflow node",
    ]),
    DictionaryAdd({
      label: txt("Stage"),
      definition: txt("A place where a work item is."),
      alt_labels: [txt("workflow state"), txt("workflow node")],
      file: @core.DictionaryFilePath::local_file(),
      iri: None,
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(
    @request.Request::parse(Dictionary(Add), [
      " Runbook ", "--definition", "The steps of an operation.", "--file", "kinds/operations.ttl",
      "--iri", "https://example.org/ns#runbook", "--root", "app",
    ]),
    DictionaryAdd({
      label: txt("Runbook"),
      definition: txt("The steps of an operation."),
      alt_labels: [],
      file: dictionary_file("kinds/operations.ttl"),
      iri: Some(txt("https://example.org/ns#runbook")),
      scope: { root: Some(target("app")), format: Text, },
    }),
  )
}

///|
test "dictionary add refuses a blank label, a blank definition and a blank --alt" {
  let blank = "the text must not be blank"
  assert_eq(
    refusal(Dictionary(Add), [" ", "--definition", "A place."]),
    Some(InvalidValue("LABEL", " ", blank)),
  )
  assert_eq(
    refusal(Dictionary(Add), ["Stage", "--definition", " "]),
    Some(InvalidValue("--definition", " ", blank)),
  )
  assert_eq(
    refusal(Dictionary(Add), [
      "Stage", "--definition", "A place.", "--alt", "  ",
    ]),
    Some(InvalidValue("--alt", "  ", blank)),
  )
  assert_eq(
    refusal(Dictionary(Add), ["--definition", "A place."]),
    Some(MissingArgument("LABEL")),
  )
  assert_eq(
    refusal(Dictionary(Add), ["Stage"]),
    Some(MissingArgument("--definition TEXT")),
  )
  assert_eq(
    refusal(Dictionary(Add), ["Stage", "--definition"]),
    Some(MissingValue("--definition")),
  )
}

///|
test "dictionary add and format refuse a path that is not a Turtle file of the folder" {
  for
    case in [
      ("../../notes.ttl", "'..'"),
      ("terms.rdf", "must end in .ttl"),
      ("/etc/terms.ttl", "is absolute"),
      ("C:\\terms.ttl", "'\\' or a ':'"),
      ("kinds/./x.ttl", "'.'"),
    ] {
    let (path, part) = case
    guard refusal(Dictionary(Add), [
        "Stage", "--definition", "A place.", "--file", path,
      ])
      is Some(InvalidValue("--file", value, rule)) else {
      fail("add accepts --file \{path}")
    }
    assert_eq(value, path)
    assert_true(rule.contains(path), msg="the rule names \{path}: \{rule}")
    assert_true(rule.contains(part), msg="the rule of \{path}: \{rule}")
    guard refusal(Dictionary(Format), [path])
      is Some(InvalidValue("FILE", value, _)) else {
      fail("format accepts \{path}")
    }
    assert_eq(value, path)
  }
}

///|
test "dictionary alias needs a term and a label" {
  assert_eq(
    @request.Request::parse(Dictionary(Alias), [
      "Stage", "workflow node", "--format", "jsonl",
    ]),
    DictionaryAlias({
      term: txt("Stage"),
      label: txt("workflow node"),
      scope: { root: None, format: Jsonl, },
    }),
  )
  assert_eq(refusal(Dictionary(Alias), []), Some(MissingArgument("TERM")))
  assert_eq(
    refusal(Dictionary(Alias), ["Stage"]),
    Some(MissingArgument("LABEL")),
  )
  assert_eq(
    refusal(Dictionary(Alias), ["Stage", "a", "b"]),
    Some(UnexpectedArgument("b")),
  )
  assert_eq(
    refusal(Dictionary(Alias), ["Stage", ""]),
    Some(InvalidValue("LABEL", "", "the text must not be blank")),
  )
}

///|
test "dictionary deprecate takes a term and one replacement" {
  assert_eq(
    @request.Request::parse(Dictionary(Deprecate), ["Spec Delta"]),
    DictionaryDeprecate({
      term: txt("Spec Delta"),
      replaced_by: None,
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(
    @request.Request::parse(Dictionary(Deprecate), [
      "Spec Delta", "--replaced-by", "Requirements specification",
    ]),
    DictionaryDeprecate({
      term: txt("Spec Delta"),
      replaced_by: Some(txt("Requirements specification")),
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(refusal(Dictionary(Deprecate), []), Some(MissingArgument("TERM")))
  assert_eq(
    refusal(Dictionary(Deprecate), ["Spec Delta", "--replaced-by"]),
    Some(MissingValue("--replaced-by")),
  )
}

///|
test "dictionary audit needs one or more paths" {
  assert_eq(
    @request.Request::parse(Dictionary(Audit), [
      "docs", "README.md", "--root", "/code/app",
    ]),
    DictionaryAudit({
      paths: ["docs", "README.md"],
      scope: { root: Some(target("/code/app")), format: Text, },
    }),
  )
  assert_eq(refusal(Dictionary(Audit), []), Some(MissingArgument("PATH")))
  assert_eq(
    refusal(Dictionary(Audit), ["--format", "jsonl"]),
    Some(MissingArgument("PATH")),
  )
}

///|
test "dictionary format takes files and --check" {
  assert_eq(
    @request.Request::parse(Dictionary(Format), []),
    DictionaryFormat({
      files: [],
      check: false,
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(
    @request.Request::parse(Dictionary(Format), [
      "--check", "delivery-model.ttl", "frameworks/openspec.ttl",
    ]),
    DictionaryFormat({
      files: [
        dictionary_file("delivery-model.ttl"),
        dictionary_file("frameworks/openspec.ttl"),
      ],
      check: true,
      scope: { root: None, format: Text, },
    }),
  )
}

///|
test "each dictionary command has --help and the format of its request" {
  for
    command in [
      @contracts.DictionaryCommand::Show,
      Add,
      Alias,
      Deprecate,
      Audit,
      Format,
    ] {
    assert_eq(
      @request.Request::parse(Dictionary(command), ["--help"]),
      CommandHelp(Dictionary(command)),
    )
  }
  assert_eq(
    @request.Request::parse(Dictionary(Audit), ["docs", "--format", "jsonl"]).format(),
    Jsonl,
  )
  assert_eq(
    refusal(Dictionary(Show), ["--format", "xml"])
    is Some(InvalidValue(_, _, _)),
    true,
  )
}

///|
test "each text of a dictionary command is refused when it is blank, and has no space at its ends" {
  let blank = "the text must not be blank"
  let cases : Array[(@contracts.Command, Array[String], String)] = [
    (Dictionary(Show), [" "], "TERM"),
    (Dictionary(Add), ["\t", "--definition", "A place."], "LABEL"),
    (Dictionary(Add), ["Stage", "--definition", ""], "--definition"),
    (
      Dictionary(Add),
      ["Stage", "--definition", "A place.", "--alt", " "],
      "--alt",
    ),
    (
      Dictionary(Add),
      ["Stage", "--definition", "A place.", "--iri", " "],
      "--iri",
    ),
    (Dictionary(Alias), [" ", "workflow node"], "TERM"),
    (Dictionary(Alias), ["Stage", " "], "LABEL"),
    (Dictionary(Deprecate), [" "], "TERM"),
    (Dictionary(Deprecate), ["Stage", "--replaced-by", " "], "--replaced-by"),
    (Dictionary(Audit), ["docs", " "], "PATH"),
  ]
  for entry in cases {
    let (command, args, name) = entry
    guard refusal(command, args) is Some(InvalidValue(found, _, rule)) else {
      fail("\{name} is accepted when it is blank: \{args.join(" | ")}")
    }
    assert_eq(found, name)
    assert_eq(rule, blank)
  }
  // The space at the ends of a text is not a part of the text.
  assert_eq(
    @request.Request::parse(Dictionary(Alias), [" Stage ", "  workflow node\t"]),
    DictionaryAlias({
      term: txt("Stage"),
      label: txt("workflow node"),
      scope: { root: None, format: Text, },
    }),
  )
  assert_eq(
    @request.Request::parse(Dictionary(Deprecate), [
      "Stage ", "--replaced-by", " Gate ",
    ]),
    DictionaryDeprecate({
      term: txt("Stage"),
      replaced_by: Some(txt("Gate")),
      scope: { root: None, format: Text, },
    }),
  )
}
