// A description of an invitation in a workspace, through a real server (task
// 1.3 of `add-account-sign-in`).

///|
/// The value that the document has in the place of a redemption value.
let described_value : String = "f".repeat(64)

///|
priv struct Description {
  home : @core.BaseFolder
  repository : @core.FolderPath
  mut setup : String
  mut reply : @app.WorkspaceKnowledge?
  work : Array[async () -> Unit]
}

///|
fn Description::instance(self : Description) -> @core.InstanceFolder {
  self.home.instance(@app.InstanceName::dev())
}

///|
async fn Description::stored(self : Description) -> String {
  @fs.read_file(self.instance().file("setup.json")).text()
}

///|
async fn Description::write(
  self : Description,
  folder : String,
  name : String,
  text : String,
) -> Unit {
  let folder = self.repository.join_tree(@app.TreePath(folder))
  if !@fs.exists(folder.to_string()) {
    @fs.mkdir(folder.to_string(), permission=0o755, recursive=true)
  }
  @fs.write_file(folder.child(name).to_string(), text, permission=0o644)
}

///|
impl @moonspec.World for Description with fn configure(self, setup) {
  fn step(work : async () -> Unit) -> Unit {
    self.work.push(work)
  }

  setup.given1(
    "Sam has a workspace that describes a partner invitation as {string}",
    (kind : String) => {
      step(() => {
        self.write(
          ".mission-control/dictionary",
          "types.ttl",
          (
            #|@prefix mc: <urn:mc:vocab#> .
            #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
            #|@prefix acme: <https://acme.example/terms#> .
            #|
            #|acme:PartnerInvitation a rdfs:Class ;
            #|  rdfs:label "Partner Invitation" ;
            #|  rdfs:subClassOf mc:Invitation .
            #|
          ),
        )
        self.write(
          "kb", "index.md", "---\nokf_version: \"0.3\"\n---\n# Offers\n",
        )
        self.write(
          "kb",
          "orbit.md",
          "---\ntype: \{kind}\ntitle: Orbit joins us\n---\n# Orbit\n\nValue: \{described_value}\n",
        )
      })
    },
  )
  setup.when0("Sam looks for invitations in Knowledge", () => {
    step(() => {
      @fixture.serve_once(self.instance(), { online: false, node: "", }, server => {
        ignore(
          server.call(@app.guided_setup, {
            project: None,
            workspace: None,
            action: Persona("engineer"),
          }),
        )
        self.setup = self.stored()
        let added = server.call(@app.add_project, {
          path: self.repository.to_string(),
          title: None,
          caption: None,
        })
        guard server.call(@app.list_workspaces, added.project.id)
          is Populated(set) else {
          fail("the project has no workspace")
        }
        self.reply = Some(
          server.call(@app.list_workspace_knowledge, {
            project: added.project.id,
            workspace: set.default_id(),
          }),
        )
      })
    })
  })
  setup.then0("Knowledge shows the partner invitation with its own type", () => {
    step(() => {
      guard self.reply is Some(reply) else { fail("expected a reply") }
      let found = reply.documents
        .iter()
        .filter(d => d.type_names().contains("Invitation"))
        .collect()
      assert_eq(found.map(d => d.title), ["Orbit joins us"])
      assert_eq(found[0].type_name(), Some("Partner Invitation"))
    })
  })
  setup.then0(
    "the instance still has Sam as its one Account and no invitation",
    () => {
      step(() => {
        assert_eq(self.stored(), self.setup)
        guard @json.parse(self.setup)
          is {
            "instance": { "accounts": [_], "invitations": invitations, .. },
            ..
          } else {
          fail("expected one Account")
        }
        assert_eq(invitations, [])
        assert_false(self.setup.contains(described_value))
      })
    },
  )
  setup.then0("Knowledge shows no private record of the instance", () => {
    step(() => {
      guard (self.reply, @json.parse(self.setup))
        is (
          Some(reply),
          { "instance": { "id": String(id), "owner": String(owner), .. }, .. },
        ) else {
        fail("expected a reply and an instance")
      }
      let text = reply.to_json().stringify()
      assert_true(text.contains(described_value))
      assert_false(text.contains(id))
      assert_false(text.contains(owner))
    })
  })
}

///|
async test "a workspace can describe an invitation and gives no access with it" {
  let platform = @server.machine_platform()
  let tmp = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-invitations-")),
    platform,
  )
  defer @server.remove_tree(tmp)
  let scenarios : Array[Description] = []
  @moonspec.run_or_fail(
    () => {
      let scenario = Description::{
        home: @core.BaseFolder::of_env(platform, {
          "MISSION_CONTROL_HOME": tmp.child("home").to_string(),
        }) catch {
          _ => abort("the test has a home folder")
        },
        repository: tmp.child("studio"),
        setup: "",
        reply: None,
        work: [],
      }
      scenarios.push(scenario)
      scenario
    },
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "accounts-acceptance/features/invitations.feature",
      ),
    ]),
  )
  let recorded = scenarios.filter(s => !s.work.is_empty())
  assert_eq(recorded.length(), 1)
  for j, work in recorded[0].work {
    work() catch {
      err => fail("step \{j + 1}: \{err}")
    }
  }
}
