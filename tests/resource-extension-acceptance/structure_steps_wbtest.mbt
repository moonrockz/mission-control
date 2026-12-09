// The steps of the scenarios of the structure provider of an extension.

///|
/// A test double of the call port of a guest. The reply of a call can depend
/// on the number of the earlier calls, and the port keeps the bytes of each
/// request.
priv struct GuestPort {
  reply : (Int32) -> Result[Bytes, @extension.ExtensionCallError]
  requests : Array[Bytes]
}

///|
impl @extension.ExtensionPort for GuestPort with fn call(self, _export, request) {
  let earlier = self.requests.length()
  self.requests.push(request.to_owned())
  match (self.reply)(earlier) {
    Ok(reply) => reply
    Err(error) => raise error
  }
}

///|
impl @extension.ExtensionPort for GuestPort with fn stop_reason(_self) {
  None
}

///|
/// What a caller got from one question to a provider.
priv enum ProviderAnswer {
  GaveOutline(@view.Outline)
  /// The typed error of a provider that cannot read a text.
  CannotRead(media_type~ : String, message~ : String)
  /// The error of a provider of the product that made an outline that is not
  /// valid. The provider of an extension never returns it.
  BrokenProvider
}

///|
/// The state of one scenario.
priv struct StructureWorld {
  /// The name of each scenario that the runner started, for the whole run.
  ran : Array[String]
  /// The set of extensions, and the questions that its source got for each
  /// name.
  mut set : @extension.ExtensionSet
  questions : Map[String, Int32]
  /// The call port of the guest of the scenario.
  mut port : GuestPort?
  mut provider : &@view.StructureProvider?
  answers : Array[ProviderAnswer]
  /// The structure declarations, the plan and the registry of the scenario.
  declarations : Array[@extension.StructureDeclaration]
  mut plan : @extension.StructurePlan?
  mut registry : @view.ProviderRegistry?
  /// The answers of the plan for a path.
  mut path_extension : String?
  mut path_problem : @extension.StructureProblem?
}

///|
fn StructureWorld::StructureWorld(ran : Array[String]) -> StructureWorld {
  let questions : Map[String, Int32] = Map([])
  {
    ran,
    // The set of a scenario without a guest has no extension, and it counts
    // its questions.
    set: counted_set(questions, _ => None),
    questions,
    port: None,
    provider: None,
    answers: [],
    declarations: [],
    plan: None,
    registry: None,
    path_extension: None,
    path_problem: None,
  }
}

///|
/// A set of extensions whose source counts the questions about each name.
fn counted_set(
  questions : Map[String, Int32],
  source : (String) -> @extension.ExtensionState?,
) -> @extension.ExtensionSet {
  @extension.ExtensionSet(name => {
    let text = name.as_str()
    questions[text] = questions.get(text).unwrap_or(0) + 1
    source(text)
  })
}

///|
/// Makes the set of the scenario with one extension, which is loaded with a
/// guest that gives `reply`.
fn StructureWorld::load(
  self : StructureWorld,
  name : String,
  reply : (Int32) -> Result[Bytes, @extension.ExtensionCallError],
) -> Unit {
  let port = GuestPort::{ reply, requests: [], }
  self.port = Some(port)
  self.set = counted_set(self.questions, asked => {
    if asked == name {
      Some(Loaded(port))
    } else {
      None
    }
  })
}

///|
fn structure_declaration(
  name : String,
  media_type : String,
  file_extensions : String,
) -> @extension.StructureDeclaration raise {
  let media_type = @view.MediaType(media_type) catch {
    _ => fail("the scenario needs a valid media type: \{media_type}")
  }
  let extensions = []
  for text in file_extensions.split(", ") {
    extensions.push(
      @extension.FileExtension(text.to_owned()) catch {
        _ => fail("the scenario needs a valid file extension: \{text}")
      },
    )
  }
  @extension.StructureDeclaration(
    extension_name(name),
    media_type,
    extensions[:],
  ) catch {
    _ => fail("the scenario needs one or more file extensions")
  }
}

///|
fn StructureWorld::the_provider(
  self : StructureWorld,
) -> &@view.StructureProvider raise {
  guard self.provider is Some(provider) else {
    fail("the scenario has no provider")
  }
  provider
}

