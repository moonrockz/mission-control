///|
struct JourneyGuide {
  proposal : String
  design : String
  spec : String
  tasks : String
  instructions : String
}

///|
async fn installed_guide(schema : @extension.SchemaName) -> JourneyGuide {
  let root = @fs.tmpdir(prefix="journey-guidance")
  defer @fs.rmdir(root, recursive=true)
  let repository = @extension.RepositoryPath(root)
  let installed = @host.install_schema(repository, tool("0.3.0"), Some(schema))
  let dir = "\{root}/openspec/schemas/\{schema.text()}"
  let suffix = match schema {
    HtmlDesign => "html"
    MoonrockzDesign => "md"
  }
  let proposal = @fs.read_file("\{dir}/templates/proposal.md").text()
  let design = @fs.read_file("\{dir}/templates/design.\{suffix}").text()
  let spec = @fs.read_file("\{dir}/templates/spec.md").text()
  let tasks = @fs.read_file("\{dir}/templates/tasks.md").text()
  let instructions = @fs.read_file("\{dir}/schema.yaml").text()
  @expect.expect_all(s => {
    s.expect(installed.text()).to_equal(schema.text())
    s.expect(@extension.schema_bundle(schema).files().length()).to_equal(7)
  })
  { proposal, design, spec, tasks, instructions, }
}

///|
struct JourneyWorld {
  html : JourneyGuide
  markdown : JourneyGuide
  mut guide : JourneyGuide
}

///|
impl @moonspec.World for JourneyWorld with fn configure(self, setup) {
  setup.given1("the installed {string} guidance", (name : String) => {
    self.guide = match @extension.SchemaName::parse(name) {
      Some(HtmlDesign) => self.html
      Some(MoonrockzDesign) => self.markdown
      None => fail("unknown schema")
    }
  })
  setup.when0("the author follows a retry through the change", () => {
    @expect.expect(
      self.guide.instructions.contains(
        "wants to track an issue once even if the reply is lost.",
      ),
    ).to_be_true()
  })
  setup.then0("the proposal and design cover the goal, failure and recovery", () => {
    @expect.expect_all(s => {
      s
      .expect(
        self.guide.proposal.contains(
          "If a journey helps, name the goal and the path in scope.",
        ),
      )
      .to_be_true()
      s
      .expect(
        self.guide.design.contains(
          "follow a journey step through the decisions, including failure and recovery.",
        ),
      )
      .to_be_true()
      s
      .expect(
        self.guide.instructions.contains(
          "Omit the journey for a pure refactor.",
        ),
      )
      .to_be_true()
      s
      .expect(self.guide.instructions.contains("skip_specs: true"))
      .to_be_true()
    })
  })
  setup.then0(
    "the specification asks for both the original identity and the unchanged count",
    () => {
      @expect.expect_all(s => {
        s
        .expect(
          self.guide.spec.contains(
            "Link the journey step or Gherkin example when useful.",
          ),
        )
        .to_be_true()
        s
        .expect(
          self.guide.instructions.contains(
            "after a retry check both the original identity and the\n      unchanged count.",
          ),
        )
        .to_be_true()
        s
        .expect(self.guide.instructions.contains("@issue-delivery.track"))
        .to_be_true()
      })
    },
  )
  setup.then0(
    "the tasks leave an unbound example unverified and plan its check",
    () => {
      @expect.expect(
        self.guide.instructions.contains(
          "Mark an unbound example as unverified and plan its missing check.",
        ),
      ).to_be_true()
    },
  )
  setup.then0("a property test can verify the rule directly", () => {
    @expect.expect(
      self.guide.instructions.contains(
        "Bind the Gherkin steps or link the rule directly to a property test.",
      ),
    ).to_be_true()
  })
  setup.then0("an earlier pass cannot verify this revision", () => {
    @expect.expect_all(s => {
      s
      .expect(
        self.guide.tasks.contains("link the check, result and tested revision."),
      )
      .to_be_true()
      s
      .expect(
        self.guide.instructions.contains(
          "Record the result and tested revision. A binding alone or a pass on\n      an earlier revision does not verify the current change.",
        ),
      )
      .to_be_true()
    })
  })
}

///|
async test "installed journey guidance" {
  let html = installed_guide(HtmlDesign)
  let markdown = installed_guide(MoonrockzDesign)
  @moonspec.run_or_fail(
    () => JourneyWorld::{ html, markdown, guide: html, },
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "openspec-ext-acceptance/features/journey.feature",
      ),
    ]),
  )
}