///|
fn StructureWorld::the_port(self : StructureWorld) -> GuestPort raise {
  guard self.port is Some(port) else { fail("the scenario has no guest") }
  port
}

///|
fn StructureWorld::the_plan(self : StructureWorld) -> @extension.StructurePlan {
  match self.plan {
    Some(plan) => plan
    None => {
      let plan = @extension.StructurePlan::new(
        @markdown.default_registry(),
        self.declarations[:],
      )
      self.plan = Some(plan)
      plan
    }
  }
}

///|
/// The error of the only question of the scenario.
fn StructureWorld::the_error(self : StructureWorld) -> (String, String) raise {
  guard self.answers is [CannotRead(media_type~, message~)] else {
    fail(
      "the provider did not return one error of a provider that cannot read a text",
    )
  }
  (media_type, message)
}

///|
/// The name of the provider of the registry for a path: `markdown` for the
/// Markdown provider, the name of the extension for the provider of a
/// declaration, or `none`.
fn StructureWorld::provider_name(
  self : StructureWorld,
  path : String,
) -> String raise {
  guard self.registry is Some(registry) else {
    fail("the scenario made no registry")
  }
  let path = @resource.WorkspacePath(path) catch {
    _ => fail("the scenario needs a valid path: \{path}")
  }
  guard registry.provider_for_workspace_path(path) is Some(provider) else {
    return "none"
  }
  if provider.media_type() == @view.MediaType::markdown() {
    return "markdown"
  }
  // Two declarations can name one media type, so the file extensions also
  // identify the declaration of the provider.
  let extensions = provider.extensions()
  for declaration in self.declarations {
    if declaration.media_type == provider.media_type() &&
      declaration.file_extensions.map(e => e.as_str()) == extensions {
      return declaration.name.as_str()
    }
  }
  fail("the registry has a provider that no declaration names")
}

///|
/// The only problem of the plan of the scenario.
fn StructureWorld::the_problem(
  self : StructureWorld,
) -> @extension.StructureProblem raise {
  guard self.the_plan().problems() is [problem] else {
    fail("the plan does not have one problem")
  }
  problem
}

///|
fn configure_guest_steps(
  world : StructureWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given1(
    "a set of extensions where {string} is loaded and gives the reply of the example",
    (name : String) => world.load(name, _ => Ok(@utf8.encode(example_reply))),
  )
  setup.given1(
    "a set of extensions where {string} is unavailable because it has no permit",
    (name : String) => {
      world.set = counted_set(world.questions, asked => {
        if asked == name {
          Some(
            Unavailable(
              NoPermit(
                "a project file declares it, and the user configuration does not have the permit `extensions.project`",
              ),
            ),
          )
        } else {
          None
        }
      })
    },
  )
  setup.given2(
    "a set of extensions where the guest of {string} reports the error {string}",
    (name : String, message : String) => {
      world.load(name, _ => Err(Guest(@extension.GuestMessage(message))))
    },
  )
  setup.given3(
    "a set of extensions where {string} is loaded and gives a reply with a paragraph of the range {int} to {int}",
    (name : String, start : Int32, end : Int32) => {
      world.load(name, _ => {
        Ok(
          @utf8.encode(
            "{\"parts\":[{\"kind\":\"Paragraph\",\"selector\":{\"TextSpan\":{\"start\":\{start},\"end\":\{end}}}}]}",
          ),
        )
      })
    },
  )
  setup.given1(
    "a set of extensions where the call of {string} ends with the cause of the time limit",
    (name : String) => world.load(name, _ => Err(TimeLimit)),
  )
  setup.given1(
    "a set of extensions where the guest of {string} adds the number of its earlier calls to the title of each section",
    (name : String) => {
      world.load(name, earlier => {
        Ok(
          @utf8.encode(
            "{\"parts\":[{\"kind\":{\"Section\":{\"level\":1}},\"title\":\"Fixes \{earlier}\",\"selector\":{\"TextSpan\":{\"start\":0,\"end\":24}}}]}",
          ),
        )
      })
    },
  )
}

///|
fn configure_provider_steps(
  world : StructureWorld,
  setup : @moonspec.Setup,
) -> Unit {
  let make_provider = (
    name : String,
    media_type : String,
    file_extensions : String,
  ) => {
    world.provider = Some(
      @extension.ExtensionStructureProvider(
        structure_declaration(name, media_type, file_extensions),
        world.set,
      ),
    )
  }
  setup.given3(
    "the provider of {string} for the media type {string} and the file extensions {string}",
    make_provider,
  )
  setup.when3(
    "a caller makes the provider of {string} for the media type {string} and the file extensions {string} and asks it for no outline",
    make_provider,
  )
  setup.when1(
    "a caller asks the provider for the outline of the text of the example {int} times",
    (count : Int32) => {
      let provider = world.the_provider()
      for _ in 0..<count {
        world.answers.push(
          try
            provider.outline(@text.DocumentText::of_document_text(example_text))
          catch {
            ParseFailed(media_type~, message~) =>
              CannotRead(media_type=media_type.as_str(), message~)
            InvalidOutline(_) => BrokenProvider
          } noraise {
            outline => GaveOutline(outline)
          },
        )
      }
    },
  )
  setup.then1("the provider gives this outline:", (
    expected : @moonspec.DocString,
  ) => {
    guard world.answers is [GaveOutline(outline)] else {
      fail("the provider did not give one outline")
    }
    @expect.expect(outline_lines(outline).join("\n")).to_equal(expected.content)
  })
  setup.then2(
    "the provider names the media type {string} and the file extensions {string}",
    (media_type : String, file_extensions : String) => {
      let provider = world.the_provider()
      @expect.expect_all(s => {
        s.expect(provider.media_type().as_str()).to_equal(media_type)
        s
        .expect(provider.extensions().iter().join(", "))
        .to_equal(file_extensions)
      })
    },
  )
  setup.then2("the set of extensions gets {int} questions about {string}", (
    count : Int32,
    name : String,
  ) => @expect.expect(world.questions.get(name).unwrap_or(0)).to_equal(count))
  setup.then1(
    "the provider returns the error of a provider that cannot read a text, with the media type {string}",
    (media_type : String) => {
      @expect.expect(world.the_error().0).to_equal(media_type)
    },
  )
  setup.then2("the message of the error names {string} and {string}", (
    name : String,
    cause : String,
  ) => {
    let message = world.the_error().1
    @expect.expect_all(s => {
      s.expect(message).to_contain("the extension `\{name}`")
      s.expect(message).to_contain(cause)
    })
  })
  setup.then0("the caller gets no outline", () => {
    for answer in world.answers {
      if answer is GaveOutline(_) {
        fail("the caller got an outline")
      }
    }
  })
  setup.then1("the guest gets {int} requests with equal bytes", (count : Int32) => {
    let requests = world.the_port().requests
    @expect.expect_all(s => {
      s.expect(requests.length()).to_equal(count)
      for request in requests {
        s.expect(request).to_equal(requests[0])
      }
      // The request is the outline request of the contract.
      s
      .expect(requests[0])
      .to_equal(
        @extension.outline_request(
          team_notes_media_type(),
          @text.DocumentText::of_document_text(example_text),
        ),
      )
    })
  })
  setup.then1(
    "the {int} outlines are equal, with equal keys, kinds, titles and selectors",
    (count : Int32) => {
      let lines = []
      for answer in world.answers {
        guard answer is GaveOutline(outline) else {
          fail("the provider returned an error")
        }
        lines.push(outline_lines(outline).join("\n"))
      }
      @expect.expect(lines).to_equal(
        Array::make(count, "0 Section 1 0-24 \"Fixes\"\n0.0 Paragraph 6-24"),
      )
    },
  )
  setup.then2("the outlines have the titles {string} and {string}", (
    first : String,
    second : String,
  ) => {
    let titles = []
    for answer in world.answers {
      if answer is GaveOutline(outline) {
        for part in outline.all_parts() {
          titles.push(part.title().unwrap_or(""))
        }
      }
    }
    @expect.expect(titles).to_equal([first, second])
  })
  setup.then0("the provider returns no error", () => {
    for answer in world.answers {
      guard answer is GaveOutline(_) else {
        fail("the provider returned an error")
      }
    }
  })
}

///|
fn configure_plan_steps(
  world : StructureWorld,
  setup : @moonspec.Setup,
) -> Unit {
  setup.given3(
    "the structure declaration of {string} for the media type {string} and the file extensions {string}",
    (name : String, media_type : String, file_extensions : String) => {
      world.declarations.push(
        structure_declaration(name, media_type, file_extensions),
      )
    },
  )
  setup.when0(
    "a caller makes the registry from the default Markdown registry and the declarations",
    () => world.registry = Some(world.the_plan().registry(world.set)),
  )
  setup.when1("a caller asks the plan for the path {string}", (path : String) => {
    let path = @resource.WorkspacePath(path) catch {
      _ => fail("the scenario needs a valid path: \{path}")
    }
    let plan = world.the_plan()
    world.path_extension = plan.extension_for(path).map(name => name.as_str())
    world.path_problem = plan.refusal_for(path)
  })
  setup.then2("the registry gives the provider {string} for {string}", (
    provider : String,
    path : String,
  ) => @expect.expect(world.provider_name(path)).to_equal(provider))
  setup.then1("the registry has no provider for the media type {string}", (
    media_type : String,
  ) => {
    guard world.registry is Some(registry) else {
      fail("the scenario made no registry")
    }
    let media_type = @view.MediaType(media_type) catch {
      _ => fail("the scenario needs a valid media type")
    }
    @expect.expect(registry.provider_for_media_type(media_type) is None).to_equal(
      true,
    )
  })
  setup.then0("the caller gets no problem", () => {
    @expect.expect(world.the_plan().problems().length()).to_equal(0)
  })
  setup.then2(
    "the caller gets one problem, which names {string} and the file extension {string}",
    (name : String, file_extension : String) => {
      let problem = world.the_problem()
      @expect.expect_all(s => {
        s.expect(problem.extension.as_str()).to_equal(name)
        s
        .expect(problem.claim)
        .to_equal(
          FileExtensionClaim(
            @extension.FileExtension(file_extension) catch {
              _ => fail("the scenario needs a valid file extension")
            },
          ),
        )
        s.expect(problem.message()).to_contain("`\{name}`")
        s.expect(problem.message()).to_contain("`\{file_extension}`")
      })
    },
  )
  setup.then2(
    "the caller gets one problem, which names {string} and the media type {string}",
    (name : String, media_type : String) => {
      let problem = world.the_problem()
      @expect.expect_all(s => {
        s.expect(problem.extension.as_str()).to_equal(name)
        s
        .expect(problem.claim)
        .to_equal(
          MediaTypeClaim(
            @view.MediaType(media_type) catch {
              _ => fail("the scenario needs a valid media type")
            },
          ),
        )
        s.expect(problem.message()).to_contain("`\{name}`")
        s.expect(problem.message()).to_contain("`\{media_type}`")
      })
    },
  )
  setup.then1("the plan gives the extension {string} and no problem", (
    name : String,
  ) => {
    @expect.expect_all(s => {
      s.expect(world.path_extension).to_equal(Some(name))
      s.expect(world.path_problem).to_equal(None)
    })
  })
  setup.then0("the plan gives no extension and no problem", () => {
    @expect.expect_all(s => {
      s.expect(world.path_extension).to_equal(None)
      s.expect(world.path_problem).to_equal(None)
    })
  })
  setup.then2(
    "the plan gives no extension, and the problem that names {string} and the file extension {string}",
    (name : String, file_extension : String) => {
      @expect.expect_all(s => {
        s.expect(world.path_extension).to_equal(None)
        s
        .expect(world.path_problem.map(problem => problem.extension.as_str()))
        .to_equal(Some(name))
        s
        .expect(world.path_problem.map(problem => problem.claim))
        .to_equal(
          Some(
            FileExtensionClaim(
              @extension.FileExtension(file_extension) catch {
                _ => fail("the scenario needs a valid file extension")
              },
            ),
          ),
        )
      })
    },
  )
}

///|
impl @moonspec.World for StructureWorld with fn configure(self, setup) {
  setup.before_test_case(ctx => self.ran.push(ctx.scenario().scenario_name))
  configure_guest_steps(self, setup)
  configure_provider_steps(self, setup)
  configure_plan_steps(self, setup)
}
